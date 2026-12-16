#include "hydrology.hpp"

namespace grotto {
// 每次撞擊只噴出一小片水。幾何、飛沫與落回池中的位置共用同一條阻力彈道。
// u 橫跨扇面，v 是這股水離開撞擊點的時刻，不會跟著目前幀號平移。
struct Ejecta {
    V source,velocity;
    float delay;
    static constexpr float drag=.86f;
    V at(float dt)const {
        float t=std::max(0.f,dt-delay);
        float run=(1.f-expf(-drag*t))/drag;
        return source+velocity*run+up*((run-t)*(9.80665f/drag));
    }
    V velocityAt(float dt)const{
        float attenuation=expf(-drag*std::max(0.f,dt-delay));
        return velocity*attenuation-up*((1.f-attenuation)*(9.80665f/drag));
    }
    float visibility(const Pool& pool,V p,float life)const{
        if(life<=0||p.y<=0)return 0;
        float clearance=p.y-pool.ground(p.x,p.z);
        if(clearance<=0.f)return 0;
        // 以發射時間為原點跨步，略過已超出碰撞圖高度的區間。只要中途
        // 撞過岩石，後續的扇面不能從岩石另一邊重新冒出。
        float step=.055f/std::max(1.f,simd::length(V{velocity.x,0,velocity.z}));
        for(float t=step;t<life;t+=step){
            V q=at(delay+t);
            if(q.y>1.55f)continue;
            clearance=std::min(clearance,q.y-pool.ground(q.x,q.z));
            if(clearance<0.f)return 0;
        }
        return smooth(.0f,.047f,clearance);
    }
};
static Ejecta strand(const Eruption& e,float u,float v){
    float a=2*u-1.f;
    V side=crossp(up,e.across);
    float wave=rough(3.f*u+.72f*v,e.seed+v*2.86f);
    float k=rough(9.16f*u+2.44f*v,6.71f*v-e.seed);
    float r=rough(24.14f*u+e.seed,13.22f*v);
    float ridge=rough(1.87f*u,e.seed+v*.71f);
    if(e.bore){
        // 落點受到整束水的衝量，水牆先向外抬起，頂端再由扇面分離成滴。
        float shear=.37f*wave+.23f*k+.103f*r;
        V source=e.base+side*((a+.13f*ridge)*e.width);
        source+=e.across*((1.f-v)*.132f+wave*.047f);
        float angle=a*e.curl+.156f*ridge+.081f*wave+.034f*k;
        V dir=e.across*cosf(angle)+side*sinf(angle);
        float s=e.speed*(1.22f-.27f*v+.19f*shear+.067f*ridge);
        float rise=e.lift*(.51f+.49f*v)*(.97f-.341f*a*a+.17f*wave+.11f*k+.054f*r);
        float delay=e.span*(1.f-v)*(.944f+.12f*shear);
        return {source,dir*s+up*rise,delay};
    }
    float radius=e.width*(.66f+.24f*ridge+.21f*v);
    V pos=e.base+side*(radius*a)+e.across*(radius*(.14f*wave-.31f*v));
    float s=e.speed*(1.f+.193f*wave+.066f*k+.021f*r)*(.67f+.44f*v);
    float flare=a*e.curl+.31f*ridge+.069f*k+.023f*r;
    V dir=e.across*cosf(flare)+side*sinf(flare);
    float falloff=1.f-.271f*a*a;
    float height=e.lift*(.71f+.31f*v)*falloff*(.98f+.24f*wave+.088f*k+.023f*r);
    float birth=e.span*(1.f-v)*(.86f+.16f*wave+.052f*k);
    return {pos,dir*s+up*height,birth};
}
void Hydrology::accumulate(V p,float momentum){
    int i=std::clamp(int((p.x-3.18f)*1.342f),0,11);
    pressure[i].strength+=momentum;
    pressure[i].moment+=p*momentum;
}
// 撞到右岸岩肩的下半股水失去大部分法向速度，順著兩道斜坡回到池裡。
// 每股水的年齡從第一次碰岩算起。固定步長的重力積分可以直接重建任一格。
struct Wash {
    V p,v;
    float mass,air,clock;
};
static Wash wash(const Pool& pool,float x,float birth,float age){
    float z=sillZ(x);
    float h=.65f;
    for(int i=0;i<3;i++){
        float dt=spillAge(sillHeight(x)-h);
        z=sillZ(x)+dt*spillSpeed(x,birth-dt);
        h=std::clamp(pool.ground(x,z),.0f,.906f);
    }
    float time=birth-spillAge(sillHeight(x)-h);
    float flux=discharge(x,time);
    float crest=surgeAtLip(x,time);
    float wave=rough(x*5.74f,birth*4.32f);
    float b=rough(x*12.29f+wave,birth*8.21f);
    float flow=smooth(8.37f,8.71f,x)*smooth(9.49f,9.03f,x)*smooth(.13f,.51f,h);
    float mass=flow*(.24f+.79f*flux)*smooth(-.63f,.16f,wave+.51f*b);
    float speed=1.69f+.59f*crest+.36f*wave;
    float angle=.43f+.38f*(x-8.84f)+.18f*wave+.097f*b;
    float lift=.51f+.79f*crest+.38f*wave+.29f*b;
    V p={x,h+.027f,z};
    V v={-speed*cosf(angle),lift,-speed*sinf(angle)-.39f};
    float air=.22f+.31f*crest;
    float dt=1.f/120.f,t=0.f;
    while(t<age&&p.y>.0f){
        float step=std::min(dt,age-t);
        p+=v*step-up*(4.903325f*step*step);
        v-=up*(9.80665f*step);
        t+=step;
        float floor=pool.ground(p.x,p.z);
        if(floor<.0f||p.y>floor+.013f)continue;
        float r=.073f;
        V normal=unit(V{pool.ground(p.x-r,p.z)-pool.ground(p.x+r,p.z),2.f*r,
                        pool.ground(p.x,p.z-r)-pool.ground(p.x,p.z+r)});
        float into=std::min(.0f,simd::dot(v,normal));
        v=(v-normal*(1.17f*into))*.961f;
        air=sat(air-.13f*into);
        p.y=floor+.013f;
    }
    return {p,v,mass,air,t};
}
// 同一條流線到達池面的時刻與動量供淺水格使用。固定 30 Hz 發射，
// 以模擬時間步決定落水事件，不依賴渲染器抽取了哪些影格。
static void washImpacts(Pool& pool){
    int now=pool.at;
    for(int j=(now-96)/4;j<=now/4;j++){
        float birth=j/30.f;
        for(int i=0;i<5;i++){
            float x=8.53f+.175f*i+.11f*hash(i,j);
            Wash a=wash(pool,x,birth,.79f);
            if(a.p.y>0.f||a.mass<.043f||4*j+int(a.clock*120.f)!=now)continue;
            float energy=sat(-a.v.y*.253f)*a.mass;
            pool.disturb(a.p.x,a.p.z,-.013f*energy,.119f,.41f*energy);
        }
    }
}
void Hydrology::returnFlow(Pool& pool,float time){
    washImpacts(pool);
    // 小範圍的壓力在兩次波峰間耗散。積到足夠的衝量才會推起連續的白水。
    float damping=expf(-pool.dt/.362f);
    for(auto& bin:pressure){
        bin.strength*=damping;
        bin.moment*=damping;
        if(bin.strength<148.f)continue;
        V p=bin.moment/bin.strength;
        float y=std::max(.0f,pool.ground(p.x,p.z));
        p.y=y+.017f;
        float force=std::clamp(bin.strength/148.f,.86f,1.19f);
        float bias=.42f*tanhf((p.x-7.86f)*2.81f);
        V dir=compass(kPi+bias+surge(-.41f,.41f));
        float span=surge(.181f,.35f),width=surge(.245f,.455f);
        float lift=(y>.1f?surge(3.13f,5.18f):surge(2.93f,4.32f))*force;
        lift*=.61f+.37f*smooth(4.37f,5.39f,p.x);
        float speed=surge(1.18f,2.76f);
        Eruption e{p,dir,time,span,width,lift,speed,surge(.312f,.619f),
                   surge(.83f,1.18f)*force,surge(1.f,433.f),true};
        impacts.push_back(e);
        if(y<=.0f)pool.disturb(p.x,p.z,-.045f*force,.43f,.87f);
        bin={};
    }
}
void Hydrology::burst(Pool& pool,V p,V velocity,float mass,float t,bool rock){
    int index=std::clamp(int((p.x-3.f)*3.56f),0,31);
    accumulate(p,mass*sat(-velocity.y*.10197f));
    if(t<available[index]||mass<.053f)return;
    float chance=rock?.019f:.0051f;
    if(wake()>chance*(.11f+mass))return;
    float impulse=std::min(1.f,-velocity.y*.103f);
    float lift=wake(2.11f,4.81f)*impulse;
    float power=mass*(.66f+.42f*impulse)*(rock&&p.x<7.1f?.24f:1.f);
    if(rock)lift=p.x>7.53f?wake(3.7f,6.27f):wake(2.1f,4.1f);
    float width=wake(.103f,.386f);
    float angle=wake(-1.22f,1.22f)+kPi;
    if(!rock&&p.x>7.41f&&p.x<9.35f){
        angle=mix(angle,2.31f,.62f);lift*=1.12f;
    }
    if(rock)angle+=(p.x>7.53f?.46f:-.46f);
    float speed=wake(1.06f,3.37f);
    available[index]=t+wake(.146f,.327f);
    Eruption e{p,compass(angle),t,wake(.123f,.314f),width,lift,speed,
               wake(.273f,.846f),power,wake(1.f,233.f)};
    impacts.push_back(e);
    if(!rock)pool.disturb(p.x,p.z,wake(.017f,.047f)*power,.15f+width*.48f,.63f*power);
}
void Hydrology::droplets(float t){
    std::erase_if(impacts,[t](const auto& e){return t-e.start>1.85f;});
    Pool& pool=zone[1];
    returnFlow(pool,t);
    for(const auto& e:impacts){
        float age=t-e.start;
        if(age<0.f||age>e.span)continue;
        // 初速最高的水絲在最外緣分裂。離開薄膜後再交給三維碰撞求解。
        Random& flow=e.bore?surge:wake;
        for(int i=0;i<(e.bore?18:7);i++){
            float u=flow(),v=sat(1.f-age/e.span);
            auto a=strand(e,u,v);
            V delta=up*flow(.074f,.827f)+compass(flow.angle())*flow(.093f,1.11f);
            float size=std::min(.671f,e.volume*flow(.091f,.524f))*(e.bore?.53f:1.f);
            if(!e.bore&&i==0&&flow()<.107f){
                size*=1.89f;
                delta+=V{flow(-1.46f,1.46f),flow(.17f,1.64f),flow(-5.4f,-2.44f)};
            }
            V p=a.source+up*(.014f+std::max(.0f,pool.ground(a.source.x,a.source.z)-a.source.y));
            parcels.push_back({p,a.velocity+delta,size,1});
        }
    }
}
// 由同一發射扇或水簾的相鄰質點估計面積變化，避免三角形對角線
// 直接成為高亮稜線。每塊網格獨立處理，摺疊時不會混入另一股水的法線。
static void surfaceNormals(WaterMesh& mesh,uint32_t base,int cols,int rows,float area,bool stream=false){
    auto center=[&](int j,int i){
        auto& v=mesh.points[base+j*(cols+1)+i];
        return .5f*pos(v.a+v.b);
    };
    for(int j=0;j<=rows;j++){
        int low=std::max(0,j-1),high=std::min(j+1,rows);
        for(int i=0;i<=cols;i++){
            int a=std::max(0,i-1),b=std::min(cols,i+1);
            V u=(center(j,b)-center(j,a))*(1.f/(b-a));
            V v=(center(high,i)-center(low,i))*(1.f/(high-low));
            V n=crossp(u,v);
            float norm=simd::length(n);
            if(norm<1.e-10f)continue;
            // 水幕加密處的節點間距較小。按離岩時的實際寬度換算流量，
            // 避免只因網格變密便把薄水絲算得過厚。
            float rest=area;
            if(stream){
                const auto* row=mesh.points.data()+base+j*(cols+1);
                rest*=fabsf(row[b].a.w-row[a].a.w)/(b-a);
            }
            float thickness=std::clamp(sqrtf(rest/norm),.16f,1.76f);
            mesh.points[base+j*(cols+1)+i].normal=vec4(n/norm,thickness);
        }
    }
}
// 水幕與鏡罩碰撞共用質點初始條件。生成年齡取決於離開岩唇的絕對時刻。
struct Filament {
    V start,velocity;
    float wobble,vein,fill,core;
    V at(float dt)const{return start+velocity*dt-up*(4.903325f*dt*dt);}
};
static Filament filament(int k,float x,float birth){
    float offset=14.71f*k;
    float depth=.031f+.164f*k;
    float flux=discharge(x,birth);
    float wobble=rough(2.07f*x+offset,birth*2.87f);
    float vein=rough(6.24f*x+offset,3.67f*birth-.74f*x);
    float jet=rough(13.24f*x+.22f*wobble+offset,birth*5.84f+1.07f*vein);
    float swell=rough(1.37f*x+offset,birth*2.31f+.94f*vein);
    float crest=surgeAtLip(x,birth);
    float crestWave=rough(2.74f*x+.36f*k,4.27f*birth+.34f*wobble);
    float core=smooth(.136f,.964f,.59f*crest+.57f*flux+.39f*crestWave-.089f*k);
    V start={x,sillHeight(x)-.028f*k,sillZ(x)-.36f*depth};
    // 狹槽的岩脊讓薄水簾重新分股，接近兩條銳緣時速度隨細小溝紋改變。
    float packet=core*(1.f-.93f*narrowSill(x));
    float fine=1.f-.714f*packet;
    V velocity={.153f*wobble+.079f*vein+.026f*jet,-.4f,
                spillSpeed(x,birth)-depth+.14f*swell+.081f*vein+.032f*jet};
    velocity+=packet*V{.086f*crestWave-.036f*wobble-.061f*vein-.021f*jet,0,
                       .077f*crestWave-.02f*swell-.058f*vein-.023f*jet};
    float fill=std::max(.0f,.54f+.84f*wobble+.86f*vein+.29f*jet-.132f*k);
    // 岩唇裂隙讓旁邊的細流在離開岩面時水平錯開幾毫米。
    // 擾動以釋放時刻為座標，水膜、飛沫和球罩碰撞沿同一拋物線下落。
    float braid=smooth(6.48f,6.91f,x)*smooth(8.29f,7.96f,x);
    if(braid>0.f){
        float tip=noise(x*21.13f+offset+.71f*jet,27.17f*birth+.49f*vein)-.5f;
        float fold=noise(x*39.71f+.64f*tip,39.13f*birth+offset+1.78f*jet)-.5f;
        float spray=noise(x*47.29f+offset+.41f*tip,14.88f*birth+1.49f*fold)-.5f;
        velocity+=V{.037f*tip+.017f*fold,.041f*spray,.056f*fold+.028f*spray}*(braid*fine);
        float thread=smooth(-.28f,.106f,tip+.63f*fold+.91f*spray);
        fill*=mix(1.f,.036f+1.47f*thread,braid);
    }
    fill=mix(fill,.773f+.512f*crest+.539f*crestWave,.749f*packet);
    return {start,velocity,wobble,vein,fill*(.117f+.917f*flux),core};
}
// 孔洞在發射座標裡成核，之後與水團一起運動。Taylor–Culick 回縮速度
// sqrt(2σ/ρh) 由當地膜厚決定。發射時間軸以離岩後的初段速度換算公尺，
// 孔在自由落體途中會因縱向加速而拉長，收回的水集中到捲邊。
struct Perforation {float film,rim;};
static Perforation rupture(int layer,float x,float birth,float age,const Filament& jet){
    if(age<.312f)return {1,0};
    constexpr float cell=.187f,dt=.0783f;
    float u=(x+.026f*jet.vein+.054f*jet.wobble)/cell;
    float v=(birth+.008f*jet.vein+.017f*jet.wobble)/dt;
    int ix=int(floorf(u)),iy=int(floorf(v));
    float gauge=.0011f+.0053f*sat(jet.fill)+.0047f*jet.core;
    float rate=sqrtf(.144f/(998.f*gauge));
    float slit=cell,active=0;
    for(int j=iy-1;j<=iy+1;j++)for(int i=ix-1;i<=ix+1;i++){
        int key=i+layer*1237;
        float seed=hash(key,j);
        float elapsed=age-(.321f+.556f*seed+.112f*jet.core);
        if(elapsed<=0.f)continue;
        float dx=u-i-.139f-.722f*hash(key+331,j+73);
        float dy=v-j-.139f-.722f*hash(key+123,j+831);
        float r=std::min(.142f,rate*elapsed);
        float d2=(dx*dx+dy*dy)*cell*cell;
        if(d2>(r+.044f)*(r+.044f))continue;
        float dist=sqrtf(d2)-r;
        if(dist<slit){slit=dist;active=smooth(.0f,.024f,r);}
    }
    float edge=smooth(-.011f,.012f,slit);
    float rim=active*smooth(.036f,.001f,slit)*edge;
    return {mix(1.f,edge,active),rim};
}
// 在水絲飛行路徑上求首次進入球罩的時刻。以局部相對速度求初值，再沿
// 真正的拋物線和相機曲線修正。點樣本取自水幕的發射參數，不依賴幀序。
void PortFilm::prepare(){
    hits.clear();
    height.resize(portWidth*portHeight);
    surface.resize(height.size());
    Random spray(694946);
    const float r=portRadius();
    for(int j=0;j<372;j++){
        float birth=16.73f+j/286.f;
        for(int i=0;i<228;i++){
            float x=6.78f+.0062f*i;
            for(int k=0;k<3;k++){
                Filament flow=filament(k,x,birth);
                if(flow.fill<.001f)continue;
                float age=spillAge(flow.start.y);
                for(int step=0;step<2;step++){
                    float y=viewpoint(birth+age).eye.y;
                    age=spillAge(std::max(.001f,flow.start.y-y));
                }
                float t=birth+age;
                V p=flow.at(age)-pos(viewpoint(t).eye);
                if(simd::length_squared(p)>5.f*r*r)continue;
                V camera=(pos(viewpoint(t+.002f).eye)-pos(viewpoint(t-.002f).eye))*250.f;
                V v=flow.velocity-up*(9.80665f*age)-camera;
                float dot=simd::dot(p,v),vv=simd::length_squared(v);
                float d=dot*dot-vv*(simd::length_squared(p)-r*r);
                if(d<=0)continue;
                t+=(-dot-sqrtf(d))/vv;
                for(int step=0;step<2;step++){
                    V q=flow.at(t-birth)-pos(viewpoint(t).eye);
                    float den=2.f*simd::dot(q,v);
                    if(den<-.0004f)t-=(simd::length_squared(q)-r*r)/den;
                }
                View pose=viewpoint(t);
                V q=flow.at(t-birth)-pos(pose.eye);
                if(fabsf(simd::length(q)-r)>.0001f)continue;
                V n=unit(q),u=pos(pose.u),b=pos(pose.v),f=pos(pose.forward);
                float slope=simd::dot(n,f),speed=-simd::dot(v,n);
                if(slope<.14f||speed<.042f)continue;
                auto film=rupture(k,x,birth,t-birth,flow);
                float fill=flow.fill*(film.film+.87f*film.rim);
                float chance=.83f*sat(fill)*smooth(.16f,3.7f,speed);
                if(spray()>chance)continue;
                T uv={atan2f(simd::dot(n,u),slope),asinf(simd::clamp(simd::dot(n,b),-1.f,1.f))};
                V east=unit(crossp(b,n)),north=crossp(n,east);
                float amount=std::min(1.47f,fill)*(.43f+.57f*sat(speed*.102f));
                float radius=(.019f+.187f*powf(spray(),1.43f))*sqrtf(.62f+amount);
                T impulse={simd::dot(v,east),simd::dot(v,north)};
                hits.push_back({uv,impulse*spray(.019f,.085f),t,radius,amount,spray.angle()});
            }
        }
    }
    std::sort(hits.begin(),hits.end(),[](auto a,auto b){return a.time<b.time;});
}
bool PortFilm::active(float t)const{
    return !hits.empty()&&t>=hits.front().time-.009f&&t<hits.back().time+2.19f;
}
// 球面上的水珠先沿入射切線滑行，再由重力與水膜阻力決定速度。越細的
// 水珠越容易釘在玻璃上。沿途留下厚度遞減的細水尾，在同一高度場結合。
void PortFilm::sample(float t){
    std::fill(height.begin(),height.end(),0.f);
    auto view=viewpoint(t);
    V gravity=-up*9.80665f;
    T g={simd::dot(gravity,pos(view.u)),simd::dot(gravity,pos(view.v))};
    for(auto& h:hits){
        float age=t-h.time;
        if(age<=0)continue;
        float fluid=smooth(.012f,.141f,h.radius);
        float life=.46f+1.69f*(1.f-fluid)*(.61f+.38f*sinf(h.phase));
        if(age>life)continue;
        float drip=.026f+.801f*fluid;
        auto position=[&](float dt){
            float lag=.032f+.017f*fluid;
            float drag=lag*(1.f-expf(-dt/lag));
            T delta=(drag*h.impulse+(dt-drag)*(.027f*drip)*g)/portRadius();
            delta.x=(delta.x+.047f*delta.y*sinf(h.phase+dt*5.13f))/std::max(.43f,cosf(h.uv.y));
            return h.uv+delta;
        };
        float loss=smooth(life,.43f*life,age);
        float spread=smooth(0,.013f,age)*(1.f+.213f*expf(-35.f*age)*sinf(148.f*age));
        // 衝擊後的水攤會沿球罩往下排，只有接近毛細長度的小水珠能停留。
        // 以表面張力和重力的平衡尺度求殘留半徑，由撞擊速度調整排水時間。
        constexpr float sigma=.0728f,rho=998.f;
        float capillary=sqrtf(sigma/(rho*9.80665f));
        float initial=h.radius*portRadius();
        float retained=capillary*(1.17f+.24f*cosf(h.phase));
        float travel=std::max(0.f,initial-retained);
        float slip=simd::length(h.impulse)+sqrtf(9.80665f*initial);
        float relaxation=.013f+1.38f*travel/std::max(.17f,slip);
        float drained=1.f-expf(-std::max(.0f,age-.008f)/relaxation);
        float radius=(initial-travel*drained)*spread*(.66f+.199f*loss)/portRadius();
        int tails=fluid>.09f?22:1;
        for(int j=0;j<tails;j++){
            float u=j/float(tails);
            T c=position(std::max(0.f,age-u*std::min(.211f,age)));
            float neck=1.f-.51f*drained*fluid;
            float bead=.78f+.22f*sinf(h.phase+41.64f*u+age*7.1f);
            float trail=j?.39f*neck*bead*(1.f-u)*smooth(.02f,.47f,fluid):1.f;
            float ru=radius*trail*(1.f-.449f*fluid)/std::max(.55f,cosf(c.y));
            float rv=radius*trail*(1.f+.19f*fluid);
            if(ru<.0008f||fabsf(c.x)>1.2f+ru||fabsf(c.y)>.9f+rv)continue;
            float x=float(portDensity)*c.x+.5f*(portWidth-1),y=float(portDensity)*c.y+.5f*(portHeight-1);
            float rx=ru*float(portDensity),ry=rv*float(portDensity);
            int x0=std::max(0,int(x-rx*1.31f)),x1=std::min(portWidth-1,int(x+rx*1.31f+1));
            int y0=std::max(0,int(y-ry*1.17f)),y1=std::min(portHeight-1,int(y+ry*1.17f+1));
            float volume=radius*(.287f-.18f*fluid)*loss*trail*(.7f+.34f*h.weight);
            if(j)volume*=.61f+.39f*bead;
            for(int row=y0;row<=y1;row++){
                float v=(row-y)/ry;
                for(int col=x0;col<=x1;col++){
                    float w=(col-x)/rx;
                    float turn=.097f*fluid*sinf(h.phase+age*9.13f);
                    float a=w+turn*v*(1.f+v);
                    // 避免小於網格的水珠在最外一格外插出另一個波峰。
                    // 四瓣擾動只改變接觸線形狀，離開接觸範圍即不再積水。
                    float r2=a*a+v*v;
                    if(r2>=1.81f)continue;
                    float profile=1.f-v*v-a*a*(1.f+.37f*fluid*v);
                    profile+=.207f*a*v*(a*a-v*v)*sinf(h.phase+age*3.19f)/std::max(1.f,r2);
                    if(profile<=0)continue;
                    float z=volume*profile*(1.f-.133f*v-.303f*profile);
                    auto& cell=height[row*portWidth+col];
                    cell=std::max(z,cell)+.16f*std::min(z,cell);
                }
            }
        }
    }
    for(int row=1;row<portHeight-1;row++){
        float lat=(row+.5f-.5f*float(portHeight))/float(portDensity);
        float dx=.5f*float(portDensity)/cosf(lat),dy=.5f*float(portDensity);
        for(int col=1;col<portWidth-1;col++){
            int i=row*portWidth+col;
            surface[i]={(height[i+1]-height[i-1])*dx,(height[i+portWidth]-height[i-portWidth])*dy,
                height[i]*portRadius(),smooth(0.f,.00081f,height[i])};
        }
    }
}
// 主水團有實際的迎水面與背面。沿中心膜法線分配拉伸後的水量，
// 兩側在孔的邊界合攏。摺疊的法線與液珠狀捲邊都進入動態加速結構。
static void filmSurfaces(WaterMesh& mesh,const Pool& pool,uint32_t base,int cols,int rows,int rate,bool thick){
    uint32_t stride=cols+1,count=stride*(rows+1);
    float source=7.2f/rate;
    surfaceNormals(mesh,base,cols,rows,source,true);
    if(thick)mesh.points.resize(base+2*count);
    for(uint32_t i=base;i<base+count;i++){
        auto& v=mesh.points[i];
        float stretch=v.normal.w;
        float thickness=v.skin.x*std::clamp(stretch*stretch,.137f,1.537f);
        v.skin.x=std::min(.037f,thickness);
        if(!thick)continue;
        auto& reverse=mesh.points[i+count];
        reverse=v;
        reverse.skin.w=-1.f;
        F offset=vec4(pos(v.normal)*(.5f*v.skin.x),0);
        if(v.a.y<1.71f&&v.skin.x>0.f){
            // 濕岩邊界可能比中心線陡峭。先驗證厚度兩側與快門兩端，
            // 貼到岩棚時先收束厚度，再讓相撞的水量流入撞擊區。
            auto gap=[&](F p){return p.y-pool.ground(p.x,p.z);};
            float lo=std::min({gap(v.a+offset),gap(v.a-offset),gap(v.b+offset),gap(v.b-offset)});
            float fade=smooth(0.f,.029f,lo);
            offset*=fade;
            v.skin.x*=fade;
            reverse.skin.x=v.skin.x;
            v.detail.z*=fade;
            reverse.detail.z=v.detail.z;
        }
        v.a+=offset;v.b+=offset;
        reverse.a-=offset;reverse.b-=offset;
    }
    if(thick){
        surfaceNormals(mesh,base,cols,rows,source,true);
        surfaceNormals(mesh,base+count,cols,rows,source,true);
    }
    for(uint32_t j=base+stride+1;j<base+count;j++){
        if((j-base)%stride==0)continue;
        auto prev=j-stride;
        float film=std::max({mesh.points[j].detail.z,mesh.points[j-1].detail.z,
                             mesh.points[prev].detail.z,mesh.points[prev-1].detail.z});
        if(film<.001f)continue;
        mesh.indices.insert(mesh.indices.end(),{prev-1,prev,j,prev-1,j,j-1});
        if(thick){
            uint32_t a=prev+count,b=j+count;
            mesh.indices.insert(mesh.indices.end(),{a-1,b,a,a-1,b-1,b});
        }
    }
}
// 一排頂點記錄同一時刻越過岩唇的水。固定發射時刻而非固定高度，
// 相鄰影格與不同分機會建立相同的水絲，表面細節隨落差自然拉長。
static void streams(WaterMesh& mesh,const Pool& pool,float t,float shutter){
    // 鏡頭穿過的區間加密，兩側仍沿用相同的節點。
    constexpr int count=478,first=170,lastDense=275,extra=(lastDense-first)*2;
    constexpr int width=count+extra,rate=240,rows=253;
    mesh.points.reserve((rows+1)*(width+1)*5);
    mesh.indices.reserve(rows*width*5*6);
    int last=int(floorf(t*rate));
    for(int k=0;k<3;k++){
        uint32_t base=uint32_t(mesh.points.size());
        for(int row=last+1;row>=last+1-rows;row--){
            float birth=float(row)/rate,age=t-birth;
            for(int i=0;i<=width;i++){
                float u=i<=first?float(i):i>=lastDense+extra?float(i-extra):first+(i-first)/3.f;
                float x=3.35f+u*(8.71f/count);
                auto jet=filament(k,x,birth);
                V a=jet.at(age-.5f*shutter),b=jet.at(age+.5f*shutter);
                float gate=smooth(3.34f,3.82f,x)*smooth(12.02f,11.49f,x);
                gate*=smooth(.0f,.048f,age)*smooth(-.091f,.041f,a.y);
                if(a.y<1.67f){
                    float gap=std::min(a.y-pool.ground(a.x,a.z),b.y-pool.ground(b.x,b.z));
                    gate*=smooth(.019f,.098f,gap);
                }
                auto pore=rupture(k,x,birth,age,jet);
                float fill=gate*jet.fill*(pore.film+.943f*pore.rim);
                float gauge=(.0033f+.0153f*jet.core+.0191f*pore.rim)*(1.f-.21f*k);
                float thickness=gauge*std::min(1.21f,fill);
                F detail={jet.wobble,jet.vein,fill,-1.f-k};
                F skin={thickness,pore.rim,jet.core,k<2?1.f:0.f};
                mesh.points.push_back({vec4(a,x),vec4(b,birth),detail,{0,1,0,1},skin});
            }
        }
        filmSurfaces(mesh,pool,base,width,rows,rate,k<2);
    }
}
static void spillApron(WaterMesh& mesh,const Pool& pool,float time,float shutter){
    constexpr int rate=174,cols=127,rows=137;
    int last=int(floorf(time*rate));
    uint32_t base=uint32_t(mesh.points.size());
    for(int j=0;j<=rows;j++){
        float birth=(last+1-j)/float(rate);
        float age=time-birth;
        for(int i=0;i<=cols;i++){
            float u=i/float(cols);
            float x=8.367f+1.14f*u;
            Wash a=wash(pool,x,birth,age);
            V p=a.p-a.v*(.5f*shutter),q=a.p+a.v*(.5f*shutter);
            float clearance=std::min(p.y-pool.ground(p.x,p.z),q.y-pool.ground(q.x,q.z));
            float gate=smooth(.0f,.069f,age)*smooth(.766f,.51f,age)*smooth(.0f,.074f,a.p.y);
            float density=a.mass*gate*smooth(.0f,.011f,clearance);
            if(density>.011f&&!mesh.air.empty()){
                mesh.aerate(a.p,.036f+.018f*a.air,2.43f*density*(.39f+a.air));
            }
            F detail={x,birth,density,6.f+age};
            mesh.points.push_back({vec4(p,u),vec4(q,age),detail,{0,1,0,1},{a.air,0,0,0}});
        }
    }
    surfaceNormals(mesh,base,cols,rows,(1.14f/cols)*(2.3f/rate));
    for(uint32_t j=base+cols+2;j<mesh.points.size();j++){
        if((j-base)%(cols+1)==0)continue;
        uint32_t a=j-cols-1;
        auto triangle=[&](uint32_t i,uint32_t j,uint32_t k){
            auto& v=mesh.points;
            if(std::max({v[i].detail.z,v[j].detail.z,v[k].detail.z})<.001f)return;
            V p=pos(v[i].a),q=pos(v[j].a),r=pos(v[k].a);
            // 兩股水分別越過凸岩時不能在空中拼出一張平面。
            if(std::max({simd::distance(p,q),simd::distance(q,r),simd::distance(p,r)})>.119f)return;
            mesh.indices.insert(mesh.indices.end(),{i,j,k});
        };
        triangle(a-1,a,j);triangle(a-1,j,j-1);
    }
}
// 飛沫在離開落點的前半秒仍挾帶大量氣泡。把相鄰水絲的含氣量疊進
// 同一個體積，交疊處形成較厚的白水，稀薄處仍可看見單層的折射薄膜。
void WaterMesh::aerate(V p,float radius,float mass){
    V q=(p-V{airOriginX(),0,airOriginZ()})/bubbleCell()-.5f;
    float r=radius/bubbleCell(),ir=1.f/(r*r);
    V lo=simd::max(simd::ceil(q-r),V{}),hi=simd::min(simd::floor(q+r),V{airX-1,airY-1,airZ-1});
    for(int z=int(lo.z);z<=int(hi.z);++z)for(int y=int(lo.y);y<=int(hi.y);++y){
        int base=(z*airY+y)*airX;
        float yz=(y-q.y)*(y-q.y)+(z-q.z)*(z-q.z);
        for(int x=int(lo.x);x<=int(hi.x);++x){
            float weight=std::max(.0f,1.f-ir*(yz+(q.x-x)*(q.x-x)));
            auto& v=air[base+x];
            v=uint8_t(std::min(255,int(v)+int(weight*weight*mass+.5f)));
        }
    }
}
// 近景把平均流量以下的水舌分開。水絲都沿著自己的發射座標運動，
// 迴捲的一面撞到右岸淺灘，向上偏轉。遠景只需要低頻扇面。
static float nearDetail(float time){
    return smooth(14.1f,15.81f,time)*smooth(19.63f,18.74f,time);
}
struct Ribbon {
    Ejecta line;
    float cohesion;
};
// 在發射面上選定破孔中心，水膜和孔緣一起沿相同的彈道運動。
// 回縮速率由表面張力和初始膜厚決定，每個中心有獨立的破裂時間。
// 只找鄰近九格，將半徑限制在一格內以保持邊界連續。
static float openFilm(const Eruption& e,float u,float v,float life,float pull,float core){
    if(life<.047f)return 1.f;
    constexpr float spacing=.133f;
    float x=e.seed+u*e.width*(2.f/spacing)+.16f*core;
    float y=e.seed*.371f+v*e.span*(2.96f/spacing)+.233f*core;
    int a=int(floorf(x)),b=int(floorf(y));
    float gap=1.f;
    for(int j=b-1;j<=b+1;j++)for(int i=a-1;i<=a+1;i++){
        float start=.047f+.17f*hash(i+97,j+31);
        if(life<=start)continue;
        float dx=x-i-.13f-.74f*hash(i+7,j);
        float dy=y-j-.12f-.76f*hash(i,j+23);
        float mass=(.438f+1.19f*hash(i-54,j-141))*(e.bore?1.63f:1.f);
        float rate=sqrtf(.144f/mass)*(.79f+.48f*pull);
        float radius=std::min(.88f,(life-start)*rate/spacing);
        gap=std::min(gap,sqrtf(dx*dx+dy*dy)-radius);
    }
    float rim=smooth(.177f,.019f,gap)*smooth(-.11f,-.036f,gap);
    return smooth(-.109f,.047f,gap)+rim*.71f;
}
static Ribbon ribbon(const Eruption& e,float u,float v,float age,float detail){
    auto a=strand(e,u,v);
    if(detail<=0.f)return {a,1.f};
    float roll=noise(e.seed+u*3.17f,v*.94f);
    float band=noise(e.seed+u*6.15f+.41f*roll,v*1.98f+.73f*u)-.5f;
    float ridge=noise(e.seed+u*9.71f+.18f*band,v*3.19f+u*.61f);
    float tip=smooth(.114f,.84f,v);
    float force=detail*(e.bore?1.f:.68f);
    float jet=smooth(.09f,.72f,.74f*band+.29f*ridge+.57f*roll-.174f);
    float burst=smooth(6.06f,8.32f,a.source.x);
    float slide=smooth(7.32f,7.81f,e.base.x)*smooth(8.54f,8.19f,e.base.x)*smooth(.34f,.04f,e.base.y);
    float rise=.587f+.298f*burst+.13f*band+.048f*ridge+jet*(.213f+.097f*burst);
    float curl=slide*force;
    float tongue=smooth(-.24f,.47f,roll+.61f*band-.36f);
    float top=std::min(1.34f,rise)+slide*(.481f+.52f*tongue);
    a.velocity.y*=mix(1.f,top,force*(.64f+.36f*tip));
    a.velocity+=e.across*(force*(.31f*band-.18f*jet-.045f));
    a.velocity.x+=curl*(.543f+.58f*tip+.33f*band);
    float holes=smooth(.19f,.73f,.84f*band+.71f*ridge+.26f*roll);
    float tear=smooth(.035f,.33f,age-a.delay);
    float whiskers=noise(e.seed+u*21.31f+.54f*roll,v*8.47f+.43f*ridge);
    float cohesion=1.f-force*tear*(1.f-holes)*(.61f+.34f*tip);
    float breakup=force*tear*tip;
    cohesion*=1.f-breakup*smooth(.61f,.14f,whiskers)*.92f;
    float site=smooth(6.47f,7.84f,e.base.x);
    // 右岸的高岩緣將落水分成兩束。較靠外的壓力波沿岩面轉向，
    // 先向外抬升再回落。岩下的碎水仍從窪地向左流。
    float ridgeHit=smooth(.22f,.63f,e.base.y)*smooth(8.24f,8.79f,e.base.x)*smooth(9.73f,9.22f,e.base.x);
    float surge=force*ridgeHit*(e.bore?1.f:.36f)*(.42f+.58f*tip);
    a.velocity.x+=surge*(1.48f+.67f*tongue);
    a.velocity.y*=1.f+surge*(.413f+.267f*tongue);
    float plunge=smooth(6.67f,7.73f,e.base.x)*smooth(9.04f,8.26f,e.base.x);
    a.velocity.z-=plunge*tip*force*(.34f+.47f*jet);
    // 衝量大時，較早離開岩緣的前鋒往上翻，後續水團順著它的根部往外散開。
    float shoulder=smooth(5.02f,5.77f,e.base.x)*smooth(7.91f,7.09f,e.base.x);
    float fan=e.bore?force*shoulder*smooth(.61f,1.16f,e.volume):0.f;
    // 開闊處的壓力波比岩下回流寬，中央一段先上拋，兩翼留在波谷裡。
    float arch=fan*(.49f+.54f*roll+.23f*ridge)*smooth(.61f,.09f,fabsf(u-.52f+.13f*band));
    a.velocity.y+=arch*(.71f+.813f*tip);
    a.velocity.z-=fan*(.163f+.436f*tip+.24f*band);
    cohesion+=(1.f-cohesion)*.56f*arch;
    float crown=e.bore?force*(.69f*plunge+.61f*ridgeHit)*smooth(.69f,1.08f,e.volume):0.f;
    float curlUp=crown*(.53f+.61f*roll+.16f*jet);
    a.velocity.z-=curlUp*(.61f-.57f*tip);
    a.velocity.x+=curlUp*(.319f+.73f*tip);
    a.velocity.y+=curlUp*(.62f*tip+.11f*band);
    cohesion+=(1.f-cohesion)*.47f*sat(crown);
    float stretch=force*(.16f+.811f*tip)*(.29f+.71f*site)*smooth(.041f,.331f,age-a.delay);
    cohesion*=mix(1.f,openFilm(e,u,v,age-a.delay,tip+.28f*band,whiskers),stretch);
    // 發射後速度只受重力及阻力影響。衝量必須保持與本次取樣時刻無關。
    a.velocity+=force*tip*(whiskers-.5f)*(e.across*.231f+up*.34f);
    return {a,cohesion};
}
// 水膜破開後，邊緣收縮成一串液珠。用脈衝和發射位置決定亂數序列，
// 不修改池面求解器的步進狀態，分機各自跳到同一格時會得到同一組粒子。
std::vector<Particle> Hydrology::rimDrops(float time)const{
    std::vector<Particle> beads;
    float detail=nearDetail(time);
    if(detail<=0.f)return beads;
    auto& pool=zone[1];
    // 按固定的發射批次飛離收縮孔緣，在脫落當下繼承水柱速度。
    // 每個樣本的初速和直徑只依賴該次發射，重建單格不必回放前一格。
    int last=int(floorf(time*120.f));
    for(int j=last-126;j<=last-53;j++){
        Random generator(uint32_t(j)*23627u);
        for(int i=0;i<124;i++){
            float x=4.28f+(i+generator())*(6.38f/124.f);
            float birth=(j+generator())/120.f;
            int k=generator.pick(3);
            float release=generator(.471f,.928f);
            V kick={generator(-.47f,.47f),generator(-.37f,.36f),generator(-.81f,.44f)};
            float diameter=generator(.19f,.94f),life=time-birth-release;
            if(life<=0)continue;
            Filament flow=filament(k,x,birth);
            auto edge=rupture(k,x,birth,release,flow);
            if(edge.rim<.09f||flow.fill<.063f)continue;
            V p=flow.at(time-birth)+kick*life;
            if(p.y<=std::max(.0f,pool.ground(p.x,p.z))+.008f)continue;
            V speed=flow.velocity-up*(9.80665f*(time-birth))+kick;
            float mass=detail*diameter*sqrtf(edge.rim*sat(flow.fill))*smooth(.0f,.027f,life);
            if(mass>.051f)beads.push_back({p,speed,mass,RimDrop});
        }
    }
    for(const auto& e:impacts){
        float age=time-e.start;
        if(age<.037f||age>1.67f)continue;
        Random local(uint32_t(e.seed*71091.f)^uint32_t(e.start*120.f));
        int n=e.bore?106:38;
        for(int i=0;i<n;i++){
            float u=(i+local())/n;
            float edge=local();
            float v=1.f-.76f*edge*local();
            float fan=local(-.36f,.44f),lift=local(-.12f,.79f);
            float direction=local.angle();
            V offset=compass(direction)*local(.06f,.89f);
            float size=local(.163f,.761f);
            float birth=local(.038f,.163f);
            float launch=strand(e,u,v).delay+birth;
            auto sample=ribbon(e,u,v,launch,detail);
            auto a=sample.line;
            float life=age-a.delay;
            if(life<birth||pool.ground(a.source.x,a.source.z)>a.source.y+.012f)continue;
            a.source.y+=.008f;
            a.velocity+=offset*(.64f+.54f*(1.f-sample.cohesion))+up*lift+e.across*fan;
            if(edge<.067f&&e.bore&&e.base.x>7.63f&&e.base.x<9.14f){
                V ray=unit(V{-.92f+1.14f*u,-.139f+lift,-1.94f});
                float impulse=2.29f+3.94f*size;
                a.velocity+=ray*impulse;
                size=.49f+.61f*size;
            }
            V p=a.at(age);
            float visibility=a.visibility(pool,p,life);
            float mass=detail*visibility*size*(.71f+.32f*v)*smooth(0.f,.049f,life-birth)*smooth(1.312f,.78f,life);
            if(mass<.051f)continue;
            beads.push_back({p,a.velocityAt(age),mass,RimDrop});
        }
    }
    return beads;
}
void WaterMesh::form(const Pool& pool,const std::vector<Eruption>& impacts,float time,float shutter){
    points.clear();indices.clear();
    const bool bubbleTime=time>12.f&&time<20.63f;
    if(bubbleTime)air.assign(airX*airY*airZ,0);else air.clear();
    if(time>5.02f&&time<20.98f){
        streams(*this,pool,time,shutter);
        spillApron(*this,pool,time,shutter);
    }
    float detail=nearDetail(time);
    constexpr int cols=126,rows=63;
    for(const auto& e:impacts){
        float age=time-e.start;
        if(age<-.5f*shutter||age>1.68f)continue;
        if(age>e.span+1.57f*e.lift/9.80665f+.24f)continue;
        uint32_t base=uint32_t(points.size());
        for(int j=0;j<=rows;j++)for(int i=0;i<=cols;i++){
            float u=float(i)/cols,v=float(j)/rows;
            auto [a,cohesive]=ribbon(e,u,v,age,detail);
            float bank=std::max(0.f,pool.ground(a.source.x,a.source.z));
            float obstacle=std::max(.0f,bank-a.source.y);
            a.source.y+=.008f;
            float life=age-a.delay;
            V p=a.at(age-.5f*shutter),q=a.at(age+.5f*shutter);
            float inAir=std::max(life,.0f);
            float cap=smooth(.0f,.032f,life)*smooth(1.53f,.51f,life);
            float h=std::min(u,1-u);
            float fade=cap*smooth(.0f,.22f,h)*smooth(.0f,.11f,v)*smooth(1.03f,.91f,v);
            float density=e.volume*fade*smooth(.018f,.0f,obstacle)*cohesive;
            if(density>0.f)density*=a.visibility(pool,p,life);
            if(bubbleTime&&density>.004f&&p.y>0.f&&p.y<2.21f){
                float froth=smooth(.95f,.084f,inAir);
                float cells=noise(e.seed+u*5.7f,v*5.2f+u*2.44f);
                float veil=.16f+.91f*cells;
                float radius=.018f+.021f*veil+.022f*froth;
                float airLoss=smooth(.193f,.864f,p.y)*smooth(6.91f,7.88f,p.x);
                airLoss*=.18f+.57f*smooth(.121f,.357f,life)+.05f*v;
                float strength=density*veil*(1.f-.492f*airLoss)*(.31f+.69f*froth)*smooth(2.14f,.44f,p.y)*(e.bore?1.43f:1.14f);
                V center=(p+q)*.5f;
                aerate(center,radius,9.28f*strength);
                // 水膜被拉斷後夾帶的空氣沿速度方向散開，保留稀薄的邊緣。
                if(detail>0.f&&density>.054f&&p.y>.18f&&i%4==0&&j%3==0){
                    float suspension=smooth(.036f,.21f,inAir)*smooth(.86f,.43f,inAir);
                    float mist=suspension*detail*std::min(1.f,density)*smooth(.211f,.59f,cells);
                    if(mist>.01f){
                        float dist=.004f+.016f*cells;
                        aerate(center+a.velocityAt(age)*dist,.018f+.034f*veil,3.57f*mist*(1.f-.53f*airLoss));
                    }
                }
            }
            T st={e.seed*.69f+u*e.width*3.31f+.26f*v,e.seed*.19f-v*e.span*4.74f+.38f*u};
            uint32_t k=uint32_t(points.size());
            points.push_back({vec4(p,u),vec4(q,v),{st.x,st.y,density,e.bore?inAir+3.f:inAir}});
            if(i==0||j==0)continue;
            uint32_t prev=k-cols-1;
            if(std::max({p.y,points[k-1].a.y,points[prev].a.y,points[prev-1].a.y})<-.08f)continue;
            if(life<-.132f)continue;
            if(std::max({density,points[k-1].detail.z,points[prev].detail.z,points[prev-1].detail.z})<.001f)continue;
            indices.insert(indices.end(),{prev-1,prev,k,prev-1,k,k-1});
        }
        surfaceNormals(*this,base,cols,rows,(2.f*e.width/cols)*(e.speed*e.span/rows));
    }
    // 非瀑布段也綁定有效但不可見的幾何，Metal 不會讀到空的加速結構。
    if(indices.empty()){
        points.clear();
        for(V p:{V{0,-20,0},V{.1f,-20,0},V{0,-20,.1f}})points.push_back({vec4(p,0),vec4(p,0),{}});
        indices={0,1,2};
    }
}
} // namespace grotto
