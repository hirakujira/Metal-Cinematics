#include "score.hpp"
#include <algorithm>
#include <array>
#include <cmath>

namespace grotto::music {
namespace {
constexpr int fs=sampleRate;
constexpr double tau=6.283185307179586;
float ramp(float a,float b,float t){
    float u=std::clamp((t-a)/(b-a),0.f,1.f);
    return u*u*(3-2*u);
}
void pan(Frame& frame,float sample,float p){
    frame.l+=sample*sqrtf(.5f-.5f*p);
    frame.r+=sample*sqrtf(.5f+.5f*p);
}

struct Voice {
    std::vector<Frame>& out;
    const std::mt19937& phases;
    // 初版先合成 24 個長音，再合成晶音。take 沿用原編號，刪音不會改變後續音色。
    static constexpr unsigned layers=7,drawsPerSwell=layers*6;
    static constexpr std::array ratios{1.f,2.008f,2.717f,4.068f,5.43f,7.21f};

    static float between(std::mt19937& rng,float a,float b){
        return a+(b-a)*((rng()>>8)*0x1p-24f);
    }
    // a 至 d 依序是起音、到達峰值、開始淡出、結束的秒數。
    void swell(unsigned take,float a,float b,float c,float d,float f,float gain){
        auto rng=phases;
        rng.discard(drawsPerSwell*take);
        int end=std::min(int(out.size()),int(d*fs));
        for(unsigned k=0;k<layers;k++){
            double dev=exp2(between(rng,-8.1,8.3)/1200.);
            double v=between(rng,.046,.28)*tau,r=between(rng,.036,.142)*tau;
            double offset=between(rng,0,tau),phase=between(rng,0,tau);
            double pitch=tau*dev*f/fs;
            float p=between(rng,-.85,.85);
            for(int i=std::max(0,int(a*fs));i<end;i++){
                double t=double(i)/fs;
                float e=ramp(a,b,t)*ramp(d,c,t);
                phase+=pitch*(1+.0016*sin(t*v+offset));
                float z=sin(phase)+.235*sin(phase*2+.45*sin(v*t))+.091*sin(3*phase)+.04*sin(phase*5);
                pan(out[i],gain*.448f*e*z*(.74f+.26f*cos(r*t+offset)),p);
            }
        }
    }
    void quartz(unsigned take,float t,float f,float gain,float p){
        auto rng=phases;
        rng.discard(24*drawsPerSwell+ratios.size()*take);
        int end=std::min(int(out.size()),int((t+7)*fs));
        for(float ratio:ratios){
            float decay=1.46f/sqrtf(ratio),s=between(rng,.13f,.53f);
            for(int i=std::max(0,int(t*fs));i<end;i++){
                double u=i/double(fs)-t;
                float env=(1-exp(-u*(10+12*ratio)))*exp(-u/decay);
                double phase=tau*f*ratio*u;
                pan(out[i],gain*env*(sin(phase)+.42*sin(phase+s*tau*u)),p);
            }
            gain*=.61f;
        }
    }
};
}

void compose(std::vector<Frame>& out,const std::mt19937& phases){
    Voice voice{out,phases};
    // 開頭與片尾共用高音 D。入水時提前收住長音，讓氣泡浮到前面。
    voice.swell(0,-2,2.8,3.5,5.82,73.416,.018f);
    voice.swell(1,1.5,3.7,3.93,5.56,110,.013f);
    voice.quartz(0,1.44,587.33,.010f,.43f);

    // 出水的 A 響過後，長音在岩縫內漸止，留下瀑聲。
    voice.swell(2,7.15,9.32,10.4,14.55,146.83,.024f);
    voice.swell(3,7.1,9.6,12.3,15.86,174.61,.018f);
    voice.swell(5,8.8,11.6,13,16.36,58.27,.026f);
    voice.quartz(1,8.35,440,.014f,-.56f);

    // 穿瀑後低一個八度的 D 是整句的中心，繞島時讓和聲自己散開。
    voice.swell(8,18.34,19.27,20.4,24.4,36.71,.056f);
    voice.swell(9,18.32,19.36,21.4,26.2,73.416,.038f);
    voice.swell(10,18.36,19.67,22,28.6,110,.023f);
    voice.swell(12,18.4,20.7,22.8,25.38,329.63,.013f);
    voice.swell(13,19.03,21.32,22,24.76,369.99,.007f);
    voice.quartz(4,18.49,293.66,.025f,-.08f);

    // 靠近晶面才再次聽見 A，與穿瀑後的 D 相隔近十一秒。
    voice.swell(15,23.92,26.3,26.65,29.7,146.83,.019f);
    voice.swell(16,27.85,30.53,31.33,34.5,82.40,.026f);
    voice.swell(18,28.7,31.1,32.1,34.46,329.63,.012f);
    voice.quartz(6,29.30,440,.013f,-.35f);

    // 越過晶尖回到第一音，尾聲不再補音。
    voice.swell(20,33.44,34.7,35.1,38.42,49,.043f);
    voice.swell(22,33.65,34.98,35.8,38.24,146.83,.015f);
    voice.swell(23,33.8,35.21,36.25,38.45,293.66,.010f);
    voice.quartz(12,34.17,587.33,.011f,.39f);
}
} // namespace grotto::music
