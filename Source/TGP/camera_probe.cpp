// SPDX-License-Identifier: GPL-3.0-only
// Independent slewing camera/terrain estimate; native coded spot is opt-in.
#define AH6LPROBE_SUPPORT_ONLY
#include "lifecycle_probe.cpp"
#include <cmath>
#include <cstddef>
#include "camera_math.h"
#include "ground_lock.h"
#include "target_navigation.h"
#include "slew_control.h"
#include "image_control.h"
#include "sensor_optics.h"
#include "mfd_state.h"
#include <array>
#include <mutex>

namespace cockpit {
class clickableElementData;
// Exported nonvirtual method; no storage or guessed context offsets accessed.
class ccCockpitContext {
public:
    wPosition3<double> get_cockpit_position_world_space();
    ccCockpitContext* get_parent() const;
    avDevice* get_wide_device(unsigned);
    void set_argument(int,float);
    clickableElementData* get_control_by_name(const ed::string&);
    ccCockpitContext* get_plugin_by_name(const ed::string&);
};
}

#include "clipboard_native.h"

// Exported simulation clock: audited getter, no memory address/offset calls.
class __declspec(dllimport) wTime {public:static double GetModelTime();};

static_assert(sizeof(cockpit::ccIndicator)==0x660);
static_assert(sizeof(Graphics::Camera)==0x310);
static_assert(sizeof(wPosition3<float>)==0x40);
static_assert(sizeof(wPosition3<double>)==0x80);

// These camera fields are verified against GraphicsVista's constructor,
// getProjectionDesc/getClipVolume and CockpitBase's get_camera. No function is
// invoked through a numeric address. Never use on an unverified binary version.
template<typename T> static void camera_field(Graphics::Camera& c,size_t offset,const T& v) {
    std::memcpy(reinterpret_cast<unsigned char*>(&c)+offset,&v,sizeof(v));
}
static std::atomic<float> fov_degrees{float(ah6lcamera::eo_spec.wide)};
static std::atomic<float> sensor_aspect{float(ah6lcamera::eo_spec.aspect)};
static std::atomic<unsigned> sensor_channel{0};
#ifdef AH6LCOCKPIT_MFD
static std::atomic<bool> camera_enabled{false};
static constexpr int default_scene_mode=int(TV);
#else
static std::atomic<bool> camera_enabled{true};
static constexpr int default_scene_mode=int(TexturedTerrain);
#endif
static std::atomic<int> scene_mode{default_scene_mode};
static std::atomic<float> image_brightness{ah6lcamera::ImageControl::default_brightness};
static std::atomic<float> image_contrast{ah6lcamera::ImageControl::default_contrast};
static std::atomic<unsigned> scene_requests{0},scene_draws{0};
static std::atomic<bool> mfd_tgp_enabled[2]{};
static std::atomic<bool> mfd_head_powered[2]{};
static std::atomic<unsigned> mfd_head_page[2]{2,2};
// Model-local argument 929 is written by each child, not the global getter.
static std::atomic<float> mfd_fold_position[2]{},mfd_fold_drawn[2]{};
static std::atomic<bool> mfd_fold_ready[2]{false,false};
#include "mfd_fold.h"
static std::atomic<double> mount_x{1.65},mount_y{-0.85},mount_z{0};
static std::mutex gimbal_mutex;
static ah6lcamera::GroundLock gimbal;
static ah6lcamera::SlewControl slew;
static ah6lcamera::SensorOptics optics; // caller holds gimbal_mutex
static bool ground_los=true;
static bool ground_slew_blocked=false;
static ah6lcamera::Vec camera_mount(){return {mount_x.load(),mount_y.load(),mount_z.load()};}
static void publish_optics_snapshot(){
    fov_degrees=float(optics.fov());sensor_aspect=float(optics.aspect());sensor_channel=optics.channel();
}
static void advance_optics(){optics.advance(wTime::GetModelTime());publish_optics_snapshot();}
static ah6lcamera::Pose camera_body(const wPosition3<double>& b){
    return {{b.x.x,b.x.y,b.x.z},{b.y.x,b.y.y,b.y.z},{b.z.x,b.z.y,b.z.z},{b.p.x,b.p.y,b.p.z}};
}
// Caller holds gimbal_mutex. Advancing on both command and render/update paths
// integrates each model-time interval once, independent of key repeat/FPS.
static void advance_slew(const ah6lcamera::Pose& body) {
    // Render callbacks may integrate FREE slew, but must never query Lua terrain
    // or consume the locked-slew clock. Ground-point transactions run on the
    // owning simulation device, while solve() still compensates every render.
    if(gimbal.selected())return;
    const auto step=slew.advance(wTime::GetModelTime(),fov_degrees.load(),sensor_aspect.load());
    if(step.x==0 && step.y==0)return;
    const auto solution=gimbal.solve(body,camera_mount());
    constexpr double rad=3.14159265358979323846/180.;
    // Compensate azimuth/elevation geometry so horizontal motion stays roughly
    // screen-relative away from level boresight (mechanical limits still apply).
    gimbal.slew(body,camera_mount(),step.x/std::fmax(.1,std::cos(solution.elevation*rad)),step.y);
    ground_los=true;
}
struct CameraSample {
    wPosition3<double> pose{},body{};
    ah6lcamera::LockSolution solution{};
    // 0 manual, 1 lock, 2 limits/range, 3 acquisition rejected, 4 terrain mask.
    unsigned status=0;
    float fov=0,aspect=0;
    unsigned channel=0;
    bool moving=false; // Captured coherently with this gimbal/LOS sample.
};
static CameraSample sample_camera(cockpit::ccCockpitContext* context) {
    CameraSample s;s.body=context->get_cockpit_position_world_space();
    std::lock_guard<std::mutex> guard(gimbal_mutex);
    if(camera_enabled){advance_optics();advance_slew(camera_body(s.body));}
    s.fov=fov_degrees.load();s.aspect=sensor_aspect.load();s.channel=sensor_channel.load();
    s.solution=gimbal.solve(camera_body(s.body),camera_mount());
    s.moving=slew.input(0)!=0||slew.input(1)!=0;
    s.status=s.solution.selected?(!s.solution.valid||!s.solution.reachable?2:ground_los?1:4):gimbal.rejected()?3:0;
    const auto& p=s.solution.camera;auto b=s.body;
    b.x={p.forward.x,p.forward.y,p.forward.z};b.y={p.up.x,p.up.y,p.up.z};
    b.z={p.right.x,p.right.y,p.right.z};b.p={p.point.x,p.point.y,p.point.z};s.pose=b;return s;
}
static wPosition3<double> aimed_pose(cockpit::ccCockpitContext* context){return sample_camera(context).pose;}
#ifdef AH6LNATIVE_LASER
#include "native_laser.h"
#endif

static void record_pose(const wPosition3<double>& pose,float fov) {
    HANDLE file=CreateFileW(probe_log_path(1,PROBE_POSE_LOG),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,
                           nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(file==INVALID_HANDLE_VALUE)return;
    char text[512];const int n=std::snprintf(text,sizeof(text),
        "{\"tick_ms\":%llu,\"x\":%.6f,\"y\":%.6f,\"z\":%.6f,\"forward\":[%.9f,%.9f,%.9f],\"up\":[%.9f,%.9f,%.9f],\"fov\":%.6f,\"aspect\":%.9f,\"channel\":%u}\r\n",
        GetTickCount64(),pose.p.x,pose.p.y,pose.p.z,pose.x.x,pose.x.y,pose.x.z,pose.y.x,pose.y.y,pose.y.z,fov,sensor_aspect.load(),sensor_channel.load());
    DWORD written=0;if(n>0 && n<sizeof(text))WriteFile(file,text,DWORD(n),&written,nullptr);
    CloseHandle(file);
}
static void record_lock_sample(const char* source,const CameraSample& s) {
    HANDLE file=CreateFileW(probe_log_path(2,PROBE_LOCK_LOG),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,
                           nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(file==INVALID_HANDLE_VALUE)return;
    const auto& p=s.pose;const auto& b=s.body;const auto& q=s.solution;
    char text[1536];const int n=std::snprintf(text,sizeof(text),
        "{\"tick_ms\":%llu,\"source\":\"%s\",\"selected\":%s,\"status\":%u,\"az\":%.9f,\"el\":%.9f,\"distance\":%.9f,"
        "\"origin\":[%.9f,%.9f,%.9f],\"forward\":[%.12f,%.12f,%.12f],\"target\":[%.9f,%.9f,%.9f],"
        "\"body_point\":[%.9f,%.9f,%.9f],\"body_forward\":[%.12f,%.12f,%.12f],\"body_up\":[%.12f,%.12f,%.12f]}\r\n",
        GetTickCount64(),source,q.selected?"true":"false",s.status,q.azimuth,q.elevation,q.distance,
        p.p.x,p.p.y,p.p.z,p.x.x,p.x.y,p.x.z,q.target.x,q.target.y,q.target.z,
        b.p.x,b.p.y,b.p.z,b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z);
    DWORD written=0;if(n>0 && n<sizeof(text))WriteFile(file,text,DWORD(n),&written,nullptr);CloseHandle(file);
}

class AH6LCameraControlDevice final : public cockpit::avDevice {
    ah6lclipboard::Paste clipboard;
    unsigned ticks=0;
    double last_regular_update=-1;
    ah6lcamera::ImageControl image;
    ah6lcamera::MfdState displays;
    ah6lcamera::MfdFold fold;
    std::array<int,40> parameters;
    double last_nav_request=0;
    unsigned long long target_sequence=0;
    bool mounted_logged=false;
    unsigned last_display_state=~0u;
    bool mounted_sample(){
        if(!L)return false;
        const int top=lua_gettop(L);bool mounted=false;
        lua_getglobal(L,"AH6LTGP_INSTALLED");
        if(lua_isfunction(L,-1) && lua_pcall(L,0,1,0)==0 && lua_isboolean(L,-1))mounted=lua_toboolean(L,-1)!=0;
        lua_settop(L,top);return mounted;
    }
    bool dc_sample(){
        if(!L)return false;
        const int top=lua_gettop(L);bool available=false;
        lua_getglobal(L,"AH6LMFD_DC_AVAILABLE");
        if(lua_isfunction(L,-1) && lua_pcall(L,0,1,0)==0 && lua_isboolean(L,-1))available=lua_toboolean(L,-1)!=0;
        lua_settop(L,top);return available;
    }
    void refresh_displays(){
#ifdef AH6LCOCKPIT_MFD
        fold.advance(wTime::GetModelTime());
        displays.electricity(dc_sample()); // Read-only bus gate, including before every input.
        const bool mounted=mounted_sample();
        if(!mounted_logged || mounted!=displays.mounted){record(mounted?"tgp_installed":"tgp_absent",this);mounted_logged=true;}
        displays.mounted=mounted;
        const bool enabled=displays.sensor();
        const bool was_enabled=camera_enabled.exchange(enabled);
        if(was_enabled && !enabled){
            // A missing store/error is a hardware interlock, not just a hidden page.
            const auto body=camera_body(get_context()->get_cockpit_position_world_space());
            std::lock_guard<std::mutex> guard(gimbal_mutex);
            gimbal.release(body,camera_mount());slew.reset(wTime::GetModelTime());optics.stop(wTime::GetModelTime());
            ground_los=true;ground_slew_blocked=false;
            publish_optics_snapshot();
        }
        if(!enabled){
            invalidate_target();
#ifdef AH6LNATIVE_LASER
            laser.stop("laser_tgp_interlock_off");publish(5,0);
#endif
            publish(3,-1);publish(4,0);publish(6,0);publish(14,0);
        }
        publish(7,enabled?1:0);publish(15,mounted?1:0);
        for(unsigned side=0;side<2;++side){
            const bool ready=fold.ready(side,mfd_fold_drawn[side].load());
            mfd_fold_ready[side]=ready;mfd_fold_position[side]=float(fold.position[side]);
            mfd_tgp_enabled[side]=ready && displays.tgp(side);
            mfd_head_powered[side]=displays.powered(side);
            mfd_head_page[side]=unsigned(displays.page[side]);
            publish(16+side,displays.powered(side)?1:0);publish(18+side,displays.page[side]);
            publish(20+side,ready && displays.tgp(side)?1:0);publish(22+side,ready && displays.ui(side)?1:0);
            publish(35+side,fold.position[side]);publish(37+side,ready?1:0);
        }
        const unsigned state=(mounted?1:0)|(displays.powered(0)?2:0)|(displays.powered(1)?4:0)|
            (displays.page[0]==ah6lcamera::MfdState::MAP?8:0)|(displays.page[1]==ah6lcamera::MfdState::MAP?16:0)|(enabled?32:0)|
            (displays.page[0]==ah6lcamera::MfdState::FLT?64:0)|(displays.page[1]==ah6lcamera::MfdState::FLT?128:0);
        if(state!=last_display_state){record("mfd_head_state",this,state);last_display_state=state;}
        if(was_enabled!=enabled)record(enabled?"mfd_power_on":"mfd_power_off",this,scene_requests.load());
#endif
    }
    void publish_sensor(){publish(0,fov_degrees.load());publish(11,sensor_channel.load());}
    void invalidate_target(){publish(24,0);}
    void publish_target(const CameraSample& s,double range,double now){
        invalidate_target();
        const auto target=ah6lcamera::navigation_target(s.solution,range);
        if(!camera_enabled||!target.valid||!std::isfinite(now))return;
        publish(25,target.point.x);publish(26,target.point.y);publish(27,target.point.z);
        publish(28,now);publish(30,target.kind);publish(34,s.moving?1:0);
        publish(29,double(++target_sequence));publish(24,1);
    }
    void poll_navigation_request(double now){
        if(!L)return;
        const int top=lua_gettop(L);ah6lcamera::NavSlaveRequest r;bool received=false;
        lua_getglobal(L,"AH6LNAV_SLAVE_REQUEST");
        if(lua_isfunction(L,-1)&&lua_pcall(L,0,6,0)==0){
            bool numbers=true;for(int i=-6;i<=-1;++i)numbers=numbers&&lua_isnumber(L,i);
            if(numbers){r.sequence=lua_tonumber(L,-6);r.stamp=lua_tonumber(L,-5);
                r.point={lua_tonumber(L,-4),lua_tonumber(L,-3),lua_tonumber(L,-2)};
                r.protocol=lua_tonumber(L,-1)==1?1:0;received=true;}
        }
        lua_settop(L,top);
        if(!received||!std::isfinite(r.sequence)||r.sequence<=0||r.sequence==last_nav_request)return;
        if(r.sequence<last_nav_request){last_nav_request=r.sequence;return;}
        last_nav_request=r.sequence;
        auto status=ah6lcamera::check_request(r,now,camera_enabled.load());
        const auto body=camera_body(get_context()->get_cockpit_position_world_space());
        if(status==ah6lcamera::SlaveStatus::Accepted){
            std::lock_guard<std::mutex> guard(gimbal_mutex);auto trial=gimbal;
            if(!trial.acquire_world(body,camera_mount(),r.point))status=ah6lcamera::SlaveStatus::Unreachable;
        }
        if(status==ah6lcamera::SlaveStatus::Accepted){
            // A manual retarget NEVER carries a live laser latch to a new point.
#ifdef AH6LNATIVE_LASER
            laser.stop("laser_manual_nav_slave_off");publish(5,0);
#endif
            invalidate_target();
            publish(3,-1);publish(4,0);publish(14,0);
            {std::lock_guard<std::mutex> guard(gimbal_mutex);
                if(!gimbal.acquire_world(body,camera_mount(),r.point))status=ah6lcamera::SlaveStatus::Unreachable;
                slew.reset(now);ground_los=false;ground_slew_blocked=false;}
        }
        publish(32,unsigned(status));publish(31,r.sequence);
        record("navigation_slave_ack",this,unsigned(status));
    }
    void update_compass(const wPosition3<double>& p){
        // Paired heading-sensor calls stay on the owning simulation Lua state. Use the
        // ACTUAL compensated/clamped camera LOS, never body yaw + azimuth.
        const int top=lua_gettop(L);double heading=0,correction=0,yaw=0,magnetic=0;unsigned reference=0;
        lua_getglobal(L,"AH6LCOMPASS_SAMPLE");
        if(lua_isfunction(L,-1)){
            for(double value:{p.p.x,p.p.z,p.x.x,p.x.z})lua_pushnumber(L,value);
            if(lua_pcall(L,4,5,0)==0 && lua_isnumber(L,-5) && lua_isnumber(L,-4) && lua_isnumber(L,-3) && lua_isnumber(L,-2) && lua_isnumber(L,-1)){
                const double angle=lua_tonumber(L,-5),ref=lua_tonumber(L,-4),c=lua_tonumber(L,-3),
                             y=lua_tonumber(L,-2),m=lua_tonumber(L,-1);
                if(std::isfinite(angle)&&angle>=0&&angle<360&&std::isfinite(c)&&std::abs(c)<=3.141593&&ref==3&&
                   std::isfinite(y)&&std::abs(y)<=3.141593&&std::isfinite(m)&&m>=0&&m<6.283185308){
                    heading=angle;correction=c;yaw=y;magnetic=m;reference=3;
                }
            }
        }
        lua_settop(L,top);
        const unsigned readout=unsigned(std::floor(heading+.5))%360;
        publish(12,heading);publish(13,readout);publish(14,reference);
        HANDLE file=CreateFileW(probe_log_path(5,PROBE_COMPASS_LOG),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,
                               nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
        if(file==INVALID_HANDLE_VALUE)return;
        char text[1024];const int count=std::snprintf(text,sizeof(text),
            "{\"schema\":2,\"tick_ms\":%llu,\"heading\":%.9f,\"readout\":%u,\"reference\":%u,"
            "\"grid_to_magnetic\":%.12f,\"aircraft_grid_yaw\":%.12f,\"aircraft_magnetic\":%.12f,"
            "\"origin\":[%.9f,%.9f,%.9f],\"forward\":[%.12f,%.12f,%.12f]}\r\n",
            GetTickCount64(),heading,readout,reference,correction,yaw,magnetic,p.p.x,p.p.y,p.p.z,p.x.x,p.x.y,p.x.z);
        DWORD written=0;if(count>0&&count<sizeof(text))WriteFile(file,text,DWORD(count),&written,nullptr);CloseHandle(file);
    }
    void publish_image(){
        image_brightness=image.brightness;image_contrast=image.contrast;
        publish(8,image.brightness*100);publish(9,image.contrast*100);
    }
    double terrain_range(const wPosition3<double>& p) {
        const int top=lua_gettop(L);double range=-1;lua_getglobal(L,"AH6LTERRAIN_RANGE");
        if(lua_isfunction(L,-1)) {
            for(double value:{p.p.x,p.p.y,p.p.z,p.x.x,p.x.y,p.x.z})lua_pushnumber(L,value);
            if(lua_pcall(L,6,1,0)==0 && lua_isnumber(L,-1))range=lua_tonumber(L,-1);
        }
        lua_settop(L,top);return std::isfinite(range)&&range>=0&&range<=20000?range:-1;
    }
    void advance_ground_slew() {
        if(!camera_enabled)return;
        const auto native_body=get_context()->get_cockpit_position_world_space();
        const auto body=camera_body(native_body);
        ah6lcamera::GroundSlewProposal proposal;
        {
            std::lock_guard<std::mutex> guard(gimbal_mutex);
            advance_optics();
            if(!gimbal.selected())return;
            const auto step=slew.advance(wTime::GetModelTime(),fov_degrees.load(),sensor_aspect.load());
            if(step.x==0 && step.y==0){
                if(slew.input(0)==0 && slew.input(1)==0)ground_slew_blocked=false;
                return;
            }
            proposal=gimbal.propose_slew(body,camera_mount(),step.x,step.y);
        }
        // Terrain is accessed ONLY from the control device's simulation Lua
        // state, never from sample_camera()/get_camera() on the render thread.
        auto ray=native_body;const auto& p=proposal.camera;
        ray.p={p.point.x,p.point.y,p.point.z};ray.x={p.forward.x,p.forward.y,p.forward.z};
        const double range=proposal.valid?terrain_range(ray):-1;
        bool committed=false;
        {
            std::lock_guard<std::mutex> guard(gimbal_mutex);
            if(!gimbal.selected() || gimbal.revision()!=proposal.revision)return;
            committed=gimbal.commit_slew(body,camera_mount(),proposal,range);
            ground_slew_blocked=!committed;ground_los=committed;
        }
        // Successful 50 Hz refinements must not erase each intervening fresh
        // 10 Hz LOS report. Failed/blocked terrain still hides the SPI at once.
        if(!committed)invalidate_target();
        record(committed?"ground_lock_refined":"ground_lock_slew_blocked",this);
        record_lock_sample(committed?"ground_slew":"ground_slew_blocked",sample_camera(get_context()));
    }
#ifdef AH6LNATIVE_LASER
    NativeLaser laser;
#endif
    void publish(unsigned index,double value) {
        if(!L || parameters[index]==LUA_NOREF)return;
        const int top=lua_gettop(L);
        lua_rawgeti(L,LUA_REGISTRYINDEX,parameters[index]);
        lua_getfield(L,-1,"set");lua_pushvalue(L,-2);lua_pushnumber(L,value);
        if(lua_pcall(L,2,0,0)!=0)record("fov_parameter_error",this);
        lua_settop(L,top);
    }
public:
    AH6LCameraControlDevice(){
        parameters.fill(LUA_NOREF);mfd_tgp_enabled[0]=false;mfd_tgp_enabled[1]=false;
        for(unsigned side=0;side<2;++side){mfd_fold_ready[side]=false;mfd_fold_position[side]=0;mfd_fold_drawn[side]=0;}
        {std::lock_guard<std::mutex> guard(gimbal_mutex);gimbal=ah6lcamera::GroundLock{};slew.reset(wTime::GetModelTime());ground_los=true;ground_slew_blocked=false;}
        {std::lock_guard<std::mutex> guard(gimbal_mutex);optics=ah6lcamera::SensorOptics{};publish_optics_snapshot();}
        scene_mode=default_scene_mode;scene_requests=0;scene_draws=0;
        image.reset();image_brightness=image.brightness;image_contrast=image.contrast;
#ifdef AH6LCOCKPIT_MFD
        camera_enabled=false;
#else
        camera_enabled=true;
#endif
        record("camera_control_constructed",this);
    }
    ~AH6LCameraControlDevice() override {record("camera_control_destroyed",this);}
    void initialize(unsigned char id,const ed::string& name,const ed::string& script) override {
        cockpit::avDevice::initialize(id,name,script);make_default_activity(0.02);
        const int top=lua_gettop(L);
        lua_getglobal(L,"AH6LTGP_LOG_DIR");
        if(lua_isstring(L,-1))set_native_log_directory(lua_tostring(L,-1));
        lua_settop(L,top);
        lua_getglobal(L,"AH6LCAMERA_MOUNT");
        if(lua_istable(L,-1)) {
            double values[3]={1.65,-0.85,0};
            for(int i=0;i<3;++i){lua_rawgeti(L,-1,i+1);if(lua_isnumber(L,-1))values[i]=lua_tonumber(L,-1);lua_pop(L,1);}
            if(std::isfinite(values[0]) && std::isfinite(values[1]) && std::isfinite(values[2]) &&
               std::abs(values[0])<5 && std::abs(values[1])<3 && std::abs(values[2])<2){mount_x=values[0];mount_y=values[1];mount_z=values[2];}
        }
        lua_settop(L,top);
        const char* names[]={"AH6LCAMERA_FOV_DEG","AH6LCAMERA_AZ_DEG","AH6LCAMERA_EL_DEG","AH6LCAMERA_TERRAIN_M","AH6LCAMERA_RANGE_VALID","AH6LCAMERA_LASER_STATE","AH6LCAMERA_LOCK_STATE","AH6LCAMERA_POWER","AH6LCAMERA_BRIGHTNESS","AH6LCAMERA_CONTRAST","AH6LCAMERA_VIDEO_MODE","AH6LCAMERA_SENSOR_CHANNEL","AH6LCAMERA_HEADING_DEG","AH6LCAMERA_HEADING_READOUT","AH6LCAMERA_HEADING_REF", "AH6LTGP_INSTALLED", "AH6LMFD_PILOT_POWER", "AH6LMFD_COPILOT_POWER", "AH6LMFD_PILOT_PAGE", "AH6LMFD_COPILOT_PAGE", "AH6LMFD_PILOT_TGP", "AH6LMFD_COPILOT_TGP", "AH6LMFD_PILOT_UI", "AH6LMFD_COPILOT_UI",
            "AH6LCAMERA_TARGET_VALID","AH6LCAMERA_TARGET_X","AH6LCAMERA_TARGET_Y","AH6LCAMERA_TARGET_Z",
            "AH6LCAMERA_TARGET_TIME","AH6LCAMERA_TARGET_SEQ","AH6LCAMERA_TARGET_KIND",
            "AH6LCAMERA_SLAVE_ACK_SEQ","AH6LCAMERA_SLAVE_STATUS","AH6LCAMERA_TARGET_PROTOCOL",
            "AH6LCAMERA_TARGET_MOVING","AH6LMFD_PILOT_FOLD","AH6LMFD_COPILOT_FOLD",
            "AH6LMFD_PILOT_UNFOLDED","AH6LMFD_COPILOT_UNFOLDED","AH6LCAMERA_LASER_CODE"};
        static_assert(std::size(names)==40);
        for(unsigned i=0;i<parameters.size();++i){lua_getglobal(L,"get_param_handle");
        if(lua_isfunction(L,-1)) {
            lua_pushstring(L,names[i]);
            if(lua_pcall(L,1,1,0)==0)parameters[i]=luaL_ref(L,LUA_REGISTRYINDEX);
        }
        lua_settop(L,top);}
        publish_sensor();publish(3,-1);publish(4,0);record("camera_control_initialized",this,ID());
        publish(7,camera_enabled?1:0);record(camera_enabled?"mfd_initial_on":"mfd_initial_off",this);
        publish_image();publish(10,0);publish(14,0);
        invalidate_target();publish(33,1);
#ifdef AH6LNATIVE_LASER
        publish(39,laser.code());publish(5,0);
#endif
        refresh_displays();
    }
    void update() override {
        refresh_displays(); // 50 Hz, before ANY sensor/laser update; failure means absent.
        poll_navigation_request(wTime::GetModelTime());
        if(camera_enabled){advance_ground_slew();publish_sensor();}
        // Smooth 50 Hz ground-point integration while slewing. Existing range,
        // SPI, UI, telemetry and manual-laser housekeeping retain their 10 Hz
        // cadence. Each SPI uses that tick's actual terrain query, also in slew.
        const double now=wTime::GetModelTime();
        if(!std::isfinite(now))return;
        if(last_regular_update>=0 && now>=last_regular_update && now-last_regular_update<.1-1e-8)return;
        last_regular_update=now;
        if(++ticks==1 || ticks==100)record("camera_control_update",this,ticks);
        if(ticks%10==0){record(camera_enabled?"mfd_on_scene_requests":"mfd_off_scene_requests",this,scene_requests.load());
                       record(camera_enabled?"mfd_on_scene_draws":"mfd_off_scene_draws",this,scene_draws.load());}
        if(!camera_enabled)return; // no terrain queries or sensor updates when off
        auto s=sample_camera(get_context());const auto& p=s.pose;
        update_compass(p);
        double range=terrain_range(p);
        if(s.solution.selected) {
            bool slew_blocked=false;
            {std::lock_guard<std::mutex> guard(gimbal_mutex);slew_blocked=ground_slew_blocked;}
            const bool visible=!slew_blocked&&s.solution.valid&&s.solution.reachable&&range>=0&&
                std::abs(range-s.solution.distance)<=std::fmax(1.,s.solution.distance*0.0001);
            {std::lock_guard<std::mutex> guard(gimbal_mutex);ground_los=visible;}
            s.status=!s.solution.valid||!s.solution.reachable?2:visible?1:4;
            // Never retarget a locked laser to foreground terrain. Keep the
            // original anchor or inhibit it if limits/terrain block that ray.
            range=visible?s.solution.distance:-1;
        }
        publish(1,s.solution.azimuth);publish(2,s.solution.elevation);publish(6,s.status);
        publish(3,range);publish(4,range>=0?1:0);
        publish_target(s,range,now);
#ifdef AH6LNATIVE_LASER
        publish(5,laser.update(p,range));
#endif
        if(ticks%10==0){record_pose(p,fov_degrees.load());record("camera_terrain_estimate_m",this,range>=0?unsigned(range):0xffffffff);}
        if(ticks%5==0 && s.status!=0)record_lock_sample("update",s);
    }
    bool checkCallbackKeyboard(int command,float&) override {return command==3990||command==3991||(command>=3951 && command<=3978)||command==3981||command==3982;}
    bool checkCallbackClickable(int command,float&) override {return command==3990||command==3991||(command>=3951 && command<=3978)||(command>=3981 && command<=3984);}
    void SetCommand(int command,float value) override {
        if(!std::isfinite(value))return;
        if(command==3990){clipboard.command(value,L,get_context());return;}
        refresh_displays(); // Also close the command-before-next-update removal window.
#ifdef AH6LNATIVE_LASER
        if(command==3991){
            if(displays.mounted && dc_sample() && value>=1111 && value<=1788 && std::floor(value)==value
                && laser.select_code(unsigned(value))){publish(39,laser.code());publish(5,0);}
            return;
        }
#endif
        if(command>=3981 && command<=3984){
            // Mechanical folding works with DC off, but only when MFDs installed.
            if(!L)return;
            const int top=lua_gettop(L);bool installed=false;
            lua_getglobal(L,"AH6LMFD_FOLD_AVAILABLE");
            if(lua_isfunction(L,-1)&&lua_pcall(L,0,1,0)==0&&lua_isboolean(L,-1))installed=lua_toboolean(L,-1)!=0;
            lua_settop(L,top);
            if(installed){
                const unsigned side=unsigned(command-3981)%2,owner=unsigned(command-3981)/2;
                if(fold.command(side,value,wTime::GetModelTime(),owner))record("mfd_fold_toggle",this,side);
                refresh_displays(); // Blank/inhibit synchronously, before first movement.
            }
            return;
        }
        // Held/repeated slew inputs do not invalidate a still-fresh sampled LOS.
        // Acquisition/cage/untarget still discard the old snapshot immediately.
        if(command==3959||command==3961||command==3962)invalidate_target();
        if(value>0 && displays.command(command)){
            refresh_displays();record("mfd_local_control",this,unsigned(command));return;
        }
        if(command==3951 || command==3952){
            advance_ground_slew();
            {std::lock_guard<std::mutex> guard(gimbal_mutex);
                if(!camera_enabled){optics.stop(wTime::GetModelTime());record("mfd_command_ignored_off",this,unsigned(command));return;}
                advance_slew(camera_body(get_context()->get_cockpit_position_world_space()));
                optics.key(unsigned(command-3951),value>0,wTime::GetModelTime());publish_optics_snapshot();
            }
            publish_sensor();record(value>0?"sensor_zoom_hold":"sensor_zoom_release",this,unsigned(command));return;
        }
        if((command>=3955 && command<=3958) || command==3964 || command==3965) {
            advance_ground_slew(); // finish OLD locked velocity before changing input
            const auto body=camera_body(get_context()->get_cockpit_position_world_space());
            std::lock_guard<std::mutex> guard(gimbal_mutex);
            if(!camera_enabled){record("mfd_command_ignored_off",this,unsigned(command));return;}
            advance_slew(body); // finish previous velocity before applying new input
            const bool was_moving=slew.input(0)!=0||slew.input(1)!=0;
            if(command<=3958)slew.key(unsigned(command-3955),value>0);
            else slew.axis(unsigned(command-3964),value);
            const bool moving=slew.input(0)!=0||slew.input(1)!=0;
            // On the first movement, discard the stationary STORE snapshot.
            // Repeated held/axis inputs must not blank every moving SPI report.
            if(!was_moving&&moving)invalidate_target();
            // Both nonzero slew and release/centering retain ground selection.
            // The simulation update refines its terrain anchor transactionally.
            record(command>=3964?"camera_axis_command":"camera_slew_command",this,unsigned(command));return;
        }
        if(value<=0)return;
        if(!camera_enabled){record("mfd_command_ignored_off",this,unsigned(command));return;}
        if(command>=3966 && command<=3970){
            if(command==3970)image.reset();
            else image.adjust(command<=3967,command==3966||command==3968?-.05f:.05f);
            publish_image();record("mfd_brightness_percent",this,unsigned(std::lround(image.brightness*100)));
            record("mfd_contrast_percent",this,unsigned(std::lround(image.contrast*100)));return;
        }
        if(command==3971){
            // Core-native IR modes, deliberately labelled experimental until
            // target/thermal behaviour has been validated, not fake greyscale.
            advance_ground_slew();
            {std::lock_guard<std::mutex> guard(gimbal_mutex);
                advance_slew(camera_body(get_context()->get_cockpit_position_world_space()));
                const int mode=scene_mode.load();
                scene_mode=mode==int(TV)?int(IR):mode==int(IR)?int(IRInverted):int(TV);
                optics.select(scene_mode==int(TV)?0:1,wTime::GetModelTime());publish_optics_snapshot();
            }
            publish_sensor();
            publish(10,scene_mode==int(TV)?0:scene_mode==int(IR)?1:2);
            record("mfd_video_mode",this,unsigned(scene_mode.load()));return;
        }
        if(command==3961 || command==3962){
            advance_ground_slew();
            const auto s=sample_camera(get_context());
            const double range=command==3961&&!s.solution.selected?terrain_range(s.pose):-1;
            bool acquired=false;
            {std::lock_guard<std::mutex> guard(gimbal_mutex);
                if(command==3962 || gimbal.selected())gimbal.release(camera_body(s.body),camera_mount());
                else acquired=gimbal.acquire(camera_body(s.body),camera_mount(),range);
                ground_los=true;ground_slew_blocked=false;
            }
            record(command==3962||s.solution.selected?"ground_lock_released":acquired?"ground_lock_acquired":"ground_lock_no_hit",this);
            record_lock_sample("command",sample_camera(get_context()));return;
        }
#ifdef AH6LNATIVE_LASER
        if(command==3960){laser.requested=!laser.requested;record("laser_toggle_requested",this,laser.requested);return;}
#endif
        if(command==3959){
            const auto body=camera_body(get_context()->get_cockpit_position_world_space());
            {std::lock_guard<std::mutex> guard(gimbal_mutex);
                gimbal.cage();slew.reset(wTime::GetModelTime());
                ground_los=true;ground_slew_blocked=false;
            }
            record("camera_slew_command",this,unsigned(command));record_pose(aimed_pose(get_context()),fov_degrees.load());return;
        }
        if(command==3954) {
            const int mode=scene_mode.load();
            scene_mode=mode==int(TexturedTerrain)?int(TV):mode==int(TV)?int(TerrainOther):int(TexturedTerrain);
            record("camera_scene_mode",this,unsigned(scene_mode.load()));return;
        }
        if(command!=3953)return;
        advance_ground_slew(); // reset active optics without releasing the anchor
        {std::lock_guard<std::mutex> guard(gimbal_mutex);
            advance_slew(camera_body(get_context()->get_cockpit_position_world_space()));
            optics.reset_active(wTime::GetModelTime());publish_optics_snapshot();}
        publish_sensor();record("sensor_zoom_reset",this,sensor_channel.load());
    }
    void release() override {
        record("camera_control_release",this,ticks);
        camera_enabled=false;publish(7,0);publish(14,0);
        for(unsigned i=15;i<parameters.size();++i)publish(i,0);
        mfd_tgp_enabled[0]=false;mfd_tgp_enabled[1]=false;
        mfd_fold_ready[0]=false;mfd_fold_ready[1]=false;
        {std::lock_guard<std::mutex> guard(gimbal_mutex);gimbal.cage();slew.reset(wTime::GetModelTime());optics.stop(wTime::GetModelTime());ground_los=true;ground_slew_blocked=false;}
#ifdef AH6LNATIVE_LASER
        laser.stop("laser_release_off_queued");publish(5,0);
#endif
        for(auto& parameter:parameters){if(L && parameter!=LUA_NOREF)luaL_unref(L,LUA_REGISTRYINDEX,parameter);parameter=LUA_NOREF;}
        cockpit::avDevice::release();
    }
};

#include "mfd_click_bridge.h"

class AH6LForwardCamera final : public cockpit::ccIndicator {
    unsigned frames=0;
    wPosition3<double> pose{};
    bool display_geometry_logged=false;
    bool sensor_page_excluded=false;
    bool screen_params_logged=false;
    int parser_polarity_logged=-1;
    void log_display_geometry() {
        if(display_geometry_logged)return;display_geometry_logged=true;
        const auto& p=cockpit::ccIndicator::get_initpos();
        const auto& w=cockpit::ccIndicator::get_position(true);
        HANDLE file=CreateFileW(probe_log_path(4,PROBE_DISPLAY_LOG),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,
                               nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
        if(file==INVALID_HANDLE_VALUE)return;
        char text[768];const int n=std::snprintf(text,sizeof(text),
            "{\"init_point\":[%.6f,%.6f,%.6f],\"init_forward\":[%.6f,%.6f,%.6f],\"position\":[%.6f,%.6f,%.6f],\"half_width\":%.6f,\"half_height\":%.6f}\r\n",
            p.p.x,p.p.y,p.p.z,p.x.x,p.x.y,p.x.z,w.p.x,w.p.y,w.p.z,GetHalfWidth(),GetHalfHeight());
        DWORD written=0;if(n>0 && n<sizeof(text))WriteFile(file,text,DWORD(n),&written,nullptr);CloseHandle(file);
    }
public:
    AH6LForwardCamera(){record("camera_constructed",this);}
    ~AH6LForwardCamera() override {record("camera_destroyed",this);}
    void initialize(cockpit::avDevice* controller,unsigned char id,const ed::string& script) override {
        record("camera_initialize_enter",this,id);
        cockpit::ccIndicator::initialize(controller,id,script);
        set_render_target_always(camera_enabled.load());
        record("camera_initialize_complete",this,unsigned(get_render_target()));
        record("camera_screen_condition",this,unsigned(scene_mode.load()));
    }
    // Both TV and textured terrain render in the verified combined topology;
    // neither establishes thermal processing or object-aware ranging.
    TVScreenCondition get_screen_condition() override {return camera_enabled?TVScreenCondition(scene_mode.load()):Black;}
    void get_screen_params(HeapVector<Graphics::DynamicParam>& params) override {
        if(!screen_params_logged){record("mfd_screen_param_count",this,params.size());screen_params_logged=true;}
        if((scene_mode==int(IR)||scene_mode==int(IRInverted)) && params.size()>=4){
            params[0].f=0; // no artificial blur/focus loss
            params[1].f=(image_contrast.load()-.5f)*2-.3f; // AdjustFLIR gainOffset = .3
            params[2].f=image_brightness.load()-.5f;
            params[3].f=0;
        }
    }
    bool get_render_target_always() const override {return camera_enabled.load();}
    void draw() override {if(camera_enabled){log_display_geometry();cockpit::ccIndicator::draw();}}
    void draw(unsigned char level) override {
#ifdef AH6LCOCKPIT_MFD
        // Native draw_to_render_target calls update(2), draw(2). Its scene is
        // already rendered by DCS from get_camera(): never sample our own RT
        // or burn cockpit text into the sensor texture during that bake pass.
        if(level==2){if(!sensor_page_excluded){record("mfd_sensor_page_excluded",this);sensor_page_excluded=true;}return;}
#endif
        if(camera_enabled){log_display_geometry();cockpit::ccIndicator::draw(level);}
    }
    void draw_screenspace(bool arcade) override {if(camera_enabled)cockpit::ccIndicator::draw_screenspace(arcade);}
    void draw_to_viewport(const cockpit::indicator_viewport& viewport) override {if(camera_enabled)cockpit::ccIndicator::draw_to_viewport(viewport);}
    void draw_to_render_target() override {
        if(!camera_enabled)return;
        ++scene_draws;cockpit::ccDrawable::draw_to_render_target();
    }
    Graphics::Camera const& get_camera() override {
        if(!camera_enabled)return camera;
        ++scene_requests;
        const auto s=sample_camera(get_context());pose=s.pose;
        wPosition3<float> p{};
        p.x={float(pose.x.x),float(pose.x.y),float(pose.x.z)};
        p.y={float(pose.y.x),float(pose.y.y),float(pose.y.z)};
        p.z={float(pose.z.x),float(pose.z.y),float(pose.z.z)};
        p.p={float(pose.p.x),float(pose.p.y),float(pose.p.z)};p.p_p=1;
        const int perspective=0;const float fov=s.fov*3.14159265358979323846f/180.0f;
        const float aspect=s.aspect,near_clip=0.1f,far_clip=30000.0f;
        const unsigned char dirty=1;
        camera_field(camera,0,perspective);camera_field(camera,0x230,p);
        camera_field(camera,0x2b0,fov);camera_field(camera,0x2b4,fov);
        camera_field(camera,0x2b8,aspect);camera_field(camera,0x2bc,near_clip);
        camera_field(camera,0x2c0,far_clip);camera_field(camera,0x308,dirty);
        if(++frames==1 || frames==100){record("camera_frame_requested",this,frames);record_pose(pose,fov_degrees.load());}
        if(frames%60==0 && s.status!=0)record_lock_sample("render",s);
        if(frames%60==0)record_pose(pose,s.fov);
        return camera;
    }
    osg::Vec3d get_camera_point() override {return {pose.p.x,pose.p.y,pose.p.z};}
    void release() override {
        record("camera_release_enter",this,frames);
        cockpit::ccIndicator::release();record("camera_release_complete",this);
    }
protected:
    void PrepareParser() override {
        cockpit::ccIndicator::PrepareParser();
        // Exported core setters; no writes through guessed parser offsets.
        // The native constructor's neutral settings are 0.5 / 0.5.
        indicationRenderParser.set_mfd_shader_brightness(image_brightness.load());
        indicationRenderParser.set_mfd_shader_contrast(image_contrast.load());
        // Local MFD texture polarity, not a global renderer setting. Native
        // conditions 11/7 alone did not produce distinct polarity in r28.
        const bool inverted=scene_mode.load()==int(IRInverted);
        indicationRenderParser.set_inverted(inverted);
        if(parser_polarity_logged!=int(inverted)){
            record("mfd_parser_inverted",this,inverted);parser_polarity_logged=int(inverted);
        }
    }
};

template<typename T> class CameraFactory final : public Common::StandardFactory<T> {
public:
    ~CameraFactory() override {record("camera_factory_destroyed",this);}
};

// Native add/remove retain and release intrusive references. Keep an owner
// reference while unregistering; NEVER unregister from the factory destructor.
// Removing the final registry reference can invoke FinalRelease -> delete this.
template<typename T> class CameraRegistration final {
    CameraFactory<T>* factory=nullptr;
    Common::FactoryManager* registry=nullptr;
public:
    CameraRegistration() {
        factory=new CameraFactory<T>();factory->AddReference();
        getRegistry(&registry);
        if(registry){registry->add(factory);record("camera_factory_registered",factory);}
    }
    ~CameraRegistration() {
        record("camera_factory_unregister_enter",factory);
        Common::FactoryManager* current=nullptr;getRegistry(&current);
        if(current && current==registry){current->removeFactory(factory);record("camera_factory_removed",factory);}
        else record("camera_factory_registry_unavailable",factory,current!=nullptr);
        factory->Release();record("camera_factory_owner_released");
    }
};

extern "C" __declspec(dllexport) void ed_module_initialize() {
    static bool once=false;if(once)return;once=true;record("camera_entry");
    if(!matches_installed_binary(L"World.dll",PROBE_WORLD_SHA256)){
        record("REFUSED_unverified_simulation_clock_binary");return;
    }
#ifdef AH6LNATIVE_LASER
    if(!matches_installed_binary(L"WorldGeneral.dll",PROBE_WORLDGENERAL_SHA256) ||
       !matches_installed_binary(L"World.dll",PROBE_WORLD_SHA256)){
        record("REFUSED_unverified_laser_binary_version");return;
    }
#endif
    if(!matches_installed_binary(L"CockpitBase.dll",PROBE_COCKPIT_SHA256) ||
       !matches_installed_binary(L"edCore.dll",PROBE_CORE_SHA256) ||
       !matches_installed_binary(L"lua.dll",PROBE_LUA_SHA256) ||
       !matches_installed_binary(L"GraphicsVista.dll",PROBE_GRAPHICS_SHA256)) {
        record("REFUSED_unverified_binary_version");return;
    }
    record("camera_binary_gate_passed");
    static CameraRegistration<AH6LCameraControlDevice> control;
    static CameraRegistration<AH6LForwardCamera> camera;
    static CameraRegistration<AH6LMFDButtonBridge> bridge;
}
