#pragma once
#include <algorithm>
#include <array>
#include <cmath>

namespace FlightModelProfiles
{
    // Revision-2 trial: retarded loading, NOT a replacement spatial wake field.
    // A constant input is returned unchanged. Unsupported long/grazing paths
    // smoothly revert to the current loading rather than switching force fields.
    class WakeLoadingTransport
    {
        struct Record {double time=0,value=0;};
        std::array<Record,1024> history_{};
        int head_=0,count_=0;
        double lastTime_=0;
        static double smooth(double x){x=std::max(0.0,std::min(1.0,x));return x*x*(3-2*x);}
    public:
        struct Output {double applied=0,delay=0,weight=0;bool historyReady=false,clamped=false;};
        static constexpr double FadeStart=0.125;
        static constexpr double MaximumDelay=0.25;
        void reset(){head_=count_=0;lastTime_=0;}
        Output update(double time,double current,double normalDistance,double convectionNormal)
        {
            Output out;out.applied=std::isfinite(current)?current:0;
            if(!(std::isfinite(time)&&std::isfinite(current)&&std::isfinite(normalDistance)&&std::isfinite(convectionNormal))
                ||current<0){reset();return out;}
            if(count_&&time<lastTime_)reset();
            if(count_&&time==lastTime_)history_[(head_+1023)%1024].value=current;
            else{history_[head_]={time,current};head_=(head_+1)%1024;count_=std::min(1024,count_+1);}
            lastTime_=time;
            if(current<1e-9||std::abs(convectionNormal)<1e-12)return out;
            const double requested=normalDistance/convectionNormal;
            if(!(requested>0))return out; // upstream potential field is not transported by this trial
            out.delay=std::min(requested,double(MaximumDelay));
            out.clamped=requested>=MaximumDelay;
            const double domainWeight=1-smooth((requested-FadeStart)/(MaximumDelay-FadeStart));
            if(domainWeight<=0)return out;
            const auto& oldest=history_[(head_+1024-count_)%1024];
            const double target=time-out.delay;
            double past=oldest.value;
            out.historyReady=target>=oldest.time;
            for(int k=1;k<count_;++k){
                const auto& newer=history_[(head_+1024-k)%1024];
                const auto& older=history_[(head_+1023-k)%1024];
                if(target>=older.time){
                    const double f=(target-older.time)/(newer.time-older.time);
                    past=older.value+f*(newer.value-older.value);break;
                }
            }
            const double startupWeight=smooth((time-oldest.time)/out.delay);
            out.weight=domainWeight*startupWeight;
            out.applied=current+out.weight*(past-current);
            return out;
        }
    };
}
