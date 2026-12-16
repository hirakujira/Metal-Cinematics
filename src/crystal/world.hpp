#pragma once
#include "../common/math.hpp"
#include <string>
#include <stdexcept>

namespace grotto {
constexpr const char* minerals[]={
    "rock_face_03_diff_4k.jpg","rock_face_03_nor_gl_4k.jpg","rock_face_03_arm_2k.jpg","rock_face_03_disp_2k.png",
    "amethyst-zoning.png","aqua-growth.png","quartz-veil.png","limestone.png",
    "matrix.png","calcite-relief.png","upper-gallery.png","water-lace.png","foam.png",
    "travertine.png","wet-karst.png","beryl-cleavage.png","amethyst-cleavage.png","smoky-quartz.png","breakup.png","runnel.png",
    "fluid-inclusions.png","calcite-rind.png","amethyst-lamellae.png","aerated-water.png",
    "aquamarine-lamellae.png","beryl-feather.png","quartz-chips.png"
};
constexpr int kGem=32;
constexpr int kPlanes=24;
constexpr int kFrames=2400;
constexpr float kWater=0;
constexpr float kLakeZ=80;
enum RockKind { Wall=0, Sinter=1, Pebble=2, Obsidian=3, Chalk=4, Mineral=5, Flowstone=6, Basalt=7, Cliff=8, PoolLip=9, SkylightRim=10, Overhang=12, Island=13, Reef=14, Colonnade=15, CalciteRim=16, Shale=17, Dripstone=18, Rimstone=19, Ledge=20, Runoff=21, Alcove=22, Fissure=23, Overfall=24 };
enum MineralKind { Sea=0, Violet=1, Frost=2, Honey=3, Heart=4, Tabular=5 };

struct RockVertex { F p, n; };
struct Crystal {
    F base, ex, ey, ez;
    F plane[kPlanes];
};
// forward.w 為軸上焦距離，lens.xyz 依序為入瞳半徑（公尺）、曝光時間（秒）、橫向場曲。
struct View { F eye, u, v, forward, lens; };
struct Settings {
    View a,b;
    simd::uint4 pixels,run;
    F values;
};
static_assert(sizeof(RockVertex)==32&&sizeof(Crystal)==448&&sizeof(Settings)==208);
View viewpoint(float seconds,float aspect=16.f/9);
inline V pos(F a){return {a.x,a.y,a.z};}

void readRockMap(const char* name,bool gray,int& w,int& h,std::vector<uint8_t>& dst);
// 西崖上部向後退，並沿同一斷層降低露頭。保留原有岸線與洞內低處的侵蝕紋。
inline V westRecess(V p){
    float west=smooth(-15.f,-36.f,p.x)*smooth(61.f,76.f,p.z)*smooth(159.f,130.f,p.z);
    float rise=std::max(0.f,p.y-25.f);
    p.x-=.83f*west*rise;
    float shelf=smooth(-25.f,-39.f,p.x)*smooth(80.f,96.f,p.z)*smooth(154.f,130.f,p.z);
    float top=36.7f+2.67f*rough(p.x*.072f,p.z*.19f);
    p.y-=shelf*.86f*std::max(0.f,p.y-top);
    return p;
}
struct World {
    // 四段網格共用列寬。保留頂點與索引的半開區間供三視圖繪製剖面。
    struct RoofMesh {
        uint32_t first=0,segments=0,rim=0,end=0,exterior=0,limit=0;
        size_t index=0,endIndex=0;
    } roofMesh;
    Random rng{375};
    std::vector<RockVertex> vertices;
    std::vector<uint32_t> indices;
    std::vector<Crystal> gems;
    // 晶種依生成順序編號。淘汰穿入母岩或主晶的晶柱時，保留後續晶種的切面與生長方向。
    uint32_t nextSeed=0;
    std::vector<uint32_t> gemSeeds;
    std::vector<F> bubbles;
    std::vector<V> islandImpacts,westImpacts;
    std::vector<uint8_t> displacement,relief;
    int mapW=0,mapH=0,reliefW=0,reliefH=0;
    bool draft=false;
    // 位移先於差分法線，讓被流水切開的凹槽保留正確的高光方向。
    V (*erosion)(V)=nullptr;
    void add(V p,V n,int type,float tone=1){
        vertices.push_back({vec4(p,float(type)),vec4(n,tone)});
    }
    void tri(int a,int b,int c){indices.push_back(a);indices.push_back(b);indices.push_back(c);}
    void quad(int a,int b,int c,int d){tri(a,b,c);tri(a,c,d);}
    // 開口石壁的邊界與封閉曲面的接縫需要分開處理，避免法線在接縫處出現亮線。
    template<class S> void surface(int w,int h,S sample,int type,float tone=1,bool wrap=true){
        int start=(int)vertices.size();
        for(int j=0;j<=h;j++)for(int i=0;i<=w;i++){
            V p=sample(float(i)/w,float(j)/h);
            if(erosion&&type!=PoolLip)p=erosion(p);
            int k=int(vertices.size());
            add(p,{0,0,0},type,tone);
            if(i&&j)quad(k-w-2,k-w-1,k,k-1);
        }
        int line=w+1;
        for(int j=0;j<=h;j++)for(int i=0;i<=w;i++){
            int k=start+j*line+i;
            int a=i? k-1:(wrap?k+w-1:k);
            int b=i<w?k+1:(wrap?k-w+1:k);
            V du=pos(vertices[b].p)-pos(vertices[a].p);
            V dv=pos(vertices[j==h?k:k+line].p)-pos(vertices[j?k-line:k].p);
            V n=crossp(du,dv);
            vertices[k].n=vec4(simd::length_squared(n)>.000000000000000001f?unit(n):up,tone);
        }
    }
    void boulder(V center,V scale,int n,int type=Wall,float rotation=0,float irregular=1);
    void tooth(V root,V axis,float r,int n,int type,bool collar=false);
    void facets(const Crystal& g);
    void plate(V base,V axis,float radius,float spin);
    Crystal prism(V base,V axis,float width,int hue,float distortion=.1f,float spin=-1);
    void fan(V base,V axis,float length,int count,int hue,float spread=.64f);
    void ledge(V base,V tangent,float extent,float elevation,float slope,float scale,int material);
    void shale(V root,V axis,V normal,float width,float depth,int cuts,int seed,int type=Shale);
    void crag(V base,V normal,V scale,int type,float phase);
    void detail();
    void gallery();
    void skylights();
    void reef();
    void springs();
    void cleft();
    void hall();
    void matrix();
    void overgrowth();
    void floor();
    void cavern();
    void rim(V a,V b,float depth,int n,int type);
    void crystalIsland();
    void shallows();
    void matrixVeins();
    void traverse();
    float height(float x,float z)const;
    float disp(float x,float y)const;
    float calcite(V p)const;
    void build();
};
} // namespace grotto
