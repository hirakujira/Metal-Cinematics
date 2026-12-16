inline float3 localVector(device const Crystal& g,float3 v){
    return float3(dot(v,g.ex.xyz),dot(v,g.ey.xyz),dot(v,g.ez.xyz));
}
inline float3 globalVector(device const Crystal& g,float3 v){
    return g.ex.xyz*v.x+g.ey.xyz*v.y+g.ez.xyz*v.z;
}
inline float3 tintAt(device const Crystal& g){
    int k=int(g.ez.w);
    if(k==1)return float3(.42,.107,.655);
    if(k==2)return float3(.756,.90,.94);
    if(k==3)return float3(.94,.714,.42);
    if(k==4)return float3(.072,.65,.66);
    return float3(.31,.682,.773);
}
inline float3 polished(device const Crystal& g,float3 p,float3 n,int face,thread float& edge){
    float nearest=.09f;float3 second=n;
    for(int i=0;i<facetCount;i++){
        float4 plane=g.plane[i];
        float gap=plane.w-dot(plane.xyz,p);
        if(gap<nearest&&i!=face){nearest=gap;second=plane.xyz;}
    }
    edge=fade(.009f,.0f,nearest);
    return safeUnit(mix(n,second,edge*.347f));
}
// 取孔洞外側到邊緣的距離，面內的法向量反轉後指向空氣。
inline float fractureEdge(float3 p,int face,int2 span,thread float3& other){
    float closest=1.f;
    for(int j=0;j<span.y;j++){
        float maximum=-1.e4f;
        float3 normal=Y;
        int local=face-facetCount-5*j;
        for(int k=0;k<5;k++){
            if(k==local)continue;
            float4 h=breaks[span.x+j].wall[k];
            float m=rsqrt(dot(h.xyz,h.xyz));
            float d=(dot(h.xyz,p)-h.w)*m;
            if(d>maximum){maximum=d;normal=-h.xyz*m;}
        }
        if(abs(maximum)<closest){closest=abs(maximum);other=normal;}
    }
    return closest;
}
inline float exitPrism(device const Crystal &g,float3 p,float3 d,thread float3 &n){
    float t=1.e5f;
    for(int i=0;i<facetCount;i++){
        float4 cut=g.plane[i];
        float r=dot(cut.xyz,d);
        float h=(cut.w-dot(p,cut.xyz))/max(.0000001f,r);
        if(r>.000001f&&h>=-.000004f&&h<t){
            n=cut.xyz;t=max(.000001f,h);
        }
    }
    return min(t,18.f);
}
// 遮罩選定單一晶體。對非凸斷口的入射、全反射與出射都用真正的
// 破裂面做求交，距離換回晶根半徑，讓體積積分與小晶體共用尺度。
inline float hitBody(instance_acceleration_structure tree,Scene sc,device const Crystal& g,
                     float3 p,float3 d,uint mask,thread float3& n){
    float3 origin=g.base.xyz+g.base.w*globalVector(g,p);
    float3 dir=globalVector(g,d);
    intersector<triangle_data,instancing> test;
    test.assume_geometry_type(geometry_type::triangle);
    test.force_opacity(forced_opacity::opaque);
    auto info=test.intersect(ray(origin,dir,.000112f,164.f),tree,mask);
    if(info.type==intersection_type::none)return -1.f;
    uint k=sc.ix[3*(info.user_instance_id+info.primitive_id)];
    n=localVector(g,sc.v[k].n.xyz);
    return info.distance/g.base.w;
}
inline float exitBody(instance_acceleration_structure tree,Scene sc,device const Crystal& g,
                      float3 p,float3 d,thread float3& n){
    unsigned mask=fractureMask(int(g.ez.w),g.base.w,g.base.z);
    if(mask==1)return exitPrism(g,p,d,n);
    float len=hitBody(tree,sc,g,p,d,mask,n);
    if(len>0.f)return len;
    // 掠過尖角時光程可能小於世界座標的浮點誤差，退回入射點。
    n=d;return .00001f;
}
// 只有沒被岩盤攔截的光會落在水面上。沿途的碎晶逐面衰減光束，若
// 穿出崩口後又碰到同一主晶，回傳新入射點，讓下一段光路重新折射。
struct Flight {float amount,length;float3 normal;};
inline Flight freePath(instance_acceleration_structure tree,Scene sc,float3 pos,float3 dir,float limit,int hero){
    intersector<triangle_data,instancing> test;
    test.assume_geometry_type(geometry_type::triangle);
    test.force_opacity(forced_opacity::opaque);
    float amount=1.f;
    float start=.00043f;
    for(int i=0;i<10&&start<limit;i++){
        auto info=test.intersect(ray(pos,dir,start,limit),tree);
        if(info.type==intersection_type::none)return {amount,0,0};
        auto point=sc.v[sc.ix[3*(info.user_instance_id+info.primitive_id)]];
        int kind=int(point.p.w);
        if(kind<32)return {0,0,0};
        if(kind>=32){
            if(kind==hero)return {amount,info.distance,point.n.xyz};
            amount*=.82f;
        }
        start=info.distance+.00041f;
    }
    return {start>=limit?amount:0.f,0,0};
}
inline float3 capture(float3 p,float3 r){
    float3 light=regionKey(p);
    float a=sat(dot(light,r));
    float l=fade(23.f,38.f,p.z);
    float strip=gauss((r.x+.79f*r.y+.16f*r.z-.14f)*32.f)*fade(.03f,.81f,r.y);
    float3 window=mix(COOL,GOLD,l);
    float3 h=window*(2.1f*powr(a,10.f)+25*powr(a,95.f)+194*powr(a,4700.f));
    h+=strip*mix(float3(.72,.81,1.13),float3(2.82,2.38,1.79),l);
    h+=COOL*(.12f*sat(r.y)+2.02f*powr(sat(dot(r,float3(.885,.293,-.356))),37.f));
    return h;
}
// 晶體的生長紋沿晶軸分層，頂端依各自的錐面改變方向。
inline float3 bandsAt(device const Crystal& g,float3 p,float cone){
    float tip=fade(.52f,.22f,g.ey.w-p.y);
    float y=p.y+tip*.21f*length(p.xz)+g.ex.w*7.31f;
    float lamina=fbm(float2(y*6.32f,.26f*p.x+.1f*p.z));
    float broken=fbm(float2(11.6f*p.x+7.43f*p.z,y*21.31f));
    float field=47.3f*y+.138f*broken+lamina*1.23f;
    float strip=noise2(float2(.814f*p.z+.419f*p.x,field));
    float score=fract(field);
    float width=max(.026f,cone*29.f);
    float line=gauss((score-.5f)/width)*(.026f/width)*fade(.49f,.83f,strip+.26f*lamina);
    return float3(lamina,strip,line);
}
// 晶內裂片在局部座標中生長。大面積的白霧、晶面解理和微小晶簇分開著色。
// 裂面後的光會隨混濁程度衰減，避免多層透明晶體交疊時只剩亮線。
inline float3 inclusion(device const Crystal& g,float3 p,float3 d,float len,float3 light,float lod,texture2d<float> veilMap,thread float& density){
    float3 color=tintAt(g),sum=0;
    float seed=g.ex.w;
    bool large=g.base.w>.8f;
    int count=large?14:6;
    for(int j=0;j<count;j++){
        uint id=uint(seed*13701)+j*3181u;
        float a=rnd(id)*TAU;
        float3 n=safeUnit(float3(sin(a),.24f+rnd(id+1)*2.39f,cos(a)));
        float h=(float(j)+rnd(id+2))*(g.ey.w/float(count));
        float det=dot(d,n);
        if(abs(det)<.0001f)continue;
        float t=(h*n.y-dot(p,n))/det;
        if(t<0||t>len)continue;
        float3 point=p+t*d;
        float2 q=float2(point.x+.17f*point.y,point.z-.32f*point.y)+float2(seed*27+h,h*3.581f);
        q+=.082f*float2(noise2(q*4.45f),noise2(q*5.31f));
        float veil=fbm(2.67f*q);
        float slate=fbm(float2(q.x*12.3f,q.y*3.43f));
        float d1=noise2(q*34.37f),d2=noise2(q*123.49f);
        float disc=fade(.37f,.72f,.68f*veil+.25f*slate+.091f*d1);
        float contour=gauss(71.f*(veil+.026f*slate+.019f*d2-.61f));
        float mote=fade(.69f,.89f,d2)*fade(4.72f,1.18f,lod);
        float facing=powr(sat(dot(reflect(d,n),light)),16.f);
        float back=powr(sat(dot(d,light)),2.f);
        float3 interference=.79f+.21f*cos(float3(0,2.1,4.19)+14.3f*veil+4.f*d1+5.3f*det);
        float cloud=disc*(.012f+.03f*d1+.101f*contour+.22f*mote*sq(slate));
        float gleam=.26f+1.57f*facing+.85f*back+1.67f*powr(1-abs(det),3.f);
        // 交點固定在晶內的傾斜裂面上，表面轉向或相機位移都不會帶著裂紋走。
        float2 veinUV=float2(point.x+.21f*point.y,point.z-.39f*point.x+.36f*point.y);
        veinUV=veinUV*float2(.32f,.47f)+float2(rnd(id+29),rnd(id+9));
        float vein=veilMap.sample(mirror,veinUV,level(max(0.f,lod-1.44f))).r;
        cloud+=vein*(.021f+.76f*sq(d1)+.43f*mote)*(.56f+.33f*back+1.65f*facing);
        density+=vein*(.54f+.74f*d1);
        float3 hue=mix(color,WHITE,.39f+.26f*facing);
        sum+=exp(-.84f*t)*cloud*hue*gleam*interference;
        density+=disc*(.15f+.29f*d1+.18f*contour);
    }
    return sum;
}
// 倒生紫晶的晶尖色帶、岩隙紫晶的彩色解理，以及白晶裡的冰裂共用局部座標。
// 各切片有自己的法線和深度，讓主折射和全反射從不同位置看見同一片包裹體。
inline float3 splitQuartz(device const Crystal& g,float3 p,float3 rayDir,float len,float lod,
    float3 key,float3 portal,texture2d<float> slices,bool violet,bool blade,thread float& density){
    float3 sum=0;
    for(int j=0;j<5;j++){
        float3 n=j==0?float3(.084f,.057f,1.f):j==1?float3(-.61f,-.23f,1.f):
                 j==2?float3(.927f,.19f,-.13f):j==3?float3(.372f,-.41f,.63f):float3(.241f,.932f,-.25f);
        float h=j==0?.237f:j==1?-.35f:j==2?-.43f:j==3?-.083f:-.39f;
        if(blade){
            if(j==0){n=float3(.28f,-.056f,1.f);h=.521f;}
            if(j==1){n=float3(-.197f,.049f,1.f);h=.151f;}
            if(j==2){n=float3(1.f,-.146f,.19f);h=.512f;}
        }else if(!violet)n=float3(-n.z,n.y,n.x);
        else if(g.base.w>2.f)n=float3(n.z,n.y,-n.x);
        float3 center=Y*(g.ey.w*(blade?.474f:.91f));
        float denom=dot(n,rayDir);
        if(abs(denom)<.0004f)continue;
        float t=(h-dot(n,p-center))/denom;
        if(t<=0.f||t>=len)continue;
        float3 pt=p+t*rayDir;
        float3 q=pt-center;
        if(!violet)q=q.zyx*float3(1.f,1.f,-1.f);
        else if(g.base.w>2.f)q=q.zyx*float3(-1.f,1.f,1.f);
        float2 uv;
        if(j==0){
            uv=float2(.53f+.507f*q.x+.076f*q.y,.62f+.32f*q.y-.203f*q.x);
            if(blade)uv=float2(.53f+.665f*(q.x-.49f)-.484f*q.y,.50f+.63f*(q.x-.49f)+.71f*q.y);
        }else if(j==1)uv=float2(.61f-.331f*q.x-.49f*q.y,.53f-.42f*q.x+.27f*q.y);
        else if(j==2)uv=float2(.53f-.41f*q.z-.043f*q.y,.62f+.362f*q.y+.14f*q.z);
        else if(j==3)uv=float2(.387f+.506f*q.x-.14f*q.z,.46f-.571f*q.y-.21f*q.x);
        else uv=float2(.642f+.32f*q.x-.17f*q.z,.533f-.43f*q.z-.15f*q.x);
        if(j==2&&blade)uv=float2(.58f-.834f*(q.z-.083f)-.43f*(q.y+.21f),.258f+.83f*(q.y+.21f)-.64f*(q.z-.083f));
        if(g.base.w<.84f)uv+=float2(g.ex.w,.127f+g.ex.w*1.56f);
        float foot=lod-1.54f+.39f*log2(1.f/max(.09f,abs(denom)));
        float3 shard=slices.sample(mirror,uv,level(max(foot,0.f))).rgb;
        float3 nl=normalize(n);
        float diffuse=abs(dot(key,nl));
        float glint=sat(dot(reflect(rayDir,nl),blade?portal:key));
        float angle=abs(dot(rayDir,nl));
        float deep=exp(-t*.86f);
        float eta=fren(sat(angle),1.f/1.26f);
        float l=luma(shard);
        float intensity=fade(.11f,.86f,l);
        float3 hue=.505f+.495f*cos(float3(0.f,2.09f,4.18f)+28.f*l+19.f*angle+11.41f*shard.b);
        float3 a=max(shard-(violet?float3(.061f,.008f,.083f):float3(.021f,.014f,.018f)),0.f);
        float3 base=violet?a:mix(a,float3(luma(a)),.824f);
        float through=sat(dot(rayDir,portal));
        float3 coat=blade?float3(1.43f,.82f,.56f):float3(.74f,.83f,1.f);
        float3 electric=coat*.41f+1.89f*hue;
        float3 prism=base*base*(.81f+diffuse*.54f+.73f*glint);
        float3 fleck=electric*intensity*(.052f+1.78f*sq(intensity)+eta+.68f*powr(glint,18.f));
        float3 foil=prism+fleck*(blade?.746f:.41f);
        float gain=j==0?1.f:j==1?.43f:j==2?.51f:j==3?.21f:.24f;
        float s=fade(0.f,.045f,t)*fade(0.f,.039f,len-t)*deep;
        float tip=fade(.71f,.934f,pt.y/g.ey.w);
        float volume=blade?(.149f+.173f*through):violet?(.071f+.138f*tip):.049f;
        if(blade){
            volume*=mix(.21f,1.34f,fade(-.11f,.67f,q.x));
            if(j==2)volume*=1.81f;
            float side=fade(.37f,.78f,q.x-.2f*q.z);
            foil*=float3(1.03f,.91f,1.26f);
            foil+=.37f*side*hue*hue*fade(.38f,.69f,max(a.r,a.b));
        }
        sum+=s*gain*volume*foil;
        density+=gain*s*(.17f*l+.77f*intensity);
    }
    return sum;
}
// 跨越裂縫的晶板內有兩組薄片。局部色散出現在兩片交線，反射的
// 強度和位置由折射後的路徑決定，離開這個入射角後虹彩自然消退。
// 兩層斜穿紫晶的解理面。光線在外壁先折射，再依距離定位裂面與
// 包裹物，鏡頭擦過時兩組亮邊的視差與離焦範圍會不同。
inline float3 foldedMica(float3 p,float3 T,float len,float lod,texture2d<float> cracks,
                         texture2d<float> growth,texture2d<float> inclusions){
    float3 light=0;
    for(int i=0;i<2;i++){
        float3 n=i?float3(-.257f,.174f,1.f):float3(.154f,.231f,1.f);
        float axis=dot(T,n);
        if(abs(axis)<.029f)continue;
        float3 start=p-float3(0,2.77f,i?.183f:.511f);
        float s=-dot(start,n)/axis;
        if(s<0.f||s>len)continue;
        float2 uv=start.xy+T.xy*s;
        float u=uv.x,v=uv.y;
        float m=max(.0f,lod+.27f+log2(.51f+.43f/abs(axis)));
        float2 cut=float2(.483f+.861f*u-.783f*v,.71f+.46f*u+.576f*v)+float(i)*.317f;
        float3 seam=cracks.sample(mirror,cut,level(m)).rgb;
        float3 band=growth.sample(mirror,uv*float2(.591f,.774f)+float2(.331f,.64f)-.47f*float(i),level(m+.63f)).rgb;
        float dust=inclusions.sample(mirror,cut*float2(2.43f,2.173f)+.361f,level(m+.74f)).r;
        float quartz=fade(.139f,.721f,seam.r+.616f*band.g+.513f*dust);
        float teeth=powr(sat(.71f*seam.b+.43f*band.b+.51f*dust),5.731f);
        float facet=v+u*(i?-.417f:.641f)-(i?.143f:.421f)+.043f*seam.r+.027f*dust;
        float tick=gauss(facet*71.f)+.61f*gauss((facet+.034f-.017f*band.b)*119.f);
        float flip=fade(.086f,-.037f,facet+.057f*band.r)*fade(-.37f,-.23f,facet);
        float3 key=i?float3(-.293f,-.029f,-.953f):float3(-.362f,.163f,-.918f);
        float slope=powr(sat(dot(T,safeUnit(key))),36.f);
        float core=gauss((u+.173f)*2.611f)*gauss((v-.284f)*1.76f);
        float top=gauss((u-.294f)*2.61f)*gauss((v+.219f)*3.18f);
        float source=(.147f+1.13f*slope)*(.769f*core+.74f*top);
        float3 violet=float3(.677f,.173f,.94f),silica=float3(.864f,.63f,.849f);
        float3 trace=mix(violet,silica,.619f*quartz);
        float3 aura=trace*(.017f+.093f*quartz+.31f*teeth+.74f*sq(dust));
        float striation=(.21f+.69f*flip)*(.34f+1.91f*quartz+2.17f*dust);
        float3 inside=aura+seam*seam*float3(.741f,.536f,.871f)*striation;
        inside+=silica*tick*(.016f+.13f*quartz+.41f*teeth);
        float3 col=source*inside*(.23f+.86f*flip);
        if(!i){
            // 暖色光源在薄層上的反射比外壁更集中，光斑由光圈自然散開。
            float3 R=safeUnit(float3(-.611f,.137f,-.782f)+.037f*float3(seam.g,band.b,-dust));
            float flare=powr(sat(dot(R,T)),221.f);
            float flash=powr(sat(dot(R,T)),728.f);
            float ridge=gauss((u-.419f)*19.18f)*gauss((v-.191f)*27.6f);
            float contact=.041f+.47f*quartz+.261f*flip+.917f*teeth+1.7f*sq(dust);
            float3 gold=float3(1.22f,.768f,.477f);
            col+=gold*ridge*contact*(.031f+.842f*flare+.763f*flash);
            float left=gauss((u-.646f)*7.21f)*gauss((v-.317f)*4.68f);
            float rift=gauss((v-u*.73f+.069f+.026f*seam.y)*31.6f);
            float3 pearl=float3(1.018f,.481f,.771f);
            col+=left*pearl*(.014f+.163f*tick+.597f*rift*sq(quartz))*(.163f+.61f*flip+1.071f*quartz);
            col+=left*band*band*float3(.83f,.347f,.742f)*(.034f+.396f*quartz+.176f*tick);
        }
        light+=col*exp(-s*1.17f)*fade(0.f,.031f,s)*fade(0.f,.061f,len-s);
    }
    return light;
}
inline float3 faultGlints(float3 p,float3 T,float len,float lod,texture2d<float> amethyst,
    texture2d<float> zones,texture2d<float> flakes){
    float3 n=float3(1.f,-.071f,.105f);
    float den=dot(n,T);
    if(abs(den)<.01f)return 0;
    float step=(.343f-dot(n,p))/den;
    if(step<.0f||step>=len)return 0;
    float3 q=p+step*T;
    float u=q.z,v=q.y-2.752f;
    float width=log2(1.f+.34f/abs(den));
    float m=max(0.f,lod-1.03f+width);
    float2 xy=float2(.613f-1.41f*u-.37f*v,.476f+.77f*v-.12f*u);
    float3 chip=amethyst.sample(mirror,xy,level(m)).rgb;
    float3 mineral=zones.sample(mirror,float2(.42f-1.18f*u+.317f*v,.87f+.79f*v+.71f*u),level(m)).rgb;
    float3 foil=flakes.sample(mirror,xy*float2(2.71f,1.61f),level(m+.84f)).rgb;
    float glint=fade(.121f,.62f,mineral.r+.32f*chip.r+.21f*foil.g);
    float veil=gauss(1.631f*v)*gauss(u*2.14f);
    float step1=v+.83f*u-.047f;
    float step2=v-.68f*u+.096f;
    float band=gauss((step1+.019f*foil.x)*76.f)+.41f*gauss((step2+.027f*chip.g)*147.f);
    float face=fade(.0f,.012f,step1)*fade(-.15f,.0f,step2);
    float spec=powr(sat(dot(T,normalize(float3(-.817f,.236f,-.644f)))),26.f);
    float edge=gauss((u+.201f+.047f*v)*13.41f)*gauss((v-.41f)*2.36f);
    float arc=gauss((v-.195f)*101.f)*gauss((u-.498f)*45.2f);
    float base=gauss((v-.58f)*13.61f)*gauss((u-.267f)*30.79f);
    float3 rgb=.5f+.5f*cos(float3(.16f,2.281f,4.182f)+38.f*v+24.f*u+9.41f*chip.r+11.69f*T.z);
    float3 thin=mix(float3(1.22f,.716f,.386f),rgb,.57f);
    float spots=.079f+.63f*glint+.73f*sq(foil.r);
    float3 glints=thin*band*veil*spots*(.16f+.74f*spec);
    glints+=mix(GOLD,WHITE,.16f)*edge*spots*(.276f+5.23f*sq(chip.g));
    glints+=float3(1.12f,.79f,.57f)*(.21f+1.79f*glint)*arc+float3(.91f,.56f,1.04f)*base*sq(glint)*.891f;
    glints+=chip*chip*veil*face*float3(.72f,.399f,.884f)*(.33f+1.41f*spec);
    glints+=mineral*mineral*float3(.387f,.173f,.673f)*(.117f+.67f*face)*veil;
    // 與主裂面相交的生長層。生長線在裂縫終止，掠過薄層才會看見色散。
    float2 growthUV=float2(.376f-1.92f*u-.761f*v,.478f+.785f*u+1.74f*v);
    float3 lamella=zones.sample(mirror,growthUV,level(m+.37f)).rgb;
    float ridge=v-.31f*u+.119f-.041f*foil.r+.016f*lamella.g;
    float stop=u+.438f*v-.135f+.019f*chip.r;
    float sheet=fade(-.003f,.009f,-ridge)*fade(.03f,-.13f,v)*fade(.0f,.007f,stop+.279f);
    float fillet=gauss(7.41f*stop)*gauss((v+.075f)*4.41f);
    float line=gauss(123.f*ridge)*gauss(6.317f*stop);
    float sheen=powr(sat(dot(T,safeUnit(float3(-.784f,-.106f,-.619f)))),42.f);
    float split=gauss((u+.178f-.035f*chip.r)*12.4f)*gauss(6.59f*(v-.391f));
    float hue=fade(.21f,.73f,.49f*lamella.r+.71f*foil.g+.192f*chip.r);
    float3 glass=mix(float3(1.12f,.716f,.491f),rgb,.47f);
    glints+=sheet*lamella*lamella*(.148f+.61f*sheen)*(.386f+.68f*fillet);
    glints+=glass*(line+.19f*fillet*sq(hue))*(.043f+.88f*sheen)*(.054f+.536f*glint+1.36f*sq(hue));
    glints+=float3(1.41f,.786f,.458f)*split*(.096f+1.24f*sq(hue)+2.76f*sq(foil.r))*(.286f+1.18f*spec);
    return glints*exp(-.76f*step)*fade(.0f,.034f,step)*fade(.0f,.03f,len-step);
}
// 晶尖內有兩次生長停頓留下的色帶。兩層的傾角不同，折射和內反射
// 穿過結晶面時，白色霜裂、紫色晶芯和近表面的風化線會產生視差。
inline float3 zoningPlanes(const device Crystal& g,float3 p,float3 T,float len,float lod,
    texture2d<float> zones,texture2d<float> splinters,thread float& density){
    float3 light=0;
    float h=g.ey.w;
    for(int j=0;j<2;j++){
        float3 n=j==0?float3(1.f,-.082f,.17f):float3(.67f,.14f,-.24f);
        float d=dot(T,n);
        if(abs(d)<.0001f)continue;
        float s=((j==0?-.119f:.216f)+n.y*h-dot(n,p))/d;
        if(s<=0.f||s>=len)continue;
        float3 q=p+s*T;
        float side=abs(dot(T,safeUnit(n)));
        float m=max(0.f,lod-1.17f-log2(.137f+.863f*side));
        float2 uv=float2(.597f-.724f*q.z+.047f*q.x,
                          .86f+.314f*(q.y-h+.347f)+.061f*q.z);
        if(j==1)uv=float2(.241f-.42f*q.z+.114f*q.x,.183f+.249f*(q.y-h+2.31f)-.174f*q.z);
        float3 raw=zones.sample(mirror,uv,level(m)).rgb;
        float3 detail=splinters.sample(mirror,uv*1.89f+float2(.34f,-.19f),level(m+.61f)).rgb;
        float amount=fade(.0f,.064f,s)*fade(.0f,.053f,len-s);
        float3 path=exp(-s*float3(.41f,.89f,.357f));
        float achromatic=fade(.31f,.77f,luma(raw));
        float3 frost=raw*raw*mix(float3(.88f,.73f,1.03f),WHITE,achromatic);
        float level=gauss((q.y-h+.291f)*5.29f)*gauss((q.z-.086f)*3.1f);
        float column=fade(-.61f,.23f,q.z)*fade(.98f,.78f,q.y/h);
        float silver=powr(sat((raw.r+detail.b*.17f)*1.12f),4.1f);
        float flash=powr(sat(dot(reflect(T,safeUnit(n)),safeUnit(float3(.56f,.16f,.376f)))),12.f);
        float gain=j==0?(.058f+.952f*level+.346f*column):(.087f+.16f*column);
        float3 vein=float3(.913f,.746f,1.19f)*silver;
        light+=amount*path*gain*(.537f*frost+(.63f+flash*2.69f+.83f*level)*vein);
        density+=amount*(.36f*achromatic+.18f*silver);
    }
    return light;
}
// 風化皮層覆住晶根，透明的斷口仍能看見濕岩反射，局部掠射光才會露出薄膜色。
inline float3 quartzSkin(device const Crystal& g,float3 p,float3 point,float3 n,float3 d,float3 light,
    float along,float edge,float lod,float grain,float nick,float glint,float patina,RockMaps maps,bool violet,bool blade){
    float2 st=violet?float2(p.x-.47f*p.z,p.y):float2(p.z+.16f*p.x,p.y);
    if(violet&&g.base.w>2.f)st.x=-p.z-.146f*p.x;
    float2 uv=float2(st.x*.431f+.072f*st.y,.59f-st.y*.297f)+g.ex.w;
    float2 crackUV=float2(st.x*.27f+.18f*st.y,.06f+st.y*.27f-.17f*st.x);
    float m=max(0.f,lod-1.39f);
    float3 stone=maps[8].sample(mirror,uv,level(m)).rgb;
    float3 rindMap=maps[17].sample(mirror,crackUV,level(m)).rgb;
    float3 crack=maps[16].sample(mirror,crackUV,level(m)).rgb;
    float3 film=maps[15].sample(mirror,uv,level(m)).rgb;
    float3 raw=maps[4].sample(mirror,crackUV*1.59f+g.ex.w,level(m+.21f)).rgb;
    float3 zone=violet?mix(raw,crack,.66f):mix(film,float3(luma(film)),.79f);
    float face=abs(dot(d,n));
    float glossiness=powr(sat(1.f-face),2.36f);
    float3 cool=float3(.736f,.874f,1.f),gold=float3(1.f,.653f,.364f);
    float3 window=safeUnit(float3(7.19f,2.41f,31.82f)-point);
    float3 away=reflect(d,n);
    float3 soft=safeUnit(float3(-4.13f,11.89f,21.08f)-point);
    float sky=sat(dot(soft,n));
    float side=sat(dot(light,n));
    float fill=fade(.87f,.13f,along);
    float clear=fade(.71f,.93f,along);
    float fissure=gauss((point.z-22.1f)*.51f);
    float inlay=fade(.29f,.71f,luma(stone)+.17f*(nick-.31f));
    float fadeEdge=fade(.32f,.68f,grain+.39f*luma(zone));
    float chip=powr(sat(luma(stone)*1.39f+.13f*nick),4.9f);
    float wear=sat(.24f*patina+inlay*(.21f+.54f*fill)+film.r*.23f);
    float rind=fill*.67f+(violet&&!blade?.19f:.08f);
    float3 base=mix(stone*stone,zone*zone,.234f);
    float3 deposit=base*wear*rind*(.22f+side+.48f*sky);
    float3 interior=zone*zone*(.048f+.093f*fadeEdge+.061f*nick);
    float3 specular=cool*(gloss(n,light,-d,.196f+.21f*wear)*.248f+gloss(n,soft,-d,.25f+.18f*wear)*.129f);
    specular+=gold*gloss(n,window,-d,.147f+.244f*wear)*(.034f+.82f*fissure);
    float halo=powr(sat(dot(away,light)),17.f);
    float width=fade(.192f,.731f,luma(film)+.24f*nick);
    float3 silver=mix(cool,gold,fissure*.763f)*(.26f+.81f*halo+.28f*glossiness);
    float glitter=powr(sat(.76f*luma(stone)+.71f*film.r+.17f*nick),5.3f);
    float band=fade(.46f,.82f,.32f*grain+.27f*nick+.44f*luma(stone)+.071f*glint);
    float mask=(.49f*edge+.77f*wear+.43f*clear+.41f*width+.39f*halo);
    float3 spark=silver*((.02f+.78f*glint+chip*.47f+.33f*band)*edge+glitter*mask*2.06f);
    float3 envelope=cool*(.61f*side+.34f*sky+.371f*glossiness)*(.14f+.74f*fill+.44f*width);
    float coat=(.031f+.32f*chip+.57f*band+.15f*nick+.092f*wear);
    float3 hue=mix(float3(.974f,.847f,.767f),cool,.36f+.52f*grain);
    float3 tint=violet?mix(hue,float3(.731f,.39f,.847f),clear*.61f):hue;
    float3 outLight=(interior+deposit*tint+spark+envelope*coat+specular*(.037f+chip+band))*(blade?.38f:.6f);
    if(blade){
        float beam=gauss((p.z-.12f)*4.48f)*fade(.63f,.78f,p.x);
        float film=fade(.29f,.63f,luma(crack)+.29f*nick)*(.37f+.64f*edge);
        float3 rainbow=.52f+.48f*cos(float3(0.f,2.09f,4.18f)+17.2f*rindMap.b+20.9f*face+4.57f*nick);
        float flecks=fade(.27f,.77f,crack.b+.15f*nick)*(.29f+.74f*rindMap.g+.84f*glint);
        float3 flare=mix(float3(1.f,.673f,.553f),rainbow,.32f);
        float strata=gauss((p.y+.41f*p.z-2.83f)*6.1f);
        float fault=fade(.463f,.717f,crack.b+.086f*nick);
        outLight+=beam*flare*(.072f*film+.43f*sq(flecks)+.154f*chip)*(.047f+.39f*strata+.63f*fault);
        outLight+=(.14f+1.32f*beam)*crack*crack*float3(.68f,.54f,.72f)*(.16f+.34f*film);
        float lens=gauss((p.y-3.049f)*5.61f)*gauss((p.z-.148f)*14.3f);
        float vein=gauss((p.y-.471f*p.z-2.657f)*37.41f)*gauss((p.z-.129f)*6.21f);
        float dots=fade(.38f,.69f,crack.g*.66f+rindMap.r*.46f+nick*.26f);
        float3 thin=mix(float3(1.27f,.746f,.442f),rainbow,.419f);
        outLight+=thin*(.576f*lens+.61f*vein)*(.053f+1.91f*sq(dots)+.171f*film);
        outLight+=float3(.413f,.043f,.66f)*(.436f*beam+.047f)*sq(flecks);
        outLight*=(.61f+.32f*beam)*(.69f+.31f*fade(2.59f,2.819f,p.y));
    }
    if(violet&&g.base.w>2.f){
        float tip=fade(.68f,.89f,along+.151f*(grain-.44f));
        float3 key=safeUnit(float3(1.42f,17.13f,21.3f)-point);
        float skyRim=fade(-.23f,.51f,dot(n,key));
        float quartz=fade(.36f,.73f,luma(stone)*.41f+grain*.54f+raw.r*.43f);
        float white=powr(sat(luma(stone)*1.24f+film.r*.63f),3.9f);
        float sediment=.16f+.43f*quartz+white+.16f*patina;
        float mica=fade(.17f,.69f,raw.b+.37f*film.r);
        float cut=powr(sat(dot(away,key)),23.f);
        float3 vein=mix(float3(.81f,.78f,.76f),float3(.72f,.76f,1.f),mica);
        float gleam=(.11f+1.63f*chip+white*.86f)*(skyRim*.48f+cut+.21f*glossiness);
        float polish=(.19f+.72f*sediment+.67f*mica)*(.27f+.63f*skyRim+.03f*nick);
        float ash=fade(-.63f,.594f,p.z)*(.52f+.48f*grain);
        outLight+=vein*gleam*(.69f+.61f*edge+.23f*white)*(.139f+.26f*(1-tip));
        outLight+=mix(float3(.62f,.54f,.43f),vein,quartz)*polish*(.122f+.211f*ash)*(1-tip);
        float3 weathered=maps[17].sample(mirror,float2(.38f-.36f*p.z-.041f*p.y,.39f+.32f*(p.y-4.1f)),level(m)).rgb;
        outLight+=float3(.62f,.49f,.42f)*ash*powr(sat(luma(stone)*1.6f),4.f)*.26f;
        float basal=fade(.89f,.58f,along+.111f*(grain-.47f));
        outLight+=weathered*weathered*(.048f+.52f*basal)*(.34f+.77f*ash+.63f*skyRim);
        float2 uv=float2(.483f-.72f*p.z+.013f*p.y,.36f*(p.y-3.39f)-.031f*p.z);
        float3 zones=maps[22].sample(mirror,uv,level(max(0.f,lod-1.46f))).rgb;
        float coat=fade(.166f,.72f,p.x)*fade(.935f,.718f,along+.033f*grain);
        float silver=fade(.37f,.69f,luma(zones)+.037f*nick);
        float highlight=fade(-.13f,-.66f,p.z)*fade(.92f,.71f,along);
        outLight*=float3(.71f,.69f,.79f)*(.58f+.31f*tip+.37f*ash);
        outLight+=zones*zones*(.23f+.86f*silver)*coat;
        outLight+=cool*highlight*sq(silver)*(.091f+.61f*white+1.18f*edge);
        float chalk=fade(.031f,.478f,p.z+.214f*patina)*fade(.91f,.54f,along);
        float ashStone=fade(.24f,.58f,luma(stone)+.135f*grain);
        outLight+=chalk*(.61f*ashStone+.191f)*stone*stone*float3(.94f,.76f,.58f);
        float tine=gauss((along-.961f)*29.6f)*gauss((p.z-.356f)*5.76f);
        outLight+=tine*powr(sat(luma(zones)*1.18f+film.g*.56f),3.f)*float3(.509f,.282f,.79f);
        // 缺口和色帶的位置隨整根紫晶的長度變動。
        float axial=6.16f*along;
        float apexZ=p.z-.407f*fade(.69f,.991f,along);
        float seam=gauss((axial-5.737f)*5.47f)*gauss((apexZ+.024f)*4.81f);
        float3 core=maps[16].sample(mirror,float2(.478f-.95f*p.z+.32f*(axial-5.17f),
                                                .435f+.68f*(axial-5.17f)+.31f*p.z),level(m)).rgb;
        float clarity=fade(.244f,.93f,core.b+.314f*grain);
        float frost=powr(sat(.92f*core.g+.541f*film.r+.173f*glint),3.79f);
        float rim=gauss((axial-5.943f-.283f*apexZ)*21.38f)*gauss((apexZ-.042f)*5.f);
        outLight*=.83f+.18f*ash;
        outLight+=(seam+.43f*rim)*float3(.656f,.251f,1.09f)*(.109f+.517f*sq(clarity)+.686f*frost);
        outLight+=float3(.87f,.76f,1.03f)*(.521f*rim+seam*(.22f+.69f*edge))*(.063f+2.19f*frost);
        outLight+=core*core*(.093f+.73f*frost)*fade(.702f,.92f,along);
    }
    if(violet&&g.base.w<1.f){
        float streak=fade(.24f,.69f,.34f*patina+.46f*luma(film)+.41f*luma(stone)+.31f*grain);
        float high=gauss((point.x+5.28f)*.45f)*gauss((point.y-3.21f)*.29f);
        float pane=fade(-.62f,.79f,n.x);
        outLight+=float3(.667f,.618f,.998f)*(.37f+.64f*nick+.79f*inlay)*high*(.33f+.68f*sky)*
            (.044f+.416f*streak+.146f*pane);
        float3 frost=maps[22].sample(mirror,float2(.638f+.411f*p.z-.21f*p.x,.043f+.87f*along),level(m-.34f)).rgb;
        float stripe=gauss((p.x+.31f*p.z-.62f)*4.63f);
        float glimmer=fade(.18f,.61f,frost.r+.34f*chip);
        float dust=fade(.32f,.61f,luma(stone)+.22f*frost.b);
        float crystal=gauss((point.y-3.571f)*.71f)*gauss((point.x+4.47f)*.81f);
        outLight+=float3(.413f,.303f,.914f)*(.036f+.62f*glimmer+.079f*stripe)*crystal*(.22f+.63f*stripe);
        outLight+=frost*frost*float3(.71f,.756f,.868f)*(.14f+.81f*chip+.21f*dust+.69f*edge);
        outLight*=.51f+.29f*crystal+.161f*glimmer;
    }
    if(!violet){
        float silver=fade(.16f,.68f,luma(film)+.28f*grain);
        float root=fade(.91f,.47f,along);
        float contrast=fade(.37f,.82f,grain*.52f+film.g*.21f+nick*.42f);
        float soft=sat(dot(n,light));
        float sheen=powr(sat(dot(away,light)),5.6f);
        float edgeLight=sat(dot(n,normalize(float3(-.65f,.72f,.24f))));
        if(g.base.z>20.6f){
            outLight*=float3(.23f,.22f,.16f);
            float3 rough=maps[17].sample(mirror,float2(.71f+.51f*p.z,.47f-.37f*(p.y-2.81f)+.32f*p.x),level(m)).rgb;
            float3 oxide=maps[8].sample(mirror,float2(.73f+.62f*p.z,.14f+.91f*p.x),level(m)).rgb;
            float glancing=fade(.73f,.91f,along);
            float warm=fade(.21f,.71f,oxide.r+.19f*grain);
            float3 strata=rough*rough*(.39f+.99f*edge+.73f*warm);
            float3 heat=safeUnit(float3(6.51f,3.14f,28.45f)-point);
            float mottle=fade(.14f,.66f,rough.r+.17f*oxide.g);
            float sparkle=gloss(n,heat,-d,.163f+.176f*wear);
            float light=powr(sat(dot(heat,n)),3.f);
            float flash=(.13f+.64f*mottle)*(1.2f*sparkle+.27f*light);
            outLight+=mix(GOLD,cool,.42f)*(.36f+.57f*glancing)*(.51f*strata+flash+.29f*oxide*oxide*warm);
            outLight+=rough*rough*(.113f+.091f*inlay+.69f*edge)*float3(.79f,.69f,.64f);
            outLight+=float3(.84f,.69f,.53f)*(.014f+.103f*chip+.054f*silver)*(.12f+.69f*contrast+.56f*soft);
        }else{
            outLight+=float3(.54f,.79f,.92f)*(.047f+.146f*edgeLight+.43f*sheen)*(.061f+.23f*contrast+.39f*silver);
            outLight+=float3(.019f,.067f,.089f)*root*(.16f+.74f*silver);
            float3 cloudy=maps[17].sample(mirror,float2(.358f+.48f*p.z,.58f-.234f*(p.y-6.14f)+.14f*p.x),level(m)).rgb;
            float heat=fade(.38f,.92f,along);
            outLight+=cloudy*cloudy*float3(.81f,.92f,1.06f)*(.061f+.54f*heat+.79f*edge);
            float flow=fade(.21f,.78f,luma(cloudy)+.21f*grain+.26f*face);
            outLight+=heat*(.22f+.69f*silver)*COOL*(.04f+.24f*edgeLight+.076f*edge)*(.14f+.89f*flow);
            outLight+=float3(.77f,.81f,.91f)*powr(sat(luma(cloudy)*1.21f+chip*.31f),4.f)*(.33f+.8f*edgeLight);
            float3 bands=maps[21].sample(mirror,uv*.876f+.123f,level(m)).rgb;
            float3 vein=mix(cloudy*cloudy,rindMap*rindMap,.26f);
            float cracks=fade(.3f,.61f,.53f*bands.r+.52f*rindMap.g+.093f*nick);
            float wick=gauss((along-.831f)*11.41f);
            outLight*=.51f;
            outLight+=float3(.77f,.818f,.866f)*vein*(.23f+1.61f*cracks+.611f*wick);
            outLight+=cool*sq(cracks)*(.131f*wick+.037f*heat+.21f*edge);
        }
    }
    return outLight;
}
struct PrismPath { float3 exit,dir,T,light,reflectDir;float R; };
// 解理片的薄膜由折射光線在晶體局部空間求交。金色和虹彩集中在部分
// 已癒合的薄層，清澈的部位仍須透過背面看到池底礫石與焦散。
inline PrismPath beryl(device const Crystal& g,float3 point,float3 d,float3 norm,int face,float eta,float cone,
                      RockMaps maps){
    float3 p=localVector(g,point-g.base.xyz)/g.base.w,start=p;
    float h=g.ey.w,r=g.base.w;
    float t=p.y/h;
    float m=log2(max(1.f,cone*193.f/r));
    float edge=0;
    float3 b=polished(g,p,localVector(g,norm),face,edge);
    edge=sq(edge)*sq(edge);
    float2 uv=float2(.164f*p.y+.053f*p.z,.686f-.198f*p.z+.103f*p.x)+g.ex.w;
    float3 inclusions=maps[17].sample(mirror,uv,level(m+.32f)).rgb;
    float3 oxide=maps[8].sample(mirror,uv*1.68f,level(m+1.f)).rgb;
    float2 micro=maps[1].sample(mirror,uv*2.79f,level(m+.73f)).xy-.5f;
    float dust=maps[6].sample(mirror,uv*.93f+.58f,level(m)).r;
    float scale=noise2(uv*13.46f)+.48f*noise2(uv*49.1f);
    float ragged=fade(.49f,1.13f,scale);
    float side=fade(.36f,.76f,abs(p.z-.16f)-.19f*p.x);
    float seam=fade(.21f,.031f,min(abs(t-.168f),abs(t-.785f))*3.f+.094f*scale);
    float base=fade(.21f,.022f,t+.096f*(scale-.68f));
    float shell=fade(.717f,1.04f,t-.073f*scale);
    float iron=fade(.46f,.78f,oxide.x+.21f*scale);
    float chalk=sat(.26f*side+.59f*seam+.79f*base+.58f*shell+.19f*edge);
    float erosion=chalk*(.27f+.73f*ragged);
    float3 n=oriented(globalVector(g,safeUnit(b+float3(micro.x,micro.y,-micro.x)*(.012f+.16f*erosion+.074f*edge))),d);
    if(g.base.z<.42f){
        // 粗糙晶面上的細蝕孔會中斷稜線。依岩面尺度過濾，在遠處不會留下單像素亮線。
        float2 fractureUV=float2(.41f*p.y+.21f*p.x,.371f*p.z-.054f*p.y);
        float grain=fbm(12.74f*fractureUV+.37f*scale);
        float gate=fade(.37f,.77f,.71f*grain+.17f*ragged+.311f*dust);
        float chip=edge*(.267f+.733f*gate);
        float wear=(.23f+.79f*ragged)*(.41f+.53f*dust);
        float texture=maps[26].sample(mirror,fractureUV+.19f,level(m+.47f)).r;
        float layer=fade(.174f,.71f,.719f*texture+.297f*grain);
        float2 f=maps[1].sample(mirror,fractureUV*1.871f,level(m+.61f)).xy-.5f;
        float damage=r>.0257f?.023f:.144f;
        float3 localN=b+float3(f.x,f.y,-f.x)*(.012f+damage*wear+.16f*layer+chip*.277f);
        n=oriented(globalVector(g,safeUnit(localN)),d);
        edge*=.063f+.591f*gate+.21f*layer;
    }
    float3 R=reflect(d,n),T=refract(d,n,eta);
    float F=fren(sat(dot(-d,n)),eta);
    float3 lamp=point.z<.6f?safeUnit(float3(.071f,.17f,-.047f)-point):
                              safeUnit(float3(-.162f,.21f,1.096f)-point);
    float glint=sat(dot(lamp,R));
    float gloss=powr(glint,28.f);
    float ice=sat(dot(n,lamp));
    float3 sky=COOL*(.012f+.11f*sat(R.y))+GOLD*(1.46f*gloss+38.f*powr(glint,917.f));
    float3 wet=F*(sky+capture(point,R)*.084f);
    float wetness=fade(.006f,-.031f,point.y);
    float3 faceColor=mix(float3(.74f,.864f,.832f),GOLD,iron);
    float broken=fade(.175f,.61f,luma(inclusions)+.48f*dust);
    float etch=powr(sat(1.16f*ragged+.13f*dust),9.f);
    float glisten=sq(fade(.044f,.31f,dust))*(.23f+.77f*etch);
    float silver=edge*(.013f+.62f*glisten)*(.27f+ice*ice+.86f*gloss);
    float facets=sat(dot(b,float3(-.23f,.09f,.91f)));
    float3 patina=faceColor*(.012f*broken+.114f*sq(broken)*ragged+.096f*dust)+float3(.48f,.28f,.11f)*oxide*iron*.39f;
    float3 L=wet+patina*(.036f+.771f*erosion+.157f*facets)+silver*mix(WHITE,GOLD,ragged);
    L+=float3(.037f,.084f,.081f)*(.027f+.207f*facets+.041f*broken)*(.22f+.78f*ragged);
    L+=GOLD*(.023f+.41f*edge)*facets*glisten+WHITE*(.102f+.32f*edge)*seam*broken;
    float lamina=fade(.019f,.36f,t)*fade(.829f,.568f,t);
    float place=.542f+.064f*noise2(uv*2.61f)-.043f*p.y/h;
    float band=gauss((p.z-place)*12.1f);
    float gap=gauss((p.z-place+.051f)*28.1f);
    float3 flash=.5f+.5f*cos(float3(.73f,3.2f,5.34f)+25.3f*(p.z+.041f*p.y)+4.31f*F+.74f*broken);
    L+=lamina*(.033f*band+.096f*gap)*flash*flash*(.22f+.72f*ragged)*(1+.52f*gloss);
    if(g.base.z>.93f){
        // 晶緣兩層厚度漸變的雲母，干涉色沿生長帶分開。
        float thickness=p.z-.027f*p.y+.056f*noise2(uv*3.76f)+.013f*dust;
        float3 film=.5f+.5f*cos(float3(.34f,2.41f,4.5f)+24.41f*thickness+5.74f*F+.29f*scale);
        float rim=gauss((thickness-.459f)*9.47f)*gauss((t-.473f)*7.38f);
        float patch=fade(.18f,.78f,.35f*broken+.72f*ragged+.314f*dust);
        L+=rim*(.061f+.42f*patch)*film*film;
    }
    float vein=fade(.54f,.94f,facets+.19f*noise2(70.42f*uv));
    L+=GOLD*vein*(.022f+.79f*sq(dust)+.156f*edge)*(.15f+.85f*ragged);
    if(F>=.99999f)return {point,R,float3(0),L,R,F};
    float3 A=float3((1-F)*(1-.49f*erosion));
    if(g.base.z<.42f){
        // 接縫裡的褐鐵礦吸光，背後的薄解理層則保留沿視角滑動的虹彩。
        float2 st=float2(p.y*.212f+.17f*p.x,.561f+.32f*p.z-.117f*p.x);
        float3 crust=maps[21].sample(mirror,st+.25f,level(max(0.f,m-.74f))).rgb;
        float3 skin=maps[26].sample(mirror,st*.763f,level(max(0.f,m-.29f))).rrr;
        float3 splinter=maps[25].sample(mirror,st.yx*.947f+.311f,level(max(0.f,m-.16f))).rgb;
        float joint=gauss((point.x-.163f-.216f*(point.y-.041f)+.0041f*(scale-.63f))*127.f);
        float rim=fade(.27f,.74f,crust.r+.137f*scale+.21f*dust);
        float stains=fade(.047f,.216f,crust.r-crust.b+.143f*dust+.147f*iron);
        float sediment=fade(.027f,.0003f,point.y)*fade(.013f,.141f,point.x+.036f);
        float cinder=sat(joint*(.46f+.91f*stains)+sediment*sq(iron)*.6f);
        float milk=fade(.0269f,.0239f,r);
        float3 chalk=(.021f+.296f*sq(ice)+.316f*sq(rim)+.161f*gloss)*crust*crust;
        float3 marble=chalk*float3(.76f,.972f,1.14f)+.123f*skin*skin*rim;
        float3 rust=float3(.451f,.204f,.061f)*(.053f+.471f*crust*crust)*(.41f+.68f*ice);
        L*=1-.361f*milk;
        L+=milk*marble*(.28f+.71f*etch+.44f*dust+.38f*gloss);
        L=mix(L,rust,cinder*(.29f+.7f*stains));
        float dispersion=.116f*p.y+.461f*p.z-.231f*p.x+1.39f*dot(T,n);
        float3 tint=.57f+.46f*cos(float3(.69f,2.71f,4.84f)+dispersion*14.6f+2.43f*dust);
        float prism=gauss((p.z-.553f+.049f*p.y-.043f*scale)*19.6f);
        float lens=gauss((p.y-1.923f)*1.34f);
        float3 frost=float3(.61f,.824f,.981f);
        float breakup=sat(.081f+.74f*scale+.39f*rim+.763f*peak(splinter));
        float speck=fade(.138f,.487f,luma(splinter)+.31f*ragged+.31f*dust);
        L+=tint*tint*lens*prism*(.036f+.174f*sq(breakup))*(.12f+.87f*speck+.26f*sq(ice));
        float cut=gauss((p.x+.436f-.057f*p.z)*17.3f);
        float blade=fade(.27f,.76f,p.z)*fade(.89f,.578f,p.z);
        L+=GOLD*(.08f+.44f*ice+.23f*ragged)*sq(blade)*(.051f+.41f*cut+.583f*edge)*(.281f+.73f*speck);
        L+=frost*(.17f+.243f*sq(ice)+.29f*ragged)*splinter*splinter*(.31f+.66f*rim);
        L+=GOLD*gloss*(.34f+.461f*ragged+.33f*rim)*(.07f+.91f*edge);
        if(r>.0257f){
            // 沿板晶解理面保留一區深色、少包裹體的晶芯。極薄的斷階和稜角反射
            // 頂上的窄縫，亮紋隨光線在晶體內的交點移動。
            float shoulder=t+.041f*p.z+.017f*p.x;
            float dark=fade(.609f,.616f,shoulder)*fade(.91f,.88f,shoulder);
            float grain=fade(.112f,.329f,luma(splinter)+.13f*dust);
            float rimArea=fade(.513f,.707f,p.z-.084f*p.x);
            float2 vein=float2(t+.053f*p.z,.61f-.363f*p.z-.274f*t);
            float3 feather=maps[25].sample(mirror,vein*1.36f+.066f,level(m)).rgb;
            float fissure=fade(.064f,.38f,luma(feather));
            float breakline=gauss((shoulder-.633f)*402.f)+.43f*gauss((shoulder-.683f)*813.f);
            float3 gild=GOLD*(.53f*rimArea+.37f)*(.19f+.68f*dust+.62f*iron);
            float3 sun=safeUnit(float3(-.124f,.142f,-.303f)-point);
            float silk=powr(sat(dot(R,sun)),241.f);
            float streak=gauss((R.y-.066f+.23f*R.x)*63.f);
            float scratch=fissure*(.059f+.46f*rimArea+.09f*grain)+.133f*ragged*etch;
            float line=sat(.19f*edge*(.11f+.91f*dust)+scratch*.97f+breakline*.287f);
            L*=mix(.56f,.063f,dark);
            L+=.33f*wet+.058f*float3(.083f,.178f,.146f)*dark;
            L+=line*(gild*(.87f+.17f*rimArea+3.14f*sq(grain))+.23f*COOL*breakline);
            L+=mix(float3(.82f,.961f,.994f),GOLD,rimArea)*(silk*3.29f+.67f*streak)*(.013f+line);
            float3 stratum=float3(.016f,.436f,.524f)*gauss((p.z-.049f+.067f*p.y)*3.46f);
            float beam=gauss((p.y-1.76f)*1.117f);
            float arc=gauss((p.z+.043f*p.y-.32f-.017f*dust-.029f*speck)*53.16f);
            float3 flare=mix(float3(.937f,.521f,.796f),GOLD,ragged)*arc;
            L+=beam*(stratum*(.071f+.47f*sq(grain)+.21f*speck)+flare*(.023f+.47f*sq(grain)+.31f*sq(dust)));
            L=mix(L,L*float3(.293f,.41f,.369f)+.032f*float3(.131f,.23f,.191f),dark*.919f);
            float seam=gauss((shoulder-.61f)*379.f)+.38f*gauss((shoulder-.629f)*838.f);
            float ratio=sat(.18f+.63f*ragged+.24f*dust+.28f*fissure);
            float top=fade(.46f,.16f,abs(p.z-.59f+.071f*p.y));
            float dihedral=dot(R,safeUnit(float3(.146f,.087f,-.301f)-point));
            float streakZ=p.z+.077f*p.y-.541f+.061f*(dihedral-.5f);
            float pink=gauss((streakZ-.041f+.023f*grain)*46.f)*gauss((t-.47f)*19.67f);
            float blade=gauss((streakZ+.081f-.046f*grain)*134.f)*gauss((t-.33f)*5.14f);
            float3 skin=maps[24].sample(mirror,float2(.74f*t,.51f+.51f*p.z-.114f*t),level(m-.27f)).rgb;
            float chip=fade(.29f,.87f,.81f*luma(skin)+.64f*ragged);
            float shine=gauss((t-.343f)*5.89f)*gauss((p.z-.029f)*3.59f);
            float3 emerald=float3(.046f,.716f,.76f)*(.027f+.38f*chip+.19f*grain);
            float notch=fade(.047f,.52f,luma(feather)+.095f*grain);
            float3 glaze=ice*float3(1.16f,.89f,.57f)*(.113f+.79f*sq(notch)+.42f*chip);
            L+=float3(1.41f,.549f,1.17f)*pink*(.137f+.71f*ratio)*(.079f+.63f*ragged+.72f*grain)+GOLD*blade*ratio*.73f;
            L+=glaze*(.259f*seam+(.11f+.43f*edge)*top*(.29f+1.36f*notch));
            L+=shine*emerald+skin*skin*dark*(.019f+.043f*ragged);
            L+=GOLD*(.14f+.87f*chip)*sq(notch)*sq(edge+.043f);
            float fracture=gauss((t-.354f)*7.13f)*gauss((p.z-.031f+.053f*p.x)*4.81f);
            float peakAngle=dot(d,normalize(float3(.216f,.099f,1.f)));
            float veinLight=gauss((point.z-.0992f)*194.f)*gauss((point.x-.094f)*82.f);
            float cell=fbm(float2(5.63f*p.y+1.7f*p.z,2.47f*p.z+.087f*p.x));
            float pinch=fade(.471f,.673f,cell+.096f*dust+.023f*ice);
            L*=1.f-(.51f-.23f*fissure)*fade(.21f,.78f,p.z);
            L*=1.f-.29f*fade(.03f,.26f,edge);
            float3 prism=mix(float3(.33f,.841f,.918f),float3(1.f,.69f,.489f),grain);
            L+=prism*fracture*(.026f+.47f*pinch*pinch)*(.976f-.81f*ragged);
            float2 crease=float2(.89f*t-.014f*p.z,.417f*p.z+.047f*t);
            float3 veinMap=maps[15].sample(mirror,crease+.713f,level(m-.18f)).rgb;
            float tooth=fade(.39f,.717f,.92f*luma(veinMap)+.27f*scale);
            float lip=gauss((p.z+.042f*t+.011f*scale+.11f)*17.1f);
            float window=fade(.06f,.19f,t)*fade(.65f,.49f,t);
            float3 path=mix(float3(.097f,.761f,.92f),GOLD,ragged);
            L+=window*path*lip*(.021f+.631f*tooth)*(.21f+1.19f*fracture);
            L*=1.f-.14f*dark-.106f*fracture;
            L+=veinLight*powr(sat(peakAngle),813.f)*(.071f+.47f*sq(pinch))*float3(1.27f,.583f,.79f);
            // 露在水線上方的次生薄片，讓天光只沿斷口返回。
            float facetLight=gauss((R.y-.193f-.111f*R.x)*51.f)*fade(.61f,.29f,abs(R.x+.37f));
            float coat=fade(.003f,.014f,point.y)*(1.f-.87f*dark);
            float ridgeTop=gauss((p.z+.074f*t-.564f)*33.f)+.34f*gauss((p.z+.073f*t-.461f)*101.f);
            float nick=fade(.191f,.716f,.46f*ice+.73f*grain+.39f*scale+.447f*tooth);
            float tear=gauss((p.z+.86f*t-.49f+.017f*speck)*162.f)*fade(.53f,.27f,t);
            L*=1.f-.237f*coat*(1.f-nick)*fade(.03f,.31f,p.z);
            L+=mix(float3(.633f,.917f,1.11f),GOLD,ragged)*coat*
                (.056f+.954f*sq(nick)+.67f*sq(pinch))*(.069f*ridgeTop+.213f*tear+.168f*facetLight+.564f*sq(edge));
            A*=1.f-.847f*dark;
        }else{
            float plane=dot(p,float3(.12f,.213f,1.f));
            float band=gauss((fract(plane*3.04f+.093f*dust+.061f*ragged)-.47f)*26.f);
            float3 calcite=mix(float3(.32f,.73f,.77f),float3(.761f,.831f,.821f),sat(2.31f*p.z+ragged));
            float3 sediment=maps[21].sample(mirror,float2(.24f*p.y+.34f*p.z,.23f*p.z-.17f*p.y),level(m)).rgb;
            float polish=powr(sat(dot(n,safeUnit(float3(-.27f,.14f,-.31f)-point))),4.4f);
            float glaze=fade(.073f,.41f,luma(skin)+.12f*dust);
            float3 fracture=maps[25].sample(mirror,float2(.39f*p.z+.11f*p.y,.68f*t+.1f*p.x),level(m+.51f)).rgb;
            float accent=fade(.23f,.69f,scale+.36f*dust-.37f*ragged);
            float3 stone=calcite*(.039f+.143f*sq(polish)+.37f*sq(glaze)+.049f*band*glaze)*(.43f+.93f*sediment);
            stone+=.27f*fracture*fracture+.41f*GOLD*sq(edge)*accent;
            float seam=gauss((t-.294f+.126f*p.x-.013f*dust)*54.f);
            stone=mix(stone,sediment*sediment*float3(.24f,.109f,.041f),seam*accent);
            if(r<.0136f)stone+=float3(.173f,.154f,.101f)*(.29f+1.67f*glaze+.24f*ragged);
            L=mix(.49f*L+stone,L,.63f*cinder);
            L+=.63f*wet+(.032f+.26f*rim)*sq(edge)*GOLD*glaze;
            L+=sediment*sediment*float3(.187f,.197f,.206f)*sq(glaze)+.027f*ice*COOL;
            float chipLight=fade(.13f,.58f,glaze*.66f+.36f*ice+.31f*accent);
            float3 leaf=mix(float3(.37f,.733f,.763f),GOLD,stains);
            float grain=gauss((p.z-.38f-.053f*p.y-.021f*scale)*77.f);
            float slash=powr(sat(dot(R,safeUnit(float3(-.34f,.57f,-.78f)))),36.f);
            L*=.47f+.271f*chipLight;
            L+=leaf*(.26f+.581f*sq(rim)+.91f*sq(ice))*(.124f*grain+.738f*sq(edge)+.417f*slash)*chipLight;
            float2 oxide=ferricVein(point,maps,max(0.f,m-.61f));
            float damp=fade(.11f,.57f,.37f*luma(sediment)+.51f*skin.r+.271f*ragged);
            // 次生薄晶吸附著雲霧狀的方解石，只有薄而完整的斷層保留清楚的反光。
            float2 rindUV=float2(13.41f*point.x+2.03f*point.z,16.38f*point.y-4.77f*point.x);
            float3 rind=maps[21].sample(mirror,rindUV+.144f,level(max(m-.684f,0.f))).rgb;
            float3 seamRock=maps[8].sample(mirror,float2(rindUV.y,-rindUV.x)*.918f,level(max(m-.27f,0.f))).rgb;
            float brown=fade(.042f,.254f,rind.r-rind.b+.147f*seamRock.r);
            float haze=fade(.327f,.721f,.44f*seamRock.g+.761f*rind.g+.085f*dust);
            float grainMask=fade(.173f,.781f,.591f*luma(rind)+.628f*seamRock.g-.169f*brown);
            L*=.574f+.348f*grainMask;
            L+=rind*rind*(.014f+.096f*sq(ice)+.112f*sq(glaze))*(.37f+.63f*haze);
            L+=sq(edge)*float3(.73f,.887f,1.16f)*(.067f+.59f*grainMask)*sq(chipLight);
            L=mix(L,L*float3(.61f,.413f,.249f),brown*.77f);
            A*=.49f+.49f*haze;
            float3 darkClay=float3(.228f,.133f,.062f)*(.031f+.153f*sq(damp));
            L=mix(L,L*float3(.35f,.212f,.121f)+darkClay,oxide.x);
            L=mix(L,darkClay*.31f+.081f*wet,oxide.y);
            A*=.571f*(1.f-.93f*oxide.x);
        }
        A*=1.f-.468f*milk-.411f*cinder;
    }
    float3 absorb=mix(float3(.573f,.29f,.291f),float3(.634f,.336f,.395f),wetness);
    float3 key=localVector(g,lamp);
    float3 ray=localVector(g,T);
    for(int bounce=0;bounce<5;bounce++){
        float3 wall=0;
        float len=exitPrism(g,p,ray,wall);
        float3 trans=exp(-len*absorb);
        float3 centre=p+ray*(len*.5f);
        float3 body=float3(.024f,.115f,.102f)*(.017f+.166f*chalk+.29f*fade(-.46f,-.81f,centre.z));
        float3 light=body*(1-trans);
        float mask=0;
        for(int i=0;i<4;i++){
            float3 normal=i==0?float3(1,.008f,-.041f):i==1?float3(1,-.079f,.37f):
                          i==2?float3(-.74f,.21f,.43f):float3(.184f,.017f,1);
            float shift=i==0?-.411f:i==1?-.261f:i==2?.913f:-.492f;
            float den=dot(normal,ray);
            if(abs(den)<1.e-6f)continue;
            float s=(shift-dot(normal,p))/den;
            if(s<=0||s>=len)continue;
            float3 q=p+s*ray;
            float angle=abs(dot(ray,safeUnit(normal)));
            float2 st;
            if(i==0)st=float2(q.y/h,.432f-.311f*(q.z-.506f)-.028f*q.y/h);
            else if(i==1)st=float2(.157f*q.y+.04f*q.x,.589f+.303f*q.z-.061f*q.y);
            else if(i==2)st=float2(.53f+.31f*q.z-.13f*q.x,.513f+.083f*q.y+.251f*q.x);
            else st=float2(.076f+.142f*q.y,.637f+.36f*q.x);
            float lod=max(0.f,m-.71f-log2(.146f+.854f*angle));
            float3 flake=maps[20].sample(mirror,st,level(lod)).rgb;
            float grain=maps[6].sample(mirror,st*1.98f+.137f,level(lod+.5f)).r;
            float3 veil=maps[15].sample(mirror,st.yx*float2(.76f,1.08f)+.146f,level(lod+.19f)).rgb;
            float sparkle=powr(sat(dot(reflect(ray,safeUnit(normal)),key)),23.f);
            float speck=fade(.119f,.54f,luma(veil));
            float exposure=(.69f+.98f*(1-angle)+2.94f*sparkle);
            float3 spectral=max(0.f,flake-float3(.037f,.126f,.121f));
            float3 tint=.71f+.29f*cos(float3(.18f,2.27f,4.36f)+13.8f*angle+3.71f*st.x+5.26f*grain);
            float3 prism=spectral*spectral*mix(WHITE,tint,.43f);
            float3 vein=prism*(i==0?(.319f+.791f*wetness):.093f)+.079f*veil*veil*speck;
            if(i==1&&g.base.z<.34f){
                float facing=angle*.13f+.87f*dot(ray,float3(.351f,.936f,-.474f));
                float wedge=.38f*q.z+.021f*q.y-.021f*q.x;
                float turn=fade(.17f,.62f,q.z+.6f*q.x+.44f);
                float gleam=gauss((q.y-1.57f)*1.07f)*gauss((q.z-.21f+.147f*grain)*3.16f);
                float3 striae=.53f+.47f*cos(float3(.14f,2.31f,4.71f)+39.1f*wedge-7.61f*facing+.64f*speck);
                float stripe=fade(.14f,.59f,luma(flake)+.19f*grain+.16f*turn+.23f*speck);
                vein+=gleam*striae*striae*(.019f+.217f*sq(stripe))*(.53f+.58f*wetness);
            }
            if(g.base.z<.34f&&r>.0257f){
                // 裂隙內有少量空氣和鐵質。狹窄的生長界面分開青色透光和較暖的反射。
                float u=q.y/h;
                float planeZ=q.z+.091f*q.x+.076f*q.y/h-.017f*grain;
                float2 crystalST=float2(u+.046f*q.x,.51f-.327f*planeZ);
                float3 layers=maps[24].sample(mirror,crystalST,level(lod)).rgb;
                float3 needles=maps[25].sample(mirror,crystalST.yx*1.5f+.367f,level(lod)).rgb;
                float shade=fade(.32f,.84f,.94f*luma(layers)+.26f*speck+.274f*grain);
                float sliver=fade(.084f,.57f,luma(needles)+.036f*speck);
                float focus=gauss((u-.386f)*4.11f);
                float inner=gauss((planeZ-.013f+.058f*speck)*4.13f);
                float lobe=gauss((planeZ-.123f+.047f*speck)*9.76f);
                float bottom=gauss((planeZ+.261f-.061f*grain)*18.4f);
                float3 ice=float3(.024f,.661f,.731f)*focus*(.57f*inner+.39f*lobe+.11f*bottom);
                float3 etch=GOLD*sliver*(.174f+.53f*grain);
                float3 shine=ice*(.117f+.451f*shade+.137f*speck)+etch;
                vein=vein*.51f+shine*(i==0?.62f:.169f);
            }
            float cloud=grain*(.023f+.34f*chalk+.146f*speck);
            float3 spots=mix(WHITE,float3(.41f,.89f,.967f),grain);
            light+=exp(-absorb*s)*exposure*(vein+.241f*cloud*spots);
            mask+=.15f*cloud+.24f*peak(spectral);
        }
        // 沿橫向生長節理切出不平行的晶內界面。光能集中在細裂邊，
        // 晶芯保持低散射，仍看得到背面折射的光。
        for(int j=0;j<4;j++){
            float at=j==0?.234f:j==1?.358f:j==2?.716f:.773f;
            float3 side=float3(j==1?-.414f:.267f,1,j==2?.367f:-.035f);
            float den=dot(side,ray);
            if(abs(den)<.0001f)continue;
            float s=(at*h-dot(p,side))/den;
            if(s<0.f||s>len)continue;
            float3 hit=p+ray*s;
            float2 layer=hit.xz*float2(.51f,.31f)+float2(.412f+j*.739f,.583f+j*.41f);
            float lod=max(0.f,m+.47f-log2(.21f+abs(den)));
            float3 plate=maps[21].sample(mirror,layer,level(lod)).rgb;
            float3 flaw=maps[15].sample(mirror,layer.xy+.131f,level(lod-.43f)).rgb;
            float fracture=fade(.53f,.76f,luma(plate)+.246f*luma(flaw));
            float lip=gauss((hit.x+.485f+.023f*plate.x)*69.f);
            float seam=gauss((hit.x+.444f)*6.f);
            float v=sat(dot(reflect(ray,safeUnit(side)),key));
            float3 edge=GOLD*(.37f+1.29f*v)*lip+.013f*ICE*seam;
            if(g.base.z>.93f){
                float2 split=layer*float2(3.18f,.87f);
                float facet=fade(.35f,.794f,noise2(split*4.39f)+.37f*noise2(split*27.1f));
                float offset=.051f*(noise2(layer*8.76f)-.53f)+.023f*flaw.x;
                float hairline=gauss((hit.x+.466f+offset)*57.f);
                edge=(.122f+.457f*v)*GOLD*hairline*sq(facet)+.037f*ICE*seam*(1.09f-facet);
            }
            float3 relief=plate*plate*fracture;
            float3 im=flaw*flaw*(1.3f*seam+.23f)+relief*(.092f*seam+.064f);
            float weather=fade(.32f,.77f,luma(plate)*.87f+.29f*flaw.y);
            light+=exp(-s*absorb)*(im+edge*(.039f+.949f*fracture))*weather;
            mask+=.374f*fracture+.13f*seam;
        }
        float3 q=p+len*ray;
        float line=gauss((q.z+.827f)*6.95f);
        float back=fade(.28f,.85f,q.x);
        float2 tip=float2(.17f*q.y+.064f*q.x,.54f-.38f*q.z);
        float3 stuff=maps[17].sample(mirror,tip,level(m)).rgb;
        float3 brine=maps[5].sample(mirror,tip*.88f,level(m)).rgb;
        float bright=fade(.13f,.45f,luma(stuff)+.19f*luma(brine));
        float lo=line*(.56f+.44f*back)+.072f*chalk;
        light+=float3(.32f,.751f,.689f)*sq(bright)*(.005f+lo*.171f+.058f*(1-wetness));
        light+=float3(.214f,.783f,.64f)*lo*(.014f+.094f*luma(brine));
        if(g.base.z>.93f){
            float glow=gauss((q.z+.711f)*3.14f)*gauss((q.y/h-.371f)*5.41f);
            float salt=fade(.21f,.66f,.41f*luma(brine)+.73f*luma(stuff));
            light+=glow*(float3(.089f,.297f,.213f)*(.27f+.98f*salt)+GOLD*sq(salt)*.123f);
        }
        L+=A*light;
        A*=trans*exp(-mask);
        float3 outRay=refract(ray,-wall,1.f/eta);
        if(sq3(outRay)>.05f){
            float transmit=1-fren(sat(dot(ray,wall)),1.f/eta);
            float3 through=safeUnit(globalVector(g,outRay));
            float clear=gauss((p.z-.033f)*2.1f)*gauss((t-.51f)*3.37f);
            A*=float3(.69f,.86f,.829f)*(1-.472f*clear);
            float3 exit=point+globalVector(g,q-start)*r;
            return {exit,through,A*transmit,L,R,F};
        }
        ray=reflect(ray,wall);
        p=q-wall*.000023f;
    }
    return {point,R,float3(0),L+A*DEEP*.073f,R,F};
}
inline PrismPath quartz(device const Crystal& g,float3 point,float3 d,float3 norm,int face,float eta,float cone,
                        RockMaps maps){
    if(int(g.ez.w)==5)return beryl(g,point,d,norm,face,eta,cone,maps);
    float seed=g.ex.w*39.f;
    float3 p=localVector(g,point-g.base.xyz)/g.base.w;
    float3 n=localVector(g,norm);
    float edge=0;
    n=polished(g,p,n,face,edge);
    float along=sat(p.y/g.ey.w);
    float2 uv=float2(.71f*p.x+.749f*p.z,p.y+.127f*p.x-.059f*p.z);
    float2 st=uv+seed;
    float lod=clamp(log2(max(1.f,cone*1624.f/g.base.w)),0.f,11.f);
    bool violet=int(g.ez.w)==1;
    bool blade=violet&&g.base.z>20.f&&g.base.z<23.f&&g.base.w>1.f;
    bool violetHall=g.base.z>5.f&&g.base.z<33.f&&(violet||int(g.ez.w)==2);
    bool large=g.base.w>.76f;
    float2 growthUv=float2(.389f*uv.x-.042f*p.y,.268f*p.y+.075f*p.z)+float2(.59f+g.ex.w,g.ex.w*3.81f);
    float glod=max(0.f,lod-1.62f);
    float3 zone=violet?maps[4].sample(mirror,growthUv,level(glod)).rgb:
                       maps[5].sample(mirror,growthUv,level(glod)).rgb;
    float zoning=violet?sat(dot(zone,float3(.86f,.43f,1.09f))-.19f):
                       sat(dot(zone,float3(.68f,.94f,.33f))-.18f);
    float2 rockuv=st*.56f+float2(.133f*p.z,-.117f*p.x);
    float2 scratch=maps[1].sample(tiled,rockuv,level(lod)).xy-.5f;
    float mineralHeight=maps[3].sample(tiled,rockuv,level(max(0.f,lod-1.f))).r;
    float grain=.64f*fbm(uv*3.91f+seed+.15f*mineralHeight)+.36f*zoning;
    float growth=fbm(float2(st.x*.96f,st.y*42.f));
    float chip=fbm(float2(st.x*21.8f,st.y*34.27f)+2.63f*mineralHeight);
    float frost=fade(.474f,.71f,.45f*grain+.27f*mineralHeight+.17f*chip+.11f*growth+.037f*edge);
    float rind=fade(.69f,.16f,along+.23f*(grain-.56f));
    float patina=sat(.87f*sq(frost)+.68f*rind);
    float stripe=fade(.53f,.85f,growth)*(.27f+grain);
    float nick=fade(.42f,.75f,chip+.31f*edge);
    float3 dents=float3(scratch.x,scratch.y+.11f*stripe,scratch.x-.54f*scratch.y);
    float cut=violetHall?.24f:1.f;
    n=safeUnit(n+cut*dents*(.016f+.13f*stripe+.267f*patina+.25f*edge*nick)+float3(chip-.5f,growth-.5f,.5f-chip)*(.021f*cut));
    n=oriented(globalVector(g,n),d);
    float3 banding=bandsAt(g,p,cone/g.base.w);
    float3 R=reflect(d,n),T=refract(d,n,eta);
    float F=fren(sat(dot(-d,n)),eta);
    float3 color=tintAt(g);
    float3 light=regionKey(point);
    float hall=fade(4,9,point.z)*fade(32,26,point.z);
    float lake=fade(23,44,point.z);
    float3 keyTint=mix(float3(.724f,.86f,1.f),GOLD,lake);
    float3 spark=capture(point,R);
    float3 carry=float3(1.f-F);
    float3 outLight=F*spark*mix(.52f,1.37f,grain);
    float graz=powr(1-sat(-dot(d,n)),3.f);
    float illumination=sat(dot(n,light));
    float plate=powr(sat(dot(R,light)),19.f);
    float3 raw=maps[0].sample(tiled,rockuv,level(lod)).rgb;
    float chalk=dot(raw,float3(.2126f,.7152f,.0722f));
    float3 crust=mix(color,keyTint,.64f)*(.117f+chalk*chalk);
    float3 skin=crust*(patina*(.127f+.31f*illumination+graz*.36f)+stripe*.029f);
    float glint=powr(sat(.98f*chip+.34f*grain-.027f),13.f);
    float mica=fade(.43f,.65f,mineralHeight*.68f+growth*.32f);
    skin+=mix(color,keyTint,.74f)*glint*(.047f+2.1f*plate+.56f*graz+.13f*mica);
    float striae=maps[6].sample(mirror,st*float2(.774f,.33f),level(glod+.29f)).r;
    float3 traceTint=violet?zone*float3(1.31f,1.11f,1.46f):mix(zone,float3(luma(zone)),.21f+.48f*float(int(g.ez.w)==2));
    float3 mineralBits=traceTint*traceTint*(.15f+nick*.24f+illumination*.12f);
    skin+=mineralBits*(.42f+.62f*stripe+.41f*frost)+striae*keyTint*(.041f+.43f*nick);
    float3 highlights=keyTint*(.082f+.43f*plate+graz*.27f)*nick*edge*(.16f+chip*1.63f);
    float3 back=safeUnit(float3(7.65f,2.34f,32.85f)-point);
    float window=powr(sat(dot(R,back)),39.f);
    float gate=gauss(.18f*(point.z-22.f))*hall;
    float through=gauss((R.y-back.y)*9.6f)*fade(.4f,.8f,R.z);
    float broken=fade(.24f,.72f,grain*.47f+chip*.41f+.18f*growth);
    float3 reflected=mix(GOLD,color,.41f)*gate*(F*(window*.58f+.12f*gloss(n,back,-d,.24f))*(.16f+1.65f*broken)
            +through*.046f*mica+.083f*patina*sat(dot(n,back)));
    float small=fade(4.73f,1.84f,point.z);
    float wet=fade(.0f,-.068f,point.y);
    if(small>.0001f){
        float trim=fade(.15f,.69f,chip+.19f*stripe+.18f*grain);
        float3 panel=safeUnit(float3(-.145f,.54f,point.z<.49f?-.16f:.95f)-point);
        float daylight=sat(dot(n,panel));
        float3 high=GOLD*powr(sat(dot(R,panel)),39.f)*1.31f;
        float3 fresh=float3(.009f,.079f,.057f)*sq(zoning);
        float ca=sat(-dot(n,d));
        float3 film=.5f+.5f*cos(float3(11.f,14.f,17.f)*(ca+.057f*grain+.06f*stripe)+1.56f*grain);
        float tip=sat(1.f-abs(along-.81f)*2.4f);
        float scratchMask=fade(.63f,.89f,chip)*(.19f+.81f*nick);
        float accent=powr(sat(dot(n,panel)),2.f);
        float3 chipLight=mix(float3(1.14f,.81f,.48f),WHITE,.3f);
        float3 line=scratchMask*chipLight*powr(sat(growth+.11f),4.f)*(.27f+1.74f*accent);
        float breaker=fade(.38f,.68f,grain*.74f+chip*.35f);
        float3 gleam=edge*(.02f+.41f*breaker)*(.13f+.87f*trim)*
            (chipLight*(.13f+1.41f*glint)+film*(.063f+.93f*trim*tip));
        outLight*=1.f-small*(.57f+.17f*wet);
        skin*=1.f-.68f*small;
        float2 seam=float2(p.y*.106f+.21f*p.x,.37f*p.z+.2f*p.y)+g.ex.w*4.131f;
        float3 rootTone=maps[8].sample(mirror,seam*2.38f,level(glod)).rgb;
        float iron=fade(.45f,.67f,grain+.19f*(mineralHeight-.41f))*stripe;
        outLight+=small*(line*.19f+gleam+high*(.13f+.31f*nick)+fresh*(.11f+daylight)
            +.019f*color*daylight+rootTone*float3(.39f,.29f,.18f)*iron);
    }
    outLight+=skin+highlights+reflected;
    if(violetHall){
        outLight*=blade?.056f:.052f;
        outLight+=quartzSkin(g,p,point,n,d,light,along,edge,lod,grain,nick,glint,patina,maps,violet,blade);
    }
    if(large&&!violetHall){
        float x=banding.x;
        float strata=fade(.21f,.81f,banding.y*.38f+x*.71f);
        float skim=fade(.22f,.72f,grain)*(.46f+.57f*abs(dot(n,light)));
        float3 lineTint=mix(WHITE,keyTint,.63f);
        float inner=fade(.22f,.73f,strata)*(.24f+.44f*nick+.28f*growth);
        float zone=fade(.18f,.84f,along);
        float3 strip=lineTint*(.048f*stripe+.011f*inner+banding.z*.27f)*(.37f+1.46f*skim);
        outLight*=.51f+.57f*strata;
        outLight+=strip*zone;
    }
    if(violetHall&&violet&&g.base.w>2.f){
        float layer=fade(.92f,.718f,along+.033f*grain);
        float2 uv=float2(.54f-.69f*p.z-.057f*p.x,.389f*(p.y-3.24f)-.014f*p.x);
        float3 bands=maps[22].sample(mirror,uv,level(max(0.f,lod-1.53f))).rgb;
        float3 rind=maps[21].sample(mirror,uv*1.37f,level(max(0.f,lod-1.1f))).rgb;
        float gloss=fade(.14f,.59f,dot(n,normalize(float3(1.f,.54f,.047f))));
        float quartz=fade(.32f,.78f,.13f*patina+.67f*grain+.41f*rind.x);
        float3 steel=mix(float3(.627f,.559f,.493f),float3(.661f,.774f,.911f),gloss);
        float age=fade(.111f,.661f,p.z+.156f*grain);
        float3 mineral=rind*rind*steel*(.046f+.304f*age+.49f*gloss)*quartz;
        float3 coat=layer*bands*bands*(.21f+.51f*quartz);
        float3 slate=maps[17].sample(mirror,uv*.77f+float2(.19f,.174f),level(max(0.f,lod-1.61f))).rgb;
        float roc=fade(.174f,.439f,luma(slate)+.17f*age);
        float skin=fade(.184f,.67f,luma(bands)+.11f*age);
        float3 contact=mix(slate*slate,bands*bands,.51f);
        float3 plate=contact*(.047f+.287f*roc+.19f*skin)+.41f*mineral+.68f*coat;
        outLight=mix(outLight*(.53f+.44f*gloss),plate,.846f*layer);
        outLight=mix(outLight,float3(luma(outLight))*.87f+.37f*plate,.683f*layer);
        outLight+=sq(roc)*gloss*skin*float3(.31f,.47f,.61f);
        // 斷口仍是明亮的透明石英，出露較久的面則有帶鐵的石灰薄殼。
        float3 chips=maps[26].sample(mirror,float2(.411f-.63f*p.z+.054f*p.y,
                                      .411f+.48f*(p.y-4.113f)+.16f*p.z),level(max(0.f,lod-1.74f))).rrr;
        float crack=fade(.26f,.56f,luma(chips)+.17f*grain);
        float flint=fade(.49f,.82f,luma(chips)+.127f*nick);
        float rough=fade(.128f,.49f,rind.g+.21f*bands.x);
        float facet=gauss((p.z+.381f)*8.64f)*fade(5.82f,4.78f,p.y);
        float old=fade(-.04f,.373f,p.z)*fade(5.866f,5.313f,p.y);
        float fracture=gauss((6.16f*along-5.697f+.16f*p.z)*4.91f);
        float3 salt=mix(float3(.811f,.624f,.449f),float3(.921f,.839f,1.13f),.71f*gloss+.26f*skin);
        float3 quartzLight=mix(float3(.457f,.229f,1.14f),float3(.929f,.769f,1.21f),flint);
        float3 sparkle=salt*(.081f+.83f*flint+.26f*rough)*(chips*chips+.31f*plate);
        outLight*=.49f+.473f*crack+.163f*gloss;
        float2 terrace=float2(.47f-.61f*p.z,.49f+.43f*(p.y-5.14f)+.049f*grain);
        float3 zones=maps[22].sample(mirror,terrace,level(lod-1.46f)).rgb;
        float3 zoning=zones*zones*float3(.991f,.696f,1.37f);
        float exposed=fade(.37f,.83f,p.x)*fade(.21f,-.21f,p.z)*fade(.89f,.731f,along);
        outLight=mix(outLight,zoning*(.39f+.531f*skin)+mineral*.173f,exposed*.737f);
        float chrome=fade(.21f,.49f,luma(zones)+grain*.153f);
        outLight+=zoning*chrome*(.04f+.17f*exposed);
        outLight+=float3(.231f,.149f,.091f)*fade(.17f,.58f,p.z)*layer*sq(.16f+.727f*quartz)*(.24f+roc);
        outLight+=sparkle*(.054f+.086f*old+.23f*facet+.52f*edge+.241f*layer)*(.976f-.611f*exposed);
        outLight+=quartzLight*fracture*(.166f*crack+.34f*flint)*(.116f+1.16f*rough+.331f*edge);
        outLight+=float3(.716f,.69f,.881f)*sq(skin)*(.076f+.46f*facet+.19f*layer);
        float twin=fade(.28f,.51f,bands.x+.13f*grain);
        float clear=fade(.21f,-.33f,p.z)*fade(.96f,.67f,along);
        outLight+=clear*float3(.169f,.097f,.211f)*(.06f+.53f*twin)*(.24f+.57f*skin);
        // 側壁上的沉積層在新鮮斷口止住。斜面反射上方冷光，內部仍可看見錯層。
        float fresh=fade(.163f,.471f,n.y);
        float sunward=fade(.26f,.73f,-n.z);
        float strata=fade(.23f,.813f,luma(bands)+.132f*rough);
        float glint=powr(sat(dot(n,safeUnit(float3(.54f,.062f,-.861f)))),17.f);
        float fault=fade(.378f,.625f,luma(chips)+.089f*nick);
        float frostLine=fade(.518f,.769f,along)*fade(.931f,.863f,along)*glint;
        outLight*=mix(WHITE,float3(.473f,.304f,.523f),fresh*(.64f+.36f*sunward));
        outLight+=float3(.584f,.617f,.893f)*frostLine*(.123f+.31f*fault+.26f*strata+.87f*flint);
        float notch=fade(.21f,.84f,grain+.312f*fault);
        float broken=sq(flint)*fade(.33f,.71f,patina+.71f*notch);
        outLight+=float3(.621f,.531f,.886f)*edge*broken*(.063f+.183f*strata);
        float angle=fade(.434f,.69f,n.y)*fade(-.631f,-.774f,n.z);
        outLight*=.92f-.38f*angle;
        outLight+=float3(.217f,.147f,.371f)*fresh*powr(flint,4.1f)*(.24f+.71f*notch)*rough;
        // 晶根的灰白石英和沉積層會遮住紫色中心，末端則露出新鮮斷口。
        float core=fade(.926f,.774f,along+.029f*(grain-.53f)+.014f*twin);
        float3 drift=mix(float3(1.21f,1.03f,.903f),float3(.944f,1.013f,1.174f),gloss);
        outLight=mix(outLight,luma(outLight)*drift,core*(.63f+.23f*crack));
        outLight+=core*drift*(.055f*sq(luma(slate))+.14f*sq(luma(chips)))*(.45f+.71f*notch);
        carry*=1.f-.656f*layer;
        carry*=mix(WHITE,float3(.72f,.997f,.513f),layer);
    }
    if(violetHall&&!violet&&g.base.z<20.4f){
        outLight*=.421f+.221f*edge;
        if(g.base.w>1.f){
            float2 uv=float2(.511f+.733f*p.z-.211f*p.x,.65f+.57f*(p.y-g.ey.w+.187f)+.13f*p.z);
            float3 rind=maps[26].sample(mirror,uv,level(max(0.f,lod-1.36f))).rrr;
            float3 mineral=maps[25].sample(mirror,.87f*uv+.236f,level(max(0.f,lod-1.34f))).rgb;
            float glint=fade(.267f,.617f,luma(rind)+.144f*nick);
            float tip=fade(.816f,.934f,along);
            float flash=powr(sat(luma(mineral)+.781f*glint),3.92f);
            outLight*=.591f+.446f*glint+.58f*tip;
            outLight+=(rind*rind+.31f*mineral*mineral)*float3(.934f,.917f,.983f)*(.087f+.71f*tip+.89f*edge);
            outLight+=float3(.779f,.847f,.967f)*flash*(.076f+1.03f*tip+.29f*edge);
            outLight+=float3(.036f,.144f,.181f)*fade(.89f,.437f,along)*(.471f+1.11f*glint);
            // 右側晶柱突出於側壁的部分有一層被水侵蝕的乳白斷口。
            float across=dot(p.xz,float2(.809f,.587f));
            float2 cut=float2(.38f+.423f*(p.y-4.11f),.51f-.74f*across-.061f*(p.y-4.43f));
            float3 feather=maps[25].sample(mirror,cut,level(max(0.f,lod-1.73f))).rgb;
            float3 sliver=maps[6].sample(mirror,cut*.944f+.074f,level(max(0.f,lod-1.52f))).rrr;
            float3 band=maps[17].sample(mirror,cut*.81f+float2(.14f,.34f),level(lod-.94f)).rgb;
            float3 salt=maps[21].sample(mirror,cut*1.49f,level(lod-.61f)).rgb;
            float exposed=fade(.48f,.81f,along+.16f*(grain-.5f));
            float rindMask=fade(.37f,.71f,.286f*grain+.36f*salt.r+.46f*band.b+.094f*nick);
            float vein=fade(.421f,.68f,band.x+.17f*grain+.13f*salt.g);
            float spark=powr(sat(.58f*band.b+.63f*mineral.r+.86f*sliver.g+.44f*glint),2.73f);
            float hair=gauss((p.y-5.578f+.35f*across)*5.61f);
            float3 silver=float3(.96f,.863f,.764f)*band*band;
            float3 blue=float3(.87f,.931f,1.113f)*feather*feather;
            outLight*=.573f+.46f*vein+.217f*exposed;
            outLight+=(silver*(.087f+.43f*vein)+blue*.91f+sliver*sliver*.31f)*(.38f+.77f*tip+.389f*hair);
            outLight+=float3(.871f,.932f,.967f)*(.041f+.19f*hair+.418f*tip)*(spark+.396f*sq(rindMask));
            outLight+=float3(.26f,.368f,.424f)*salt*salt*sq(rindMask)*(.172f+.701f*tip+.331f*hair);
            carry*=1.f-.38f*sq(rindMask)*exposed;
        }
    }
    if(violetHall&&violet&&g.base.w<.865f){
        float3 smoke=maps[17].sample(mirror,uv*.38f+float2(seed,.67f),level(glod)).rgb;
        float edge=fade(.29f,.59f,luma(smoke)+.17f*grain);
        float3 side=normalize(float3(.75f,.48f,.16f));
        float high=powr(sat(dot(side,n)),2.f);
        float3 c=mix(float3(.52f,.469f,.93f),float3(.734f,.819f,.969f),high);
        float flash=gauss((point.y-3.42f)*1.617f)*gauss((point.x+4.327f)*.841f);
        float streak=gauss((p.z-.601f+.13f*p.x)*5.f);
        float weight=fade(.13f,.76f,along)*(.27f+.76f*high);
        float3 mineral=c*(smoke*smoke*(.016f+.41f*edge)+(.21f*streak+.16f*edge)*weight);
        outLight=.53f*outLight+mineral*(.63f+.26f*along);
        outLight+=float3(.531f,.429f,1.17f)*flash*(.036f+.831f*edge*high);
        outLight*=.68f+.453f*edge+.377f*flash;
        float vein=gauss((point.x+4.291f)*1.174f)*gauss((point.z-14.036f)*1.23f)*gauss((point.y-4.117f)*.758f);
        float3 bands=maps[22].sample(mirror,uv*float2(.529f,.137f)+float2(.238f,.266f),level(glod)).rgb;
        float glint=fade(.241f,.692f,luma(bands)+.26f*grain);
        float sideLit=gauss((p.z+.189f)*2.17f);
        outLight+=vein*(.14f+.746f*sideLit)*float3(.396f,.321f,.978f)*(.017f+.463f*bands*bands+.107f*glint);
        float shade=fade(16.64f,14.81f,g.base.z)*fade(12.1f,13.16f,g.base.z)*fade(-2.13f,-3.71f,g.base.x);
        if(shade>.001f){
            float2 coords=float2(.37f*p.x+.42f*p.z+.071f*seed,.073f*p.y-.014f*p.x+.481f*seed);
            float3 sliver=maps[16].sample(mirror,coords,level(glod)).rgb;
            float3 quartz=maps[25].sample(mirror,coords+float2(.507f,.26f),level(glod-.43f)).rgb;
            float marble=fade(.15f,.63f,.496f*luma(sliver)+.317f*quartz.x+.167f*grain);
            float slope=gauss((point.y-3.61f)*.943f)*gauss((point.x+4.33f)*1.29f);
            float cold=fade(.19f,.81f,dot(n,normalize(float3(.91f,.23f,-.32f))));
            float3 blue=mix(float3(.421f,.386f,.79f),float3(.59f,.697f,.94f),cold);
            float3 fleck=blue*(.027f+.217f*marble+.32f*quartz*quartz+.079f*sliver);
            float2 seam=float2(.43f*uv.x+.03f*p.y,.29f-.163f*p.y+.167f*p.x);
            float3 debris=maps[26].sample(mirror,seam+float2(.49f,.37f*seed),level(glod-.54f)).rrr;
            float grit=fade(.149f,.51f,.39f*luma(quartz)+.61f*luma(debris)+.233f*grain);
            float chip=fade(.226f,.571f,luma(debris)+.19f*marble);
            float drift=gauss((point.x+4.24f)*2.f)*gauss((point.y-3.91f)*1.23f);
            float2 stratum=coords+float2(.771f*streak,.71f*along);
            float3 frost=maps[22].sample(mirror,stratum,level(glod-.811f)).rgb;
            float3 light=blue*(.41f+.66f*high)*(debris*debris*(.41f+1.14f*grit)+.22f*sq(chip));
            float2 cut=float2(.531f-.34f*p.x-.31f*p.z,.439f+.152f*seed-.123f*p.y);
            float3 crystal=maps[16].sample(mirror,cut,level(max(0.f,glod-1.23f))).rgb;
            float3 split=maps[25].sample(mirror,cut*1.37f+.271f,level(glod-.79f)).rgb;
            float filaments=fade(.053f,.318f,luma(crystal)+.51f*chip+.037f*edge);
            light+=float3(.574f,.529f,1.271f)*drift*(.021f+.52f*grit+.39f*sq(chip)+.271f*frost*frost);
            light+=(.094f+1.61f*slope)*(.28f+.572f*high+.35f*drift)*
                (float3(.741f,.713f,1.f)*(.163f*filaments+.413f*split*split)+.514f*crystal*crystal);
            outLight=mix(outLight,.191f*outLight+fleck*(.15f+.79f*slope+.213f*high)+light,shade);
            carry*=1.f-.313f*shade;
        }
        carry*=float3(.486f,.661f,.455f);
    }
    float root=fade(.57f,.13f,along);
    if(violetHall&&!violet&&g.base.z>20.6f){
        outLight*=.86f;
        // 地面白晶的斷口映出狹縫的冷光，薄裂片則接住背面的暖光。
        if(g.base.w>.51f&&g.base.z<22.14f){
            float3 key=safeUnit(float3(5.48f,2.61f,29.51f)-point);
            float3 mantle=maps[25].sample(mirror,float2(.27f*p.y,.41f*p.z+.61f*p.x),level(max(0.f,lod-.47f))).rgb;
            float3 plate=maps[17].sample(mirror,float2(.38f*p.y+.28f*p.z,.53f*p.z-.21f*p.y),level(lod)).rgb;
            float rind=fade(.37f,.713f,.47f*plate.g+.43f*grain+.51f*mantle.g);
            float lens=gauss((p.y-3.411f)*1.77f)*gauss((p.z+.21f)*3.7f);
            float rim=gauss((p.z+.341f-.19f*(p.y-3.67f))*22.f);
            float flare=powr(sat(dot(reflect(d,n),key)),14.f);
            float3 alabaster=float3(.803f,.872f,.93f),amber=float3(1.13f,.671f,.354f);
            float3 glass=mix(alabaster,amber,fade(.3f,.71f,rind+.46f*rim));
            outLight*=.719f+.36f*rind;
            outLight+=glass*lens*(.021f+.097f*rind+.197f*sq(plate.b)+.331f*sq(mantle.g)+.19f*flare);
            outLight+=alabaster*rim*(.017f+.41f*sq(plate.g)+.21f*nick*nick);
        }
    }
    outLight*=1.f-.57f*root;
    carry*=(1.f-.38f*patina)*(1.f-.47f*root);
    if(F>=.99999f)return {point,R,float3(0),outLight,R,F};
    T=localVector(g,T);float3 start=p;
    float3 absorb=-log(max(color,.025f))*.59f+float3(.038f);
    absorb*=1.f-.21f*small;
    if(violetHall){
        if(violet)absorb=blade?float3(.49f,.967f,.234f):float3(.67f,1.34f,.448f);
        else absorb=float3(.348f,.301f,.289f);
    }
    if(violet&&g.base.w>2.f)absorb=mix(float3(.777f,.841f,.759f),absorb,fade(.787f,.921f,along));
    float3 glow=0;
    float shaft=beam(projection(point));
    for(int i=0;i<9;i++){
        float3 next=float3(0,-1,0);
        float t=exitPrism(g,p,T,next);
        float3 rd=globalVector(g,T);
        float inc=sat(dot(light,rd));
        float align=powr(inc,6.f);
        float backlit=powr(sat(dot(rd,back)),7.f)*gate;
        float density=0;
        if(large&&!violetHall&&i<3){
            float3 inside=p+T*t*.38f;
            float3 layers=bandsAt(g,inside,cone/g.base.w);
            float depth=fade(.29f,.81f,layers.x+.21f*layers.y);
            float blooms=fade(.31f,.64f,grain+.11f*chip);
            float3 ice=mix(color,WHITE,.46f);
            float lens=powr(sat(dot(T,localVector(g,light))),4.f);
            glow+=carry*ice*(.027f*sq(depth)+.13f*layers.z)*(blooms+.53f*lens);
        }
        if(i<2&&t>.017f){
            float3 dust=inclusion(g,p,T,t,localVector(g,light),lod,maps[6],density);
            if(violetHall){
                float3 tears=splitQuartz(g,p,T,t,lod,localVector(g,light),localVector(g,back),
                    violet?maps[16]:maps[17],violet,blade,density);
                float veil=violet&&g.base.w>2.f?.29f:violet&&g.base.w<1.f?.27f:blade?.54f:1.f;
                if(blade&&i==0){
                    glow+=carry*faultGlints(p,T,t,lod,maps[16],maps[22],maps[17]);
                    glow+=carry*foldedMica(p,T,t,lod,maps[16],maps[22],maps[26]);
                }
                glow+=carry*tears*veil*(i==0?1.f:.69f);
                if(violet&&g.base.w>2.f){
                    float3 zoneLight=zoningPlanes(g,p,T,t,lod,maps[22],maps[17],density);
                    glow+=carry*zoneLight*(i==0?1.f:.34f);
                }
                dust*=blade?.34f:.268f;
            }
            float bright=.63f+.76f*inc+.48f*backlit;
            glow+=carry*dust*bright*(1.f-.31f*small);
        }
        // 依光程積分不同生長帶，晶根混濁、晶尖透光，視角改變時可看進不同深度。
        int taps=large&&i<2?clamp(int(3.f+t*3.42f),4,13):2;
        float ds=t/float(taps);
        float3 J=carry;
        float3 mid=p+T*(.363f*t);
        float2 internal=float2(mid.x-.68f*mid.z,.68f*mid.y+.36f*mid.z);
        internal=internal*.38f+float2(seed*.185f,seed*.441f);
        float3 bands=violet?maps[4].sample(mirror,internal,level(glod+.41f)).rgb:
                              maps[5].sample(mirror,internal,level(glod+.41f)).rgb;
        if(int(g.ez.w)==2)bands=mix(bands,float3(luma(bands)),.63f);
        float3 offset=min(1.67f*bands,float3(.92f));
        float mottled=sat((violet?1.23f:1.02f)*peak(bands));
        for(int j=0;j<taps;j++){
            float3 q=p+T*((float(j)+.5f)*ds);
            float progress=sat(q.y/g.ey.w);
            float3 pos=q+float3(seed*.37f,0,seed*.13f);
            float warp=value3(pos*3.32f);
            float cloud=mineral(pos*float3(3.1f,4.42f,2.91f)+.44f*warp);
            float strata=mineral(float3(pos.x*5.7f,pos.y*28.16f+.27f*warp,pos.z*5.82f));
            float band=fade(.38f,.74f,cloud*.62f+.38f*strata);
            float matrix=sq(fade(.76f,.12f,progress))+.68f*sq(band);
            float layer=fade(.61f,.83f,strata)*fade(.31f,.59f,cloud);
            float den=matrix*.49f+layer*.42f+cloud*.034f;
            den*=(.24f+2.42f*mottled*mottled)*(1-.46f*small);
            float3 k=absorb*(.27f+.69f*warp+.22f*band)+float3(.033f+den)+.31f*(1-offset);
            float3 tr=exp(-ds*k-density*(.29f/float(taps)));
            float radiance=.073f+.049f*hall+.28f*shaft+.68f*align+.48f*backlit;
            float3 scatter=mix(color,keyTint,sat(.33f*matrix+.35f*layer));
            if(violetHall){
                float end=fade(.698f,.91f,progress);
                float body=fade(.83f,.57f,progress);
                float3 clear=float3(.281f,.409f,.482f);
                float3 dye=mix(float3(.53f,.39f,.49f),float3(.377f,.034f,.547f),end);
                scatter=violet?dye:mix(clear,float3(.13f,.243f,.352f),body);
                float3 purples=violet?float3(.45f,.079f,.71f):COOL;
                float3 wisps=mix(float3(luma(bands)),bands,.38f);
                float field=fade(.36f,.84f,cloud+.17f*strata-.096f*warp)*fade(.124f,.63f,peak(wisps));
                float channel=blade?.21f:violet?.43f*end:.024f;
                if(violet&&g.base.w>2.f){
                    float tip=gauss((progress-.936f)*15.f);
                    float3 center=float3(.029f,g.ey.w-.338f,.254f);
                    float3 gap=(q-center)*float3(4.84f,5.11f,5.26f);
                    gap+=float3(.33f,-.24f,.52f)*(warp-.48f);
                    float spread=exp(-sq3(gap));
                    float ring=exp(-2.31f*sq(length(gap)-1.26f));
                    float fracture=fade(.25f,.71f,warp*.41f+.57f*strata+.29f*layer);
                    float2 focusUV=float2(.65f-.76f*q.z+.17f*q.x,.65f+.61f*(q.y-g.ey.w+.49f)-.24f*q.x);
                    float3 line=maps[17].sample(mirror,focusUV,level(glod+.13f)).rgb;
                    float2 shardUV=float2(.267f+1.316f*q.z+.57f*q.x,.573f+.93f*(q.y-g.ey.w+.31f)-.51f*q.z);
                    float3 wedge=maps[16].sample(mirror,shardUV,level(glod)).rgb;
                    line=mix(line,wedge,.647f);
                    float3 vapor=maps[4].sample(mirror,focusUV*.93f,level(glod)).rgb;
                    float inclusion=fade(.143f,.56f,.76f*vapor.b+.66f*line.r);
                    float3 torch=float3(.494f,.074f,1.061f)*(.036f+.487f*fracture);
                    float3 flare=(line*line+.23f*sq(inclusion))*float3(.871f,.449f,1.26f);
                    glow+=J*(1-tr)*(spread*2.69f+.167f*ring)*(torch+flare*2.64f)*(.138f+1.18f*inclusion)*(.33f+1.79f*sq(sat(wedge.b+.19f*strata)));
                    float v=fade(.32f,.91f,warp+.14f*cloud);
                    float3 body=float3(.34f,.083f,.71f)*(.19f+.83f*v);
                    glow+=J*(1-tr)*body*(.157f*tip+.016f*layer)*(.36f+.92f*matrix+.23f*band);
                }
                if(blade){
                    float flash=fade(.23f,.67f,warp+.23f*band-.24f*strata);
                    float3 violetLight=float3(.471f,.11f,.83f)*(.01f+.107f*flash);
                    glow+=J*(1-tr)*violetLight*(.29f+.62f*backlit+.31f*band);
                }
                float3 inner=purples*field*field*channel;
                glow+=J*(1-tr)*inner*(.12f+1.42f*align+.71f*inc+.79f*backlit);
                radiance*=blade?.276f:.34f;
                offset*=blade?.41f:.29f;
                if(violet)tr*=exp(-ds*float3(.347f,.651f,.219f)*end);
            }
            float3 transmission=offset*offset*mix(color,WHITE,.55f);
            glow+=J*(1-tr)*(scatter*(den*.65f+.044f)*radiance+transmission*(.029f+.48f*den+.21f*align))*(1.f-.31f*small);
            J*=tr;
        }
        carry=J;
        p+=t*T;
        float3 outRay=refract(T,-next,1.f/eta);
        if(dot(outRay,outRay)>.01f){
            float transmit=1.f-fren(sat(dot(T,next)),1.f/eta);
            T=safeUnit(globalVector(g,outRay));
            if(violetHall&&!violet&&g.base.z>20.6f){
                carry*=float3(.27f,.24f,.21f);
                glow*=.48f;
            }
            glow+=carry*(capture(point,T)*.069f+color*.012f)*transmit*(violetHall?.068f:1.f);
            carry*=transmit;
            return {point+globalVector(g,p-start)*g.base.w,T,carry,outLight+glow,R,F};
        }
        T=reflect(T,next);
        p-=next*.000018f;
        if(peak(carry)<.015f)break;
    }
    return {point,R,float3(0),outLight+glow+color*carry*.059f,R,F};
}
