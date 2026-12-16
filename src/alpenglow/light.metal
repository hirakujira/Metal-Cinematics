#include <metal_stdlib>
using namespace metal;
struct Frame {
    float4 eye,axisX,axisY,axisZ,lens,sun,vehicle,side,top,look,pupil,data,auxiliary;
};
struct Vertex {
    packed_float3 p,n;
    float2 uv;
    packed_float3 rgb;
    uint mat;
};
struct Interp {
    float4 position [[position]];
    float3 p,n;
    float2 uv;
    float3 rgb;
    uint mat [[flat]];
    float3 indirect;
};
constexpr sampler lin(coord::normalized,filter::linear,mip_filter::linear,address::clamp_to_edge);
constexpr sampler wrap(coord::normalized,filter::linear,mip_filter::linear,address::repeat,max_anisotropy(8));
constexpr sampler smp(coord::normalized,filter::linear,mip_filter::linear,address::mirrored_repeat);
constexpr sampler compare(coord::normalized,filter::linear,address::clamp_to_edge,compare_func::greater_equal);
constexpr sampler nearPt(coord::normalized,filter::nearest,address::clamp_to_edge);
constant float3 gold(1,.495,.162);
constant float3 solar=gold*3.05;
constant float3 skyLight(.36,.45,.59);
constant float PI=3.14159265;
float sq(float a){return a*a;}
float pow5(float a){return a*a*a*a*a;}
float hash(float2 p){
    float3 q=fract(p.xyx*float3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise(float2 p){
    float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
    return mix(mix(hash(i),hash(i+float2(1,0)),f.x),
               mix(hash(i+float2(0,1)),hash(i+1),f.x),f.y);
}
float fbm(float2 p){return noise(p)*.52+noise(p*2.13)*.276+noise(p*4.4)*.137+noise(p*9.05)*.067;}
float interleaved(float2 p){return fract(52.982f*fract(dot(p,float2(.06711056,.00583715))));}
float3 local(float3 d,constant Frame &f){
    return float3(dot(d,f.side.xyz),dot(d,f.top.xyz),dot(d,f.look.xyz));
}
float3 vehicle(float3 p,constant Frame &f){
    return p.x*f.side.xyz+p.y*f.top.xyz+p.z*f.look.xyz;
}
float3 ray(float2 uv,constant Frame &f){
    float2 q=(uv-.5)*float2(2,-2)*float2(f.axisX.w,f.axisY.w)+f.lens.xy;
    return normalize(f.axisZ.xyz+f.axisX.xyz*q.x+f.axisY.xyz*q.y);
}
float2 project(float3 d,constant Frame& f){
    float2 slope=float2(dot(d,f.axisX.xyz),dot(d,f.axisY.xyz))/max(.001f,dot(d,f.axisZ.xyz));
    return .5+(slope-f.lens.xy)*float2(.5,-.5)/float2(f.axisX.w,f.axisY.w);
}
float3 shadowCoord(float3 p,constant Frame &f){
    // 以剪切投影將整段山路放在單一光源空間，不須切換陰影級聯。
    float u=dot(p.xz,float2(f.sun.z,-f.sun.x));
    float v=p.y-p.x*f.sun.y/f.sun.x;
    return float3((u+133)/594,.72-v/102,(dot(p,f.sun.xyz)+322)/1260);
}
float shade(depth2d<float> map,float3 p,constant Frame &f,float bias,float rand){
    float3 q=shadowCoord(p,f);
    if(any(q.xy<0.)||any(q.xy>1.))return 1;
    float blocker=map.sample(nearPt,q.xy,level(0));
    float pen=clamp((blocker-q.z)*7.24f,.009f,.21f);
    float2 a=float2(cos(rand*6.283),sin(rand*6.283))*pen;
    float v=0;
    for(int i=0;i<6;i++){
        float2 d=float2(a.x*.00167,a.y*.0098)*sqrt((i+.5f)/6);
        v+=map.sample_compare(compare,q.xy+d,q.z+(bias+pen*.22f)/1260,level(0));
        a=float2(-.737*a.x-.6755*a.y,.6755*a.x-.737*a.y);
    }
    return v/6;
}
float4 branch(uint m,float2 uv,texture2d<float> pine,texture2d<float> leaf,texture2d<float> grass,texture2d<float> fir){
    if(m==12)return fir.sample(lin,uv,bias(-.32f));
    if(m==4)return pine.sample(lin,uv,bias(-.26f));
    if(m==5){
        float4 albedo=leaf.sample(lin,uv,bias(-.7));
        float3 c=albedo.rgb/max(albedo.a,.001f);
        // 壓掉照片淡色背景的殘餘覆蓋率，再做隨機透明測試。
        float chroma=max(c.r,c.g)-c.b;
        float alpha=smoothstep(.41f,.91f,albedo.a)*smoothstep(.072f,.32f,chroma+.39f*(1-c.g));
        return float4(c*alpha,alpha);
    }
    return grass.sample(lin,uv);
}
vertex Interp shadowVS(uint id [[vertex_id]],device const Vertex* v [[buffer(0)]],constant Frame& f [[buffer(1)]]){
    Vertex a=v[id];
    float3 uvz=shadowCoord(float3(a.p),f);
    return {float4(uvz.xy*float2(2,-2)+float2(-1,1),uvz.z,1),a.p,a.n,a.uv,a.rgb,a.mat,float3(0)};
}
fragment void shadowFS(Interp a [[stage_in]],texture2d<float> pine [[texture(5)]],
                       texture2d<float> leaf [[texture(6)]],texture2d<float> grass [[texture(7)]],texture2d<float> fir [[texture(12)]]){
    if((a.mat>=4&&a.mat<=6)||a.mat==12){
        float coverage=branch(a.mat,a.uv,pine,leaf,grass,fir).a;
        if(coverage<.19f+.41f*interleaved(a.position.xy))discard_fragment();
    }
}
float3 flight(float3 p,float2 uv,float t){
    float i=uv.x,r=uv.y;
    float row=ceil(i*.5f);
    float side=fract(i*.5f)>.1f?1.f:-1.f;
    float phase=(16.75f+2.26f*r)*t+5.18f*r+.34f*sin(1.51f*t+i);
    float flap=smoothstep(-.73f,-.04f,sin(1.239f*t+i*.76f)+.22f*cos(2.31f*t));
    float roll=.079f*sin(.853f*t+i*.94f);
    float root=.154f+flap*(.536f*sin(phase)+.077f);
    float tip=-.073f+flap*(.785f*sin(phase-.887f)+.134f);
    float x=abs(p.x),arm=clamp(x-.068f,0.f,.313f);
    float hand=max(0.f,x-.381f);
    float height=arm*sin(root)+hand*sin(tip);
    p.x+=sign(p.x)*(arm*(cos(root)-1)+hand*(cos(tip)-1));
    p.y+=height+p.x*roll;
    p.z+=hand*.14f*(flap*cos(phase)+.22f);
    float3 forward=normalize(float3(-8.4f,0,12.61f));
    float3 right=float3(forward.z,0,-forward.x);
    float3 location=float3(-68.3f,25.7f,454.f)+float3(-8.4f,-.23f,12.61f)*(t-30.f);
    float lag=row*(3.72f+.41f*side)+r*.68f+.44f*cos(.743f*t+i);
    float offset=row*side*(3.91f+.53f*side)+1.45f*sin(.395f*t+i*.715f)+r*.85f;
    p*=.977f+.17f*r;
    location+=forward*(p.z-lag)+right*(p.x+offset);
    location.y+=p.y+2.4f*r-.027f*sin(phase)*flap+.85f*sin(t*.705f+i*.83f);
    return location;
}
float3 flutter(float3 p,float3 axis,float angle){
    return p*cos(angle)+cross(axis,p)*sin(angle)+axis*dot(p,axis)*(1-cos(angle));
}
vertex Interp worldVS(uint id [[vertex_id]],device const Vertex* v [[buffer(0)]],constant Frame& f [[buffer(1)]],device const half4* irradiance [[buffer(2)]]){
    Vertex a=v[id];
    float3 p=a.p,n=a.n,col=a.rgb;
    if(a.mat==15)p=flight(p,a.uv,f.eye.w);
    if(a.mat==16){
        float r=a.uv.x;
        float h=max(0.f,a.uv.y-f.eye.w);
        float floating=smoothstep(.0f,.235f,h);
        float phase=41.74f*r-(5.51f+3.62f*r)*h;
        float3 axis=normalize(float3(cos(33.f*r),.63f,sin(33.f*r)));
        float ang=((4.85f+7.3f*r)*h+.88f*sin(phase))*floating;
        float3 at=col+float3(-.596f*h+.408f*sin(phase*.441f)*floating,
                         .022f+(.743f+.373f*r)*h+.106f*sin(phase)*floating,
                         .33f*h-.381f*cos(.487f*phase)*floating);
        p=at+flutter(p,axis,ang);
        n=flutter(n,axis,ang);
        col=mix(float3(.431,.107,.016),float3(.812,.462,.051),fract(r*13.6f));
    }
    // 葉片以枝條基部為支點，只允許梢端隨微風擺動。
    if(a.mat==4||a.mat==5||a.mat==6||a.mat==12||a.mat==13){
        float t=f.eye.w;
        float tip=a.mat==6?1-fract(a.uv.y*2):fract(a.uv.x*2);
        if(a.mat==13)tip=.61f;
        float sway=.009f*sin(.94f*t+p.z*.52f+p.x*.41f)+.005f*cos(2.14f*t+p.y*2.1f+p.x);
        p.xz+=float2(1,.34f)*sway*tip;
    }
    if(a.mat>=20){
        if(a.mat==21||a.mat==22){
            float3 center=float3(-.012,-.296,.516);
            float3 axis=normalize(float3(0,.264,-1));
            // 軸向駕駛，右彎時輪緣上端往畫面右側移動。
            float ang=f.side.w;
            float c=cos(ang),s=sin(ang);p-=center;
            p=p*c+cross(axis,p)*s+axis*dot(axis,p)*(1-c)+center;
            n=n*c+cross(axis,n)*s+axis*dot(axis,n)*(1-c);
        }
        p=f.vehicle.xyz+vehicle(p,f);n=vehicle(n,f);
    }
    float3 r=p-f.eye.xyz;
    float z=dot(r,f.axisZ.xyz);
    float2 xy=float2(dot(r,f.axisX.xyz),dot(r,f.axisY.xyz));
    float4 clip=float4((xy-f.lens.xy*z)/float2(f.axisX.w,f.axisY.w),.04,z);
    return {clip,p,n,a.uv,col,a.mat,float3(irradiance[id].xyz)};
}
struct Background {float4 position [[position]];float2 uv;};
vertex Background skyVS(uint id [[vertex_id]]){
    float2 uv=float2((id<<1)&2,id&2);
    return {float4(uv*float2(2,-2)+float2(-1,1),0,1),uv};
}
float3 rangeLight(float3 d,constant Frame& f,texture2d<float> panorama,texture2d<float> west,texture2d<float> east,texture2d<float> summit){
    float3 view=normalize(d+(f.eye.xyz-float3(0,5,235))*.000115);
    float az=atan2(view.x,view.z),alt=asin(view.y);
    if(f.axisZ.w==2)az=atan2(view.x,-view.z)*.54f+.26f;
    float u=.55f+.978f*az;
    float v=.7555f-alt*1.60f;
    float2 uvWest=float2(.963f+(u-.134f)*.861f,.756f-alt*1.642f);
    float3 a=west.sample(smp,float2(uvWest.x,max(.001f,uvWest.y)),level(0)).rgb;
    float3 b=panorama.sample(smp,float2(u,max(.001f,v)),level(0)).rgb;
    float highSky=smoothstep(.192f,.392f,alt);
    float3 col=mix(a,b,smoothstep(.1f-.066f*highSky,.153f+.071f*highSky,u));
    float2 uvEast=float2((u-.948f)*.781f,.751f-alt*1.618f);
    float3 c=east.sample(smp,float2(uvEast.x,max(.001f,uvEast.y)),level(0)).rgb;
    col=mix(col,c,smoothstep(.949f-.039f*highSky,.982f+.047f*highSky,u));
    // 山頂受光面使用單獨的高密度紋理。經緯座標也用在湖面映像。
    float2 peak=(float2(u,v)*float2(2172,724)-float2(1214,167))/float2(563,234);
    if(all(peak>=0.f)&&all(peak<1.f)){
        float4 rock=summit.sample(lin,peak,level(0));
        float3 granite=rock.rgb/max(rock.a,.005f);
        granite=mix(granite*float3(1.02f,1.f,.986f),float3(.672,.683,.79),.076f);
        float skyline=1-smoothstep(.498f,.643f,peak.y);
        float blend=smoothstep(.016f+.152f*skyline,.152f+.044f*skyline,peak.x);
        blend*=1-smoothstep(.88f-.016f*skyline,.998f-.091f*skyline,peak.x);
        blend*=(1-smoothstep(.732f,.999f,peak.y))*smoothstep(.19f,.88f,rock.a);
        col=mix(col,granite,blend);
    }
    col=pow(max(col,.001f),float3(2.36));
    col*=1.03+.55*col.r*col.r+.36*pow(col.r,7.f);
    col=mix(col,float3(.202,.34,.60),smoothstep(.41f,.86f,alt));
    float angle=length(d-f.sun.xyz);
    // 路面與車漆的太陽直射由微表面模型另算，環境貼圖只留天光。
    float disk=f.axisZ.w==1?0.f:1-smoothstep(f.sun.w*.94f,f.sun.w,angle);
    col+=float3(1,.63,.243)*(.0036f/(.0021f+angle*angle)+disk*200);
    return col;
}
struct SkyOutput {float4 color [[color(0)]];float depth [[depth(greater)]];};
fragment SkyOutput skyFS(Background a [[stage_in]],constant Frame& f [[buffer(1)]],
                      texture2d<float> panorama [[texture(1)]],texture2d<float> west [[texture(10)]],
                      texture2d<float> isles [[texture(14)]],texture2d<float> east [[texture(15)]],
                      texture2d<float> summit [[texture(16)]]){
    float3 d=ray(a.uv,f);
    float3 col=rangeLight(d,f,panorama,west,east,summit);
    float len=1600,waterZ=0;
    if(d.y<-.002f&&f.eye.y>0){
        len=min(-f.eye.y/d.y,1600.f);
        float2 q=f.eye.xz+d.xz*len;
        float t=f.eye.w;
        float ripple=noise(q*float2(.74,3.1)+t*float2(.146f,.49f))-.5;
        float fine=noise(q*float2(3.77,16.4)+t*float2(-.14f,1.01f))-.5;
        float swell=noise(q*float2(.27,1.28)-t*float2(.062f,.25f))-.5;
        float wind=smoothstep(.32f,.73f,noise(q*float2(.032,.132)+t*.03f));
        float r=(ripple*.023f+fine*.018f+swell*.024f)*(.61f+.59f*wind);
        float3 ref=normalize(float3(d.x+r*.24f,-d.y+r,d.z));
        float3 lake=rangeLight(ref,f,panorama,west,east,summit);
        if(f.axisZ.w==0){
            float2 islesUV=project(ref*float3(1,-1,1),f);
            float2 flat=project(float3(d.x,d.y,d.z),f);
            float4 islet=isles.sample(lin,mix(flat,islesUV,.68f),level(.53f+wind*.79f));
            lake=lake*(1-islet.a)+islet.rgb;
        }
        waterZ=.04f/max(.1f,len*dot(d,f.axisZ.xyz));
        float fresnel=.065f+.87f*pow5(1+d.y);
        lake=mix(float3(.011,.063,.087),lake*float3(.73,.79,.87),fresnel);
        // 漣漪打散薄薄的夕陽倒影，遠岸的反光隨視距逐漸消失。
        float3 h=normalize(f.sun.xyz-d);
        float glint=exp(-sq((h.x+.28f*h.z)/.093f)-sq(h.z/.173f));
        float cap=smoothstep(.10f,.48f,fine+ripple*.56f+.23f*swell);
        float farshore=1-smoothstep(630.f,1540.f,len);
        lake+=gold*glint*(.031f+.14f*wind+.93f*cap)*farshore;
        col=mix(col,lake,smoothstep(.002f,.009f,-d.y));
    }
    return {float4(col,waterZ>0?len+2048.f:len),waterZ};
}
float3 reflection(float3 d,constant Frame& f,texture2d<float> env,float lod){
    float3 q=local(d,f);
    float2 uv=.5+float2(.5/1.42,-.5/.82)*(q.xy/max(.05f,q.z)-float2(0,.22));
    float3 ret=env.sample(lin,uv,level(lod)).rgb;
    float amount=(1-smoothstep(.45f,.55f,max(abs(uv.x-.5),abs(uv.y-.5))))*smoothstep(.01f,.45f,q.z);
    return mix(skyLight*.78f,ret,amount);
}
float3 roughLight(float3 n,float3 view,float3 l,float rough,float fresnel){
    float3 h=normalize(view+l);
    float ndv=max(.003f,dot(n,view)),ndl=max(.0f,dot(n,l)),ndh=saturate(dot(n,h));
    float f=fresnel+(1-fresnel)*pow5(1-saturate(dot(h,view)));
    float a=sq(rough);
    float D=sq(a)/(PI*sq(sq(ndh)*(sq(a)-1)+1));
    float k=sq(rough+1)*.125;
    return solar*(D*f*.25f*ndl/(mix(ndv,1.f,k)*mix(ndl,1.f,k)));
}
float3 skyDiffuse(float3 n){
    return mix(float3(.114,.086,.064),skyLight,.5f+.5f*n.y);
}
// 以兩個最近的隨機節點建立路面的裂隙網，分區調整風化程度。
float fracture(float2 p){
    float2 cell=floor(p),lp=fract(p);
    float nearest=10,second=10;
    for(int i=-1;i<2;i++)for(int j=-1;j<2;j++){
        float2 v=float2(i,j),key=cell+v;
        float2 q=v+float2(hash(key),hash(key+17.09f))-lp;
        float d=dot(q,q);
        second=min(second,max(d,nearest));nearest=min(nearest,d);
    }
    return sqrt(second)-sqrt(nearest);
}
float3 road(Interp a,float3 n,float3 view,float shadow,constant Frame& f,texture2d<float> tar,
            texture2d<float> duff,texture2d<float> env){
    float2 q=a.p.xz,uv=a.uv;
    float d=abs(uv.x);
    float bed=fbm(q*.61);
    float grit=tar.sample(wrap,q*.38).r;
    float3 litter=duff.sample(wrap,q*.274).rgb;
    float3 dirt=pow(litter,float3(2.1))*(.76f+.71f*bed);
    float3 gravel=float3(.92,.82,.674)*grit*grit*1.64;
    float3 color=mix(gravel,dirt,smoothstep(3.62f,4.53f,d+.62f*(bed-.5)));
    float3 l=f.sun.xyz;
    float ndl=max(.0f,dot(n,l));
    float3 diffuse=mix(skyDiffuse(n),a.indirect,.94f)+solar*(ndl*shadow);
    float edge=d+.27*(bed-.5)+.18*(grit-.32);
    if(edge>3.67){
        float ground=fbm(q*.286f+bed*.19f);
        float damp=smoothstep(.35f,.746f,ground+.112f*(n.y-.62f));
        float moss=smoothstep(.446f,.752f,ground+.34f*(litter.g-.31f)+.15f*(grit-.36f));
        float3 loam=mix(dirt,float3(.068f,.074f,.027f)*(.52f+1.13f*litter.g),moss*.746f);
        loam*=1.01f-.215f*damp+.095f*noise(q*.832f);
        return mix(color,loam,smoothstep(5.62f,9.3f,d))*diffuse;
    }
    float detail=tar.sample(wrap,q*.095+float2(.45,.17)).g;
    float wave=.075f*sin(q.y*.17f)+.044f*sin(q.y*.31f+uv.x);
    float2 aligned=float2(uv.x+wave,uv.y);
    float streak=noise(aligned*float2(7,.12));
    float hair=noise(aligned*float2(25,.33));
    float tire=abs(abs(abs(aligned.x)-1.67)-.81);
    float tracks=(1-smoothstep(.07f,.326f,tire+.074f*streak));
    float wet=fbm(q*float2(.84,.36));
    float stain=fbm(uv*float2(3.04,.28));
    float age=fbm(q*float2(.3f,.149f)+3.16f);
    float region=fbm(q*.083f);
    float2 joints=q*float2(.61f,.33f)+float2(bed,stain)*.086f+.083f*noise(q*2.53f)+.054f*noise(q*6.29f)+.017f*noise(q*19.6f);
    float cracks=fracture(joints);
    float thin=(1-smoothstep(.002f,.0098f,cracks))*smoothstep(.45f,.68f,age);
    float seam=(1-smoothstep(.009f,.029f,cracks))*smoothstep(.568f,.724f,region);
    float fissure=saturate(thin+seam)*(1-smoothstep(14.f,39.f,length(a.p-f.eye.xyz)));
    // 不規則的橫向補縫與車軸衝擊使用同一組世界座標。
    float shift=.073f*(aligned.x-1.54f)+.153f*(noise(q*float2(1.96f,.078f))-.5f)+.045f*(noise(q*float2(8.67f,.16f))-.5f);
    float4 delta=abs((uv.y+shift)-f.auxiliary);
    float joint=min(min(delta.x,delta.y),min(delta.z,delta.w));
    float tarLine=1-smoothstep(.012f,.036f,joint);
    tarLine*=.58f+.34f*noise(q*float2(4.74f,.186f));
    fissure=max(fissure,tarLine*(1-smoothstep(15.f,41.f,length(a.p-f.eye.xyz))));
    float base=(.040f+.282f*sq(grit)+.119f*(detail-.32f))*(.355f+.52f*stain+.238f*streak+
               .097f*hair-.138f*tracks+.37f*age+.037f*smoothstep(2.7f,3.22f,d));
    float3 albedo=mix(float3(.931,.962,1.035),float3(1.044,1,.974),age)*base;
    float width=max(.0014f,fwidth(uv.x)*.43f);
    float fleck=noise(uv*float2(83.7f,57.4f));
    float roughage=noise(uv*float2(24.2f,6.32f));
    float scuff=(.77f+.32f*(region-.5f)+.25f*(roughage-.5f))*
           smoothstep(.06f,.41f,grit+.27f*(fleck-.36f)+.278f*(stain-.39f));
    float missing=smoothstep(.65f,.83f,roughage*.65f+.45f*noise(q*1.8f)+.116f*(grit-.33f));
    float wear=scuff*(1-.86f*missing);
    float x=d+.015f*(detail-.3f)+.007f*(grit-.27f)+.004f*(fleck-.5f)+.015f*(stain-.45f);
    float middle=1-smoothstep(.049f-width,.049f+width,abs(x-.112f));
    float side=1-smoothstep(.059f-width,.059f+width,abs(x-3.222f));
    float paint=saturate(middle+side)*wear;
    albedo=mix(albedo,mix(float3(.747,.448,.117),float3(.695,.667,.624),side),paint*.88f);
    albedo=mix(albedo,float3(.017,.018,.019),fissure*.75f);
    float water=smoothstep(.47f,.76f,wet+.24f*(stain-.5f)+.21f*(.305f-grit)+.054f*tracks);
    float smoothness=smoothstep(.65f,.81f,wet+.24f*(stain-.5f)-.14f*(grit-.325f));
    water=saturate(water+fissure*.35f+tracks*.07f);
    // 骨材、胎痕和積水有各自的法線尺度。濕潤處保留鋪面的緩坡。
    float2 grainUV=aligned*float2(101.f,11.7f);
    float grain=noise(grainUV);
    float grooves=noise(aligned*float2(37.2f,1.55f));
    float ridge=noise(q*12.15f+age*1.3f);
    float2 bump=float2(grain+streak*.26f-.63f,ridge+roughage*.29f-.645f);
    float2 large=float2(bed+grooves*.46f-.73f,detail+hair*.29f-.444f);
    float2 slope=large*.043f+bump*(.049f-.035f*smoothness)+
                 float2(grit-.31f,fleck-.5f)*(.105f-.076f*smoothness);
    float3 normal=normalize(mix(n,float3(0,1,0),smoothness*.57f)+float3(slope.x,0,slope.y));
    float3 refl=reflect(-view,normal);
    float polished=.54f+.22f*tracks+.37f*water+.215f*grooves+.13f*(hair-.5f);
    float height=smoothstep(.064f,.491f,grit+.25f*(grain-.5f));
    float rough=clamp(.488f-.233f*water-.026f*tracks+.091f*(roughage-.5f)+.064f*(grooves-.44f),.193f,.599f);
    float weight=(.353f+.597f*height)*polished*(1-.55f*paint)*(1-.72f*fissure);
    float3 sunGlint=roughLight(normal,view,l,rough,.035f)*shadow*weight;
    float3 radiance=albedo*diffuse*(1-.43f*water)+sunGlint;
    if(f.axisZ.w==0){
        float spec=.037f+.88f*pow5(1-saturate(dot(view,normal)));
        float lod=log2(env.get_width()/1536.f)+5.59f-2.14f*water-2.56f*smoothness;
        float3 reflCol=reflection(refl,f,env,lod);
        radiance=mix(radiance,reflCol,saturate(spec*(.083f+.32f*water+.484f*smoothness)*(.188f+2.17f*grit)*(1-.49f*paint)));
    }
    return mix(radiance,color*diffuse,smoothstep(3.53f,3.656f,edge));
}

float3 cabin(Interp a,float3 n,float3 view,float vis,constant Frame& f,texture2d<float> env,texture2d<float> rear,texture2d<float> plate){
    float3 p=local(a.p-f.vehicle.xyz,f);
    float3 l=f.sun.xyz;
    float3 tint=a.rgb;
    float3 direction=local(l,f);
    if(dot(view,n)<0)n=-n;
    float3 refl=reflect(-view,n);
    float facing=saturate(dot(n,view));
    float fresnel=pow5(1-facing);
    if(a.mat==28){
        float2 q=a.uv;
        float2 angle=local(f.eye.xyz-f.vehicle.xyz,f).xy;
        float2 uv=float2(q.x,1-q.y)*.92+.04-angle*.86;
        float3 rearColor=rear.sample(lin,uv,level(.78)).rgb;
        float border=min(min(q.x,1-q.x)*3.5f,min(q.y,1-q.y));
        float vignette=1-.83*smoothstep(.43f,.52f,abs(q.y-.48f));
        return rearColor*float3(.35,.44,.465)*smoothstep(-.016f,.022f,border)*vignette+
            .0025f+.023f*exp(-360*border);
    }
    if(a.mat==29){
        float3 col=tint*(skyDiffuse(n)+solar*vis*max(.0f,dot(n,l)));
        float3 ref=reflection(refl,f,env,1.1f);
        return mix(col,ref,.088f+.83f*fresnel)+vis*roughLight(n,view,l,.186f,.08f);
    }
    if(a.mat==30){
        float2 q=(a.uv-.5)*2;
        float r=length(q);
        if(r>.976f)discard_fragment();
        int index=int(round(tint.x));
        float speed=f.data.w*3.6f;
        float rpm=speed*.049f+.032f*sin(f.eye.w*.91f);
        float angle=index==0?(rpm/8-.5)*4.643f:index==1?(speed/200-.5)*4.643f:.376f;
        float2 needle=float2(sin(angle),cos(angle));
        float along=dot(needle,q),across=length(q-needle*along);
        float breadth=mix(.026f,.009f,saturate(along*1.2f));
        float red=(1-smoothstep(breadth-.004f,breadth+.003f,across))*(1-smoothstep(.818f,.851f,r))*step(-.174f,along);
        float2 uv=float2((a.uv.x+index)/3,1-a.uv.y);
        float3 dial=plate.sample(lin,uv).rgb;
        float3 glow=pow(dial,float3(1.7f))*float3(.357,.359,.335);
        glow*=1.0f-.44f*smoothstep(.74f,.949f,r);
        float hub=1-smoothstep(.093f,.103f,r);
        float edge=exp(-sq((r-.083f)*129.f));
        float highlight=saturate(dot(q,float2(-8.2f,8.f))+.14f);
        float3 spindle=float3(.012f,.013f,.015f)+edge*(.018f+.101f*highlight);
        float diffusion=exp(-sq(across*21.f))*smoothstep(-.2f,.11f,along)*(1-smoothstep(.72f,.93f,r));
        float3 face=.002f+glow+float3(.98,.069,.015)*(red+.087f*diffusion);
        return mix(face,spindle,hub)+reflection(refl,f,env,6)*.009;
    }
    if(a.mat==32){
        float slat=fract(a.uv.y*9.f);
        tint+=smoothstep(.75f,.82f,slat)*float3(.025f,.025f,.024f);
        tint*=.41f+.59f*smoothstep(.01f,.102f,fract(a.uv.x*17));
    }
    float3 enter=p+direction*(.75f-p.z)/direction.z;
    float window=smoothstep(-.53f,-.38f,enter.x)*smoothstep(-.42f,-.28f,enter.y);
    if(a.mat==25)window=.113f;
    if(a.mat==26)window*=.26f;
    if(a.mat==24&&p.x>.28f&&p.y>0)window*=.075f;
    if(a.mat==21||a.mat==22){
        window*=.46f+.54f*smoothstep(-.144f,-.098f,p.y);
        float pore=hash(floor(a.uv*float2(1632,177)))-.5f;
        n=normalize(n+vehicle(float3(.078f,.126f,.021f)*pore,f));
        tint*=.95f+pore*.54f;
    }
    if(a.mat==27)window*=.18f;
    float3 sideLight=float3(.234,.267,.303)*(.54f+.46f*n.y);
    float3 amb=sideLight*(.29f+.32f*saturate(n.y)+.38f*saturate(dot(n,l)));
    float3 color=tint*(amb+solar*(.64f*vis*window*max(0.f,dot(n,l))));
    float rough=a.mat==27?.212f:a.mat==26?.61f:a.mat==25?.79f:.464f;
    float F0=a.mat==27?.34f:a.mat==25?.009f:.031f;
    float3 spec=roughLight(n,view,l,rough,F0)*vis*window;
    float3 envSpec=reflection(refl,f,env,rough*9+1);
    float access=smoothstep(-.06f,.34f,dot(refl,f.look.xyz))*
                 smoothstep(-.26f,.06f,dot(refl,f.top.xyz));
    float3 finalColor=color+spec*.59f+envSpec*access*(F0+.33*fresnel)*(1-rough*.82f);
    // 方向盤的皮革會拾取側窗的冷光和正前方低角度的暖光。
    if(a.mat==21||a.mat==22){
        float3 refDir=local(refl,f);
        float strip=smoothstep(-.13f,.092f,refDir.y)*(1-smoothstep(.42f,.909f,refDir.y));
        float windowVis=strip*smoothstep(.09f,.33f,refDir.z+.71f*abs(refDir.x));
        float3 light=mix(float3(.131,.164,.224),envSpec,.52f*saturate(refDir.z));
        finalColor+=light*(.034f+.106f*fresnel)*windowVis;
        finalColor+=float3(.018f,.018f,.017f)*smoothstep(.186f,.99f,n.y)*(.29f+.71f*vis);
        finalColor+=tint*.042f;
    }
    if(a.mat==20||a.mat==23)finalColor*=mix(.51f,1.f,smoothstep(.674f,.862f,p.z));
    if(a.mat==20){
        finalColor*=.33f+.75f*smoothstep(-.315f,-.21f,p.y);
        finalColor*=.53f+.47f*smoothstep(.208f,.285f,abs(p.x+.012f));
    }
    if(a.mat==32)finalColor*=.28f;
    float grain=hash(floor(a.uv*float2(3173,1065)));
    return finalColor*(.795f+.39f*grain);
}
fragment float4 worldFS(Interp a [[stage_in]],constant Frame& f [[buffer(1)]],depth2d<float> map [[texture(0)]],
                        texture2d<float> bark [[texture(2)]],texture2d<float> asphalt [[texture(3)]],
                        texture2d<float> duff [[texture(4)]],texture2d<float> pine [[texture(5)]],
                        texture2d<float> leaf [[texture(6)]],texture2d<float> grass [[texture(7)]],
                        texture2d<float> env [[texture(8)]],texture2d<float> rear [[texture(9)]],texture2d<float> stone [[texture(11)]],
                        texture2d<float> fir [[texture(12)]],texture2d<float> plate [[texture(13)]]){
    float3 p=a.p,n=normalize(a.n),l=f.sun.xyz;
    float3 view=f.eye.xyz-p;
    float dist=length(view);view/=dist;
    float3 color=a.rgb;
    float u=fract(interleaved(floor(a.position.xy))+.618034*f.pupil.w);
    if(a.mat==15){
        float haze=1-exp(-dist*.00087f);
        float3 feather=color*(.236f+solar*.224f*saturate(dot(n,l)));
        float3 sky=mix(feather,float3(.139,.149,.176),haze);
        if(f.axisZ.w==5)return float4(sky,1);
        return float4(sky,dist);
    }
    if(a.mat==16){
        if(f.axisZ.w==5||a.uv.y-f.eye.w>13.f)discard_fragment();
        float sun=shade(map,p,f,.043f,u);
        float3 lit=color*(skyDiffuse(n)*.68f+solar*sun*(.31f+.37f*abs(dot(l,n))));
        return float4(lit,dist);
    }
    if(f.axisZ.w==1&&a.mat==0&&abs(a.uv.x)<3.82)discard_fragment();
    float3 radiance;
    if((a.mat>=4&&a.mat<=6)||a.mat==12){
        float4 texel=branch(a.mat,a.uv,pine,leaf,grass,fir);
        if(texel.a<(f.axisZ.w>0?.36f:.046f+.857f*u))discard_fragment();
        float3 albedo=pow(saturate(texel.rgb/max(texel.a,.028f)),float3(2.1))*a.rgb;
        float vis=shade(map,p,f,.079f,u);
        float back=pow(max(0.f,dot(-view,l)),4.f);
        float diff=saturate(dot(n,l));
        float through=(a.mat==4||a.mat==12)?.196f:a.mat==5?.428f:.36f;
        float3 light=mix(skyDiffuse(n),a.indirect,.74f)*.92f+solar*(.57f*diff+through*(.42f+1.1f*back))*vis;
        radiance=albedo*light;
        radiance+=solar*vis*back*sq(1.f-texel.a)*.072f;
    }else{
        float bias=a.mat==0?.107f:a.mat>=20?.06f:.047f;
        float vis=shade(map,p,f,bias,u);
        if(a.mat>=20){
            if(f.axisZ.w==4&&(a.mat==29||a.mat==28||a.mat==25||a.mat==27))discard_fragment();
        return float4(cabin(a,n,view,vis,f,env,rear,plate),a.mat==29?dist:-dist);
        }
        if(a.mat==0){
            radiance=road(a,n,view,vis,f,asphalt,duff,env);
        }else{
            if(a.mat==1||a.mat==2||a.mat==7){
                float3 tex=bark.sample(wrap,a.uv).rgb;
                color*=pow(tex,float3(2.12));
                if(a.mat==2)color=mix(color,float3(.484,.483,.441),smoothstep(.18f,.412f,tex.r));
                float3 bit=normalize(cross(n,float3(.001,1,.001)));
                n=normalize(n+bit*(tex.r-.38f)*.59f);
            }
            if(a.mat==3){
                float3 flat=normalize(cross(dfdx(p),dfdy(p)));
                if(dot(flat,n)<0)flat=-flat;
                n=normalize(mix(n,flat,.41f));
                float3 plane=pow(abs(n),float3(3));
                plane/=plane.x+plane.y+plane.z;
                float3 texel=stone.sample(wrap,p.yz*.72f).rgb*plane.x+
                             stone.sample(wrap,p.xz*.72f).rgb*plane.y+
                             stone.sample(wrap,p.xy*.72f).rgb*plane.z;
                float2 uv=p.xz+float2(.38f,.92f)*p.y;
                float grain=fbm(uv*2.1);
                float moss=smoothstep(.56f,.77f,grain+.084f*n.y+.28f*(.44f-texel.g));
                n=normalize(n+float3(1,-.76f,.5f)*(texel.g-.4f)*.43f);
                color*=mix(float3(.96,.935,.904),float3(.64,.672,.273),moss)*texel*texel*3.06f;
            }
            radiance=color*(mix(skyDiffuse(n),a.indirect,.86f)+solar*(vis*saturate(dot(n,l))));
            if(a.mat==13)radiance+=solar*vis*color*pow(saturate(dot(-view,l)),5.f)*.72f;
            if(a.mat==8||a.mat==9)radiance+=vis*roughLight(n,view,l,.255f,.16f);
            if(a.mat==9)radiance+=color*.072f;
        }
    }
    if(p.y<-.01f)discard_fragment();
    if(p.x< -96){
        float haze=1-exp(-dist*.00103f);
        float dawn=pow(saturate(dot(-view,l)),8.f);
        radiance=mix(radiance*float3(.43f,.49f,.62f),float3(.097,.12,.171)+gold*dawn*.068f,haze);
        if(f.axisZ.w==5)return float4(radiance,1);
        if(f.axisZ.w==0)return float4(radiance,dist);
    }
    if(f.axisZ.w>0){
        radiance=mix(radiance,float3(.32,.327,.345),1-exp(-dist*.0029f));
    }
    return float4(max(0.f,radiance),dist);
}
float flake(float2 p,float density,float radius){
    float2 i=floor(p);
    float2 q=fract(p)-.11f-.78f*float2(hash(i+161),hash(i+8));
    float v=hash(i+.53f);
    float r=radius*(.21f+.77f*hash(i+91));
    return (1-smoothstep(r*.32f,r,length(q)))*smoothstep(1-density,1.f,v);
}
kernel void glassSurface(uint2 id [[thread_position_in_grid]],texture2d<float,access::write> out [[texture(0)]]){
    float2 uv=(float2(id)+.5f)/float2(out.get_width(),out.get_height());
    float2 p=(uv-.5f)*float2(2.1f,1.05f)+float2(.25,-.036);
    float2 g=p-float2(.164f,-.417f);
    float arc=length(g);
    float roadFilm=(.18f+.81f*fbm(p*8.4f+6.03f))*(.26f+.74f*fbm(p*47.1f));
    float streaks=(noise(float2(arc*763,atan2(g.x,g.y)*4))+
                   noise(float2(arc*210,atan2(g.x,g.y)*1.2f))-.98f)*.39f;
    float sweep=1-smoothstep(.72f,.752f,arc);
    float dust=flake(p*114,.26,.18)+flake(p*312,.147,.21)+flake(p*66,.092,.109);
    float drops=flake(p*27,.122,.146)+flake(p*62,.096,.138);
    float line=.007f*noise(p*183)+.185f*roadFilm+.095f*streaks;
    float scratch=pow(noise(float2(arc*398.f,atan2(g.x,g.y)*.671f)),7.f)*.12f;
    line+=scratch*sweep*(.3f+fbm(p*6.f));
    float smudge=smoothstep(.43f,.73f,fbm(p*11.28f+12.51f))*.083f;
    out.write(float4(dust,drops,mix(line*1.47f+smudge,line,sweep),noise(p*93.96f)),id);
}
float3 glassResponse(float3 color,float3 d,float2 uv,constant Frame& f,texture2d<float> dash,texture2d<float> grime,
                     depth2d<float> map){
    float3 e=local(f.eye.xyz-f.vehicle.xyz,f);
    float3 w=local(d,f);
    float h=(.664f-e.z-1.19f*e.y)/max(.06f,w.z+1.19f*w.y);
    float3 p=e+w*h;
    float curvature=.156f*sq(p.x-.285f);
    h-=curvature/max(.32f,w.z+1.19f*w.y);
    p=e+w*h;
    float3 n=normalize(float3((p.x-.285f)*.24f,1.19f,1));
    float fres=.079f+.88f*pow5(1-saturate(dot(w,n)));
    float2 surface=(p.xy-float2(.25,-.036))/float2(2.1f,1.05f)+.5;
    float4 smudge=grime.sample(lin,surface,level(.69f));
    float2 shift=float2(.049f*(p.x-.285f),.051f*curvature+.009f*p.y);
    float2 q=(uv-.5)/1.2+.5+shift;
    float3 image=dash.sample(lin,q,level(1.75f)).rgb;
    image=mix(image,dash.sample(lin,q+float2(.001f,.0051f),level(2.1f)).rgb,.23f);
    float3 sc=shadowCoord(f.vehicle.xyz+vehicle(p,f),f);
    float light=map.sample_compare(compare,sc.xy,sc.z+.000042f,level(0));
    float angle=length(d-f.sun.xyz);
    float scatter=.0027f+.00038f/(.0027f+angle*angle);
    float haze=smudge.b*scatter+(.027f+scatter*4.7f)*smudge.r+(.009f+2.9f*scatter)*smudge.g;
    haze*=(.72f+.28f*smoothstep(.2f,.78f,smudge.a))*(1.f-.29f*smoothstep(.17f,.85f,angle));
    float3 glare=gold*haze*(.017f+light*4.2f);
    float edgeTint=smoothstep(.157f,.237f,p.y);
    float3 transmittance=mix(float3(.991,1,.998),float3(.718,.827,.883),edgeTint*.62f);
    transmittance*=1-.26f*smudge.r-.089f*smudge.g;
    float reflectionPower=mix(.71f,1.72f,smoothstep(.01f,.258f,-p.y));
    return color*transmittance*(1-fres*.51f)+image*(fres*reflectionPower)+glare;
}
// 沿視線累積陽光在霧中的單次散射。相機後移時不重設世界空間的遮蔽。
kernel void aerial(uint2 id [[thread_position_in_grid]],constant Frame &f [[buffer(0)]],
                   texture2d<float,access::read> src [[texture(0)]],texture2d<float,access::read_write> sum [[texture(1)]],
                   depth2d<float> map [[texture(2)]],texture2d<float> dash [[texture(3)]],
                   texture2d<float> grime [[texture(4)]]){
    float2 uv=(float2(id)+.5)/f.lens.zw;
    float3 d=ray(uv,f);
    float4 pixel=src.read(id);
    float3 col=pixel.rgb;
    float alpha=0;
    if(pixel.a>0){
        bool lake=pixel.a>=2048.f;
        float actual=lake?pixel.a-2048.f:pixel.a;
        // 微粒集中在林子裡。由視線在湖岸林帶穿行的距離估計有效的散射長度。
        float span=max(1.f,f.eye.x+20.f)/max(.043f,-d.x);
        float forest=min(133.f,span+8.f);
        float dist=min(actual,mix(forest,133.f,smoothstep(.018f,.146f,d.y)));
        float3 q=shadowCoord(f.eye.xyz,f);
        float3 delta=shadowCoord(f.eye.xyz+d*dist,f)-q;
        float alignment=saturate(dot(d,f.sun.xyz));
        float k=1.0f-alignment;
        float phase=.088f+.014f/(.012f+k)+.005f/(.0026f+k);
        float v=0;
        float s=fract(interleaved(float2(id))+.618034f*f.pupil.w);
        constexpr int steps=18;
        for(int i=0;i<steps;i++){
            float h=(i+s)/steps;
            float3 pos=q+delta*h;
            v+=map.sample_compare(compare,pos.xy,pos.z+.000017f,level(0));
        }
        v/=steps;
        float3 haze=float3(.133,.169,.216)+float3(1,.49,.173)*phase*v*1.91;
        float density=1.f-.428f*smoothstep(.061f,.247f,d.y)*smoothstep(21.f,89.f,dist);
        float extinction=1-exp(-dist*.00341f*density);
        // 水面、山林與天際共用同一段近處的散射，避免岸邊透出深色硬邊。
        float environment=smoothstep(310.f,910.f,actual);
        float layer=mix(1.f,.69f,environment);
        float3 mist=extinction*haze*layer;
        col=col*(1-extinction*(1-environment))+mist;
        col=glassResponse(col,d,uv,f,dash,grime,map);
        alpha=1;
    }
    float4 prior=f.pupil.w<.5f?float4(0):sum.read(id);
    sum.write(prior+float4(col,alpha),id);
}
kernel void resolve(uint2 id [[thread_position_in_grid]],constant Frame &f [[buffer(0)]],
                    texture2d<float,access::read> sum [[texture(0)]],texture2d<float,access::write> dst [[texture(1)]]){
    dst.write(sum.read(id)/f.data.y,id);
}
// 在太陽的角度座標積分快門開啟期間實際穿過樹冠的能量與光心。
// 日面橫越感光平面時，投影面積會變，但入射通量不應跟著變。
kernel void solarMeter(uint ix [[thread_index_in_threadgroup]],constant Frame& f [[buffer(0)]],
                     texture2d<float> src [[texture(0)]],texture2d<float,access::write> dst [[texture(1)]]){
    threadgroup float4 subtotal[256];
    float3 ex=normalize(cross(float3(0,1,0),f.sun.xyz));
    float3 ey=cross(f.sun.xyz,ex);
    float2 center=project(f.sun.xyz,f);
    float4 p=0;
    for(uint k=ix;k<4096;k+=256){
        float2 a=(float2(k%64,k/64)-31.5f)/16;
        float2 uv=project(f.sun.xyz+(ex*a.x+ey*a.y)*f.sun.w,f);
        float value=src.sample(lin,uv,level(0)).r;
        float energy=saturate((value-5.57f)/179.f);
        float2 delta=uv-center;
        p+=float4(1,delta,dot(delta,delta))*energy;
    }
    subtotal[ix]=p;
    threadgroup_barrier(mem_flags::mem_threadgroup);
    for(uint step=128;step>0;step/=2){
        if(ix<step)subtotal[ix]+=subtotal[ix+step];
        threadgroup_barrier(mem_flags::mem_threadgroup);
    }
    if(ix==0){
        float4 m=subtotal[0];
        float amount=saturate(m.x/(PI*256*.95f));
        float2 centroid=center+m.yz/max(m.x,.01f);
        dst.write(float4(amount,centroid,m.w/max(m.x,.01f)),uint2(0));
    }
}
// 柱面鏡片的水平散射分佈，逐列積分 HDR 影像的所有高光。
kernel void scatterLine(uint2 id [[thread_position_in_grid]],texture2d<float> input [[texture(0)]],
                        texture2d<float,access::write> dst [[texture(1)]]){
    threadgroup float line[1024];
    float lod=log2(float(input.get_width())/1024.f);
    for(uint i=id.x;i<1024;i+=256){
        float2 uv=(float2(i,id.y)+.5f)/float2(1024,512);
        float3 color=input.sample(lin,uv,level(lod)).rgb;
        float signal=dot(color,float3(.45,.47,.08));
        line[i]=max(signal-2.14f,0.f)*smoothstep(2.14f,5.83f,signal);
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);
    float4 sum=0;
    for(uint j=0;j<1024;j++){
        float4 r=abs(float4(id.x)+float4(0,256,512,768)-float(j));
        float4 kernelWeight=.77f*exp2(-r*.0072f)+.236f*exp2(-r*.033f)+.073f*exp2(-r*.0018f);
        sum+=line[j]*kernelWeight;
    }
    for(int i=0;i<4;i++){
        dst.write(float4(sum[i]*(1.f/1024.f),0,0,1),uint2(id.x+256*i,id.y));
    }
}
float3 curve(float3 c){
    c=max(c,0.f);
    float3 num=c*(2.51*c+.03);
    float3 den=c*(2.43*c+.59)+.14;
    return saturate(num/den);
}
float3 glow(texture2d<float> src,float2 uv,float levelF){
    float2 r=exp2(levelF)*.58f/float2(src.get_width(),src.get_height());
    return (src.sample(lin,uv+r,level(levelF)).rgb+src.sample(lin,uv-r,level(levelF)).rgb+
            src.sample(lin,uv+float2(r.x,-r.y),level(levelF)).rgb+
            src.sample(lin,uv+float2(-r.x,r.y),level(levelF)).rgb)*.25f;
}
kernel void film(uint2 id [[thread_position_in_grid]],constant Frame& f [[buffer(0)]],texture2d<float> src [[texture(0)]],
                 texture2d<float,access::write> dst [[texture(1)]],depth2d<float> map [[texture(2)]],
                 texture2d<float> line [[texture(5)]],texture2d<float,access::read> meter [[texture(6)]]){
    float2 dims=f.lens.zw;
    float aspect=dims.y/dims.x;
    float2 screen=(float2(id)+.5)/dims;
    float2 q=(screen-.5)*float2(1,aspect);
    float r2=dot(q,q);
    float2 uv=.5+(screen-.5)*(.984f+float2(.046f,.054f)*r2);
    float2 fringe=(uv-.5)*r2*.0024;
    float4 raw=src.sample(lin,uv,level(0));
    raw.r=src.sample(lin,uv+fringe,level(0)).r;
    raw.b=src.sample(lin,uv-fringe,level(0)).b;
    float3 col=raw.rgb;
    float4 solar=meter.read(uint2(0));
    float vis=solar.x;
    float2 sunPos=mix(project(f.sun.xyz,f),solar.yz,smoothstep(.014f,.091f,vis));
    float2 d=(uv-sunPos)*float2(1,aspect);
    float3 bloom=0;
    for(int i=0;i<6;i++){
        float3 b=glow(src,uv,log2(dims.x*.00165f)+i);
        bloom+=max(b-.19f,0.f)*(.016f-.001f*i);
    }
    float3 nearBloom=glow(src,uv,log2(dims.x*.0034f));
    col+=bloom*float3(1.08,.843,.69)+max(nearBloom-.75f,0.f)*float3(.017,.0042,.0012);
    float2 streakUV=uv;
    streakUV.y=screen.y+(uv.y-screen.y)*.23f+(sunPos.y-.5f)*(-.0134f+.04*sq(sunPos.x-.5f))*.77f;
    float strength=line.sample(lin,streakUV,level(.2)).r;
    float veil=line.sample(lin,streakUV,level(2.3)).r;
    float split=line.sample(lin,streakUV+float2(-.016,.011),level(1.23)).r;
    col+=strength*float3(.037,.089,.196)+veil*float3(.043,.105,.173)+split*float3(.024,.042,.067);
    float2 g=(sunPos-.5)*float2(1,aspect);
    // 表面鍍膜的二次反射較窄，且與主光帶有微小的色散。
    float2 glint=q-g/(.984f+dot(g,g)*.054f);
    float span=abs(glint.x);
    float core=exp2(-abs(glint.y)*1140.f);
    float fringeBlue=exp2(-abs(glint.y-.00183f)*1300.f);
    float falloff=.68f*exp2(-span*8.6f)+.32f*exp2(-span*2.12f);
    float coat=.87f+.13f*cos(43.f*glint.x+1.3f);
    col+=vis*falloff*coat*(float3(.082,.217,.377)*core+float3(.009,.036,.089)*fringeBlue);
    for(int i=0;i<8;i++){
        float t=float(i);
        float2 offset=(q+g*(.276f+t*.212f))*float2(1.38f,1);
        float r=length(offset)/(.0055f+.027f*hash(float2(t,15)));
        float disk=(1-smoothstep(.77f,1.04f,r));
        float rim=exp(-sq((r-.907f)*15.f))*.33f;
        float3 coating=mix(float3(.18,.64,1),float3(1,.366,.095),hash(float2(t,49)));
        col+=vis*(.0026f+.0106f*hash(float2(7,t)))*(disk+rim)*coating;
    }
    float2 ellipse=(q+.89f*g)*float2(1.44f,1);
    float radius=length(ellipse);
    col+=float3(.012,.005,.0014)*vis*exp(-sq((radius-.095f)*94.f));
    float cosine=saturate(dot(normalize(ellipse+1e-6),normalize(g+1e-6)));
    col+=float3(.015,.005,.0023)*vis*(.12f+.88f*cosine)*smoothstep(.054f,.141f,radius)*(1-smoothstep(.14f,.16f,radius));
    float glare=exp(-length(d)*9.54f);
    col+=vis*glare*float3(.114,.048,.015);
    float2 ghost=uv+float2(-.0016f,.0038f);
    col+=max(src.sample(lin,ghost,level(log2(dims.x*.0009f))).rgb-.52f,0.f)*float3(.0083,.011,.009);
    float edge=saturate(r2*3.46f);
    col*=1-r2*1.023f;
    float3 aberration=glow(src,uv,log2(dims.x*.00081f));
    col=mix(col,aberration,.083f*edge*edge);
    float exposure=mix(.948f,.64f,f.top.w);
    col*=exposure*float3(1.053f,.987f,.913f);
    col+=float3(.0029f,.0041f,.0066f);
    col=curve(col);
    col=pow(col,float3(.4535f));
    float luma=dot(col,float3(.2126,.7152,.0722));
    float lc=1-smoothstep(.256f,.93f,luma);
    col=mix(float3(luma),col,.949f+.056f*lc);
    col+=float3(-.013f,.0031f,.0094f)*lc*lc;
    float grain=hash(float2(id)+f.data.z*float2(1.72,4.78))-.5f;
    col+=grain*(.009f+.018f*luma*(1-luma));
    dst.write(float4(col,1),id);
}
