// SPDX-License-Identifier: GPL-3.0-only
// Original read-only lookup policy. No DCS storage declarations or ownership.
#pragma once
#include <array>
#include <cmath>
#include <cstdint>

namespace ah6l::radio::topology {
enum class Kind { unknown, lua_device, intercom, radio, communicator };
enum class Status {
    observed, missing_api, missing_self, wrong_caller, no_context,
    context_mismatch, missing_device, wrong_type, wrong_id, foreign_device,
    duplicate_device, bad_communicator, bad_readback, invalid_registry,
    version_refused, native_fault
};
inline const char* status_name(Status status) noexcept {
    switch (status) {
    case Status::observed: return "TOPOLOGY_OBSERVED_NOT_AUDIO_CLEARANCE";
    case Status::missing_api: return "MISSING_API";
    case Status::missing_self: return "MISSING_SELF";
    case Status::wrong_caller: return "WRONG_CALLER";
    case Status::no_context: return "NO_CONTEXT";
    case Status::context_mismatch: return "CONTEXT_MISMATCH";
    case Status::missing_device: return "MISSING_DEVICE";
    case Status::wrong_type: return "WRONG_STOCK_TYPE";
    case Status::wrong_id: return "WRONG_DEVICE_ID";
    case Status::foreign_device: return "FOREIGN_DEVICE_CONTEXT";
    case Status::duplicate_device: return "DUPLICATE_DEVICE";
    case Status::bad_communicator: return "BAD_COMMUNICATOR";
    case Status::bad_readback: return "INVALID_FREQUENCY_READBACK";
    case Status::invalid_registry: return "INVALID_RECEIVER_REGISTRY";
    case Status::version_refused: return "UNQUALIFIED_HOST_VERSION";
    case Status::native_fault: return "NATIVE_READ_FAULT_LATCHED";
    }
    return "INVALID_STATUS";
}

// Candidate Microsoft-x64 signatures of read-only engine exports, except kind(),
// which is our version-gated exact-vtable classifier. No mutation APIs exist here.
struct Reads {
    Kind (*kind)(const void*) = nullptr;
    void* (*context)(const void*) = nullptr;
    void* (*binding_context)() = nullptr;
    void* (*device)(void*, unsigned int) = nullptr;
    unsigned char (*id)(const void*) = nullptr;
    void* (*communicator)(void*) = nullptr;
    double (*commanded_hz)(const void*) = nullptr;
    bool (*communicator_on)(const void*) = nullptr;
    int (*radio_index)(unsigned int) = nullptr;
    void* (*receiver_by_index)(std::uint64_t, int) = nullptr;
    int (*receiver_count)() = nullptr;
    bool complete() const noexcept {
        return kind && context && binding_context && device && id && communicator &&
            commanded_hz && communicator_on && radio_index && receiver_by_index && receiver_count;
    }
};
struct RadioObservation {
    unsigned int device_id = 0;
    double commanded_hz = 0;
    bool communicator_on = false;
    int registry_index = -1;
    bool registry_matches = false;
};
struct Observation {
    Status status = Status::missing_api;
    unsigned int caller_id = 0;
    int receiver_id_upper_bound = 0;
    std::array<RadioObservation, 3> radios{{{17}, {18}, {24}}};
    std::size_t radio_count = 2;
    bool all_registered = false;
};

// All object pointers are temporary to ONE synchronous Lua call. The native
// wrapper adds version/memory/SEH gates; this portable policy cannot validate
// arbitrary memory or prove engine lifetime/scheduling on its own.
inline Observation inspect(const Reads& api, void* self, bool three_radios = false) {
    Observation out;
    out.radio_count = three_radios ? 3 : 2;
    const auto fail = [&out](Status status) { out.status = status; return out; };
    if (!api.complete()) return fail(Status::missing_api);
    if (!self) return fail(Status::missing_self);
    const Kind caller = api.kind(self);
    if (caller != Kind::lua_device && caller != Kind::radio && caller != Kind::intercom)
        return fail(Status::wrong_caller);
    out.caller_id = api.id(self);
    if (!((caller == Kind::lua_device && out.caller_id == 19) ||
          (caller == Kind::intercom && out.caller_id == 16) ||
          (caller == Kind::radio && (out.caller_id == 17 || out.caller_id == 18 || (three_radios && out.caller_id == 24)))))
        return fail(Status::wrong_caller);
    void* context = api.context(self);
    if (!context) return fail(Status::no_context);
    if (api.binding_context() != context || api.device(context, out.caller_id) != self)
        return fail(Status::context_mismatch);
    constexpr std::array<unsigned int, 4> ids{16, 17, 18, 24};
    std::array<void*, 4> devices{};
    for (std::size_t i = 0; i < out.radio_count+1; ++i) {
        devices[i] = api.device(context, ids[i]);
        if (!devices[i]) return fail(Status::missing_device);
        for (std::size_t j = 0; j < i; ++j)
            if (devices[j] == devices[i]) return fail(Status::duplicate_device);
        if (api.kind(devices[i]) != (i == 0 ? Kind::intercom : Kind::radio))
            return fail(Status::wrong_type);
        if (api.id(devices[i]) != ids[i]) return fail(Status::wrong_id);
        if (api.context(devices[i]) != context) return fail(Status::foreign_device);
    }
    // The named Count export actually returns last receiver ID + 1. It is NOT
    // the RadioEntry vector length, and indices below are NOT receiver VOIP IDs.
    out.receiver_id_upper_bound = api.receiver_count();
    if (out.receiver_id_upper_bound < 0 || out.receiver_id_upper_bound > 256)
        return fail(Status::invalid_registry);
    std::array<void*, 3> communicators{};
    for (std::size_t i = 0; i < out.radio_count; ++i) {
        auto& radio = out.radios[i];
        void* communicator = api.communicator(devices[i+1]);
        if (!communicator || api.kind(communicator) != Kind::communicator) return fail(Status::bad_communicator);
        for (std::size_t j=0;j<i;++j) if (communicator==communicators[j]) return fail(Status::bad_communicator);
        communicators[i] = communicator;
        radio.commanded_hz = api.commanded_hz(communicator);
        if (!std::isfinite(radio.commanded_hz) || radio.commanded_hz < 0 || radio.commanded_hz > 2147483647.0)
            return fail(Status::bad_readback);
        radio.communicator_on = api.communicator_on(communicator);
        radio.registry_index = api.radio_index(radio.device_id);
        if (radio.registry_index < -1 || radio.registry_index >= 256)
            return fail(Status::invalid_registry);
        if (radio.registry_index >= 0)
            radio.registry_matches = api.receiver_by_index(static_cast<std::uint64_t>(radio.registry_index), 0) == communicator;
    }
    out.all_registered = out.radios[0].registry_matches && out.radios[1].registry_matches;
    if (three_radios) out.all_registered = out.all_registered && out.radios[2].registry_matches;
    out.status = Status::observed;
    return out;
}
} // namespace ah6l::radio::topology
