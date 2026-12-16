// 第一個投影對準太陽，其餘三個方向在同一個破口積分漫射天光。
// 每個投影的原點都落在實際洞緣附近，僅作座標基準。
inline float3 lightSlope(int i){
    return i==0?SUN:i==1?EDGE_RAY:i==2?WEST_RIM:EAST_RIM;
}
inline float3 skyCenter(){return SKYLIGHT+SUN*rimDepth();}
inline float3 skyDirection(float3 p){return safeUnit(skyCenter()-p);}
inline float3 skyBorder(float3 p){return safeUnit(skyCenter()+float3(-2.f,-1.f,-3.f)-p);}
constant float shaftWidth=38.f;
kernel void projectSun(constant uint& row [[buffer(0)]],instance_acceleration_structure tree [[buffer(1)]],
    texture2d_array<float,access::write> result [[texture(0)]],uint3 id [[thread_position_in_grid]]){
    id.y+=row;
    float2 q=((float2(id.xy)+.5f)/float(result.get_width())-.5f)*shaftWidth;
    float4 sum=0;
    for(int j=0;j<2;j++){
        float3 dir=lightSlope(j+2*int(id.z));
        float3 sample=skyCenter()+float3(q.x,0.f,q.y);
        float begin=(skylightDepth()-dot(sample-SKYLIGHT,SUN))/dot(dir,SUN);
        float3 p=sample+dir*begin;
        intersector<triangle_data,instancing> test;
        test.assume_geometry_type(geometry_type::triangle);
        test.force_opacity(forced_opacity::opaque);
        auto info=test.intersect(ray(p,-dir,.0001f,180.f),tree);
        float height=-17.f;
        if(info.type!=intersection_type::none)height=p.y-info.distance*dir.y;
        // 開口的形狀完全由山壁決定。高度超過岩緣的樣本視作遮蔽，避免 mip 混色漏光。
        float gate=fade(55.f,41.f,height);
        if(j)sum.zw=float2(gate,height*gate);
        else sum.xy=float2(gate,height*gate);
    }
    result.write(sum,id.xy,id.z);
}
// 除了積分體積光，天窗的方向投影也供晶簇、岩檯和水面查詢透入的日照。
inline float2 wellLight(float3 p,float footprint,texture2d_array<float> shafts,int layer=0){
    float2 result=0;
    for(int i=0;i<2;i++){
        int k=i+2*layer;
        float3 axis=lightSlope(k),anchor=skyCenter();
        float2 q=p.xz+axis.xz*(anchor.y-p.y)/axis.y-anchor.xz;
        if(any(abs(q)>shaftWidth*.48f))continue;
        float width=.033f+(k==0?.0053f:.032f)*max(0.f,anchor.y-p.y)+footprint;
        float mip=log2(width*float(shafts.get_width())/shaftWidth);
        float4 depth=shafts.sample(linearEdge,.5f+q/shaftWidth,layer,level(mip));
        float2 lum=i?depth.zw:depth.xy;
        float h=lum.y/max(lum.x,.001f);
        result[i]=lum.x*fade(-1.31f*width,.61f*width,p.y-h);
    }
    return result;
}
// 只有穿越上方真實破口且沒有命中岩石的射線能取樣洞外。天空在無限遠，
// 雲和日輪只隨觀察方向改變，不能跟著近處的洞頂平移。
inline float daylightExit(float3 o,float3 d){
    float angle=dot(d,SUN);
    if(d.y<=.04f||angle<=.11f||o.z<27.f)return -1.f;
    float t=dot(skyCenter()-o,SUN)/angle;
    float3 offset=o+d*t-skyCenter();
    // 只排除洞廳以外的未命中射線，實際輪廓與遠山均由幾何求交決定。
    if(t< -9.f||sq3(offset)>24.f*24.f)return -1.f;
    return max(t+3.7f/angle,.001f);
}
inline float3 skyLight(float3 o,float3 d){
    if(daylightExit(o,d)>0.f){
        float3 bright=float3(1.f,.814f,.58f);
        float3 dir=d/max(.089f,d.y);
        float2 q=dir.xz*float2(5.82f,4.74f)+float2(.351f,12.19f);
        float veil=fbm(q+1.23f*fbm(q.yx*.39f));
        float texture=fbm(q*3.83f-.61f*veil);
        float cloud=fade(.594f,.869f,.896f*veil+.373f*texture);
        float theta=length(d-SUN);
        float a=1.f/(1.f+248.f*theta*theta);
        float disk=fade(solarRadius()+.0005f,solarRadius()-.0005f,theta);
        float3 dome=mix(float3(.697f,.679f,.636f),float3(.016f,.156f,.467f),sat(d.y));
        float3 cover=float3(.813f,.897f,1.134f)*(.067f+1.302f*texture)+bright*(.41f+1.67f*a)*cloud;
        float3 air=mix(dome,cover,cloud);
        float sun=(1.f-.61f*cloud)*(.063f+1.41f*powr(a,1.31f)+6.12f*a*a+108.f*disk);
        return air+bright*sun;
    }
    float toward=max(dot(normalize(SUN),d),0.f);
    float key=powr(toward,42.f),solar=powr(toward,3400.f);
    float lid=fade(.08f,.42f,d.y)*fade(17,36,o.z+90*d.z);
    float3 sky=mix(float3(.025,.065,.098),COOL*(.092f+max(d.y,0.f)*.19f)+GOLD*(.51f*key+.72f*solar),lid);
    return mix(sky,float3(.006f,.014f,.021f),fade(34.f,53.f,o.z));
}
// 由天窗向光線方向投影。洞頂以外的直射光可見度另由 BVH 決定。
inline float2 projection(float3 p){
    return p.xz+SUN.xz*(SKYLIGHT.y-p.y)/SUN.y-SKYLIGHT.xz;
}
inline float beam(float2 u){
    float n=noise2(u*.48f);
    float a=dot(u,float2(.981f,.192f)),b=dot(u,float2(.844f,.536f));
    float strand=.78f*gauss((a+3.37f)*1.23f)+.67f*gauss((a-.29f)*.69f)+.81f*gauss((a-2.43f)*2.1f);
    float split=.46f*gauss((b+5.62f)*1.38f)+.42f*gauss((b-5.23f)*.73f)+.98f*gauss((b+1.86f)*1.94f);
    float hole=fade(1.37f,.24f,sq2(u*float2(.11f,.105f))+.27f*n);
    return hole*(.099f+strand+split)*(.47f+.94f*n);
}
inline float3 fill(float3 p){
    float small=fade(6,2,p.z),hall=fade(3,9,p.z)*fade(32,23,p.z);
    float violet=gauss(.135f*(p.z-17))*gauss((p.x+2)*.205f);
    return mix(float3(.044,.084,.119),float3(.015,.061,.072),small)+
       float3(.032,.062,.126)*hall+float3(.069,.021,.121)*violet;
}
inline float shimmer(float2 uv,float tm){
    // 兩組反相的波列投在淺灘上，水波移動時不會整張貼圖一起平移。
    float2 a=uv+float2(noise2(uv*.67+tm*.24),noise2(uv.yx*.81-tm*.25))*1.41f;
    int2 i=int2(floor(a));float2 q=fract(a);
    float u=12,v=12;
    for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
        int2 j=int2(x,y);float seed=chash(i+j);
        float2 o=float2(j)+.5f+.371f*sin(TAU*float2(seed,fract(seed*37.f))+tm*.83f);
        float h=sq2(o-q);
        v=min(v,max(h,u));u=min(u,h);
    }
    return exp(-27*(v-u))+.19f*exp(-4*(v-u));
}
// 帶水膜的岩面會在掠射角映出天窗和岩口。半角向量近似粗糙鏡面波瓣。
inline float gloss(float3 n,float3 l,float3 v,float rough){
    float nv=sat(dot(n,v)),nl=sat(dot(n,l));
    float3 h=safeUnit(l+v);
    float nh=sat(dot(h,n)),hv=sat(dot(v,h));
    float alpha=rough*rough,a2=alpha*alpha;
    float D=a2/max(1.e-7f,PI*sq((a2-1)*nh*nh+1));
    float G=2*nl/max(.0005f,nl*sqrt(a2+(1-a2)*nv*nv)+nv*sqrt(a2+(1-a2)*nl*nl));
    float F=.027f+.973f*powr(1-hv,5.f);
    return min(18.f,D*G*F*.25f);
}
// 同一條含鐵裂隙穿過鈣華、母岩與板晶。紋理連在世界座標的節理上，
// 密實的縫心遮蔽入射光，邊緣的氧化層仍會透出少許底色。
inline float2 ferricVein(float3 p,RockMaps maps,float lod){
    float mask=fade(.079f,.132f,p.x)*fade(.173f,.112f,p.z)*fade(.074f,.049f,p.y)*fade(-.012f,.002f,p.y);
    if(mask<.001f)return 0.f;
    float2 uv=float2(p.x-.39f*p.y+.097f*p.z,p.y+.27f*p.z);
    float3 grain=maps[21].sample(mirror,uv*19.7f+.742f,level(lod)).rgb;
    float3 matrix=maps[8].sample(mirror,uv*31.f+.318f,level(lod+.41f)).rgb;
    float dust=fade(.16f,.639f,.397f*grain.r+.81f*matrix.g-.16f*matrix.b);
    float fault=.00671f*(dust-.53f)+.0041f*(matrix.r-.293f)+.00076f*sin(1091.f*uv.y);
    float a=abs(p.x-.1332f-.398f*p.y+fault+.047f*(p.z-.052f));
    float b=abs(p.x-.1455f-.416f*p.y-.812f*fault+.104f*(p.z-.075f));
    float c=abs(p.x-.1598f-.212f*p.y+.78f*fault+.098f*(p.z-.094f));
    float dist=min(min(a+abs(p.z-.052f)*.21f,b+abs(p.z-.075f)*.17f),c+abs(p.z-.094f)*.092f);
    float stain=gauss(dist/(.0043f+.0038f*dust))*(.211f+.761f*dust+.44f*matrix.r);
    float core=gauss(dist/(.00076f+.0021f*dust))*(.63f+.77f*matrix.r);
    return mask*saturate(float2(stain,core));
}
struct RockSample {float3 radiance,normal,diffuse;float reflection,roughness;};
inline RockSample wetRock(float3 p,Hit h,float3 d,float tm,float footprint,
    RockMaps maps){
    float3 n=oriented(h.n,d);

    float small=fade(5,1,p.z),hall=fade(4,9,p.z)*fade(33,24,p.z),lake=fade(25,36,p.z);
    float scale=mix(.19f,1.86f,small);
    float3 a=p*scale;
    float3 weights=powr(abs(n),float3(5.f));
    weights/=dot(weights,WHITE)+.0001f;
    float mip=clamp(log2(max(footprint*scale*3300.f,.65f)),0.f,11.f);
    float2 ux=a.zy+float2(.57,.17),uy=a.xz,uz=a.xy+float2(.21,.39);
    float3 pigment=maps[0].sample(tiled,ux,level(mip)).rgb*weights.x+
                   maps[0].sample(tiled,uy,level(mip)).rgb*weights.y+
                   maps[0].sample(tiled,uz,level(mip)).rgb*weights.z;
    float2 nx=maps[1].sample(tiled,ux,level(mip)).xy*2-1;
    float2 ny=maps[1].sample(tiled,uy,level(mip)).xy*2-1;
    float2 nz=maps[1].sample(tiled,uz,level(mip)).xy*2-1;
    float3 dn=float3(0,nx.y,nx.x)*weights.x+float3(ny.x,0,ny.y)*weights.y+float3(nz,0)*weights.z;
    float2 roughUV=weights.x>weights.y&&weights.x>weights.z?ux:(weights.z>weights.y?uz:uy);
    float2 arm=maps[2].sample(tiled,roughUV,level(max(0.f,mip-1))).xy;
    // 同一塊岩石混合公尺級層理和近距離的碎裂石灰岩，三軸貼圖沿世界座標連續取樣。
    float2 seam=float2(a.x+a.z*.52f,.72f*a.y+a.x*.14f);
    float2 stoneUV=roughUV*1.76f+float2(.137f*seam.x,.213f*seam.y);
    float3 cal=maps[7].sample(mirror,stoneUV,level(max(0.f,mip-.94f))).rgb;
    float3 fault=maps[7].sample(mirror,stoneUV*.39f,level(max(0.f,mip-2.26f))).rgb;
    float band=fade(.092f,.47f,luma(fault));
    pigment=mix(pigment,cal*(.62f+.84f*band),.71f);
    float rockScale=mix(.64f,4.3f,small);
    float2 ridgeUV=float2(.59f*p.x+.38f*p.z+.14f*p.y,.47f*p.y+.41f*p.z-.11f*p.x);
    float depthLod=clamp(log2(max(1.f,footprint*869.f)),0.f,10.f);
    float2 dx=float2(exp2(depthLod)*.00082f,0);
    float z0=maps[9].sample(mirror,ridgeUV,level(depthLod)).r;
    float z1=maps[9].sample(mirror,ridgeUV+dx.xy,level(depthLod)).r;
    float z2=maps[9].sample(mirror,ridgeUV+dx.yx,level(depthLod)).r;
    float3 grad=float3(.59f,.14f,.38f)*(z1-z0)+float3(-.11f,.47f,.41f)*(z2-z0);
    dn-=4.51f*(grad-dot(n,grad)*n);
    float3 host=maps[8].sample(mirror,ridgeUV*rockScale*1.66f,level(depthLod+.4f)).rgb;
    float deposit=fade(.62f,.17f,abs(p.y))*.19f+.14f*fade(.21f,.57f,luma(host));
    if(h.kind==5)deposit=1.f;
    pigment=mix(pigment,host,deposit)*(.68f+.66f*z0);
    float2 radial=float2(p.x,p.z-80.f);
    float wallFar=fade(28,46,length(radial))*fade(29,44,p.z)*fade(.26f,4.61f,p.y);
    float2 pano=float2(.51f+atan2(radial.x,radial.y)*.295f,.93f-p.y*.0176f);
    float3 gallery=maps[10].sample(mirror,pano,level(max(0.f,depthLod-5.f))).rgb;
    pigment=mix(pigment,gallery*mix(.56f,1.5f,band),wallFar*.82f);
    // 以米為單位的斷面，在岩塊的接縫附近仍保留規模一致的節理和礦脈。
    float stony=fade(3.2f,7.2f,p.z)*float(h.kind==0||h.kind==1||h.kind==3||h.kind==7||h.kind==13||h.kind==14||h.kind==10||h.kind==12||h.kind==17||h.kind==20);
    float3 schist=0;
    if(stony>.001f){
        float m=max(0.f,mip-1.14f);
        float3 b=p*float3(.135f,.18f,.13f)+float3(.12f,.47f,.27f)+.052f*noise2(a.xz);
        schist=maps[14].sample(mirror,float2(b.z,-b.y),level(m)).rgb*weights.x+
               maps[14].sample(mirror,float2(b.x,b.z),level(m)).rgb*weights.y+
               maps[14].sample(mirror,float2(b.x,-b.y),level(m)).rgb*weights.z;
        pigment=mix(pigment,schist*1.23f,stony*.89f);
    }
    float3 trav=0;
    float bank=0,shelf=0;
    if(h.kind==6||h.kind==9||h.kind==19){
        bank=dot(p.xz-float2(shoreX(),shoreZ()),float2(alongX(),alongZ()));
        shelf=p.x>4.f?lipHeight(bank)-p.y:2.27f-p.y;
        // 下層承水池離上游岩唇有十餘公尺。受濕的石灰華需沿小池自己的水線著色。
        if(h.kind==6&&bank>-.7f&&bank<18.f&&p.z>91.f){
            float across=dot(p.xz-float2(shoreX(),shoreZ()),float2(alongZ(),-alongX()));
            float edge=fade(2.74f,.7f,abs(across-basinEdge(bank)))*fade(4.17f,3.17f,p.y);
            float foot=fade(.78f,5.23f,bank)*fade(10.43f,7.87f,bank);
            float trace=fade(7.64f,4.1f,across-basinEdge(bank))*fade(-1.f,1.f,across-basinEdge(bank));
            shelf=mix(shelf,basinHeight(bank)-p.y,max(edge,foot*trace)*fade(.21f,3.91f,bank));
        }
        if(h.kind==19)shelf=h.tone;
        if(p.x<1.f&&p.z<113.f)bank=p.z+.513f*p.x+.079f*p.y;
        float2 u=float2(bank*.0374f+.012f*p.y,.031f+.101f*shelf);
        if(h.kind==19)u=float2(.051f*bank+.016f*p.y,.078f+.178f*shelf);
        u+=.027f*float2(noise2(p.xz*.35f),noise2(p.xz*.73f));
        trav=maps[13].sample(mirror,u,level(max(0.f,depthLod-3.46f))).rgb;
        pigment=mix(pigment,trav,.94f);
    }
    float3 color=powr(max(pigment,.03f),float3(2.11f));
    float2 detailUv=float2(a.x+.43f*a.z,a.y+.71f*a.z);
    float detail=maps[3].sample(tiled,4.32f*detailUv,level(mip+1.f)).r;
    float grain=fbm(.65f*detailUv+.5f*detail);
    float ochre=fade(.44f,.79f,grain+.06f*pigment.x);
    float3 tint=mix(float3(.402,.516,.568),float3(.89,.574,.342),ochre*.85f);
    if(h.kind==1)tint=mix(float3(.576,.514,.389),float3(1.25,.784,.413),grain);
    if(h.kind==3)tint*=float3(.56,.64,.66);
    if(h.kind==5)tint=mix(float3(1.17,.89,.73),float3(1.25,1.48,1.62),fade(.21f,.55f,luma(host)));
    if(h.kind==4)tint=float3(1.7,1.7,1.79);
    if(h.kind==6||h.kind==7)tint=float3(1.02f,.97f,.94f);
    float wet=fade(.26,.68,.49f*grain+.34f*band+.24f*luma(cal)+.17f*fade(1.3f,0,p.y)+.18f*float(h.kind==1));
    float ao=clamp(h.lum.x*1.48f-.31f,.07f,1.f);
    float cavity=mix(.43f,1.28f,arm.x)*(.38f+1.38f*detail);
    float3 albedo=(color+.012f)*tint*cavity*(h.kind==19||h.kind==9?1.f:h.tone)*(1-.39f*wet);
    float3 N=safeUnit(n+dn*mix(1.f,.69f,wet));
    float3 polish=safeUnit(n+dn*(.45f+.51f*band+.37f*detail));
    float3 L=regionKey(p),R=reflect(d,N);
    float3 ambient=fill(p)*(.41f+1.6f*h.lum.y+.46f*N.y);
    float3 cold=COOL*.9f+AMETHYST*hall*.24f;
    float3 window=mix(cold,GOLD,lake);
    float pool=beam(projection(p));
    float strength=lake*(.14f+pool*(3.1f+8.1f*h.lum.z)+.93f*h.lum.z)+
        (1-lake)*(.086f+.39f*h.lum.z)*(1-.39f*small);
    float lamp=gauss((p.x-5.73f)*.24f)*gauss((p.z-19)*.19f);
    float coolPool=gauss((p.x+3.2f)*.21f)*gauss((p.z-13)*.22f);
    float3 zone=safeUnit(float3(1,18,13)-p);
    ambient+=hall*(lamp*COOL*.47f+coolPool*AMETHYST*.36f)*sat(dot(zone,N));
    ambient+=gauss((p.z-29.f)*.35f)*gauss((p.x-7.22f)*.34f)*GOLD*.46f*sat(dot(N,normalize(float3(1,1,1))));
    float key=sat(dot(N,L));
    float3 sideDir=safeUnit(float3(.74,.61,-.24));
    float side=fade(.34f,1.f,dot(sideDir,N));
    float3 lit=ambient+window*strength*key+side*COOL*.19f;
    float waterLight=exp(-max(0.f,p.y)*.67f);
    float blue=gauss((p.z-78)*.051f)*gauss((p.x-2)*.062f);
    float3 causticTint=mix(float3(.014,.135,.204),ICE,blue);
    lit+=causticTint*waterLight*(.13f+.54f*sat(-N.y));
    if(p.y<.38f){
        float2 uv=(p.xz+p.y*float2(.38,.24))*mix(.8f,8.1f,small);
        float pattern=shimmer(uv,tm)*.76f+shimmer(uv*1.31f+2.4f,tm*.88f);
        float spot=gauss((p.x-.18f)*3.8f)*small*mix(.011f,.46f,fade(.47,1.07,p.z));
        lit+=(float3(.54f,.96f,1.f)+spot*float3(1.4,.52,.06))*(.38f+3.f*pattern)*
             (.012f+blue*1.1f+spot)*fade(-11,.18f,p.y)*fade(.38f,-.28f,p.y);
    }
    float specPow=mix(22.f,233.f,wet)*mix(1.f,.45f,arm.y);
    float glint=powr(sat(dot(L,R)),specPow);
    float skyLobe=powr(sat(dot(sideDir,R)),17.f)+.37f*powr(sat(R.y),5.f);
    float fresnel=.054f+.57f*powr(1-sat(dot(N,-d)),5.f);
    float3 highlight=(window*strength*glint*(.46f+4.7f*wet)+COOL*skyLobe*(.28f+.98f*wet))*fresnel;
    float3 c=albedo*max(lit,.012f)*ao+highlight*ao;
    float flank=fade(19.f,51.f,length(p.xz-float2(0,80)))*lake;
    if(h.kind!=6&&h.kind!=9){
        float3 ice=gallery*gallery*float3(.52f,.76f,.89f);
        float wetWall=.24f+.53f*sat(dot(N,normalize(float3(-.62f,.72f,.23f))))+.53f*sat(N.y);
        float jagged=fade(.24f,.73f,fbm(.093f*p.xy+.036f*p.z))*.59f+.56f;
        c+=max(wallFar,flank*.56f)*ice*wetWall*ao*jagged;
    }
    if(stony>.001f){
        float3 high=safeUnit(float3(-18.f,19.f,98.f)-p);
        float sheen=gloss(polish,high,-d,.21f+.13f*arm.y);
        float deposit=gauss((p.z-80.f)*.073f)*gauss(p.x*.063f);
        float shine=gauss((p.x+16)*.047f)*gauss((p.z-64)*.042f);
        float wetFace=fade(-.25f,.37f,p.y)*(.37f+.93f*sat(dot(N,high))+.53f*sat(N.y));
        float3 khaki=mix(float3(.48f,.79f,1.f),float3(1.14f,.85f,.52f),sat(.73f*deposit+.79f*shine));
        c+=stony*ao*khaki*(schist*schist*(.13f+.62f*deposit+.52f*shine)*wetFace+
                            sheen*(.27f+.97f*deposit)*(.28f+.73f*wet)*.24f);
    }
    if(h.kind==6){
        float top=fade(9.f,.1f,shelf);
        float wetShade=fade(.2f,.93f,noise2(float2(bank*.71f, .039f*p.y))*.68f+.54f*luma(trav));
        float3 key=skyDirection(p);
        float3 sky=safeUnit(float3(17.f,42.f,89.f)-p);
        float3 irradiance=mix(float3(.14f,.24f,.37f),float3(.86f,.62f,.39f),top*.57f);
        float3 soft=mix(COOL,GOLD,top)*(.09f+.42f*top);
        float topLight=.47f+.76f*sat(dot(N,key))+.86f*sat(N.y);
        float3 step=trav*trav*irradiance*topLight*(.38f+wetShade);
        float glints=.22f*gloss(polish,key,-d,.28f)+.23f*gloss(polish,sky,-d,.29f);
        c=c*.36f+ao*(step+soft*glints*wetShade);
        c+=GOLD*gauss(shelf*1.72f)*powr(trav,float3(3))*.24f;
        if(p.x<4.f)c=mix(c*.31f,c*float3(.73f,.91f,1.19f),fade(.1f,.84f,sky.y))*(.37f+.83f*grain);
        if(p.x>4.f)c*=mix(float3(.57f,.71f,.92f),float3(.91f,.87f,.83f),wetShade);
        if(bank>6.f&&bank<17.f&&p.z>91.f&&p.y<3.42f){
            float rim=fade(3.51f,.31f,shelf)*fade(.43f,1.36f,p.y);
            float groove=fbm(float2(4.31f*bank,.73f*p.y)+.47f*grain);
            float tide=fbm(float2(11.7f*bank,1.23f*p.y+.896f*tm)+1.94f*groove);
            float3 mineral=mix(float3(.313f,.574f,.681f),float3(.767f,.636f,.504f),groove);
            float shade=fade(7.31f,10.26f,bank)*fade(16.91f,15.36f,bank);
            c*=mix(float3(1),float3(.236f,.364f,.447f),shade*.91f);
            c+=rim*mineral*(.094f+.947f*sq(tide))*(.31f+1.31f*trav*trav)*(.064f+.258f*sat(dot(polish,key)));
        }
    }
    if(h.kind==19){
        float fallDepth=shelf;
        float3 key=skyDirection(p);
        float3 sky=safeUnit(float3(22.1f,51.3f,111.35f)-p);
        float3 side=safeUnit(float3(18.2f,22.8f,61.3f)-p);
        float sideLight=sat(dot(N,key)),top=sat(N.y);
        float clouds=fbm(float2(.216f*bank,.16f*p.z+.18f*p.y));
        float tide=fbm(float2(bank*3.63f+.17f*grain,shelf*.247f+.12f*grain));
        float encrust=fade(.27f,.63f,tide+.37f*luma(trav));
        float recent=gauss(max(0.f,fallDepth)*.61f);
        float edge=gauss((fallDepth-.04f)*5.13f);
        float3 calcite=mix(float3(.49f,.61f,.71f),float3(1.11f,.83f,.491f),fade(.31f,.78f,tide));
        float3 base=mix(trav,cal,.19f*grain);
        float3 ice=mix(float3(.18f,.39f,.56f),float3(.76f,.88f,1.f),tide);
        float3 crust=base*base*calcite*(.33f+.71f*encrust+.54f*clouds);
        float3 shine=GOLD*(.73f*gloss(polish,key,-d,.187f+.123f*arm.y))+
            ice*(.54f*gloss(polish,sky,-d,.223f)+.31f*gloss(polish,side,-d,.231f));
        float depth=fade(4.43f,.18f,fallDepth);
        float water=fade(.41f,.73f,tide+.171f*detail);
        float3 glimmer=gauss((fallDepth+.12f)*6.1f)*mix(ice,GOLD,.49f)*(.54f+.81f*grain);
        float3 sunlight=GOLD*(.16f+.98f*clouds)*(.56f+1.f*recent)*(1.31f*sideLight+1.21f*top);
        float3 diffuse=crust*(sunlight+ice*(.127f+.73f*depth)*(.29f+.83f*sat(dot(side,N))));
        diffuse+=glimmer*(.078f+.19f*water)*(.23f+.7f*top);
        float3 sienna=float3(.756f,.51f,.282f);
        float3 stripe=powr(max(float3(.031f),trav),float3(2.39f))*(.14f+.67f*sat(tide));
        c=c*.213f+(.17f+.83f*ao)*(diffuse+shine*(.18f+1.12f*water+.39f*edge));
        c+=depth*(.36f+.71f*sideLight)*stripe*(sienna+ice*.31f)*(.41f+.75f*clouds);
        c+=ice*sq(encrust)*(.092f*edge+.017f*recent)*(.29f+.71f*top);
        if(p.x>7.4f&&p.z>63.f){
            // 滲水沿同一道鈣華溝下行。水量小時只留下受光的濕邊。
            float groove=fbm(float2(bank*5.41f,.173f*p.y)+.243f*clouds);
            float vein=fbm(float2(bank*9.71f+.27f*tide,p.y*.564f+.62f*groove));
            float fallTime=spillAge(max(fallDepth,0.f));
            float2 st=float2(.536f*bank+.112f*groove,-1.01f*(tm-fallTime));
            float wetness=maps[19].sample(mirror,st,level(max(.0f,depthLod-1.1f))).r;
            float clear=fade(.376f,.696f,.56f*groove+.414f*vein+.266f*water);
            float skim=fade(.108f,.713f,wetness+.213f*vein);
            float curl=gauss((fallDepth-.033f-.046f*groove)*17.21f);
            float under=fade(4.64f,.17f,fallDepth)*fade(-.03f,.14f,fallDepth);
            float arc=gauss((fallDepth-.218f)*2.1f);
            float rill=fade(.47f,.81f,.53f*vein+.31f*groove+.23f*tide+.097f*wetness);
            float3 minerals=mix(float3(.94f,.786f,.543f),float3(.577f,.754f,.913f),clear);
            float3 streak=minerals*(.097f+.618f*clear+.661f*wetness)*(.46f+.81f*encrust);
            float coverage=sat(.23f+.97f*ao)*(.26f+.67f*top+.53f*sideLight);
            c+=streak*(.493f*curl+.097f*arc)*coverage;
            c+=streak*under*(.166f*sq(clear)+.417f*skim+.183f)*rill*(.691f+.421f*grain);
            // 逆光只勾亮受水磨蝕的外緣，退到第二層的池面接收藍色散射。
            float high=fade(12.f,24.f,p.y);
            float facing=fade(.137f,.67f,sideLight+.31f*water);
            float specular=powr(sat(dot(polish,safeUnit(SUN-d))),112.f);
            c*=float3(.67f,.76f,.819f)*(.67f+.39f*facing+.113f*top-.24f*high);
            c+=float3(.053f,.103f,.139f)*ao*(.082f+.531f*top+.093f*recent)*(.41f+.67f*water);
            c+=GOLD*specular*(.131f+1.171f*water)*(.61f+.78f*edge);
        }
        if(p.x<-.51f&&p.z<112.f){
            float3 key=SUN;
            float3 reflected=safeUnit(float3(-5.716f,23.61f,82.43f)-p);
            float shelf=gauss((p.z-64.f)*.113f)+.37f*gauss((p.z-99.4f)*.071f);
            float3 sun=float3(1.233f,.829f,.456f)*(.218f+.933f*shelf)*(.196f+.76f*clouds+.593f*grain);
            float glaze=2.73f*gloss(polish,key,-d,.157f+.081f*arm.y)+1.38f*gloss(N,reflected,-d,.23f);
            float shine=powr(sat(dot(reflect(d,polish),key)),15.f);
            float3 milk=sun*(.147f+.391f*sq(tide))*gauss((fallDepth-.093f)*5.33f);
            float3 curled=milk*(.48f+sq(top)+1.66f*sideLight)+sun*(glaze+.34f*shine);
            c=c*(.22f+.15f*grain)*float3(.87f,1.09f,1.34f)+curled*(.33f+.46f*ao);
            c+=sun*base*base*(.076f+.36f*top+.31f*water)*(.21f+edge);
            float moss=sat(.16f+.72f*clouds+.41f*grain);
            c+=float3(.187f,.38f,.417f)*base*base*(.24f+.81f*moss)*(.22f+.67f*top);
            c+=sun*(.21f+.91f*water)*sq(edge)*(.27f+1.3f*encrust)*(.53f+.79f*sideLight);
            float rim=gauss((fallDepth-.054f)*13.21f)*(.34f+.89f*water+.56f*top);
            float glossLine=powr(sat(dot(reflect(d,polish),reflected)),28.f)*(.43f+1.08f*top);
            c+=sun*(.24f*rim+.384f*glossLine)*(.34f+1.9f*sq(sideLight)+.41f*water);
            float brooks=fade(.22f,.769f,.73f*clouds+.27f*grain+.17f*encrust);
            c*=.334f+.676f*brooks;
            c+=GOLD*sun*powr(sat(dot(polish,safeUnit(key-d))),137.f)*(.61f+2.13f*brooks);
            c+=float3(.023f,.051f,.061f)*ao*(.21f+encrust+.47f*top);
            // 西岸遠端的末階已收進岩簷內，只受冷色的散射光。
            float shade=fade(-28.14f,-32.14f,p.x)*fade(87.6f,91.27f,p.z)*fade(97.41f,93.8f,p.z);
            c=mix(c,ice*crust*(.014f+.247f*top)+.063f*c,shade);
        }
    }
    if(h.kind==9){
        float2 q=p.xz*.72f;
        float2 rip=float2(2.3f*bank,7.23f*dot(p.xz,float2(alongZ(),-alongX()))-2.26f*tm);
        float r=fbm(q*.48f+tm*.16f);
        float foam=fbm(rip+1.67f*fbm(q));
        float3 sheen=mix(float3(.003,.021,.028),float3(.033,.135,.142),r);
        float3 incident=GOLD*powr(sat(foam),9.9f)*(.17f+1.31f*r);
        float glint=powr(sat(foam),7.13f);
        float reflective=fade(.02f,.32f,-d.y);
        c=(sheen*(.24f+.46f*ao+.27f*reflective)+incident+glint*COOL*.26f);
        if(p.x<-.51f&&p.z<112.f){
            float3 q=SUN;
            float spark=powr(sat(dot(reflect(d,safeUnit(n+.074f*dn)),q)),29.f);
            float hair=powr(sat(r+.341f*foam),6.f);
            float fog=gauss((p.z-65.f)*.091f);
            float light=.2f+1.3f*fade(.23f,.737f,.73f*foam+.42f*grain+.15f*detail);
            c=.48f*c+float3(.016f,.043f,.044f)*(.36f+foam);
            c+=GOLD*(.22f+.91f*fog)*(.184f*r+hair*.079f+.583f*spark)*light;
            float blip=powr(sat(fbm(p.xz*8.13f-tm*.471f)),7.3f);
            c+=float3(.52f,.61f,.583f)*(.034f+.71f*blip)*(.13f+.68f*fog+.31f*light);
        }
        c*=fade(.47f,.88f,sat(N.y));
        polish=safeUnit(n+.12f*dn);
    }
    if(h.kind==13){
        float3 key=safeUnit(float3(-9.73f,13.71f,75.77f)-p);
        float3 fill=safeUnit(float3(2.19f,7.1f,76.41f)-p);
        float2 uv=float2((p.x+.52f*p.z)*.074f,.19f-p.y*.211f+.11f*p.z);
        float3 ore=maps[13].sample(mirror,uv,level(max(0.f,mip-1.38f))).rgb;
        float bronze=fade(.23f,.64f,noise2(uv*5.46f)+.16f*noise2(uv*17.2f));
        float3 mixed=mix(schist*.71f,ore*.76f,bronze*.51f);
        float slick=gloss(polish,key,-d,.196f+.091f*arm.y);
        float streak=gloss(polish,fill,-d,.21f);
        float flash=powr(sat(dot(reflect(d,polish),key)),15.f);
        float skylight=sat(dot(N,key)),sky=fade(-.34f,.81f,polish.y);
        float channel=gauss((p.x+5.3f-.31f*(p.z-73.f))*.239f);
        float run=gauss((p.x-1.76f)*.37f);
        float cold=fade(-3.9f,2.4f,p.x);
        float3 sheen=GOLD*(.78f+.83f*channel)*(1.31f*slick+.22f*flash)+COOL*(.36f+.61f*run)*streak;
        float3 diffuse=GOLD*(.11f+channel*.83f)*(.27f+.78f*skylight+.96f*sky)+
                       float3(.46f,.84f,1.f)*(.21f+.73f*run+.14f*cold)*(.23f+.83f*sky);
        c=.29f*c+ao*(sheen*(.13f+.87f*wet)+mixed*mixed*diffuse);
        c+=powr(ore,float3(4.2f))*(.11f+.46f*channel)*gauss((p.y-1.68f)*.98f)*GOLD;
        c*=fade(-.26f,.28f,p.y);
    }
    if(h.kind==20){
        // 泉口後面的暖光經水膜反射，迎光的棱線與背光面需要拉開反差。
        float3 key=safeUnit(float3(-12.16f,12.38f,90.43f)-p);
        float3 ca=safeUnit(float3(-7.63f,5.4f,75.4f)-p);
        float3 cold=safeUnit(float3(1.7f,6.1f,78.79f)-p);
        float2 uv=float2(.066f*(p.x+.31f*p.z),.246f-.202f*p.y+.053f*p.z);
        float3 lime=maps[13].sample(mirror,uv,level(max(.0f,mip-1.67f))).rgb;
        float3 vein=maps[14].sample(mirror,uv*float2(.83f,.46f)+.23f,level(max(.0f,mip-1.72f))).rgb;
        float ochre=fade(.31f,.72f,noise2(p.xz*.71f+.11f*grain)+.17f*fbm(.46f*p.xz+.71f*p.y));
        float3 rock=mix(vein,lime,.51f*ochre);
        float groove=fbm(float2(p.x*2.16f+.031f*p.y,.41f*p.z-.17f*p.y));
        float glaze=fade(.22f,.721f,.63f*groove+.39f*wet);
        float damp=fade(.06f,.37f,p.y);
        float slope=sat(dot(N,key));
        float rise=fade(.61f,3.06f,p.y);
        float west=gauss((p.x+8.31f-.27f*(p.z-73.04f))*.29f);
        float east=gauss((p.x+2.34f)*.46f);
        float3 honey=float3(1.26f,.788f,.367f);
        float3 sky=honey*(.113f+1.24f*west+.63f*east)*(.039f+.78f*slope+.27f*rise);
        float3 dusk=float3(.237f,.429f,.613f)*(.117f+.63f*sat(dot(N,cold))+.38f*sat(N.y));
        float skin=gloss(polish,key,-d,.183f+.096f*arm.y);
        float shine=gloss(N,ca,-d,.214f+.101f*arm.y);
        float silver=gloss(polish,cold,-d,.267f+.06f*arm.y);
        float broad=powr(sat(dot(R,key)),10.f)+powr(sat(dot(R,ca)),19.f);
        float3 fresh=COOL*silver*(.24f+.79f*east)+honey*(.31f+2.72f*west)*(.94f*skin+.36f*shine+.21f*broad);
        float3 reflective=fresh*(.19f+.69f*glaze+.28f*grain);
        float3 bands=mix(float3(.42f,.57f,.71f),honey,sat(.31f+.44f*grain+.51f*west));
        float3 dampRock=mix(rock*rock,.23f*schist*schist+.84f*lime*lime,.43f);
        float seep=powr(sat(groove*.88f+.47f*grain),3.31f);
        float3 rim=bands*seep*(.091f+.197f*glaze)*(.316f+.61f*rise);
        float crease=fbm(float2(.443f*p.x+.716f*p.z,.39f*p.y+.173f*p.x)+.19f*grain);
        float outcrop=fade(.393f,.69f,crease+.31f*grain-.16f*groove);
        float fissure=fade(.084f,.426f,crease+.49f*grain-.41f*ochre);
        float facet=fade(.06f,.74f,.73f*slope+.46f*sat(polish.y)+.13f*glaze);
        float3 band=GOLD*west*(.164f+.88f*sq(facet))*powr(rock, float3(1.71f))*(.28f+.62f*outcrop);
        reflective+=band+GOLD*glaze*(.44f+1.71f*sq(west))*(.23f*skin+.34f*shine);
        dampRock*=mix(float3(.32f,.43f,.57f),float3(.89f,.79f,.66f),outcrop);
        rim*=.28f+.91f*fissure;
        c=.241f*c+(.23f+.77f*ao)*(dampRock*(sky+dusk)*(.68f+.61f*grain)+reflective+rim);
        c*=(.38f+.62f*damp)*(.34f+.49f*fissure+.17f*facet);
        albedo=rock*rock*float3(.83f,.64f,.47f);
    }
    if(h.kind==21)c=float3(.024f,.036f,.047f);
    if(h.kind==17&&p.z>42.f&&p.x<-4.f){
        float3 key=SUN;
        float3 bounce=safeUnit(float3(4.3f,7.61f,78.47f)-p);
        float2 uv=float2(.21f*p.x+.17f*p.z,.24f*p.y+.087f*p.z);
        float3 basalt=maps[14].sample(mirror,uv,level(max(0.f,mip-1.63f))).rgb;
        float3 coat=maps[7].sample(mirror,uv*1.47f+.23f,level(max(0.f,mip-1.17f))).rgb;
        float edge=fade(.4f,.157f,sat(dot(N,-d)));
        float glint=gloss(polish,key,-d,.137f+.126f*arm.y);
        float silver=gloss(N,bounce,-d,.187f+.134f*arm.y);
        float warm=powr(sat(dot(reflect(d,N),key)),14.1f);
        float crust=fade(.17f,.78f,.71f*coat.g+.41f*grain+.31f*basalt.r);
        float3 day=GOLD*(.23f+.66f*crust)*(1.17f*glint+.23f*warm+.041f*edge);
        float3 night=COOL*(.067f+.48f*crust)*(silver+.019f*edge);
        float3 chalk=basalt*basalt*.91f+coat*coat*.141f;
        float3 lambert=GOLD*.34f*sat(dot(N,key))+COOL*(.117f+.31f*sat(dot(N,bounce)));
        float shore=sat(.59f+grain)*gauss((p.z-56.61f)*.071f);
        float3 glaze=GOLD*(.11f*glint+.031f*warm+.027f*edge);
        c=.047f*c+(.19f+.84f*ao)*(day+night+chalk*lambert*(.57f+1.32f*grain));
        c+=shore*(.068f*COOL*basalt+glaze+float3(.32f,.188f,.086f)*crust*sq(sat(dot(N,key))));
    }
    if((h.kind==13||h.kind==20)&&p.z>65.f){
        // 斜射的光沿左側石階反射，水邊的薄光映出石階的背面。
        float3 sun=skyDirection(p);
        float3 bed=safeUnit(float3(-10.73f,-1.04f,70.84f)-p);
        float side=gauss((p.x+8.39f-.61f*p.y)*.41f)*gauss((p.z-72.36f)*.26f);
        float gleam=gloss(polish,sun,-d,.29f+.12f*arm.y);
        float haze=powr(sat(dot(polish,sun)),2.76f);
        float seam=powr(sat(dot(polish,bed)),4.18f);
        float celadon=fbm(.747f*p.xz-.34f*p.y);
        float pearl=fade(.26f,.73f,celadon*.59f+.32f*detail+.18f*grain);
        float3 light=float3(1.f,.677f,.326f)*(.097f+.421f*pearl);
        c+=side*light*(.29f+.76f*ao)*(.073f+.84f*haze+1.83f*gleam+.461f*seam)*fade(.087f,.73f,p.y);
        // 岩階中溢流的亮邊只在朝向洞口的坡面出現，水膜反光跨越晶島和岩架邊界。
        float pool=gauss((p.z-72.86f-.37f*p.y)*.273f);
        float swath=gauss((p.x+7.82f-.71f*p.y-.51f*(p.z-72.f))*.391f);
        float3 ridge=skyBorder(p);
        float3 west=SUN;
        float3 halfR=safeUnit(ridge-d),halfW=safeUnit(west-d);
        float sheen=powr(sat(dot(polish,halfW)),104.f)+.56f*powr(sat(dot(polish,halfR)),197.f);
        float edge=powr(sat(dot(N,halfW)),37.f);
        float up=fade(.387f,.83f,-d.y);
        float seamWet=fade(.36f,.733f,.41f*celadon+.53f*grain+.21f*detail);
        float surface=(.161f+.971f*seamWet+.51f*pearl)*(.11f+.87f*wet+.46f*ao);
        float lightCone=swath*pool*(.21f+.81f*up)*fade(-.14f,.381f,p.y);
        float flash=(.091f+.76f*edge+3.47f*sheen)*(.11f+.79f*sat(dot(polish,west)));
        float film=gloss(polish,ridge,-d,.168f+.051f*arm.y);
        c+=float3(1.61f,.969f,.446f)*surface*lightCone*(1.47f*flash+.89f*film);
    }
    if(h.kind==14){
        float2 uv=(p.xz+p.y*float2(.54f,.08f))*.79f;
        float pool=gauss((p.z-63.f)*.073f);
        float core=gauss((p.x-9.21f+.38f*(p.z-63.f))*.197f);
        float strength=(.29f+.76f*pool)*(.17f+.86f*core);
        float3 lamp=-refract(-SUN,float3(0.f,1.f,0.f),.7502f);
        float horizon=sat(dot(N,lamp));
        float fleck=shimmer(uv,tm)+.36f*shimmer(.59f*uv+17.f,tm*.91f);
        float3 rock=schist*schist;
        float silt=fade(.24f,.69f,fbm(.251f*p.xz+p.y*.07f)+.28f*grain);
        float3 tint=mix(float3(.052f,.679f,.658f),float3(.58f,.911f,.59f),silt*horizon);
        c=.18f*c+tint*strength*(rock+.019f)*ao*(.119f+.88f*horizon)*(.41f+2.46f*fleck);
    }
    if(h.kind==15){
        float2 uv=float2(.61f+.041f*p.x-.023f*(p.z-24.f),.94f-p.y*.031f);
        float3 flute=maps[10].sample(mirror,uv,level(max(0.f,mip-3.14f))).rgb;
        float3 key=safeUnit(float3(1.26f,21.2f,21.86f)-p);
        float3 rim=safeUnit(float3(8.f,9.14f,21.88f)-p);
        float t=fade(-.22f,.94f,dot(N,key));
        float g=fade(.34f,.77f,grain+.19f*luma(flute));
        float3 silver=float3(.72f,.81f,.91f);
        float glint=gloss(polish,key,-d,.253f+.061f*arm.y);
        float run=gauss((p.x-6.13f)*.37f)*gauss((p.y-11.46f)*.161f);
        float top=gauss((p.x-1.43f)*.097f)*gauss((p.y-19.f)*.172f);
        float wash=gauss((p.x+4.2f)*.312f)*gauss((p.y-4.2f)*.274f);
        float3 direct=(.12f+.51f*run+.17f*top+.31f*wash)*silver;
        float3 stone=flute*flute*(.52f+.65f*g);
        c=c*.21f+(stone+.004f)*direct*(.27f+1.16f*t)*ao;
        c+=silver*(glint+.24f*gloss(polish,rim,-d,.212f))*ao*(.19f+.83f*wet)*(.021f+.37f*run+.41f*top);
    }
    if(h.kind==16){
        // 鈣華階的水膜沿重力方向流，反光中保留上方紫晶和偏暖的碳酸鈣顏色。
        float2 uv=float2(p.x*.108f-p.z*.092f,-p.y*.263f+.026f*p.x+.018f*p.z);
        float2 origin=float2(uv.x+.023f*noise2(p.xz*.93f),uv.y);
        float3 rim=maps[13].sample(mirror,origin,level(max(.0f,mip-1.04f))).rgb;
        float3 key=safeUnit(float3(1.64f,10.1f,18.21f)-p);
        float3 back=safeUnit(float3(4.1f,5.63f,21.76f)-p);
        float3 lateral=safeUnit(float3(-2.f,8.63f,16.f)-p);
        float up=fade(-.08f,.82f,N.y);
        float edge=fade(-.11f,.71f,polish.y);
        float rear=fade(21.f,26.1f,p.z);
        float water=fade(.36f,.71f,noise2(float2(uv.x*34.f,uv.y*1.21f))*.67f+.76f*luma(rim));
        float2 film=float2(uv.x*5.18f,uv.y-.95f*tm);
        float freshet=maps[11].sample(mirror,film,level(max(.0f,mip+.31f))).r;
        float facing=sat(dot(N,key));
        float light=gloss(polish,key,-d,.21f+.13f*arm.y)+.47f*gloss(polish,lateral,-d,.219f);
        float side=gloss(polish,back,-d,.203f+.11f*arm.y);
        float white=fade(.24f,.76f,luma(rim)+.14f*grain);
        float3 rock=mix(rim*rim,cal*cal,.27f);
        float3 cool=float3(.64f,.79f,1.f);
        float3 quartz=mix(GOLD,cool,.13f+.64f*edge+.17f*rear);
        c=c*.17f+ao*(rock*quartz*(.12f+.68f*up+.23f*facing)*(.34f+1.31f*white)+
              cool*((light+.38f*side)*(.26f+1.12f*water)+freshet*(.04f+.42f*water)*(1.f-up)));
        c*=1.f-.74f*rear;
        float shine=gauss((p.x+4.31f)*.49f)*gauss((p.y-3.62f)*1.96f);
        c+=cool*rock*white*rear*(.061f+.61f*shine);
        c+=cool*.17f*rock*up*(1.f-rear);
        float near=fade(15.13f,13.24f,p.z);
        float3 stratum=maps[14].sample(mirror,float2(.49f*p.x+.27f*p.z,-p.y*.51f),level(max(0.f,mip-.93f))).rgb;
        float3 sideLamp=safeUnit(float3(-.96f,6.87f,18.2f)-p);
        float lobe=sat(dot(polish,sideLamp));
        float grit=fade(.46f,.84f,.71f*grain+.24f*z0+.21f*detail);
        float3 oxide=powr(stratum,float3(2.11f))*float3(1.27f,.763f,.42f);
        float gleam=gloss(polish,sideLamp,-d,.16f+.11f*arm.y);
        float3 earth=.32f*oxide+.29f*rock*float3(.87f,.601f,.343f);
        float3 direct=earth*(.017f+.67f*lobe+.11f*grit+.21f*up);
        direct+=float3(.736f,.87f,.97f)*(.31f+.73f*white)*(.14f*gleam+.046f*water*edge);
        float gate=gauss((p.x-.546f)*1.63f);
        float3 warmth=GOLD*(.034f+.179f*grit)*rock*(.26f+.61f*gate);
        float3 rimLight=safeUnit(float3(4.31f,6.84f,16.35f)-p);
        float flicker=powr(sat(dot(reflect(d,polish),rimLight)),17.f);
        float shade=fade(.71f,1.63f,p.y);
        direct+=warmth+cool*(.09f+.39f*grit)*(.26f*sq(sat(polish.y))+.93f*flicker)*shade;
        float shell=fade(.148f,.58f,rim.r+.171f*stratum.g+.079f*detail);
        float sheen=gauss((polish.y-.41f)*4.49f);
        float3 glaze=float3(.864f,.867f,.926f)*(.234f+1.42f*shell)*(.31f*gleam+.139f*freshet+.051f*sheen);
        direct+=glaze*(.19f+.48f*shade)*(.22f+.74f*edge)+oxide*(.089f+.417f*sq(shell))*shade;
        c=mix(c,.397f*c+direct*(.479f+1.433f*ao),near);
        float sink=gauss((p.x+3.26f)*.42f)*gauss((p.y-3.141f)*1.81f);
        c+=rear*sink*float3(.71f,.84f,.94f)*(.07f+.41f*white+.41f*freshet)*(.24f+.71f*up);
    }
    if(h.kind==12&&p.z>45.f)c*=float3(.41f,.39f,.36f);
    if(h.kind==22||h.kind==23){
        // 盲洞深處只接收到濕石與湖面散射的冷光，岩紋一直延續至盡頭。
        float depth=min(distance(p,LOW_GAP),min(distance(p,HIGH_GAP),distance(p,FAR_GAP)));
        float rim=fade(1.4f,14.f,depth);
        float3 key=safeUnit(float3(-1.f,6.f,80.f)-p);
        float3 blue=float3(.237f,.462f,.652f);
        float3 back=maps[14].sample(mirror,float2(.117f*p.x+.043f*p.z,.031f*p.y-.014f*p.z),level(max(0.f,mip-2.f))).rgb;
        float edge=fade(.21f,.74f,back.g+.32f*grain+.167f*band);
        float3 strata=powr(back,float3(1.76f))*(.087f+.51f*sq(edge));
        float glint=gloss(polish,key,-d,.29f)*(.061f+.63f*sq(grain));
        float up=sat(dot(key,N));
        c=(.31f*c+blue*((.27f+.73f*up)*(strata+.28f*albedo)+glint)*(.187f+.83f*ao))*(.22f+.78f*rim);
    }
    if(h.kind==18){
        float2 st=float2(.137f*p.x-.094f*p.z+.013f*p.y,.046f*p.y+.014f*p.z)+.043f*grain;
        float3 rib=maps[14].sample(mirror,st,level(max(0.f,mip-2.13f))).rgb;
        float3 lime=maps[7].sample(mirror,st*.69f+float2(.7f,.33f),level(max(0.f,mip-2.37f))).rgb;
        float3 calcite=maps[21].sample(mirror,st*1.31f+.35f,level(max(0.f,mip-1.27f))).rgb;
        float3 upper=skyBorder(p);
        float d1=distance(p,skyCenter());
        float cool=gauss((p.x-2.3f)*.041f);
        float streak=fade(.261f,.673f,rib.g+.36f*calcite.g+.217f*grain);
        float top=fade(-.21f,.67f,dot(N,upper));
        float inside=fade(.1f,.87f,1.f+dot(N,d));
        float deep=fade(31.f,4.3f,d1)*sat(h.lum.z);
        float wetness=fade(.53f,.86f,streak+.13f*band);
        float3 cold=float3(.329f,.501f,.597f);
        float3 glaze=GOLD*(.046f+.47f*deep)*gloss(polish,upper,-d,.23f);
        float3 outer=GOLD*sq(top)*(.064f+1.87f*deep)+cold*(.38f+.62f*cool)*(.041f+.49f*streak);
        float3 base=powr(lime,float3(2.2f))*(.16f+.26f*wetness)+rib*rib*(.54f+.633f*grain);
        float sec=powr(sat(dot(reflect(d,polish),upper)),112.f);
        float hot=deep*(.21f*inside+.26f*top+.86f*sq(streak))*(.21f+1.14f*top);
        float3 rock=base*outer+glaze*(.19f+.41f*wetness)+GOLD*(hot*calcite*calcite+sec*.39f);
        float silica=fade(.26f,.81f,.62f*calcite.g+.75f*rib.g+.31f*streak);
        rock+=cold*silica*(.021f+.072f*sq(top))*(.18f+.61f*inside);
        rock+=cold*base*(.021f+.096f*sq(polish.y));
        c=.123f*c+rock*(.132f+.74f*ao);
        float colonnade=fade(87.f,96.f,p.z)*fade(7.f,16.f,p.y)*fade(41.f,28.f,p.y);
        c+=colonnade*(.16f+.78f*ao)*base*cold*(.27f+.97f*sq(streak))*(.36f+.73f*top+1.19f*inside);
    }
    // 日光來自洞外的日照與天頂，岩片背側只收到散射。沿用烘焙的外部遮擋，
    // 用微表面法線決定光落在濕潤的裂紋還是沒有被照到的背光層。
    if(p.y>16.f&&p.z>50.f&&p.x<0.f){
        float3 a=p-SKYLIGHT;
        float q=length(a-dot(a,SUN)*SUN);
        float lip=fade(16.f,31.f,p.y)*fade(31.f,11.f,q);
        float clear=sat(h.lum.z)*fade(-.147f,.21f,dot(n,SUN));
        float scatter=.71f*h.lum.y+.29f*clear;
        float rim=powr(1.f-sat(dot(-d,n)),2.6f);
        float wetExposure=gloss(polish,SUN,-d,.24f);
        float sun=clear*(sat(dot(N,SUN))+.31f*sat(dot(n,SUN)));
        float3 direct=float3(1.f,.731f,.433f)*(albedo*(.119f+10.6f*sun)+3.87f*wetExposure*clear);
        float3 incoming=float3(.477f,.764f,1.02f)*(.19f+.81f*scatter)*albedo*(.71f+.71f*sat(n.y));
        float back=fade(.414f,.978f,dot(d,SUN));
        float3 warm=GOLD*(.083f+.58f*wet)*rim*clear*(.62f+2.83f*back);
        c+=lip*ao*(direct+incoming+warm);
    }
    if(h.kind==5)c+=ao*color*mix(float3(.16f,.11f,.09f),float3(.48f,.69f,.76f),fade(.2f,.57f,luma(host)));
    if(small>.0001f){
        float3 aperture=safeUnit(float3(-.61f,.58f,.54f)-p);
        float3 reflected=reflect(d,polish);
        float3 silver=safeUnit(float3(.177f,.162f,-.07f)-p);
        float lateral=gauss((p.x+.43f)*2.37f)*gauss((p.z-.87f)*1.65f);
        float bank=gauss((p.x-.207f)*7.41f)*gauss((p.z-.16f)*5.11f);
        float cover=gauss((p.y-.144f)*8.37f)*gauss((p.z-.41f)*3.47f);
        float3 cool=float3(.144f,.51f,.69f);
        float3 wax=mix(GOLD,WHITE,.14f);
        float rough=.13f+.18f*arm.y;
        float3 term=cool*(.16f+2.13f*lateral+cover*.41f)*sat(dot(N,aperture));
        term+=wax*sat(dot(N,silver))*(1.87f*bank+.28f*cover);
        float3 sheen=cool*(.57f+1.32f*lateral+.6f*cover)*gloss(polish,aperture,-d,rough);
        sheen+=wax*(.18f*cover+2.76f*bank)*gloss(polish,silver,-d,rough);
        float gleam=powr(sat(dot(reflected,aperture)),23.f)*(.15f*lateral+.13f*cover);
        float dry=fade(-.029f,.012f,p.y);
        float striae=fade(.29f,.74f,.34f*luma(host)+.67f*grain+.31f*detail);
        float3 silicate=(.29f+.86f*striae)*host*host*float3(1.17f,.81f,.46f);
        c+=ao*small*bank*silicate*(.21f+.78f*sat(N.y+.23f))*dry;
        c+=ao*small*(albedo*term+(sheen*(.09f+.53f*wet)+cool*gleam))*dry;
        float scatter=gauss((p.z-1.47f)*2.1f)*gauss((p.x-.219f)*2.43f);
        c+=ao*small*albedo*(.143f+scatter*1.36f)*float3(.91f,.83f,.58f)*sat(dot(N,-normalize(float3(.42f,-1.f,.21f))))*(1-dry);
    }
    if(p.z>32.73f&&p.z<36.76f&&p.x>8.4f&&p.y>-.03f){
        float film=fade(32.73f,34.02f,p.z)*fade(36.76f,35.3f,p.z)*fade(8.4f,9.27f,p.x)*fade(12.46f,11.21f,p.x);
        float3 slit=normalize(float3(-.791f,.38f,.59f));
        float3 vault=normalize(float3(.07f,.42f,.91f));
        float3 sheen=reflect(d,polish);
        float foil=fade(.21f,.71f,.83f*grain+.64f*arm.y);
        float3 stone=maps[14].sample(mirror,float2(.71f*p.x-.33f*p.z,p.y-.38f*p.x),level(depthLod)).rgb;
        float flux=sat(dot(N,slit))*(.24f+.74f*sat(N.y));
        float3 face=stone*stone*(.16f+.72f*flux)*(.41f+.79f*foil);
        float3 sun=GOLD*(.93f*gloss(polish,slit,-d,.19f+.11f*grain)+.27f*powr(sat(dot(sheen,slit)),24.f));
        float3 cold=COOL*(.73f*gloss(polish,vault,-d,.241f)+.18f*powr(sat(dot(sheen,vault)),14.f));
        c+=film*(.31f+.69f*ao)*(face+(.38f+.9f*foil)*(sun+cold));
    }
    float gorge=gauss((p.z-31.46f)*.51f)*gauss((p.x-7.47f)*.32f);
    if(gorge>.0001f){
        float3 core=safeUnit(float3(5.68f,1.86f,32.96f)-p);
        float3 sky=safeUnit(float3(8.21f,4.71f,32.48f)-p);
        float3 reflected=reflect(d,polish);
        float rough=.133f+.117f*arm.y+.057f*detail;
        float3 warm=float3(1.f,.68f,.34f);
        float3 diffuse=warm*sat(dot(N,core))*1.084f+COOL*sat(dot(N,sky))*.77f;
        float3 spec=warm*(4.65f*gloss(polish,core,-d,rough)+
            .32f*powr(sat(dot(core,reflected)),24.f))+COOL*2.07f*gloss(polish,sky,-d,rough);
        float edge=powr(1.f-sat(dot(-d,polish)),3.f);
        float cover=gauss((p.z-31.22f)*.86f)*fade(1.34f,.04f,p.y);
        spec+=(COOL*.086f+warm*.29f*sq(sat(reflected.z)))*edge*(.36f+1.11f*cover);
        float3 silver=safeUnit(float3(6.71f,1.36f,33.2f)-p);
        float3 water=safeUnit(float3(5.57f,-.29f,32.24f)-p);
        float ceiling=float(h.kind==12);
        float3 glancing=mix(silver,water,ceiling);
        float3 cool=mix(float3(.72f,.88f,.98f),float3(.93f,.78f,.59f),ceiling);
        float3 mirrorN=safeUnit(n+dn*.26f);
        float3 striation=reflect(d,mirrorN);
        float light=sat(dot(glancing,striation));
        float ridge=powr(sat(dot(glancing,mirrorN)),2.7f);
        float face=powr(sat(dot(glancing,n)),1.7f);
        float slope=gauss((p.y-.31f)*1.54f)*fade(7.78f,8.34f,p.x);
        float rust=fade(.33f,.79f,.74f*grain+.44f*z0+.12f*detail);
        float vein=gauss((p.y-.441f*(p.x-7.83f)+.029f*grain+.064f*z0)*11.4f);
        float3 oxide=float3(1.14f,.53f,.13f)*(.032f+.41f*rust)*slope*vein;
        float3 shine=cool*(.43f*sq(light)+1.68f*powr(light,53.f)+5.31f*powr(light,293.f));
        shine+=cool*gloss(mirrorN,glancing,-d,.143f+.053f*detail)*1.23f;
        float dark=1.f-.41f*ceiling;
        if(h.kind==17||h.kind==12){
            float2 split=float2(.47f*p.x+.61f*p.z,-p.y+.46f*p.x-.21f*p.z);
            float3 slab=maps[14].sample(mirror,split,level(max(.0f,depthLod-.81f))).rgb;
            float iron=fade(.036f,.199f,slab.r-slab.b);
            float3 dye=mix(float3(.58f,.73f,.91f),float3(1.39f,.96f,.46f),iron);
            float3 mass=powr(slab,float3(2.28f));
            float3 stratum=mass*dye*(.34f+1.34f*ridge+.94f*face);
            float gleam=powr(sat(dot(silver,striation)),21.f);
            float detail=fade(.11f,.52f,luma(slab));
            float angle=powr(1.f-sat(-dot(d,n)),3.6f);
            float3 bounce=mix(float3(.67f,.84f,1.06f),float3(1.13f,.817f,.54f),ceiling);
            float light=(.061f+.51f*detail)*(.186f*angle+.72f*gleam)+.084f*ridge;
            float edge=powr(1.f-sat(dot(-d,mirrorN)),2.6f);
            float vein=gauss((p.y-.551f*(p.x-8.03f)-.19f*(p.z-31.f)+.061f*(grain-.5f)+.11f*(z0-.5f))*18.96f);
            float3 stripe=float3(1.26f,.517f,.102f)*vein*(.134f+.43f*iron+.741f*sq(detail));
            float gloss=powr(sat(dot(silver,reflect(d,N))),31.f);
            float3 exposed=(stratum+light*bounce)*(.42f+.61f*detail);
            exposed+=(.93f*stripe+float3(.61f,.78f,.91f)*(.53f*gloss+.53f*edge*detail))*(1.f-.54f*ceiling);
            float local=gorge*fade(-.06f,.03f,p.y);
            c=mix(c,c*.23f+exposed*(.136f+.74f*ao),local);
            float3 key=normalize(float3(-.71f,.49f,.39f));
            float glitter=sat(dot(reflect(d,mirrorN),key));
            float layer=gauss((p.x-8.02f)*2.26f)+.63f*gauss((p.x-8.78f)*1.54f);
            float glossBand=fade(.14f,.98f,edge+.67f*powr(sat(n.y),3.16f));
            c+=local*layer*(.27f+.78f*detail)*float3(.91f,.91f,.99f)*
                (.34f*glossBand*sq(detail)+.21f*powr(glitter,8.f)+1.32f*powr(glitter,73.f));
            float ridgeY=p.y-.61f*(p.x-8.02f)-.13f*(p.z-31.f)+.083f*(grain-.5f);
            float veinEdge=gauss((ridgeY+.049f*z0-.027f)*23.84f);
            float oxidized=gauss((p.x-9.044f)*2.49f)*(.71f+.69f*iron);
            float sky=powr(sat(dot(striation,safeUnit(float3(-.92f,.71f,.83f)))),11.f);
            float sharp=fade(.082f,.413f,luma(slab)+.16f*(z0-.5f));
            float reef=gauss((p.x-8.31f)*3.1f)*gauss((p.z-30.83f)*3.23f);
            c+=local*oxidized*float3(.89f,.31f,.027f)*veinEdge*(.111f+.52f*sharp+.59f*sky);
            c+=local*reef*float3(1.f,.896f,.749f)*(1.94f*powr(light,7.42f)+5.87f*sky+.75f*angle)*sharp;
            float fleck=.67f*fade(.41f,.92f,grain)+.61f*detail+.47f*angle;
            c+=float3(.96f,.962f,1.04f)*local*reef*powr(sat(fleck),8.f)*(1.49f*powr(light,4.f)+.64f*edge);
            float winter=gauss((p.x-5.72f)*1.94f)*gauss((p.z-30.89f)*1.94f);
            float crest=sat(dot(mirrorN,safeUnit(float3(.41f,-.782f,.67f))));
            c+=ceiling*winter*float3(.91f,.718f,.421f)*(.008f+.214f*detail*detail)*(.51f+2.f*angle+1.37f*sq(crest));
            c+=ceiling*winter*float3(.63f,.86f,1.f)*(.12f*glossBand+.72f*powr(crest,9.f))*sharp;
            float rustLine=gauss((p.x-9.1f)*1.62f)*gauss((p.z-31.21f)*3.37f);
            float beach=gauss((p.x-8.31f)*4.149f)*gauss((p.z-31.13f)*4.28f);
            c*=mix(1.f,.48f+.51f*sq(detail),rustLine);
            c+=beach*float3(.917f,.928f,1.f)*(.56f*powr(light,2.47f)+1.84f*angle+.29f*powr(glossBand,3.f))*sq(detail);
            c*=mix(1.f,.64f+.33f*edge,ceiling*winter);
            spec*=.62f;
        }
        c+=gorge*ao*(diffuse*albedo+spec*(.107f+wet*.41f))*fade(-.27f,.07f,p.y);
        c+=gorge*(.19f+.81f*ao)*fade(-.11f,.057f,p.y)*(
            (ridge+face*.86f)*(oxide+cool*albedo*2.29f)+shine*(.037f+.28f*wet)*dark);
    }
    if(hall>.0001f){
        float3 opening=float3(7.51f,2.52f,32.87f)-p;
        float3 behind=safeUnit(opening);
        float3 source=safeUnit(float3(1.13f,20.91f,24.1f)-p);
        float3 purple=safeUnit(float3(1.32f,4.28f,20.12f)-p);
        float3 lateral=safeUnit(float3(-4.78f,7.1f,15.31f)-p);
        float rough=.172f+.19f*arm.y+.18f*(1-wet)+.06f*(detail-.45f);
        float flux=gauss((p.z-24.9f)*.118f);
        float wall=gauss((p.z-15.9f)*.153f);
        float bounce=gauss((p.z-20.46f)*.317f);
        float rock=gauss((p.z-25)*.179f)*gauss((p.x-4.87f)*.39f);
        float area=gauss((p.x-6.13f)*.31f)*gauss((p.y-2.46f)*.24f);
        float3 lamp=mix(GOLD,WHITE,.44f)*flux*(.55f+3.28f*h.lum.w)*(.86f+1.55f*area);
        float3 top=float3(.71f,.82f,1.f)*wall*(.53f+3.72f*h.lum.z);
        float3 bounceLight=AMETHYST*(.47f*bounce+.21f*wall);
        float3 bounceDiffuse=top*sat(dot(N,source))+lamp*sat(dot(N,behind))+
            bounceLight*(sat(dot(N,purple))+.34f*sat(dot(N,lateral)));
        float3 specular=top*gloss(polish,source,-d,rough)+lamp*gloss(polish,behind,-d,rough);
        specular+=bounceLight*(gloss(polish,purple,-d,.37f)+gloss(polish,lateral,-d,.28f));
        float3 grazing=reflect(d,polish);
        float band=gauss((grazing.y-.26f)*2.8f)*powr(sat(dot(grazing,behind)),9.f);
        float lid=powr(sat(dot(grazing,source)),7.f);
        float3 sheen=(lamp*band+top*lid)*(.043f+.19f*powr(1-sat(dot(-d,polish)),4.f));
        c+=hall*ao*(albedo*(bounceDiffuse*(.38f+.32f*rock))+
            (specular*(.23f+.36f*rock)+.57f*sheen)*(.21f+.76f*wet)*(.19f+1.19f*band));
    }
    if(hall>.001f&&p.z>14.f&&p.z<29.f){
        float edge=fade(14.f,19.31f,p.z)*fade(29.f,25.84f,p.z);
        float mantle=gauss((p.x-7.61f)*.187f)*fade(4.06f,8.91f,p.y)*fade(23.f,17.38f,p.y);
        float3 light=safeUnit(float3(-.42f,19.54f,19.53f)-p);
        float3 side=safeUnit(float3(1.34f,6.27f,15.74f)-p);
        float3 key=float3(.641f,.841f,1.071f);
        float slit=gloss(polish,light,-d,.13f+.142f*arm.y)+.421f*gloss(polish,side,-d,.226f);
        float rim=powr(sat(dot(polish,light)),2.31f);
        float3 lime=maps[13].sample(mirror,float2(.13f*p.x+.089f*p.z,-.091f*p.y),level(max(0.f,mip-.711f))).rgb;
        float salt=fade(.31f,.68f,luma(lime)+.173f*grain);
        float3 daylight=key*lime*lime*(.047f+.39f*rim+.086f*sat(dot(polish,side)));
        c+=edge*mantle*(.21f+.79f*ao)*(daylight+key*slit*(.08f+1.21f*salt));
    }
    // 間接光的第四分量記錄鄰近晶面遮住的立體角，附著的礦皮在凹處較厚。
    float junction=sat(h.indirect.a*3.75f);
    c*=1.f-junction*(.26f+.36f*wet);
    float3 transfer=albedo*1.42f+(.022f+.052f*wet)*(.31f+.69f*ao);
    transfer+=host*host*(.21f+.42f*band)*junction;
    c+=h.indirect.rgb*min(transfer,.81f)*(.49f+.51f*ao)*(1.f-.41f*junction);
    if(small>.001f){
        float near=fade(.95f,.31f,p.z);
        float air=fade(-.017f,.021f,p.y);
        float bank=fade(.011f,.161f,p.x)*near;
        float upper=fade(.067f,.132f,p.y);
        float soil=gauss((p.x-.136f)*2.42f)*gauss((p.z-1.43f)*2.81f);
        float3 lamp=safeUnit(float3(-.35f,.61f,.83f)-p);
        float3 cover=maps[14].sample(mirror,stoneUV*.61f+float2(.51f,.716f),level(mip)).rgb;
        float varnish=sat(.33f+.79f*cover.y);
        float3 silver=float3(.617f,.836f,.918f)*cover*varnish;
        float exposed=fade(.43f,.76f,.47f*z0+.27f*detail+.63f*cover.x);
        float glossW=gloss(polish,lamp,-d,.152f+.147f*arm.y);
        float lip=gauss((p.x+.071f)*10.1f)*gauss((p.z-.213f)*9.2f);
        float3 key=safeUnit(float3(-.157f,.216f,-.063f)-p);
        float fleck=gloss(polish,key,-d,.12f+.091f*arm.y);
        float edge=powr(sat(dot(N,key)),4.f);
        float3 banding=cover*cover*float3(.827f,.97f,1.21f)*(.31f+.87f*varnish);
        float glow=powr(sat(dot(polish,key)),3.f);
        c+=upper*lip*(.93f*fleck+.31f*edge+.12f*glow)*banding*1.28f;
        float slot=gauss((p.x+.552f)*6.15f)*gauss((p.z-.917f)*4.7f);
        float3 fissure=safeUnit(float3(-.394f,.548f,1.116f)-p);
        float ledge=powr(sat(dot(fissure,polish)),4.4f);
        c+=slot*air*(cover*cover*float3(.45f,.81f,.94f)*ledge+
            COOL*.272f*gloss(polish,fissure,-d,.17f)+ICE*.117f*sq(sat(dot(fissure,N))));
        float3 crystal=float3(.77f,.91f,.89f)*sq(sat(dot(N,lamp)))*(.082f+.31f*exposed);
        c*=1-small*(.61f*air*upper+.49f*(1-air)*(1-soil));
        c+=near*air*upper*(silver*sat(dot(N,lamp))*.104f+ICE*glossW*varnish*.61f);
        c+=near*air*upper*cover*cover*exposed*(.103f+.36f*glossW);
        c+=bank*air*(glossW*.18f+(h.kind==5||h.kind==4?crystal:crystal*.22f))*(1-upper);
        c+=soil*(1-air)*ao*albedo*float3(.29f,.268f,.217f);
        if(h.kind==4||h.kind==5){
            float2 u=float2(p.x+.53f*p.z,.79f*p.z-1.021f*p.y);
            u*=mix(2.83f,5.89f,near);
            u+=mix(float2(-2.82f,-.37f),float2(-.39f,.431f),near);
            float3 skin=maps[21].sample(mirror,u,level(mip-.31f)).rgb;
            float3 chalk=skin*skin;
            float crack=fade(.076f,.31f,skin.r-skin.b);
            float direct=sat(dot(N,safeUnit(float3(-.58f,.62f,-.51f))));
            float beam=.071f+.43f*sq(direct)+.11f*exposed;
            float3 mineral=chalk*(beam+.17f*sat(N.y))*ao+GOLD*crack*.047f;
            float diff=mix(.23f,.91f,air);
            c=mix(c,mineral,diff);
            c+=WHITE*glossW*(.32f+.51f*skin.x)*air;
            albedo=mix(albedo,chalk*.286f,.66f);
        }
        float patch=gauss((p.x-.172f)*18.6f)*gauss((p.z-.114f)*13.61f);
        float hard=gauss((p.x-.144f-.58f*p.y)*139.f);
        float oxide=fade(.28f,.59f,host.x+.21f*grain);
        float crack=gauss((p.x-.136f-.394f*p.y+.0071f*grain)*327.f);
        c+=patch*(GOLD*.043f*hard*sq(oxide)+cover*cover*(.171f+.27f*glossW)*exposed);
        c*=1-.71f*crack*patch;
        float lid=gauss((p.y-.143f)*9.87f)*gauss((p.z-.244f)*6.82f);
        float3 angled=safeUnit(float3(-.218f,.067f,-.041f)-p);
        float facet=sat(dot(angled,N));
        float3 vein=maps[8].sample(mirror,float2(p.y+.37f*p.z,.64f*p.x-p.z)*6.13f,level(mip)).rgb;
        float speck=fade(.314f,.67f,luma(vein)*.83f+.54f*cover.x);
        float3 iron=mix(float3(.84f,.67f,.44f),float3(.46f,.71f,.94f),speck);
        c*=1-.64f*upper*near*fade(.031f,.137f,p.x);
        c+=lid*iron*(speck*.062f*facet+gloss(polish,angled,-d,.21f)*sat(1.36f*speck+.017f));
        float dark=gauss((p.z-.884f)*2.f)*fade(.02f,-.15f,p.x)*fade(.174f,.034f,p.y);
        c*=1-.73f*dark;
        float well=gauss((p.x+.526f)*8.67f)*gauss((p.z-1.148f)*3.4f)*fade(.043f,.31f,p.y);
        float shade=fade(-.553f,-.301f,p.x)*fade(.59f,.91f,p.z)*fade(2.4f,1.43f,p.z);
        c*=1.f-.612f*shade;
        float darkBank=fade(.126f,.211f,p.x)*fade(.056f,.098f,p.y)*near;
        c*=1.f-.683f*darkBank;
        float3 edgeLight=safeUnit(float3(-.767f,.434f,1.08f)-p);
        float glint=gloss(polish,edgeLight,-d,.157f+.113f*arm.y);
        float sparkle=powr(sat(dot(polish,edgeLight)),7.f)*(.641f+.471f*exposed);
        c+=float3(.114f,.44f,.664f)*well*(.171f*varnish+1.27f*glossW+.71f*glint+.74f*sparkle)*(.038f+exposed);
        float veil=gauss((p.x+.701f)*7.3f)*gauss((p.z-1.13f)*4.47f)*fade(.039f,.177f,p.y);
        c+=float3(.224f,.56f,.761f)*veil*sq(exposed)*(.213f+.61f*glint+.74f*sparkle);
        float wet=gauss((p.x+.353f)*7.41f)*gauss((p.z-.663f)*8.17f)*gauss((p.y-.056f)*21.f);
        float3 raking=safeUnit(float3(-.341f,.48f,.914f)-p);
        float ledgeFill=powr(sat(dot(polish,raking)),4.f)*(.27f+.73f*varnish);
        c+=wet*float3(.292f,.701f,.862f)*(.0184f+.072f*ledgeFill+.309f*gloss(polish,raking,-d,.264f));
        // 濕石上的亮面來自冷色岩縫及暖色晶脈。陡斜的斷面比凹口容易看見天光。
        float edgeBank=fade(-.021f,.028f,p.x)*fade(.328f,.114f,p.z)*fade(.129f,.061f,p.y);
        float crust=fade(.247f,.691f,.61f*luma(cover)+.57f*detail+.19f*grain);
        float3 window=safeUnit(float3(-.019f,.071f,.207f)-p);
        float3 shoulder=safeUnit(float3(.251f,.135f,.287f)-p);
        float3 grainN=safeUnit(n+dn*(.37f+.21f*grain));
        float3 moon=float3(.581f,.857f,.993f);
        float3 glass=reflect(d,grainN);
        float cut=powr(sat(dot(window,glass)),39.f);
        float glimmer=gloss(grainN,window,-d,.131f+.123f*arm.y);
        float3 glints=moon*(4.11f*glimmer+.79f*cut+.47f*glossW);
        glints+=GOLD*(.46f*gloss(grainN,shoulder,-d,.20f)+.22f*powr(sat(dot(shoulder,glass)),62.f));
        float wetLip=gauss((p.y-.005f)*51.f);
        float reach=fade(-.0021f,.0037f,p.y);
        float plate=float(h.kind==4||h.kind==5);
        float3 rind=maps[21].sample(mirror,float2(p.x+.46f*p.z,p.y-.38f*p.x)*11.7f,level(mip)).rgb;
        float quartz=.52f*crust+.48f*exposed;
        c*=1.f-.23f*edgeBank*(1.f-plate);
        c+=edgeBank*reach*(.17f+.78f*ao)*(glints*(.12f+.91f*crust+.27f*wetLip)+
            (.074f+.39f*plate)*rind*rind*(.21f+.76f*quartz)*sat(dot(angled,grainN)));
        // 板晶下的岩皮沿兩道節理剝離。縫心吸光，鏽色滲入周圍的
        // 微孔，破裂的濕邊把天窗映成不連續的亮點。
        if(edgeBank>.01f && p.x>.071f && reach>.01f){
            float2 joints=float2(p.x-.27f*p.y+.22f*p.z,p.y-.58f*p.x-.13f*p.z);
            float3 skin=maps[13].sample(mirror,joints*10.46f+.34f,level(max(0.f,mip-.973f))).rgb;
            float3 sand=maps[21].sample(mirror,joints*23.69f+.69f,level(mip)).rgb;
            float worn=fade(.119f,.534f,luma(skin)+.23f*luma(sand));
            float salt=fade(.144f,.67f,.29f*crust+.44f*sand.r+.54f*skin.r+.143f*grain);
            float rift=joints.x-.1462f+.0041f*(worn-.61f)+.0021f*(sand.r-.32f);
            float branch=joints.y+.0783f+.0018f*sand.g+.0017f*(detail-.41f);
            float crack=min(abs(rift),abs(branch)*3.83f+.00136f);
            float core=gauss(crack/(.000319f+.00087f*salt))*(.33f+.69f*quartz);
            float stain=gauss(crack*189.f)*(.36f+.81f*worn);
            float band=edgeBank*reach*fade(.079f,.128f,p.x)*fade(.177f,.073f,p.z)*fade(.068f,.036f,p.y);
            float facet=fade(.17f,.714f,crust*.47f+.691f*salt+.161f*exposed);
            float3 iron=float3(.89f,.326f,.083f);
            c*=1.f-band*float3(.794f,.716f,.637f)*(.67f+.47f*core-.49f*facet);
            c+=band*float3(.196f,.316f,.311f)*(.022f+.085f*sq(facet))*(1.f-core)*skin;
            float shell=gauss((crack-.0021f)*1021.f)*(.21f+sq(worn));
            c=mix(c,c*float3(.771f,.419f,.117f)+iron*(.003f+.025f*sq(salt)),band*sat(stain));
            c*=1.f-.87f*core*band;
            float2 ferric=ferricVein(p,maps,mip);
            c=mix(c,c*float3(.29f,.18f,.11f)+iron*(.003f+.034f*sq(salt)),ferric.x);
            c*=1.f-.83f*ferric.y;
            c+=band*(1.f-core)*(moon*sq(facet)+GOLD*sq(shell))*(.117f*glints+.079f*sq(sat(glossW))+.023f*sq(crust));
        }
        c*=1.f-air*fade(.67f,.95f,p.z)*fade(1.95f,1.31f,p.z)*fade(.012f,-.32f,p.x)*.481f;
        float slit=gauss((p.x+.514f)*4.86f)*gauss((p.z-1.09f)*3.31f);
        c+=air*slit*float3(.194f,.518f,.654f)*(.021f+.36f*glint+.19f*glossW)*fade(.763f,.251f,p.y);
        c*=1.f-.37f*near*upper*air;
        c+=lid*gloss(grainN,angled,-d,.149f+.18f*arm.y)*moon*(.124f+.72f*crust);
    }
    if(hall>.01f&&(h.kind==17||h.kind==7||h.kind==3)){
        float weight=gauss((p.z-13.79f)*.401f);
        float left=fade(-1.28f,-3.47f,p.x);
        float right=fade(.387f,1.81f,p.x)*fade(14.71f,12.73f,p.z);
        float3 cool=float3(.67f,.81f,1.f);
        float3 light=safeUnit(float3(-.342f,7.883f,17.29f)-p);
        float3 shaft=safeUnit(float3(-1.97f,6.46f,10.92f)-p);
        float2 uv=float2(.29f*p.x+.19f*p.z,.36f*p.y-.14f*p.x+.11f*p.z);
        float3 stone=maps[14].sample(mirror,uv,level(max(.0f,mip-1.f))).rgb;
        float3 veins=maps[7].sample(mirror,uv*.41f+float2(.24f,.41f),level(max(0.f,mip-2.28f))).rgb;
        float seam=fade(.198f,.681f,stone.x+.18f*detail+.06f*z0);
        float sky=gloss(polish,light,-d,.18f+.073f*arm.y);
        float window=gloss(polish,shaft,-d,.177f+.071f*arm.y);
        float rim=sq(sat(dot(light,polish)));
        float slope=sq(sat(dot(shaft,N)));
        float stain=fade(.081f,.293f,stone.r-stone.b+.18f*grain-.068f);
        float3 crust=mix(stone*stone,veins*veins,.174f);
        float3 patina=mix(float3(.83f,.73f,.63f),float3(1.27f,.59f,.196f),stain);
        float3 glare=(GOLD*.49f*window+cool*.58f*sky)*(.17f+.86f*seam);
        glare+=float3(1.f,.64f,.216f)*stain*seam*(.013f+.097f*rim);
        float3 iron=crust*patina*(.096f+1.26f*rim+1.08f*slope+.34f*seam);
        float3 earth=c*.164f+(iron+glare)*(.26f+.74f*ao);
        float face=gauss((p.y-1.52f)*1.67f);
        float ledge=fade(-.23f,.72f,p.x)*fade(2.28f,1.42f,p.x)*face;
        float3 rimLight=float3(.884f,.816f,.751f)*(.026f+.47f*sky+.21f*window)*(.31f+.71f*seam);
        earth+=ledge*(.24f*rimLight+crust*patina*(.043f+.26f*rim+.22f*seam));
        earth+=left*(.008f+.091f*sq(seam))*crust*float3(.81f,.694f,.74f);
        c=mix(c,earth,max(left,right)*weight);
        c+=ledge*fade(14.47f,12.21f,p.z)*fade(8.84f,11.17f,p.z)*(.106f*rimLight+.091f*crust);
    }
    if(p.z>19.83f&&p.z<29.61f){
        float3 ca=safeUnit(float3(6.87f,1.87f,30.39f)-p);
        float3 blue=safeUnit(float3(3.21f,2.17f,20.07f)-p);
        float3 lower=safeUnit(float3(4.83f,.09f,23.86f)-p);
        float base=gauss((p.x-4.71f)*1.26f)*gauss((p.z-22.17f)*1.14f)*gauss((p.y-.413f)*2.97f);
        float upper=gauss((p.x-6.24f)*.594f)*gauss((p.z-25.18f)*.62f)*gauss((p.y-2.33f)*1.76f);
        float beam=gauss((p.z-25.42f)*.48f)*gauss((p.x-5.63f)*.76f)*gauss((p.y-1.21f)*.85f);
        float slit=fade(19.83f,21.446f,p.z)*fade(29.61f,27.18f,p.z);
        float3 spot=safeUnit(float3(-.487f,.724f,.292f));
        float3 rim=reflect(d,polish);
        float glossiness=.131f+.174f*arm.y;
        float spec1=gloss(polish,ca,-d,glossiness);
        float spec2=gloss(polish,blue,-d,glossiness+.067f);
        float spec3=gloss(polish,lower,-d,.213f);
        float warm=powr(sat(dot(rim,ca)),23.f);
        float3 gold=float3(1.14f,.811f,.512f),ice=float3(.61f,.73f,1.04f);
        float nd=sq(sat(dot(N,spot)));
        float2 st=float2(.36f*p.x+.28f*p.y+.19f*p.z,-.49f*p.y+.27f*p.x-.21f*p.z);
        float3 skin=maps[14].sample(mirror,st,level(max(0.f,mip-1.24f))).rgb;
        float veins=fade(.26f,.62f,skin.r+.31f*grain);
        float orange=fade(.069f,.181f,skin.r-skin.b+.17f*detail);
        float3 ochre=mix(ice,gold,.21f+.76f*orange);
        float3 pigment=powr(skin,float3(2.17f))*ochre;
        float3 key=gold*.911f*spec1+ice*.39f*spec2+ice*.41f*spec3;
        float3 face=key*(.073f+.526f*veins)+pigment*(.147f+.88f*nd+.67f*veins+.13f*orange);
        float line=gauss((p.y-.37f)*2.76f)*gauss((p.z-26.64f)*.84f)*gauss((p.x-5.62f)*1.17f);
        float3 tint=mix(float3(.132f,.426f,.379f),float3(1.24f,.881f,.542f),.64f*veins);
        c+=tint*line*(.037f+.217f*sq(veins)+.54f*sq(spec1))*(.137f+.71f*sat(N.y)+.24f*ao);
        float3 flash=gold*(.033f+.72f*veins)*warm+ice*sq(sat(dot(blue,rim)))*.037f;
        float gate=slit*sat(.61f*base+upper+.31f*beam);
        c=c*(1.f-.369f*gate)+gate*(.348f+.652f*ao)*(flash+face);
    }
    float coat=wet*fade(-.031f,.059f,p.y)*(.59f+.41f*arm.x);
    if(p.y<0.f)coat*=.02f;
    float spec=coat*(.046f+.63f*powr(1-sat(dot(polish,-d)),4.8f));
    return {c,polish,albedo*ao,spec,.015f+.073f*arm.y+.08f*(1.f-wet)};
}
// 沿相機光線積分薄霧。投影圖決定直射光可以穿過的空隙與終止高度，
// 漂移的水氣只改變散射量。天光使用較寬的立體角，不再產生額外的日束。
inline float sunScatter(float3 o,float3 d,float len,float phase,float tm,texture2d_array<float> shafts,int source){
    float3 anchor=skyCenter(),axis=lightSlope(source);
    float2 q=o.xz+axis.xz*(anchor.y-o.y)/axis.y-anchor.xz;
    float2 delta=d.xz-axis.xz*d.y/axis.y;
    float e=max(sq2(delta),.0000001f);
    float mid=-dot(q,delta)/e;
    float radius=shaftWidth*.478f;
    float span=radius*rsqrt(e);
    float start=max(mid-span,0.f),finish=min(mid+span,len);
    if(start>=finish||sq2(q+mid*delta)>radius*radius)return 0.f;
    float k=0;
    int steps=source==0?76:23;
    float stride=(finish-start)/float(steps);
    for(int i=0;i<steps;i++){
        float s=start+(float(i)+phase)*stride;
        float2 u=q+delta*s;
        float3 p=o+d*s;
        float age=(anchor.y-p.y)/axis.y;
        if(age < -8.7f||p.y<-.39f||any(abs(u)>radius))continue;
        float penumbra=.048f+max(.0f,age)*(source==0?.0061f:.089f);
        float lod=log2(penumbra*(float(shafts.get_width())/shaftWidth));
        float4 visibility=shafts.sample(linearEdge,.5f+u/shaftWidth,source/2,level(lod));
        float2 lum=(source&1)?visibility.zw:visibility.xy;
        if(lum.x<.002f)continue;
        float height=lum.y/lum.x;
        float gate=lum.x*fade(-.48f,.17f,p.y-height)*fade(-.39f,1.26f,p.y)*fade(-8.7f,3.21f,age);
        if(gate<.0001f)continue;
        float3 uv=.113f*p-float3(.043f,.036f,.023f)*tm;
        float a=value3(uv);
        float b=value3(uv*2.62f+a+.018f*tm);
        float mist=.117f+1.97f*sq(fade(.186f,.812f,.61f*a+.49f*b));
        if(source==0){
            float c=value3(uv*6.79f+b-.023f*tm);
            // 沿裂隙方向散佈數層薄霧，隨世界座標緩慢漂移，讓光隙隨視差分合。
            float2 wind=float2(dot(u,float2(.987f,.162f)),dot(u,float2(-.162f,.987f)));
            float2 drift=wind+float2(.018f,-.063f)*tm+float2(.43f*a+.317f*b+.113f*c,.27f*b);
            float veil=fbm(drift*float2(.471f,.056f)+.051f*b);
            float veins=fbm(drift*float2(1.34f,.091f)+.087f*c);
            float cloud=fade(.421f,.724f,.69f*veil+.317f*veins+.12f*c);
            float filament=noise2(2.97f*drift*float2(1.f,.071f)+.098f*c);
            float sheet=fade(.377f,.836f,.87f*filament+.19f*veins);
            float2 swirl=float2(dot(u,float2(.749f,.663f)),dot(u,float2(-.663f,.749f)));
            float ripple=fbm(swirl*float2(.591f,.051f)+float2(-.014f,.053f)*tm+.061f*a+.124f*b);
            float spray=noise2(swirl*float2(2.7f,.097f)+.089f*c-.026f*tm);
            float ribbons=fade(.314f,.71f,ripple*.77f+spray*.197f+.193f*c);
            mist*=.167f+sq(cloud)*(.811f+2.08f*sheet)+.959f*sq(ribbons);
            mist*=.49f+1.09f*fade(.28f,.67f,noise2(u*float2(.37f,.29f)+.069f*b));
        }
        k+=gate*mist*exp(-.0086f*s-.0051f*age);
    }
    return k*stride;
}
// 水霧在岸邊聚集，向上進入天窗時逐漸散開。積分限制在洞廳內，
// 上升到光柱之上時，仍能從相反方向看見照亮的懸浮物。
inline float3 lakeAerosol(float3 o,float3 d,float len,float tm,float phase){
    float start=0.f,end=min(128.f,len);
    if(max(o.z,o.z+d.z*end)<43.f||end<.56f)return 0;
    if(abs(d.z)>.00001f){
        float bound=(43.f-o.z)/d.z;
        if(d.z>0.f)start=max(0.f,bound);
        else end=min(end,bound);
    }
    if(start>=end)return 0;
    float3 sum=0;
    int samples=clamp(int((end-start)*.36f)+3,4,33);
    float stride=(end-start)/float(samples);
    float3 motion=float3(.093f,-.144f,.058f)*tm;
    for(int j=0;j<samples;j++){
        float t=start+(j+phase)*stride;
        float3 p=o+d*t;
        float floor=fade(-.19f,.71f,p.y);
        float low=exp(-max(.0f,p.y)*.226f);
        float inlet=fade(43.f,62.f,p.z);
        float fall=dot(p.xz-float2(shoreX(),shoreZ()),float2(alongZ(),-alongX()));
        float stirs=gauss((fall-2.4f)*.073f)*fade(1.f,22.f,p.x)*low;
        float3 q=p-SKYLIGHT;
        float h=-dot(q,SUN);
        float3 radial=q+h*SUN;
        float bank=gauss((p.x+19.f)*.058f)*gauss((p.z-85.f)*.047f);
        float open=fade(40.f,23.f,p.y)*fade(2.31f,-2.79f,-h);
        float depth=exp(-sq3(radial)*sq(1.f/(9.62f+.214f*max(0.f,h))))*open;
        float main=exp(-sq3(radial)*.0127f);
        float plume=gauss((p.x+6.81f)*.064f)*gauss((p.z-78.26f)*.069f);
        float above=fade(-.09f,-.517f,d.y);
        float haze=gauss((p.z-101.14f)*.071f)*gauss((p.x+13.12f)*.047f);
        if(max(max(stirs,bank*low),max(depth,plume*low))+above*haze<.008f)continue;
        float3 uv=p*float3(.21f,.28f,.239f)+motion*.36f;
        float b=value3(uv);
        float clouds=b*.51f+.32f*value3(uv*2.36f+motion*.22f)+.17f*value3(uv*6.43f-b);
        float fadeIn=fade(2.9f,16.f,t);
        float weight=inlet*fadeIn*floor*(.071f+.98f*clouds+.61f*clouds*clouds);
        float veil=fade(1.42f,11.f,h)*fade(36.f,15.f,h)*fade(-.12f,.21f,d.y);
        float3 skylight=float3(1.f,.743f,.51f)*((.00157f+.00213f*veil)*depth+(.00126f+.00246f*veil)*main*open);
        float3 cool=float3(.46f,.77f,.94f)*(.0088f*stirs+.0039f*bank*low);
        // 高位小池先承接飛沫，風再把潮氣帶到前方貼近水面的鈣華灘。
        float drift=gauss((p.z-95.63f)*.161f)*gauss((p.x-21.09f)*.116f);
        float lowFog=gauss((p.y-1.21f-.56f*clouds)*.524f);
        float highFog=gauss((p.y-3.24f)*.86f)*gauss((p.x-23.1f)*.289f);
        cool+=float3(.415f,.717f,.857f)*drift*(.0137f*lowFog+.0157f*highFog)*(.43f+1.16f*clouds);
        float3 slant=p-skyCenter();
        float3 axis=slant-WEST_RIM*dot(slant,WEST_RIM);
        float basin=exp(-sq3(axis)*.0084f)*fade(34.f,20.f,p.y);
        float nearBank=gauss((p.x+17.611f)*.097f)*gauss((p.z-80.f)*.056f)*low;
        float glare=gauss((p.x+15.6f)*.086f)*gauss((p.y-14.18f)*.092f)*gauss((p.z-99.7f)*.064f);
        cool+=float3(.63f,.913f,1.079f)*above*(.00239f*basin+.0064f*nearBank+.0043f*glare);
        // 湖上方漂移的薄霧將光柱打散，從上方看可見一道道不連續的透光帶。
        if(above>0.f){
            float sheen=fade(.21f,.63f,clouds);
            float layers=gauss((p.y-5.17f)*.213f)*(.19f+.831f*sheen);
            float3 blue=float3(.361f,.891f,1.141f)*(.0092f*haze+.00267f*bank);
            cool+=above*layers*blue;
            float f=dot(axis,float3(.573f,.223f,.781f))+.81f*b;
            float window=gauss((f+.13f)*.374f)+.37f*gauss((f-3.76f)*.49f);
            skylight+=above*float3(1.19f,.876f,.559f)*basin*(.000176f+.01011f*window*sq(sheen));
        }
        float3 lingering=float3(.741f,.821f,.797f)*(.00089f*depth+.00077f*plume)*low;
        sum+=weight*(skylight+cool+lingering)*exp(-.008f*t);
    }
    return sum*stride;
}
// 以深度分層的稀疏粒子場取樣光柱中的懸浮微粒。位置固定在世界座標，
// 只有緩慢的沉降和氣流運動。鏡頭移動時，每一層會有不同的視差。
inline float3 driftDust(float3 o,float3 d,float end,float spread,float tm,texture2d_array<float> shafts){
    if(d.z<.23f||end<3.4f||o.z<26.f||o.z>98.f)return 0;
    float t0=max(1.47f,(52.f-o.z)/d.z),t1=min(end,(102.f-o.z)/d.z);
    if(t0>=t1||min(o.x+d.x*t0,o.x+d.x*t1)>13.f)return 0;
    float3 sum=0;
    int first=int((o.z+d.z*t0)*.847f);
    int last=int((o.z+d.z*t1)*.847f);
    for(int j=first;j<=last;j++){
        uint layer=scramble(uint(j)*3919u);
        float z=(float(j)+rnd(layer+6u))/.847f+.162f*sin(.216f*tm+TAU*rnd(layer+5u));
        float t=(z-o.z)/d.z;
        if(t<t0||t>t1)continue;
        float3 p=o+t*d;
        if(p.y<0.f||p.y>39.1f||p.x>8.f||p.x< -31.f)continue;
        float3 from=p-SKYLIGHT;
        float r1=sq3(from-SUN*dot(from,SUN));
        float3 west=p-skyCenter();
        float r2=sq3(west-WEST_RIM*dot(west,WEST_RIM));
        if(min(r1,r2)>113.f)continue;
        float speed=rnd(layer+27u);
        float2 uv=float2(p.x-.081f*tm,p.y+.144f*tm);
        uv+=.69f*float2(sin(.373f*tm+TAU*speed),cos(.291f*tm+3.417f*j));
        uv*=1.391f;
        int2 grid=int2(floor(uv));
        uint seed=layer+as_type<uint>(grid.x)*942479u+as_type<uint>(grid.y)*91331u;
        float2 xy=fract(uv)-.223f-.554f*float2(rnd(seed),rnd(seed+173u));
        float lofty=fade(.12f,-.54f,d.y);
        float size=(.0029f+.011f*sq(rnd(seed+1225u)))*(1.f+.36f*lofty);
        float footprint=.249f*spread*t;
        float area=size*size+footprint*footprint;
        float dist=(sq2(xy)-sq(dot(xy,d.xy)))*.517f;
        if(dist>6.37f*area)continue;
        float2 light=wellLight(p,.067f,shafts);
        float2 side=wellLight(p,.086f,shafts,1);
        float strength=light.x*exp(-r1*.016f)+side.x*exp(-r2*.021f)*.48f;
        float sparkling=exp(-dist/area)*(size*size/area)*fade(1.47f,7.4f,t)*fade(.23f,.61f,d.z);
        float wiggle=.39f+.61f*sq(sin(rnd(seed+751u)*TAU+tm*(.93f+.731f*speed)));
        float3 hue=mix(float3(1.31f,.853f,.421f),float3(.77f,.946f,1.06f),rnd(seed+777u));
        sum+=hue*(.039f+.749f*sq(rnd(seed+863u)))*strength*sparkling*wiggle*(1.f+1.41f*lofty);
    }
    return sum;
}
inline float3 fogScatter(float3 o,float3 d,float len,float t,float phase,texture2d_array<float> shafts){
    float lake=fade(23,42,o.z+len*.44f*d.z);
    float3 p=o+d*len*.55f;
    float low=exp(-max(0.f,p.y)*.275f);
    float3 base=mix(float3(.013,.030,.057),float3(.017,.052,.079),lake)*(.62f+.39f*low);
    base*=1-.58f*lake*fade(5.f,22.f,p.y);
    float coast=fade(43.f,74.f,p.z)*fade(13.f,65.f,len);
    float horizon=fade(-.61f,-.22f,d.y);
    float skylit=.56f+.44f*gauss((p.y-8.f)*.072f);
    base+=coast*float3(.012f,.035f,.049f)*horizon*skylit;
    float3 fog=base;
    if(lake>.002f){
        // 只積分穿過天窗投影的距離。光柱的位置由石縫決定，水面反射與主視線共用。
        float L=sunScatter(o,d,len,phase,t,shafts,0);
        float B=sunScatter(o,d,len,phase,t,shafts,1);
        float west=sunScatter(o,d,len,phase,t,shafts,2);
        float east=sunScatter(o,d,len,phase,t,shafts,3);
        float facing=sat(dot(d,SUN));
        float phaseSun=.82f-.429f*powr(facing,4.1f)+.093f*powr(facing,69.f);
        float3 light=float3(1.f,.681f,.407f);
        float exposure=lake/max(.045f,1.f-exp(-.0076f*len));
        float diffuse=fade(-.13f,-.64f,d.y);
        float3 dust=lakeAerosol(o,d,len,t,phase)*fade(8.7f,41.f,len);
        float3 beam=light*phaseSun*.00972f*L+float3(.511f,.672f,.817f)*(.00067f*(B+west+east));
        beam*=1.f-.29f*diffuse;
        fog+=exposure*(beam+dust);
        float3 a=float3(-2.f,0,80)-o;
        float dist=length(a.xz-d.xz*min(len,max(0.f,dot(d.xz,a.xz)/max(.001f,sq2(d.xz)))));
        fog+=ICE*.054f*gauss(.052f*dist)*low;
    }
    float hall=fade(3.72f,7.8f,p.z)*fade(32.51f,24.31f,p.z);
    if(hall>.001f){
        float3 window=float3(1.14f,20.91f,24.1f);
        float3 slope=normalize(float3(.118f,1.f,.183f));
        float3 u=o-window;
        float3 q=u-dot(slope,u)*slope;
        float3 inc=d-dot(slope,d)*slope;
        float3 color=float3(.587f,.756f,.957f);
        float3 mist=float3(.136f,.288f,.402f);
        float3 volume=0;
        float stride=len/17.f;
        for(int j=0;j<17;j++){
            float s=(float(j)+phase)*stride;
            float3 pt=o+d*s;
            float3 perp=q+inc*s;
            float height=pt.y;
            float z=fade(.36f,11.14f,height)*fade(27.f,18.f,height);
            float2 uv=perp.xz;
            float silver=exp(-sq2(uv*float2(.22f,.23f)));
            float seam=gauss((uv.x-.42f*uv.y-.21f)*1.36f);
            float stripe=noise2(uv*float2(1.16f,1.63f));
            float area=gauss(length(pt-window)*.206f);
            float noise=fbm(uv*.61f-float2(.013f,.021f)*t+.014f*height);
            float shaft=silver*(.14f+.72f*noise+.32f*stripe+.22f*seam);
            float lateral=gauss((pt.z-24.68f)*.183f)*gauss((pt.x+1.92f)*.135f);
            float settle=gauss((pt.y-2.37f)*.673f)*gauss((pt.z-24.73f)*.284f)*gauss((pt.x+3.6f)*.27f);
            float w=fbm(float2(.63f*pt.x-.21f*pt.z+.131f*t,1.38f*height+.18f*pt.z-.023f*t));
            float haze=fade(.28f,.71f,w)*(.427f+.53f*stripe);
            volume+=color*(z*(.0082f*shaft+.0213f*area)*(.66f+.61f*w)+.044f*settle*haze);
            volume+=mist*lateral*(.008f+.0107f*haze);
        }
        fog+=hall*volume*(stride/max(.061f,1-exp(-.018f*len)));
    }
    float violet=gauss((p.z-16.27f)*.141f)*gauss((p.x+4.14f)*.32f);
    float3 lightAir=(fog+AMETHYST*.047f*violet)*mix(.19f,1.f,fade(2,8,o.z));
    if(o.z<2.21f){
        float2 dir=d.xz+d.y*float2(.12f,-.49f);
        float2 xy=o.xz+float2(.429f,-.831f)+o.y*float2(.12f,-.49f);
        float amount=0.f;
        float end=min(len,1.5f);
        for(int j=0;j<16;j++){
            float s=end*(j+.5f)/16.f;
            float2 q=xy+s*dir;
            float hole=gauss(length(q)*7.13f)*fade(-.038f,.27f,o.y+d.y*s);
            amount+=hole*(.16f+1.42f*fbm(q*26.f));
        }
        lightAir+=float3(.126f,.623f,.784f)*(amount/16.f)*end*6.42f/max(len,.26f);
        // 晶脈上方的窄縫只照亮靠水面的薄霧。沿視線積分，岩棚遮住的部分不會透光。
        if(o.z<.45f&&len>.035f){
            float3 off=o-float3(.109f,.063f,.09f);
            float3 axis=float3(.657f,1.f,.054f);
            float2 q=(off.xz-axis.xz*off.y)*float2(34.1f,19.4f);
            float2 v=(d.xz-axis.xz*d.y)*float2(34.1f,19.4f);
            float near=clamp(-dot(q,v)/max(.0001f,sq2(v)),0.f,len);
            float width=min(.273f,1.86f*rsqrt(max(.001f,sq2(v))));
            float a=max(0.f,near-width),b=min(len,near+width);
            float slot=0.f;
            for(int j=0;j<8;j++){
                float s=mix(a,b,(j+.5f)*.125f);
                float2 w=q+s*v;
                float y=o.y+d.y*s;
                float hole=exp(-sq2(w))*(.179f+.83f*gauss((w.x+.28f*w.y)*1.43f));
                slot+=hole*fade(.011f,.076f,y)*fade(.217f,.123f,y);
            }
            lightAir+=float3(.983f,.91f,.61f)*(slot*.125f)*(b-a)*11.24f/max(len,.025f);
        }
    }
    return lightAir;
}
// 出口的暖光穿透向岩縫飄回的水霧，最遠只積分到水幕前緣。
inline float4 spillLight(float3 o,float3 d,float len,float tm,float phase){
    if(d.z<.087f||o.z>=32.2f||o.z+d.z*len<26.8f)return 0;
    float start=max(.0f,(26.8f-o.z)/d.z);
    float end=min(len,(32.2f-o.z)/d.z);
    if(end<=start)return 0;
    float weight=0,light=0;
    float stride=(end-start)/21.f;
    for(int j=0;j<21;j++){
        float3 p=o+d*(start+stride*(float(j)+phase));
        float2 q=p.xz-float2(7.42f,31.44f)-float2(.619f,.183f)*(p.y-2.22f);
        float width=fade(3.27f,.1f,p.y);
        float plume=exp(-sq2(q*float2(1.18f,1.23f)));
        float thin=gauss((q.x-.38f*q.y)*5.3f);
        float ray=gauss(length(q)*2.64f);
        float x=fade(3.76f,1.4f,p.y)*fade(-.3f,.36f,p.y);
        float c=fbm(float2(p.x+.76f*p.z,p.y-.079f*tm)+.16f*tm);
        float scale=exp(-sq((p.z-30.87f)*.54f)-sq((p.x-7.1f)*.62f));
        float rho=x*scale*(.22f+.57f*c+.41f*width)*(.3f+.72f*plume);
        light+=rho*(.051f+(plume*.21f+ray*.13f+thin*.054f)*(.26f+1.43f*noise2(q*5.f)))*(.57f+2.33f*sq(1-width));
        weight+=rho;
    }
    float3 q=float3(7.53f,2.14f,31.51f)-o;
    float3 edge=q-d*clamp(dot(q,d),start,end);
    float halo=exp(-5.1f*sq3(edge));
    float3 core=GOLD*(.21f*halo+5.61f*sq(sq(halo)));
    float3 alt=float3(7.16f,1.81f,30.67f)-o;
    float3 v=alt-d*clamp(dot(d,alt),start,end);
    float disk=exp(-17.3f*sq3(v));
    float col=gauss((v.x-.73f*v.y)*5.18f)*gauss(v.y*1.03f)*gauss(v.z*2.3f);
    core+=float3(1.f,.77f,.494f)*(.068f*col+1.13f*disk+16.3f*sq(sq(disk)));
    core*=fade(7.48f,10.53f,length(q));
    float a=1-exp(-weight*stride*.57f);
    return float4(core+float3(1.f,.708f,.482f)*stride*light,a)*fade(3.49f,6.74f,length(q))*fade(1.51f,3.54f,end);
}
inline float airWeight(float3 p){
    return mix(.0076f,.022f,fade(30.f,12.f,p.z));
}
