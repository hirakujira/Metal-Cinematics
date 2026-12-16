#include "world.hpp"

namespace grotto {
static float length2(float a,float b){return sqrtf(a*a+b*b);}
static float oval(float x,float z,float w,float d){return length2(x/w,z/d);}
static float chip(float t,float a){return a*(floorf(t/a)+smooth(.33f,.67f,t/a-floorf(t/a)));}
float World::disp(float x,float y)const{
    float u=(x-floorf(x))*mapW,v=(y-floorf(y))*mapH;
    int i=std::min(int(u),mapW-1),j=std::min(int(v),mapH-1);
    return displacement[j*mapW+i]*(1/255.f)-.47f;
}
float World::calcite(V p)const{
    auto reflected=[](float x){return 1.f-fabsf(x-2.f*floorf(x*.5f)-1.f);};
    float u=reflected(.59f*p.x+.38f*p.z+.14f*p.y)*(reliefW-1);
    float v=reflected(.47f*p.y+.41f*p.z-.11f*p.x)*(reliefH-1);
    int i=std::min(int(u),reliefW-2),j=std::min(int(v),reliefH-2);
    auto row=[&](int k){
        auto a=&relief[k*reliefW+i];return mix(float(a[0]),float(a[1]),u-i);
    };
    return mix(row(j),row(j+1),v-j)/255.f-.49f;
}
float World::height(float x,float z)const{
    float b=rough(x*.23f,z*.27f),c=rough(x*.66f,z*.88f);
    float h=-.236f-.077f*z+.23f*(x-.19f)+.136f*b+.085f*c+.029f*rough(x*13,z*15);
    h+=.123f*smooth(.17f,.47f,x)*smooth(2.24f,.47f,z);
    h=mix(h,-1.45f+.51f*b+.24f*c+.012f*x,smooth(1,5,z));
    h+=smooth(1.8f,6.f,fabsf(x-.17f*z))*1.92f*smooth(32,17,z);
    float r=oval(x+1.3f,z-kLakeZ,13.f,8.87f)+.063f*b+.035f*c;
    float ground=4.4f-r*3.86f-.64f*r*r+.65f*b+.22f*c;
    // 東側沿兩條節理塌入湖中，保留偏西的肩部；避免遠看只剩一整圈等高的礫岸。
    float slump=smooth(-.71f,7.84f,x)*smooth(.259f,.83f,r);
    float gullies=rough(.319f*x+.117f*z,.241f*z-.223f*x);
    ground-=.43f*smooth(.88f,1.1f,r)+slump*(.97f+.77f*gullies);
    ground-=.77f*smooth(79.67f,87.66f,z)*smooth(-8.f,3.61f,x);
    float ring=length2(x*.088f,(z-kLakeZ)*.083f);
    float lake=-3.f-8.9f*smooth(1.02f,2.5f,ring)+1.8f*rough(.076f*x,.061f*z)+.81f*b+.34f*c;
    float bed=std::max(lake,ground);
    bed=mix(bed,chip(bed,.47f),.55f);
    // 淺色礫石形成一條淹沒的山脊。越過潛脊後湖床迅速下降。
    float s=.72f*(x-1.6f)-.694f*(z-72.f);
    float d=.694f*(x-1.6f)+.72f*(z-72.f)-1.54f*sinf(.38f*s)-1.21f*b;
    float crest=-1.57f-.051f*s-.48f*fabsf(d)+1.86f*b+.89f*c+.61f*rough(.57f*s,.48f*d);
    crest-=.066f*d*d+.081f*powf(std::max(s-32.f,0.f),2.f)+.18f*powf(std::min(0.f,s+4.f),2.f);
    float toe=.38f*(x-3.16f)-.925f*(z-71.44f);
    float w=.925f*(x-3.16f)+.38f*(z-71.44f)-1.49f*sinf(.21f*toe);
    float sand=-1.72f-.034f*toe-.154f*w*w+1.67f*b+.67f*c-.29f*powf(std::max(0.f,toe-23.82f),2.f);
    sand-=.07f*powf(std::min(0.f,toe),2.f);
    bed=std::max(bed,std::min(-.41f,std::max(crest,sand)));
    return mix(h,bed,smooth(30,45,z));
}

void World::floor(){
    auto plane=[&](float x0,float x1,float z0,float z1,int nx,int nz){
        surface(nx,nz,[&](float a,float b){
            float x=mix(x0,x1,a),z=mix(z0,z1,b);
            return V{x,height(x,z),z};
        },Pebble,1,false);
    };
    plane(-3.8f,3.8f,-3,4,206,185);
    plane(-17,27,3.99f,32,200,168);
    plane(-87,87,31.99f,174,draft?451:940,draft?365:820);
    // 沿著淺水處散布礫石，讓水面下的折射也有清楚的尺度基準。
    for(int i=0;i<1150;i++){
        float x=rng(-1.6f,2.1f),z=rng(-.56f,4.78f),r=rng(.006f,.111f);
        float h=height(x,z);
        boulder({x,h-r*.16f,z},{r,.61f*r,r*rng(.5f,1.26f)},6,rng.pick(7)?Pebble:Chalk,rng.angle(),.76f);
    }
    for(int i=0;i<1250;i++){
        float a=rng.angle(),r=rng(.65f,1.8f);
        float x=13.6f*cosf(a)*r-1.12f,z=kLakeZ+9.48f*sinf(a)*r,s=rng(.095f,.83f);
        if(i<125)s*=1.59f;
        float ridge=smooth(85.f,76.f,z)*smooth(9.7f,2.93f,x);
        s*=1.f-ridge*.61f;
        boulder({x,height(x,z)-.32f*s,z},{s,rng(.44f,1.22f)*s,rng(.51f,1.3f)*s},s>.8f?15:8,rng.pick(5)?Obsidian:Sinter,rng.angle());
    }
}
void World::boulder(V center,V scale,int n,int type,float rotation,float irregular){
    float seed=rng(0.f,137.f),tone=rng(.57f,1.27f),sx=rng(-.21f,.21f),sz=rng(-.12f,.12f);
    float se=rng(2.05f,4.2f);
    float slope=rotation,si=sinf(slope),co=cosf(slope);
    int m=std::max(n/2,4);
    if(draft&&n>20){n=(n*2)/3;m=(m*2)/3;}
    surface(n,m,[&](float u,float v){
        float a=u*kPi*2,f=(v-.5f)*kPi;
        float y=sinf(f),x=cosf(a)*cosf(f),z=sinf(a)*cosf(f);
        V b={x,y,z};
        b*=1.f/powf(powf(fabsf(x),se)+powf(fabsf(y),se)+powf(fabsf(z),se),1.f/se);
        float k=rough(1.3f*b.x+.39f*b.z+seed,.98f*b.y+b.z-seed);
        float line=rough(b.z*2.6f+b.x*2.1f+seed,5.6f*b.y+b.x*.56f);
        float r=1.f+irregular*(k*.28f+.116f*line);
        if(n>=21)r+=irregular*(.051f*rough(x*9.7f+y*5.f,seed+z*12)+.097f*disp(.43f*b.x+.24f*b.z+seed,.7f*y-.14f*b.z));
        if(n>=15)r+=std::min(.21f,.33f/(.46f+simd::length(scale)))*calcite(center+b*scale);
        V edge=b*r;
        edge.y=mix(edge.y,chip(edge.y,.24f),.24f*irregular);
        edge.x+=sx*b.y;edge.z+=sz*b.y;
        V pt=scale*edge;
        return center+V{pt.x*co+pt.z*si,pt.y,pt.z*co-pt.x*si};
    },type,tone);
}
void World::tooth(V root,V axis,float r,int n,int type,bool collar){
    float seed=rng(1,40),dx=rng(-.24,.24)*r,dz=rng(-.28,.28)*r;
    float t=rng(.5f,1.45f);
    surface(n,n,[&](float u,float v){
        // 繞過側廳時會從斜上方看到垂生鈣華的根。上端沿岩簷反向收束，
        // 把薄殼封回母岩，保留根部與水蝕溝之間的暗隙。
        float cap=collar?1-sat(v/.216f):0.f;
        if(collar)v=sat((v-.216f)/.784f);
        float a=(collar&&axis.y<0?-u:u)*2*kPi;
        float k=rough(cosf(a)*2.5f+seed+v*.62f,sinf(a)*2.5f+seed);
        float rim=powf(1-v,.78f)*(.69f+.96f*expf(-v*8.f))*(1+.42f*k+.12f*rough(seed+v*9,cosf(a)*4));
        if(cap>0)return root-unit(axis)*(.91f*r*cap)+compass(a)*(r*rim*sqrtf(1-cap*cap));
        return root+v*axis+compass(a)*r*rim+V{dx*v,0,dz*v};
    },type,t);
}
void World::rim(V a,V b,float depth,int n,int type){
    float seed=rng(0,84);V d=b-a;
    V out=unit(crossp(up,d));out.y=0;
    surface(n,36,[&](float u,float v){
        float t=.1f+v*3.93f;
        float id=simd::length(d)*u;
        float ridge=rough(seed+.67f*id,v*.48f)+.53f*rough(2.2f*id,v*1.2f);
        float y=std::min(.65f,.72f*cosf(t))+.052f*ridge+.016f*rough(id,v*24);
        float e=sinf(t)+.12f*ridge+.22f*rough(id*.22f,seed+v*.51f);
        return a+u*d+depth*(up*y+out*e);
    },type,1.04f,false);
}
} // namespace grotto
