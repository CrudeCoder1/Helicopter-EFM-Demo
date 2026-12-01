// SPDX-License-Identifier: GPL-3.0-only
// Original read-only Lua module. No factory classes, native mutation, or hooks.
#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <bcrypt.h>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <vector>
#include "NativeTopology.h"
#include "NativeProbeBuild.h"
#pragma comment(lib, "bcrypt.lib")

struct lua_State;
namespace {
using namespace ah6l::radio::topology;
using LuaFunction = int (*)(lua_State*);
struct LuaAPI {
    int (*gettop)(lua_State*) = nullptr;
    void (*settop)(lua_State*, int) = nullptr;
    void (*string)(lua_State*, const char*) = nullptr;
    void (*rawget)(lua_State*, int) = nullptr;
    int (*type)(lua_State*, int) = nullptr;
    void* (*userdata)(lua_State*, int) = nullptr;
    void (*table)(lua_State*, int, int) = nullptr;
    void (*boolean)(lua_State*, int) = nullptr;
    void (*number)(lua_State*, double) = nullptr;
    void (*closure)(lua_State*, LuaFunction, int) = nullptr;
    void (*field)(lua_State*, int, const char*) = nullptr;
} lua;
Reads reads;
HMODULE cockpit = nullptr;
bool lua_ready = false;
bool host_ready = false;
std::once_flag initialized;
std::atomic<bool> faulted{false};

// Exact-file compatibility gate, not a security claim about a modified process.
bool binary_matches(HMODULE module, const char* expected) {
    wchar_t path[32768];
    const DWORD length = module ? GetModuleFileNameW(module, path, 32768) : 0;
    if (!length || length >= 32768) return false;
    HANDLE file = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE,
        nullptr, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (file == INVALID_HANDLE_VALUE) return false;
    BCRYPT_ALG_HANDLE provider = nullptr;
    BCRYPT_HASH_HANDLE hash = nullptr;
    bool ok = BCryptOpenAlgorithmProvider(&provider, BCRYPT_SHA256_ALGORITHM, nullptr, 0) >= 0;
    DWORD size = 0, received = 0;
    if (ok) ok = BCryptGetProperty(provider, BCRYPT_OBJECT_LENGTH,
        reinterpret_cast<PUCHAR>(&size), sizeof(size), &received, 0) >= 0 && size <= 65536;
    std::vector<unsigned char> object;
    // Allocation failure must not leave open file/provider handles.
    try { if (ok) object.resize(size); } catch (...) { ok = false; }
    if (ok) ok = BCryptCreateHash(provider, &hash, object.data(), size, nullptr, 0, 0) >= 0;
    unsigned char buffer[65536];
    DWORD count = 0;
    while (ok) {
        if (!ReadFile(file, buffer, sizeof(buffer), &count, nullptr)) { ok = false; break; }
        if (!count) break;
        ok = BCryptHashData(hash, buffer, count, 0) >= 0;
    }
    unsigned char digest[32]{};
    if (ok) ok = BCryptFinishHash(hash, digest, sizeof(digest), 0) >= 0;
    if (hash) BCryptDestroyHash(hash);
    if (provider) BCryptCloseAlgorithmProvider(provider, 0);
    CloseHandle(file);
    char text[65]{};
    if (ok) for (unsigned int i = 0; i < 32; ++i) std::snprintf(text + i*2, 3, "%02x", digest[i]);
    return ok && std::strcmp(text, expected) == 0;
}
template<class T> T lua_symbol(HMODULE module, const char* name) {
    return reinterpret_cast<T>(GetProcAddress(module, name));
}
template<class T> T native_symbol(const probe_pins::Symbol& pin) {
    const auto entry = GetProcAddress(cockpit, pin.name);
    const auto expected = reinterpret_cast<const unsigned char*>(cockpit) + pin.rva;
    if (reinterpret_cast<const void*>(entry) != expected ||
        std::memcmp(expected, pin.prefix, sizeof(pin.prefix)) != 0) return nullptr;
    return reinterpret_cast<T>(entry);
}
Kind classify(const void* object) {
    if (!object || reinterpret_cast<std::uintptr_t>(object) % alignof(void*) != 0) return Kind::unknown;
    MEMORY_BASIC_INFORMATION info{};
    if (!VirtualQuery(object, &info, sizeof(info)) || info.State != MEM_COMMIT ||
        (info.Protect & (PAGE_GUARD | PAGE_NOACCESS)) != 0) return Kind::unknown;
    const auto start = reinterpret_cast<std::uintptr_t>(object);
    const auto region = reinterpret_cast<std::uintptr_t>(info.BaseAddress);
    if (start < region || info.RegionSize < sizeof(void*) || start-region > info.RegionSize-sizeof(void*))
        return Kind::unknown;
    const void* vtable = nullptr;
    std::memcpy(&vtable, object, sizeof(vtable)); // SEH boundary surrounds inspect().
    const auto base = reinterpret_cast<const unsigned char*>(cockpit);
    if (vtable == base + probe_pins::lua_device_vtable) return Kind::lua_device;
    if (vtable == base + probe_pins::intercom_vtable) return Kind::intercom;
    if (vtable == base + probe_pins::radio_vtable) return Kind::radio;
    if (vtable == base + probe_pins::communicator_vtable) return Kind::communicator;
    return Kind::unknown;
}
void initialize() {
    const auto module = GetModuleHandleW(L"lua.dll");
    if (!binary_matches(module, probe_pins::lua_sha256)) return;
#define LUA_BIND(field, symbol) lua.field = lua_symbol<decltype(lua.field)>(module, symbol)
    LUA_BIND(gettop, "lua_gettop"); LUA_BIND(settop, "lua_settop");
    LUA_BIND(string, "lua_pushstring"); LUA_BIND(rawget, "lua_rawget");
    LUA_BIND(type, "lua_type"); LUA_BIND(userdata, "lua_touserdata");
    LUA_BIND(table, "lua_createtable"); LUA_BIND(boolean, "lua_pushboolean");
    LUA_BIND(number, "lua_pushnumber"); LUA_BIND(closure, "lua_pushcclosure");
    LUA_BIND(field, "lua_setfield");
#undef LUA_BIND
    lua_ready = lua.gettop && lua.settop && lua.string && lua.rawget && lua.type &&
        lua.userdata && lua.table && lua.boolean && lua.number && lua.closure && lua.field;
    if (!lua_ready) return;
    cockpit = GetModuleHandleW(L"CockpitBase.dll");
    if (!binary_matches(cockpit, probe_pins::cockpit_sha256)) return;
    reads.kind = classify;
#define READ_BIND(field) reads.field = native_symbol<decltype(reads.field)>(probe_pins::field)
    READ_BIND(context); READ_BIND(binding_context); READ_BIND(device); READ_BIND(id);
    READ_BIND(communicator); READ_BIND(commanded_hz); READ_BIND(communicator_on);
    READ_BIND(radio_index); READ_BIND(receiver_by_index); READ_BIND(receiver_count);
#undef READ_BIND
    host_ready = reads.complete();
}
Observation guarded_inspect(void* self) noexcept {
    // No C++ objects requiring unwinding inside the SEH function.
    __try {
#ifdef AH6L_THREE_RADIO_RUNTIME
        return inspect(reads, self, true);
#else
        return inspect(reads, self);
#endif
    }
    __except (EXCEPTION_EXECUTE_HANDLER) {
        faulted = true;
        Observation out; out.status = Status::native_fault; return out;
    }
}
void boolean(lua_State* state, const char* key, bool value) {
    lua.boolean(state, value ? 1 : 0); lua.field(state, -2, key);
}
void number(lua_State* state, const char* key, double value) {
    lua.number(state, value); lua.field(state, -2, key);
}
int snapshot(lua_State* state) {
    Observation out;
    if (!host_ready) out.status = Status::version_refused;
    else if (faulted.load()) out.status = Status::native_fault;
    else {
        const int top = lua.gettop(state);
        // Engine-owned avDevice::register_in_script stores the PRIMARY pointer
        // here as light userdata. No link-string parser, -0x20 adjustment or
        // context-container offset appears in this module.
        lua.string(state, "____self_device_handle");
        lua.rawget(state, -10000); // Pinned Lua 5.1 LUA_REGISTRYINDEX.
        void* self = lua.type(state, -1) == 2 ? lua.userdata(state, -1) : nullptr;
        lua.settop(state, top);
        out = guarded_inspect(self);
    }
    lua.table(state, 0, 18);
    lua.string(state, status_name(out.status)); lua.field(state, -2, "status");
    boolean(state, "topology_observed", out.status == Status::observed);
    boolean(state, "version_gate", host_ready);
    boolean(state, "all_registered", out.all_registered);
    boolean(state, "native_audio_validated", false);
    number(state, "caller_id", out.caller_id);
    number(state, "receiver_id_upper_bound", out.receiver_id_upper_bound);
    number(state, "radio1_hz", out.radios[0].commanded_hz);
    number(state, "radio2_hz", out.radios[1].commanded_hz);
    boolean(state, "radio1_on", out.radios[0].communicator_on);
    boolean(state, "radio2_on", out.radios[1].communicator_on);
    number(state, "radio1_registry_index", out.radios[0].registry_index);
    number(state, "radio2_registry_index", out.radios[1].registry_index);
    boolean(state, "radio1_registry_matches", out.radios[0].registry_matches);
    boolean(state, "radio2_registry_matches", out.radios[1].registry_matches);
    number(state,"radio3_hz",out.radios[2].commanded_hz);
    boolean(state,"radio3_on",out.radios[2].communicator_on);
    number(state,"radio3_registry_index",out.radios[2].registry_index);
    boolean(state,"radio3_registry_matches",out.radios[2].registry_matches);
    return 1;
}
} // namespace

extern "C" __declspec(dllexport) int luaopen_AH6LRadioProbe(lua_State* state) {
    try { std::call_once(initialized, initialize); } catch (...) { return 0; }
    if (!lua_ready) return 0; // Do not call an unqualified Lua ABI.
    lua.table(state, 0, 4);
    lua.closure(state, snapshot, 0); lua.field(state, -2, "snapshot");
    boolean(state, "read_only", true);
    boolean(state, "version_gate", host_ready);
    number(state, "version", 1);
    return 1;
}
