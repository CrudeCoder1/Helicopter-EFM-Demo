// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include "GroundImpact.h"

// Damage observer, NOT a second suspension solver or measured 369FF material
// model. DCS owns spring/damper forces and travel. The normalized elastic demand
// below is a recoverable load proxy, NOT native compression in metres or a mesh
// deformation. Reference weight follows the declared 3,950 lb gross weight.
namespace StructuralImpactDamage {
constexpr double ReferenceWeightN = 3950 * .45359237 * 9.80665;
// Provisional elastic/yield/collapse envelope, side force / reference weight.
// No fatigue/creep is inferred from repeated sub-yield landings or held load.
constexpr double SkidYieldRatio = 4.0;
constexpr double SkidCollapseRatio = 8.0;
constexpr double SkidCatastrophicRatio = 12.0;
constexpr double SkidLoadResponseS = .025;
constexpr double BoomOnsetRatio = 6.0; // total contact force / reference weight
constexpr double BoomFailureRatio = 10.0;
constexpr double BoomCrushTimeS = .08;
constexpr double BoomInstantRatio = 14.0;
// Provisional work budgets for inferred body arrests, not material test data.
// Inferred closing energy first uses a per-side recoverable/damped allowance.
// Neither this allowance nor the normalized load proxy injects physical energy.
constexpr double BodySkidElasticJ = ReferenceWeightN * .115;
constexpr double BodyBoomElasticJ = 2 * BodySkidElasticJ;
constexpr double BodySkidWorkJ = ReferenceWeightN * .115 * 4;
constexpr double BodyBoomWorkJ = ReferenceWeightN * .115 * 30;

struct Contact { double force = 0; bool pending = false; };
struct SkidResponse {
    double loadRatio=0,elasticRatio=0,contactSet=0;
    void clearLoad() { loadRatio=elasticRatio=0; } // never heal permanent set
    double observe(double ratio,double dt) {
        // Exact relaxation for a constant frame input: bounded and independent
        // of integration step for a held pulse. Reject metadata elsewhere; do
        // not reinterpret the unqualified struct_compression field as travel.
        loadRatio=ratio+(loadRatio-ratio)*std::exp(-dt/SkidLoadResponseS);
        elasticRatio=std::clamp(loadRatio/SkidYieldRatio,0.0,1.0);
        return ratio>=SkidCatastrophicRatio?1.0:
            std::clamp((loadRatio-SkidYieldRatio)/(SkidCollapseRatio-SkidYieldRatio),0.0,1.0);
    }
};
struct State {
    std::array<Contact,4> contacts{};
    std::array<double,2> skidWear{}, sideForce{};
    double tailWear = 0;
    unsigned contactMask = 0;
    GroundImpact::Detector body;
    double received=0,accepted=0,rejected=0,metadataInvalid=0;
    int lastReject=0;
    double compressionLast=0;
    bool compressionValid=false,protectedNow=false;
    std::array<double,2> peakForce{},impulse{};
    double rawForcePeak=0,clock=0,lastDamageTime=0;
    unsigned lastDamageCause=0;
    std::array<SkidResponse,2> skidResponse{};
    std::array<double,2> bodyEpisodeEnergy{},bodyEpisodeDose{};
    double bodyEpisodeTailDose=0;
    unsigned bodyEpisode=0;
    bool progressionWasEnabled=true;
    int skidStage(int side,double integrity=1) const {
        if(skidWear[side]>=1||integrity<=0)return 3; // lost support
        if(skidWear[side]>0)return 2; // permanent set, support retained
        return skidResponse[side].elasticRatio>1e-6?1:0; // recoverable / unloaded
    }
    void reset() { *this = State{}; }
    void rejectFeedback(int reason) { ++received;++rejected;lastReject=reason; }
    bool feedback(int index, double force, double compression=0, double integrity=1) {
        ++received;
        if(index<0||index>=4) {++rejected;lastReject=2;return false;}
        if(!std::isfinite(force)||force<0) {++rejected;lastReject=4;return false;}
        // Metadata is observed, NOT a gate on an otherwise finite force. The
        // native compression range/units have not been qualified in this model.
        compressionValid=std::isfinite(compression);
        compressionLast=compressionValid?compression:0;
        if(!compressionValid||!std::isfinite(integrity)||integrity<0||integrity>1)++metadataInvalid;
        lastReject=0;++accepted;
        force=std::min(force,1e9); // numerical ceiling, not a physical rejection
        rawForcePeak=std::max(rawForcePeak,force);
        auto& c = contacts[index];
        c.force = c.pending ? std::max(c.force, force) : force;
        c.pending = true; // duplicate callbacks in one frame do not add forces
        return true;
    }
    static double advanceWear(double wear, double ratio, double onset, double failure, double time, double instant, double dt) {
        if (ratio >= instant) return 1;
        const double overload = std::max(0.0, (ratio - onset) / (failure - onset));
        return std::min(1.0, wear + dt / time * overload * overload);
    }
    void update(double dt, const std::array<double,2>& skidIntegrity, double tailIntegrity, bool protectedDamage,
                const GroundImpact::Motion& motion={},bool damageEnabled=true,double now=-1) {
        sideForce = {}; contactMask = 0;
        for (int i=0;i<4;++i) {
            if (contacts[i].pending) {
                sideForce[i%2] += contacts[i].force;
                if (contacts[i].force > 1) contactMask |= 1u << i;
            }
            contacts[i] = {}; // never integrate a held force with no new feedback
        }
        protectedNow=protectedDamage;
        const bool enabled=!protectedDamage&&damageEnabled;
        const double energy=body.update(dt,motion,!enabled);
        if (!std::isfinite(dt) || dt <= 0 || dt > .1) {
            for(auto& response:skidResponse)response.clearLoad();
            bodyEpisodeEnergy={};bodyEpisodeDose={};bodyEpisodeTailDose=0;
            return;
        }
        clock=std::isfinite(now)&&now>=0?now:clock+dt;
        for(int side=0;side<2;++side) {
            peakForce[side]=std::max(peakForce[side],sideForce[side]);
            impulse[side]+=sideForce[side]*dt;
        }
        if(enabled!=progressionWasEnabled) {
            for(auto& response:skidResponse)response.clearLoad();
            bodyEpisodeEnergy={};bodyEpisodeDose={};bodyEpisodeTailDose=0;
        }
        progressionWasEnabled=enabled;
        for (double h : {skidIntegrity[0], skidIntegrity[1], tailIntegrity})
            if (!std::isfinite(h) || h < 0 || h > 1) {
                for(auto& response:skidResponse)response.clearLoad();
                return;
            }
        const double total=sideForce[0]+sideForce[1];
        const double leftShare=total>1?sideForce[0]/total:.5;
        if(body.events!=bodyEpisode) {
            bodyEpisode=body.events;bodyEpisodeEnergy={};bodyEpisodeDose={};bodyEpisodeTailDose=0;
        }
        unsigned cause=0;
        for (int side=0;side<2;++side) {
            const double strength = std::clamp(skidIntegrity[side], .25, 1.0);
            auto& response=skidResponse[side];
            const double target=response.observe(sideForce[side]/(ReferenceWeightN*strength),dt);
            bodyEpisodeEnergy[side]+=energy*(side==0?leftShare:1-leftShare);
            // Spend elastic allowance once per inferred episode, not per frame.
            // Diagnostic dose also advances under protection, but is never replayed.
            double bodyDose=0;
            if(energy>0) {
                const double dose=std::clamp((bodyEpisodeEnergy[side]-BodySkidElasticJ*strength)/(BodySkidWorkJ*strength),0.0,1.0);
                bodyDose=std::max(0.0,dose-bodyEpisodeDose[side]);
                bodyEpisodeDose[side]=std::max(bodyEpisodeDose[side],dose);
            }
            if(!enabled)continue;
            response.contactSet=std::max(response.contactSet,target);
            // Return-map into a hardening envelope rather than integrating
            // elapsed overload time. Repeating the same load is not fatigue.
            const double contactDose=std::max(0.0,response.contactSet-skidWear[side]);
            const double next=std::min(1.0,skidWear[side]+std::max(contactDose,bodyDose));
            if(next>skidWear[side]) {if(contactDose>0)cause|=1;if(bodyDose>0)cause|=2;}
            skidWear[side]=next;
        }
        if(!enabled)return;
        const double strength = std::clamp(tailIntegrity, .25, 1.0);
        const double contact = advanceWear(tailWear, total / (ReferenceWeightN * strength),
            BoomOnsetRatio, BoomFailureRatio, BoomCrushTimeS, BoomInstantRatio, dt);
        double bodyDose=0;
        if(energy>0) {
            const double dose=std::clamp((bodyEpisodeEnergy[0]+bodyEpisodeEnergy[1]-BodyBoomElasticJ*strength)/(BodyBoomWorkJ*strength),0.0,1.0);
            bodyDose=std::max(0.0,dose-bodyEpisodeTailDose);
            bodyEpisodeTailDose=std::max(bodyEpisodeTailDose,dose);
        }
        const double contactDose=contact-tailWear;
        const double next=std::min(1.0,tailWear+std::max(contactDose,bodyDose));
        if(next>tailWear) {if(contactDose>0)cause|=1;if(bodyDose>0)cause|=2;}
        tailWear=next;
        if(cause) {lastDamageCause=cause;lastDamageTime=clock;}
    }
};
}
