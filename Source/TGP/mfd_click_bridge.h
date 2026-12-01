// SPDX-License-Identifier: GPL-3.0-only
// Candidate replacement for the legacy child bridge, coupled to layout.h.
// No guessed memory offsets: only previously audited exported cockpit APIs.
#include "layout.h"
class AH6LMFDButtonBridge final : public cockpit::avDevice {
    unsigned side=0;
    bool nut_down=false;
    bool interlocked=false;
    cockpit::avDevice* device(unsigned id){
        auto* context=get_context();if(!context)return nullptr;
        while(auto* parent=context->get_parent())context=parent;
        return context->get_wide_device(id);
    }
    void cancel(){if(auto* nav=device(23))nav->performClickableAction(ah6lmfdl::cancel[side],1,false);}
public:
    void initialize(unsigned char id,const ed::string& name,const ed::string& script) override {
        cockpit::avDevice::initialize(id,name,script);make_default_activity(.02);
        if(L){const int top=lua_gettop(L);lua_getglobal(L,"AH6LMFD_SIDE");
            if(lua_isnumber(L,-1)&&lua_tonumber(L,-1)==1)side=1;lua_settop(L,top);}
        record("mfdl_bridge_side",this,side);
    }
    bool checkCallbackClickable(int command,float&) override {
        return command==3861+int(side)||(command>ah6lmfdl::raw_base[side]&&command<=ah6lmfdl::raw_base[side]+21);
    }
    void SetCommand(int command,float value) override {
        if(!std::isfinite(value))return;
        record("mfdl_incoming",this,unsigned(command));
        if(command==3861+int(side)){
            if(value<=0){
                if(nut_down){nut_down=false;if(auto* root=device(20))root->performClickableAction(3983+int(side),0,false);}
            }else if(!nut_down){
                nut_down=true;cancel();
                if(auto* root=device(20))root->performClickableAction(3983+int(side),1,false);
            }
            return;
        }
        const int index=command-ah6lmfdl::raw_base[side];if(index<1||index>21)return;
        if(auto* nav=device(23))nav->performClickableAction(ah6lmfdl::semantic_base+int(side)*21+index,value,false);
    }
    void update() override {
        const bool blocked=!mfd_fold_ready[side]||!mfd_head_powered[side];
        // Release on entering inhibition, not 50 times/second while parked off.
        // Root NAV still performs its own periodic safety/context housekeeping.
        if(blocked&&!interlocked)cancel();
        interlocked=blocked;
        if(auto* context=get_context()){
            const float fold=mfd_fold_position[side].load();context->set_argument(929,fold);mfd_fold_drawn[side]=fold;
            if(L){
                const int top=lua_gettop(L);lua_getglobal(L,"AH6LMFDL_DRAW");
                if(lua_isfunction(L,-1)&&lua_pcall(L,0,6,0)==0){
                    const int arguments[]={966,967,968,969,970,971};
                    for(int i=0;i<6;++i)if(lua_isnumber(L,-6+i)){
                        const double value=lua_tonumber(L,-6+i);
                        if(std::isfinite(value))context->set_argument(arguments[i],float(std::clamp(value,0.,1.)));
                    }
                }
                lua_settop(L,top);
            }
        }
    }
    void release() override {
        cancel();if(nut_down)if(auto* root=device(20))root->performClickableAction(3983+int(side),0,false);
        nut_down=false;cockpit::avDevice::release();
    }
};
