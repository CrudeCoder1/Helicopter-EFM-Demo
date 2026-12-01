// SPDX-License-Identifier: GPL-3.0-only
// Original stock-radio ADF boundary; legacy genAvi bridge is NOT changed.
// Reuse our exact-build resolver, not private context/receiver-order assumptions.
#define AH6L_THREE_RADIO_RUNTIME
#include "../Radio/native_probe.cpp"
#include "SignalPolicy.h"
#include "StockADFBuild.h"
#include <map>

namespace {
// Read-only native-container ABI view, separately pinned to the exact wRadio
// image. No container/native object is created, modified, copied or destroyed.
using Received = std::map<const void*, double>;
static_assert(_ITERATOR_DEBUG_LEVEL == 0 && sizeof(Received) == 16);
struct alignas(16) Transform { float value[16]{}; };
struct ADFReads {
    void* (*receiver)(const void*) = nullptr;
    double (*frequency)(const void*) = nullptr;
    int (*modulation)(const void*) = nullptr;
    bool (*on)(const void*) = nullptr;
    const Received& (*signals)(const void*) = nullptr;
    unsigned long long (*flags)(const void*) = nullptr;
    double (*noise)(const void*) = nullptr;
    void* (*position)(const void*, void*) = nullptr;
} adf;
double (*adf_value)(lua_State*, int) = nullptr;
HMODULE wradio = nullptr;
bool adf_ready = false;
std::once_flag adf_initialized;
template<class T> T wradio_symbol(const probe_pins::Symbol& pin) {
    const auto entry = GetProcAddress(wradio, pin.name);
    const auto expected = reinterpret_cast<const unsigned char*>(wradio) + pin.rva;
    if (reinterpret_cast<const void*>(entry) != expected || std::memcmp(expected,pin.prefix,sizeof(pin.prefix)) != 0) return nullptr;
    return reinterpret_cast<T>(entry);
}
void initialize_adf() {
    adf_value = lua_symbol<decltype(adf_value)>(GetModuleHandleW(L"lua.dll"),"lua_tonumber");
    if (!host_ready) return;
    wradio = GetModuleHandleW(L"wRadio.dll");
    if (!binary_matches(wradio, adf_pins::wradio_sha256)) return;
    adf.receiver = native_symbol<decltype(adf.receiver)>(adf_pins::receiver);
#define ADF_BIND(field) adf.field = wradio_symbol<decltype(adf.field)>(adf_pins::field)
    ADF_BIND(frequency); ADF_BIND(modulation); ADF_BIND(on); ADF_BIND(signals);
    ADF_BIND(flags); ADF_BIND(noise); ADF_BIND(position);
#undef ADF_BIND
    adf_ready = adf_value && adf.receiver && adf.frequency && adf.modulation && adf.on &&
        adf.signals && adf.flags && adf.noise && adf.position;
}
bool location(const void* device, double& x, double& z) {
    Transform result;
    if (adf.position(device,&result) != &result) return false;
    for (float value : result.value) if (!std::isfinite(value)) return false;
    if (std::abs(result.value[3])>.001f || std::abs(result.value[7])>.001f ||
        std::abs(result.value[11])>.001f || std::abs(result.value[15]-1)>.001f) return false;
    x=result.value[12]; z=result.value[14]; return ah6l_adf::point(x,z);
}
struct Sample {
    ah6l_adf::Choice choice;
    const char* topology_status = "UNQUALIFIED_HOST_VERSION";
    int caller_id = -1, registry_index = -1, radio_id = 18;
    std::size_t admitted = 0;
    double actual_hz = 0, noise = 0, receiver_x = 0, receiver_z = 0;
    bool registered = false;
};
Sample receive(void* self,double hz,int modulation,double own_x,double own_z,int radio_id) {
    Sample out; out.radio_id=radio_id;out.choice.reason="RECEIVER MISMATCH";
    if (!self || reads.kind(self)!=Kind::lua_device) return out;
    out.caller_id=reads.id(self);
    if (out.caller_id!=13 && out.caller_id!=19) return out;
    void* context=reads.context(self);
    if (!context || reads.binding_context()!=context || reads.device(context,static_cast<unsigned>(out.caller_id))!=self) return out;
    // The ordinary panel supplies the already-qualified topology anchor. Caller
    // 13 is separately checked above; no change to NativeTopology's caller gate.
    const auto graph=inspect(reads,reads.device(context,19),true);
    out.topology_status=status_name(graph.status);
    if (graph.status!=Status::observed || !graph.all_registered) return out;
    const auto& radio=graph.radios[radio_id==24 ? 2 : 1];
    out.registered=radio.registry_matches;out.registry_index=radio.registry_index;
    const void* communicator=reads.communicator(reads.device(context,static_cast<unsigned>(radio_id)));
    if (std::abs(reads.commanded_hz(communicator)-hz)>1) return out;
    const void* rx=adf.receiver(communicator);if (!rx) return out;
    if (!reads.communicator_on(communicator) || !adf.on(rx)) { out.choice.reason="RADIO OFF";return out; }
    out.actual_hz=adf.frequency(rx);
    if (!std::isfinite(out.actual_hz) || std::abs(out.actual_hz-hz)>12500 || adf.modulation(rx)!=modulation) return out;
    if (!location(rx,out.receiver_x,out.receiver_z) ||
        (out.receiver_x-own_x)*(out.receiver_x-own_x)+(out.receiver_z-own_z)*(out.receiver_z-own_z)>2500) return out;
    const auto& incoming=adf.signals(rx);out.admitted=incoming.size();
    if (out.admitted>ah6l_adf::maximumSignals) { out.choice.reason="SIGNAL LIMIT";return out; }
    ah6l_adf::Signal values[ah6l_adf::maximumSignals]{};std::size_t used=0,visited=0;
    for (const auto& entry : incoming) {
        if (++visited>ah6l_adf::maximumSignals) { out.choice.reason="SIGNAL LIMIT";return out; }
        const void* tx=entry.first;if (!tx) continue;
        auto& signal=values[used];if (!location(tx,signal.x,signal.z)) continue;
        signal.frequency=adf.frequency(tx);signal.modulation=adf.modulation(tx);signal.on=adf.on(tx);
        signal.flags=adf.flags(tx);signal.amplitude=entry.second;++used;
    }
    if (visited!=out.admitted) { out.choice.reason="SIGNAL LIMIT";return out; }
    out.noise=adf.noise(rx);
    out.choice=ah6l_adf::choose(values,used,out.receiver_x,out.receiver_z,hz,modulation,out.noise,radio_id==24 ? 30e6 : 108e6);
    return out;
}
Sample guarded_receive(void* self,double hz,int modulation,double x,double z,int radio_id) noexcept {
    __try { return receive(self,hz,modulation,x,z,radio_id); }
    __except(EXCEPTION_EXECUTE_HANDLER) { faulted=true;Sample out;out.choice.reason="BACKEND FAULT";return out; }
}
int sample_stock(lua_State* state) {
    Sample out;out.choice.reason="BACKEND UNAVAILABLE";
    double args[4]{};bool valid=adf_value!=nullptr;
    for (int i=0;i<4;++i) {
        valid=valid && lua.type(state,i+1)==3;
        if (valid) { args[i]=adf_value(state,i+1);valid=std::isfinite(args[i]); }
    }
    int radio_id=18;
    if (lua.type(state,5)==3 && adf_value) {
        const double requested=adf_value(state,5);valid=valid && (requested==18 || requested==24);
        if(valid)radio_id=static_cast<int>(requested);
    } else valid=valid && (lua.type(state,5)==-1 || lua.type(state,5)==0);
    out.radio_id=radio_id;
    valid=valid && args[0]>=(radio_id==24 ? 30e6 : 108e6) && args[0]<400e6 && (args[1]==0 || args[1]==1) && ah6l_adf::point(args[2],args[3]);
    if (!valid) out.choice.reason="INVALID DATA";
    else if (faulted.load()) out.choice.reason="BACKEND FAULT";
    else if (adf_ready) {
        const int top=lua.gettop(state);lua.string(state,"____self_device_handle");lua.rawget(state,-10000);
        void* self=lua.type(state,-1)==2 ? lua.userdata(state,-1) : nullptr;lua.settop(state,top);
        out=guarded_receive(self,args[0],static_cast<int>(args[1]),args[2],args[3],radio_id);
    }
    lua.table(state,0,14);number(state,"valid",out.choice.valid ? 1 : 0);
    number(state,"gridBearing",out.choice.bearing);number(state,"quality",out.choice.quality);
    lua.string(state,out.choice.reason);lua.field(state,-2,"reason");
    lua.string(state,out.topology_status);lua.field(state,-2,"topology_status");
    number(state,"caller_id",out.caller_id);number(state,"radio_device_id",out.radio_id);number(state,"registry_index",out.registry_index);
    boolean(state,"registry_matches",out.registered);number(state,"admitted_signals",static_cast<double>(out.admitted));
    number(state,"actual_hz",out.actual_hz);number(state,"noise",out.noise);
    number(state,"receiver_x",out.receiver_x);number(state,"receiver_z",out.receiver_z);
    return 1;
}
}
extern "C" __declspec(dllexport) int luaopen_AH6LStockADF(lua_State* state) {
    if (luaopen_AH6LRadioProbe(state)!=1) return 0;
    try { std::call_once(adf_initialized,initialize_adf); } catch (...) { return 0; }
    lua.closure(state,sample_stock,0);lua.field(state,-2,"sample");
    boolean(state,"version_gate",adf_ready);boolean(state,"read_only",true);number(state,"version",1);
    boolean(state,"radio3_ADF",true);
    return 1;
}
