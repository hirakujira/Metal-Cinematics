#include "world.hpp"
#include <fstream>
namespace grotto {
#include "shore.hpp"
// 固定讀取 threejs-astra 所附的 Mountainside 掃描網格，沿新洞壁彎曲並將四邊埋入岩體。
struct FacetScan {
    std::array<Triple,80238> points;
    std::array<uint32_t,460416> elements;
    FacetScan(){
        std::ifstream in("assets/crystal/mountainside.bin",std::ios::binary);
        if(!in||!in.read((char*)points.data(),sizeof(points))||!in.seekg(2567616)||
          !in.read((char*)elements.data(),sizeof(elements))||*std::max_element(elements.begin(),elements.end())>=points.size())
            throw std::runtime_error("Missing or invalid mountainside.bin");
    }
};
void World::crag(V base,V normal,V scale,int type,float phase){
    static const FacetScan data{};
    V n=unit(normal),x=unit(crossp(fabsf(n.y)>.9f?front:up,n)),y=crossp(n,x);
    uint32_t first=vertices.size();
    for(auto pt:data.points){
        float u=(pt.x+5.0265f)/10.21f,v=(pt.y+.1998f)/10.523f;
        if(phase<0)u=1-u;
        float edge=smooth(.004f,.211f,std::min({u,1-u,v,1-v}));
        float a=u-.5f,b=v-.5f;
        float bend=rough(phase+4.1f*u,.91f*v+.42f*u);
        float c=(pt.z+.69f)*.181f+(.25f+.17f*bend)-.53f*(1-edge)-.59f*a*a;
        V q=base+x*(a*scale.x)+y*(b*scale.y)+n*(c*scale.z);
        q+=x*((.052f*bend+.064f*b)*scale.z);
        q+=n*(.117f*scale.z*calcite(q));
        if(type==Wall)q=westRecess(q);
        add(q,{0,0,0},type,1);
    }
    for(size_t j=0;j<data.elements.size();j+=3){
        uint32_t i=first+data.elements[j],k=first+data.elements[j+1],m=first+data.elements[j+2];
        tri(i,k,m);
        V s=crossp(pos(vertices[k].p-vertices[i].p),pos(vertices[m].p-vertices[i].p));
        for(uint32_t z:{i,k,m})vertices[z].n+=vec4(s,0);
    }
    for(uint32_t i=first;i<vertices.size();i++){
        V a=pos(vertices[i].n);
        vertices[i].n=vec4(simd::length_squared(a)>1.e-22f?unit(a):n,.89f);
    }
}
// 鐘乳石在接近滴落點處尖細，水簾下方的鈣華則逐層向外生長。
void World::ledge(V root,V tangent,float extent,float elevation,float slope,float scale,int type){
    V side=unit(tangent),out=crossp(up,side);
    float seed=rng(1,41);
    bool lake=root.z>50&&extent>10;
    bool falls=lake&&type==Sinter&&root.x>0;
    auto bank=[=](float u,float v){
        float along=mix(-.06f,1.04f,u)*extent;
        float edge=smooth(-.06f,.067f,u)*smooth(1.04f,.947f,u);
        float x=along/scale;
        float face=std::min(1.f,v/.728f);
        float sky=smooth(.695f,.763f,v);
        float tip=smooth(.739f,1,v);
        float h=elevation+slope*along;
        float level=mix(-5.6f,h,face)+.54f*scale*sky;
        float ledges=noise(x*.26f+seed,v*7.6f);
        float flute=rough(x*1.9f+seed,.62f*face)+.61f*rough(x*5.71f+seed,.31f*face);
        float thin=rough(x*19.1f,seed+v*5.1f);
        float variation=rough(x*.99f,seed+v*4.f);
        float skirt=1.17f*expf(-powf((v-.719f)*17.f,2));
        float front=(-1.47f+.62f*ledges+skirt+.35f*variation+.43f*flute+.11f*thin);
        front+=.72f*rough(x*.16f,seed+v*1.34f)*(1-sky);
        front-=13.6f*tip+4.9f*(1-edge);
        level+=scale*(.23f*flute+.073f*thin+.32f*variation+.51f*ledges);
        level-=scale*(1-edge)*2.14f;
        if(lake){
            float coast=rough(.28f*x,seed)*2.74f+.73f*flute;
            float cave=rough(.12f*x+seed,v*3.3f);
            float shelf=rough(.096f*x+seed,.31f+v*1.7f);
            float arch=smooth(.0f,.125f,u)*smooth(1,.869f,u);
            if(falls){
                level+=face*(lipHeight(along)-h);
                front+=lipOffset(along)/scale;
                front-=1.1f*(1-sky)*smooth(.29f,.82f,v);
                front+=.94f*coast*(1-sky)+1.41f*cave*tip;
            }else{
                front+=coast+3.52f*shelf+2.01f*cave;
                level+=scale*face*(2.66f*coast+2.57f*shelf+1.28f*variation);
            }
            // 岩層兩端向內回捲，背面延至湖底，讓升空後看不到幾何外緣。
            front+=tip*(2.7f*coast+4.1f*shelf);
            front-=.44f*scale*(1-arch);
            level+=tip*(.38f+scale*(3.8f*shelf+3.2f*cave));
            level=mix(-6.1f,level,arch*smooth(1,.929f,v));
            along+=scale*tip*(1.73f*cave+.91f*coast);
        }else if(type==CalciteRim){
            // 側廳從岩架端面望入。沿礦脈把兩端和背坡收回水底，
            // 避免下方的滴石背光時露出懸空的直線。
            float end=smooth(0.f,.096f,u)*smooth(1.f,.911f,u);
            float returnBed=end*smooth(1.f,.903f,v);
            float rake=scale*(.71f*flute+1.39f*variation+.97f*ledges);
            along+=rake*(1-returnBed)+scale*tip*.64f*variation;
            level=mix(-2.6f,level,returnBed);
        }
        return root+side*along+out*(scale*front)+up*level;
    };
    int w=std::clamp(int(extent*22/scale),80,1290);
    surface(draft?w/2:w,draft?108:220,bank,type,1.36f,false);
    for(int i=0;i<int(8*extent/scale);i++){
        float s=rng(.026f,.987f),v=rng(.708f,.733f);
        V lip=bank(s,v),root=lip-out*rng(.078f,.31f)*scale;
        float r=rng(.053f,.41f)*scale;
        bool rim=type==CalciteRim;
        int cuts=8;
        if(rim){
            float neck=smooth(15.7f,18.4f,lip.z)*smooth(22.f,20.45f,lip.z)*
                       smooth(1.79f,2.92f,lip.x)*smooth(4.61f,3.86f,lip.x);
            r*=mix(.84f,.43f,neck);
            root=lip-out*(.28f*r)+up*(.11f*r);
            cuts=neck>.23f?(draft?21:34):14;
        }
        tooth(root,-up*(r*rng(2.f,9.4f)),r,cuts,rng.pick(3)?type:Wall,rim);
    }
    for(int i=0;i<int(.72f*extent/scale);i++){
        V p=bank(rng(.04f,.98f),rng(.12f,.56f));
        V size={rng(.46f,2.26f)*scale,rng(1.83f,4.26f)*scale,rng(.48f,1.54f)*scale};
        boulder(p-out*(.6f*scale),size,21,Wall,rng.angle(),1.52f);
    }
}
// 節理發達的片岩以數組不同方向的劈理面截切。長軸沿岩層延伸，
// 在相鄰斷面上取同一個三維位移場，保留相交稜線和細小的侵蝕缺口。
void World::shale(V root,V axis,V normal,float width,float depth,int cuts,int seed,int type){
    Random r(uint32_t(seed)+19375u);
    V x=unit(axis),z=unit(crossp(x,normal)),y=crossp(z,x);
    V planes[18];
    for(int i=0;i<6;i++){
        V v=i<2?right:i<4?up:front;
        if(i%2)v=-v;
        float jitter=i==2?.07f:.28f;
        planes[i]=(v+V{r(-1,1),r(-1,1),r(-1,1)}*jitter)*r(.91f,1.14f);
    }
    for(int i=6;i<18;i++){
        V q=compass((i-6)*2.39996f+r(-.43f,.43f));
        planes[i]=unit(q+up*r(-1.41f,1.01f))*r(.76f,.978f);
    }
    float layer=r(0.f,137.f);
    float length=simd::length(axis);
    auto block=[&](float u,float v){
        float a=kPi*(v-.5f);
        V radial=compass(2.f*kPi*u)*cosf(a)+up*sinf(a);
        float dist=.1f;
        for(V p:planes)dist=std::max(dist,simd::dot(p,radial));
        V b=radial/dist;
        float split=rough(layer+b.x*2.51f+b.z*.73f,b.z*2.18f+b.y*.37f);
        float grain=rough(layer+.91f*b.x+b.z*1.91f,b.y*8.91f+b.z*.64f);
        float flake=rough(b.z*7.16f+.73f*b.x,layer+b.x*9.12f+b.y*13.16f);
        float rim=smooth(.71f,1.f,simd::reduce_max(simd::abs(b)));
        float k=(.28f+.72f*rim)*(.057f*split+.043f*grain+.032f*flake);
        b.y+=.153f*split+.083f*flake+.078f*grain;
        b.z+=.057f*grain+.059f*split;
        V p=root+(axis*b.x+y*(b.y*depth)+z*(b.z*width))*(1.f+k);
        float scar=calcite(p)*.097f+disp(p.x*1.37f+p.z*.33f,p.y*3.17f+p.z*1.04f)*.129f;
        return p+(x*radial.x+z*radial.z+y*radial.y)*(scar*std::min(.19f,length*.17f));
    };
    int n=draft?cuts*3/4:cuts;
    surface(n,n/2,block,type,r(.66f,1.01f));
}
void World::detail(){
    rng=Random(8413);
    crag({-10.61f,6.6f,14.7f},{1,.24f,0},{23,22,4},Wall,2);
    crag({12.47f,9.86f,13.61f},{-1,0,0},{19.2f,25,3.14f},Wall,-3.42f);
    crag({-12.96f,12.84f,29.93f},{.48f,0,-.84f},{17,18,3.2f},Wall,2.89f);
    crag({13.13f,5.12f,24.22f},{-.93f,.11f,-.21f},{16,17,4.35f},Obsidian,-2.26f);
    crag({-6.5f,13.36f,131.f},{-.02f,0,-1.f},{55,62,12.2f},Wall,-4.95f);
    crag({-37.92f,19.7f,116.14f},{.8f,0,-.72f},{51.6f,48.73f,9.25f},Wall,6.21f);
    crag({-47.81f,17.68f,77.18f},{.92f,.1f,.22f},{52.79f,58.73f,14.96f},Wall,1.2f);
    crag({32.9f,28.f,121.69f},{-.56f,-.1f,-.84f},{53,55,10},Wall,7.12f);
    crag({75.2f,21.6f,78.17f},{-.98f,0,-.11f},{48.2f,67.22f,11.56f},Wall,-3.18f);
    crag({72.78f,8.4f,76.73f},{-.986f,.01f,-.28f},{21.2f,25,8.26f},Wall,-13.16f);
    // 湖邊保留天然崩壁，落差只出現在洞壁本身。
    gallery();
    for(int i=0;i<3;i++){
        ledge({8.01f+.78f*i,0,21.54f},{-.19f,0,-.94f},12.2f,.43f+i*1.27f,.02f,.55f,Sinter);
        ledge({-7.75f-.78f*i,0,8.55f},{.24f,0,.95f},13.45f,.81f+i*1.31f,.05f,.51f,Sinter);
    }
    rng=Random(2134);
    for(int i=0;i<26;i++){
        float y=rng(.015f,.11f);
        boulder({rng(.447f,1.f),y*.53f,rng(.14f,1.08f)},V{y*1.17f,y*1.28f,y*1.33f},18,Obsidian,rng.angle());
    }
    boulder({.949f,.884f,2.24f},{.954f,.638f,.52f},67,Obsidian,.12f);
    boulder({-.63f,.76f,1.75f},{1.26f,.41f,.73f},68,Wall,.28f);
    boulder({.477f,.034f,.387f},{.131f,.137f,.115f},44,Wall,.5f);
    boulder({.766f,-.189f,1.88f},{.158f,.236f,.192f},42,Obsidian,.5f);
    for(int i=0;i<74;i++){
        float r=rng(.003f,.026f);
        boulder({rng(-.073f,.4f),rng(-.458f,-.37f),rng(.766f,2.24f)},{r,r*.67f,r*1.36f},9,i%3?Pebble:Chalk,rng.angle());
    }
    boulder({1.06f,.43f,.77f},{.61f,.61f,.75f},53,Wall,.2f);
    fan({-1.201f,-1.053f,3.65f},{.32f,1,.15f},.68f,16,Frost,.54f);
    fan({-.038f,-1.527f,3.5f},{-.55f,1,.15f},.42f,8,Sea,.58f);
    for(int i=0;i<32;i++){
        V p={rng(-1.96f,-.97f),rng(-.67f,-.52f),rng(2.4f,4.36f)};
        boulder(p,{.18f,.16f,.24f},12,Pebble,.86f);
    }
    boulder({1.35f,-1.03f,4.6f},{3.2f,.75f,.73f},69,Obsidian,.27f);
    // 瀑岸外側有崩落的石筍和濕潤石堆，打開湖面後仍保留近、中、遠景。
    rng=Random(4521);
    for(int i=0;i<92;i++){
        float s=rng(0.f,56.f),alt=rng(2.3f,14.f);
        V p=V{shoreX(),0,shoreZ()}+V{alongX(),0,alongZ()}*s;
        p+=V{alongZ(),0,-alongX()}*(lipOffset(s)-rng(7.6f,19.7f));
        float size=rng(1.22f,4.68f);
        boulder(p+alt*up,{size,alt+rng(2.6f,8.6f),size*.85f},27,Cliff,rng.angle(),1.38f);
    }
    for(int i=0;i<96;i++){
        float x=rng(66.2f,80.f),z=rng(59.f,88.f),r=rng(1.2f,5.38f);
        float y=rng(.62f,3.33f)+smooth(29,42,x)*rng(1.2f,14.f);
        boulder({x,y,z},{r,y+1.62f,r*1.17f},28,Wall,rng.angle(),1.46f);
    }
    for(int i=0;i<60;i++){
        float s=rng(.12f,1.f),r=rng(1.5f,7.f);
        float y=rng(.62f,7.4f);
        float inlet=smooth(.131f,.51f,s)*smooth(1.06f,.641f,s);
        boulder({-48.43f+13.14f*s-6.39f*inlet+rng(-4,5),y,61+56*s},{r,y+1.33f,r*1.48f},26,Wall,rng.angle(),1.34f);
    }
    rng=Random(885366);
    for(int i=0;i<23;i++){
        V p={rng(.67f,4.55f),rng(-.71f,-.13f),rng(40.f,44.f)};
        float r=rng(.41f,1.71f);
        boulder(p,{r,.79f*r,1.2f*r},17,Basalt,rng.angle());
    }
    fan({2.84f,.04f,41.71f},{.54f,1,.28f},.84f,7,Frost,.73f);
    // 一道覆岩的瀑布封住岩拱外側，水從石隙落到相機的航線。
    boulder({5.62f,7.17f,30.96f},{8.56f,3.33f,1.88f},52,Obsidian,.04f);
    boulder({.54f,2.84f,32.34f},{3.36f,4.42f,2.85f},59,Wall,-.18f);
    boulder({13.87f,3.16f,31.07f},{2.6f,6.8f,2.3f},61,Wall,.2f);
    for(int i=0;i<67;i++){
        float sign=rng.pick(2)?1.f:-1.f,r=rng(.24f,1.57f);
        V p={7.64f+sign*rng(3.1f,6.3f),rng(-.68f,.71f),rng(30.42f,34.77f)};
        if(p.x<6.f)p.x-=1.26f;
        if(p.x>10.f)p.x+=1.63f*smooth(33.18f,34.46f,p.z);
        boulder(p,{.98f*r,.88f*r,r},19,Obsidian,rng.angle(),1.47f);
    }
    // 水簾出口的濕岩向右層疊，較薄的一側被回流切到水線。
    shale({10.56f,.246f,34.72f},{.974f,.37f,.31f},{-.46f,.91f,-.38f},.75f,.324f,164,825,Shale);
    shale({10.03f,.123f,34.31f},{.644f,.166f,.431f},{-.23f,.87f,-.31f},.38f,.17f,148,771,Shale);
    shale({10.91f,.611f,34.97f},{.961f,.32f,.19f},{-.44f,.72f,-.47f},.69f,.235f,179,687,Shale);
    shale({9.77f,.019f,34.12f},{.571f,.082f,.073f},{-.13f,.97f,-.11f},.49f,.131f,141,987,Obsidian);
    crag({10.21f,.33f,34.41f},{-.53f,.71f,-.59f},{1.41f,.72f,.304f},Shale,-.98f);
    boulder({9.22f,-.34f,31.78f},{1.08f,.64f,.91f},56,Obsidian,-.34f,1.3f);
    boulder({8.98f,-.19f,31.16f},{.77f,.44f,.97f},47,Sinter,-.49f,1.41f);
    boulder({4.72f,3.61f,31.45f},{1.91f,1.46f,1.13f},69,Obsidian,.15f,1.13f);
    for(int k=0;k<58;k++){
        V p={rng(4.13f,6.3f),rng(2.59f,3.29f),rng(30.72f,31.94f)};
        float rad=rng(.021f,.194f);
        tooth(p,-up*(rad*rng(1.37f,5.2f)),rad,12,k%7?Obsidian:Sinter);
    }
    // 水簾上緣的暗岩橫跨左側。下表面的曲線一直連到瀑頂，留出一道逆光。
    auto lintel=[&](float a,float b){
        float x=mix(2.16f,8.37f,a),z=31.11f+1.11f*cosf(b*kPi);
        float flake=rough(3.1f*x,3.86f*z);
        float split=rough(1.36f*x+.34f*z,1.14f*z);
        float grit=rough(16.f*x,12.f*z);
        float seam=rough(.73f*x+.45f*z,1.52f*x-.74f*z);
        float y=1.072f+.694f*(x-5.31f)+.19f*split+.103f*flake+.052f*grit;
        y+=.097f*seam+.121f*smooth(5.48f,6.04f,x);
        y+=2.61f*smooth(.061f,.5f,fabsf(b-.5f));
        y+=1.84f*smooth(6.36f,7.81f,x);
        return V{x,y,z+.21f*split+.1f*flake+.036f*grit};
    };
    surface(draft?203:451,draft?85:198,lintel,Overhang,1.43f,false);
    rng=Random(87413);
    for(int i=0;i<157;i++){
        V p=lintel(rng(.27f,.86f),rng(.36f,.58f));
        float size=rng(.008f,.062f)*(.63f+.43f*rough(p.x*5.7f,p.z));
        boulder(p+up*.34f*size,{1.1f*size,.95f*size,1.3f*size},16,Overhang,-.51f,1.41f);
        if(i%11==0)tooth(p,-up*(.018f+size*2.f),size*.35f,14,Overhang);
    }
    crag({8.44f,-.21f,30.79f},{-.67f,.93f,-.39f},{2.48f,1.84f,.29f},Sinter,.39f);
    crag({9.19f,.196f,31.69f},{-.86f,.86f,-.16f},{1.93f,2.77f,.39f},Obsidian,-1.81f);
    shale({8.04f,.017f,30.98f},{.54f,.087f,.41f},{-.04f,.86f,-.52f},.367f,.17f,139,76);
    shale({8.59f,.092f,31.03f},{.74f,.31f,.15f},{-.36f,.87f,-.18f},.407f,.13f,172,38);
    shale({9.14f,.463f,31.17f},{.64f,.31f,.14f},{-.33f,.82f,-.61f},.44f,.138f,163,699);
    shale({8.88f,.194f,30.77f},{.76f,.324f,.034f},{-.39f,.93f,.13f},.32f,.16f,152,488);
    shale({8.37f,.042f,30.48f},{.567f,.157f,.056f},{-.25f,.82f,-.42f},.35f,.163f,140,43);
    shale({8.22f,-.027f,30.58f},{.68f,.171f,.031f},{-.51f,.91f,.17f},.41f,.13f,173,592);
    shale({8.93f,.16f,30.34f},{.664f,.37f,.18f},{-.31f,.95f,-.46f},.51f,.23f,154,56);
    shale({5.76f,1.49f,30.98f},{.312f,.389f,.238f},{-.46f,.75f,-.29f},.265f,.127f,156,946,Overhang);
    shale({6.08f,1.89f,30.99f},{.594f,.566f,.312f},{-.34f,.83f,-.19f},.284f,.158f,159,852,Overhang);
    shale({5.31f,1.27f,30.86f},{.263f,.509f,.081f},{-.81f,.25f,-.5f},.229f,.212f,122,237,Overhang);
    crag({5.6f,2.115f,31.03f},{.692f,-.54f,-.39f},{1.88f,1.56f,.49f},Overhang,.41f);
    // 水流沖在這兩堆崩石上，淺水網格會讀回同一批三角形作為碰撞面。
    rng=Random(32371);
    for(int i=0;i<2;i++){
        V base=i?V{9.14f,.06f,32.82f}:V{3.88f,-.21f,32.96f};
        boulder(base,{.91f,i?.78f:.46f,.68f},41,Obsidian,rng.angle(),1.4f);
        for(int j=0;j<51;j++){
            float r=.054f+.387f*powf(rng(),2.f);
            V p=base+V{rng(-.91f,.92f),rng(-.36f,.02f),rng(-.97f,.68f)};
            p.y=std::min(p.y,r*.16f);
            boulder(p,{r*1.13f,r*rng(.76f,1.25f),r*.92f},12,j%5?Obsidian:Sinter,rng.angle());
        }
    }
}
} // namespace grotto
