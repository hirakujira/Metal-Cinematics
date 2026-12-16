// 由山壁外向主晶發射分色的光束。直接與帶有破損的主晶網格求交，之後的交點與
// 攝影機路徑共用主晶外殼與解理。光線抵達湖面時記錄基準平面上的位置。
constant float2 lakeOrigin=float2(-18.f,42.f);
constant float lakeSpan=64.f;
inline float etaQuartz(float band){return 1.538f+.004f*band+.002f*band*band;}
inline void splatPrism(float2 q,float strength,uint size,device atomic_uint* out){
    float2 p=(q-lakeOrigin)*(float(size)/lakeSpan)-.5f;
    if(any(p<0.f)||any(p>=float(size-1)))return;
    uint2 cell=uint2(p);
    float2 f=fract(p);
    uint4 v=uint4(strength*float4(1-f.x,f.x,1-f.x,f.x)*float4(1-f.y,1-f.y,f.y,f.y)+.5f);
    int k=cell.y*size+cell.x;
    atomic_fetch_add_explicit(out+k,v.x,memory_order_relaxed);
    atomic_fetch_add_explicit(out+k+1,v.y,memory_order_relaxed);
    atomic_fetch_add_explicit(out+k+size,v.z,memory_order_relaxed);
    atomic_fetch_add_explicit(out+k+size+1,v.w,memory_order_relaxed);
}
// 軌跡長度估計法。每條光路逐段交給體素，權重為該段長度乘剩餘能量。
// 三色共用起點與分層亂數，僅折射率和逐段吸收係數不同。以定點數
// 累加，避免分機的執行緒順序在晶內造成不同的火點。
constant float pathPrecision=256.f;
constant float pathRate=18.f;
inline float storeFlight(device atomic_uint* field,float3 q,float3 dir,float len,
                         float power,float area,uint component,float phase){
    if(len<.00002f||power<.00013f)return power;
    int sections=clamp(int(ceil(len*2.31f)),1,10);
    float span=len/float(sections);
    int taps=clamp(int(ceil(span*pathRate)),1,29);
    float step=span/float(taps);
    for(int j=0;j<sections;j++){
        float extinction=growthZone(q+.5f*span*dir).extinction[component];
        float3 origin=volumePosition(q);
        float3 delta=dir*(float(volumeRate)*step);
        phase=fract(phase+.618033989f);
        float value=power*(area*step*pathRate*pathPrecision)*exp(-phase*extinction*step);
        float falloff=exp(-step*extinction);
        for(int k=0;k<taps;k++){
            int3 voxel=int3(floor(origin+(float(k)+phase)*delta));
            if(all(voxel>=0)&&all(voxel<int3(volumeWidth,volumeHeight,volumeWidth))){
                uint a=uint(voxel.x+(voxel.y+voxel.z*volumeHeight)*volumeWidth);
                atomic_fetch_add_explicit(field+a,uint(value+.5f),memory_order_relaxed);
            }
            value*=falloff;
        }
        q+=span*dir;
        power*=exp(-extinction*span);
    }
    return power;
}
kernel void resolveFluence(constant uint4& config [[buffer(0)]],device const uint* field [[buffer(1)]],
    texture3d<float,access::write> image [[texture(0)]],uint3 id [[thread_position_in_grid]]){
    uint a=id.x+(id.y+id.z*volumeHeight)*volumeWidth;
    float units=powr(float(volumeRate),3.f)/(sq(float(config.y))*pathPrecision*pathRate);
    float3 incident=float3(field[a],field[a+volumeCount],field[a+2*volumeCount])*units;
    image.write(float4(incident,1.f),id);
}
kernel void emitPrism(constant uint4& config [[buffer(0)]],device const Crystal& hero [[buffer(1)]],
    device atomic_uint* flux [[buffer(2)]],instance_acceleration_structure tree [[buffer(3)]],
    device const RockVertex* points [[buffer(4)]],device const uint* indices [[buffer(5)]],
    constant int& kind [[buffer(6)]],device atomic_uint* field [[buffer(7)]],uint2 id [[thread_position_in_grid]]){
    uint res=config.x,span=config.y;
    id.y+=config.z;
    uint seed=scramble(id.y*span+id.x);
    float2 uv=(float2(id)+float2(rnd(seed+1),rnd(seed+2)))/float(span);
    bool solar=config.w==0;
    // 一組積分日輪，另一組取樣天空。從山壁上方射入，逐條驗證至入射面的光路。
    float3 axis=hero.ey.xyz;
    float3 center=hero.base.xyz+hero.base.w*axis*((hero.ey.w+.41f)*uv.y-.17f);
    float3 l=solar?SUN:skyDirection(center);
    float3 across=safeUnit(cross(l,axis));
    float angle=TAU*rnd(seed+4);
    float radius=(solar?solarRadius():.127f)*sqrt(rnd(seed+3));
    float3 incoming=safeUnit(l+radius*(across*cos(angle)+cross(across,l)*sin(angle)));
    float3 incidence=-incoming;
    float3 tangent=safeUnit(cross(incoming,axis));
    float3 target=center+hero.base.w*tangent*(2.24f*uv.x-1.12f);
    float begin=(skylightDepth()-dot(target-SKYLIGHT,SUN))/dot(incoming,SUN);
    float3 source=target+incoming*begin;
    float3 p=localVector(hero,source-hero.base.xyz)/hero.base.w;
    float3 d=localVector(hero,incidence);
    Scene sc={points,indices,nullptr,nullptr,nullptr};
    float3 normal=0;
    float start=hitBody(tree,sc,hero,p,d,2,normal);
    if(start<0||dot(normal,d)>=0)return;
    float3 hit=p+start*d;
    float3 dirIn=globalVector(hero,d);
    auto fromSky=freePath(tree,sc,source+dirIn*(hero.base.w*start),-dirIn,hero.base.w*start,kind);
    if(fromSky.amount<=0||fromSky.length>0)return;
    float area=2.24f*(hero.ey.w+.41f)*length(cross(axis,incidence));
    for(uint channel=0;channel<3;channel++){
        float eta=etaQuartz(float(channel));
        float energy=fromSky.amount*(1.f-fren(sat(-dot(normal,d)),1.f/eta))*(solar?1.f:.58f);
        float3 q=hit;
        float3 path=refract(d,normal,1.f/eta);
        int previous=-1,interfaces=0;
        for(int bounce=0;bounce<12;bounce++){
            float3 n=Y;
            float t=exitBody(tree,sc,hero,q,path,n);
            Sliver s={t,-1,Y,Y,Y,0,0,0,0};
            if(interfaces<3)s=firstSliver(q,path,t,previous);
            energy=storeFlight(field+channel*volumeCount,q,path,s.t,energy,area,channel,rnd(seed+43u+113u*bounce));
            q+=s.t*path;
            if(s.id>=0){
                auto next=crossSliver(tree,hero,s,q,path,eta,-d,rnd(seed+57u+13u*bounce));
                energy*=next.loss;
                path=next.dir;q=next.point;
                previous=s.id;interfaces++;
                continue;
            }
            previous=-1;
            float3 outRay=refract(path,-n,eta);
            if(sq3(outRay)>.001f){
                float3 world=hero.base.xyz+hero.base.w*globalVector(hero,q);
                float3 dir=globalVector(hero,outRay);
                float tr=1.f-fren(sat(dot(path,n)),eta);
                if(dir.y<-.08f&&world.y>.1f){
                    float distance=-world.y/dir.y;
                    auto pathToWater=freePath(tree,sc,world,dir,distance,kind);
                    if(pathToWater.length>0&&dot(dir,pathToWater.normal)<0.f){
                        q+=outRay*(pathToWater.length/hero.base.w);
                        path=localVector(hero,refract(dir,pathToWater.normal,1.f/eta));
                        energy*=tr*pathToWater.amount*(1.f-fren(sat(-dot(dir,pathToWater.normal)),1.f/eta));
                        if(energy<.021f)break;
                        continue;
                    }
                    float2 focus=world.xz+dir.xz*distance;
                    splatPrism(focus,pathToWater.amount*energy*tr*2048.f,res,flux+channel*res*res);
                }
                energy*=1.f-tr;
            }
            if(energy<.021f)break;
            q-=.000013f*n;
            path=reflect(path,n);
        }
    }
}
kernel void developPrism(constant uint4& config [[buffer(0)]],device const uint* flux [[buffer(2)]],
    texture2d<float,access::write> out [[texture(0)]],uint2 id [[thread_position_in_grid]]){
    uint width=config.x,n=width*width,k=id.y*width+id.x;
    float scale=sq(float(width)/float(config.y))*(176.f/(2048.f*lakeSpan*lakeSpan));
    out.write(float4(float3(flux[k],flux[k+n],flux[k+n+n])*scale,1),id);
}
inline float3 dispersion(texture2d<float> spectrum,float3 p,float footprint){
    float2 uv=(p.xz+p.y*float2(.53f,-.33f)-lakeOrigin)/lakeSpan;
    float edge=.5f-max(abs(uv.x-.5f),abs(uv.y-.5f));
    if(edge<=0)return float3(0);
    float lod=clamp(log2(max(.01f,footprint)*float(spectrum.get_width())/lakeSpan),.81f,5.f);
    float3 sharp=spectrum.sample(linearEdge,uv,level(lod)).rgb;
    float3 veil=spectrum.sample(linearEdge,uv,level(lod+2.74f)).rgb;
    float3 step=spectrum.sample(linearEdge,uv,level(lod+4.28f)).rgb;
    return fade(.008f,.08f,edge)*min(.29f*sharp+.39f*veil+.32f*step,4.f);
}

// 分色的光束入水後會被波面重新聚焦，在水中先照亮懸浮物，再被吸收。
// 沿觀察方向取樣，讓水面上的亮斑和湖底岩板的焦散有不同的視差。
inline float3 suspendedLight(float3 p,float3 d,float len,float tm,float phase,float footprint,
                              texture2d<float> spectrum,texture2d_array<float> caustics){
    float high=fade(3.09f,8.02f,p.x)*fade(36.81f,29.56f,p.x);
    float across=fade(46.f,53.f,p.z)*fade(79.f,74.f,p.z);
    float view=fade(.41f,.96f,-d.y);
    float aperture=high*across*(.16f+.84f*view)*fade(.05f,.69f,len);
    if(aperture<.001f)return 0;
    float span=min(5.37f,len);
    float3 sum=0;
    for(int i=0;i<5;i++){
        float s=span*(float(i)+phase)*.2f;
        float3 q=p+s*d;
        float2 coord=q.xz+float2(.56f,-.33f)*q.y;
        float2 drift=coord+.033f*tm*float2(-3.41f,1.36f);
        float2 flow=float2(noise2(drift*1.64f),noise2(drift.yx*2.03f+.027f*tm))-.5f;
        float2 bend=(.27f+.171f*s)*flow;
        float transverse=dot(coord+bend-float2(17.13f,70.01f),float2(.373f,.928f));
        float along=dot(coord-float2(17.13f,70.01f),float2(.928f,-.373f));
        float disturbance=noise2(float2(.81f*along,1.19f*transverse)+tm*float2(.061f,.034f));
        float w=transverse-.51f*disturbance-.084f*along;
        float3 sample=dispersion(spectrum,q+float3(bend.x,0,bend.y),footprint);
        float3 beam=sample*(.247f+1.51f*disturbance);
        float breakup=fbm(float2(.34f*along+.071f*tm,1.31f*w)+1.67f*flow);
        float veil=fade(.169f,.74f,breakup)*(.13f+.91f*disturbance);
        float glint=shoalLight(caustics,q);
        float sun=gauss((w+.23f)*2.16f)+.67f*gauss((w-.83f)*3.24f)+.41f*gauss((w+.711f)*3.46f);
        float3 amber=float3(2.36f,.52f,.117f)*sun*gauss((along-.83f)*.149f);
        float3 ice=float3(.033f,.247f,.29f)*(.16f+.68f*gauss(w*.63f));
        float3 flecks=ice+amber*(.16f+.731f*glint);
        // 湖底裂溝上方的淺灘截住第二束晶光。波峰改變入水角度，礦物
        // 懸粒散射的藍綠光因而在岩面焦散之前形成另一片移動的亮帶。
        float channel=coord.x-10.39f+.198f*(coord.y-58.f)+.59f*flow.x;
        float spot=gauss((coord.y-57.9f)*.162f)*gauss(channel*.371f);
        float halo=gauss((coord.y-64.f)*.111f)*gauss((channel+.69f)*.19f);
        float phaseAngle=powr(sat(dot(d,safeUnit(float3(-.16f,-.69f,.71f)))),13.f);
        float iceLens=fade(.41f,.84f,breakup+.17f*disturbance);
        float path=(.74f*halo+1.687f*spot)*(.139f+.988f*phaseAngle);
        float flux=dot(sample,float3(.21f,.63f,.16f));
        float water=(.32f+1.78f*glint)*(.193f+.87f*iceLens);
        float3 bluish=float3(.0004f,.713f,.681f)*path*water*(.269f+7.59f*flux);
        float2 fringe=coord+bend-float2(8.43f,68.19f);
        float bank=gauss(.213f*(fringe.x-.431f*fringe.y))*gauss(.17f*fringe.y);
        float scatter=bank*(.016f+.414f*phaseAngle)*(.172f+.417f*iceLens+.893f*glint);
        float3 pool=float3(.018f,.861f,.841f)*scatter*(.41f+2.73f*flux);
        float viewing=fade(.77f,.937f,-d.y)*gauss((along-3.79f)*.085f);
        float caustic=gauss(w*1.77f)+.419f*gauss((w+.73f)*2.41f)+.189f*gauss((w-1.067f)*1.763f);
        float3 haloLight=float3(.971f,.471f,.147f)*caustic+float3(.263f,.817f,.974f)*gauss((w-.63f)*2.111f);
        float3 rays=haloLight*viewing*(.076f+.83f*flux)*(.317f+.57f*glint)*(.137f+1.76f*veil);
        float striation=gauss((w+.18f)*4.17f)+.69f*gauss((w-1.16f)*3.57f)+.33f*gauss((w+1.74f)*2.69f);
        float3 fan=float3(1.17f,.511f,.176f)*striation+float3(.084f,.691f,.941f)*gauss((w-.53f)*3.11f);
        float scintillation=(.16f+.971f*glint)*(.021f+1.81f*sq(veil));
        rays+=fan*scintillation*viewing*(.23f+1.37f*flux);
        // 遠端的光束被斜穿湖面的風紋拆開，沿同一條光路形成有色薄邊。
        float field=fade(.19f,.81f,noise2(float2(.52f*along,1.33f*w)+.41f*flow+.063f*tm));
        float energy=fade(.36f,.81f,breakup+.39f*disturbance)*(.28f+.97f*field);
        float angle=w-.119f*along-.73f*flow.x;
        float3 spectrumEdge=.57f+.43f*cos(float3(.927f,3.16f,5.23f)+4.267f*angle+.63f*disturbance);
        float fringeA=gauss((angle+1.18f)*2.141f)+.63f*gauss((angle-1.53f)*1.3f);
        float fringeB=.674f*gauss((angle-.41f)*4.39f)+.67f*gauss((angle-2.97f)*2.84f);
        rays+=viewing*energy*(.137f+.59f*glint)*(fringeA+fringeB)*spectrumEdge*(.34f+.74f*flux);
        sum+=(beam*flecks*veil+bluish+pool+rays)*exp(-float3(.763f,.49f,.516f)*s);
    }
    return sum*(span*.2f*aperture);
}
