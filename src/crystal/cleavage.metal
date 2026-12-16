inline float3 volumePosition(float3 p){
    return p*float(volumeRate)+float3(.5f*volumeWidth,float(volumeBase),.5f*volumeWidth);
}
inline float3 incidentFluence(texture3d<float> field,float3 p,float lod){
    float3 uv=volumePosition(p)/float3(float(volumeWidth),float(volumeHeight),float(volumeWidth));
    return field.sample(linearEdge,uv,level(lod)).rgb;
}
// 晶格裡的包裹層。a、b 是長軸兩端，第三個向量朝裂隙深處，
// w 分別是半寬、中心半厚度及夾層折射率。單位與外殼一致。
// 近側剝片沿兩個錯位的斜階展開，較深的節理由斷掉的晶腰延伸進入晶芯。
struct Lamella {float4 a,b,inward;};
constant Lamella lamellae[]={
    {{ .389f,1.307f,.435f,.085f},{ .217f,1.616f,.566f,.0028f},{ .284f,-.284f,-1.f,1.347f}},
    {{ .271f,1.594f,.543f,.061f},{ .019f,1.650f,.681f,.0044f},{ .071f, .041f,-1.f,1.289f}},
    {{ .337f,1.483f,.313f,.121f},{-.216f,1.851f,.471f,.0039f},{-.29f, .118f,-1.f,1.416f}},
    {{ .353f,1.516f,.491f,.076f},{ .133f,1.815f,.612f,.0021f},{-.03f,-.038f,-1.f,1.338f}},
    {{ .192f,1.740f,.615f,.053f},{-.096f,2.114f,.733f,.00079f},{-.21f,-.06f,-1.f,1.376f}},
    {{ .169f,1.708f,.479f,.092f},{ .281f,1.283f,.241f,.0034f},{-.72f, .59f,-1.f,1.438f}},
    // 中腰癒合裂隙沿主應力方向分叉，深度錯開。近側的裂尖僅剩細小氣液包裹體。
    {{-.484f,2.673f,.221f,.140f},{ .118f,3.056f,.160f,.00157f},{ .24f, .16f,-1.f,1.474f}},
    {{-.511f,2.798f,.351f,.102f},{-.078f,2.553f,.217f,.00171f},{-.38f, .07f,-1.f,1.422f}},
    {{ .168f,3.087f,.052f,.106f},{ .516f,3.374f,-.028f,.0013f},{ .56f,.39f,-1.f,1.473f}},
    {{-.217f,2.605f,.382f,.054f},{ .172f,2.329f,.363f,.0008f},{ .044f,-.63f,-1.f,1.448f}},
    {{-.078f,2.659f,.119f,.081f},{ .098f,2.445f,.089f,.0015f},{-.33f, .41f,-1.f,1.379f}},
    {{ .526f,3.672f,.091f,.084f},{ .154f,3.428f,.246f,.0016f},{ .47f, .26f,-1.f,1.491f}},
    {{ .202f,3.477f,.283f,.064f},{-.188f,3.238f,.377f,.0014f},{ .31f, .11f,-1.f,1.389f}},
    // 上段的解理錯開生長，不貫穿柱身。每一片都與鄰片有獨立的傾角和消光。
    {{-.481f,3.682f,-.062f,.097f},{-.116f,4.042f,.093f,.0019f},{ .49f,-.72f,-1.f,1.453f}},
    {{-.119f,3.969f,.166f,.061f},{ .178f,4.411f,.273f,.0013f},{ .52f,-.23f,-1.f,1.407f}},
    {{ .029f,4.273f,.312f,.087f},{ .341f,4.506f,.112f,.0018f},{ .17f,-.47f,-1.f,1.434f}},
    {{-.386f,4.691f,.386f,.118f},{ .183f,4.323f,.257f,.0013f},{ .59f, .47f,-1.f,1.499f}},
    {{-.048f,4.445f,.224f,.068f},{ .369f,4.233f,.128f,.0009f},{ .47f, .42f,-1.f,1.449f}},
    {{ .147f,4.213f,.371f,.066f},{ .526f,4.021f,.193f,.0016f},{ .09f, .37f,-1.f,1.416f}},
    {{-.382f,1.583f,-.27f,.31f},{ .47f,.687f,.131f,.0047f},{ .18f,-.49f,-1.f,1.218f}}
};
inline bool healing(int i){return i==4||(i>=6&&i<int(sizeof(lamellae)/sizeof(Lamella))-1);}
struct Sliver {
    float t;
    int id;
    float3 n,u,v;
    float2 uv;
    float depth,edge,fill;
};
// 先用薄楔的兩個面求近交點，再以斷裂的側緣限制生長範圍。
// 相鄰裂紋有不同傾角，視線或折射率改變時，切入與離開的位置也不同。
inline Sliver firstSliver(float3 p,float3 ray,float stop,int ignore){
    Sliver best={stop,-1,Y,Y,Y,0,0,0,0};
    for(int i=0;i<int(sizeof(lamellae)/sizeof(Lamella));i++){
        if(i==ignore)continue;
        Lamella f=lamellae[i];
        float3 origin=(f.a.xyz+f.b.xyz)*.5f;
        float3 axis=(f.b.xyz-f.a.xyz)*.5f;
        float bound=sq3(axis)+sq(f.a.w*1.36f);
        float3 q=p-origin;
        if(sq3(q-ray*clamp(dot(q,ray),0.f,best.t))>bound)continue;
        float3 u=safeUnit(axis);
        float3 normal=safeUnit(cross(u,f.inward.xyz));
        float3 v=cross(normal,u);
        float3 n=dot(ray,normal)>0.f?-normal:normal;
        float slope=f.b.w*.496f*rsqrt(sq3(axis));
        float3 side=n-u*slope;
        float det=dot(ray,side);
        if(det>-.011f)continue;
        float t=(f.b.w-dot(q,side))/det;
        if(t<=.00008f||t>=best.t-.00033f)continue;
        float3 m=q+t*ray;
        float2 st=float2(dot(m,axis)/sq3(axis),dot(m,v)/f.a.w);
        if(max(abs(st.x),abs(st.y))>1.28f)continue;
        float seam=noise2(st*float2(8.7f,3.f)+7.19f*i)-.5f;
        float fracture=noise2(st*float2(35.2f,14.5f)+.419f*i)-.5f;
        float width=1.f-.476f*abs(st.x)-.12f*st.x;
        float shape=abs(st.y+.218f*st.x+.126f*abs(st.x+.16f));
        float dist=min(width-shape,1.f-abs(st.x-.137f*st.y)-.31f*abs(st.y));
        dist+=.329f*seam+.176f*fracture;
        float fill=1.f;
        if(healing(i)){
            // 羽裂沿原生長線癒合。體積噪聲使同一條線交替出現空腔、針狀裂尖和透明區。
            float3 pos=p+t*ray;
            float shift=.231f*st.x+.23f*seam+.071f*fracture;
            float y=st.y+shift+.089f*st.x*st.x;
            float taper=1.f-sq(st.x);
            float fractures=value3(pos*24.63f+.513f*i);
            float inclusion=value3(pos*98.9f+.61f*fractures);
            float filaments=noise2(float2(2.61f*st.x+7.1f*i,14.71f*y+2.1f*fractures));
            float tips=gauss((y-.11f*fracture)*11.13f)+.62f*gauss((y+.22f+.36f*st.x)*18.1f);
            float bridges=fade(.391f,.782f,.491f*fractures+.321f*inclusion+.336f*filaments);
            dist=min(taper,.78f*taper-abs(y)+.26f*seam+.156f*fracture);
            float plume=fade(.01f,.36f,dist)*fade(.051f,.39f,taper);
            fill=plume*sat(.49f*sq(bridges)+.73f*tips*(.16f+.84f*bridges));
            if(i==4)fill=sqrt(fill)*plume;
            if(fill<.014f)continue;
        }
        if(dist<=0.f)continue;
        float h=f.b.w*(1.f+.496f*st.x);
        if(t+2*h>=stop)continue;
        best={t,i,n,u,v,st,h,dist,fill};
    }
    return best;
}
struct Transit {float3 point,dir,light;float loss;};
// 裂隙兩面不平行。先在石英到流體的界面做 Fresnel 取樣，若穿入
// 夾層則再穿出背面。兩次折射之間的側移保留下來，反射會再命中實體晶面。
// 薄楔可能在斷壁上截斷。斜穿的一小段仍以該晶體的真實外殼為界，
// 留下的半片只計一次散射，之後繼續追到外殼，不跨到另一塊礦物。
inline Transit crossSliver(instance_acceleration_structure tree,device const Crystal& g,
                           Sliver s,float3 hit,float3 dir,float index,float3 sun,float phase){
    Lamella f=lamellae[s.id];
    float2 uv=s.uv;
    float2 cell=float2(9.73f*uv.x+3.12f*uv.y,5.14f*uv.y-.94f*uv.x)+2.78f*s.id;
    float cleft=fbm(.71f*cell);
    float salt=value3(hit*137.6f);
    float step=noise2(floor(cell+.41f*salt));
    float slope=f.b.w*.992f/max(.01f,length(f.b.xyz-f.a.xyz));
    float3 n=safeUnit(s.n+s.u*(.21f*(step-.5f)-slope)+s.v*(.219f*(cleft-.5f)+.056f*(salt-.5f)));
    float cosine=sat(-dot(dir,n));
    float ratio=index/f.inward.w;
    float3 inward=refract(dir,n,ratio);
    float partial=sq3(inward)<.01f?1.f:fren(cosine,ratio);
    float vein=fade(.23f,.63f,cleft+.21f*(salt-.5f));
    float rim=healing(s.id)?0.f:fade(.132f,.016f,s.edge);
    float streak=gauss((abs(uv.y+.311f*uv.x)-.274f+.039f*cleft)*58.f);
    float intact=s.fill*fade(0.f,.087f,s.edge)*sat(.31f+.591f*vein+.36f*rim);
    float3 reflection=reflect(dir,n);
    float facing=powr(sat(dot(sun,reflection)),27.f);
    float blaze=powr(sat(dot(sun,reflection)),537.f);
    float micro=.29f+.731f*sq(vein)+.61f*sq(salt);
    float3 chalk=mix(float3(.32f,.691f,.784f),float3(1.17f,.91f,.569f),sat(.31f+.52f*facing+.26f*salt));
    float hair=.061f*streak+.117f*rim+.024f*partial+.014f*vein;
    float3 c=intact*micro*(chalk*(hair+1.37f*facing)+GOLD*blaze*8.97f);
    float loss=1.f-intact*(.024f+.151f*sq(vein)+.176f*rim);
    float3 outDir=dir,origin=hit;
    if(phase<intact){
        if(phase<intact*partial||cosine<=.003f)outDir=reflection;
        else{
            float3 back=safeUnit(s.n+s.u*slope+s.v*(.134f*(step-.5f)+.061f*(salt-.5f)));
            float path=2.f*s.depth/max(.15f,-dot(back,inward));
            float3 segment=globalVector(g,inward);
            float3 pos=g.base.xyz+g.base.w*globalVector(g,hit);
            intersector<triangle_data,instancing> test;
            test.assume_geometry_type(geometry_type::triangle);
            test.accept_any_intersection(true);
            auto wall=test.intersect(ray(pos,segment,.00008f,path*g.base.w+.00024f),tree,2);
            if(wall.type==intersection_type::none){
                origin+=inward*path;
                outDir=refract(inward,back,1.f/ratio);
                loss*=exp(-path*(.32f+.8f*vein));
            }
        }
    }
    return {origin,outDir,c,loss};
}

// 中央癒合窗、鐵質雲團與不連續的停長紋位在晶內的固定位置。
// 透光係數沿每一段實際路徑積分，不用外表面 UV 決定整條光路的霧度。
struct Growth {float3 extinction;float haze,window,band;};
inline Growth growthZone(float3 q){
    float3 c=float3(.61f*q.x-.73f*q.z,q.y+.16f*q.x,.73f*q.x+.61f*q.z);
    float strata=value3(c*float3(3.31f,2.18f,4.1f));
    float warmth=value3(c*float3(8.13f,6.82f,11.83f)+strata);
    float h=c.y-.24f*q.x+.113f*q.z+.037f*(strata-.5f);
    float fold=h+.34f*(strata-.5f)+.091f*(warmth-.5f)+.316f*c.z-.221f*c.x;
    float deposit=fade(.343f,.836f,.69f*warmth+.39f*value3(c*6.1f+4.76f));
    float marks=gauss((fold-3.27f)*6.17f)+.71f*gauss((fold-3.71f)*9.3f);
    float band=deposit*(.19f*strata+.629f*marks)*fade(1.61f,2.86f,h);
    float zone=gauss((c.z-.432f)*2.71f)*gauss((h-2.38f)*.816f);
    float window=fade(.27f,.726f,.56f*zone+.68f*strata+.18f*warmth)*fade(.23f,.86f,q.y);
    float cloud=fade(.34f,.742f,.739f*(1.f-strata)+.431f*warmth);
    float base=fade(1.86f,.42f,h);
    float haze=sat(.19f*base+.82f*cloud+.21f*warmth-.41f*window);
    float3 extinction=float3(1.21f,.314f,.369f)*(1.f-.471f*window);
    extinction+=float3(.891f,.441f,.512f)*haze+float3(.53f,.076f,.135f)*base;
    extinction+=float3(.57f,.534f,.499f)*band;
    return {extinction,haze,window,band};
}
