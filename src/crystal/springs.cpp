#include "world.hpp"

namespace grotto {
namespace {
// 用岩面實際三角形取樣，不把晶簇擺在比水蝕裂縫更高的假想平面。
struct IslandRelief {
    // 後續可只更新新放置的岩片。水道讀這張帶有次級崩石的地形，而非母岩的近似公式。
    constexpr static int n=961;
    constexpr static float scale=30.f,x0=-19.f,z0=62.f;
    std::vector<float> top;
    size_t counted=0;
    IslandRelief(const World& w):top(n*n,-7.f){include(w);}
    void include(const World& w){
        auto posAt=[&](size_t k){return pos(w.vertices[w.indices[k]].p);};
        for(size_t i=counted;i<w.indices.size();i+=3){
            auto v=w.vertices[w.indices[i]].p;
            if(v.w>=kGem||int(v.w)==Runoff||int(v.w)==Overfall)continue;
            V a=pos(v),b=posAt(i+1),c=posAt(i+2);
            V lo=simd::min(a,simd::min(b,c)),hi=simd::max(a,simd::max(b,c));
            if(lo.y>6.1f||hi.y<-3.6f||lo.z>94.f||hi.z<z0||lo.x>13.f||hi.x<x0)continue;
            b-=a;c-=a;
            float det=b.x*c.z-b.z*c.x;
            if(fabsf(det)<1.e-11f)continue;
            int left=std::max(0,int((lo.x-x0)*scale)),right=std::min(n-1,int((hi.x-x0)*scale)+1);
            int low=std::max(0,int((lo.z-z0)*scale)),high=std::min(n-1,int((hi.z-z0)*scale)+1);
            for(int z=low;z<=high;z++)for(int x=left;x<=right;x++){
                float dx=x/scale+x0-a.x,dz=z/scale+z0-a.z;
                float u=(dx*c.z-dz*c.x)/det,v=(dz*b.x-dx*b.z)/det;
                if(u<0||v<0||u+v>1)continue;
                top[z*n+x]=std::max(top[z*n+x],a.y+b.y*u+c.y*v);
            }
        }
        counted=w.indices.size();
    }
    float surface(float x,float z)const{
        float u=std::clamp((x-x0)*scale,0.f,n-1.f),v=std::clamp((z-z0)*scale,0.f,n-1.f);
        int i=std::min(int(u),n-2),j=std::min(int(v),n-2);
        auto at=[&](int y){return mix(top[y*n+i],top[y*n+i+1],u-i);};
        return mix(at(j),at(j+1),v-j);
    }
};

// 島的背坡沿同一組層理剝離。大岩板伸到水位以下，前緣露出較小的
// 斷塊，板間保留能望見水底的狹縫。
static void strand(World& w,IslandRelief& rock){
    struct Spur {float x,z,y,azimuth,dip,span,width;};
    constexpr Spur spurs[]={
        {-12.77f,75.03f,1.486f,-1.061f,.166f,2.91f,1.49f},
        {-11.82f,76.574f,2.697f,1.18f,.34f,2.41f,1.7f},
        {-13.63f,73.66f,.37f,1.33f,.17f,2.72f,1.09f},
        {-15.47f,74.27f,.043f,1.182f,.128f,2.83f,1.39f},
        {-10.336f,72.371f,.543f,.814f,.197f,1.87f,1.01f},
        { -8.23f,72.96f,2.41f,1.267f,-.074f,1.277f,1.209f},
        { -5.284f,70.423f,.391f,1.28f,.253f,1.068f,1.153f},
        { -3.81f,70.97f,1.193f,1.86f,-.34f,1.14f,.96f},
        { -1.286f,72.43f,1.86f,2.04f,-.262f,2.084f,.85f},
        {  1.36f,72.879f,1.471f,1.58f,-.173f,1.38f,1.41f},
        {  3.607f,72.32f,.816f, .65f,-.112f,1.31f,.856f},
        {  4.65f,73.99f,1.309f,1.871f,-.227f,2.094f,1.14f},
        {  6.72f,74.719f,.836f,1.48f,-.04f,2.263f,1.039f},
        {  9.536f,76.746f,.559f,1.31f,-.16f,2.631f,1.312f},
        { 12.14f,77.52f,.17f,1.27f,-.15f,1.79f,.96f},
        {  6.16f,83.61f,.718f,1.93f,-.197f,2.186f,1.198f},
        { -9.182f,82.171f,1.934f,1.617f,-.341f,2.741f,2.17f},
        {-11.913f,83.62f,1.147f,1.231f,.15f,2.68f,1.46f},
        {-13.74f,84.83f,.284f,1.441f,.114f,1.87f,1.728f}
    };
    Random split(432790);
    int seed=83764;
    for(auto s:spurs){
        V top={s.x,s.y,s.z};
        V axis=unit(compass(s.azimuth)+up*s.dip);
        V along=unit(crossp(axis,up));
        for(int i=0;i<4;i++){
            float h=i==3?1.61f:s.width*split(.089f,.231f);
            V n=unit(up+along*split(-.236f,.461f));
            V p=top-up*h+along*(split(-.17f,.29f)*s.width);
            w.shale(p,axis*(s.span*split(.87f,1.116f)),n,s.width*(.84f+.086f*i),h,
                    i==3?26:47,seed++,i%3?Island:Ledge);
            top-=up*(h*1.34f);
            top+=along*(.076f*s.width);
        }
    }
    rock.include(w);
    // 先找出岩面和靜水面的交線，再在水位上下擺放部分淹沒的層片；
    // 波面、折射線與碎岩都參照同一個世界座標。
    for(int i=0;i<826;i++){
        float angle=split.angle();
        V radial=unit(V{1.42f*cosf(angle),0,sinf(angle)});
        auto at=[&](float dist){
            V p=V{-2.f,0,78.71f}+radial*dist;
            p.y=rock.surface(p.x,p.z);
            return p;
        };
        float lo=3.67f,hi=14.61f;
        if(at(lo).y<.03f||at(hi).y>0)continue;
        for(int j=0;j<10;j++){
            float mid=(lo+hi)*.5f;
            if(at(mid).y>0)lo=mid;
            else hi=mid;
        }
        V contact=at(lo);
        float vein=rough(contact.x*.58f,contact.z*.66f);
        float r=(.076f+.713f*powf(split(),3.91f))*(.581f+.647f*smooth(-.16f,.51f,vein));
        V p=at(lo+r*split(-.87f,1.39f));
        float h=r*split(.27f,.68f);
        if(p.y>1.f||p.y<-h*2.9f)continue;
        V tilt=unit(up-radial*split(-.81f,.52f));
        V longAxis=unit(crossp(up,radial)+radial*split(-.64f,.41f)+up*split(-.32f,.31f));
        w.shale(p-up*h*.47f,longAxis*r*1.53f,tilt,r*split(.43f,1.181f),h,
                r>.37f?24:12,seed++,i%5?Island:Ledge);
        if(r>.21f&&vein>.068f&&i%3==0){
            V dir=unit(tilt+radial*split(.14f,.728f));
            w.prism(p-dir*(r*.16f),dir*r*split(.48f,1.29f),r*.226f,i%2?Sea:Honey,.219f);
        }
    }
    rock.include(w);
}

// 順著晶柱壁往上找露出基岩的位置，將鏽色碎岩與共生的透明小晶體
// 埋進交線。不同晶面埋深不同，不能整圈都用同一個高度。
static void rootCrust(World& w,const IslandRelief& rock,const Crystal g,int index){
    float r=g.base.w;
    Random sites(85316u+index*13891u);
    V axis=pos(g.ey);
    int count=std::min(149,int(13.f+41.f*r));
    for(int i=0;i<count;i++){
        float theta=(i+sites())*kPi*2.f/count;
        V side=pos(g.ex)*cosf(theta)+pos(g.ez)*sinf(theta);
        auto point=[&](float y){
            float d=1.64f;
            for(auto h:g.plane){
                float slope=h.x*cosf(theta)+h.z*sinf(theta);
                if(slope>1.e-5f)d=std::min(d,(h.w-y*h.y)/slope);
            }
            return pos(g.base)+r*(y*axis+d*side);
        };
        auto gap=[&](V p){return p.y-rock.surface(p.x,p.z);};
        float lo=0,hi=std::min(g.ey.w*.5f,2.41f);
        if(gap(point(lo))>0||gap(point(hi))<0)continue;
        for(int j=0;j<10;j++){
            float mid=.5f*(lo+hi);
            if(gap(point(mid))<0)lo=mid;
            else hi=mid;
        }
        V p=point(lo);
        float band=rough(.74f*p.x-.41f*p.y,.97f*p.z+.26f*p.x);
        if(p.y<.013f||band<-.31f||fabsf(gap(p))>.056f)continue;
        float size=std::min(.137f,r*.37f)*sites(.31f,1.2f)*(.89f+.61f*band);
        V tangent=unit(crossp(side,axis));
        V tilt=unit(up+.76f*side);
        V longAxis=tangent+axis*sites(-.43f,.47f);
        w.shale(p-(.24f*side+.36f*up)*size,longAxis*size*1.77f,tilt,
                .87f*size,.737f*size,12,index*223+i,sites.pick(4)?Island:Mineral);
        if(sites()<.42f+.27f*band){
            float length=sites(1.3f,3.61f)*size;
            V out=unit(axis*.72f+side*sites(.41f,1.13f)+tangent*sites(-.43f,.74f));
            w.prism(p-size*.41f*tilt,out*length,sites(.16f,.351f)*length,sites.pick(4)?Frost:Honey,.199f);
        }
    }
}

// 晶島基部的碎晶先從岩盤起晶，較大的透明主幹和破裂的小晶牙依同一節理成長。
// 保留上升鏡頭經過的天然缺口，讓鏡頭能沿晶稜越過這一圈晶簇。
static void growSeam(World& w,const IslandRelief& rock){
    const size_t first=w.gems.size();
    // 岩面上的碎礦沿著晶種沉積。即使上方晶柱被主晶擋住，晶床也保留原來的生長順序。
    std::vector<std::pair<Crystal,uint32_t>> roots;
    Random dice(524716);
    std::array<V,97> path{};
    for(int i=0;i<97;i++)path[i]=pos(viewpoint(28.5f+i/16.f).eye);
    auto free=[&](V a,V b,float r){
        V step=b-a;
        float n=simd::length_squared(step);
        for(V c:path){
            float t=sat(simd::dot(c-a,step)/n);
            if(simd::length(c-a-step*t)<r*1.32f+.76f)return false;
        }
        return true;
    };
    auto seed=[&](float x,float z,V axis,float radius,int kind){
        float y=rock.surface(x,z);
        if(y<.29f||y>4.6f)return;
        V start={x,y-.38f*radius,z};
        V direction=unit(axis);
        start-=direction*radius*.51f;
        if(!free(start,start+axis,radius))return;
        uint32_t id=w.nextSeed;
        Crystal g=w.prism(start,axis,radius,kind,dice(.056f,.197f));
        if(radius>.112f)roots.emplace_back(g,id);
    };
    w.rng=Random(90119);
    // 主晶兩側的伴生晶具有不同的生長軸，前排折斷的切面會接到天窗光。
    seed(-7.81f,77.12f,V{-3.47f,4.14f,-.743f},.698f,Frost);
    seed(-6.61f,75.93f,V{-1.27f,1.99f,-.371f},.429f,Honey);
    seed(-5.98f,74.97f,V{.71f,1.24f,-.36f},.312f,Frost);
    seed(-4.73f,75.21f,V{-1.12f,1.61f,.44f},.37f,Honey);
    seed(-3.33f,75.32f,V{1.02f,3.64f,1.03f},.481f,Frost);
    seed(-.78f,76.51f,V{.973f,2.96f,-.17f},.321f,Frost);
    seed(.72f,76.09f,V{1.41f,1.53f,-.67f},.31f,Honey);
    seed(1.8f,76.38f,V{1.37f,1.86f,.55f},.36f,Sea);
    seed(2.47f,76.47f,V{1.063f,3.07f,.618f},.472f,Frost);
    seed(4.14f,76.21f,V{1.37f,1.57f,.83f},.357f,Honey);
    seed(5.83f,76.59f,V{1.379f,1.397f,-.39f},.27f,Frost);
    seed(3.76f,77.83f,V{1.197f,2.24f,.081f},.413f,Sea);
    seed(-2.27f,75.68f,V{.48f,4.18f,1.35f},.527f,Honey);
    seed(-.17f,74.966f,V{.82f,1.76f,-.56f},.21f,Frost);
    seed(-7.27f,76.073f,V{-2.19f,2.023f,-.91f},.37f,Sea);
    for(int i=0;i<118;i++){
        float a=dice(-3.21f,.08f);
        float r=dice(.69f,1.27f);
        float x=-.83f+cosf(a)*7.21f*r;
        float z=79.81f+sinf(a)*5.1f*r;
        float vane=smooth(-6.07f,1.7f,x);
        float seam=rough(.669f*x-.147f*z,.91f*z+.41f*x);
        float breakage=.43f+.69f*smooth(-.41f,.21f,seam);
        float scale=dice(.28f,1.56f)*(1.37f-.39f*r)*breakage;
        float hue=dice();
        int amount=dice.pick(6)+2;
        for(int k=0;k<amount;k++){
            float az=k*2.3999632f;
            float spread=k?scale*dice(.14f,.49f):0.f;
            V axis=V{mix(-.53f,.71f,vane),1,.43f*sinf(a)}+compass(az)*dice(.14f,.87f);
            float len=k?scale*dice(.18f,.86f):scale;
            float size=len*dice(.151f,.31f);
            seed(x+cosf(az)*spread,z+sinf(az)*spread,unit(axis)*len,size,hue<.26f?Honey:hue<.43f?Sea:Frost);
        }
    }
    for(int i=0;i<718;i++){
        float x=dice(-8.71f,7.18f);
        float z=74.36f+.52f*cosf(x*.94f)+.03f*x*x+dice(-1.74f,1.82f);
        float len=dice(.041f,.418f)*(.71f+.61f*smooth(-.17f,.27f,rough(x*.37f,z*.49f)));
        V axis=unit(up+compass(dice.angle())*dice(.12f,1.67f));
        seed(x,z,axis*len,len*dice(.21f,.47f),dice.pick(3)?Frost:Honey);
    }
    for(size_t i=0;i<first;i++){
        auto& g=w.gems[i];
        if(g.base.z<69.f||g.base.z>87.4f||fabsf(g.base.x+2.f)>13.f)continue;
        if(g.base.w>.285f)rootCrust(w,rock,g,int(w.gemSeeds[i]));
    }
    for(const auto& [g,id]:roots)rootCrust(w,rock,g,int(id));
}

// 西岸的鈣華池順著斷層排列。池底、溢流口、落水的起點使用相同的邊線，
// 沿著池緣向後收成月牙形，兩端埋進更高一層的石壁。
struct Bench {
    float z0,z1,x0,x1,height,width,bow,outlet=0,halfWidth=0,below=0;
};
// 前緣隨岩脈向西退，在兩列池間分出兩個小灣。上層溢口的終點是下一個池面。
// 池緣前方保留足夠落差，從低機位能看見破碎水線，俯視時能讀出積水的形狀。
constexpr Bench benches[]={
    {43.47f,54.82f,-4.61f,-7.71f,2.17f,10.41f,2.16f,51.28f,.46f},
    {51.17f,60.44f,-8.93f,-15.99f,1.34f,10.27f,2.23f,55.23f,.38f},
    {57.17f,66.39f,-14.84f,-23.74f,2.68f,9.74f,1.83f,62.14f,.57f},
    {63.41f,73.2f,-23.08f,-28.89f,3.19f,9.87f,1.61f,68.91f,.623f},
    {70.16f,80.72f,-28.98f,-34.11f,1.09f,7.82f,1.29f},
    {80.14f,91.66f,-33.91f,-32.41f,1.81f,8.49f,1.13f},
    {90.32f,101.36f,-33.74f,-29.31f,3.49f,8.41f,2.04f,96.14f,.86f},
    {97.09f,108.34f,-30.43f,-25.12f,4.47f,8.84f,1.39f,102.23f,.614f},
    {43.18f,53.33f,-12.79f,-14.13f,5.33f,11.2f,2.18f,49.22f,.73f,2.17f},
    {50.76f,60.27f,-16.39f,-19.62f,4.49f,10.39f,2.49f,55.66f,.52f,1.34f},
    {57.61f,67.14f,-22.55f,-27.14f,5.71f,9.31f,2.16f,61.89f,.47f,2.68f},
    {64.41f,75.29f,-28.94f,-33.72f,6.61f,8.61f,2.38f,69.42f,.61f,3.19f},
    {74.36f,89.86f,-35.13f,-39.39f,6.47f,9.23f,1.77f},
    {87.6f,99.73f,-39.17f,-34.73f,7.54f,9.93f,1.83f,95.21f,.39f,3.49f},
    {97.26f,112.37f,-36.73f,-27.93f,10.12f,10.18f,1.64f,102.84f,.72f,4.47f}
};
static void westBank(World& w){
    Random random(9845);
    for(auto shelf:benches){
        float depth=shelf.width;
        float seed=shelf.height*17.73f;
        float span=shelf.z1-shelf.z0;
        int across=int(span*(w.draft?23:41));
        auto along=[&](float u){return mix(shelf.z1,shelf.z0,u);};
        auto spill=[&](float z){
            if(!shelf.halfWidth)return 0.f;
            return smooth(shelf.halfWidth*1.19f,shelf.halfWidth*.813f,fabsf(z-shelf.outlet));
        };
        auto crest=[&](float z){
            float u=(z-shelf.z0)/span;
            float arc=sqrtf(std::max(0.f,1.f-(2.f*u-1.f)*(2.f*u-1.f)));
            float curve=mix(shelf.x0,shelf.x1,u)+shelf.bow*arc;
            float roll=rough(.29f*z,seed+.113f*z);
            float kink=rough(.73f*z,seed+11.201f)+.317f*rough(z*2.14f,seed+.937f);
            float line=rough(4.7f*z+seed,3.72f);
            float lobe=1.f-fabsf(sinf(1.04f*z+.38f*roll+seed));
            float gap=1.f-smooth(0,.182f,u)*smooth(1,.783f,u);
            return curve+1.07f*roll+.57f*kink+.127f*line-.54f*lobe*lobe-2.03f*gap;
        };
        auto edge=[&](float z){
            float ridge=rough(.86f*z,seed+4.61f);
            float tooth=rough(6.62f*z,seed+7.12f);
            float pore=rough(12.71f*z,seed+2.74f);
            float h=.088f+.156f*ridge+.067f*tooth+.038f*pore;
            float end=smooth(shelf.z0,shelf.z0+.64f,z)*smooth(shelf.z1,shelf.z1-.69f,z);
            return mix(-4.71f,shelf.height+mix(std::max(.037f,h),-.096f+.039f*tooth,spill(z)),end);
        };
        auto cliff=[&](float z,float y){
            float u=edge(z)-y;
            float crimp=rough(2.61f*z+seed,.33f*u)+.46f*rough(7.66f*z+1.48f,.93f*u);
            float crown=rough(12.7f*z+seed,.41f*u)+.36f*rough(24.31f*z,2.17f*u);
            float relief=rough(.72f*z+seed,.86f*y)+.31f*rough(1.81f*z,2.11f*u);
            float fall=smooth(.041f,1.28f,u);
            float taper=.81f*smooth(.77f,4.62f,u)+.16f*fall;
            float groove=.29f*crimp+.154f*crown+.363f*relief-.51f*spill(z);
            float lip=.166f*expf(-56.f*(u-.174f)*(u-.174f))*(1.f-spill(z));
            float bead=.069f*expf(-41.f*(u-.48f)*(u-.48f))*(.58f+.46f*crimp);
            float fold=crest(z)-taper+groove*smooth(0,.61f,u)+smooth(.0f,.12f,u)*(lip+bead);
            return V{fold,y,z};
        };
        size_t first=w.vertices.size();
        w.surface(across,w.draft?52:93,[&](float u,float v){
            float z=along(u),t=1.f-v;
            return cliff(z,mix(edge(z),-6.01f,t*(.27f+.73f*t)));
        },Rimstone,1,false);
        // 池底比堤緣低，兩側抬升成收口。寬緩的池腹與窄邊共用同一輪廓，
        // 高處能越過前緣看到冷色水面。
        w.surface(across,w.draft?68:127,[&](float u,float v){
            float z=along(u),dist=depth*v*(.29f+.71f*v);
            float block=rough(.58f*z+seed,.47f*dist)+.37f*rough(1.57f*z,1.72f*dist);
            float ridge=rough(1.87f*z+seed,4.39f*dist+.31f*block);
            float sediment=rough(.91f*dist+seed,.51f*z)+.23f*rough(11.7f*z,1.91f*dist);
            float pool=smooth(.114f,.71f,dist+.07f*block+.051f*ridge);
            float banks=smooth(.23f,.076f,u)+smooth(.78f,.93f,u);
            float crestRock=edge(z)+smooth(.0f,.238f,dist)*(.041f+.11f*block+.059f*ridge-.086f*spill(z));
            float floor=shelf.height-1.114f+.342f*block+.207f*ridge+.427f*sediment+1.74f*banks;
            float back=smooth(.53f,.78f,dist/depth+.069f*sediment+.067f*block);
            floor+=back*(2.146f+.84f*block+.44f*ridge+.77f*sediment);
            float seal=smooth(0,.096f,u)*smooth(1,.9f,u);
            float height=mix(crestRock,mix(edge(z),floor,seal),pool);
            height-=smooth(.8f,1.f,v)*(shelf.height+8.21f);
            return V{crest(z)-dist,height,z};
        },Rimstone,1,false);
        for(size_t i=first;i<w.vertices.size();i++)w.vertices[i].n.w=shelf.height-w.vertices[i].p.y;
        first=w.vertices.size();
        w.surface(across/2,w.draft?38:73,[&](float u,float v){
            float z=along(u),dist=v*.79f*depth;
            float inlet=smooth(0,.24f,dist);
            float h=shelf.height+.017f+.009f*rough(3.71f*z,4.21f*dist);
            float open=smooth(.061f,.126f,u)*smooth(.94f,.866f,u);
            h-=1.79f*smooth(.826f,1.f,v);
            h-=.27f*(1.f-inlet)*(1.f-spill(z));
            return V{crest(z)-dist-.039f,mix(edge(z)-2.01f,h,open),z};
        },PoolLip,1,false);
        for(size_t i=first;i<w.vertices.size();i++){
            auto& p=w.vertices[i];
            p.n.w=crest(p.p.z)-p.p.x;
        }
        for(int i=0;i<int(span*6.14f);i++){
            float z=random(shelf.z0+.78f,shelf.z1-.77f);
            if(spill(z)>.1f)continue;
            float r=random(.036f,.239f);
            float h=r*random(1.97f,8.11f);
            V p=cliff(z,edge(z)-r*.27f);
            p.x-=r*.16f;
            w.tooth(p,up*(-h)+V{0,0,random(-.43f,.32f)*r},r,r>.16f?14:9,Flowstone);
        }
        for(int i=0;i<int(span*2.1f);i++){
            float z=random(shelf.z0+.76f,shelf.z1-.78f);
            V p=cliff(z,edge(z)-random(1.84f,3.11f));
            float length=random(.18f,1.11f);
            if(p.y<-.17f||spill(z)>.09f)continue;
            V axis=unit(V{.37f,random(-.39f,.417f),1});
            int r=static_cast<int>(seed*133.4f);
            w.shale(p,axis*length,up,length*.76f,length*.52f,14,9702+r+i,Basalt);
        }
        if(!shelf.halfWidth)continue;
        // 從靜水面越過缺口後自由落下。流速沿寬度變化，水束先收縮再散開，
        // 著色器用各頂點的飛行時間追蹤水筋和泡沫。
        float scale=shelf.halfWidth;
        float centre=shelf.outlet;
        int segments=w.draft?67:149;
        int strips=w.draft?41:81;
        auto lip=[&](float z){return shelf.height+.026f+.012f*rough(z*7.4f,seed);};
        auto speed=[&](float z){return .963f+.391f*rough(z*4.17f,shelf.height)+.241f*rough(z*11.41f,seed);};
        auto finish=[&](float z){return sqrtf(2.f*(lip(z)-shelf.below+.049f)/9.80665f);};
        auto point=[&](float u,float v){
            float z=centre+scale*(2*u-1.f);
            float elapsed=mix(-.24f,finish(z),v);
            float dt=std::max(0.f,elapsed);
            float advance=elapsed*speed(z);
            float squall=rough(14.31f*z,seed);
            float width=1.f-.16f*smooth(.0f,.34f,dt)+.48f*dt*dt;
            return V{crest(z)+advance+.017f*dt*squall,std::max(-.049f,lip(z)-4.903325f*dt*dt),
                     centre+width*(z-centre)+.031f*dt*squall};
        };
        first=w.vertices.size();
        w.surface(strips,segments,point,Runoff,1,false);
        for(int v=0;v<=segments;v++)for(int u=0;u<=strips;u++){
            float z=centre+scale*(2.f*u/strips-1.f);
            float t=mix(-.24f,finish(z),float(v)/segments);
            w.vertices[first+v*(strips+1)+u].n.w=t+.34f;
        }
        V hit=point(.5f,1);
        if(shelf.below==0)w.westImpacts.push_back(V{hit.x,scale*speed(centre)*2.41f,hit.z});
    }
    // 外側破裂的母岩遮住高位池背後的大斜坡，保留一小段積水的亮邊。
    Random stone(71145);
    auto spine=[](float z){
        float notch=rough(.19f*z,3.12f)+.46f*rough(.73f*z,2.61f);
        float x=-23.33f-.53f*(z-52.f)-3.11f*smooth(52.3f,61.f,z)+2.13f*notch;
        float y=6.07f+1.14f*notch+1.84f*rough(.41f*z,1.56f)-1.06f*smooth(56.f,62.f,z);
        return V{x,y,z};
    };
    for(int i=0;i<26;i++){
        float z=46.f+1.51f*i;
        V p=spine(z);
        float size=stone(1.49f,3.63f);
        V axis=unit(V{-.29f,stone(-.26f,.14f),1});
        w.shale(p-up*3.76f,axis*size,up,size*.819f,stone(3.76f,6.12f),54,881+i,Shale);
        for(int j=0;j<6;j++){
            V root=p+V{stone(.016f,1.21f),stone(-.52f,.861f),stone(-.61f,.67f)};
            V tilt=unit(V{.361f,stone(.63f,1.17f),-.213f});
            float r=stone(.33f,.917f);
            float len=stone(1.06f,2.04f);
            root-=tilt*.76f;
            w.shale(root,tilt*len,front,r,r*stone(.23f,1.07f),39,7294+i*23+j,Shale);
            for(int m=0;m<3;m++){
                float scale=stone(.071f,.34f);
                V q=root+tilt*(len*.83f)+compass(stone.angle())*r*.53f;
                w.shale(q,tilt*(scale*1.69f),front,scale,scale*.531f,14,4973+i*83+j*7+m,Shale);
            }
        }
    }
    // 鈣華生長在斷續的深色片岩上。上方的斷塊切進積水，落到水線的
    // 細碎崩積岩形成小岬角，把相鄰水池從側面隔開。
    struct BankRock {float x,y,z,span,width,slope;};
    constexpr BankRock flanks[]={
        {-14.91f,5.11f,51.33f,3.31f,1.707f,-.43f},
        {-12.16f,3.17f,52.53f,1.83f,1.667f,.34f},
        {-8.55f,2.64f,52.31f,2.29f,1.23f,.461f},
        {-9.16f,1.26f,54.04f,1.23f,1.37f,.263f},
        {-18.93f,8.17f,52.12f,2.83f,1.694f,-.59f},
        {-19.92f,9.1f,55.41f,2.374f,2.19f,.147f},
        {-22.86f,7.12f,57.93f,3.632f,1.71f,-.42f},
        {-15.22f,3.391f,58.81f,2.67f,1.626f,-.341f},
        {-12.38f,1.37f,59.55f,1.59f,1.63f,.367f},
        {-20.72f,5.857f,58.91f,2.07f,1.74f,-.71f},
        {-24.71f,6.51f,63.41f,2.047f,1.739f,.21f},
        {-20.41f,3.63f,64.33f,2.173f,.871f,-.341f},
        {-16.841f,2.17f,64.81f,1.236f,1.71f,-.86f},
        {-27.76f,7.46f,65.13f,2.17f,1.243f,.463f},
        {-24.34f,4.027f,70.68f,2.173f,1.632f,.16f},
        {-23.78f,2.316f,72.31f,1.641f,1.843f,.381f},
        {-25.046f,1.29f,76.18f,1.18f,1.43f,.526f},
        {-30.461f,1.91f,80.34f,2.06f,1.421f,.31f},
        {-33.27f,3.74f,89.41f,2.781f,1.836f,-.722f},
        {-32.22f,1.547f,91.36f,1.94f,1.65f,-.19f}
    };
    Random basalt(9523);
    int seed=36101;
    for(auto f:flanks){
        V cap={f.x,f.y,f.z};
        V direction=unit(V{-.73f,f.slope,1.f});
        V side=unit(crossp(up,direction));
        float shoulder=smooth(67.f,52.f,f.z)*smooth(-13.81f,-19.9f,f.x);
        float profile=smooth(.93f,3.07f,f.y);
        float reach=.56f+.28f*shoulder;
        cap.y-=.78f*profile*(1.f-.53f*shoulder);
        cap.x-=.41f+.68f*shoulder;
        int n=int(3+f.span*2.768f);
        for(int j=0;j<n;j++){
            float r=j==0?1.f:basalt(.12f,.763f);
            V q=cap;
            if(j)q+=direction*(f.span*reach*basalt(-.891f,.891f))+
                    side*(f.width*reach*basalt(-1.013f,1.f))-up*basalt(0.f,f.width*.93f);
            float size=f.width*r*reach;
            float len=f.span*r*(reach+.136f);
            float thick=size*basalt(.41f,.84f);
            V tilt=unit(direction+up*basalt(-.076f,.136f));
            V across=unit(up+side*basalt(-.57f,.29f));
            w.shale(q-up*(thick*.81f),tilt*len,across,size,thick,j?34:69,seed++,Shale);
            float depth=std::max(.21f,.52f*(q.y+.78f));
            if(j==0||depth>thick*1.41f)
                w.shale(q-up*(depth+.64f*thick),tilt*(len*.92f),up,size,depth,27,seed++,Shale);
            for(int i=0;i<3;i++){
                V p=q+tilt*(basalt(-.76f,.76f)*len)+side*(basalt(.59f,.91f)*size)-up*(thick*.73f);
                float r=size*basalt(.039f,.23f);
                w.shale(p,tilt*(1.31f*r),across,r,r*.63f,14,seed++,i==1?Flowstone:Shale);
            }
        }
    }
    // 每個岬角留一條向岸壁傾斜的岩根。裸露的頁岩伸入水下，
    // 中段崩塌的部分只在折射和焦散裡看得到，重疊的岩片藏住孤立的直立底座。
    struct Spur {V from,to;float width;};
    constexpr Spur bars[]={
        {{-21.86f,2.71f,62.93f},{-15.92f,.24f,65.12f},1.19f},
        {{-29.28f,1.98f,69.76f},{-21.97f,-.53f,72.73f},1.83f},
        {{-33.04f,.93f,74.49f},{-24.12f,-.49f,76.83f},1.23f},
        {{-36.34f,1.23f,80.57f},{-29.62f,-.27f,80.21f},.89f},
        {{-14.43f,1.18f,58.66f},{-10.61f,-1.18f,61.21f},.73f}
    };
    Random bank(26725);
    for(auto [from,to,width]:bars){
        V along=unit(to-from),side=unit(crossp(up,along));
        int beds=int(4.f*simd::length(to-from));
        for(int i=0;i<beds;i++){
            float t=(i+bank(.17f,.76f))/float(beds);
            float bend=.42f*sinf(t*8.1f+.47f*from.z);
            float run=width*(1.09f-.46f*t);
            float drop=.613f*rough(1.1f*from.x+7.7f*t,.39f*from.z);
            V p=mix(from,to,t)+up*(drop+bank(-.33f,.26f))+side*run*(bend+bank(-.76f,.76f));
            float r=run*bank(.31f,.916f);
            V axis=unit(along+bank(-.19f,.43f)*side+bank(-.21f,.18f)*up);
            V tilt=unit(up+bank(-.53f,.29f)*side);
            float h=r*bank(.24f,.67f);
            float d=std::max(h,.52f*(p.y+1.76f));
            w.shale(p-up*h,axis*r*1.46f,tilt,r,h,38,seed++,Shale);
            w.shale(p-up*(d+.88f*h),axis*r*1.41f,tilt,r*1.09f,d,26,seed++,Shale);
            for(int j=0;j<4;j++){
                float scale=r*bank(.049f,.38f);
                V q=p+axis*r*bank(-1.32f,1.53f)+side*r*bank(-.96f,1.06f)-up*h*bank(.31f,1.46f);
                w.shale(q,axis*scale*1.38f,tilt,scale,scale*.56f,15,seed++,Shale);
            }
        }
    }
    // 部分崩落的深色石塊延伸至台地外側，水蝕後的半淹岩緣形成小海灣。
    for(int i=0;i<50;i++){
        float z=stone(77.01f,94.71f);
        float skirt=rough(.159f*z,2.17f);
        V q={-33.474f+stone(-2.29f,.18f)+1.91f*skirt,stone(-.88f,2.34f)+.74f*skirt,z};
        float size=stone(.41f,2.16f);
        if(fabsf(z-85.71f)<1.36f)continue;
        w.shale(q,unit(V{1,.16f,.43f})*size,up,size*.74f,size*.91f,28,283281+i,Shale);
    }
}

struct SpringBed {
    float x,width,speed,z=0;
};
constexpr SpringBed channels[]={
    {-12.52f,.047f,.461f},{-10.037f,.089f,.59f},{-9.453f,.056f,.39f},
    {-8.74f,.217f,.891f},{-8.137f,.127f,.714f},{-7.63f,.054f,.49f},
    {-5.41f,.097f,.629f},{-3.533f,.064f,.497f},{-3.167f,.093f,.822f},
    {-2.74f,.266f,.891f},{-2.078f,.061f,.43f},{.37f,.041f,.427f},
    {1.669f,.122f,.693f,73.23f},{4.18f,.097f,.71f,75.13f},{5.74f,.134f,.61f,75.84f}
};

float drainage(float x){
    float flow=0;
    for(auto spring:channels){
        float d=(x-spring.x)/(spring.width+.048f);
        flow+=spring.speed/(1.f+d*d*d*d);
    }
    return std::min(1.f,flow);
}
float lip(float x){
    float bend=rough(x*.34f,2.161f)+.233f*rough(x*.767f,6.417f);
    float notch=smooth(-13.01f,-8.17f,x)*smooth(1.14f,-4.19f,x);
    return 71.89f-.287f*(x+5.14f)+.012f*(x+4.1f)*(x+4.1f)+1.19f*bend+notch*(.94f+.51f*rough(.29f*x,7.3f));
}
// x 沿層理方向，d 沿坡面往湖心。每個落差都有獨立的退縮量和崩口。
// 同一高度函數用於岩石、順坡生長的細晶和薄水膜的碰撞。
float stepRock(float x,float d){
    float coarse=rough(.33f*x,.291f*d+.71f);
    float face=rough(x*.74f+.38f*d,d*.93f+8.1f);
    float tooth=rough(3.91f*x+1.41f,.73f*d)+.43f*rough(x*9.41f-.17f*d,1.93f*d);
    float ridge=rough(1.14f*x+.338f*d,5.41f*d+.13f*face);
    float grain=rough(x*11.82f,d*8.51f)+.31f*rough(x*22.35f,d*19.1f);
    float edge=smooth(-19.3f,-14.2f,x)*smooth(6.42f,2.1f,x);
    float sky=smooth(-14.21f,-7.4f,x)*smooth(4.81f,-6.7f,x);
    float shelf=.34f+sky*2.13f+.45f*smooth(-14.1f,-9.4f,x)+.59f*coarse;
    float tall=1.39f*smooth(-9.72f,-7.96f,x)*smooth(-2.65f,-5.19f,x);
    float front=d+.327f*face+.176f*tooth+.061f*grain;
    float sill=1.29f+.719f*coarse+.48f*face+.31f*tooth;
    float outer=2.43f+.61f*face-.48f*coarse;
    float upper=smooth(-.13f,.26f,front);
    float lower=smooth(sill-.17f,sill+.31f,d);
    float last=smooth(outer-.12f,outer+.41f,d+.18f*ridge);
    float crack=rough(.61f*x+.37f*d,1.91f*front);
    float level=shelf+.13f*tall-(.52f+.48f*tall)*upper;
    level-=(.645f+.44f*sky)*lower+(.83f+.36f*sky)*last;
    level-=.136f*d+.92f*smooth(2.86f,4.42f,d)+12.34f*smooth(3.68f,5.24f,d);
    float patch=drainage(x);
    level+=(.223f*face+.158f*tooth+.076f*grain+.14f*ridge+.071f*crack)*(1.f-.514f*patch);
    level-=.089f*patch+.27f*smooth(-.31f,-.76f,d);
    level+=.941f*smooth(-8.68f,-11.71f,x)*smooth(-.56f,-2.73f,d);
    level-=5.86f*smooth(-3.34f,-7.16f,d);
    return mix(-9.83f,level,edge);
}
V bed(float x,float d){return V{x,stepRock(x,d),lip(x)-d};}
}

void World::springs(){
    rng=Random(562412);
    int span=draft?604:1208;
    surface(span,draft?264:495,[&](float u,float v){
        float d=mix(5.37f,-7.21f,v);
        return bed(mix(-20.1f,6.74f,u),d);
    },Ledge,1.17f,false);
    // 朝水面的斷面疊有深色片岩，受水沖刷較深處保留溝槽。
    for(int i=0;i<581;i++){
        float x=rng(-18.3f,4.1f),d=rng(-3.11f,3.14f);
        float sc=rng(.07f,.83f);
        float flow=drainage(x);
        if(flow>.39f)continue;
        float h=sc*rng(.19f,.69f);
        V p=bed(x,d)-up*(h*(.59f+.86f*flow));
        V axis=unit(V{1,rng(-.29f,.071f),rng(-.53f,.21f)});
        shale(p,axis*sc,up,sc*rng(.39f,.84f),h,sc>.51f?23:11,98271+i,Ledge);
    }
    // 從台地頂緣向後延展一層被破裂水晶托起的石脈。
    for(int i=0;i<182;i++){
        float x=rng(-14.1f,1.23f),d=rng(-4.27f,-2.07f);
        float scale=rng(.22f,1.21f);
        float h=scale*(.19f+.93f*smooth(-8.82f,-12.2f,x));
        V p=bed(x,d)-up*.13f;
        shale(p,unit(V{1,.23f,-.13f})*scale,up,.87f*scale,h,20,5447+i,Ledge);
    }
    // 水線留下層疊的石片，水道中的薄片會分開水束。
    for(int i=0;i<1320;i++){
        float x=rng(-17.67f,4.33f),d=rng(-2.11f,3.27f);
        float radius=rng(.024f,.25f);
        V p=bed(x,d);
        if(p.y<-.29f)continue;
        V along=unit(V{rng(.39f,1.12f),rng(-.28f,.18f),rng(-.86f,-.24f)});
        float h=radius*rng(.23f,.91f);
        p.y-=h*rng(.04f,.79f);
        shale(p,along*radius,up,.71f*radius,h,10,8441+i,i%5?Ledge:Basalt);
    }
    for(int i=0;i<629;i++){
        float x=rng(-16.86f,3.38f),d=rng(.16f,.81f);
        if(i%3)d+=rng(1.12f,2.53f);
        float r=rng(.021f,.155f);
        V p=bed(x,d)-up*r;
        if(p.y<-.26f)continue;
        tooth(p,-up*r*rng(1.87f,4.11f),r,9,Ledge);
    }
    IslandRelief rock(*this);
    strand(*this,rock);
    growSeam(*this,rock);
    rock.include(*this);
    westImpacts.clear();
    westBank(*this);
    // 水沿岩面滑動，坡面落得更快時離開岩石做拋體運動。遇到下一階
    // 消耗法向動量，從碰撞點重新加速。每一列保留自泉口流出的實際秒數。
    islandImpacts.clear();
    for(auto spring:channels){
        constexpr int steps=339;
        constexpr float step=.03125f;
        float z0=spring.z?spring.z:lip(spring.x)+2.23f;
        int strips=std::max(12,int(spring.width*(draft?73.f:141.f)));
        std::vector<V> row((steps+1)*(strips+1));
        std::vector<float> travel(row.size());
        std::array<float,steps+1> centre,spread;
        float x=spring.x,drift=0.f,y=rock.surface(x,z0);
        float inertia=0;
        // 同一股水共享重心與橫向動量。碰到較高的碎石時朝較低的槽偏移，
        // 飛離岩唇後只保留慣性，不會在半空拐彎跟隨下方的岩面。
        for(int j=0;j<=steps;j++){
            float z=z0-j*step;
            float side=.087f+spring.width*.64f;
            float h=rock.surface(x,z);
            float left=rock.surface(x-side,z-.066f),right=rock.surface(x+side,z-.066f);
            float slope=std::clamp(.57f*(left-right)/side,-.89f,.89f);
            if(y<h+.043f){
                float curve=.07f*sinf(3.1f*z+5.3f*spring.x)+.13f*rough(.67f*z,1.89f*x);
                drift=mix(drift,slope+curve-.293f*(x-spring.x),.167f);
                inertia=std::min(0.f,(h-y)/step);
                y=h;
            }
            float banks=sat(((left+right)*.5f-h)*2.f);
            float width=1.081f-.36f*banks+.21f*rough(z*1.34f,x*2.1f);
            centre[j]=x;
            spread[j]=j?mix(spread[j-1],width,.117f):width;
            x+=std::clamp(drift,-.687f,.687f)*step;
            inertia-=9.80665f*step;
            y+=inertia*step;
        }
        for(int i=0;i<=strips;i++){
            float u=2.f*i/strips-1.f;
            float flow=spring.speed*(1.f+.13f*sinf(11.31f*u+spring.x)+.056f*sinf(23.7f*u));
            float discharge=flow*(.146f+.854f*(1.f-u*u));
            float top=0;
            float speed=flow,vy=0,y=0,elapsed=0;
            bool landed=false;
            for(int j=0;j<=steps;j++){
                int k=j*(strips+1)+i;
                if(landed){
                    row[k]=row[k-strips-1];
                    travel[k]=travel[k-strips-1];
                    continue;
                }
                float z=z0-step*j;
                float x=centre[j]+u*spring.width*spread[j];
                float h=rock.surface(x,z);
                float thickness=discharge*.038f/(spread[j]*std::max(.371f,hypotf(speed,vy)));
                if(j){
                    float dist=hypotf(step,x-row[k-strips-1].x);
                    float dt=dist/speed;
                    float next=y+vy*dt-4.903325f*dt*dt;
                    vy-=9.80665f*dt;
                    if(next<h+thickness){
                        float slope=std::clamp((top-h)/dist,-.49f,2.84f);
                        float loss=std::max(0.f,-vy-slope*speed);
                        speed=std::clamp(speed*(1-.79f*dt)+loss*.14f+slope*dt*1.48f,.74f*flow,2.26f);
                        // 遇到陡升的孤石，水膜被遮蔽後從旁邊較低處繞出，避免憑空躍起。
                        next=std::min(h+thickness,y+.59f*dist);
                        vy=mix(vy,std::min(.13f,-slope*speed),.83f);
                    }
                    elapsed+=dt;y=next;
                }else y=h+thickness;
                row[k]=V{x,y,z};
                travel[k]=elapsed;
                if(j&&y<=-.049f&&h<-.047f){
                    row[k].y=-.049f;
                    if(i==strips/2)islandImpacts.push_back(V{x,flow*(.26f+spring.width*3.62f),z});
                    landed=true;
                }else row[k].y=std::max(row[k].y,-.049f);
                top=h;
            }
        }
        size_t first=vertices.size();
        surface(strips,steps,[&](float u,float v){
            return row[int(v*steps+.5f)*(strips+1)+int(u*strips+.5f)];
        },Runoff,1,false);
        for(size_t i=0;i<travel.size();i++)vertices[first+i].n.w=travel[i];
    }
}
} // namespace grotto
