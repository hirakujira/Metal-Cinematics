#include "world.hpp"
namespace grotto {
void World::hall(){
    // 主通道從側廳右側掠過。後方的直壁比近處的岩拱高數倍，讓穿出水面後能一路抬頭。
    rng=Random(32767);
    auto gallery=[&](float u,float v){
        float a=(u-.5f)*3.68f;
        float side=sinf(a),depth=cosf(a),y=mix(-3.f,36.f,v);
        float joint=rough(13.7f*side+.056f*y,14.8f*depth);
        float flute=rough(57.f*side,61.f*depth+.23f*y);
        float crinkle=rough(171.f*side,159.f*depth+.74f*y);
        float bed=rough(3.41f*side,.33f*y-2.62f*depth);
        float rad=16.13f+3.4f*joint+1.31f*flute+.56f*crinkle+1.26f*bed;
        rad+=.79f*disp(6.3f*side-5.8f*depth,v*5.76f);
        float x=-2.f+1.03f*side*rad;
        float z=16.88f+depth*rad;
        z-=smooth(1.31f,7.84f,x)*smooth(18.f,28.f,z)*5.62f;
        float arch=smooth(2.11f,4.52f,x)*smooth(13.37f,10.77f,x);
        y+=arch*smooth(14.f,-2.f,y)*8.36f;
        return V{x,y+.46f*bed+.11f*crinkle,z};
    };
    surface(draft?483:921,draft?153:301,gallery,Colonnade,1.34f,false);
    for(int j=0;j<116;j++){
        V p=gallery(rng(.044f,.96f),rng(.39f,.94f));
        float r=rng(.16f,1.28f);
        tooth(p,-up*r*rng(1.4f,6.33f),r,17,Colonnade,true);
    }
    // 懸垂的紫晶長在突出洞頂的黑色石灰岩層，旁邊有幾簇沿裂隙伸向冷光源的次生晶柱。
    boulder({-9.71f,13.67f,17.39f},{5.57f,5.01f,5.69f},77,Obsidian,-.336f,1.23f);
    boulder({-5.84f,18.58f,16.14f},{5.24f,5.45f,3.81f},56,Wall,.24f);
    crag({-6.44f,13.86f,17.81f},{.36f,-.57f,-.77f},{13.21f,8.29f,2.88f},Basalt,.66f);
    prism({-7.11f,.44f,15.33f},{.43f,8.4f,1.13f},.68f,Violet,.12f,.11f);
    prism({-6.16f,.27f,15.62f},{1.59f,4.38f,.96f},.641f,Violet,.19f,.37f);
    prism({-8.38f,2.1f,21.56f},{2.5f,6.1f,1.24f},.43f,Frost,.14f,.61f);
    fan({-5.59f,.57f,16.11f},{.37f,1,.18f},2.71f,14,Violet,.75f);
    for(int j=0;j<84;j++){
        float a=rng(.1f,1.f),r=rng(.19f,1.12f);
        V p={-5.88f+rng(-1.31f,.83f),.51f+1.17f*a,12.6f+9.17f*a};
        boulder(p,{r,r*1.79f,r*.78f},21,Basalt,-.66f,1.29f);
    }
    // 白晶根部的窄階和背後的水潭在轉入岩縫之前才被近景遮蔽。
    for(int j=0;j<4;j++){
        ledge({3.61f+.394f*j,0,20.54f},{-.17f,0,-1},6.49f,1.29f+.426f*j,.052f,.43f,CalciteRim);
        ledge({-8.93f-.43f*j,0,24.96f+.94f*j},{.96f,0,-.13f},8.07f+.24f*j,1.31f+.88f*j,-.037f,.57f,CalciteRim);
    }
    // 溫潤的前景石英斷面為鏡頭轉向水幕時提供近距離視差。
    prism({5.978f,-.513f,21.78f},{-2.408f,.778f,.59f},.59f,Frost,.171f,.687f);
    boulder({5.71f,.21f,21.61f},{1.12f,.51f,1.03f},51,Basalt,-.31f);
    boulder({5.46f,4.13f,21.72f},{1.26f,1.16f,1.46f},39,Basalt,.29f);
    for(int j=0;j<83;j++){
        V p={rng(-7.24f,-6.41f),rng(1.81f,5.97f),rng(12.49f,16.31f)};
        float r=rng(.23f,.84f);
        boulder(p,{.74f*r,r*rng(.94f,2.54f),r*.78f},17,Basalt,.54f,1.16f);
    }
    fan({-5.54f,3.81f,29.3f},{-.37f,1,.12f},3.92f,14,Frost,.62f);
    fan({-5.68f,3.84f,28.45f},{-.63f,1,.02f},1.67f,12,Violet,.51f);
    rng=Random(1601);
    crag({-7.38f,11.51f,15.38f},{.41f,-.58f,-.87f},{10.76f,4.64f,2.18f},Basalt,.89f);
    crag({-6.86f,4.15f,14.9f},{.89f,-.22f,-.49f},{6.36f,8.58f,1.38f},Basalt,.31f);
    prism({-5.87f,.26f,14.86f},{.59f,5.33f,.43f},.512f,Violet,.12f,.19f);
    prism({-6.68f,.31f,16.94f},{2.183f,4.103f,1.52f},.283f,Violet,.16f,.36f);
    for(int j=0;j<4;j++){
        float h=1.31f+j*.59f;
        ledge({3.61f+j*.398f,0,17.86f},{.54f,0,-.84f},5.12f,h,.09f,.437f,CalciteRim);
    }
    crag({4.26f,2.05f,15.65f},{-.52f,.14f,-.73f},{3.21f,1.53f,1.18f},CalciteRim,-.47f);
    // 含水層在白晶後方出露，細小水脈從岩唇下緣垂落。
    rng=Random(3539);
    ledge({4.82f,14.68f,24.77f},{1.f,0,-.16f},5.53f,1.23f,-.065f,.78f,Colonnade);
    for(int i=0;i<14;i++){
        float s=rng(.1f,.96f),x=4.58f+5.97f*s;
        boulder({x,16.27f-.42f*s,25.73f-.98f*s},{1.36f,.98f,1.37f},27,Colonnade,.32f,1.31f);
    }
    rng=Random(71733);
    crag({-5.72f,8.96f,15.33f},{.27f,-.66f,-.73f},{6.16f,3.83f,1.93f},Obsidian,-.61f);
    boulder({-6.97f,8.77f,14.81f},{2.73f,2.19f,1.83f},61,Basalt,-.14f,1.31f);
    crag({4.22f,2.46f,15.39f},{-.62f,.39f,-.66f},{2.27f,1.44f,1.56f},Basalt,1.47f);
    for(int i=0;i<121;i++){
        float u=rng(),x=3.52f+.94f*u;
        float r=rng(.029f,.193f);
        V p={x,2.49f+.063f*rough(1.76f*x,7.f*u)+rng(-.16f,.21f),15.57f+rng(-.14f,.87f)};
        boulder(p,{1.23f*r,.94f*r,r},15,i%6?Basalt:Mineral,rng.angle(),1.38f);
    }
    // 航線爬過一列低鈣華堤，斜跨水道的紫晶在俯進岩縫時才露出。
    // 岩唇的步距由沉積層決定，細流水蝕在同一條鉛直溝槽上。
    auto traverseRim=[&](float u,float v){
        float x=mix(-.79f,4.37f,u),z=mix(11.31f,15.35f,v);
        float notch=rough(8.31f*x,.43f*z),flute=rough(31.2f*x,.88f*z);
        float fold=rough(1.16f*x,.95f*z),seam=rough(6.71f*x,4.61f*z);
        float grit=rough(76.51f*x,51.24f*z);
        float along=z+.43f*x+.21f*fold+.054f*notch+.028f*flute;
        float age=x+.61f*along-8.11f+.074f*notch+.026f*flute+.052f*seam;
        float span=smooth(-.58f,.244f,x+.186f*fold)*smooth(11.6f,13.14f,z+.35f*fold);
        float depth=smooth(15.24f,13.65f,z+.32f*fold);
        float top=1.397f+.061f*x+.082f*notch+.024f*flute+.058f*seam+.017f*grit;
        for(int k=0;k<6;k++){
            float d=age-.771f*k;
            float height=.239f+.041f*rough(1.21f*k,along*.41f);
            float lip=expf(-powf((d-.064f)*16.2f,2));
            top+=height*smooth(-.037f,.083f,d)+.039f*lip;
            z-=.028f*lip;
        }
        // 右岸的沉積面向外逐漸沒入水下，前端繞過較硬的片岩層。
        float flank=smooth(2.83f,4.36f,x);
        x+=flank*(.42f*fold+.13f*seam+.059f*notch);
        top+=.121f*fold;
        return V{x,mix(-1.16f,top,span*depth*(1-flank)),z};
    };
    surface(draft?361:684,draft?201:391,traverseRim,CalciteRim,1.02f,false);
    shale({5.32f,1.18f,12.79f},{1.83f,.59f,-.714f},up,.894f,.72f,119,2034,Basalt);
    shale({5.47f,2.03f,12.85f},{1.72f,.61f,-.818f},up,.867f,.361f,127,2098,Shale);
    shale({5.16f,1.72f,12.21f},{1.37f,.43f,-.57f},up,.528f,.229f,103,1821,CalciteRim);
    shale({5.31f,.426f,11.79f},{1.68f,.53f,-.55f},up,.848f,.491f,115,1903,Shale);
    shale({4.71f,.239f,11.177f},{1.29f,.344f,-.427f},up,.469f,.16f,84,2273,Basalt);
    shale({4.42f,.314f,10.804f},{.55f,.372f,-.213f},front,.27f,.41f,96,1121,Shale);
    shale({3.76f,-.028f,10.568f},{.634f,.057f,-.236f},up,.438f,.16f,89,1281,CalciteRim);
    shale({3.82f,2.19f,13.12f},{1.278f,.54f,-.189f},up,.924f,.37f,107,428,Shale);
    shale({2.74f,2.33f,13.04f},{.67f,.248f,-.419f},up,.54f,.219f,113,449,Shale);
    shale({2.389f,2.131f,12.769f},{.761f,.271f,-.188f},up,.463f,.178f,83,458,Shale);
    shale({2.59f,2.51f,13.77f},{.81f,.223f,-.419f},up,.613f,.197f,99,550,CalciteRim);
    shale({.047f,1.153f,13.21f},{.391f,.096f,.109f},up,.217f,.144f,95,588,Shale);
    shale({.313f,1.117f,12.617f},{.696f,.247f,.144f},up,.319f,.161f,109,617,Basalt);
    shale({3.757f,3.174f,14.23f},{.842f,.463f,.834f},front,.339f,.304f,84,745,Basalt);
    // 白晶往斜上方長，交界的碎晶帶由 matrix 沿片岩與晶柱的實際交線沉積。
    shale({4.619f,2.912f,16.351f},{1.67f,.573f,-.581f},up,.938f,.534f,121,1881,Shale);
    shale({4.691f,3.297f,16.099f},{1.32f,.385f,-.372f},up,.507f,.271f,111,1941,Basalt);
    // 沉積物從每個淺盆的外緣向前長，薄簷下方留有凹陷與積水溝。
    for(int j=0;j<6;j++){
        auto step=[&](float u,float v){
            float x=mix(-1.13f,4.09f,u)+.189f*j;
            float seed=23.1f+33.69f*j;
            float bend=rough(1.34f*x,seed+.16f*v);
            float groove=rough(8.79f*x+.19f*j,seed+.36f*v);
            float rib=rough(31.74f*x-.14f*v,.36f*v+seed);
            float grain=rough(74.49f*x,seed+v*3.17f);
            float front=std::min(1.f,v/.618f),back=smooth(.63f,1.f,v);
            float lip=smooth(.43f,.625f,v)*(1.f-smooth(.626f,.727f,v));
            float crown=smooth(.541f,.661f,v);
            float lobe=.16f*bend+.044f*groove+.021f*rib+.006f*grain;
            float apron=.177f*sinf(2.94f*x+.391f*seed)+lobe;
            float z=10.53f+.338f*j+.122f*x+apron-.108f*lip+.133f*(1.f-front)+1.23f*back;
            float bank=rough(x*1.21f+j*.491f,seed);
            float layer=.18f+.316f*j+.131f*x+.097f*bend+.019f*groove+.007f*rib+.091f*bank;
            float y=layer-.72f*(1-front)+.046f*crown-.023f*back+.005f*grain-.031f*smooth(.43f,.641f,v);
            float fade=smooth(-.34f,.14f,x-.127f*j+.172f*bend+.157f*bank)*smooth(2.73f,1.491f,x+.178f*bend-.064f*j);
            return V{x,mix(-.79f,y,fade),z};
        };
        surface(draft?243:420,draft?45:97,step,CalciteRim,.91f,false);
        for(int k=0;k<47;k++){
            V p=step(rng(.16f,.813f),rng(.536f,.62f));
            float r=rng(.013f,.051f);
            tooth(p,-up*r*rng(3.f,7.8f),r,14,CalciteRim,true);
        }
    }
    // 左側是沿褶皺的深色母岩。較長的板柱和短小倒刺共用一組結晶方向。
    shale({-6.11f,6.58f,14.19f},{1.73f,.39f,-.97f},front,1.04f,.669f,103,261,Basalt);
    shale({-5.591f,6.61f,14.43f},{1.22f,-.63f,.21f},front,.64f,.47f,109,381,Shale);
    shale({-5.076f,6.84f,13.867f},{.992f,-.93f,1.23f},front,.374f,.377f,116,254,Shale);
    shale({-5.513f,6.466f,14.68f},{.623f,-.417f,.561f},front,.301f,.244f,102,839,Shale);
    shale({-3.68f,8.79f,15.68f},{.852f,-.88f,-.613f},front,.393f,.509f,112,793,Basalt);
    shale({-4.682f,1.979f,13.442f},{.726f,.88f,.145f},front,.309f,.295f,96,781,Shale);
    shale({-4.39f,2.17f,13.12f},{.48f,.844f,-.171f},front,.248f,.353f,94,552,Shale);
    shale({-3.68f,.117f,13.441f},{.631f,.921f,.411f},front,.592f,.41f,72,316,Basalt);
    shale({-3.94f,.714f,13.9f},{.592f,.941f,.453f},front,.18f,.231f,76,310,Shale);
    shale({-3.2f,.84f,14.82f},{.681f,.417f,.649f},front,.341f,.273f,73,772,Basalt);
    // 小紫晶止於兩層片岩之間。側邊長晶沿裂隙向外傾斜，讓晶尖避開上方岩棚。
    prism({-4.741f,1.147f,13.487f},{.621f,3.818f,.46f},.361f,Violet,.12f,.641f);
    prism({-5.426f,1.27f,13.197f},{.458f,4.28f,1.356f},.226f,Violet,.19f,.051f);
    prism({-6.64f,1.21f,14.23f},{1.916f,5.327f,.814f},.578f,Violet,.123f,.51f);
    prism({-5.81f,.51f,16.38f},{1.414f,4.276f,1.922f},.251f,Frost,.195f,.28f);
    prism({-5.871f,.614f,15.53f},{1.866f,3.417f,.217f},.278f,Violet,.13f,.81f);
    prism({-5.411f,.46f,14.91f},{1.639f,3.266f,.291f},.197f,Violet,.131f,.281f);
    prism({-5.52f,.8f,14.69f},{1.99f,2.19f,.41f},.178f,Violet,.272f,.832f);
    prism({-4.82f,.45f,14.78f},{1.718f,1.61f,.412f},.197f,Violet,.197f,.109f);
    shale({-3.57f,.89f,14.83f},{.62f,.913f,-.092f},front,.31f,.317f,68,311,Shale);
    shale({1.768f,1.63f,11.6f},{.426f,.198f,-.433f},up,.344f,.26f,82,575,Shale);
    shale({1.91f,1.372f,11.42f},{.492f,.431f,.22f},front,.614f,.388f,99,671,Basalt);
    shale({1.69f,1.577f,11.343f},{.412f,.13f,.341f},up,.42f,.155f,81,662,Shale);
    shale({1.531f,.962f,11.184f},{-.211f,.527f,-.227f},front,.331f,.278f,111,778,Shale);
    shale({1.67f,1.315f,11.017f},{.49f,.139f,.094f},up,.291f,.114f,64,878,CalciteRim);
    shale({.116f,.627f,11.519f},{.451f,.057f,.292f},up,.381f,.121f,72,890,Shale);
    shale({.287f,.837f,11.984f},{.193f,.121f,.273f},up,.263f,.12f,81,933,Basalt);
    shale({.645f,1.569f,12.72f},{.528f,.211f,.283f},up,.194f,.117f,68,1731,Basalt);
    shale({-.126f,.831f,11.917f},{.436f,.179f,.427f},up,.195f,.131f,69,2131,Shale);
    shale({1.448f,1.273f,11.646f},{.228f,.442f,.138f},front,.197f,.176f,51,1171,Shale);
    shale({1.747f,1.562f,11.661f},{.259f,.09f,-.011f},up,.176f,.116f,79,1671,Shale);
    shale({-5.72f,6.13f,14.78f},{1.06f,-.317f,.43f},front,.352f,.637f,93,841,Shale);
    shale({-5.113f,6.374f,14.441f},{.672f,-.21f,.31f},front,.286f,.287f,81,793,Shale);
    shale({-4.981f,2.061f,13.717f},{.852f,1.11f,.138f},front,.43f,.363f,102,255,Shale);
    shale({-4.364f,1.157f,14.23f},{.519f,1.088f,.211f},front,.276f,.238f,79,514,Shale);
    shale({-3.71f,1.056f,14.551f},{.79f,1.216f,.213f},front,.21f,.192f,68,221,Shale);
    shale({-4.931f,2.436f,14.151f},{.806f,1.592f,.083f},front,.127f,.16f,68,755,Shale);
    shale({-4.973f,2.296f,14.381f},{.627f,1.416f,.316f},front,.113f,.171f,76,822,Shale);
    shale({-6.012f,6.236f,14.731f},{1.584f,-.273f,.454f},front,.572f,.793f,74,993,Shale);
    shale({-5.88f,6.273f,14.317f},{1.769f,-.36f,.489f},front,.316f,.671f,103,991,Shale);
    shale({-5.132f,6.13f,14.31f},{.537f,-.388f,.462f},front,.372f,.248f,89,798,Shale);
    shale({-4.953f,2.209f,14.2f},{.7f,1.143f,.62f},front,.196f,.234f,72,915,Shale);
    shale({-4.273f,1.31f,14.248f},{.473f,1.55f,.411f},front,.191f,.261f,83,960,Shale);
    shale({-5.144f,2.551f,13.166f},{.654f,.622f,-.41f},front,.691f,.319f,97,891,Shale);
    shale({-5.321f,2.852f,13.337f},{.721f,.317f,.18f},front,.591f,.381f,91,774,Shale);
    prism({5.64f,1.972f,17.31f},{-1.65f,1.392f,-.351f},.392f,Frost,.24f,.214f);
    prism({5.91f,1.875f,17.86f},{-1.41f,1.211f,-.52f},.239f,Frost,.127f,.419f);
    prism({5.829f,2.439f,17.391f},{-1.591f,.979f,-.431f},.238f,Honey,.136f,.719f);
    prism({-4.849f,.129f,15.01f},{1.04f,4.182f,.447f},.264f,Frost,.153f,.221f);
    prism({-4.673f,1.232f,14.21f},{1.476f,5.637f,.82f},.262f,Violet,.117f,.907f);
    shale({-5.274f,5.481f,13.74f},{.982f,.327f,.403f},front,.528f,.361f,82,2211,Basalt);
    shale({-4.838f,5.65f,13.531f},{.663f,.312f,.557f},front,.273f,.308f,76,2227,Shale);
    shale({-4.293f,2.787f,13.387f},{.186f,.953f,.323f},front,.123f,.179f,63,2231,Obsidian);
    shale({-4.313f,6.31f,14.53f},{.432f,-.516f,.51f},front,.241f,.371f,89,605,Shale);
    shale({-.246f,1.071f,13.76f},{.328f,.169f,.081f},up,.336f,.124f,72,1997,Basalt);
    shale({.158f,1.274f,13.031f},{.417f,.106f,-.111f},up,.284f,.112f,95,1970,Shale);
    shale({.219f,1.381f,13.146f},{.375f,.15f,.121f},up,.199f,.071f,91,2081,Basalt);
    rng=Random(45183);
    prism({4.247f,3.077f,15.913f},{-.982f,.827f,.042f},.182f,Frost,.214f,.61f);
    fan({4.217f,3.212f,15.888f},{-.975f,.63f,.088f},.648f,9,Frost,.65f);
    // 以片岩的節理為界，低處聚集較細的碎屑，部分連著岩根沒入水中。
    size_t toe=vertices.size();
    shale({4.66f,-.23f,10.54f},{1.822f,.078f,-.423f},up,.824f,.319f,97,1341,Basalt);
    std::vector<V> wet;
    for(size_t i=toe;i<vertices.size();i++){
        V p=pos(vertices[i].p);
        if(vertices[i].n.y>.51f&&p.y>-.096f&&p.y<.156f)wet.push_back(p);
    }
    if(wet.empty())throw std::runtime_error("Missing shoreline contact in violet hall");
    for(int j=0;j<38;j++){
        float r=rng(.068f,.239f);
        V p=wet[rng.pick(int(wet.size()))]-up*(r*.17f);
        shale(p,{r,r*rng(.08f,.72f),r*rng(-.71f,.37f)},up,.671f*r,.46f*r,34,2101+j,
              j%7?Shale:CalciteRim);
    }
    V base=*std::min_element(wet.begin(),wet.end(),[](V a,V b){
        V aim={4.215f,.082f,10.714f};
        return simd::length_squared(a-aim)<simd::length_squared(b-aim);
    });
    fan(base-up*.052f,{-.42f,.79f,-.183f},.377f,15,Frost,.83f);
}
} // namespace grotto
