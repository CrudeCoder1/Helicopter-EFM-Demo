#include "Aero.h"
#include <string>
#if AH6LENABLE_SHADOW_LAB
void AH6LAero::UpdateBladeLoadingDiagnostics(double thrust,double pureTorque,double groundGain)
{
    static_assert(NUM_BLADES==RotorLoading::Blades&&NUM_BLADE_SEGMENTS==RotorLoading::Stations,"Update loading telemetry dimensions explicitly");
    sectionFlow.update(p_EFMdata->time,p_EFMdata->deltaTime,alphaSigned,UT,UP,UR,OmegaT*RMR);
    if(sectionFlow.dirty){
        static std::array<void*,SectionFlowObserver::Count> handles{};
        if(!handles[0]){
            handles[0]=cockpitAPI.getParamHandle("SECTION_FLOW_TIME");
            handles[1]=cockpitAPI.getParamHandle("SECTION_FLOW_SEQUENCE");
            handles[2]=cockpitAPI.getParamHandle("SECTION_FLOW_READY");
            const char* names[]={"MIN_AOA","MAX_AOA","MEAN_SPEED","MAX_RATE","VALID_FRACTION","REVERSE_FRACTION","RATE_VALID_FRACTION"};
            for(int s=0;s<SectionFlowObserver::Stations;++s)for(int m=0;m<SectionFlowObserver::Metrics;++m){
                const std::string name="SECTION_FLOW_"+std::to_string(s)+"_"+names[m];
                handles[3+s*SectionFlowObserver::Metrics+m]=cockpitAPI.getParamHandle(name.c_str());
            }
        }
        for(int i=0;i<SectionFlowObserver::Count;++i)cockpitAPI.setParamNumber(handles[i],sectionFlow.output[i]);
        sectionFlow.dirty=false;
    }
    bladeLoading.beginFrame();
    const double tip=OmegaT*RMR;
    for(int b=0;b<NUM_BLADES;++b)for(int s=0;s<NUM_BLADE_SEGMENTS;++s){
        RotorLoading::Section section;
        section.ut=UT[b][s]*tip;section.ur=UR[b][s]*tip;section.up=UP[b][s]*tip;
        section.rho=p_EFMdata->rho_SlgFt3;section.chord=CR;section.width=DeltaY[s]*RMR;
        section.cl=CLY[b][s];section.cd=CDY[b][s];
        section.fp=FP[b][s];section.ft=FT[b][s];section.fr=FR[b][s];
        bladeLoading.add(b,s,section,Psi[b],Beta[b],Delt[b],e,Y2[s]*RMR,
            p_Damage->elementIntegrity[BLADE_1_CENTER+b*3]);
    }
    bladeLoading.finish(p_EFMdata->time,p_EFMdata->deltaTime,Omega,RMR,e,iS,groundGain,thrust,pureTorque);
    if(!bladeLoading.dirty())return;
    static std::array<void*,RotorLoading::Count> handles{};
    if(!handles[0])for(int i=0;i<RotorLoading::Count;++i)handles[i]=cockpitAPI.getParamHandle(RotorLoading::names()[i]);
    const auto& values=bladeLoading.values();
    for(int i=0;i<RotorLoading::Count;++i)cockpitAPI.setParamNumber(handles[i],values[i]);
    bladeLoading.published();
}
#endif
