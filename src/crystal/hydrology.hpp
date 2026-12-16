#pragma once
#include "world.hpp"
namespace grotto {
constexpr int gridSize=416;
#include "shore.hpp"
struct Drop {F center,speed;};
static_assert(sizeof(Drop)==32);
struct Pool {
    float x0,z0,size,dx,dt;
    int zone,steps,at,until;
    std::vector<float> terrain,bed,drag,dx2,dz2,previous,water,foam,edge;
    struct Extension {int cell,source[4],n;};
    std::vector<Extension> apron;
    std::vector<F> image;
    std::vector<T> current;
    std::vector<float> transported;
    std::vector<F> drift,nextDrift;
    void setup(const World&,int);
    void waveStep();
    void advect();
    void disturb(float x,float z,float power,float radius,float bubbles);
    void pack();
    float ground(float x,float z)const;
};
// 第三次反彈前水珠已被吸收。其餘類別記錄獨立的滴水、前緣碎水和水舌捲起的液珠。
enum DropOrigin { Drip=3, Atomized=4, RimDrop=5 };
struct Particle {V position,velocity;float mass;int bounces;};
struct Spring {V tip;float reference,period,radius;};
struct Eruption {
    V base,across;
    float start,span,width,lift,speed,curl,volume,seed;
    bool bore=false;
};
// 法線由相鄰水絲在快門中點的切向量求得。w 儲存受拉伸後的相對厚度。
// skin 記錄膜厚（公尺）、孔緣積水、流束凝聚度及迎背面記號。
struct WaterVertex { F a,b,detail; F normal={0,1,0,1},skin={}; };
static_assert(sizeof(WaterVertex)==80);
struct WaterMesh {
    std::vector<WaterVertex> points;
    std::vector<uint32_t> indices;
    std::vector<uint8_t> air;
    void aerate(V p,float radius,float mass);
    void form(const Pool& pool,const std::vector<Eruption>& impacts,float time,float shutter);
};
struct PortFilm {
    struct Strike { T uv,impulse;float time,radius,weight,phase; };
    std::vector<Strike> hits;
    std::vector<float> height;
    std::vector<F> surface;
    void prepare();
    bool active(float t)const;
    void sample(float t);
};
struct Hydrology {
    Pool zone[3];
    std::vector<Spring> seams;
    std::vector<V> islandImpacts,westImpacts;
    std::vector<Particle> parcels;
    std::vector<Eruption> impacts;
    Random wake{7139},jet{24732},spritz{94901},surge{3144};
    struct Impact { V moment={}; float strength=0; };
    std::array<Impact,12> pressure{};
    void accumulate(V p,float momentum);
    void returnFlow(Pool& pool,float time);
    std::array<float,32> available{};
    void burst(Pool& pool,V p,V velocity,float mass,float t,bool rock);
    void droplets(float t);
    std::vector<T> spray;
    std::vector<uint32_t> cells;
    std::vector<Drop> drops;
    Random current{3177},lakeCurrent{8653},rain{927};
    bool first=true;
    explicit Hydrology(const World&);
    void splash(Pool&,float);
    void waterfall(Pool&,float);
    void foamGrid();
    std::vector<Particle> rimDrops(float time)const;
    void indexDrops();
    unsigned advance(int frame);
};
} // namespace grotto
