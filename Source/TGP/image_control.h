// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <cmath>
namespace ah6lcamera {
struct ImageControl {
    static constexpr float default_brightness=.65f,default_contrast=.5f;
    float brightness=default_brightness,contrast=default_contrast;
    void reset(){brightness=default_brightness;contrast=default_contrast;}
    void adjust(bool level,float delta){
        if(!std::isfinite(delta))return;
        float& v=level?brightness:contrast;v=std::clamp(v+delta,.1f,.9f);
    }
};
}
