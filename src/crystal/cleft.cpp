#include "world.hpp"
namespace grotto {
void World::cleft(){
    rng=Random(5521);
    // 紫晶依附在不規則的斷層上。根部由暗色母岩包覆，周圍長出較短的晶簇。
    boulder({4.93f,4.66f,23.42f},{1.91f,1.76f,1.34f},76,Wall,-.34f,1.27f);
    boulder({11.8f,10.43f,26.1f},{4.43f,5.67f,2.84f},83,Wall,-.2f,1.41f);
    boulder({5.14f,3.38f,23.77f},{2.54f,1.26f,1.27f},61,Obsidian,.27f,1.32f);
    boulder({5.85f,-1.12f,22.f},{1.52f,1.58f,1.28f},63,Wall,.6f,1.36f);
    for(int i=0;i<74;i++){
        float s=rng(),r=rng(.14f,.73f);
        V p={3.61f+3.12f*s,rng(3.06f,4.32f),rng(21.95f,23.35f)};
        p.z+=smooth(5.61f,4.21f,p.x)*.81f;
        boulder(p,{1.26f*r,.72f*r,r},19,i%4?Wall:Sinter,rng.angle(),1.31f);
    }
    for(int i=0;i<98;i++){
        float s=rng(),r=rng(.24f,1.47f),y=rng(.06f,1.71f);
        V p={5.73f+4.3f*s,y,16.11f+6.18f*s+rng(-1.f,2.f)};
        boulder(p,{r,.41f*r,1.18f*r},22,i%5?Sinter:Obsidian,.13f,1.27f);
    }
    for(int i=0;i<46;i++){
        float r=rng(.038f,.34f);
        V p={rng(4.94f,6.21f),rng(-.37f,.28f),rng(21.48f,22.68f)};
        boulder(p,{1.33f*r,.72f*r,r},18,Obsidian,rng.angle(),1.53f);
    }
    fan({5.8f,.03f,22.21f},{-.74f,.92f,.03f},1.17f,7,Frost,.56f);
    fan({5.26f,-.13f,22.86f},{-.32f,.71f,-.23f},.66f,8,Honey,.82f);
    fan({-6.75f,.08f,18.64f},{.07f,1.f,.22f},4.28f,12,Frost,.38f);
    prism({-6.37f,.35f,17.45f},{2.28f,5.03f,2.46f},.46f,Violet,.18f,.28f);
    fan({-6.57f,3.26f,16.04f},{.39f,.66f,.22f},3.45f,6,Violet,.43f);
    fan({-7.4f,12.67f,16.47f},{.21f,-.94f,.12f},4.62f,12,Violet,.37f);
    fan({3.08f,3.68f,23.19f},{-.23f,-.83f,.16f},2.14f,6,Violet,.27f);
    for(int i=0;i<68;i++){
        float x=rng(-8.58f,-5.84f),y=rng(.64f,9.78f),r=rng(.52f,1.61f);
        boulder({x,y,rng(13.51f,19.67f)},{.86f*r,1.4f*r,r},25,Wall,rng.angle(),1.35f);
    }
    for(int i=0;i<18;i++){
        float x=rng(-6.92f,-5.41f),r=rng(.39f,1.24f);
        V p={x,rng(1.f,4.f),rng(14.42f,17.66f)};
        fan(p,{.68f,1.f,-.17f},r,4,Violet,.68f);
    }
    // 崩裂岩拱斜向覆住共生晶柱的平底，尖端下方留下穿行的空間。
    rng=Random(93627);
    boulder({6.88f,4.62f,23.01f},{2.49f,1.74f,2.14f},79,Obsidian,-.33f,1.19f);
    boulder({5.21f,5.24f,23.28f},{1.33f,1.38f,1.31f},82,Wall,.11f,1.27f);
    for(int i=0;i<76;i++){
        float x=rng(3.63f,7.76f),z=rng(20.26f,22.17f);
        float h=3.53f+.49f*(x-3.f)+.63f*rough(1.67f*x,1.57f*z);
        float r=rng(.23f,.77f);
        // 岩拱在斜晶的上緣退入背牆。小晶簇跟著母岩後移，晶根仍埋在拱腳。
        V recess=V{.59f,.34f,.83f}*smooth(5.87f,4.69f,x);
        boulder(V{x,h+r*.71f,z}+recess,{r,1.58f*r,1.26f*r},22,i%4?Obsidian:Wall,rng.angle(),1.34f);
        if(i%4==1)fan(V{x,h+.13f,z}+recess,{-.51f,-1,.23f},rng(.31f,1.f),5,i%3?Frost:Violet,.41f);
    }
    crag({16.92f,10.1f,24.61f},{-.42f,.12f,-.98f},{15.7f,14.6f,2.18f},Wall,-3.82f);
    crag({8.62f,6.41f,24.38f},{.04f,-.72f,-1},{11.4f,7.41f,2.16f},Obsidian,1.36f);
    rng=Random(5521);
    // 以兩片傾斜的岩板包住出口。剖面向後收窄，再在瀑布前張開。
    V axis=unit(V{.364f,.068f,.907f}),along=unit(V{.914f,.396f,-.272f});
    V across=unit(crossp(axis,along));
    along=crossp(across,axis);
    V origin={4.96f,.87f,25.02f};
    for(int sign:{-1,1}){
        float seed=sign>0?18.3f:74.18f;
        auto shelf=[&](float a,float b){
            float x=mix(-3.67f,7.f,a),z=(b-.5f)*4.66f;
            float gain=rough(.41f*x+seed,z*.47f);
            float flake=rough(x*1.31f+z*.37f,z*1.8f-seed);
            float bump=rough(x*5.f+seed,z*7.11f);
            float rim=rough(x*.94f+seed,1.52f*b)+.36f*bump;
            z+=1.03f*rim;
            float y=.837f+.54f*gain+.28f*flake+.089f*bump;
            y+=.31f*disp(x*.49f+seed,z*.48f);
            float wall=x<0?smooth(-2.68f,-3.66f,x):0;
            y+=2.98f*smooth(.39f,.5f,fabsf(b-.5f))+.096f*x*x;
            y=mix(y,0.f,wall);
            return origin+along*x+across*(sign*y)+axis*z;
        };
        surface(draft?192:399,draft?93:182,shelf,Obsidian,1.26f,false);
        for(int k=0;k<115;k++){
            float u=rng(.1f,.9f),v=rng(.092f,.91f),r=rng(.046f,.321f);
            V p=shelf(u,v)+across*(sign*r*.89f);
            boulder(p,{r*1.47f,r,r*.78f},15,k%5?Obsidian:Wall,rng.angle(),1.39f);
        }
    }
    // 把出口藏在斷層背後。岩板在右上方收低，鏡頭穿過後才看得見整道水幕。
    boulder({8.14f,3.49f,28.31f},{3.38f,1.67f,1.46f},77,Obsidian,-.35f,1.14f);
    boulder({9.57f,1.53f,28.17f},{1.81f,2.74f,1.67f},73,Obsidian,.17f,1.14f);
    crag({9.66f,1.94f,27.96f},{-.81f,.23f,-.38f},{4.72f,5.76f,1.57f},Basalt,-1.84f);
    crag({5.48f,2.61f,26.12f},{.41f,-.49f,-.71f},{4.13f,2.11f,1.32f},Basalt,3.24f);
    crag({8.39f,3.23f,28.16f},{-.12f,-.74f,-.67f},{7.74f,4.16f,1.41f},Basalt,-1.71f);
    for(int i=0;i<51;i++){
        float x=rng(4.61f,10.41f),z=rng(27.76f,29.41f);
        float h=2.26f+.126f*(x-6.4f)+.53f*rough(.76f*x,.93f*z);
        float r=rng(.071f,.46f);
        boulder({x,h+r,z},{2.44f*r,r,1.24f*r},19,i%3?Obsidian:Basalt,.36f,1.36f);
    }
    // 沿斷面延續斜向節理。上緣和下緣各自風化，保留中間一道透光的縫。
    rng=Random(12503);
    for(int side:{-1,1}){
        auto layer=[&](float a,float b){
            float x=mix(3.36f,8.94f,a);
            float h=1.03f+.46f*(x-5.87f);
            float z=27.26f+(b-.5f)*2.66f;
            float band=rough(x*1.38f+side,z*2.07f);
            float vein=rough(x*4.19f+z*.52f,z*3.73f);
            float chip=rough(x*18.3f,z*19.63f);
            float lip=.524f+.176f*band+.074f*vein+.028f*chip;
            lip+=.17f*(z-27.21f)+1.29f*smooth(.16f,.5f,fabsf(b-.5f));
            float y=h+side*lip;
            return V{x,y,z-.25f*band-.093f*vein+.04f*chip};
        };
        surface(draft?126:221,draft?94:171,layer,Basalt,1.4f,false);
    }
    crag({4.19f,.157f,21.69f},{-.52f,.69f,-.41f},{1.13f,.658f,.446f},Obsidian,-.37f);
    boulder({4.36f,.134f,21.48f},{.57f,.301f,.53f},56,Basalt,-.196f,1.17f);
    for(int j=0;j<57;j++){
        float size=rng(.014f,.109f);
        V p={rng(3.89f,4.46f),rng(.03f,.21f),rng(21.14f,21.69f)};
        boulder(p,{1.51f*size,size,1.1f*size},12,j%3?Basalt:Obsidian,rng.angle(),1.38f);
    }
    shale({4.49f,.37f,22.61f},{.478f,.116f,.664f},up,.34f,.145f,71,417,Shale);
    shale({4.771f,.48f,22.911f},{.319f,.13f,.53f},up,.26f,.127f,58,462,Shale);
    shale({4.92f,.421f,22.497f},{.236f,.237f,.337f},up,.31f,.119f,79,513,Shale);
    shale({5.476f,2.476f,24.681f},{.814f,-.146f,.643f},front,.459f,.51f,97,1020,Shale);
    shale({6.469f,2.493f,24.616f},{.791f,-.243f,-.368f},front,.586f,.221f,95,629,Shale);
    shale({6.693f,2.121f,25.16f},{.797f,.119f,-.623f},front,.221f,.417f,77,641,Shale);
}
} // namespace grotto
