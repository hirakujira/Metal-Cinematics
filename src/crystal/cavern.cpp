#include "world.hpp"
namespace grotto {

#include "skylight.hpp"
void World::cavern(){
    erosion=westRecess;
    // 湖岸、天窗與航線各有自己的座標系，避免轉向時遠處的洞壁跟著鏡頭移動。
    auto face=[&](float u,float v){
        float a=(u-.5f)*5.24f;
        float d=cosf(a),s=sinf(a);
        float h=77.f*v-14;
        float f=rough(19*s+1.2f*v,20*d-.54f*v);
        float g=rough(58*s+6*v,62*d-4*v);
        float j=rough(188*s+v*8,191*d+v*.13f);
        float bend=rough(6*s+v,5*d+.76f*v);
        float shelf=rough(11*s+5*d,13*v+1.46f*d);
        float r=61.f+13.f*bend+10.6f*f+4.53f*g+2.18f*j+3.11f*shelf;
        r-=9.f*smooth(.67f,1,v)+7.f*smooth(.31f,.12f,v);
        r+=2.41f*disp(s*11+5*d,v*9);
        r+=22.4f*smooth(.26f,.74f,s);
        return V{r*s*.96f,h+shelf*2.f+1.35f*g+j*.46f,kLakeZ+d*r};
    };
    surface(draft?612:1284,draft?168:408,face,Cliff,.95f,false);
    for(int i=0;i<110;i++){
        float u=rng(),v=rng(.23f,.85f);
        V p=face(u,v);
        float az=(u-.5f)*5.24f;
        float w=rng(1.55f,6.f);
        boulder(p,{w,rng(8,32),rng(2,8)},rng.pick(12)+28,Wall,az,1.21f);
    }
    erosion=nullptr;
    // 以入射光的正交截面描述裂口。不同深度的層理各有破碎邊緣，兩岸高低不一。
    const V run=unit(crossp(up,SUN)),rise=crossp(SUN,run);
    auto cut=[&](float u,float t){
        float angle=2*kPi*(u==1.f?0.f:u);
        float x=cosf(angle),z=sinf(angle);
        float block=rough(x*3.46f+1.67f,z*3.71f+1.53f);
        float edge=rough(8.13f*x+.47f*t,10.71f*z-.42f*t);
        float chips=rough(x*29.16f-t,z*35.41f+.8f*t);
        float grit=rough(x*99.52f+.4f*t,101.f*z+1.46f*t);
        float cleavage=rough(3.19f*x+6.1f*t,3.14f*z+1.27f*t);
        float r=1.f+.21f*block+.152f*edge+.079f*chips+.028f*grit+.075f*cleavage;
        // 斷層兩岸不平行。短軸的錯動和一側崩解的岩唇在洞口留下凹凸。
        float shear=std::max(0.f,.831f*z+.551f*x);
        r*=1.f-.31f*powf(shear,11.f)+.127f*sinf(3.f*angle+1.43f)+.051f*sinf(6.f*angle-.83f);
        r+=.21f*t*t+.049f*sinf(13.2f*t+.67f*edge);
        float a=1.07f+((5.06f+1.06f*z)*z-3.36f*x)*r-.29f*smooth(.38f,.98f,x);
        float b=.61f+(8.33f*x-2.36f*z)*r+.37f*smooth(.33f,.91f,x);
        float d=rimDepth()+2.17f*block+1.04f*edge+.46f*chips+.17f*grit+1.34f*x-4.73f*z;
        d+=t*(4.07f+1.13f*edge+.78f*x);
        return SKYLIGHT+a*run+b*rise+d*SUN;
    };
    auto roof=[&](float u,float v){
        V lip=cut(u,0.f);
        if(v==0.f)return lip;
        float angle=2*kPi*(u==1.f?0.f:u);
        float x=cosf(angle),z=sinf(angle);
        float shift=rough(x*4.67f,z*3.82f);
        V origin=SKYLIGHT+SUN*rimDepth()+run*1.07f+rise*.61f;
        V base=origin+run*(5.06f*z-3.36f*x)+rise*(8.33f*x-2.36f*z)+SUN*(1.34f*x-4.73f*z);
        float r=v*(4.3f+3.8f*v);
        V p=mix(lip,base,smooth(0.f,.121f,v))+V{x*19.18f*r,0,z*13.6f*r};
        V far={-39.f,52.f,109.f};
        far+=V{x*19.18f,0,z*13.6f}*(1.f+shift*.201f+.034f*rough(x*24,z*17));
        float ease=smooth(.0f,.76f,v);
        p.x+=ease*(far.x-base.x);p.z+=ease*(far.z-base.z);
        float h=rough(p.x*.052f,p.z*.067f)*9.32f+rough(p.x*.186f,p.z*.17f)*3.6f+rough(p.x*.76f,p.z*.79f)*1.25f;
        float y=52.f+26.f*smooth(82.f,41.f,p.z)+h+2.1f*disp(p.x*.08f,p.z*.08f);
        // 上方地層沿著西壁降到破口，再向湖東的鐘乳石根部伸展。
        float arch=smooth(57,69,p.z)*smooth(112,91,p.z)*smooth(-60,-34,p.x)*smooth(58,25,p.x);
        float summit=45.83f+.49f*h+1.17f*rough(p.x*.223f,p.z*.32f)+2.1f*disp(p.x*.091f,p.z*.087f);
        y=mix(y,summit,arch);
        float ridge=smooth(-18.f,-32.f,p.x)*smooth(79.f,92.f,p.z)*smooth(125.f,110.f,p.z);
        float slope=32.1f+.46f*h+1.63f*rough(p.x*.17f,p.z*.421f);
        y=mix(y,slope,ridge);
        p.y=mix(lip.y,y,smooth(.0f,mix(.114f,.081f,ridge),v));
        float slab=smooth(0,.029f,v)*smooth(.24f,.095f,v)*(1.f-.41f*ridge);
        p.y+=slab*(2.41f*rough(p.x*.29f,p.z*.51f)+.83f*rough(p.x*1.73f,p.z*1.12f));
        return p;
    };
    // 西緣的頂板沿岩層向湖岸下降，穿入既有岩壁。保持洞口的原頂點，
    // 讓外坡和內壁之間的厚度逐步增加，留出不規則的小段屋簷。
    auto ceiling=[&](float u,float v){
        V p=roof(u,v);
        float west=smooth(72.f,85.f,p.z)*smooth(121.f,106.f,p.z)*smooth(.0f,.043f,v);
        float slope=-p.x+.91f*rough(p.x*.26f,p.z*.13f)+.91f*rough(p.z*.73f,.76f*p.x);
        float bank=smooth(35.4f,46.9f,slope)*smooth(96.f,68.f,-p.x);
        float seat=10.8f+3.31f*rough(.19f*p.x,.14f*p.z)+1.87f*rough(.55f*p.x,.84f*p.z);
        float weight=west*bank;
        p.y=mix(p.y,seat,weight);
        float face=weight*(1.f-weight)*4.f;
        float bedding=rough(p.x*.177f+p.y*.34f,p.z*.513f)+.57f*rough(.881f*p.y,p.z*.772f);
        p.x+=face*(1.73f*bedding+disp(.18f*p.y,.12f*p.z));
        return p;
    };
    int rings=draft?380:862;
    // 頂板和破裂斷面沿相同邊界反向接合。斷面的外圈向天空敞開。
    roofMesh={uint32_t(vertices.size()),uint32_t(rings)};
    roofMesh.index=indices.size();
    surface(rings,draft?127:288,ceiling,Wall);
    roofMesh.rim=uint32_t(vertices.size());
    surface(rings,draft?24:51,[&](float u,float v){return cut(u,1-v);},SkylightRim);
    roofMesh.end=uint32_t(vertices.size());
    // 洞頂、斷面和山坡連成同一塊有厚度的岩層。外坡由上緣向四周延展，
    // 不能在視線前方另立一道擋光的環牆。
    surface(rings,draft?74:146,[&](float u,float t){
        float v=1.f-t;
        V outer=cut(u,1.f);
        if(v==0.f)return outer;
        V p=roof(u,v);
        float h=8.3f+3.14f*rough(.062f*p.x,.053f*p.z)+1.78f*rough(.32f*p.x,.13f*p.z);
        V thickness=mix(outer-cut(u,0.f),up*h,smooth(0,.21f,v));
        return p+thickness;
    },Wall);
    roofMesh.exterior=uint32_t(vertices.size());
    // 遠側沿同一組頂點閉合，讓洞頂斷面有確定的內外之分。
    surface(rings,1,[&](float u,float v){
        uint32_t i=uint32_t(lroundf(u*rings));
        uint32_t edge=v==0.f?roofMesh.rim-rings-1:roofMesh.end;
        return pos(vertices[edge+i].p);
    },Wall);
    roofMesh.limit=uint32_t(vertices.size());
    roofMesh.endIndex=indices.size();
    for(int i=0;i<412;i++){
        V p=ceiling(rng(),powf(rng(),2.1f)*.52f);
        float rad=rng(.21f,2.52f);
        if(p.z<87&&p.x<12&&p.x>-18)continue;
        V q=p-SKYLIGHT;
        if(fabsf(simd::dot(q,run))<10.f&&fabsf(simd::dot(q,rise))<19.f)continue;
        float length=rng(3.3f,9.1f)*rad;
        if(p.y>22.f)tooth(p+up*rad,-up*length,rad,i<30?22:10,Wall,true);
    }
    // 滴水處在邊緣形成短而斷續的鐘乳石，讓本身的投影分開日照。
    for(int i=0;i<81;i++){
        float u=rng();
        V p=ceiling(u,rng(.003f,.031f)),q=p-SKYLIGHT;
        float a=simd::dot(q,run),b=simd::dot(q,rise);
        if(fabsf(a)<3.9f&&b<10.41f&&b> -7.f)continue;
        float r=rng(.071f,.47f);
        tooth(p+up*r,V{.037f,-1.f,.041f}*rng(2.41f,7.13f)*r,r,16,Wall,true);
    }
    erosion=westRecess;
    for(int i=0;i<18;i++){
        V p=face(rng(.29f,.68f),rng(.32f,.85f));
        boulder(p,{rng(7,13),rng(3,12),rng(4,9)},46,Wall,rng.angle(),1.4f);
    }
    erosion=nullptr;
}
void World::traverse(){
    rng=Random(219);
    // 水面上方由幾道錯開的岩棚圍合。紫晶生於懸崖，岩拱只在出口跨過航線。
    boulder({-5,1.55f,1.2f},{3.5f,3.2f,4.3f},56,Obsidian);
    boulder({2.95f,1.6f,1.13f},{2.1f,2.6f,4.1f},67,Wall);
    boulder({1.86f,2.46f,2.58f},{2.17f,1.62f,3.34f},77,Wall,.11f);
    boulder({-.4f,4.27f,.06f},{4.37f,2.36f,5.2f},72,Wall);
    for(int i=0;i<32;i++){
        float x=rng(-2.5f,1.7f);
        tooth({x,2.4f,rng(.64f,3.48f)},-up*rng(.54f,1.31f),rng(.054f,.24f),11,Wall);
    }
    boulder({-7.f,6.f,6.66f},{3.56f,12.4f,8.56f},50,Wall,-.37f);
    boulder({8.2f,6.f,6.03f},{4.37f,11.23f,5.39f},47,Wall,.3f);
    boulder({-14.65f,11.6f,17.52f},{6.71f,16.8f,8.53f},82,Wall,.35f);
    boulder({16.8f,8.64f,16.17f},{6.31f,18.89f,10.55f},71,Wall);
    boulder({-2,35.8f,18.7f},{13.6f,5.67f,8.41f},76,Wall,.12);
    boulder({18.5f,27.5f,8.97f},{7.96f,5.92f,17.02f},76,Wall);
    for(int i=0;i<31;i++){
        float x=rng(-12,14);
        tooth({x,32.4f,rng(5,24)},-up*rng(2,12),rng(.53f,1.46f),14,Wall);
    }
    boulder({-16.49f,8.1f,27.2f},{7.58f,15.2f,6.7f},90,Wall,.14);
    boulder({18.57f,5.37f,25.7f},{6.05f,14.03f,7.4f},99,Wall,.36);
    boulder({12.71f,7.84f,29.32f},{6.83f,3.02f,4.31f},98,Wall,-.15,.7f);
    boulder({-9.f,10.5f,33.38f},{5.8f,14.1f,5.11f},69,Wall,-.42f);
    boulder({2.74f,2.22f,29.51f},{1.69f,1.54f,3.12f},50,Obsidian,.4f);
    boulder({12.86f,.24f,28.39f},{2.91f,2.28f,4.32f},74,Obsidian,-.32);
    for(int i=0;i<81;i++){
        float z=rng(7,32),r=rng(.3f,1.7f);
        float x=z*.33f+(rng.pick(2)?1:-1)*rng(5,11);
        float level=rng(-.61f,.85f)-.54f*smooth(21.f,24.f,z)*smooth(28.f,25.f,z);
        if(z>10.4f&&z<18.42f&&fabsf(x)<2.88f)level-=1.54f;
        if(z>26.f&&z<28.36f&&x>2.74f&&x<4.75f){level-=.57f;x-=.41f;}
        boulder({x,level,z},{1.35f*r,.79f*r,r},18,Wall,rng.angle());
    }
    prism({-8.9f,16.666f,16.58f},{8.74f,-12.536f,2.151f},2.237f,Violet,.178f,.427f);
    prism({7.84f,1.883f,17.29f},{-6.18f,3.97f,.12f},1.151f,Frost,.147f,.395f);
    fan({-7.31f,-.18f,16.61f},{.26f,1,.15f},5.62f,14,Violet,.37f);
    fan({-6.1f,14.85f,17.61f},{.12f,-1,-.15f},4.32f,9,Violet,.57f);
    fan({-7.29f,.1f,24.87f},{.17f,1,-.14f},5.13f,8,Violet,.72f);
    fan({6.31f,1.84f,18.14f},{-.49f,1,-.14f},2.46f,12,Frost,.75f);
    // 第二根斜跨岩隙。將一塊寬晶面轉向航線，掠過時晶內的細紋有近距離視差。
    prism({5.34f,3.83f,21.41f},{-6.03f,-4.44f,1.317f},1.191f,Violet,.153f,1.55f);
    prism({8.46f,-1.72f,22.78f},{-3.38f,2.37f,-.21f},1.05f,Frost,.14f,.43f);
    for(int i=0;i<29;i++){
        float z=rng(7.f,28.f),side=rng.pick(2)?-1:1;
        float x=.25f*z+side*rng(4.85f,7.24f);
        if(side<0&&z>12.f&&z<28.f)x-=3.42f;
        if(x<0&&z>20.f&&z<22.f)x-=2.43f;
        fan({x,rng(-.21f,.35f),z},{-side*.45f,1,.26f},
            rng(.72f,2.9f),4+rng.pick(4),side<0?Violet:Frost,.82f);
    }
}
void World::shallows(){
    // 水滴右邊是一片順著細小斷層長出的淺色晶脈，尖端沒入水中。
    plate({.052f,-.0041f,.114f},{.121f,.052f,.012f},.0269f,-.044f);
    prism({.186f,.051f,.181f},{-.164f,-.064f,-.027f},.014f,Frost,.26f,.63f);
    prism({.256f,.043f,.111f},{-.127f,-.082f,-.071f},.013f,Frost,.29f,.35f);
    prism({.167f,.031f,.291f},{-.146f,-.052f,.015f},.0183f,Honey,.201f,.48f);
    prism({.354f,.123f,.199f},{-.132f,-.055f,-.017f},.021f,Frost,.216f,1.24f);
    // 鏡頭向水下滑行，在同一組斜斷層上看到完整的晶體板面。
    plate({-.103f,-.451f,1.564f},{.848f,.413f,-.041f},.114f,-.23f);
    prism({.281f,-.347f,1.494f},{.28f,.148f,-.019f},.045f,Frost,.24f,.78f);
    prism({.391f,-.316f,1.656f},{.281f,.21f,.097f},.051f,Frost,.24f,.18f);
    prism({.172f,-.514f,2.556f},{.349f,.214f,-.127f},.052f,Sea,.235f,.49f);
    prism({.395f,-.415f,2.484f},{.411f,.211f,.222f},.05f,Frost,.18f,.21f);
    prism({.278f,-.407f,2.38f},{.327f,.135f,.095f},.038f,Honey,.234f,.18f);
    auto bed=[&](float x,float z){
        float gravel=rough(13.f*x,9.f*z);
        float rock=rough(7.36f*x+1.81f*z,3.91f*z);
        float rise=smooth(.52f,1.44f,z)*smooth(2.87f,2.22f,z);
        float y=-.472f+.391f*(x+.12f)+.027f*gravel+.031f*rock;
        y+=.069f*smooth(.463f,.708f,x);
        float seam=smooth(.121f,.364f,x)*smooth(.983f,.624f,x);
        y-=.047f*seam*smooth(.994f,1.284f,z)*smooth(1.614f,1.488f,z);
        y-=.047f*(1.f-smooth(1.21f,1.52f,z));
        y-=.074f*smooth(1.76f,1.94f,z);
        return mix(height(x,z)-.046f,y,rise*smooth(-.366f,-.08f,x)*smooth(1.17f,.61f,x));
    };
    for(int i=0;i<47;i++){
        V p={rng(.52f,1.14f),0,rng(.09f,2.73f)};
        float near=smooth(.52f,.71f,p.z)*smooth(1.42f,1.09f,p.z)*smooth(.79f,.43f,p.x);
        p.y=std::max(height(p.x,p.z),bed(p.x,p.z))-.027f-.012f*near;
        // 後排的共生晶體受上方懸岩限制，讓板晶的生長稜與氣泡投在深水上。
        float rear=smooth(1.38f,1.78f,p.z)*smooth(.91f,.67f,p.x);
        fan(p,{-.33f-.61f*near,1,-.35f},rng(.063f,.24f)*(1.f-.54f*near)*(1.f-.631f*rear),5,rng.pick(2)?Frost:Sea,.78f);
    }
    rng=Random(9026);
    auto bank=[&](float x,float z){
        float crack=rough(17.f*x+12.f*z,32.f*z);
        float grain=rough(111.f*x,126.f*z);
        float seam=rough(4.f*x+3.f*z,z*8.f);
        float crest=-.065f+.448f*x+.014f*seam+.014f*crack+.006f*grain;
        crest-=1.38f*powf(z-.063f-.38f*x,2);
        float side=smooth(-.027f,.105f,x)*smooth(.84f,.51f,x);
        return mix(height(x,z)-.034f,crest,side*smooth(-.21f,-.054f,z)*smooth(.741f,.27f,z));
    };
    surface(262,205,[&](float a,float b){
        float x=mix(-.03f,.85f,a),z=mix(-.22f,.76f,b);
        return V{x,bank(x,z),z};
    },Obsidian,1.37f,false);
    for(int i=0;i<448;i++){
        float x=rng(.082f,.346f),z=rng(-.081f,.292f);
        float r=.00091f+.0124f*powf(rng(),2.73f);
        float y=bank(x,z)-r*.21f;
        boulder({x,y,z},{r*rng(.64f,1.6f),r*.79f,r*1.36f},i%5?8:13,
            i%7==0?Chalk:(i%3?Obsidian:Sinter),rng.angle(),1.42f);
    }
    shale({.221f,.024f,.078f},{.074f,.057f,.027f},up,.038f,.012f,76,147,Mineral);
    shale({.236f,.067f,.1f},{.065f,.041f,.021f},up,.04f,.016f,48,210,Chalk);
    shale({.188f,.022f,.098f},{.068f,.027f,.016f},up,.031f,.011f,68,74,Mineral);
    shale({.173f,.001f,.071f},{.041f,.016f,.017f},up,.024f,.014f,54,112,Obsidian);
    shale({.198f,.028f,.074f},{.087f,.05f,.018f},up,.023f,.009f,46,150,Mineral);
    shale({.228f,.064f,.209f},{.097f,.048f,.03f},up,.038f,.015f,76,141,Obsidian);
    shale({.138f,.022f,.207f},{.095f,.039f,.05f},up,.025f,.014f,49,151,Mineral);
    shale({.096f,.012f,.228f},{.056f,.028f,.006f},up,.038f,.015f,47,155,Obsidian);
    boulder({.237f,.325f,.319f},{.472f,.173f,.295f},96,Wall,.32f,1.18f);
    for(int i=0;i<63;i++){
        float x=rng(-.153f,.41f),h=rng(.046f,.128f);
        float y=.163f+.53f*fabsf(x-.027f)+rng(.021f,.09f);
        V p={x,y,rng(.266f,.686f)};
        boulder(p,{h,h*rng(.51f,1.06f),1.13f*h},19,i%4?Obsidian:Wall,rng.angle(),1.41f);
    }
    shale({-.018f,.226f,.264f},{.141f,-.061f,.008f},up,.117f,.094f,107,1123,Wall);
    shale({-.069f,.195f,.311f},{.056f,-.075f,.003f},front,.079f,.063f,87,451,Obsidian);
    shale({.047f,.216f,.44f},{.075f,.091f,.108f},front,.079f,.104f,83,364,Wall);
    shale({.477f,.225f,.707f},{.469f,.089f,.022f},up,.161f,.106f,107,218,Obsidian);
    // 入水處岩棚沿著斷層接到水線，下方保留潛行的通道。
    shale({.038f,.048f,1.039f},{.228f,.045f,-.043f},up,.162f,.086f,96,3709,Obsidian);
    shale({.315f,.213f,1.218f},{.604f,-.04f,.026f},up,.188f,.121f,112,792,Obsidian);
    shale({-.691f,.263f,1.114f},{-.078f,-.454f,-.136f},front,.083f,.061f,115,184,Wall);
    shale({-.512f,.006f,1.098f},{.204f,.018f,.326f},up,.081f,.031f,97,728,Wall);
    shale({-.658f,.018f,1.41f},{.421f,.078f,.061f},up,.254f,.102f,95,485,Wall);
    shale({-.505f,.622f,1.607f},{.34f,.552f,-.054f},front,.436f,.167f,104,911,Obsidian);
    shale({-.187f,.207f,1.397f},{.113f,.261f,-.101f},front,.117f,.214f,105,991,Wall);
    shale({-.372f,.001f,1.347f},{.21f,.036f,.128f},up,.153f,.038f,97,663,Obsidian);
    shale({-.536f,.251f,.941f},{-.018f,.213f,.029f},front,.048f,.03f,89,691,Wall);
    shale({-.13f,.174f,.321f},{.061f,-.062f,.012f},front,.047f,.039f,72,763,Wall);
    shale({-.039f,.176f,.278f},{.064f,-.048f,.018f},front,.036f,.063f,75,137,Obsidian);
    for(int i=0;i<34;i++){
        Random pieces(2391u+uint32_t(i));
        float x=pieces(-.144f,.106f);
        float y=.129f+.41f*fabsf(x+.011f)+pieces(.006f,.058f);
        V axis={pieces(-.046f,.026f),pieces(-.067f,-.026f),pieces(-.027f,.02f)};
        shale({x,y,pieces(.193f,.277f)},axis,front,pieces(.011f,.034f),pieces(.008f,.031f),37,933+i,i%6?Obsidian:Wall);
    }
    shale({-.396f,.019f,1.038f},{.293f,.017f,-.162f},up,.123f,.042f,92,1365,Obsidian);
    shale({-.37f,.092f,1.19f},{.127f,.118f,.153f},up,.096f,.066f,89,498,Wall);
    shale({-.621f,.292f,1.327f},{.118f,.416f,.15f},front,.156f,.111f,94,1069,Wall);
    shale({-.289f,.028f,.599f},{.097f,.011f,.054f},up,.036f,.018f,63,2311,Obsidian);
    shale({-.216f,.061f,.798f},{.141f,.029f,.123f},up,.079f,.047f,84,524,Obsidian);
    shale({.206f,.067f,.176f},{.041f,.017f,.029f},front,.021f,.035f,64,733,Mineral);
    shale({.142f,.017f,.104f},{.064f,.03f,.012f},up,.025f,.013f,59,741,Chalk);
    shale({.171f,.015f,.083f},{.04f,.031f,-.017f},up,.028f,.017f,61,749,Mineral);
    shale({.205f,.068f,.139f},{.025f,.018f,.002f},up,.033f,.021f,57,731,Chalk);
    shale({.197f,.049f,.177f},{.024f,.025f,.013f},up,.028f,.021f,55,155,Mineral);
    shale({.057f,.001f,.253f},{.034f,.018f,.014f},up,.049f,.024f,67,351,Wall);
    shale({.05f,.007f,.239f},{.017f,.011f,.012f},front,.013f,.013f,66,308,Wall);
    shale({.046f,.004f,.232f},{.02f,.013f,.014f},front,.013f,.016f,60,460,Obsidian);
    shale({.046f,.009f,.212f},{.013f,.012f,.004f},front,.007f,.003f,48,330,Mineral);
    shale({.05f,.006f,.209f},{.007f,.019f,.001f},front,.004f,.006f,43,331,Wall);
    shale({.032f,.006f,.19f},{.011f,.005f,.008f},up,.007f,.004f,51,312,Wall);
    shale({.042f,.006f,.197f},{.006f,.002f,.004f},front,.003f,.005f,46,411,Chalk);
    shale({.04f,.003f,.212f},{.017f,.007f,.013f},front,.003f,.007f,43,411,Wall);
    shale({.051f,.003f,.179f},{.007f,.006f,.009f},front,.011f,.009f,53,511,Mineral);
    shale({.077f,.026f,.201f},{.046f,.023f,-.013f},up,.022f,.011f,57,471,Wall);
    shale({.188f,.058f,.113f},{.021f,.033f,.024f},up,.02f,.014f,62,632,Mineral);
    shale({.226f,.06f,.172f},{.069f,.062f,.014f},up,.039f,.028f,76,729,Obsidian);
    shale({.234f,.081f,.151f},{.022f,.042f,.009f},front,.025f,.018f,66,743,Chalk);
    shale({.233f,.071f,.13f},{.029f,.026f,-.008f},front,.06f,.041f,78,747,Obsidian);
    shale({.205f,.044f,.133f},{.024f,.039f,.022f},front,.016f,.021f,76,741,Mineral);
    shale({.147f,.004f,.097f},{.042f,.021f,.011f},up,.019f,.015f,68,468,Mineral);
    shale({.171f,.043f,.128f},{.021f,.017f,.009f},front,.016f,.007f,51,684,Chalk);
    shale({.149f,.022f,.091f},{.022f,.014f,.012f},up,.013f,.013f,51,815,Obsidian);
    shale({-.064f,.164f,.221f},{.025f,.043f,.001f},front,.036f,.061f,91,567,Wall);
    shale({-.126f,.192f,.237f},{-.009f,.034f,.011f},front,.033f,.028f,96,593,Wall);
    shale({.026f,.154f,.269f},{.034f,.064f,.007f},front,.034f,.043f,92,816,Obsidian);
    shale({-.564f,.176f,.899f},{.087f,.142f,.042f},front,.043f,.059f,86,907,Wall);
    shale({-.458f,.034f,.741f},{.128f,-.018f,.027f},up,.078f,.054f,98,905,Wall);
    shale({-.468f,.036f,.903f},{.176f,.012f,-.026f},up,.112f,.055f,86,935,Obsidian);
    shale({-.704f,.428f,1.071f},{.161f,.312f,.015f},front,.123f,.166f,82,891,Wall);
    shale({.144f,.024f,.149f},{.021f,.018f,.009f},up,.027f,.016f,45,733,Chalk);
    shale({.206f,.032f,.131f},{.026f,.043f,.01f},front,.016f,.014f,69,717,Obsidian);
    shale({.171f,.012f,.04f},{.054f,.023f,-.002f},up,.038f,.013f,111,731,Obsidian);
    shale({.174f,.061f,.197f},{.071f,.029f,.018f},up,.047f,.018f,81,774,Obsidian);
    shale({.062f,.004f,.26f},{.031f,.018f,.009f},up,.033f,.014f,60,162,Obsidian);
    for(int i=0;i<74;i++){
        float r=rng(.084f,.411f),z=rng(3.09f,4.47f),x=rng(-1.52f,1.63f);
        float h=-.46f-.15f*rough(x*4.31f,z*.62f);
        boulder({x,h-r*.38f,z},{r,r*.84f,1.31f*r},15,i%4?Wall:Obsidian,rng.angle(),1.27f);
    }
    surface(232,268,[&](float a,float b){
        float x=mix(-.39f,1.19f,a),z=mix(.49f,2.97f,b);
        return V{x,bed(x,z),z};
    },Pebble,1.26f,false);
    for(int i=0;i<1117;i++){
        float x=rng(-.233f,.811f),z=rng(.745f,2.68f);
        float r=.0027f+powf(rng(),2.79f)*.042f;
        V p={x,bed(x,z)-.21f*r,z};
        boulder(p,{r*1.27f,r*.75f,r*.96f},r>.04f?15:8,i%9?Pebble:Sinter,rng.angle(),1.14f);
    }
    Random shelf(12359);
    for(int i=0;i<137;i++){
        float z=shelf(.74f,1.27f),x=shelf(.461f,.713f);
        float y=std::max(height(x,z),bed(x,z));
        float r=shelf(.0034f,.024f);
        float length=shelf(1.3f,3.4f);
        V n=unit(V{shelf(-1.41f,-.16f),shelf(.11f,1.f),shelf(-1.21f,.74f)});
        V p={x,y-.31f*r,z};
        shale(p,n*length*r,front,r,r*.76f,17,8721+i,i%7?Pebble:Mineral);
    }
    // 稜角被砂礫遮住的部位保留小段透明晶面。分散埋深，避免平切的晶根露在水中。
    for(int i=0;i<347;i++){
        float x=rng(-.163f,.642f),r=.0017f+.021f*powf(rng(),2.93f);
        float y=-.455f+.421f*(x+.12f)-rng(.011f,.063f)-.038f*smooth(.166f,.421f,x);
        boulder({x,y,rng(1.369f,1.518f)},{r*1.27f,r*.94f,r},15,i%6?Pebble:Mineral,rng.angle(),1.26f);
    }
    // 晶脈邊的碎片和細砂有真實高低差，讓同一道焦散能投射到不同深度。
    for(int i=0;i<947;i++){
        float x=rng(-.157f,.663f),z=rng(1.207f,1.709f);
        float r=.0012f+.018f*powf(rng(),3.2f);
        V p={x,bed(x,z),z};
        V axis=unit(V{1,rng(.19f,.67f),rng(-1.41f,.74f)});
        shale(p,axis*r*1.55f,up,r*1.04f,r*.65f,11,2006+i,i%7?Pebble:Mineral);
    }
    boulder({.111f,-.416f,1.297f},{.083f,.06f,.081f},59,Pebble,1.29f,.31f);
    boulder({.131f,-.402f,1.371f},{.063f,.049f,.04f},56,Pebble,1.46f,.42f);
    boulder({.226f,-.374f,1.451f},{.094f,.062f,.061f},61,Pebble,.161f,.39f);
    boulder({.026f,-.447f,1.424f},{.051f,.047f,.046f},58,Pebble,.91f,.47f);
    boulder({.031f,-.439f,1.345f},{.047f,.03f,.049f},43,Pebble,.44f,.53f);
    boulder({-.177f,-.509f,1.641f},{.122f,.067f,.096f},55,Pebble,1.06f,.41f);
    boulder({-.176f,-.487f,1.842f},{.139f,.091f,.138f},55,Obsidian,.46f,.62f);
    shale({.379f,-.32f,1.387f},{.167f,.064f,.041f},up,.077f,.048f,87,840,Mineral);
    shale({.43f,-.253f,1.442f},{.172f,.078f,.039f},up,.036f,.035f,60,855,Chalk);
    shale({.638f,-.137f,1.471f},{.111f,.066f,.029f},up,.107f,.048f,62,878,Mineral);
    shale({.754f,-.14f,1.423f},{.211f,.152f,-.069f},up,.284f,.093f,68,1857,Mineral);
    shale({.526f,-.265f,1.397f},{.174f,.132f,.032f},up,.094f,.067f,81,439,Chalk);
    shale({.368f,-.364f,1.29f},{.101f,.064f,.017f},up,.094f,.062f,78,391,Mineral);
    shale({-.067f,-.423f,1.99f},{.233f,.146f,.021f},up,.093f,.091f,88,394,Obsidian);
    shale({-.176f,-.527f,1.872f},{.204f,.162f,.079f},up,.117f,.057f,72,587,Wall);
    shale({-.213f,-.62f,2.133f},{.35f,.16f,.111f},up,.173f,.15f,66,390,Wall);
    boulder({-.089f,-.472f,1.499f},{.047f,.039f,.033f},45,Pebble,1.2f,.41f);
    boulder({-.034f,-.458f,1.488f},{.03f,.027f,.032f},39,Pebble,.813f,.31f);
    boulder({.165f,-.381f,1.48f},{.057f,.053f,.045f},51,Pebble,1.76f,.62f);
    boulder({.259f,-.322f,1.444f},{.042f,.037f,.041f},48,Pebble,.121f,.37f);
    boulder({.276f,-.304f,1.391f},{.056f,.051f,.036f},52,Pebble,1.81f,.64f);
    boulder({.106f,-.419f,1.461f},{.035f,.041f,.034f},48,Mineral,.87f,.62f);
    auto bar=[&](float x,float z){
        float s=smooth(.271f,.044f,z)*smooth(-.346f,-.186f,z)*smooth(-.36f,-.204f,x)*smooth(.301f,.109f,x);
        float y=-.074f+.014f*rough(12.f*x,12.f*z)+.007f*rough(42.f*x,20.f*z);
        return mix(height(x,z)-.031f,y,s);
    };
    surface(164,147,[&](float u,float v){
        float x=mix(-.36f,.301f,u),z=mix(-.346f,.271f,v);
        return V{x,bar(x,z),z};
    },Pebble,.84f,false);
    for(int i=0;i<1028;i++){
        float x=rng(-.228f,.192f),z=rng(-.204f,.207f);
        float r=.00144f+.0106f*powf(rng(),1.81f);
        boulder({x,bar(x,z),z},{r*1.19f,r*.61f,r*.92f},r>.01f?15:9,i%9?Pebble:Obsidian,rng.angle(),1.24f);
    }
    // 水花下的碎礫填入岩棚的凹窪，保留間隙讓焦散落到底部。
    Random scree(317801);
    for(int i=0;i<1702;i++){
        float x=scree(-.171f,.139f),z=scree(-.228f,-.008f);
        float r=.00071f+.0073f*powf(scree(),2.67f);
        float y=bar(x,z)+r*scree(.16f,.48f);
        V axis=V{1.f,scree(-.328f,.46f),scree(-.82f,.68f)}*r;
        shale({x,y,z},axis,up,r*scree(.64f,1.06f),r*scree(.33f,.78f),r>.005f?17:11,6500+i,i%11?Pebble:Mineral);
    }
    for(int i=0;i<21;i++){
        float x=rng(.53f,.921f),z=rng(1.87f,2.61f);
        fan({x,bed(x,z)-.05f,z},{-.28f,.97f,-.32f},rng(.037f,.141f),4,i%4?Frost:Sea,.97f);
    }
}
// 微距看見的次生礦脈沿著母岩裂面重新結晶。讓幾個較薄的截面
// 伸入水中，水下的鏡像與水上的礦皮才會在水線處相接。
void World::matrixVeins(){
    plate({.1383f,.0468f,.0992f},{.0723f,.0316f,.0171f},.0241f,-.173f);
    // 從晶面前方沿 Z 方向找出第一個相交的切面。將片狀礦皮的長軸投到
    // 面上，再沿內法線埋入一部分厚度，斜面和稜角上的碎片才不會懸空。
    auto flake=[&](const Crystal& gem,V p,V axis,float radius,float width,float thickness,
                   int cuts,int seed,int material){
        float begin=-10,end=10;
        V normal={0,0,-1};
        for(auto face:gem.plane){
            V n=pos(gem.ex)*face.x+pos(gem.ey)*face.y+pos(gem.ez)*face.z;
            float gap=face.w*gem.base.w-simd::dot(n,p-pos(gem.base));
            if(n.z<-.00001f){
                float d=gap/n.z;
                if(d>begin){begin=d;normal=n;}
            }else if(n.z>.00001f)end=std::min(end,gap/n.z);
            else if(gap<0)return;
        }
        if(begin>=end)return;
        p.z+=begin;
        V along=axis-normal*simd::dot(axis,normal);
        if(simd::length_squared(along)<1.e-7f)return;
        float depth=std::min(thickness,.38f*(end-begin));
        if(depth<.000008f)return;
        shale(p-normal*(depth*.43f),unit(along)*radius,normal,width,depth,cuts,seed,material);
    };
    const Crystal& plateGem=gems.back();
    Random pieces(81156);
    for(int i=0;i<122;i++){
        float t=pieces(-.017f,.05f);
        V p={.1683f+.21f*t,.0386f+t,.0815f+.31f*t};
        float r=.00033f+.0023f*powf(pieces(),3.08f);
        p.x+=pieces(-.0053f,.0073f);
        flake(plateGem,p,V{pieces(-.49f,.74f),1.f,.163f},1.18f*r,.69f*r,.41f*r,
              12,3711+i,i%4?Chalk:Obsidian);
    }
    plate({.1114f,.0046f,.0767f},{.0563f,.0362f,.011f},.0132f,.12f);
    plate({.0564f,-.0107f,.0914f},{.0736f,.0292f,.0023f},.0123f,-.059f);
    plate({.1362f,.0134f,.0791f},{.0661f,.0462f,.0091f},.0134f,.39f);
    // 氧化鐵和碎晶卡在上下兩片岩板的解理縫，鏡頭貼水向前時仍有視差。
    for(int i=0;i<356;i++){
        float s=pieces();
        float seam=.51f+.44f*cosf(23.f*s)+.24f*sinf(s*114.f);
        float r=pieces(.00016f,.0014f)*(.49f+.71f*seam);
        V p={.066f+.079f*s,-.0046f+.027f*s+pieces(-.004f,.006f)*seam,0};
        bool split=i%3==1;
        if(split)p=V{.1474f+.018f*s+pieces(-.004f,.003f)*seam,.0046f+.0438f*s,.058f};
        V axis=split?V{pieces(-.19f,.89f),1.f,.181f}:V{1.f,pieces(-.14f,.77f),.181f};
        flake(gems[gems.size()-(split?1:2)],p,axis,1.64f*r,.64f*r,.42f*r,12,8510+i,i%7?Mineral:Obsidian);
    }
    shale({.184f,.023f,.062f},{.058f,.042f,.006f},{-.61f,.73f,-.23f},.028f,.0156f,113,711,Mineral);
    shale({.15f,.017f,.074f},{.041f,.026f,.01f},{-.25f,.81f,-.61f},.018f,.009f,112,314,Chalk);
    plate({.079f,-.0128f,.0758f},{.067f,.0361f,-.0084f},.0143f,-.206f);
    plate({.116f,-.0037f,.054f},{.063f,.0462f,.0083f},.0168f,.115f);
    for(int i=0;i<489;i++){
        bool lower=i%3==2;
        float u=pieces();
        float ridge=.66f+.22f*sinf(u*26.19f)+.14f*cosf(u*71.f);
        float r=pieces(.00019f,.0017f)*ridge;
        float x=lower?.102f+.067f*u:.134f+.0171f*u;
        float y=lower?-.0115f+.0363f*u:.002f+.043f*u;
        float spread=pieces(-.005f,.005f)*ridge;
        V p={x+spread,y+spread*.23f+pieces(-.0016f,.0016f),0};
        V axis=lower?V{1.f,pieces(-.08f,.91f),-.16f}:V{pieces(-.36f,.81f),1.f,.063f};
        flake(gems[gems.size()-(lower?2:1)],p,axis,1.41f*r,.62f*r,.33f*r,
              13,11173+i,i%5?Obsidian:Chalk);
    }
    shale({.0417f,.0011f,.184f},{.02f,.0073f,.008f},{-.11f,.83f,-.62f},.019f,.0092f,99,503,Obsidian);
    shale({.0321f,-.001f,.161f},{.0147f,.0077f,.003f},up,.0129f,.0061f,72,632,Mineral);
    shale({.071f,.009f,.222f},{.033f,.015f,.017f},up,.031f,.0092f,83,714,Obsidian);
}
void World::build(){
    if(displacement.empty())readRockMap(minerals[3],true,mapW,mapH,displacement);
    if(relief.empty())readRockMap(minerals[9],true,reliefW,reliefH,relief);
    vertices.reserve(3000000);indices.reserve(13500000);
    floor();cavern();traverse();rng=Random(115);crystalIsland();shallows();detail();cleft();hall();reef();matrix();overgrowth();skylights();springs();matrixVeins();
}
} // namespace grotto
