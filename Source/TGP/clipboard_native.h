// SPDX-License-Identifier: GPL-3.0-only
// Candidate-only read-only hover snapshot for the EXACT CockpitBase reviewed by clipboard_audit.
// Never patches DCS, synthesizes mouse input, polls keys, or logs clipboard text.
#pragma once
#include <string>
#pragma comment(lib,"user32.lib")
class IcClickable;
namespace cockpit {
__declspec(dllimport) IcClickable* instance();
class ccMouseHandler {public:bool cursorIsVisible()const;bool isVisible()const;};
}
namespace ah6lclipboard {
template<class T> bool read(const void* base,size_t offset,T& value){
    if(!base)return false;
    SIZE_T size=0;
    return ReadProcessMemory(GetCurrentProcess(),reinterpret_cast<const unsigned char*>(base)+offset,
        &value,sizeof(value),&size)&&size==sizeof(value);
}
inline cockpit::clickableElementData* hovered(){
    auto* clickable=cockpit::instance();if(!clickable)return nullptr;
    cockpit::ccMouseHandler* mouse=nullptr;void* owner=nullptr;
    cockpit::clickableElementData* point=nullptr;cockpit::clickableElementData* confirm=nullptr;
    // Singleton construction returns Clickable + 0x78 as IcClickable. Native
    // mouse getter reads [mouse+0x68]->0xd8; native draw path reads the mouse
    // pointer from IcClickable+0x98. Both chains must describe the same owner.
    if(!read(clickable,0x98,mouse)||!mouse||!read(mouse,0x68,owner)||
        owner!=reinterpret_cast<unsigned char*>(clickable)-0x78)return nullptr;
    if(!mouse->cursorIsVisible()||!mouse->isVisible())return nullptr;
    if(!read(owner,0xd8,point)||!point||!read(owner,0xd8,confirm)||confirm!=point)return nullptr;
    return point;
}
inline bool foreground(){
    HWND window=GetForegroundWindow();DWORD process=0;
    return window&&GetWindowThreadProcessId(window,&process)&&process==GetCurrentProcessId();
}
inline bool text(std::string& result){
    // Unicode plain text only, bounded and NUL-terminated. No retries, clipboard
    // writes, files, shells, arbitrary Lua, or background clipboard inspection.
    if(!OpenClipboard(nullptr))return false;
    HANDLE handle=GetClipboardData(CF_UNICODETEXT);bool ok=false;
    if(handle){
        const SIZE_T bytes=GlobalSize(handle);
        if(bytes>=sizeof(wchar_t)&&bytes<=8194){
            auto* value=static_cast<const wchar_t*>(GlobalLock(handle));
            if(value){
                size_t count=0;while(count<bytes/sizeof(wchar_t)&&value[count])++count;
                if(count>0&&count<bytes/sizeof(wchar_t)){
                    const int size=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,value,int(count),nullptr,0,nullptr,nullptr);
                    if(size>0&&size<=4096){
                        result.resize(size);
                        ok=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,value,int(count),result.data(),size,nullptr,nullptr)==size;
                    }
                }
                GlobalUnlock(handle);
            }
        }
    }
    CloseClipboard();return ok;
}
class Paste {
    bool down=false;
public:
    void command(float value,lua_State* L,cockpit::ccCockpitContext* context){
        if(value==0){down=false;return;}
        if(value!=1||down)return;
        down=true;if(!L||!context||!foreground())return;
        const int top=lua_gettop(L);
        lua_getglobal(L,"AH6L_CLIPBOARD_ENABLED");
        const bool enabled=lua_isboolean(L,-1)&&lua_toboolean(L,-1)!=0;
        lua_settop(L,top);if(!enabled)return; // No hover storage/clipboard reads when disabled.
        while(auto* parent=context->get_parent())context=parent;
        auto* point=hovered();if(!point)return;
        const char* channel=nullptr;
        if(point==context->get_control_by_name(ed::string("PNT_76")))channel="TNL";
        // DCS merges plugin clickables into the ROOT manager; the named plugin
        // exists but has no separate control manager. Keep both identity gates.
        else if(context->get_plugin_by_name(ed::string("AH6L_MFK")))
            if(point==context->get_control_by_name(ed::string("AH6LK_PNT_RTN")))channel="MFK";
        if(!channel)return;
        std::string token;
        lua_getglobal(L,"AH6L_CLIPBOARD_CONTEXT");
        if(lua_isfunction(L,-1)){
            lua_pushstring(L,channel);
            if(lua_pcall(L,1,1,0)==0&&lua_type(L,-1)==LUA_TSTRING){
                size_t n=0;const char* value=lua_tolstring(L,-1,&n);
                if(n>0&&n<=96)token.assign(value,n);
            }
        }
        lua_settop(L,top);if(token.empty())return; // Default-off and editor gate BEFORE OS read.
        std::string valueText;
        if(!text(valueText)||!foreground()||hovered()!=point)return;
        lua_getglobal(L,"AH6L_CLIPBOARD_DELIVER");
        if(lua_isfunction(L,-1)){
            lua_pushstring(L,channel);lua_pushlstring(L,token.data(),token.size());
            lua_pushlstring(L,valueText.data(),valueText.size());lua_pcall(L,3,0,0);
        }
        lua_settop(L,top);
        // No clipboard contents in trace/telemetry/build logs.
    }
};
}
