// SPDX-License-Identifier: GPL-3.0-only
// Reuse OUR version-gated, non-owning resolver and Lua boundary verbatim.
// Stateless operations only: no PTT API, cached engine pointers or constructors.
#define AH6L_THREE_RADIO_RUNTIME
#include "native_probe.cpp"
#include "RadioCore.h"
#include "NativeOpsBuild.h"

namespace {
enum class Operation { signals, configure_squelch, gain, select, menu };
struct Operations {
    void (*set_gain)(void*, float) = nullptr;
    float (*get_gain)(const void*) = nullptr;
    void (*select)(void*, void*) = nullptr;
    void (*reset)(void*) = nullptr;
    void (*menu)(void*, bool) = nullptr;
    void (*squelch_present)(void*, bool) = nullptr;
    bool (*has_squelch)(const void*) = nullptr;
    double (*frequency)(const void*) = nullptr;
    int (*modulation)(const void*) = nullptr;
    bool (*received)(const void*) = nullptr;
    double (*signal_hf)(const void*) = nullptr;
    double (*signal_lf)(const void*) = nullptr;
    bool (*squelch_on)(const void*) = nullptr;
    void (*set_current)(void*) = nullptr;
    float (*knob_volume)(const void*) = nullptr;
} operations;
double (*lua_value)(lua_State*, int) = nullptr;
bool operations_ready = false;
std::once_flag operations_initialized;

void initialize_operations() {
    if (!host_ready) return;
    lua_value = lua_symbol<decltype(lua_value)>(GetModuleHandleW(L"lua.dll"), "lua_tonumber");
#define OP_BIND(field) operations.field = native_symbol<decltype(operations.field)>(ops_pins::field)
    OP_BIND(set_gain); OP_BIND(get_gain); OP_BIND(select); OP_BIND(reset); OP_BIND(menu);
    OP_BIND(squelch_present); OP_BIND(has_squelch); OP_BIND(frequency); OP_BIND(modulation);
    OP_BIND(received); OP_BIND(signal_hf); OP_BIND(signal_lf); OP_BIND(squelch_on);
    OP_BIND(set_current); OP_BIND(knob_volume);
#undef OP_BIND
    operations_ready = lua_value && operations.set_gain && operations.get_gain && operations.select &&
        operations.reset && operations.menu && operations.squelch_present && operations.has_squelch &&
        operations.frequency && operations.modulation && operations.received && operations.signal_hf && operations.signal_lf && operations.squelch_on && operations.set_current && operations.knob_volume;
}
struct SignalObservation { double hz = 0, hf = 0, lf = 0, gain = 0, knob = 0; int modulation = -1; bool received = false, squelch_on = false, on = false; };
struct OperationResult {
    Status status = Status::version_refused;
    bool dispatched = false;
    bool squelch_present = false;
    std::array<SignalObservation, 3> radios{};
};
OperationResult perform(void* self, Operation operation, unsigned int id, double gain) {
    OperationResult out;
    if (!operations_ready || faulted.load()) return out;
    const auto graph = inspect(reads, self, true);
    out.status = graph.status;
    if (graph.status != Status::observed || !graph.all_registered) return out;
    void* context = reads.context(self);
    if (operation == Operation::configure_squelch) {
        if (graph.caller_id != 17 && graph.caller_id != 18 && graph.caller_id != 24) { out.status = Status::wrong_caller; return out; }
        operations.squelch_present(self, true);
        out.squelch_present = operations.has_squelch(self);
        out.dispatched = out.squelch_present;
    } else {
        if (graph.caller_id != 19) { out.status = Status::wrong_caller; return out; }
        if (operation == Operation::gain) {
            if (id != 17 && id != 18 && id != 24) { out.status = Status::wrong_id; return out; }
            double bounded = 0;
            if (!ah6l::radio::unit_value(gain, bounded)) { out.status = Status::bad_readback; return out; }
            operations.set_gain(reads.communicator(reads.device(context, id)), static_cast<float>(bounded));
            out.dispatched = true;
        } else if (operation == Operation::select) {
            void* intercom = reads.device(context, 16);
            if (id == 0) operations.reset(intercom);
            else if (id == 17 || id == 18 || id == 24) {
                void* communicator=reads.communicator(reads.device(context,id));
                operations.select(intercom,communicator);operations.set_current(communicator);
            }
            else { out.status = Status::wrong_id; return out; }
            out.dispatched = true;
        } else if (operation == Operation::menu) {
            operations.menu(reads.device(context, 16), true); out.dispatched = true;
        }
    }
    for (std::size_t i = 0; i < out.radios.size(); ++i) {
        const unsigned int device_id = i==2 ? 24u : static_cast<unsigned int>(17+i);
        void* receiver = reads.communicator(reads.device(context, device_id));
        auto& radio = out.radios[i];
        radio.hz = operations.frequency(receiver); radio.modulation = operations.modulation(receiver);
        radio.gain = operations.get_gain(receiver); radio.received = operations.received(receiver);
        radio.hf = operations.signal_hf(receiver); radio.lf = operations.signal_lf(receiver);
        radio.squelch_on = operations.squelch_on(receiver);
        radio.on=reads.communicator_on(receiver);radio.knob=operations.knob_volume(reads.device(context,device_id));
        if (!std::isfinite(radio.hz) || !std::isfinite(radio.gain) || !std::isfinite(radio.hf) || !std::isfinite(radio.lf) || !std::isfinite(radio.knob))
            out.status = Status::bad_readback;
    }
    return out;
}
OperationResult guarded_operation(void* self, Operation operation, unsigned int id, double gain) noexcept {
    __try { return perform(self, operation, id, gain); }
    __except (EXCEPTION_EXECUTE_HANDLER) { faulted = true; OperationResult out; out.status = Status::native_fault; return out; }
}
int dispatch_operation(lua_State* state, Operation operation) {
    unsigned int id = 0; double gain = 0;
    bool valid = operations_ready;
    if (operation == Operation::gain || operation == Operation::select) {
        const double value = lua.type(state, 1) == 3 && lua_value ? lua_value(state, 1) : -1;
        valid = valid && (value == 0 || value == 17 || value == 18 || value == 24);
        if (valid) id = static_cast<unsigned int>(value);
    }
    if (operation == Operation::gain) {
        valid = valid && lua.type(state, 2) == 3;
        if (valid) { gain = lua_value(state, 2); valid = std::isfinite(gain); }
    }
    OperationResult out;
    if (valid) {
        const int top = lua.gettop(state);
        lua.string(state, "____self_device_handle"); lua.rawget(state, -10000);
        void* self = lua.type(state, -1) == 2 ? lua.userdata(state, -1) : nullptr;
        lua.settop(state, top);
        out = guarded_operation(self, operation, id, gain);
    }
    lua.table(state, 0, 16);
    lua.string(state, status_name(out.status)); lua.field(state, -2, "status");
    boolean(state, "dispatched", out.dispatched);
    boolean(state, "squelch_present", out.squelch_present);
    boolean(state, "native_audio_validated", false);
    const char* names[3][7] = {{"radio1_actual_hz","radio1_hf","radio1_lf","radio1_gain","radio1_modulation","radio1_received","radio1_squelch"},
        {"radio2_actual_hz","radio2_hf","radio2_lf","radio2_gain","radio2_modulation","radio2_received","radio2_squelch"},
        {"radio3_actual_hz","radio3_hf","radio3_lf","radio3_gain","radio3_modulation","radio3_received","radio3_squelch"}};
    for (std::size_t i = 0; i < out.radios.size(); ++i) {
        const auto& radio = out.radios[i];
        number(state,names[i][0],radio.hz); number(state,names[i][1],radio.hf); number(state,names[i][2],radio.lf);
        number(state,names[i][3],radio.gain); number(state,names[i][4],radio.modulation); boolean(state,names[i][5],radio.received);
        boolean(state,names[i][6],radio.squelch_on);
        number(state,i==0 ? "radio1_knob" : i==1 ? "radio2_knob" : "radio3_knob",radio.knob);
        boolean(state,i==0 ? "radio1_on" : i==1 ? "radio2_on" : "radio3_on",radio.on);
    }
    return 1;
}
int configure_squelch(lua_State* state) { return dispatch_operation(state, Operation::configure_squelch); }
int monitor_gain(lua_State* state) { return dispatch_operation(state, Operation::gain); }
int select_radio(lua_State* state) { return dispatch_operation(state, Operation::select); }
int open_menu(lua_State* state) { return dispatch_operation(state, Operation::menu); }
int read_signals(lua_State* state) { return dispatch_operation(state, Operation::signals); }
}

extern "C" __declspec(dllexport) int luaopen_AH6LRadioOps(lua_State* state) {
    if (luaopen_AH6LRadioProbe(state) != 1) return 0;
    try { std::call_once(operations_initialized, initialize_operations); } catch (...) { return 0; }
    lua.closure(state,configure_squelch,0);lua.field(state,-2,"configure_self_squelch");
    lua.closure(state,monitor_gain,0);lua.field(state,-2,"set_monitor_gain");
    lua.closure(state,select_radio,0);lua.field(state,-2,"select_radio");
    lua.closure(state,open_menu,0);lua.field(state,-2,"open_menu");
    lua.closure(state,read_signals,0);lua.field(state,-2,"read_signals");
    boolean(state,"read_only",false);boolean(state,"version_gate",operations_ready);
    boolean(state,"has_PTT_API",false);
    number(state,"radio3_device_id",24);
    return 1;
}
