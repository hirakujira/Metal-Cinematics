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
struct Triple {float x,y,z;};
