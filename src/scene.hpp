#pragma once
#include <simd/simd.h>
#include <vector>
#include <array>
#include <cmath>
#include <algorithm>
#include <random>
#include <cstdio>
#include <cstdint>

using V=simd::float3;
using F=simd::float4;
using T=simd::float2;
constexpr float kFrameRate=60.f;
constexpr float kPi=3.14159265359f;
constexpr V up{0,1,0}, right{1,0,0}, front{0,0,1}, white{1,1,1};
inline float sat(float x){return std::clamp(x,0.f,1.f);}
inline float smooth(float a,float b,float x){float t=sat((x-a)/(b-a));return t*t*(3-2*t);}
template<typename A> inline A mix(A a,A b,float t){return a+(b-a)*t;}
inline V unit(V v){return simd::normalize(v);}
inline V crossp(V a,V b){return simd::cross(a,b);}
inline V compass(float a){return {sinf(a),0,cosf(a)};}
inline F vec4(V v,float w){return {v.x,v.y,v.z,w};}
struct Random {
    std::mt19937 engine;
    Random(uint32_t seed=1503):engine(seed){}
    float operator()(float a=0,float b=1){return a+(b-a)*((engine()>>8)*0x1p-24f);}
    float angle(){return (*this)(0,kPi*2);}
    int pick(int n){return int(engine()%n);}
};
inline float hash(int x,int y){
    uint32_t s=uint32_t(x)*0x9e3779b9u+uint32_t(y)*0x7f4a7c15u;
    s=(s^(s>>16))*0x85ebca6bu;s=(s^(s>>13))*0xc2b2ae35u;
    return ((s^(s>>16))>>8)*0x1p-24f;
}
inline float noise(float x,float z){
    int i=floorf(x),j=floorf(z);float a=smooth(0,1,x-i),b=smooth(0,1,z-j);
    return mix(mix(hash(i,j),hash(i+1,j),a),mix(hash(i,j+1),hash(i+1,j+1),a),b);
}
inline float rough(float x,float z){
    return noise(x,z)+.45f*noise(2.24f*x,2.24f*z)+.23f*noise(4.8f*x,4.8f*z)-.84f;
}

// 等距三次 B 樣條讓轉向時的曲率也保持連續。
template<size_t N> inline float spline(const float(&k)[N],float u){
    int i=int(floorf(u));float t=u-i,v=1-t;
    auto at=[&](int j){return k[std::clamp(j,0,int(N)-1)];};
    return (at(i-1)*v*v*v+at(i)*(4-6*t*t+3*t*t*t)+at(i+1)*(4-6*v*v+3*v*v*v)+at(i+2)*t*t*t)/6;
}
inline float roadX(float z){
    static constexpr float x[]={-6,-13,-6, 3,7,-5,-17,-14,-2,4,-2,-10,-7,-1,8,9,-6,-16};
    return spline(x,z/48+3);
}
inline float roadY(float z){
    static constexpr float y[]={13,12,11, 10,8.7,6.2,5.4,6.8,9.5,6.9,3.54,2.01,2.55,5.41,4.66,3.28,5.4,8.7};
    return spline(y,z/48+3)+.05f*sinf(z*.109f);
}
inline float dx(float z){return (roadX(z+.5f)-roadX(z-.5f));}
inline float grade(float z){return (roadY(z+.5f)-roadY(z-.5f));}
inline float bend(float z){return (dx(z+2)-dx(z-2))*.25f;}
inline float roll(float z){return -3.6f*bend(z);}
inline float crown(float d,float z){
    return roll(z)*d-.014f*(sqrtf(d*d+.18f)-.42426f);
}
inline float opening(float z){
    return std::max(smooth(39,103,z)*smooth(193,145,z),smooth(311,369,z)*smooth(452,400,z));
}
inline float terrain(float d,float z){
    float a=fabsf(d),s=std::max(a-3.55f,0.f);
    float base=roadY(z)+crown(std::clamp(d,-3.7f,3.7f),z);
    if(s==0) return base;
    float x=d+roadX(z);
    float g=rough(x*.21f,z*.21f);
    float detail=g*.55f+.24f*rough(x*.64f,z*.64f)+.085f*rough(x*1.9f,z*1.9f);
    float bank=rough(x*.059f+36,z*.061f);
    float slope=d<0?mix(-.08f,-.48f,opening(z))-.2f*smooth(9,25,s):
        .15f+.19f*sinf(z*.032f+.9f)+.12f*cosf(z*.078f-.8f)+.12f*smooth(14,36,s);
    slope-=.306f*smooth(477,517,z)*smooth(642,568,z)*smooth(1,9,s);
    // 稜線背面逐步下降至水面，避免從彎道看到地形的外緣。
    float ridge=slope*s;
    if(d>0)ridge=mix(ridge,slope*35.f-(s-40)*.455f,smooth(31,69,s)*smooth(491,535,z));
    return base-.058f*std::min(s,1.f)+smooth(0,1.7f,s)*detail+
       smooth(.3f,7,s)*(ridge+bank*std::min(s*.38f,4.8f))+
       smooth(14,46,s)*rough(x*.026f,z*.029f)*7;
}
inline V world(float d,float z){return V{roadX(z)+d,terrain(d,z),z};}
inline V terrainNormal(float d,float z){
    float h=fabsf(d)<3.5f?.12f:.18f;
    return unit(crossp(world(d,z+h)-world(d,z-h),world(d+h,z)-world(d-h,z)));
}
inline float distanceAt(float t){return t*12.2f+3.1f*sinf(.36f*t)-1.4f*sinf(.68f*t);}
inline float jointAt(int i){return i*38+6.1f+((i*i*3+13*i+4)%23);}
inline float lane(float z){return 1.30f+.064f*sinf(z*.051f)+.038f*sinf(z*.099f)+4.8f*bend(z);}

struct Frame {
    F eye,axisX,axisY,axisZ, lens, sun, vehicle, side, top, look, pupil, data, auxiliary;
};
inline Frame camera(float t,int w,int h,float jx,float jy,float ox,float oy,int pass,float sample){
    float z=distanceAt(t),d=lane(z);
    float yaw=atanf((roadX(z+1.5f)+lane(z+1.5f)-roadX(z-1.5f)-lane(z-1.5f))/3);
    float pitch=atanf((roadY(z+1.65f)+crown(d,z+1.65f)-roadY(z-1.65f)-crown(d,z-1.65f))/3);
    float bank=roll(z)-.013f+1.5f*bend(z);
    float vibration=.00145f*sinf(25.4f*t)+.00066f*sinf(48.5f*t)+.00023f*sinf(89*t);
    vibration+=.0028f*(noise(z*.81f,36.f)-.5f);
    pitch+=.00085f*sinf(8.7f*t+.6f*sinf(5*t))+.24f*vibration;
    bank+=.0015f*sinf(5.8f*t)+.00037f*cosf(27*t);
    V f=unit(compass(yaw)+up*tanf(pitch)),r=unit(crossp(up,f)),u=crossp(f,r);
    r=r*cosf(bank)+u*sinf(bank);u=crossp(f,r);
    V car=world(d,z)+up*(1.327f+vibration+.0036f*sinf(7.9f*t));
    float glance=smooth(.2f,.91f,opening(z));
    float pan=.019f+5.2f*bend(z+4)-glance*.065f+.0073f*sinf(1.16f*t)+.003f*sinf(3.1f*t);
    float finale=smooth(36.1f,39.8f,t);
    pan-=.044f*smooth(26.4f,29.5f,t)*smooth(33.7f,30.4f,t)+.022f*finale;
    float tilt=-.004f+.003f*sinf(1.29f*t)+.0017f*sinf(4.1f*t)-pitch*.29f+.018f*finale;
    V dir=unit(f+r*tanf(pan)+u*tilt);
    V ax=unit(crossp(unit(u+up*.34f),dir)), ay=crossp(dir,ax);
    V pupil=V{.007f*sinf(1.6f*t)-.023f*glance,.0039f*sinf(2.25f*t)+.0014f*sinf(9*t),.004f*sinf(t*1.3f)};
    V origin=car+r*pupil.x+u*pupil.y+f*pupil.z;
    float tx=.955f,ty=tx*h/w;
    float shiftX=jx*(2*tx/w),shiftY=jy*(2*ty/h);
    if(pass==0){
        origin+=ax*ox+ay*oy;
        shiftX-=ox/22;shiftY-=oy/22;
    }else if(pass==1){
        origin=car-u*2.654f;dir=f;ax=r;ay=u;tx=1.42f;ty=.82f;shiftX=0;shiftY=.22f;
    }else if(pass==2){
        origin=car+f*.46f+r*.38f+u*.13f;dir=-f;ax=r;ay=u;
        tx=.38f;ty=.155f;shiftX=0;shiftY=-.032f;
    }else if(pass==5){
        origin.y=-origin.y;
        ax.y=-ax.y;ay.y=-ay.y;dir.y=-dir.y;
    }else if(pass==4){
        // 鏡射車艙中的視點，用於擋風玻璃內側的反射。
        V normal=unit(1.19f*u+f);
        auto reflect=[&](V v){return v-2.f*normal*simd::dot(v,normal);};
        V point=car+f*.664f;
        origin=point+reflect(origin-point);
        dir=reflect(dir);ax=reflect(ax);ay=reflect(ay);
        tx*=1.2f;ty*=1.2f;shiftX=0;shiftY=0;
    }
    float az=-.424f,el=.121f;
    Frame a;
    a.eye=vec4(origin,t);a.axisX=vec4(ax,tx);a.axisY=vec4(ay,ty);
    a.axisZ=vec4(dir,float(pass));a.lens=F{shiftX,shiftY,float(w),float(h)};
    a.sun=vec4(compass(az)*cosf(el)+up*sinf(el),.00575f);
    a.vehicle=vec4(car,z);a.side=vec4(r,bend(z+2)*37.f);
    a.top=vec4(u,glance);a.look=vec4(f,0);
    a.pupil=vec4(pupil,sample);float speed=(distanceAt(t+.125f)-distanceAt(t-.125f))*4*sqrtf(1+dx(z)*dx(z)+grade(z)*grade(z));
    int segment=int(floorf(z/38))-(pass==2?2:1);
    a.data=F{t*kFrameRate,0,0,speed};
    a.auxiliary=F{jointAt(segment),jointAt(segment+1),jointAt(segment+2),jointAt(segment+3)};
    return a;
}

enum Kind:uint32_t {Ground=0,Bark=1,Birch=2,Granite=3,Pine=4,Leaf=5,Tuft=6,
                    Wood=7,Steel=8,Reflector=9,Litter=10,Paint=11,Fir=12,Seed=13,Bole=14,Bird=15,Flutter=16,
                    Dash=20,Rim=21,Stitch=22,Cowl=23,Trim=24,Pillar=25,
                    Rubber=26,Chrome=27,Mirror=28,Hood=29,Gauge=30,Glass=31,Vent=32};
struct Triple {float x,y,z;};
struct Vertex {
    Triple p,n;
    T uv;
    Triple rgb;
    uint32_t mat;
};
static_assert(sizeof(Vertex)==48);
struct Batch{uint32_t first,n;float lo,hi,limit;int type;};
struct Mesh {
    std::vector<Vertex> v;
    std::vector<uint32_t> indices;
    std::vector<Batch> batches;
    Random rand;
    uint32_t vertex(V p,V n,T uv,V color,int mat){
        v.push_back({{p.x,p.y,p.z},{n.x,n.y,n.z},uv,{color.x,color.y,color.z},uint32_t(mat)});
        return uint32_t(v.size()-1);
    }
    void quad(uint32_t a,uint32_t b,uint32_t c,uint32_t d){
        indices.insert(indices.end(),{a,b,c,a,c,d});
    }
    void finish(float lo,float hi,float limit,int type=0){
        uint32_t first=batches.empty()?0:batches.back().first+batches.back().n;
        if(first<indices.size())batches.push_back({first,uint32_t(indices.size()-first),lo,hi,limit,type});
    }
    void tube(V a,V b,float ra,float rb,V rgb,int mat,int sides=6,float offset=0){
        V axis=unit(b-a);V nx=unit(crossp(axis,fabsf(axis.y)>.8f?right:up)),ny=crossp(axis,nx);
        float length=simd::length(b-a);uint32_t j=v.size();
        for(int i=0;i<=sides;i++){
            float s=float(i)/sides,theta=2*kPi*s;
            V n=nx*cosf(theta)+ny*sinf(theta);
            V normal=unit(n+axis*((ra-rb)/length));
            vertex(a+n*ra,normal,T{s,offset},rgb,mat);
            vertex(b+n*rb,normal,T{s,offset+length},rgb,mat);
            if(i)quad(j-2,j-1,j+1,j);
            j+=2;
        }
    }
    void panel(V a,V b,V c,V d,V n,V rgb,int mat){
        auto j=vertex(a,n,{0,0},rgb,mat);vertex(b,n,{1,0},rgb,mat);
        vertex(c,n,{1,1},rgb,mat);vertex(d,n,{0,1},rgb,mat);
        quad(j,j+1,j+2,j+3);
    }
    void wildwood(V a,V b,float radius,V tint,int mat,Random& rng);
    void roadside();
    void islands();
    void landscape();
    void plant(V p,float h,float R,bool broad,bool far);
    void bough(V p,V dir,V span,V tint,int kind,int tile,float anchor);
    void granite(V p,V scale,int quality);
    void interior();
    void airborne();
};
