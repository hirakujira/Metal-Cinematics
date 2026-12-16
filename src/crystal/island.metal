// 晶島側面的煙水晶、白水晶和碎屑共用解理與吸收模型。
// 光先通過鐵質礦皮，進入透明層後由內部裂面和背面決定透出的色光。
inline PrismPath islandPrism(instance_acceleration_structure tree,Scene sc,device const Crystal& g,float3 point,float3 d,float3 norm,int face,float eta,
                             float cone,RockMaps maps,float2 daylight){
    float r=g.base.w,h=g.ey.w,seed=g.ex.w;
    float3 start=localVector(g,point-g.base.xyz)/r,p=start;
    float t=p.y/h;
    float m=log2(max(1.f,cone*583.f/r));
    bool quartz=int(g.ez.w)==2,honey=int(g.ez.w)==3;
    bool tall=honey&&r>1.35f;
    float along=fade(.38f,.74f,dot(d,g.ey.xyz));
    float small=fade(.742f,.14f,r);
    float edge=0;
    float3 facet=polished(g,p,localVector(g,norm),face,edge);
    float2 st=float2(.447f*p.z+.381f*p.x,.24f*p.y+.047f*p.x-.032f*p.z)+float2(seed,seed*.77f);
    float3 quartzy=maps[21].sample(mirror,st,level(m)).rgb;
    float3 shard=maps[17].sample(mirror,st*1.51f+.57f,level(m+.61f)).rgb;
    float3 fleck=maps[8].sample(mirror,st*1.083f+.145f,level(m+.33f)).rgb;
    float chip=maps[26].sample(mirror,st*1.35f+.71f,level(m+.169f)).r;
    float2 slope=maps[1].sample(mirror,st*1.871f,level(m+.83f)).xy-.5f;
    float vein=maps[6].sample(mirror,st.yx*1.31f+.23f,level(m-.46f)).r;
    float cracks=fade(.243f,.80f,shard.g+.61f*vein+chip*.31f);
    float mineral=fade(.291f,.74f,fleck.r+.33f*shard.r+.176f*quartzy.r);
    float broken=fade(.28f,.729f,chip*.74f+vein*.87f+.534f*shard.r+.29f*fleck.g);
    float base=fade(.49f,.076f,t+mineral*.133f);
    float tip=fade(.67f,.878f,t+.061f*shard.g);
    float zone=gauss((t-.776f+.091f*p.x)*23.f)+gauss((t-.535f-.071f*p.z)*55.f);
    float weather=sat(.51f*base+.81f*edge+.16f*tip+.32f*zone+.45f*broken);
    float crust=weather*(.234f+.76f*mineral);
    float3 lobe=facet+float3(slope.x,slope.y,.21f*slope.x-slope.y)*(.017f+.24f*crust+.19f*sq(broken));
    float3 n=oriented(safeUnit(globalVector(g,lobe)),d);
    float3 light=SUN,high=skyBorder(point);
    float3 R=reflect(d,n),T=refract(d,n,eta);
    float F=fren(sat(dot(-d,n)),eta);
    float facing=sat(dot(R,light)),reach=sat(dot(R,high));
    float warm=powr(facing,15.f)+.71f*powr(reach,20.f);
    float sun=powr(facing,331.f)+.39f*powr(reach,221.f);
    float plate=fade(.047f,.841f,abs(facet.z));
    float cross=sat(.59f*sat(dot(-n,light))+.541f*sat(dot(n,high))+.31f*plate);
    float band=beam(projection(point))*(.33f+.921f*daylight.x);
    float3 gold=float3(1.39f,.882f,.481f);
    float3 white=float3(.803f,.877f,.934f);
    float3 cold=float3(.66f,.861f,1.09f);
    float axial=tall?along:0.f;
    float crownLight=sat(daylight.x+.51f*daylight.y);
    float coreLight=fade(.158f,2.87f,point.y)*(.37f+.63f*t);
    float fire=(.215f+.67f*band+.276f*small+.43f*crownLight)*(1-.9f*axial);
    float contact=powr(sat(seed*.884f+.194f),1.43f)*(.18f+.61f*coreLight+.53f*crownLight);
    float exposure=mix(.938f,.114f+.817f*contact,small);
    float3 tintLight=mix(float3(.741f,.864f,.946f),float3(1.16f,.93f,.707f),sat(.11f+.76f*crownLight-.67f*axial));
    float above=(.14f+.866f*tip+.51f*zone+.249f*base);
    float glow=fire*(.31f+cross+.58f*tip+edge);
    float3 shell=mix(white,gold,fade(.53f,.78f,quartzy.r+.18f*mineral));
    float silver=.169f*cracks+.516f*sq(vein)+sq(max(chip-.051f,0.f))+.036f*mineral;
    float3 grain=white*quartzy*quartzy*(.036f+.281f*crust+.084f*zone);
    float glint=(.071f+.28f*mineral+.92f*broken)*edge*edge;
    float3 L=grain*(.27f+cross)*(.611f+glow);
    L+=F*(cold*.023f+gold*fire*(warm*1.92f+sun*33.1f));
    L+=shell*silver*(.37f*above+.157f+1.391f*glow);
    L+=gold*(glint+chip*chip*.93f)*(.26f+.81f*glow+.73f*warm);
    L+=cold*.017f*plate*(.15f+cracks+.31f*edge);
    L+=gold*crownLight*(.012f+.71f*sq(chip)+.087f*edge)*(.26f+.74f*plate);
    float outer=gauss((point.z-79.42f)*.128f)*gauss((point.x+1.36f)*.111f);
    float tilt=1.f-.959f*fade(.241f,.568f,d.y);
    float3 H=safeUnit(light-d);
    float3 glintNormal=safeUnit(n+.134f*float3(slope,chip-.19f));
    float hot=powr(sat(dot(glintNormal,H)),39.f);
    float rim=fade(.39f,.12f,-dot(n,d));
    float scatter=fade(.06f,.84f,abs(dot(n,light)));
    float slip=fade(.16f,.8f,weather*.57f+chip*.42f+.51f*cracks+.31f*vein);
    float3 alabaster=mix(gold,float3(.82f,.974f,.949f),sat(.68f+.21f*point.x-.37f*warm));
    float3 sheen=alabaster*(.17f+.759f*tip+.24f*edge+.21f*small);
    sheen*=.083f+.613f*slip+1.47f*sq(chip)+1.78f*sq(vein)+.24f*rim;
    float3 star=gold*(.21f+.73f*slip+.82f*vein)*(hot*1.83f+sq(hot)*2.2f);
    float pearl=.116f+.283f*scatter+.31f*coreLight+.16f*small+.223f*band;
    L+=outer*tilt*(pearl*sheen*(.84f+.96f*chip)+star);
    L+=outer*tilt*alabaster*(.87f*chip+.46f*sq(vein)+.093f*edge)*small;
    // 透光的晶根接收透過大晶柱的折射和左側天窗的反射。陰面只留晶底散射，
    // 各自的微小斷面沿半角向量依次閃亮。
    float litSide=gauss((point.x+4.86f+.36f*(point.z-74.f))*.347f)*gauss((point.z-75.6f)*.369f);
    float sunPool=gauss((point.x+1.78f)*.137f)*gauss((point.z-76.73f)*.177f);
    float rootLight=sunPool*fade(8.6f,3.31f,point.y)+litSide;
    float3 warmFacet=safeUnit(n+.27f*globalVector(g,float3(slope.x,slope.y,chip-.16f)));
    float beamGloss=powr(sat(dot(warmFacet,H)),86.f);
    float windowGloss=powr(sat(dot(warmFacet,safeUnit(high-d))),64.f);
    float firefly=powr(sat(dot(n,safeUnit(safeUnit(float3(-5.7f,7.62f,78.9f)-point)-d))),152.f);
    float patch=sat(.17f+.49f*slip+.18f*cracks+.27f*tip+.77f*vein+.84f*chip);
    float3 ivory=mix(float3(.77f,.924f,.919f),float3(1.376f,.962f,.493f),sat(.23f+litSide+.138f*band));
    float3 sparkling=ivory*(beamGloss*5.1f+windowGloss*2.17f+firefly*6.9f)*(.107f+1.49f*patch);
    float substance=powr(sat(.31f*slip+.84f*chip+.46f*mineral+.24f*tip+.49f*vein+.341f*rim),2.43f);
    float iceLight=.036f+.179f*tip+.19f*edge+.72f*sq(vein)+.78f*sq(chip)+.31f*substance;
    float bright=.24f+.71f*scatter+.89f*slip+.87f*tip+1.4f*sq(chip);
    float3 scatterLight=ivory*iceLight*(.083f+.322f*bright)*(.33f+1.26f*coreLight);
    float3 floorLight=mix(float3(.07f,.343f,.252f),gold,.76f*litSide);
    L+=tilt*(rootLight*(.58f+1.17f*small)*(sparkling+scatterLight)+floorLight*rootLight*(.054f+.19f*tip));
    L+=tilt*float(tall)*(gold*sq(vein)*.88f+ivory*(.048f+.56f*sq(chip)+.31f*substance))*(.26f+tip+zone+cross);
    float backlit=fade(.214f,.471f,d.y)*float(tall);
    float3 frost=float3(.731f,.858f,.994f);
    L=L*(1.f-.57f*backlit)+frost*backlit*(.169f*sq(vein)+.14f*sq(chip)+.021f*cracks);
    // 內裂面受光與外殼的鏡射分開。陰面的水晶仍可映出天窗，
    // 但礦物沉積和晶根的接觸陰影會削弱內部的多次散射。
    float cut=dot(facet,float3(.537f,.215f,-.469f));
    float panel=fade(-.48f,.419f,cut);
    float depthShade=tall?.384f+.219f*panel+.081f*tip+.046f*zone:
                        .412f+.26f*panel+.117f*crownLight+.173f*seed;
    float clearLight=fade(.158f,.973f,substance+.59f*edge+.51f*patch);
    float bulk=mix(1.f,sat(depthShade+(.087f+.25f*clearLight)*clearLight),tilt);
    bulk*=1.f-.34f*base*(1.f-crownLight)*tilt;
    L*=bulk;
    L+=tilt*(star+sparkling*rootLight+.6f*gold*sq(beamGloss))*(1.f-bulk);
    if(tall){
        float2 layerUV=float2(.561f+.618f*p.z-.351f*p.x,.872f-.241f*p.y-.091f*p.z);
        float3 stain=maps[25].sample(mirror,layerUV,level(max(.0f,m-1.12f))).rgb;
        float cleave=fade(.143f,.62f,stain.r+.53f*chip+.17f*vein);
        float joint=gauss((t-.659f-.107f*p.x+.038f*p.z)*24.2f);
        float mask=tilt*(.164f+.918f*joint+.326f*tip)*(.137f+.79f*sq(cleave)+.814f*substance);
        L+=mask*mix(float3(.373f,.627f,.724f),gold,sat(.16f+.789f*panel+.37f*hot))*(.34f+.461f*hot);
    }
    // 斷面下的鐵質生長帶有較高吸收率。淡色尖端仍把主晶的綠光帶到岸邊，
    // 靠近根部的碎晶則在逆光裡留下琥珀色的薄邊。
    float basal=fade(2.19f,.46f,point.y)*outer+base*rootLight*.34f;
    float amber=gauss((point.x+2.17f-.29f*(point.z-76.f))*.193f);
    float weld=fade(.19f,.773f,.47f*chip+.671f*vein+.66f*mineral);
    float stripe=gauss((point.y-.167f*point.x-1.71f+.14f*cracks)*1.73f);
    float cutLight=fade(.18f,.79f,dot(n,light)+.316f*warm);
    float heat=(.22f+.91f*amber+.937f*stripe)*(.29f+1.17f*cutLight);
    L*=mix(float3(1.f),float3(1.06f,.823f,.563f),sat(.147f*rootLight+.59f*basal));
    L+=gold*heat*basal*(.027f+1.83f*sq(weld)+.74f*slip*slip+.44f*sq(edge));
    L+=gold*rootLight*tilt*sq(weld)*(.14f+.37f*cutLight+1.092f*warm);
    if(F>.99999f)return {point,R,float3(0),L*tintLight*exposure,R,F};
    float3 ray=localVector(g,T);
    float3 tint=honey?float3(.713f,.741f,.84f):quartz?float3(.78f,.837f,.87f):float3(.31f,.716f,.706f);
    float3 absorb=(.58f+.491f*min(r,1.61f))*(float3(.32f)+.67f*(1-tint)+.17f*base);
    absorb+=float3(.18f,.52f,.873f)*basal*(.36f+.74f*weld);
    float3 inside=mix(tint,gold,sat(.546f*band+.07f*warm+.14f*float(honey)));
    float3 through=float3((1-F)*(1-.52f*crust)*sqrt(bulk));
    float3 key=localVector(g,light);
    for(int j=0;j<6;j++){
        float3 wall=0;
        float len=exitBody(tree,sc,g,p,ray,wall);
        float3 tr=exp(-absorb*len);
        float3 mid=p+.537f*len*ray;
        float2 q=float2(.446f*mid.x-.519f*mid.z,.26f*mid.y+.182f*mid.z)+float2(.711f,seed);
        float3 clouds=maps[17].sample(mirror,q,level(m+.261f)).rgb;
        float3 strain=maps[21].sample(mirror,q*1.47f+.51f,level(m+.28f)).rgb;
        float glowCore=gauss((mid.y/h-.39f)*6.71f)+.74f*gauss((mid.y/h-.71f)*8.16f);
        float forward=powr(sat(dot(ray,key)),6.f);
        float field=fade(.18f,.71f,luma(clouds)+.389f*strain.g+.28f*zone);
        float3 body=inside*(.024f+.043f*field+.028f*cracks)+clouds*clouds*(.049f+.16f*field);
        float3 core=mix(float3(.089f,.259f,.266f),gold,.39f+.26f*float(honey));
        body+=fire*core*(glowCore*.166f+.39f*forward+.074f*small)*(.16f+field);
        body+=inside*(.13f+.42f*glow+.14f*tip)*field*field*small;
        float opacity=0;
        if(j<2)for(int i=0;i<5;i++){
            float4 plane=i==0?float4(.445f,.033f,.892f,.564f):
                         i==1?float4(-.848f,-.041f,.464f,.432f):
                         i==2?float4(.22f,.619f,-.774f,.21f*h):
                         i==3?float4(.427f,.603f,.599f,.403f*h):float4(.393f,.22f,.893f,.03f*h);
            float det=dot(plane.xyz,ray);
            if(abs(det)<1.e-5f)continue;
            float a=(plane.w-dot(p,plane.xyz))/det;
            if(a<0||a>=len)continue;
            float3 hit=p+a*ray;
            float2 coord=i<2?float2(.41f*hit.x-.49f*hit.z,.27f*hit.y-.091f*hit.z):
                             float2(-.42f*hit.x+.186f*hit.z,.331f*hit.z+.172f*hit.y);
            coord+=float2(seed+.674f*i,.53f+.72f*i);
            float lod=max(0.f,m-log2(.21f+abs(det)));
            float frost=maps[6].sample(mirror,coord,level(lod)).r;
            float solid=maps[26].sample(mirror,coord*1.71f+.23f,level(lod+.48f)).r;
            float3 slice=maps[17].sample(mirror,coord*.856f+.46f,level(lod)).rgb;
            float3 prism=maps[20].sample(mirror,coord*1.87f,level(lod+.33f)).rgb;
            float ang=powr(sat(dot(reflect(ray,safeUnit(plane.xyz)),key)),23.f);
            float3 striae=slice*slice*(.116f+.078f*field)+white*(.61f*sq(frost)+.51f*sq(solid));
            float3 mica=.25f*sq(frost)*gold+.414f*max(.0f,prism-float3(.036f,.164f,.163f));
            float strength=(.481f+.78f*ang+1.13f*fire)*fade(.0f,.051f,min(a,len-a));
            L+=through*exp(-absorb*a)*(striae+mica)*strength;
            opacity+=strength*(.136f*frost+.071f*slice.g);
        }
        L+=through*(1-tr)*body;
        through*=tr*exp(-opacity);
        p+=len*ray;
        float3 exitDir=refract(ray,-wall,1.f/eta);
        if(dot(exitDir,exitDir)>.01f){
            float transmit=1-fren(sat(dot(ray,wall)),1.f/eta);
            float3 outRay=safeUnit(globalVector(g,exitDir));
            float3 end=point+globalVector(g,p-start)*r;
            through*=transmit*(1-.894f*axial);
            L+=through*(.086f*capture(end,outRay)+.047f*tint)*(.53f+fire);
            return {end,outRay,through,L*tintLight*exposure,R,F};
        }
        ray=reflect(ray,wall);
        p-=wall*.000018f;
        if(peak(through)<.01f)break;
    }
    return {point,R,float3(0),L*tintLight*exposure,R,F};
}
inline PrismPath traceGem(instance_acceleration_structure tree,Scene sc,device const Crystal& g,float3 p,float3 d,float3 n,int face,float eta,float cone,RockMaps maps,texture2d_array<float> shafts,texture3d<float> fluence,float phase){
    if(int(g.ez.w)==4)return heartPrism(tree,sc,g,p,d,n,face,eta,cone,maps,fluence,phase);
    if(abs(g.base.z-79.f)<11.f&&abs(g.base.x+2.f)<13.f)return islandPrism(tree,sc,g,p,d,n,face,eta,cone,maps,wellLight(p,cone,shafts));
    return quartz(g,p,d,n,face,eta,cone,maps);
}
