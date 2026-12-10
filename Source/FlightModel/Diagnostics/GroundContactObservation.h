// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>

// Read-only qualification telemetry. NEVER attached to a damage/force owner.
// Candidate hypothesis 1 assumes local force/point, body-origin velocity/point,
// active body->world quaternion and stationary terrain. Native semantics are NOT
// qualified by arithmetic validity. No coefficients, shoe loss or failure policy.
namespace GroundContactObservation {
using V=std::array<double,3>;
using Q=std::array<double,4>;
inline V add(V a,const V& b){for(int i=0;i<3;++i)a[i]+=b[i];return a;}
inline V scale(V a,double b){for(auto& x:a)x*=b;return a;}
inline double dot(const V& a,const V& b){return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];}
inline V cross(const V& a,const V& b){return {{a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]}};}
inline double length(const V& v){return std::hypot(v[0],std::hypot(v[1],v[2]));}
template<std::size_t N> inline bool finite(const std::array<double,N>& a){for(auto x:a)if(!std::isfinite(x))return false;return true;}
inline double safe(double x){return std::isfinite(x)?x:0;}
inline V inverseRotate(const Q& q,const V& v){
    const V u{{-q[0],-q[1],-q[2]}};const auto t=scale(cross(u,v),2);
    return add(add(v,scale(t,q[3])),cross(u,t));
}
enum Global {
    Schema,Sequence,Frame,Time,Dt,SnapshotValid,Qualified,Hypothesis,SourceMask,RawMask,
    WorldAge,BodyAge,SurfaceAge,WorldOrder,BodyOrder,SurfaceOrder,BadContactCount,Protected,
    BodyVx,BodyVy,BodyVz,BodyOx,BodyOy,BodyOz,WindX,WindY,WindZ,
    WorldVx,WorldVy,WorldVz,WorldPx,WorldPy,WorldPz,Qx,Qy,Qz,Qw,
    WorldOx,WorldOy,WorldOz,NormalX,NormalY,NormalZ,TerrainH,SurfaceH,SurfaceType,Cgx,Cgy,Cgz,GlobalCount
};
inline constexpr const char* GlobalNames[]={
    "SCHEMA","SEQ","FRAME","TIME_S","DT_S","SNAPSHOT_VALID","QUALIFIED","HYPOTHESIS","SOURCE_MASK","RAW_MASK",
    "WORLD_AGE","BODY_AGE","SURFACE_AGE","WORLD_ORDER","BODY_ORDER","SURFACE_ORDER","BAD_CONTACT_COUNT","PROTECTED",
    "BODY_VX","BODY_VY","BODY_VZ","BODY_OX","BODY_OY","BODY_OZ","WIND_X","WIND_Y","WIND_Z",
    "WORLD_VX","WORLD_VY","WORLD_VZ","WORLD_PX","WORLD_PY","WORLD_PZ","QX","QY","QZ","QW",
    "WORLD_OX","WORLD_OY","WORLD_OZ","NORMAL_X","NORMAL_Y","NORMAL_Z","TERRAIN_H","SURFACE_H","SURFACE_TYPE","CG_X","CG_Y","CG_Z"
};
enum ContactField {
    Received,FrameCount,Order,Age,ContactRawMask,Fx,Fy,Fz,Px,Py,Pz,Compression,Integrity,WheelSpeed,
    PeakN,PeakOrder,PeakMask,PeakFx,PeakFy,PeakFz,PeakPx,PeakPy,PeakPz,
    CandidateValid,CandidateReason,CandidateLoaded,Normal,Longitudinal,Lateral,SlipLong,SlipSide,SignedPower,
    Work,Distance,DragImpulse,SideImpulse,Mx,My,Mz,NegativePowerSamples,ContactCount
};
inline constexpr const char* ContactNames[]={
    "RECEIVED","FRAME_COUNT","ORDER","AGE","RAW_MASK","RAW_FX","RAW_FY","RAW_FZ","RAW_PX","RAW_PY","RAW_PZ",
    "RAW_COMPRESSION","RAW_INTEGRITY","RAW_WHEEL_SPEED","PEAK_N","PEAK_ORDER","PEAK_MASK","PEAK_FX","PEAK_FY","PEAK_FZ",
    "PEAK_PX","PEAK_PY","PEAK_PZ","CANDIDATE_VALID","CANDIDATE_REASON","CANDIDATE_LOADED","CANDIDATE_NORMAL_N",
    "CANDIDATE_LONG_N","CANDIDATE_SIDE_N","CANDIDATE_SLIP_LONG_MS","CANDIDATE_SLIP_SIDE_MS","CANDIDATE_SIGNED_POWER_W",
    "CANDIDATE_WORK_J","CANDIDATE_DISTANCE_M","CANDIDATE_DRAG_IMPULSE_NS","CANDIDATE_SIDE_IMPULSE_NS",
    "CANDIDATE_ORIGIN_MX_NM","CANDIDATE_ORIGIN_MY_NM","CANDIDATE_ORIGIN_MZ_NM","NEGATIVE_POWER_SAMPLES"
};
static_assert(sizeof(GlobalNames)/sizeof(GlobalNames[0])==GlobalCount);
static_assert(sizeof(ContactNames)/sizeof(ContactNames[0])==ContactCount);
struct Stamp { std::uint64_t order=0,frame=0; };
struct Tuple {
    V force{},point{};double compression=0,integrity=0,wheelSpeed=0;unsigned mask=0;Stamp stamp;
};
struct Contact {
    Tuple latest{},peak{};std::uint64_t received=0,count=0,negativePower=0;
    double peakN=0,work=0,distance=0,dragImpulse=0,sideImpulse=0;
};
struct Snapshot {
    std::array<double,GlobalCount> global{};
    std::array<std::array<double,ContactCount>,4> contacts{};
};
class State {
    std::uint64_t order=0,frame=0,badContacts=0;
    Stamp worldStamp{},bodyStamp{},surfaceStamp{};
    V worldV{},worldP{},worldO{},bodyV{},bodyO{},wind{},normal{};
    Q quaternion{};
    double terrain=0,surface=0;unsigned surfaceType=0;
    std::array<Contact,4> contacts{};
    Stamp stamp(){return {++order,frame+1};}
    double age(const Stamp& s)const{return s.order?static_cast<double>(frame-s.frame):-1;}
    template<std::size_t N> static void vector(std::array<double,N>& a,int first,const V& v){for(int i=0;i<3;++i)a[first+i]=safe(v[i]);}
public:
    void reset(){*this=State{};}
    void world(const V& velocity,const V& position,const V& omega,const Q& q){
        worldV=velocity;worldP=position;worldO=omega;quaternion=q;worldStamp=stamp();
    }
    void body(const V& velocity,const V& omega,const V& bodyWind){bodyV=velocity;bodyO=omega;wind=bodyWind;bodyStamp=stamp();}
    void ground(double h,double hObj,unsigned type,const V& n){terrain=h;surface=hObj;surfaceType=type;normal=n;surfaceStamp=stamp();}
    void contact(int index,const V& force,const V& point,double compression,double integrity,double speed){
        const auto received=stamp();
        if(index<0||index>=4){++badContacts;return;}
        auto& c=contacts[index];++c.received;++c.count;
        Tuple t;t.force=force;t.point=point;t.compression=compression;t.integrity=integrity;t.wheelSpeed=speed;t.stamp=received;
        t.mask=(finite(force)?1u:0u)|(finite(point)?2u:0u)|(std::isfinite(compression)?4u:0u)
            |(std::isfinite(integrity)?8u:0u)|(std::isfinite(speed)?16u:0u);
        c.latest=t;
        const double magnitude=length(force);
        if((t.mask&1)&&std::isfinite(magnitude)&&magnitude>c.peakN){c.peak=t;c.peakN=magnitude;}
    }
    void nullContact(int index){
        if(index>=0&&index<4)++badContacts;
        const double nan=std::numeric_limits<double>::quiet_NaN();
        contact(index,{{nan,nan,nan}},{{nan,nan,nan}},nan,nan,nan);
    }
    Snapshot sample(double dt,double now,const V& cg,bool protectedDamage){
        ++frame;Snapshot out;auto& g=out.global;
        const unsigned fresh=(worldStamp.order&&worldStamp.frame==frame?1u:0u)
            |(bodyStamp.order&&bodyStamp.frame==frame?2u:0u)|(surfaceStamp.order&&surfaceStamp.frame==frame?4u:0u);
        const unsigned mask=(finite(worldV)?1u:0u)|(finite(worldP)?2u:0u)|(finite(quaternion)?4u:0u)
            |(finite(worldO)?8u:0u)|(finite(bodyV)?16u:0u)|(finite(bodyO)?32u:0u)|(finite(wind)?64u:0u)
            |(finite(normal)?128u:0u)|(std::isfinite(terrain)&&std::isfinite(surface)?256u:0u)|(finite(cg)?512u:0u);
        const bool step=std::isfinite(dt)&&dt>0&&dt<=.1&&std::isfinite(now)&&now>=0;
        g[Schema]=1;g[Sequence]=g[Frame]=static_cast<double>(frame);g[Time]=safe(now);g[Dt]=safe(dt);
        g[SnapshotValid]=step?1:0;g[Qualified]=0;g[Hypothesis]=1;g[SourceMask]=fresh;g[RawMask]=mask;
        g[WorldAge]=age(worldStamp);g[BodyAge]=age(bodyStamp);g[SurfaceAge]=age(surfaceStamp);
        g[WorldOrder]=static_cast<double>(worldStamp.order);g[BodyOrder]=static_cast<double>(bodyStamp.order);
        g[SurfaceOrder]=static_cast<double>(surfaceStamp.order);g[BadContactCount]=static_cast<double>(badContacts);g[Protected]=protectedDamage?1:0;
        vector(g,BodyVx,bodyV);vector(g,BodyOx,bodyO);vector(g,WindX,wind);vector(g,WorldVx,worldV);
        vector(g,WorldPx,worldP);vector(g,WorldOx,worldO);vector(g,NormalX,normal);vector(g,Cgx,cg);
        for(int i=0;i<4;++i)g[Qx+i]=safe(quaternion[i]);g[TerrainH]=safe(terrain);g[SurfaceH]=safe(surface);g[SurfaceType]=surfaceType;
        // Candidate reasons: 0 arithmetic available (still UNQUALIFIED), 1 stale,
        // 2 invalid force/point, 3 invalid step, 4 invalid motion, 5 bad quaternion,
        // 6 unsupported surface, 7 numerical guard, 8 degenerate tangent basis.
        for(int i=0;i<4;++i){
            auto& c=contacts[i];const auto& t=c.latest;auto& r=out.contacts[i];
            r[Received]=static_cast<double>(c.received);r[FrameCount]=static_cast<double>(c.count);
            r[Order]=static_cast<double>(t.stamp.order);r[Age]=age(t.stamp);r[ContactRawMask]=t.mask;
            vector(r,Fx,t.force);vector(r,Px,t.point);r[Compression]=safe(t.compression);r[Integrity]=safe(t.integrity);r[WheelSpeed]=safe(t.wheelSpeed);
            r[PeakN]=c.peakN;r[PeakOrder]=static_cast<double>(c.peak.stamp.order);r[PeakMask]=c.peak.mask;
            vector(r,PeakFx,c.peak.force);vector(r,PeakPx,c.peak.point);
            int reason=0;V n{},longAxis{},sideAxis{};
            if(!step)reason=3;
            else if(fresh!=7||!t.stamp.order||t.stamp.frame!=frame)reason=1;
            else if((t.mask&3)!=3)reason=2;
            else if((mask&(1|2|4|16|32|128|256))!=(1|2|4|16|32|128|256))reason=4;
            else {
                const double qn=std::hypot(std::hypot(quaternion[0],quaternion[1]),std::hypot(quaternion[2],quaternion[3]));
                const double nn=length(normal);
                if(!std::isfinite(qn)||std::abs(qn-1)>.05)reason=5;
                else if(!std::isfinite(nn)||nn<1e-6||normal[1]/nn<.7||std::abs(surface-terrain)>.05)reason=6;
                else if(length(bodyV)>10000||length(worldV)>10000||length(bodyO)>100||length(t.point)>100||length(t.force)>1e9)reason=7;
                else {
                    Q q=quaternion;for(auto& x:q)x/=qn;n=inverseRotate(q,scale(normal,1/nn));
                    longAxis=add(V{{1,0,0}},scale(n,-n[0]));const double ln=length(longAxis);
                    if(ln<1e-6)reason=8;
                    else {longAxis=scale(longAxis,1/ln);sideAxis=cross(longAxis,n);}
                }
            }
            r[CandidateReason]=reason;
            if(!reason){
                const V velocity=add(bodyV,cross(bodyO,t.point)); // hypothesis: body-origin reference, stationary terrain
                const double normalForce=dot(t.force,n);const auto ft=add(t.force,scale(n,-normalForce));
                const auto vt=add(velocity,scale(n,-dot(velocity,n)));const auto moment=cross(t.point,t.force);
                const double power=-dot(ft,vt);const bool loaded=normalForce>1;
                r[CandidateValid]=1;r[CandidateLoaded]=loaded?1:0;r[Normal]=std::max(0.0,normalForce);
                r[Longitudinal]=dot(ft,longAxis);r[Lateral]=dot(ft,sideAxis);r[SlipLong]=dot(vt,longAxis);r[SlipSide]=dot(vt,sideAxis);
                r[SignedPower]=power;vector(r,Mx,moment);
                if(loaded){
                    c.work+=std::max(0.0,power)*dt;c.distance+=length(vt)*dt;
                    c.dragImpulse+=r[Longitudinal]*dt;c.sideImpulse+=r[Lateral]*dt;
                    if(power<-1e-6)++c.negativePower;
                }
            }
            r[Work]=c.work;r[Distance]=c.distance;r[DragImpulse]=c.dragImpulse;r[SideImpulse]=c.sideImpulse;
            r[NegativePowerSamples]=static_cast<double>(c.negativePower);c.count=0;
        }
        return out;
    }
};
}
