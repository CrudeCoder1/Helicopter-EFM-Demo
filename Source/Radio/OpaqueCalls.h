// SPDX-License-Identifier: GPL-3.0-only
// Original candidate call boundary. No DCS class definitions, layouts or loader.
// Only fake objects/functions are currently supplied by the offline tests.
#pragma once

#include "RadioCore.h"

namespace ah6l::radio::binding {

// Distinct borrowed handles: no inferred inheritance or pointer adjustment.
struct BaseRadio;
struct Communicator;
struct Receiver;
struct Intercom;

struct Calls {
    Communicator* (*get_communicator)(BaseRadio*) = nullptr;
    void (*set_current)(Communicator*) = nullptr;
    void (*set_receiver_volume)(Receiver*, float) = nullptr;
    void (*open_menu)(Intercom*, bool) = nullptr;
    bool (*voip_request)(unsigned int, bool) = nullptr;
};

enum class Dispatch { unavailable, invalid_input, dispatched, unknown_radio };

// Candidate Microsoft-x64 call signatures, not a complete or cleared DCS ABI.
// A future runtime resolver must qualify module identity, exact exports, object
// provenance and lifetime BEFORE supplying this table. Non-null is not validation.
class OpaqueCalls {
    Calls calls_;
public:
    explicit OpaqueCalls(Calls calls = {}) noexcept : calls_(calls) {}

    // Presence only; this is NOT native module/object/ABI qualification.
    bool complete() const noexcept {
        return calls_.get_communicator && calls_.set_current &&
            calls_.set_receiver_volume && calls_.open_menu && calls_.voip_request;
    }

    Communicator* communicator(BaseRadio* radio) const {
        return radio && calls_.get_communicator ? calls_.get_communicator(radio) : nullptr;
    }
    Dispatch select(Communicator* communicator) const {
        if (!communicator || !calls_.set_current) return Dispatch::unavailable;
        calls_.set_current(communicator);
        return Dispatch::dispatched;
    }
    Dispatch receiver_gain(Receiver* receiver, double gain) const {
        double bounded = 0;
        if (!unit_value(gain, bounded)) return Dispatch::invalid_input;
        if (!receiver || !calls_.set_receiver_volume) return Dispatch::unavailable;
        calls_.set_receiver_volume(receiver, static_cast<float>(bounded));
        return Dispatch::dispatched;
    }
    Dispatch menu(Intercom* intercom) const {
        if (!intercom || !calls_.open_menu) return Dispatch::unavailable;
        // The installed pushToTalk export only acts on true; not held PTT.
        calls_.open_menu(intercom, true);
        return Dispatch::dispatched;
    }
    Dispatch voip(unsigned int device_id, bool pressed) const {
        if (!calls_.voip_request) return Dispatch::unavailable;
        // Device ID, NOT radio-array index. Registration must precede requests.
        // True means the device lookup succeeded, NOT that RF/audio started.
        return calls_.voip_request(device_id, pressed) ?
            Dispatch::dispatched : Dispatch::unknown_radio;
    }
};

} // namespace ah6l::radio::binding
