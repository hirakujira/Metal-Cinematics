#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal;
using namespace metal::raytracing;

constant float PI=3.14159265359f;
constant float TAU=6.28318530718f;
constant float3 Y=float3(0,1,0);
constant float3 GOLD=float3(1.0,.738,.452);
constant float3 COOL=float3(.40,.71,1.0);
constant float3 ICE=float3(.129,.747,.924);
constant float3 AMETHYST=float3(.576,.269,1);
constant float3 DEEP=float3(.021,.201,.285);
constant float3 WHITE=float3(1);
constexpr sampler tiled(coord::normalized,address::repeat,filter::linear,mip_filter::linear);
constexpr sampler linearEdge(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);

constexpr sampler mirror(coord::normalized,address::mirrored_repeat,filter::linear,mip_filter::linear);
using RockMaps=array<texture2d<float>,MINERAL_COUNT>;
struct RockVertex { float4 p,n; };
constant int facetCount=24;
struct Crystal { float4 base,ex,ey,ez; float4 plane[facetCount]; };
struct View { float4 eye,u,v,forward,lens; };
struct Settings { View a,b;uint4 pixels,run;float4 values; };
struct Scene {
    device const RockVertex* v;
    device const uint* ix;
    device const Crystal* gems;
    device const float4* light;
    device const float4* bounce;
};
struct Hit { float t; int kind; float3 n; float4 lum; float tone; float4 indirect; };
inline float sq(float x){return x*x;}
inline float sq2(float2 v){return dot(v,v);}
inline float sq3(float3 v){return dot(v,v);}
inline float sat(float x){return saturate(x);}
inline float fade(float a,float b,float x){float y=sat((x-a)/(b-a));return y*y*(3-2*y);}
inline float gauss(float x){return exp(-x*x);}
inline float peak(float3 c){return max(c.x,max(c.y,c.z));}
inline float luma(float3 c){return dot(c,float3(.2126,.7152,.0722));}
inline uint scramble(uint x){
    x^=x>>16;x*=0x7feb352du;x^=x>>15;x*=0x846ca68bu;x^=x>>16;return x;
}
inline float rnd(uint x){return float(scramble(x)>>8)*5.96046447754e-8f;}
inline float chash(int2 p){return rnd(as_type<uint>(p.x)*0xb5297a4du+as_type<uint>(p.y)*0x68e31da4u);}
inline float noise2(float2 p){
    int2 i=int2(floor(p));float2 s=fract(p);s=s*s*(3-2*s);
    return mix(mix(chash(i),chash(i+int2(1,0)),s.x),mix(chash(i+int2(0,1)),chash(i+1),s.x),s.y);
}
inline float fbm(float2 q){
    float2 p=float2(.8*q.x-.6*q.y,.6*q.x+.8*q.y);
    return noise2(q)*.55f+noise2(2.36f*p+4.7f)*.271f+noise2(4.81f*q-2.9f)*.126f+noise2(9.27f*p)*.053f;
}
inline float value3(float3 p){
    float layer=floor(p.z);
    float2 uv=p.xy+layer*float2(37,113);
    float f=fract(p.z);f=f*f*(3.f-2.f*f);
    return mix(noise2(uv),noise2(uv+float2(37,113)),f);
}
inline float mineral(float3 p){
    float3 q=.8f*p.yzx+.6f*float3(p.x,-p.z,p.y);
    return .51f*value3(p)+.274f*value3(2.21f*q)+.15f*value3(p*4.81f)+.066f*value3(q*8.65f);
}
inline float3 safeUnit(float3 v){return v*rsqrt(max(1.e-16f,dot(v,v)));}
inline float3 oriented(float3 n,float3 d){return dot(n,d)>0?-n:n;}
inline float fren(float ci,float eta){
    float k=1-eta*eta*(1-ci*ci);
    if(k<=0)return 1;
    float ct=sqrt(k);
    return .5f*(sq((eta*ci-ct)/(eta*ci+ct))+sq((ci-eta*ct)/(ci+eta*ct)));
}
inline float3 rndSphere(uint i,uint n,float u){
    float z=1-(2*float(i)+1)/float(n);
    float a=TAU*fract(float(i)*.61803398875f+u);
    return float3(sqrt(max(0.f,1-z*z))*cos(a),z,sqrt(max(0.f,1-z*z))*sin(a));
}
inline Hit castRay(instance_acceleration_structure tree,Scene sc,float3 o,float3 d,float tmin,float tmax){
    intersector<triangle_data,instancing> test;
    test.assume_geometry_type(geometry_type::triangle);
    test.force_opacity(forced_opacity::opaque);
    auto info=test.intersect(ray(o,d,tmin,tmax),tree);
    if(info.type==intersection_type::none)return Hit{tmax,-1,Y,float4(1),1,float4(0)};
    uint j=(info.user_instance_id+info.primitive_id)*3;
    uint a=sc.ix[j],b=sc.ix[j+1],c=sc.ix[j+2];
    float2 bc=info.triangle_barycentric_coord;
    float3 q=float3(1-bc.x-bc.y,bc);
    float4 n=q.x*sc.v[a].n+q.y*sc.v[b].n+q.z*sc.v[c].n;
    int type=int(sc.v[a].p.w);
    float4 illum=float4(1);
    if(type<32)illum=q.x*sc.light[a]+q.y*sc.light[b]+q.z*sc.light[c];
    float4 indirect=0;
    if(sc.bounce)indirect=q.x*sc.bounce[a]+q.y*sc.bounce[b]+q.z*sc.bounce[c];
    return Hit{info.distance,type,safeUnit(n.xyz),illum,n.w,indirect};
}
inline float3 regionKey(float3 p){
    float3 direction=safeUnit(float3(1.9,3.75,2.2)-p);
    direction=mix(direction,safeUnit(float3(1.13,20.91,24.1)-p),fade(3,8,p.z));
    return safeUnit(mix(direction,SUN,fade(22.f,32.f,p.z)));
}
kernel void visibility(constant Settings& f [[buffer(0)]],instance_acceleration_structure tree [[buffer(1)]],
    device const RockVertex* points [[buffer(2)]],device const uint* indices [[buffer(3)]],device float4* cache [[buffer(5)]],uint tid [[thread_position_in_grid]]){
    uint lanes=f.run.z,index=tid/lanes+f.run.x,first=tid%lanes;
    RockVertex v=points[index];
    if(v.p.w>=32){if(first==0)cache[index]=float4(1);return;}
    float3 p=v.p.xyz, key=regionKey(p);
    float eps=mix(.0006f,.022f,fade(1,10,p.z));
    float rad=mix(.48f,8.f,fade(1,12,p.z));
    uint n=f.run.y;
    float u=rnd(index),sum=0,sky=0,sun=0,w=0,spill=0;
    float3 opening=float3(7.52f,2.34f,32.9f)-p;
    bool arch=p.z>5&&p.z<33&&abs(p.x)<17.f&&p.y<17.f;
    intersector<triangle_data,instancing> test;
    test.assume_geometry_type(geometry_type::triangle);
    test.force_opacity(forced_opacity::opaque);
    for(uint i=first;i<n;i+=lanes){
        float3 d=rndSphere(i,n,u);
        auto h=test.intersect(ray(p,d,eps,rad*2),tree);
        float t=h.type==intersection_type::none?2.f:h.distance/rad;
        float ao=1.f-exp(-3*t);
        float wi=abs(dot(d,v.n.xyz));
        sum+=wi*ao;sky+=wi*ao*sat(.5f+.5f*d.y);w+=wi;
    }
    for(uint i=first*4;i<n;i+=lanes*4){
        float3 d=rndSphere(i,n,u);
        float3 l=safeUnit(key+d*mix(.1f,solarRadius(),fade(25,38,p.z)));
        auto z=test.intersect(ray(p,l,eps,p.z<30?rad*1.5f:132.f),tree);
        bool clear=z.type==intersection_type::none;
        sun+=float(clear);
        if(arch){
            float3 delta=opening+d*float3(3.3f,1.54f,.12f);
            auto other=test.intersect(ray(p,safeUnit(delta),eps,max(2*eps,length(delta)-eps)),tree);
            spill+=float(other.type==intersection_type::none);
        }
    }
    if(lanes>1){
        sum=simd_sum(sum);sky=simd_sum(sky);w=simd_sum(w);
        sun=simd_sum(sun);spill=simd_sum(spill);
        if(first!=0)return;
    }
    cache[index]=float4(sum/max(w,.001f),sky/max(w,.001f),sun/float((n+3)/4),spill/float((n+3)/4));
}
