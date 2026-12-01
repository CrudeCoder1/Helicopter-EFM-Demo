// SPDX-License-Identifier: GPL-3.0-only
// Original OFFLINE orchestration prototype; no native resolver or DCS loader.
#pragma once

#include "OpaqueCalls.h"

namespace ah6l::radio::binding {

using Generation = std::uint64_t;
inline constexpr unsigned int intercom_device_id = 16;
inline constexpr std::array<unsigned int, 2> radio_device_ids{17, 18};

struct RadioEndpoint {
    unsigned int device_id = 0;
    BaseRadio* radio = nullptr;
    Communicator* communicator = nullptr;
    Receiver* receiver = nullptr;
    bool powered = false;
    bool receive_ready = false;
    bool transmit_ready = false;
    double knob_volume = 0;
};

struct DeviceGraph {
    Generation generation = 0;
    // Only the fake host currently supplies this assertion. A real resolver is
    // NOT implemented: true would require type/identity/lifetime/config checks.
    bool qualified = false;
    unsigned int intercom_id = 0;
    Intercom* intercom = nullptr;
    std::array<RadioEndpoint, 2> radios{};
};

enum class Attachment { attached, rejected, uncertain };

// Our test-host protocol, NOT signatures of DCS exports. The host must outlive
// the session and hold the graph stable throughout each call (no reentrancy).
class SessionHost {
public:
    virtual ~SessionHost() = default;
    virtual bool lookup(DeviceGraph& output) noexcept = 0;
    virtual bool live(Generation generation) const noexcept = 0;
    // Shared across sessions: one reservation per engine graph, held through
    // retirement until external engine teardown. Not a native DCS operation.
    virtual bool reserve(Generation generation) noexcept = 0;
    virtual Attachment attach(Generation, Intercom*, Receiver*) noexcept = 0;
    // Bookkeeping/quarantine only; MUST NOT assume an available native detach.
    // A new generation requires externally managed engine graph teardown.
    virtual void retire(Generation, bool stop_unconfirmed) noexcept = 0;
};

enum class SessionFault {
    none, incomplete_calls, lookup_failed, invalid_graph, retired_generation,
    attachment_failed, stop_unconfirmed, lifetime_expired
};

struct SessionCounters {
    std::uint64_t starts = 0;
    std::uint64_t stops = 0;
    std::uint64_t rejected_requests = 0;
    std::uint64_t lost_stops = 0;
};

class BindingSession {
    SessionHost& host_;
    OpaqueCalls calls_;
    DeviceGraph graph_{};
    Generation last_used_ = 0;
    IntercomState mixer_{};
    PttRouter ptt_{};
    std::array<RadioState, 2> observed_{};
    unsigned int requested_ = 0;
    unsigned int pending_stop_ = 0;
    bool active_ = false;
    bool closing_ = false;
    bool release_required_ = false;
    SessionFault fault_ = SessionFault::none;
    SessionCounters counters_{};

    static int radio_slot(Destination destination) noexcept {
        const int value = static_cast<int>(destination);
        return value >= 0 && value < 2 ? value : -1;
    }
    void retire(bool unconfirmed) noexcept {
        if (unconfirmed) ++counters_.lost_stops;
        release_required_ = release_required_ || ptt_.held();
        ptt_.shutdown();
        host_.retire(graph_.generation, unconfirmed);
        graph_ = {};
        active_ = closing_ = false;
        requested_ = pending_stop_ = 0;
    }
    bool live() {
        if (!active_) return false;
        if (host_.live(graph_.generation)) return true;
        // No calls on stale pointers, nor device-ID stops into a new context.
        retire(requested_ != 0 || pending_stop_ != 0);
        fault_ = SessionFault::lifetime_expired;
        return false;
    }
    void queue(TalkEvents events) {
        for (std::size_t i = 0; i < events.count; ++i) {
            const auto event = events.events[i];
            const int slot = radio_slot(event.destination);
            if (slot < 0) continue; // Crew/intercom VOIP has no binding yet.
            const auto id = radio_device_ids[static_cast<std::size_t>(slot)];
            if (event.action == TalkAction::Stop) {
                pending_stop_ = id;
            } else {
                requested_ = id;
                ++counters_.starts;
                if (calls_.voip(id, true) != Dispatch::dispatched) {
                    ++counters_.rejected_requests;
                    // Retain the physical-held latch; recovery cannot restart.
                    queue(ptt_.set_available(event.destination, false));
                }
            }
        }
    }
    void availability() {
        for (std::size_t i = 0; i < graph_.radios.size(); ++i) {
            const auto& endpoint = graph_.radios[i];
            queue(ptt_.set_available(static_cast<Destination>(i),
                !closing_ && pending_stop_ == 0 && endpoint.powered && endpoint.transmit_ready));
        }
    }
    bool settle() {
        availability();
        if (pending_stop_) {
            ++counters_.stops;
            if (calls_.voip(pending_stop_, false) == Dispatch::dispatched) {
                pending_stop_ = requested_ = 0;
            } else {
                ++counters_.rejected_requests;
                fault_ = SessionFault::stop_unconfirmed;
            }
        }
        availability();
        return pending_stop_ == 0;
    }
    void gain(std::size_t slot, bool mute = false) {
        const auto& endpoint = graph_.radios[slot];
        calls_.receiver_gain(endpoint.receiver, mute || !endpoint.receive_ready ?
            0 : mixer_.audible_gain(slot, observed_[slot]));
    }
    bool valid(const DeviceGraph& graph) const {
        if (!graph.qualified || !graph.generation || !graph.intercom ||
            graph.intercom_id != intercom_device_id || !host_.live(graph.generation)) return false;
        for (std::size_t i = 0; i < graph.radios.size(); ++i) {
            const auto& endpoint = graph.radios[i];
            if (endpoint.device_id != radio_device_ids[i] || !endpoint.radio ||
                !endpoint.communicator || !endpoint.receiver || !std::isfinite(endpoint.knob_volume)) return false;
        }
        const auto& a = graph.radios[0];
        const auto& b = graph.radios[1];
        return a.radio != b.radio && a.communicator != b.communicator && a.receiver != b.receiver;
    }
public:
    BindingSession(SessionHost& host, OpaqueCalls calls) noexcept : host_(host), calls_(calls) {}
    BindingSession(const BindingSession&) = delete;
    BindingSession& operator=(const BindingSession&) = delete;
    BindingSession(BindingSession&&) = delete;
    BindingSession& operator=(BindingSession&&) = delete;
    ~BindingSession() {
        if (active_ && !shutdown()) {
            // Cannot retry after destruction. Preserve uncertainty externally.
            if (active_) retire(true);
        }
    }

    bool begin() {
        if (active_) return false;
        if (!calls_.complete()) { fault_ = SessionFault::incomplete_calls; return false; }
        DeviceGraph candidate;
        if (!host_.lookup(candidate)) { fault_ = SessionFault::lookup_failed; return false; }
        if (!valid(candidate)) { fault_ = SessionFault::invalid_graph; return false; }
        if (candidate.generation <= last_used_) { fault_ = SessionFault::retired_generation; return false; }
        // All lookup/type/lifetime assertions precede even read-only getters.
        for (const auto& endpoint : candidate.radios) {
            if (calls_.communicator(endpoint.radio) != endpoint.communicator) {
                fault_ = SessionFault::invalid_graph;
                return false;
            }
        }
        if (!host_.reserve(candidate.generation)) {
            fault_ = SessionFault::retired_generation;
            return false;
        }
        graph_ = candidate;
        last_used_ = graph_.generation;
        active_ = true;
        fault_ = SessionFault::none;
        ptt_.shutdown();
        for (std::size_t i = 0; i < observed_.size(); ++i) {
            observed_[i].set_on(graph_.radios[i].powered);
            observed_[i].set_volume(graph_.radios[i].knob_volume);
            gain(i, true);
        }
        for (const auto& endpoint : graph_.radios) {
            if (host_.attach(graph_.generation, graph_.intercom, endpoint.receiver) != Attachment::attached) {
                // No invented detach/rollback; quarantine even an uncertain call.
                retire(false);
                fault_ = SessionFault::attachment_failed;
                return false;
            }
        }
        availability();
        ptt_.select(PttRouter::destination_for_mode(mixer_.mode()));
        for (std::size_t i = 0; i < observed_.size(); ++i) gain(i);
        return true;
    }
    bool observe(std::size_t slot, bool powered, bool receive_ready, bool transmit_ready, double knob_volume) {
        double bounded = 0;
        if (slot >= observed_.size() || !unit_value(knob_volume, bounded) || !live() || closing_) return false;
        auto& endpoint = graph_.radios[slot];
        endpoint.powered = powered;
        endpoint.receive_ready = receive_ready;
        endpoint.transmit_ready = transmit_ready;
        observed_[slot].set_on(powered);
        observed_[slot].set_volume(bounded);
        const bool settled = settle();
        gain(slot);
        return settled;
    }
    bool master_volume(double value) {
        if (!live() || closing_ || !mixer_.set_master_volume(value)) return false;
        for (std::size_t i = 0; i < observed_.size(); ++i) gain(i);
        return true;
    }
    bool monitor_volume(std::size_t slot, double value) {
        if (!live() || closing_ || !mixer_.set_receiver_volume(slot, value)) return false;
        if (slot < observed_.size()) gain(slot);
        return true;
    }
    bool mode(double value) {
        if (!live() || closing_ || !mixer_.set_mode(value)) return false;
        queue(ptt_.select(PttRouter::destination_for_mode(mixer_.mode())));
        if (!settle()) return false;
        const int slot = radio_slot(ptt_.selected());
        if (slot >= 0) calls_.select(graph_.radios[static_cast<std::size_t>(slot)].communicator);
        return true;
    }
    bool menu() {
        if (!live() || closing_ || !settle()) return false;
        const int slot = radio_slot(ptt_.selected());
        if (slot < 0) return false;
        const auto& endpoint = graph_.radios[static_cast<std::size_t>(slot)];
        if (!endpoint.powered || !endpoint.transmit_ready) return false;
        calls_.select(endpoint.communicator);
        return calls_.menu(graph_.intercom) == Dispatch::dispatched;
    }
    bool press() {
        if (!live() || closing_ || release_required_) return false;
        availability();
        const auto failures = counters_.rejected_requests;
        queue(ptt_.press());
        const bool settled = settle();
        return settled && counters_.rejected_requests == failures && ptt_.owner() != Destination::None;
    }
    bool release() {
        if (!active_) { release_required_ = false; ptt_.release(); return true; }
        const bool alive = live();
        release_required_ = false;
        if (!alive) return false;
        queue(ptt_.release());
        return settle();
    }
    bool service() {
        if (!live()) return false;
        return closing_ ? shutdown() : settle();
    }
    bool shutdown() {
        if (!active_) return true;
        if (!live()) return false;
        if (!closing_) {
            closing_ = true;
            release_required_ = release_required_ || ptt_.held();
            queue(ptt_.shutdown());
            for (std::size_t i = 0; i < observed_.size(); ++i) gain(i, true);
        }
        if (!settle()) return false; // Keep graph for an explicit retry while live.
        retire(false);
        return true;
    }
    bool active() const noexcept { return active_; }
    bool stop_pending() const noexcept { return pending_stop_ != 0; }
    bool release_required() const noexcept { return release_required_; }
    SessionFault fault() const noexcept { return fault_; }
    const SessionCounters& counters() const noexcept { return counters_; }
};

} // namespace ah6l::radio::binding
