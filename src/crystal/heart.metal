// 第 15、17 面的交稜在晶軸高 2.36 與 3.89 個半徑處露出兩片平整礦皮。
// 沿稜上升和橫越湖面都使用同一組反射。微面法線按日照方向與視線半角定向。
struct PolishChip {float3 point,normal;float exponent;};
constant PolishChip glossChips[]={
    {LOW_CHIP,float3(-0.92317441f,-0.33834505f,-0.18240517f),213.f},
    {HIGH_CHIP,float3(-0.49833775f,0.39998141f,-0.76920371f),1152.f}
};
inline float chipGlint(float3 d,PolishChip a){
    float3 h=safeUnit(SUN-d);
    return powr(sat(dot(h,a.normal)),a.exponent);
}
inline float veilBorder(float2 uv){
    float2 border=min(uv,1-uv);
    return fade(0.f,.096f,min(border.x,border.y));
}
// 內含物貼在晶內的有限薄片上。用折射光束與薄片的交點取樣，
// 讓不同深度的雲母片、流體空腔、癒合紋在運鏡時各自產生視差。
inline float3 featherPlanes(float3 p,float3 ray,float len,float3 absorb,float3 sun,float3 key,float m,
                            RockMaps maps,thread float &extinction){
    float3 light=0;
    for(int i=0;i<11;i++){
        float4 plane=i==0?float4(.35f,-.044f,.896f,.571f):
                     i==1?float4(.409f,.066f,.914f,.765f):
                     i==2?float4(.13f,.177f,.93f,.843f):
                     i==3?float4(.781f,.067f,.631f,.666f):
                     i==4?float4(.441f,-.16f,.831f,-.042f):
                     i==5?float4(-.526f,.026f,.857f,.51f):
                     i==6?float4(.614f,.258f,.65f,1.117f):
                     i==7?float4(.212f,.92f,.4f,2.26f):
                     i==8?float4(.683f,.047f,-.673f,-.227f):i==9?float4(.347f,.013f,.936f,.68f):
                           float4(.8587f,.0934f,.5039f,.736677f);
        float k=dot(plane.xyz,ray);
        if(abs(k)<.00001f)continue;
        float s=(plane.w-dot(plane.xyz,p))/k;
        if(s<=.0001f||s>=len)continue;
        float3 q=p+ray*s;
        float3 n=safeUnit(plane.xyz);
        float facing=abs(dot(n,ray));
        float3 r=reflect(ray,n);
        float shine=powr(sat(dot(key,r)),7.f)+powr(sat(dot(sun,r)),17.f);
        float lod=max(0.f,m-log2(.17f+facing));
        float3 radiance=0;
        float opaque=0;
        if(i==10){
            // 微小水膜夾在癒合縫中，光程差由膜厚與膜內角度決定。
            float lateral=q.z-.533f,height=q.y-1.701f;
            float patch=gauss(height*17.3f)*gauss((lateral+.169f*height)*43.1f);
            float rough=maps[26].sample(mirror,q.zy*float2(3.78f,.91f),level(m)).r;
            float detail=maps[20].sample(mirror,float2(.68f+height*1.07f,.506f+.41f*lateral),level(m)).r;
            // 水膜沿微裂面分成數個楔形區域，膜厚略有不同，在掠射角下只反射窄條的彩光。
            float2 split=float2(89.f*lateral+21.f*height,37.f*height-37.f*lateral);
            float warp=noise2(split*1.74f+.14f);
            float chip=maps[26].sample(mirror,split*.188f+float2(.43f,.67f),level(m+.17f)).r;
            float hair=gauss((split.x+.167f*split.y+.231f*warp-.327f)*12.4f);
            float gap=fade(.173f,.789f,.39f*warp+.411f*noise2(split*3.47f)+.67f*chip);
            float thickness=clamp(1253.f+20760.f*lateral+130.f*rough+83.f*detail+61.f*(warp-.5f)+154.f*chip-76.f*hair,511.f,2718.f);
            float cosFilm=sqrt(max(0.f,1-sq(1.544f/1.335f)*(1-sq(facing))));
            float retardation=2.f*1.335f*thickness*cosFilm;
            float3 spectrum=.51f-.49f*cos(TAU*retardation/float3(624.f,536.f,451.f));
            float spot=powr(sat(dot(r,key)),126.3f);
            float glint=spot*patch*(.71f+2.51f*detail+1.7f*rough)*(.23f+1.28f*gap+.91f*hair+2.51f*chip);
            radiance=glint*(1.57f*spectrum*spectrum+.081f)*fade(.01f,.14f,cosFilm);
            opaque=patch*.48f;
        }else if(i==1){
            float y=q.y-1.583f*(q.x-.165f);
            float2 st=float2(.72f-1.3f*q.x,.265f+(2.47f-y)*.819f);
            float3 line=maps[24].sample(mirror,st,level(max(.0f,lod-.48f))).rgb;
            float clear=fade(.694f,.38f,abs(y-2.432f))*fade(.261f,.094f,abs(q.x-.204f));
            float ridge=max(0.f,line.g-.144f);
            radiance=clear*(ridge*1.15f+ridge*ridge*4.9f)*float3(.71f,.934f,1.f);
            opaque=clear*(.58f+ridge*.82f);
        }else if(i==2){
            float2 st=float2(.976f-1.158f*q.x,.527f+1.37f*(1.65f-q.y)+.05f*(q.x-.36f));
            float3 fleck=maps[20].sample(mirror,st,level(lod)).rgb;
            float3 detail=max(fleck-float3(.036f,.116f,.121f),.0f);
            float facet=gauss((q.x-.362f)*23.6f)*gauss((q.y-1.638f)*24.8f);
            float3 rainbow=.503f+.497f*cos(float3(.09f,2.18f,4.31f)+127.1f*(q.x-.36f+.29f*(q.y-1.63f))+7.47f*facing);
            radiance=detail*detail*veilBorder(st)*(.258f+3.811f*facet);
            radiance+=rainbow*facet*(.094f+2.93f*peak(detail))*sq(facing);
            opaque=.13f*peak(detail);
        }else if(i==0||i==4||i==6||i==7){
            float2 st=i==0?float2(.818f-1.565f*q.x,.538f+1.27f*(1.636f-q.y)-.13f*(q.x-.178f)):
                      i==4?float2(.52f+.697f*q.x,.595f-.662f*(q.y-2.05f)+.714f*q.x):
                      i==6?float2(.83f-.882f*q.x,.16f-.583f*(q.y-3.6f)-.61f*q.x):
                           float2(.515f-.87f*q.x,.43f-.562f*q.z);
            float3 plume=maps[25].sample(mirror,st,level(max(0.f,lod-1.19f))).rgb;
            float broad=veilBorder(st);
            float3 spark=plume*(.204f+.411f*plume+1.43f*plume*plume);
            float3 tint=mix(float3(.42f,.894f,.974f),float3(1.05f,.935f,.771f),sat(.62f*plume.g+q.x));
            float strength=i==0?1.92f:i==4?.27f:i==6?.66f:.196f;
            radiance=broad*strength*tint*spark;
            opaque=.61f*plume.g*broad;
        }else if(i==9){
            float2 st=float2(.39f+1.33f*q.x-.07f*q.y,.287f+.753f*(1.81f-q.y)+.21f*q.x);
            float3 shard=maps[15].sample(mirror,st,level(max(.0f,lod-.619f))).rgb;
            float fog=maps[26].sample(mirror,st*.994f+.241f,level(max(.0f,lod-.323f))).r;
            float near=gauss((q.y-1.533f)*2.729f)*gauss((q.x-.143f)*4.1f);
            float3 split=max(0.f,shard-float3(.013f,.197f,.174f));
            float3 edge=split*split*float3(.554f,.614f,.598f);
            float3 freckles=float3(.913f,.776f,.62f)*max(0.f,fog-.089f);
            radiance=near*(.58f*edge+freckles*(.148f+.72f*split.g));
            opaque=near*fog*.54f;
        }else{
            float2 st=i==3?float2(.83f-.845f*q.x,.79f-.536f*(q.y-1.31f)-.373f*q.z):
                      i==5?float2(.411f+.533f*q.x,.733f-.202f*q.y+.51f*q.z):
                           float2(.58f-.697f*q.z,.631f*q.y-.138f*q.x);
            float3 sheet=maps[15].sample(mirror,st,level(max(.0f,lod-1.34f))).rgb;
            float3 dust=maps[17].sample(mirror,st*2.016f+.218f,level(lod+.61f)).rgb;
            float3 ink=max(0.f,sheet-float3(.056f,.177f,.167f));
            float3 layer=ink*ink*(.13f+2.43f*ink*dust)+dust*dust*.046f;
            float cut=fade(.15f,.45f,ink.g+.36f*dust.r);
            float strength=i==3?.47f:i==5?.36f:.229f;
            radiance=layer*strength*(.29f+.71f*cut);
            opaque=.19f*cut;
        }
        float strength=(.617f+.39f*(1-facing)+.74f*shine)*fade(0.f,.034f,min(s,len-s));
        if(i!=1&&i!=10)strength*=1-.69f*fade(1.831f,2.36f,q.y)*fade(.46f,.19f,abs(q.x-.213f));
        light+=exp(-absorb*s)*radiance*strength;
        extinction+=opaque*strength;
    }
    return light;
}
// 大晶柱距離折射焦點極近。直接追向有限大小的日輪，保留斷角互相投影的半影，
// 也避免深度圖在主晶本身的斜面上內插出格紋。
inline float crystalSun(instance_acceleration_structure tree,float3 p,float3 n,float phase){
    float3 u=safeUnit(cross(Y,SUN)),v=cross(SUN,u);
    float angle=TAU*fract(phase*17.39f);
    float3 dir=safeUnit(SUN+solarRadius()*sqrt(phase)*(u*cos(angle)+v*sin(angle)));
    if(dot(n,dir)<=.0f)return 0.f;
    float reach=(skylightDepth()-dot(p-SKYLIGHT,SUN))/dot(dir,SUN);
    intersector<triangle_data,instancing> test;
    test.assume_geometry_type(geometry_type::triangle);
    test.accept_any_intersection(true);
    test.force_opacity(forced_opacity::opaque);
    auto hit=test.intersect(ray(p,dir,.00052f,reach),tree);
    return float(hit.type==intersection_type::none);
}
// 從實際裂面逆向追到迎光側，求穿入晶體的方向、光程與三色衰減。
// 只有朝向日照的微小解理會亮，內部大片透明區仍保留背景與折射。
inline float3 sliverLight(instance_acceleration_structure tree,Scene sc,device const Crystal& g,
                         Sliver s,float3 p,float3 ray,float3 sun,float lod,RockMaps maps,float phase,thread float& direct){
    float3 outward=Y;
    float len=hitBody(tree,sc,g,p,sun,2,outward);
    if(len<=0.f||dot(outward,sun)<.001f)return 0;
    float3 light=-refract(-sun,outward,.64767f);
    // 先估計折射方向，再從包裹體反求入射面。若離開後撞到山壁或其他晶體，
    // 這一層只剩格網積分的漫射回光。
    float3 n;
    float path=hitBody(tree,sc,g,p,light,2,n);
    if(path<=0.f||dot(n,sun)<=.001f)return 0;
    float3 entry=g.base.xyz+globalVector(g,p+path*light)*g.base.w;
    direct=crystalSun(tree,entry,globalVector(g,n),phase);
    if(direct<=0.f)return 0;
    float3 center=p+.5f*path*light;
    float3 fluence=exp(-path*growthZone(center).extinction)*(.43f+.57f*sat(dot(n,sun)));
    float3 lobe=reflect(ray,s.n);
    float tint=sat(dot(lobe,light));
    float3 normal=safeUnit(s.n+.12f*s.v+.07f*s.u);
    float glimmer=sat(dot(reflect(ray,normal),light));
    float2 uv=.39f*s.uv+float2(.541f,.512f)+float(s.id)*.219f;
    float3 flake=maps[25].sample(mirror,uv*float2(.93f,.76f),level(lod+.17f)).rgb;
    float3 brine=maps[24].sample(mirror,uv.yx+.21f,level(lod)).rgb;
    float salt=maps[26].sample(mirror,uv*float2(1.83f,1.17f)+.37f,level(lod+.22f)).r;
    float pattern=sat(.143f+.72f*flake.g+.27f*brine.g+.83f*salt);
    float grain=fade(.31f,.722f,value3(p*29.6f)+.17f*pattern);
    float crossing=s.fill*fade(.0f,.113f,s.edge);
    float ledge=healing(s.id)?0.f:gauss((s.edge-.043f)*17.f);
    float broad=(.137f+.78f*abs(dot(s.n,light)))*(.27f+.67f*grain+.14f*pattern);
    float edge=(.22f+ledge)*(.111f+1.67f*salt+.63f*flake.r);
    float flash=powr(tint,91.f)+.43f*powr(glimmer,69.f);
    float3 glint=GOLD*(.316f*broad+3.17f*flash*grain+edge*1.46f);
    float3 green=float3(.214f,.423f,.397f)*(.29f+.78f*pattern)*(.27f+1.31f*grain);
    float3 breakage=flake*(.21f+.94f*flake)*(.54f+.47f*pattern)+.38f*brine*brine;
    float inside=sat(dot(s.n,-ray));
    float reflective=sq(1.f-inside);
    float veins=fade(.18f,.643f,1.43f*salt+.531f*flake.g+.351f*brine.g+.134f*grain);
    float intact=fade(.21f,.674f,grain*.47f+veins*.53f+.237f*pattern);
    float factor=s.id<2?.61f:s.id<5?.39f:.19f;
    float response=factor*((healing(s.id)?.0f:.089f)+.41f*intact+.62f*reflective+.67f*ledge);
    float3 scattered=(glint+green)*(.59f+.73f*pattern)+breakage*(1.31f+1.67f*ledge);
    return crossing*fluence*scattered*response;
}
inline PrismPath heartPrism(instance_acceleration_structure tree,Scene sc,device const Crystal& g,float3 point,float3 d,float3 norm,int face,float eta,
                            float cone,RockMaps maps,texture3d<float> coreField,float phase){
    float radius=g.base.w;
    float3 p=localVector(g,point-g.base.xyz)/radius;
    float3 start=p,b=localVector(g,norm),n1=b;
    float near=.21f;
    for(int i=0;i<facetCount;i++){
        if(i==face)continue;
        float4 cut=g.plane[i];
        float gap=(cut.w-dot(cut.xyz,p))*rsqrt(max(.02f,1-sq(dot(b,cut.xyz))));
        if(gap<near){near=gap;n1=cut.xyz;}
    }
    float3 neighbor=b;
    float faultGap=radius>2.f?fractureEdge(p,face,int2(0,heartBreaks),neighbor):1.f;
    near=max(.0f,near);
    if(faultGap<near){near=faultGap;n1=neighbor;}
    float damage=face>=facetCount?1.f:fade(.104f,.007f,faultGap);
    float m=log2(max(1.f,cone*886.f/radius));
    float axial=fade(.28f,.64f,dot(d,g.ey.xyz));
    float edge=fade(.0037f,0.f,near)*(1.f-.83f*damage);
    float2 st=float2(.754f*p.x-.611f*p.z+.741f,.208f*p.y+.215f*p.z);
    float3 creases=maps[17].sample(mirror,st*float2(2.31f,3.41f),level(m+.26f)).rgb;
    float3 shell=maps[21].sample(mirror,st*float2(1.37f,1.89f),level(m)).rgb;
    float dust=maps[6].sample(mirror,st*2.17f+.73f,level(m)).r;
    float2 normal=maps[1].sample(mirror,st*float2(4.11f,3.19f),level(m+.57f)).xy-.5f;
    float cleft=fade(.026f,.003f,near)*fade(.121f,.61f,creases.r+dust*.66f);
    float plate=fade(.49f,.73f,p.x)+.59f*fade(-.13f,-.46f,p.x);
    float ridge=fade(.19f,.62f,creases.r+.23f*shell.g+.23f*dust);
    float flaw=fade(.63f,1.07f,creases.r+.38f*shell.g+dust*.51f);
    float etch=sat(.036f+.45f*cleft+.15f*ridge+.42f*flaw+.16f*plate);
    etch=sat(etch+damage*(.163f+.32f*ridge));
    float3 scratch=float3(normal.x,normal.y,-normal.x+.24f*normal.y);
    float3 n=oriented(globalVector(g,safeUnit(mix(b,n1,.36f*edge)+scratch*(.0036f+.177f*sq(etch)))),d);
    float3 R=reflect(d,n),T=refract(d,n,eta);
    if(dot(T,norm)>0.f){n=oriented(norm,d);R=reflect(d,n);T=refract(d,n,eta);}
    float F=fren(sat(dot(-d,n)),eta);
    float3 sun=SUN,key=skyBorder(point);
    float daylight=crystalSun(tree,point,norm,phase);
    float shine=sat(dot(sun,R)),rim=sat(dot(key,R));
    float warm=powr(shine,12.f)+.31f*powr(rim,31.f);
    float hot=powr(shine,87.f)+.54f*powr(rim,142.f);
    float fire=daylight*powr(shine,1341.f);
    float3 gold=float3(1.13f,.766f,.436f);
    float3 skylight=gold*(.29f*warm+(.14f+.79f*daylight)*hot+35.f*fire)+float3(.009f,.017f,.023f)*(.19f+sat(R.y));
    float erosion=fade(.031f,.005f,near)*(.14f+.86f*ridge);
    float bright=fade(.48f,.81f,shell.r+.24f*dust);
    float strip=fade(.45f,.783f,b.x)*fade(.09f,.38f,dot(n,key));
    float3 sparkle=mix(float3(.53f,.76f,.84f),gold,sat(.18f+.59f*strip+warm));
    float3 white=creases*creases*(.017f+plate*.083f)+shell*shell*(.004f+.033f*edge);
    float glint=(.036f+.27f*plate+.448f*strip+warm)*(.017f*ridge+.35f*flaw+.34f*erosion);
    float topWindow=fade(.49f,.23f,abs(p.x-.148f))*fade(.13f,.71f,p.z)*fade(1.71f,2.f,p.y);
    float vignette=1.f-.76f*topWindow;
    float3 L=skylight*F+white*(.16f+.214f*ridge)+sparkle*glint*.461f;
    // 晶稜的風化層依最鄰近切面逐漸增厚。石英片只有部分角度會接住天光。
    float2 rindUV=float2(.31f+.642f*p.z-.568f*p.x,.74f-.373f*p.y+.116f*p.x);
    float3 rind=maps[8].sample(mirror,rindUV,level(max(.0f,m-1.41f))).rgb;
    float3 crystal=maps[15].sample(mirror,rindUV*float2(.728f,.616f)+.215f,level(max(0.f,m-1.356f))).rgb;
    float3 grit=maps[21].sample(mirror,st*1.186f+.43f,level(max(.0f,m-.68f))).rgb;
    float chips=luma(rind)+.514f*crystal.r+.214f*grit.r;
    float vein=fade(.43f,.79f,chips);
    float glimmer=powr(sat(chips*.87f+.21f*creases.r),8.6f);
    float field=fade(.59f,.093f,abs(p.x-.15f))*.92f*fade(.36f,.84f,p.z);
    float body=sat(.014f+plate*.623f+.64f*strip+.31f*erosion+.69f*edge);
    float fragments=fade(.583f,.911f,chips+.127f*dust);
    float wash=sat(.54f*plate+.42f*warm+.29f*strip);
    float3 tint=mix(float3(.56f,.78f,.884f),gold,wash);
    float bands=powr(sat(.23f+.48f*shine+.43f*rim+.12f*b.x),4.f);
    float light=(.016f+.18f*vein+.337f*fragments+.842f*glimmer);
    L+=tint*body*light*(.17f+.47f*bands+.58f*edge)*(1-.39f*field);
    L+=gold*strip*(.009f+.009f*bright+.026f*ridge);
    L+=tint*float3(.17f,.23f,.249f)*crystal*crystal*(.024f+glimmer+.16f*vein);
    L+=GOLD*(.92f*glimmer+.019f)*edge*strip;
    float2 brokenUV=float2(.697f-1.41f*p.x+.641f*p.z-.048f*p.y,.283f+.561f*p.y-.213f*p.z);
    float frosted=maps[26].sample(mirror,brokenUV,level(max(0.f,m-1.07f))).r;
    float flake=maps[26].sample(mirror,brokenUV*1.89f+.127f,level(max(0.f,m-.116f))).r;
    float spot=max(0.f,frosted-.067f);
    float scale=(.09f+.39f*plate+.748f*body+.48f*strip)*(.71f+2.39f*glimmer+1.13f*warm);
    L+=tint*(spot*spot+.262f*spot+.092f*max(0.f,flake-.067f))*scale;
    L+=GOLD*sq(spot)*(.51f*edge+1.77f*glimmer+.449f*bands);
    float flank=sat(dot(b,float3(.34f,.87f,-.91f)));
    float framed=fade(.068f,.009f,near);
    float3 rimLight=mix(float3(.43f,.674f,.79f),gold,.32f+.46f*strip);
    L+=rimLight*framed*(1-.47f*field)*(.011f+.046f*ridge+.73f*sq(spot))*sat(.49f+flank+plate);
    L+=rimLight*edge*(.012f+.076f*ridge+.26f*glimmer);
    L*=vignette;
    // 水平生長間斷面在垂直晶軸的方向特別明顯，沿軸看時退到裂面後方。
    float clear=gauss((p.y-3.77f)*1.213f);
    float2 bandUV=float2(.531f+.381f*p.z-.618f*p.x,.436f+.257f*(3.811f-p.y)-.041f*p.x);
    float3 bandsAtDepth=maps[24].sample(mirror,bandUV,level(max(.0f,m-1.9f))).rgb;
    float band=max(.0f,bandsAtDepth.g-.173f);
    float wall=fade(.049f,.004f,abs(near))*(.116f+.69f*ridge);
    L+=float3(.754f,.921f,.865f)*clear*(.442f+.327f*wall)*band*(1-axial);
    // 面向天窗的窄晶稜上保留斷續的暈光。亮點的大小由剝蝕的面積決定。
    float sunWard=sat(fade(.38f,.68f,p.x)+.17f*strip+.19f*plate);
    float goldStreak=powr(sat(dot(n,safeUnit(sun-d))),10.f)*.71f+powr(sat(dot(n,safeUnit(key-d))),18.f);
    float flankLight=gauss((p.y-1.738f)*2.19f);
    float metallic=maps[26].sample(mirror,st*float2(2.28f,.962f),level(max(0.f,m-.31f))).r;
    float lightDust=max(0.f,.871f*metallic+.791f*flake-.083f);
    float edges=powr(sat(1.57f*spot+.55f*lightDust+.16f*ridge),2.91f);
    // 逆著晶軸看時，碎屑之間的平直面只在接近反射角時接住暖光，
    // 風化較深的晶稜則保留數個相鄰斷面的寬反光。
    float oblique=axial*fade(.13f,.64f,p.x);
    float polished=fade(.012f,.17f,near)*(.37f+.57f*(1.f-ridge));
    float glintWidth=fade(.24f,.061f,near);
    float coupled=sat(.089f+.142f*sq(ridge)+.31f*glintWidth+.33f*sq(goldStreak)-.072f*polished);
    float dustLight=mix(1.f,.743f*coupled,oblique);
    L+=gold*sunWard*dustLight*(.82f*lightDust+edges*4.63f)*(.162f+flankLight+.77f*clear)*(.44f+goldStreak);
    float3 coolGlass=mix(float3(.044f,.39f,.327f),float3(.39f,.716f,.726f),sat(.32f+.59f*bright));
    float2 lines=float2(.572f-.396f*p.z+.314f*p.x,.254f*p.y-.033f*p.z);
    float3 growth=maps[24].sample(mirror,lines,level(max(0.f,m-1.81f))).rgb;
    float3 needles=max(float3(0),growth-float3(.031f,.174f,.172f));
    float frost=fade(.29f,.71f,.41f*ridge+.63f*crystal.g+.47f*rind.g+.132f*flake);
    float overhang=fade(1.47f,3.21f,p.y);
    L+=.37f*axial*(.41f+.59f*overhang)*(coolGlass*(.067f*vein+.138f*frost+.021f*ridge)+
         (.071f+.191f*oblique+.074f*framed)*needles*(.61f+frost));
    L+=oblique*gold*(.28f*glintWidth+.076f*frost)*(.032f+1.36f*spot+.349f*flake)*(.39f+.85f*goldStreak);
    float cap=fade(3.38f,4.54f,p.y);
    float apex=fade(4.13f,4.63f,p.y);
    float3 granite=mix(float3(.297f,.519f,.724f),float3(.963f,.937f,.808f),sat(.79f*warm+.32f*ridge));
    float mat=fade(.469f,.78f,ridge*.37f+grit.r*.74f+.53f*crystal.r);
    float clearRidge=fade(.168f,.011f,near);
    L+=cap*granite*(.083f*clearRidge+.069f*apex)*(.03f+1.319f*sq(mat)+1.17f*spot+.44f*edge);
    L+=cap*granite*sq(edge)*(.071f+.414f*mat);
    float foil=fade(.021f,.002f,near)*(.116f+.69f*plate+.41f*warm);
    L+=gold*foil*(.004f+.23f*ridge+.94f*spot);
    L+=gold*gauss(distance(point,glossChips[0].point)*29.1f)*chipGlint(d,glossChips[0])*daylight*218.f;
    float3 offset=point-glossChips[1].point;
    float drift=dot(offset,g.ey.xyz);
    float width=length(offset-drift*g.ey.xyz);
    float flakeSpot=gauss(width*10.73f)*gauss(drift*6.1f);
    float polishLine=gauss(width*6.11f)*gauss(drift*1.01f)*(.037f+ridge+.36f*spot);
    L+=gold*(flakeSpot*(.61f+.83f*ridge)*39.7f+2.82f*polishLine)*chipGlint(d,glossChips[1])*daylight*1.89f;
    // 風化面上成群的解理薄片略偏離母晶法線。鏡頭經過半角方向時，
    // 遠處先看見連續的亮帶，靠近後才分辨出一片片裂面反光。
    float3 windowH=safeUnit(sun-d);
    float edgeLight=powr(sat(dot(n,windowH)),51.f);
    float crownLight=powr(sat(dot(n,safeUnit(SUN-d))),103.f);
    float3 polish=safeUnit(n+globalVector(g,scratch)*(.032f+.112f*ridge));
    float3 refringe=safeUnit(polish+g.ex.xyz*.094f-g.ez.xyz*.137f);
    float brokenSpec=powr(sat(dot(refringe,windowH)),117.f);
    float cleanSpec=powr(sat(dot(polish,windowH)),158.f);
    float frontShade=fade(.14f,.52f,-dot(d,n));
    float angle=1.f-.987f*axial;
    float veinLine=fade(.26f,.791f,.49f*ridge+.37f*creases.r+.81f*spot);
    float bandCut=fade(.16f,.026f,near);
    float lightCatch=.18f+.63f*veinLine+1.64f*spot+.39f*edge;
    float alongEdge=gauss((p.y-3.28f)*1.19f);
    // 寬晶面只有一部分裂隙正好映出天窗。沿反射方向投回洞頂，
    // 讓遮住光源的岩緣、蝕痕和亮點以不同速度掃過晶面。
    float broad=fade(.94f,.996f,b.x)*fade(2.19f,2.84f,p.y);
    float2 ceiling=point.xz+R.xz*((skyCenter().y-point.y)/max(.21f,R.y))-skyCenter().xz;
    float crackle=fbm(.273f*ceiling+.142f*noise2(ceiling*.72f));
    float sliver=fade(.21f,.721f,.61f*crackle+.36f*veinLine+.43f*spot+.29f*ridge);
    float shineArea=mix(1.f,.026f+.203f*sq(sliver)+.411f*bandCut,broad);
    float rimshine=(.46f*edgeLight+.72f*brokenSpec+.22f*crownLight)*
                     (.13f+.43f*plate+.38f*bandCut)*(1.f+.63f*alongEdge);
    float streaks=cleanSpec*(.176f+1.54f*alongEdge)*(.154f+3.36f*bandCut+2.34f*veinLine);
    L+=gold*angle*shineArea*(rimshine*lightCatch+streaks*(.18f+.82f*lightCatch))*
        (.18f+.67f*frontShade+.66f*fade(.114f,.61f,dot(n,sun)));
    float flash=gauss(distance(point,float3(-.8161565f,12.405943f,77.37642f))*2.91f);
    float3 stepNormal=safeUnit(float3(-.6645809f,.3193533f,-.6755337f)+.023f*scratch);
    L+=gold*flash*powr(sat(dot(stepNormal,windowH)),604.f)*(.73f+3.71f*veinLine+9.f*flake);
    float lid=fade(4.26f,4.91f,p.y);
    float terrace=powr(sat(dot(safeUnit(n+.404f*Y),windowH)),17.f);
    float shoulder=fade(.381f,.69f,p.x)*fade(.54f,.019f,abs(p.z));
    float3 flakes=GOLD*(.22f+1.4f*spot+.43f*ridge+1.37f*lightDust);
    L+=flakes*angle*(1-.63f*field)*((.18f+.91f*bandCut)*terrace*(.19f+1.81f*shoulder)+
                         (.28f+1.93f*crownLight)*lid*(.26f+.63f*bandCut));
    float direct=fade(5.19f,5.61f,p.y)*(1.f-axial);
    float blue=fade(.06f,-.49f,p.x+.31f*p.z-.16f);
    float plane=fade(.17f,.39f,dot(n,safeUnit(float3(.79f,.54f,-.29f))));
    float3 glacier=mix(float3(.392f,.653f,.714f),float3(.867f,.914f,.982f),blue);
    float cleave=fade(.239f,.589f,.31f*spot+.43f*ridge+.41f*flake+.391f*lightDust);
    L+=glacier*direct*(.108f+.396f*plane+.076f*cleave)*(.51f+.49f*framed);
    float collar=gauss((p.y-1.181f)*1.04f)*angle;
    float3 coldRim=mix(GOLD,float3(.47f,.918f,.853f),sat(.51f-.619f*p.x));
    L+=coldRim*collar*(.013f+.27f*ridge+.91f*sq(spot)+1.13f*sq(flake))*(.36f+1.51f*framed);
    // 晶體重新成長時留下平行的包裹層。沿結晶軸量距，
    // 薄於一個取樣寬度時，以投影面積分配反光的能量。
    float height=p.y-.127f*p.x+.016f*p.z+.0047f*(ridge-.31f);
    float3 thickness=float3(.0073f,.013f,.0055f);
    float3 smoothWidth=sqrt(thickness*thickness+sq(.39f*cone/radius));
    float3 offsets=(height-float3(3.433f,3.802f,4.131f))/smoothWidth;
    float3 twins=(height-float3(3.339f,3.843f,4.203f))/smoothWidth;
    float3 continuity=fade(.151f,.648f,.516f*crystal.r+.317f*grit.g+.491f*ridge+.23f*spot)
                      *float3(fade(.39f,-.14f,p.x),.81f,fade(-.36f,.18f,p.x));
    float3 layers=(exp(-offsets*offsets)+continuity*exp(-twins*twins))*thickness/smoothWidth;
    float cuts=dot(layers,float3(.148f,.072f,.197f))*(.31f+.81f*veinLine+.904f*spot);
    float ribs=fade(.36f,.84f,.41f*crystal.g+.63f*ridge+.21f*flake+.54f*spot);
    float side=fade(.272f,.61f,p.x);
    float3 layerLight=mix(float3(.394f,.69f,.642f),float3(1.26f,.897f,.592f),side);
    float profile=.18f+1.46f*spot+.29f*ridge+.49f*flake+.31f*creases.g;
    float sparkleLevel=dot(layerLight,float3(.193f,.352f,.124f))+.27f;
    L+=layerLight*cuts*(.176f+.34f*profile+1.06f*bright)*angle*(.19f+.81f*ribs);
    L+=gold*angle*angle*side*sq(edgeLight)*shineArea*(.43f+3.56f*alongEdge)*(profile*.46f+.47f+1.42f*veinLine);
    L+=gold*angle*side*sqrt(shineArea)*powr(sat(dot(polish,windowH)),91.f)*(.041f+.17f*framed+1.4f*spot+.136f*bandCut);
    // 這列偏離正晶面的微小解理在水面上方依序反光，和寬光斑共享同一個入射方向。
    float3 halfLocal=localVector(g,windowH);
    float3 facet=safeUnit(float3(.886f,.116f,.458f)+.111f*scratch);
    float3 chip=safeUnit(float3(.894f,-.137f,.419f)+.086f*scratch);
    float seam=sat(fade(.22f,.61f,p.x)*fade(.21f,.37f,p.z))*fade(1.84f,2.84f,p.y);
    float glints=powr(sat(dot(facet,halfLocal)),143.f)+.33f*powr(sat(dot(chip,halfLocal)),182.f);
    float dustField=powr(sat(.63f*metallic+.291f*ridge+.62f*spot+.19f*vein+.44f*flake),3.47f);
    float fillLight=.31f+.43f*clearRidge+2.44f*dustField+2.17f*sq(spot);
    L+=gold*seam*glints*fillLight*(.63f+.76f*alongEdge)*(.23f+2.63f*veinLine);
    L+=gold*seam*powr(sat(dot(facet,halfLocal)),648.f)*sq(.17f+2.19f*dustField)*3.77f;
    // 迎光的終端面有兩組平行解理。陡斜的薄片先在晶尖反光，
    // 等俯角增大，低一階的風化面才接續映出同一扇天窗。
    float3 steep=safeUnit(float3(.839f,.543f,.047f)+.131f*scratch);
    float3 slant=safeUnit(float3(.784f,.621f,.039f)+.162f*scratch);
    float flint=powr(sat(dot(halfLocal,steep)),167.f)+.69f*powr(sat(dot(halfLocal,slant)),244.f);
    float split=gauss((p.y-4.136f)*1.32f)*fade(-.47f,-.162f,p.z)*fade(.373f,.227f,p.z);
    float shingle=split*fade(.357f,.673f,p.x)*(.091f+.59f*sq(veinLine)+.97f*ridge);
    float firefly=.16f+.81f*flake+3.63f*dustField+2.71f*sq(spot)+.69f*framed;
    L+=float3(1.28f,.819f,.448f)*flint*shingle*(.46f+2.33f*firefly);
    float root=gauss((p.y-1.19f)*1.17f)*gauss((p.x+.176f)*1.91f);
    float rake=fade(.086f,.446f,dot(d,g.ey.xyz));
    L+=angle*root*(1.f-.83f*rake)*float3(.236f,.782f,.561f)*(.137f+.51f*spot+.36f*sq(vein)+.67f*sq(ridge)*sparkleLevel);
    // 正對天窗的寬切面與其微小晶面共享入射通量。保留少量銳利的
    // 高光，避免整個平面同時疊加完整的鏡射與多層包裹體反射。
    float polishLoss=broad*fade(.169f,.897f,edgeLight+.41f*warm);
    float mirrorShare=.361f+.374f*sliver+.224f*edge+.46f*sq(spot);
    L*=mix(1.f,min(1.f,mirrorShare),polishLoss);
    L*=1.f-.28f*oblique*polished;
    // 從晶根向上掠射時，左側的氧化包裹層遮住底部回光。
    float lower=fade(1.88f,1.27f,p.y);
    float turning=rake*fade(4.29f,1.73f,p.y);
    float shade=turning*(.289f+.24f*fade(.26f,.67f,p.x));
    L*=1.f-shade*(.273f+.59f*fade(.096f,.74f,luma(L)));
    L*=1.f-.74f*lower*rake;
    float ragged=fade(.234f,.644f,.41f*shell.r+.43f*ridge+.43f*grit.r+.31f*spot);
    L+=rake*(.38f+.62f*lower)*coolGlass*(.017f+.16f*ragged+.24f*sq(spot))*(.49f+.61f*vein);
    float oldEdge=fade(.244f,.517f,p.x)*fade(4.383f,3.961f,p.y)*fade(.273f,.516f,p.z);
    float3 shear=safeUnit(float3(.683f,-.714f,-.114f)+.19f*scratch);
    float catchLight=powr(sat(dot(shear,halfLocal)),29.f);
    float glaze=fade(.153f,.619f,.63f*ridge+.57f*spot+.317f*metallic);
    float facetLight=.067f+.26f*flake+.41f*glaze+.92f*sq(lightDust);
    float chipped=powr(sat(.51f*ridge+.471f*crystal.g+.64f*metallic+.319f*creases.x),4.f);
    L+=gold*axial*oldEdge*(.017f+.532f*catchLight)*facetLight*(.054f+5.12f*chipped+3.17f*dustField);
    // 從下方沿晶軸仰望時，相鄰晶面的蝕痕在稜線處改變方向。
    float facets=fade(.76f,.956f,b.z);
    float pane=fade(.23f,.41f,b.x)*fade(.68f,.56f,b.x);
    float smoky=pane*gauss((p.x-.301f)*6.67f)*gauss((p.y-1.487f)*3.417f);
    float frostVeil=1.f;
    if(axial>.019f){
        float2 sideUV=float2(.311f+1.09f*p.x-.542f*p.z,.916f-.313f*p.y+.149f*p.z);
        float3 stain=maps[24].sample(mirror,sideUV,level(max(0.f,m-1.763f))).rgb;
        float flecks=maps[26].sample(mirror,sideUV*float2(3.412f,4.518f),level(m+.113f)).r;
        // 破碎稜線上才有密集的霜花，大片解理面透出底下的裂隙。
        float chipped=fade(.067f,.342f,flecks*(.209f+.153f*ridge+.121f*spot)+.069f*vein+.117f*spot);
        float pods=fade(.049f,.326f,luma(stain)+.19f*creases.r);
        float pale=sq(.194f+chipped*.815f+.419f*spot);
        float edgeGlaze=fade(.029f,.0061f,near);
        float3 shell=sq(.39f+.616f*ridge+.62f*chipped)*mix(float3(.394f,.611f,.774f),gold,.319f*pods);
        float cold=fade(.431f,.821f,b.z)*fade(.049f,.16f,b.x)*fade(.471f,.26f,b.x);
        float power=fade(.019f,.261f,axial)*axial;
        float cap=fade(2.04f,3.41f,p.y);
        float faces=facets*(.71f+1.06f*cap)+.57f*cold;
        frostVeil=1.f-power*(smoky*(.387f+.21f*fade(.124f,.241f,stain.g))+.119f*facets);
        L*=frostVeil;
        L+=power*faces*shell*(.024f+.116f*pods+.93f*sq(pale)+.131f*edgeGlaze);
        L+=power*stain*stain*float3(.55f,.73f,.591f)*(.69f*facets+.149f*cold)*(.249f+.617f*chipped);
        L+=power*(.084f+.36f*faces+.27f*plate)*shell*sq(pale)*(.23f+.631f*ridge+.76f*edgeGlaze);
        float banding=gauss((p.y-2.964f)*1.38f)*pane;
        float3 layers=maps[24].sample(mirror,float2(1.44f*p.x+.26f,.419f*p.y-.014f*p.x),level(m-.073f)).rgb;
        L+=power*banding*(.131f+1.19f*sq(.14f+glimmer)+.819f*chipped)*layers;
        float3 faults=maps[15].sample(mirror,sideUV*float2(.88f,.573f)+.114f,level(max(0.f,m-1.183f))).rgb;
        float iron=fade(.21f,.76f,luma(faults)+.17f*pane);
        L+=power*oldEdge*faults*faults*float3(1.37f,.59f,.348f)*(.129f+.971f*chipped+.43f*oldEdge);
        L+=power*shell*(.039f+.497f*chipped)*iron*(.057f+1.319f*spot+.41f*edgeGlaze);
        L+=power*facets*float3(.794f,.653f,.494f)*(.023f+.261f*sq(chipped)+.038f*sq(iron))*(.24f+.61f*edgeGlaze);
        // 綠柱石中心的飽和色帶沿軸向延伸，止於氧化邊緣。這層礦皮只削弱
        // 後方散射，解理縫和稜角的高光仍能在其上移動。
        float cleavage=p.x+.059f*(p.y-1.41f)-.012f*stain.r;
        float border=fade(.069f,.119f,cleavage)*fade(.421f,.318f,cleavage);
        float core=power*border*gauss((p.y-1.63f)*1.93f)*fade(.514f,.783f,p.z);
        float dense=fade(.19f,.681f,.37f*glimmer+.41f*iron+.431f*stain.g);
        L*=1.f-core*float3(.782f,.472f,.489f)*(.72f+.28f*dense);
        frostVeil*=1.f-.204f*core;
        float lamella=gauss((cleavage-.103f)*41.1f)*gauss((p.y-1.741f)*1.24f);
        float plane=gauss((cleavage-.389f)*47.3f)*gauss((p.y-1.63f)*2.63f);
        float chips=fade(.029f,.37f,.71f*iron+.43f*chipped+.17f*glaze);
        L+=power*fade(.576f,.699f,p.z)*(lamella*float3(.37f,.783f,.614f)+plane*gold*catchLight)*
            (.011f+.136f*sq(chips)+.32f*chipped)*(.084f+.971f*sq(glaze));
        float veil=fade(.54f,.191f,b.x)*fade(.594f,.836f,b.z);
        L+=power*veil*float3(.016f,.077f,.063f)*(.28f+.781f*sq(iron)+.43f*pods);
    }
    // 晶根上下兩期的生長面錯位。鐵質礦皮下方只在解理破裂的
    // 位置漏光；逆光看去，薄片迎向天窗時才會顯出金色的邊。
    float3 mantle=1.f;
    if(angle>.029f){
        float2 planeUV=float2(.527f-.796f*p.x+.216f*p.z,.839f-.316f*p.y+.414f*p.x);
        float3 veil=maps[25].sample(mirror,planeUV,level(max(0.f,m-1.46f))).rgb;
        float joint=p.y+1.28f*p.x-.16f*p.z+.119f*veil.r+.064f*spot;
        float skew=p.x-.113f*(p.y-2.16f)+.031f*grit.g;
        float crack=fade(.096f,.482f,luma(veil)+.34f*spot+.19f*creases.r);
        float fringe=fade(.077f,.016f,near);
        float thick=angle*fade(.131f,.523f,p.z)*(1.f-.78f*fringe)*fade(3.84f,2.63f,p.y);
        float bed=fade(.21f,.84f,p.y)*fade(.74f,.247f,p.x)*fade(-.79f,-.439f,p.x);
        float shadow=fade(1.921f,2.018f,joint)*fade(2.956f,2.703f,joint);
        float iron=fade(-.41f,-.359f,skew)*fade(.14f,.067f,skew)*fade(2.326f,1.761f,p.y);
        float lens=thick*bed*sat(.219f+.482f*shadow+.54f*iron)*(.987f-.612f*crack);
        mantle=max(0.f,1.f-lens*float3(1.131f,.902f,.979f));
        L*=mantle;
        float thin=gauss((joint-1.982f)*20.7f)+.421f*gauss((joint-2.737f)*30.8f);
        float gleam=powr(sat(dot(safeUnit(float3(.632f,.34f,.691f)+.143f*scratch),halfLocal)),81.f);
        float3 shard=mix(float3(.34f,.739f,.672f),gold,sat(.34f+.33f*p.x+.463f*gleam));
        L+=shard*thick*bed*(.047f+.46f*thin+.094f*shadow)*(.081f+sq(crack)+.91f*spot+2.1f*glimmer);
        float bay=fade(.384f,.486f,p.x)*fade(.84f,.58f,p.x)*gauss((p.y-3.119f)*1.313f);
        L+=gold*angle*bay*fade(.09f,.381f,p.z)*(.193f+4.76f*glints+1.93f*gleam)*
             (.149f+2.74f*sq(crack)+.871f*fringe+.93f*sq(veinLine));
    }

    if(damage>.0f){
        float rock=fade(.14f,.79f,.67f*flake+.53f*frosted+.31f*grit.r+.51f*vein);
        float facing=sat(dot(n,sun));
        float fan=powr(sat(dot(R,key)),57.f)+.39f*powr(shine,127.f);
        float3 rind=mix(float3(.176f,.354f,.323f),float3(1.f,.843f,.623f),sat(.25f+1.21f*facing));
        float dense=damage*(.29f+.69f*rock);
        float grain=fade(.33f,.77f,.43f*ridge+.23f*flake+.49f*grit.g);
        // 裂口的粗糙小面各自反光。斷面不再帶著原先完整晶皮的大片鏡射。
        float3 fault=maps[1].sample(mirror,brokenUV*float2(.47f,1.71f),level(m+.17f)).rgb;
        float3 micro=safeUnit(n+globalVector(g,(fault-.5f)*float3(.61f,.87f,.42f)));
        float directSpec=powr(sat(dot(micro,safeUnit(sun-d))),391.f);
        float3 clay=mix(float3(.076f,.283f,.246f),float3(.746f,.831f,.79f),rock);
        float3 fresh=mix(clay,rind,.14f+.39f*grain);
        float light=daylight*(.29f+.71f*grain)*sq(facing);
        float recess=fade(.31f,.83f,grit.g+.23f*frosted+.43f*vein-.114f);
        float3 facets=fresh*dense*(.053f+.13f*light+.091f*glimmer+.036f*vein);
        float3 flash=gold*daylight*((.051f+.19f*rock+.83f*glimmer)*directSpec+(.046f+.192f*vein)*fan);
        float3 diffuse=L*(.14f+.37f*grain)/(1.f+(.57f+2.14f*recess)*luma(L));
        L=mix(L,diffuse+flash,damage)+facets;
        L+=damage*gold*erosion*(.13f+.42f*light)*grain*(.17f+rock+facing);
        mantle*=1.f-.16f*dense-.14f*recess*damage;
    }
    float skin=fade(.38f,.69f,b.x)*fade(.53f,.119f,abs(b.z));
    float glassWindow=fade(.641f,.212f,abs(p.x-.113f))*fade(.41f,.71f,p.z);
    float frostFactor=fade(.36f,.94f,spot+.53f*ridge+.37f*glimmer);
    L*=1.f-(.173f+.323f*glassWindow+.153f*skin)*(1.f-.81f*frostFactor);
    if(F>=.99999f)return {point,R,float3(0),L,R,F};
    // 帶有凹陷的斷面決定每次離開與全反射，晶內各波段沿路徑累積 Beer–Lambert 吸收。
    float3 ray=localVector(g,T);
    float3 carry=float3((1-F)*(1-.44f*etch)*(1-.39f*fragments*body)*(1-.457f*clear*(1-axial)*sat(band*3.1f+.29f)));
    carry*=mix(mantle*sat(frostVeil),float3(1.f),.21f+.251f*glassWindow);
    float3 ls=localVector(g,sun),lk=localVector(g,key);
    int previous=-1,interfaces=0,totalReflection=0;
    // 體素尺度和材質尺度各自取樣。低頻漫射保留環境色，高頻部分
    // 僅照亮真正被光束穿過的霧團、氣泡與新露出的裂面。
    float volumeLod=clamp(log2(max(.001f,cone)*float(volumeRate)/radius),.84f,3.63f);
    float opticalPath=0.f;
    for(int bounce=0;bounce<10;bounce++){
        float3 wall=0;
        float limit=exitBody(tree,sc,g,p,ray,wall);
        Sliver s={limit,-1,Y,Y,Y,0,0,0,0};
        if(radius>2.f&&interfaces<3&&totalReflection<3)s=firstSliver(p,ray,limit,previous);
        float len=s.t;
        float3 centre=p+.5f*len*ray;
        float zone=axial*gauss((start.x-.137f)*5.13f)*gauss((start.y-1.368f)*3.37f);
        float opacity=0;
        float3 feather=0;
        if(totalReflection<2){
            float3 absorb=growthZone(centre).extinction;
            feather=featherPlanes(p,ray,len,absorb,ls,lk,m+.61f*totalReflection,maps,opacity);
        }
        float3 middle=incidentFluence(coreField,centre,volumeLod+.66f);
        float3 soft=middle/(1.f+.57f*middle);
        L+=carry*feather*(1.f-.41f*rake*lower)*(.69f+.63f*soft);
        float3 transmittance=1.f,source=0;
        int cells=clamp(1+int(4.27f*len),1,totalReflection?4:8);
        float stride=len/float(cells);
        for(int j=0;j<cells;j++){
            float travel=(j+.5f)*stride;
            float3 q=p+travel*ray;
            Growth growth=growthZone(q);
            float2 v=float2(.537f+.39f*q.z-.71f*q.x,.93f-.31f*q.y+.127f*q.x);
            float3 cloud=maps[5].sample(mirror,v,level(m+.44f+.73f*travel)).rgb;
            float3 ice=maps[15].sample(mirror,float2(.522f+.46f*q.x,.89f-.28f*q.y+.28f*q.z),level(m+.46f)).rgb;
            float lit=fade(.047f,.43f,q.x+.17f*q.z);
            float teal=gauss((q.y-2.22f)*1.13f)*gauss((q.x+.29f)*1.97f);
            float vapor=fade(.183f,.666f,cloud.g+.23f*ice.g);
            float3 crystal=float3(.009f,.032f,.034f)+float3(.003f,.108f,.101f)*teal;
            float3 film=cloud*cloud*(.18f+.33f*lit)+ice*ice*(.077f+.17f*vapor);
            float3 chamber=crystal*(.35f+vapor+.54f*lit)+film*(.249f+.517f*teal);
            chamber+=float3(.002f,.241f,.211f)*teal*sq(vapor)*(.73f+.82f*axial);
            float angular=mix(1.06f,.25f,axial)*(.79f+.37f*vapor)*(1.f-.563f*zone);
            chamber*=angular*(.52f+.923f*growth.haze)*(1.f-.37f*growth.window);
            chamber+=float3(.187f,.17f,.086f)*sq(lit)*growth.haze*sq(vapor);
            float3 flux=incidentFluence(coreField,q,volumeLod);
            float3 incident=flux/(1.f+.219f*flux);
            float3 condensed=max(incident-.73f*soft,0.f);
            float milk=fade(.12f,.69f,.43f*vapor+.569f*growth.haze+.18f*growth.band);
            float dust=fade(.34f,.76f,.57f*ice.g+.319f*cloud.g+.31f*value3(q*47.f));
            float3 hue=mix(float3(.19f,.62f,.583f),float3(1.f,.86f,.63f),growth.haze);
            float3 scatter=incident*(.39f*crystal+.193f*film)+hue*condensed*(.091f+.41f*sq(dust));
            chamber*=.61f+.73f*soft;
            chamber+=scatter*(.027f+.46f*milk+.39f*sq(growth.band))*(.33f+.67f*vapor);
            float3 k=growth.extinction+opacity/max(.01f,len);
            float3 segment=exp(-k*stride);
            source+=transmittance*(1.f-segment)*chamber;
            transmittance*=segment;
        }
        L+=carry*source*(1.f-.416f*rake*lower);
        carry*=transmittance;
        opticalPath+=len;
        p+=len*ray;
        if(s.id>=0){
            auto next=crossSliver(tree,g,s,p,ray,1.f/eta,ls,fract(phase+.381966f*interfaces+.2741f*s.id));
            float direct=0.f;
            float3 inscatter=sliverLight(tree,sc,g,s,p,ray,ls,m+.38f*totalReflection,maps,phase,direct);
            float3 hitLight=incidentFluence(coreField,p,volumeLod);
            float3 flake=hitLight/(1.f+.283f*hitLight);
            float3 snow=mix(float3(.407f,.834f,.719f),GOLD,.513f);
            float cloud=fade(.27f,.76f,value3(p*83.7f)+.176f*value3(p*213.f));
            float opacity=s.fill*fade(.0f,.09f,s.edge)*(.09f+.83f*sq(cloud)+.67f*gauss((s.edge-.061f)*13.f));
            float3 fracture=next.light*direct+inscatter*(.64f+.48f*axial);
            L+=carry*(fracture*(.673f+.97f*flake)+(healing(s.id)?.046f:.197f)*snow*flake*opacity);
            carry*=next.loss;
            ray=next.dir;p=next.point;
            previous=s.id;interfaces++;
            continue;
        }
        previous=-1;
        float3 exitDir=refract(ray,-wall,1.f/eta);
        if(dot(exitDir,exitDir)>.01f){
            float transmit=1-fren(sat(dot(ray,wall)),1.f/eta);
            float3 outRay=safeUnit(globalVector(g,exitDir));
            float3 end=point+globalVector(g,p-start)*radius;
            carry*=1-.238f*axial;
            // 晶體內部細裂隙對穿透光的散射隨路徑增長，避免把遠處
            // 晶根的亮色完整投在近距離的刃面上。
            float diffusion=axial*(.21f*etch+.123f*ridge+.237f*fade(.41f,1.37f,opticalPath));
            float blur=diffusion*(.056f+.132f*fade(.041f,.51f,etch+.19f*ridge));
            if(blur>.00021f){
                float3 spread=rndSphere(uint(phase*131.f),131,fract(phase*38.177f));
                float3 tilted=safeUnit(outRay+spread*blur);
                if(dot(tilted,globalVector(g,wall))>.001f)outRay=tilted;
            }
            carry*=1.f-min(.519f,.76f*diffusion);
            L+=carry*transmit*(.034f*capture(end,outRay)+float3(.006f,.019f,.018f));
            return {end,outRay,carry*transmit,L,R,F*(1-.332f*axial)};
        }
        if(++totalReflection>=7)break;
        ray=reflect(ray,wall);
        if(axial>.01f){
            // 解理造成的微小斜率偏差同樣影響全反射，沿晶軸觀察時會累積成透光霧。
            float scatter=axial*(.011f+.059f*ridge+.087f*etch)*fade(.071f,.61f,len);
            float3 random=rndSphere((uint(phase*251.f)+uint(bounce)*39u)%251u,251,fract(phase*117.71f+.23f*bounce));
            float3 blurred=safeUnit(ray+random*scatter);
            if(dot(wall,blurred)<-.001f)ray=blurred;
            carry*=1.f-scatter*1.36f;
        }
        p-=wall*.000018f;
        if(peak(carry)<.009f)break;
    }
    return {point,R,float3(0),L,R,F};
}
