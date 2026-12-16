// 在光源座標中累積穿過起伏水面的通量。各層扣掉平靜水面原本的折射偏移，
// 查詢斜坡時才不會在不同深度的兩張圖間看到重複的焦散。
constant float2 basin=float2(-1.184f,-.514f);
constant float basinSize=2.58f;
constant float2 pebbleBed=float2(-.328f,-.302f);
constant float pebbleWidth=.545f;
constant float2 quartzBed=float2(-.286f,.987f);
constant float quartzWidth=.889f;
constant float quartzSlope=.414f,quartzDepth=.312f,quartzStep=.062f;
inline float3 quartzWindow(){return safeUnit(float3(.594f,-1.f,-.177f));}
constant float2 shoal=float2(-13.4f,41.2f);
constant float shoalSize=50.4f;
constant float2 flats=float2(4.54f,44.39f);
constant float flatsSize=13.54f;
constant float flatStart=.49f,flatStep=.393f;
inline float3 incidence(){return safeUnit(float3(.49f,-1.f,.24f));}
inline float2 slopeOf(float3 v){return v.xz/max(.01f,-v.y);}
inline float2 flatWater(){return slopeOf(refract(incidence(),Y,1.f/1.333f));}
inline float3 lakeIncidence(){return -EDGE_RAY;}
inline float2 lakeSlope(){return slopeOf(refract(lakeIncidence(),Y,1.f/1.333f));}
inline float lakeDepth(float i){return .34f+.49f*i+.067f*i*i;}
inline float planeDepth(float i){return .061f+.071f*i+.014f*i*i;}

kernel void focusWater(constant Settings& f [[buffer(0)]],device atomic_uint* flux [[buffer(1)]],
    texture2d_array<float> ripples [[texture(0)]],uint2 id [[thread_position_in_grid]]){
    int size=f.run.x;
    bool lake=f.values.x>16.f;
    bool close=f.run.w!=0;
    bool slopeBed=close&&!lake&&f.values.x>=4.09f;
    float span=close?(lake?flatsSize:slopeBed?quartzWidth:pebbleWidth):lake?shoalSize:basinSize;
    float2 start=close?(lake?flats:slopeBed?quartzBed:pebbleBed):lake?shoal:basin;
    float pitch=span/float(size*f.run.z);
    float2 xy=start+pitch*(float2(id)+.5f);
    float tm=f.values.x;
    float h=wave(xy,tm,ripples);
    float3 norm=waveNormal(xy,tm,close?(lake?.0091f:slopeBed?.00191f:.00063f):lake?.047f:.0058f,ripples);
    float3 rayDir=lake?lakeIncidence():slopeBed?quartzWindow():incidence();
    float3 d=refract(rayDir,norm,1.f/1.333f);
    if(d.y>=-.1f)return;
    float2 slope=slopeOf(d),base=slopeOf(refract(rayDir,Y,1.f/1.333f));
    float fluxScale=dot(-rayDir,norm)/max(.22f,norm.y*(-rayDir.y));
    float strength=clamp(fluxScale,0.f,2.f)*1024.f;
    for(uint i=0;i<f.run.y;i++){
        float depth=close?(lake?flatStart+flatStep*i:.063f+.031f*i):lake?lakeDepth(i):planeDepth(i);
        if(slopeBed){
            // 深度依 x 改變。解出折射光與斜平面相交的高度，轉回水面投影。
            depth=(quartzDepth+quartzStep*i-quartzSlope*(xy.x+h*slope.x))/(1.f+quartzSlope*slope.x);
            if(depth<=.001f)continue;
        }
        float2 world=xy+h*slope+depth*(slope-base);
        float2 q=(world-start)*(size/span)-.5f;
        if(any(q<0.f)||any(q>=float(size-1)))continue;
        uint2 p=uint2(floor(q));
        uint j=((i+f.run.w)*size+p.y)*size+p.x;
        float2 m=fract(q);
        float4 w=float4(1-m.x,m.x,1-m.x,m.x)*float4(1-m.y,1-m.y,m.y,m.y);
        uint4 energy=uint4(w*strength+.5f);
        atomic_fetch_add_explicit(flux+j,energy.x,memory_order_relaxed);
        atomic_fetch_add_explicit(flux+j+1,energy.y,memory_order_relaxed);
        atomic_fetch_add_explicit(flux+j+size,energy.z,memory_order_relaxed);
        atomic_fetch_add_explicit(flux+j+size+1,energy.w,memory_order_relaxed);
    }
}
kernel void resolveWater(constant Settings& f [[buffer(0)]],device const uint* flux [[buffer(1)]],
    texture2d_array<float,access::write> atlas [[texture(0)]],uint3 id [[thread_position_in_grid]]){
    uint n=f.run.x,j=(id.z*n+id.y)*n+id.x;
    float sum=flux[j];
    if(min(id.x,id.y)>0&&max(id.x,id.y)<n-1)
        sum=sum*.78f+(flux[j-1]+flux[j+1]+flux[j-n]+flux[j+n])*.055f;
    atlas.write(float4(sum/(1024.f*sq(float(f.run.z)))),id.xy,id.z);
}
inline float3 causticLight(texture2d_array<float> atlas,float3 p,float tm,float cone){
    float window=fade(8.55f,7.73f,tm)*fade(.014f,-.036f,p.y)*fade(-1.02f,-.42f,p.y);
    if(window<.0001f)return 0;
    float2 plane=p.xz+flatWater()*p.y;
    float2 uv=(plane-basin)/basinSize;
    float edge=.5f-max(abs(uv.x-.5f),abs(uv.y-.5f));
    if(edge<.018f)return 0;
    float depth=max(.061f,-p.y);
    float z=clamp((sqrt(sq(.071f)+.056f*(depth-.061f))-.071f)/.028f,0.f,4.999f);
    int index=int(z);
    float a=atlas.sample(linearEdge,uv,index,level(0)).x;
    float b=atlas.sample(linearEdge,uv,index+1,level(0)).x;
    float flux=mix(a,b,fract(z));
    float sparkle=min(11.f,max(0.f,flux-mix(1.14f,1.49f,fade(.2f,.83f,p.z))));
    float3 lamp=mix(float3(.391f,.736f,.432f),float3(1.f,.733f,.369f),fade(-.06f,.67f,plane.y));
    float beam=gauss((plane.x+.054f-.12f*plane.y)*1.72f);
    float gate=fade(.018f,.13f,edge)*fade(.013f,.004f,cone);
    float near=fade(.23f,.85f,p.z);
    float3 color=lamp*(.027f+flux*.18f+sparkle*(.41f+1.63f*sqrt(sparkle)))*beam*window*gate*(1.17f+.44f*near);
    if(near>.01f&&depth>.108f){
        float3 prism;
        for(int i=0;i<3;i++){
            float2 off=uv+float(i-1)*(.0063f*depth/basinSize)*flatWater();
            float a=atlas.sample(linearEdge,off,index,level(0)).x;
            float b=atlas.sample(linearEdge,off,index+1,level(0)).x;
            float light=mix(a,b,fract(z));
            float edge=min(11.f,max(.0f,light-1.41f));
            prism[i]=.041f+light*.189f+edge*(.491f+1.19f*sqrt(edge));
        }
        float3 day=mix(float3(.613f,.761f,.821f),float3(1.29f,.971f,.573f),fade(-.112f,.247f,plane.x));
        color=mix(color,prism*day*(1.72f*window*beam*gate),.87f*near);
    }
    if(tm>4.09f&&tm<6.86f&&p.z>.91f){
        // 水下的第二束天光沿砂床斜率聚焦。每個取樣點從相鄰兩個
        // 斜截面的光通量復原亮度，讓光紋接續穿過晶根和前面的礫石。
        float2 slope=slopeOf(refract(quartzWindow(),Y,1.f/1.333f));
        float2 pos=(p.xz+p.y*slope-quartzBed)/quartzWidth;
        float layer=(depth+quartzSlope*p.x-quartzDepth)/quartzStep;
        float field=fade(.497f,.416f,max(abs(pos.x-.5f),abs(pos.y-.5f)));
        float energy=field*fade(-1.27f,.091f,layer)*fade(4.57f,3.17f,layer);
        energy*=fade(4.09f,4.79f,tm)*fade(6.86f,6.17f,tm)*fade(.0039f,.0013f,cone);
        if(energy>.0001f){
            float z=clamp(layer,0.f,2.999f);
            int n=6+int(z);
            float3 rgb;
            for(int k=0;k<3;k++){
                float2 q=pos+float(k-1)*(.0043f*depth/quartzWidth)*slope;
                float a=atlas.sample(linearEdge,q,n,level(0)).r;
                float b=atlas.sample(linearEdge,q,n+1,level(0)).r;
                float ray=mix(a,b,fract(z));
                float flash=clamp(ray-1.23f,.0f,7.31f);
                rgb[k]=.089f*ray+flash*(.41f+1.06f*sqrt(flash));
            }
            float ridge=gauss((p.z-1.384f)*6.37f)*gauss((p.x-.363f)*3.37f);
            float3 gold=mix(float3(.436f,.733f,.672f),float3(1.43f,1.14f,.639f),fade(-.111f,.268f,p.x));
            color+=energy*gold*rgb*window*(.37f+1.67f*ridge);
        }
    }
    if(tm<4.06f&&depth<.174f){
        float2 q=(plane-pebbleBed)/pebbleWidth;
        float fadeOut=fade(.5f,.391f,max(abs(q.x-.5f),abs(q.y-.5f)))*fade(4.06f,3.01f,tm)*fade(.174f,.124f,depth);
        if(fadeOut>.001f){
            // 折射率色散讓光網的兩側分別偏紅與藍，偏移量依水深而變。
            float z=clamp((depth-.063f)/.031f,0.f,2.999f);
            int n=6+int(z);
            float3 rgb;
            for(int i=0;i<3;i++){
                float2 pos=q+float(i-1)*.0081f*depth*flatWater()/pebbleWidth;
                float a=atlas.sample(linearEdge,pos,n,level(0)).r,b=atlas.sample(linearEdge,pos,n+1,level(0)).r;
                float ray=mix(a,b,fract(z));
                float high=sat((ray-1.36f)*.193f)*5.18f;
                rgb[i]=.019f+.124f*ray+high*sqrt(high)*1.21f;
            }
            float hue=fade(-.052f,.059f,plane.x-.18f*plane.y);
            float3 gold=mix(float3(.043f,.402f,.378f),float3(1.13f,.74f,.284f),hue);
            float patch=.143f+.744f*gauss((plane.x-.119f-.39f*plane.y)*11.9f);
            patch*=.39f+.73f*fade(-.218f,-.113f,plane.y);
            color=mix(color,gold*rgb*window*patch,fadeOut);
        }
    }
    return color;
}

// 隨湖面移動的折射使水下岩板的投影伸縮，六個深度層的間距依可見的水深配置。
// 追蹤斜射天光穿過水面後的細焦散。各色的折射率略有不同，水越深色邊越寬。
inline float3 flatLight(texture2d_array<float> atlas,float3 p,float cone){
    float2 ray=lakeSlope();
    float2 q=(p.xz+p.y*ray-flats)/flatsSize;
    float edge=.5f-max(abs(q.x-.5f),abs(q.y-.5f));
    float depth=-p.y;
    float weight=fade(.021f,.157f,edge)*fade(2.63f,1.44f,depth)*fade(.117f,.039f,cone);
    if(weight<.001f)return 0;
    float step=clamp((depth-flatStart)/flatStep,0.f,2.999f);
    int n=6+int(step);
    float3 power;
    for(int c=0;c<3;c++){
        float2 uv=q+(float(c)-1.f)*.0097f*ray*depth/flatsSize;
        float a=atlas.sample(linearEdge,uv,n,level(0)).r;
        float b=atlas.sample(linearEdge,uv,n+1,level(0)).r;
        float flux=mix(a,b,fract(step));
        float glint=min(4.61f,max(.0f,flux-1.031f));
        power[c]=.079f*flux+glint*(.36f+2.18f*sqrt(glint));
    }
    return power*weight;
}
inline float shoalLight(texture2d_array<float> atlas,float3 p){
    float2 uv=(p.xz+lakeSlope()*p.y-shoal)/shoalSize;
    float edge=.5f-max(abs(uv.x-.5f),abs(uv.y-.5f));
    if(edge<.008f)return 0;
    float depth=max(.34f,-p.y);
    float x=clamp((sqrt(.2401f+.268f*(depth-.34f))-.49f)/.134f,0.f,4.999f);
    int i=int(x);
    float a=atlas.sample(linearEdge,uv,i,level(0)).x;
    float b=atlas.sample(linearEdge,uv,i+1,level(0)).x;
    float flux=mix(a,b,fract(x));
    float light=.069f+.36f*flux+.79f*powr(min(6.7f,max(0.f,flux-.99f)),1.37f);
    return light*fade(.009f,.086f,edge)*fade(6.7f,2.93f,depth);
}
