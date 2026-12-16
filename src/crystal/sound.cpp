#include "hydrology.hpp"
#include "music/score.hpp"
#include <cmath>
#include <algorithm>
#include <cstdio>
#include <vector>
#include <random>

namespace {
constexpr int fs=grotto::music::sampleRate, N=fs*40;
constexpr double tau=6.283185307179586;
using Pair=grotto::music::Frame;
std::vector<Pair> air(N), water(N), score(N), verb(N), masterBus(N);
// 固定舊版水流與撞水聲在亂數序列的位置，調整水滴或配樂時才能保留其他聲音。
constexpr unsigned sceneSeed=375,streamOffset=137088,impactOffset=1086;
std::mt19937 rng(sceneSeed);
float randf(float a=0,float b=1){return a+(b-a)*((rng()>>8)*0x1p-24f);}
float noise(){return randf(-1,1);}
float ramp(float a,float b,float x){
    float t=std::clamp((x-a)/(b-a),0.f,1.f);return t*t*(3-2*t);
}
float bell(float t,float center,float radius){float x=(t-center)/radius;return expf(-x*x);}
void pan(std::vector<Pair>& bus,int i,float sample,float p){
    if(i<0||i>=N)return;
    bus[i].l+=sample*sqrtf(.5f-.5f*p);bus[i].r+=sample*sqrtf(.5f+.5f*p);
}
struct Filter {
    float state=0, k;
    Filter(float f):k(1-expf(-tau*f/fs)){}
    float operator()(float v){state+=k*(v-state);return state;}
};
struct Surf {
    Filter sub{24}, low{95}, mid{550}, high{2100}, top{8000}, rumble{200}, lfo{4}, spray{18};
    float next(float stream,float splash,float wind){
        float n=noise(), g=.94f+5.f*lfo(noise())+2.3f*spray(noise());
        float a=sub(n),b=low(n),c=mid(n),d=high(n),e=top(n);
        return (g*stream*(.71f*(c-b)+.31f*(d-c)+.16f*(e-d))
              + splash*(.42f*(e-d)+.65f*(d-b))*g+wind*rumble(3.0f*(b-a)));
    }
};
// 氣泡振動的上滑音隨半徑縮小而加快。水滴的撞擊與氣泡延遲幾毫秒分別抵達。
void drop(std::vector<Pair>& bus,double t,float f,float a,float p,float life,float bend,float hiss){
    int start=round(t*fs);double phase=0;Filter wave(f*1.37f);
    for(int k=0;k<life*7*fs;k++){
        float u=k/(life*fs);
        phase+=tau*(f/fs)*(1+bend*(1-expf(-u*1.38f)));
        float v=(sinf(phase)+.14f*sinf(phase*1.98f))*expf(-u)*(1-expf(-u*27));
        float crack=hiss*wave(noise())*expf(-u*4.4f);
        pan(bus,start+k,a*(v+crack),p);
    }
}
void drip(float t,float p,float f,float a){
    drop(air,t,f*2.8f,.33f*a,p,.006f,.1f,2.5f);
    drop(air,t+.009,f*.83f,.88f*a,p,.019f,.62f,.32f);
    drop(air,t+.064,f*1.85f,.16f*a,p,.012f,.23f,.51f);
    drop(air,t+.150,f*1.38f,.25f*a,p,.014f,.49f,.81f);
}
void stream(){
    drip(.43f,-.32f,684,.35f);
    drip(2.46f,.56f,1198,.061f);
    drip(8.672f,.63f,1150,.074f);
    drip(11.22f,-.62f,830,.086f);
    drip(13.16f,.37f,1422,.045f);
    drip(15.84f,-.64f,741,.083f);
    drip(22.76f,-.51f,803,.055f);
    rng.seed(sceneSeed);
    rng.discard(streamOffset);
    for(int n=0;n<18600;n++){
        float t=randf(0,40),j=randf(),r=randf(),p=noise()*.92f;
        float gush=.31f*bell(t,17.98f,1.25f)+.89f*bell(t,18.243f,.32f);
        float side=1+gush*p*.26f*std::tanh(6.f*(t-18.24f));
        float power=(.00095f+.0031f*bell(t,12.85f,3.7f)+.012f*gush+.0028f*bell(t,22.87f,4.7f)+.003f*bell(t,8.2f,.48f));
        float f=480*std::exp(2.44f*j);
        drop(air,t,f,side*power*r*r*r,p,randf(.002f,.011f),randf(.08f,.39f),1.6f);
    }
    for(float t0:{4.12f,4.59f,5.84f,6.67f,7.21f,7.84f}){
        float p=randf(-.64f,.63f);
        for(int i=0;i<42;i++){
            float t=t0+randf(-.16f,.21f),x=randf(),f=120*expf(2.3f*x);
            drop(water,t,f,randf(.002,.026)*(.9f-.59f*x),std::clamp(p+noise()*.19f,-.9f,.9f),randf(.007f,.033f),randf(.1f,.67f),.44f);
        }
    }
    Surf l,r,m;Filter lp(143),rp(156),lp2(307),rp2(288);
    for(int i=0;i<N;i++){
        float t=double(i)/fs;
        float rush=.35f*bell(t,18.07,1.13)+.49f*bell(t,18.236,.241);
        float reveal=ramp(15.23,19.85,t)*ramp(39.8,33,t),dive=bell(t,3.84,.34)+bell(t,7.71,.47);
        float near=bell(t,10.28,3.4), neck=bell(t,16.34,1.04), shift=bell(t,33.04,1.34);
        float stream=.028+.071*reveal+.044*near+.09*dive+.13*rush+.017*neck;
        float bright=.165*rush+.057*dive+.0054*near;
        float wind=.066+.093*reveal+.09*near+.116*neck+.26*rush+.14*shift;
        float center=m.next(stream,bright,wind)*(.47f+.14f*rush);
        air[i].l+=center+(.81f+.14f*rush)*l.next(stream,bright,wind);
        air[i].r+=center+(.82f+.14f*rush+.09f*reveal)*r.next(stream,bright,wind);
        water[i].l+=lp2(lp(air[i].l*.28f+(.45f+.97f*dive)*noise()));
        water[i].r+=rp2(rp(air[i].r*.28f+(.45f+.93f*dive)*noise()));
    }
}
// 水簾落在罩面的聲音來自同一批碰撞。先傳出短促的低頻敲擊，
// 水珠破碎的細聲再從接觸點往外散。
void housing(){
    grotto::PortFilm film;
    film.prepare();
    if(film.hits.empty())return;
    for(auto& h:film.hits){
        float p=std::clamp(sinf(h.uv.x)*cosf(h.uv.y),-.93f,.93f);
        float size=ramp(.011f,.116f,h.radius);
        float a=std::sqrt(h.weight)*(.0034f+.0154f*size);
        float tone=randf(760.f,1320.f)/(1.f+size*2.1f);
        drop(air,h.time,tone,a,p,.0031f+.013f*size,.28f,6.1f);
        for(int j=0;j<4;j++){
            float delay=randf(.0014f,.057f);
            float pitch=randf(1051.f,4574.f);
            drop(air,h.time+delay,pitch,randf(.073f,.27f)*a,p,.0047f,.36f,1.87f);
        }
    }
    float begin=film.hits.front().time;
    float end=film.hits.back().time;
    Filter l(78),r(102),left(1620),right(1870);
    for(int i=int(begin*fs);i<std::min(N,int((end+.37f)*fs));i++){
        float t=i/float(fs);
        float weight=ramp(begin,begin+.013f,t)*ramp(end+.37f,end,t)*expf(-12.1f*(t-begin));
        float n=noise();
        Pair s=air[i];
        air[i].l+=weight*(.294f*l(n+.33f*noise())+.36f*(left(s.l)-s.l));
        air[i].r+=weight*(.261f*r(n+.39f*noise())+.33f*(right(s.r)-s.r));
    }
}
void room(){
    // 八條互質長度的延遲線經正交矩陣混合，讓洞穴空間的殘響隨距離擴散。
    constexpr int len[]={1613,2069,2407,2887,3209,3893,4751,5381};
    float dl[8][5381]={},s[8]={},hp[8]={},f[8]={};
    for(int j=0;j<8;j++)f[j]=powf(.001f,len[j]/(fs*4.9f));
    int taps[]={0,1049,1943,2729,4021,6871};
    for(int i=0;i<N;i++){
        double t=double(i)/fs;
        float u=ramp(3.64,4.04,t)*ramp(7.96,7.5,t), near=1-ramp(15,18,t);
        float occlusion=1-.48f*bell(t,16.42,.59f)-.32f*bell(t,18.72,.39f);
        float dry=(1-u)*occlusion;
        Pair q{air[i].l*dry+u*water[i].l,air[i].r*dry+u*water[i].r};
        masterBus[i]={q.l+score[i].l,q.r+score[i].r};
        verb[i]={q.l*(1-.76f*u)+score[i].l*.94f,q.r*(1-.76f*u)+score[i].r*.94f};
        float l=0,r=0,g=1;
        for(int j=0;j<6;j++){
            int k=i-taps[j];if(k<0)break;
            l+=(j&1?verb[k].r:verb[k].l)*g;
            r+=(j&1?verb[k].l:verb[k].r)*g;
            g*=-.63f;
        }
        float a[8];
        for(int j=0;j<8;j++){
            float z=dl[j][i%len[j]];
            s[j]+=(.41f-.14f*u)*(z-s[j]);hp[j]+=.0047f*(s[j]-hp[j]);
            a[j]=(s[j]-hp[j])*f[j];
        }
        float ll=(a[0]-a[3]+a[6]-a[5]),rr=(a[1]+a[4]-a[7]-a[2]);
        float v=.23f-.063f*near-.10f*u;
        masterBus[i].l+=ll*v+(l-verb[i].l)*.236f;
        masterBus[i].r+=rr*v+(r-verb[i].r)*.236f;
        for(int k=1;k<=4;k*=2)for(int j=0;j<8;j+=k*2)for(int m=j;m<j+k;m++){
            float x=a[m],y=a[m+k];a[m]=x+y;a[m+k]=x-y;
        }
        for(int j=0;j<8;j++)dl[j][i%len[j]]=a[j]*.35355339f+(j&1?l:r)*(j&2?.34f:-.34f);
        float env=ramp(0,.35,t)*ramp(40,38.71,t);
        masterBus[i].l*=env;masterBus[i].r*=env;
    }
}
}
int main(){
    stream();
    grotto::music::compose(score,rng);
    rng.discard(impactOffset);
    housing();
    room();
    if(fwrite(masterBus.data(),sizeof(Pair),N,stdout)!=N)return 1;
    return 0;
}
