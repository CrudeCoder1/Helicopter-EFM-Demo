// SPDX-License-Identifier: GPL-3.0-only
#pragma once
namespace ah6lcamera {
// Presentation state only: one sensor, two independently powered/pageable heads.
struct MfdState {
    enum Page { TGP=0, MAP=1, FLT=2 };
    bool mounted=false;
    bool dc=false;
    bool power[2]{false,false};
    Page page[2]{FLT,FLT};
    // A supply loss drops both power latches, retaining only page selection.
    // Returning DC must not restart the sensor or restore a manual laser latch.
    void electricity(bool available){dc=available;if(!dc)power[0]=power[1]=false;}
    bool powered(unsigned side) const {return side<2 && dc && power[side];}
    bool tgp(unsigned side) const {return mounted && powered(side) && page[side]==TGP;}
    bool ui(unsigned side) const {return powered(side) && (!mounted || page[side]!=TGP);}
    bool sensor() const {return tgp(0)||tgp(1);}
    bool command(int command) {
        switch(command){
        case 3963:if(dc){power[0]=!power[0];if(power[0])page[0]=FLT;}return true;
        case 3972:if(dc){power[1]=!power[1];if(power[1])page[1]=FLT;}return true;
        case 3973:page[0]=TGP;return true;
        case 3974:page[0]=MAP;return true;
        case 3975:page[1]=TGP;return true;
        case 3976:page[1]=MAP;return true;
        case 3977:page[0]=FLT;return true;
        case 3978:page[1]=FLT;return true;
        default:return false;
        }
    }
};
}
