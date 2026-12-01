// SPDX-License-Identifier: GPL-3.0-only
// A single source-built native avDevice lifecycle probe. No sensor/weapon code.
// Uses the GPL DCS-Avionics declarations; see upstream LICENSE and native/README.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <bcrypt.h>
#include <array>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <vector>
#include <string>
#include <mutex>
#include "DCS/DCS.h"
#include "ProbeBuild.h"
#pragma comment(lib,"bcrypt.lib")

static_assert(sizeof(cockpit::avDevice)==0x98, "Reviewed avDevice layout changed");
static_assert(sizeof(Common::Factory)==0x20, "Reviewed factory layout changed");
static_assert(sizeof(Common::FactoryManager)==0x50, "Reviewed registry layout changed");

// Optional profile-local logs for the integrated experimental MFD. Early
// module-registration events retain the build log until the Lua device exists.
static std::array<std::atomic<const wchar_t*>,6> runtime_logs{};
static std::array<std::wstring,6> runtime_log_storage;
static bool runtime_logs_configured=false;
static std::mutex startup_log_mutex;
static std::array<std::array<char,320>,64> startup_log_events{};
static unsigned startup_log_count=0;
static void flush_startup_log();
static const wchar_t* probe_log_path(unsigned index,const wchar_t* fallback) noexcept {
    const auto p=runtime_logs[index].load();return p?p:fallback;
}
static void set_native_log_directory(const char* utf8) {
    if(runtime_logs_configured || !utf8)return;
    const int n=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,utf8,-1,nullptr,0);
    if(n<2 || n>32000)return;
    std::wstring path(size_t(n),L'\0');
    if(!MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,utf8,-1,path.data(),n))return;
    path.resize(size_t(n-1));if(path.back()!=L'/' && path.back()!=L'\\')path+=L'\\';
    const wchar_t* names[]={L"AH6LTGP_Native.log",L"AH6LTGP_CameraPose.jsonl",L"AH6LTGP_GroundLock.jsonl",L"AH6LTGP_LaserSpot.jsonl",L"AH6LTGP_Display.jsonl",L"AH6LTGP_Compass.jsonl"};
    static_assert(std::size(names)==runtime_logs.size());
    for(unsigned i=0;i<runtime_logs.size();++i){runtime_log_storage[i]=path+names[i];runtime_logs[i]=runtime_log_storage[i].c_str();}
    runtime_logs_configured=true;
    flush_startup_log();
}

static void flush_startup_log() {
    std::lock_guard<std::mutex> guard(startup_log_mutex);
    const auto path=runtime_logs[0].load();if(!path)return;
    HANDLE f=CreateFileW(path,FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,nullptr,
                         OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(f==INVALID_HANDLE_VALUE)return;
    for(unsigned i=0;i<startup_log_count;++i){const auto& line=startup_log_events[i];DWORD written=0;WriteFile(f,line.data(),DWORD(std::strlen(line.data())),&written,nullptr);}
    CloseHandle(f);startup_log_count=0;
}

static void record(const char* event, const void* object=nullptr, unsigned value=0) noexcept {
    char text[320];int n=std::snprintf(text,sizeof(text),"%llu %s object=%p value=%u\r\n",
                                     GetTickCount64(),event,object,value);
#ifdef AH6LCOCKPIT_MFD
    // Installed DLLs must never append startup events to preserved build/test
    // artifacts. Buffer until this aircraft's Lua state supplies lfs.writedir.
    if(!runtime_logs[0].load()) {
        std::lock_guard<std::mutex> guard(startup_log_mutex);
        if(!runtime_logs[0].load()) {
            if(n>0 && n<sizeof(text) && startup_log_count<startup_log_events.size())
                std::memcpy(startup_log_events[startup_log_count++].data(),text,size_t(n)+1);
            return;
        }
    }
#endif
    HANDLE f=CreateFileW(probe_log_path(0,PROBE_LOG),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,nullptr,
                         OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(f==INVALID_HANDLE_VALUE)return;
    DWORD written=0;if(n>0 && n<sizeof(text))WriteFile(f,text,DWORD(n),&written,nullptr);
    CloseHandle(f);
}

static bool matches_installed_binary(const wchar_t* name, const char* expected) {
    HMODULE module=GetModuleHandleW(name);
    wchar_t path[32768];if(!module || !GetModuleFileNameW(module,path,32768))return false;
    HANDLE file=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_DELETE,nullptr,OPEN_EXISTING,FILE_FLAG_SEQUENTIAL_SCAN,nullptr);
    if(file==INVALID_HANDLE_VALUE)return false;
    BCRYPT_ALG_HANDLE provider=nullptr;BCRYPT_HASH_HANDLE hash=nullptr;
    bool ok=BCryptOpenAlgorithmProvider(&provider,BCRYPT_SHA256_ALGORITHM,nullptr,0)>=0;
    DWORD object_size=0,received=0;
    if(ok)ok=BCryptGetProperty(provider,BCRYPT_OBJECT_LENGTH,reinterpret_cast<PUCHAR>(&object_size),sizeof(object_size),&received,0)>=0;
    std::vector<unsigned char> object(object_size);
    if(ok)ok=BCryptCreateHash(provider,&hash,object.data(),object_size,nullptr,0,0)>=0;
    unsigned char buffer[65536];DWORD count=0;
    while(ok) {
        if(!ReadFile(file,buffer,sizeof(buffer),&count,nullptr)){ok=false;break;}
        if(!count)break;
        ok=BCryptHashData(hash,buffer,count,0)>=0;
    }
    unsigned char digest[32];
    if(ok)ok=BCryptFinishHash(hash,digest,sizeof(digest),0)>=0;
    if(hash)BCryptDestroyHash(hash);if(provider)BCryptCloseAlgorithmProvider(provider,0);CloseHandle(file);
    char hex[65]={};
    if(ok)for(unsigned i=0;i<32;++i)std::snprintf(hex+2*i,3,"%02x",digest[i]);
    return ok && std::strcmp(hex,expected)==0;
}

#ifndef AH6LPROBE_SUPPORT_ONLY
static std::atomic<unsigned> updates{0};
class AH6LNativeProbeDevice final : public cockpit::avDevice {
public:
    AH6LNativeProbeDevice(){
        updates=0;
        record("device_constructed",this);
        // Observe real native construction, without writing guessed fields.
        record("native_constructor_state",this,
               L==nullptr && timer==nullptr && update_handler_ptr==nullptr &&
               !init_script_from_mission && !has_script_file && !active && set_command==-1);
    }
    ~AH6LNativeProbeDevice() override {record("device_destroyed",this);}
    void initialize(unsigned char id,const ed::string& name,const ed::string& script) override {
        record("initialize_enter",this,id);
        cockpit::avDevice::initialize(id,name,script);
        record("base_initialize_complete",this,ID());
        make_default_activity(0.1);
        record("initialize_complete",this,ID());
    }
    void post_initialize() override {
        cockpit::avDevice::post_initialize();record("post_initialize",this,ID());
    }
    void update() override {
        unsigned n=++updates;if(n==1 || n==10 || n==100)record("update",this,n);
    }
    void release() override {
        record("release_enter",this,ID());cockpit::avDevice::release();record("release_complete",this);
    }
};

// Same public registration mechanism, but only our own avDevice type. No RWR,
// donor class, avLuaDevice failure handling or ccIndicator storage is borrowed.
class ProbeFactory final : public Common::StandardFactory<AH6LNativeProbeDevice> {
public:
    ~ProbeFactory() override {record("factory_destroyed",this);}
};

class ProbeRegistration final {
    ProbeFactory* factory=nullptr;
    Common::FactoryManager* registry=nullptr;
public:
    ProbeRegistration(){
        factory=new ProbeFactory();factory->AddReference();
        getRegistry(&registry);if(registry){registry->add(factory);record("factory_registered");}
    }
    ~ProbeRegistration() {
        record("factory_unregister_enter",factory);
        Common::FactoryManager* current=nullptr;getRegistry(&current);
        if(current && current==registry){current->removeFactory(factory);record("factory_removed");}
        else record("factory_registry_unavailable",factory);
        factory->Release();record("factory_owner_released");
    }
};

extern "C" __declspec(dllexport) void ed_module_initialize() {
    static bool once=false;if(once)return;once=true;
    record("entry");
    if(!matches_installed_binary(L"CockpitBase.dll",PROBE_COCKPIT_SHA256) ||
       !matches_installed_binary(L"edCore.dll",PROBE_CORE_SHA256) ||
       !matches_installed_binary(L"lua.dll",PROBE_LUA_SHA256)) {
        record("REFUSED_unverified_binary_version");return;
    }
    record("binary_version_gate_passed");
    static ProbeRegistration factory;
}
#endif
