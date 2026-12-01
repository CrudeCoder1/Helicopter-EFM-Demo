// SPDX-License-Identifier: GPL-3.0-only
// Opaque imported interfaces only. Never allocate/reconstruct a woSpot.
#pragma once
class __declspec(dllimport) WorldManager {public:unsigned ID_OF_Human();};
__declspec(dllimport) extern WorldManager* globalWorldManager;
class __declspec(dllimport) woSpot {
public:
    static woSpot* create_laser_spot(unsigned,const osg::Vec3d&,const osg::Vec3d&,unsigned);
    void set_point(const osg::Vec3d&);
    void set_start_point_local(const osg::Vec3d&);
    unsigned get_code() const;
    unsigned get_type() const;
    virtual osg::Vec3d GetPoint();
};
class Suicide;
class __declspec(dllimport) wSimCalendar {public:static void registerToKill(Suicide*);};

class NativeLaser final {
    woSpot* spot=nullptr;
    unsigned owner=0,id=0;
    unsigned age=0;
    bool inhibited=false;
    unsigned selected_code=1688;
    static unsigned player(){return globalWorldManager?globalWorldManager->ID_OF_Human():0;}
    void evidence(const char* event,const osg::Vec3d& target) {
        HANDLE file=CreateFileW(probe_log_path(3,PROBE_LASER_LOG),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,
                               nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);
        if(file==INVALID_HANDLE_VALUE)return;
        const auto actual=spot->woSpot::GetPoint();
        char text[768];const int n=std::snprintf(text,sizeof(text),
            "{\"event\":\"%s\",\"owner\":%u,\"id\":%u,\"code\":%u,\"type\":%u,\"target\":[%.6f,%.6f,%.6f],\"actual\":[%.6f,%.6f,%.6f]}\r\n",
            event,owner,id,spot->get_code(),spot->get_type(),target.x,target.y,target.z,actual.x,actual.y,actual.z);
        DWORD written=0;if(n>0 && n<sizeof(text))WriteFile(file,text,DWORD(n),&written,nullptr);CloseHandle(file);
    }
public:
    bool requested=false;
    static bool valid_code(unsigned code) {
        return code/1000==1 && (code/100)%10>=1 && (code/100)%10<=7
            && (code/10)%10>=1 && (code/10)%10<=8 && code%10>=1 && code%10<=8;
    }
    unsigned code() const {return selected_code;}
    bool select_code(unsigned code) {
        if(!valid_code(code))return false;
        // Never mutate or reuse an emitting spot with a different code. The
        // audited native deletion path owns cleanup; explicit ON is required.
        stop("laser_code_change_off");inhibited=false;selected_code=code;return true;
    }
    void stop(const char* reason) {
        requested=false;age=0;
        // Parent death can invalidate the native handle. Do not dereference
        // it after player loss/change; let native ownership handle that case.
        auto* old=spot;spot=nullptr;
        if(old && player()==owner) {
            // Audited avRangefinder::update_spot adds 0x118 to woSpot before
            // registerToKill. Native queue is deferred; never touch old again.
            wSimCalendar::registerToKill(reinterpret_cast<Suicide*>(reinterpret_cast<unsigned char*>(old)+0x118));
            record(reason,nullptr,id);
        } else if(old)record("laser_parent_lost_handle_discarded",nullptr,id);
        owner=0;id=0;
    }
    int update(const wPosition3<double>& pose,double range) {
        if(spot && player()!=owner){stop("laser_owner_changed");inhibited=true;return 2;}
        if(!requested){stop("laser_off_queued");return inhibited?2:0;}
        inhibited=false;
        if(range<1 || range>20000 || !std::isfinite(range)){
            stop("laser_no_terrain_hit_off");inhibited=true;record("laser_inhibited_no_terrain_hit",nullptr,0);return 2;
        }
        // Deliberate ON/OFF latch. No elapsed-time shutdown; retain invalid
        // LOS/owner, power-off and device-release cleanup protections.
        ++age;
        osg::Vec3d target{pose.p.x+pose.x.x*range,pose.p.y+pose.x.y*range,pose.p.z+pose.x.z*range};
        osg::Vec3d origin{mount_x.load(),mount_y.load(),mount_z.load()};
        if(!spot) {
            owner=player();if(!owner){stop("laser_no_owner");inhibited=true;return 2;}
            spot=woSpot::create_laser_spot(owner,origin,target,selected_code);
            if(!spot){stop("laser_factory_failed");inhibited=true;return 2;}
            // Read-only ID location audited from avRangefinder::get_spot_ID.
            std::memcpy(&id,reinterpret_cast<unsigned char*>(spot)+0x1c,sizeof(id));
            evidence("created",target);record("laser_native_created",nullptr,id);
            if(!id || spot->get_code()!=selected_code){stop("laser_invalid_result_off");inhibited=true;return 2;}
        } else {
            spot->set_start_point_local(origin);spot->set_point(target);
            if(age%10==0)evidence("updated",target);
        }
        return 1;
    }
};
