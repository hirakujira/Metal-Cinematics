#include "hydrology.hpp"
namespace grotto {
namespace {
constexpr int N=gridSize;
constexpr float gravity=9.80665f;
}
void Pool::setup(const World& w,int index){
    zone=index;
    // 視野跨越兩個數量級。各水域固定在世界座標，格距和時間步長分開選擇。
    const float config[][7]={
        {-1.96f,-.7f,4.16f,2,-1,9,.46f},
        {-.6f,24.65f,16.64f,2,5,21,2.32f},
        {lakeFieldX(),lakeFieldZ(),lakeFieldSize(),1,13,41,6.37f}
    };
    auto c=config[index];
    x0=c[0];z0=c[1];size=c[2];steps=int(c[3]);dt=1.f/(60*steps);
    at=int(c[4])*60*steps;until=int(c[5])*60*steps;dx=size/N;
    terrain.assign(N*N,-30);
    bed=terrain;
    std::vector<float> soffit(N*N,100.f);
    apron.clear();
    auto point=[&](size_t i){return pos(w.vertices[w.indices[i]].p);};
    // 下落的水滴先碰到突出的岩棚。水面下的波則可以繞進懸岩下方，
    // 需要分開記錄池底和水上第一道遮擋，避免把整座岩棚投影成乾岸。
    float high=zone==1?1.55f:(zone==0?.009f:.21f);
    for(size_t k=0;k<w.indices.size();k+=3){
        int kind=int(w.vertices[w.indices[k]].p.w);
        if(zone==2&&(kind==Runoff||kind==Overfall))continue;
        if(zone==1&&int(w.vertices[w.indices[k]].p.w)==Overhang)continue;
        V a=point(k),b=point(k+1),d=point(k+2);
        V lo=simd::min(a,simd::min(b,d)),hi=simd::max(a,simd::max(b,d));
        if(lo.y>high||hi.y<-4.2f||hi.x<x0||hi.z<z0||lo.x>x0+size||lo.z>z0+size)continue;
        b-=a;d-=a;
        float det=b.x*d.z-b.z*d.x;if(fabsf(det)<1.e-13f)continue;
        int xl=std::max(0,int((lo.x-x0)/dx)-1),xr=std::min(N-1,int((hi.x-x0)/dx)+1);
        int yl=std::max(0,int((lo.z-z0)/dx)-1),yr=std::min(N-1,int((hi.z-z0)/dx)+1);
        for(int y=yl;y<=yr;y++)for(int x=xl;x<=xr;x++){
            float px=x0+dx*(x+.5f)-a.x,pz=z0+dx*(y+.5f)-a.z;
            float u=(px*d.z-pz*d.x)/det,v=(pz*b.x-px*b.z)/det;
            if(u>=0&&v>=0&&u+v<=1.f){
                float h=a.y+u*b.y+v*d.y;
                if(h>=high)continue;
                int i=y*N+x;
                terrain[i]=std::max(terrain[i],h);
                if(h<=.021f)bed[i]=std::max(bed[i],h);
                else soffit[i]=std::min(soffit[i],h);
            }
        }
    }
    for(int k=0;k<N*N;k++){
        if(zone!=1||soffit[k]<.231f||bed[k]>-.37f)bed[k]=terrain[k];
    }
    drag.resize(N*N);edge.resize(N*N);dx2.resize(N*N);dz2.resize(N*N);
    previous.resize(N*N);water.resize(N*N);foam.resize(N*N);image.resize(N*N);
    if(zone==1){
        current.resize(N*N);transported.resize(N*N);
        drift.resize(N*N);nextDrift.resize(N*N);
    }
    std::vector<float> speed(N*N);
    for(int y=0;y<N;y++)for(int x=0;x<N;x++){
        int i=y*N+x;
        float border=1-smooth(0,18,float(std::min({x,N-1-x,y,N-1-y})));
        float h=std::max(-bed[i],0.f);
        float limit=c[6]*c[6];
        float velocity=std::min(gravity*h,limit);
        speed[i]=std::min(.445f,velocity*dt*dt/(dx*dx));
        drag[i]=expf(-dt*(index==0?1.35f:index==1?.98f:.71f))*(1-.19f*border);
        edge[i]=std::min(12.f,std::max(0.f,h/dx));
    }
    for(int i=0;i<N*N;i++){
        dx2[i]=std::min(speed[i],speed[std::min(i+1,N*N-1)]);
        dz2[i]=std::min(speed[i],speed[std::min(i+N,N*N-1)]);
    }
    // 兩次距離變換取得岸線帶，給泡沫與彎月面使用。
    for(int i=N+1;i<N*N;i++)edge[i]=std::min(edge[i],1+std::min(edge[i-1],edge[i-N]));
    for(int i=N*N-N-2;i>=0;i--)edge[i]=std::min(edge[i],1+std::min(edge[i+1],edge[i+N]));
    for(auto& dist:edge)dist=expf(-dist*1.04f);
    // 將岸上幾格沿法線做零梯度外插。波動和碰撞仍使用原來的
    // 乾溼遮罩，避免斜視水面時看見格距大小的直立水牆。
    std::vector<int> rings(N*N);
    for(int i=0;i<N*N;i++)rings[i]=bed[i]<0?0:99;
    for(int r=1;r<=6;r++){
        for(int z=1;z<N-1;z++)for(int k=z*N+1;k<(z+1)*N-1;k++){
            if(rings[k]<99)continue;
            Extension ex{k,{},0};
            for(int j:{k-1,k+1,k-N,k+N})if(rings[j]==r-1)ex.source[ex.n++]=j;
            if(ex.n){rings[k]=r;apron.push_back(ex);}
        }
    }
    pack();
}
void Pool::waveStep(){
    // 線性淺水波方程，界面採較淺一側的水深。遇到乾岸時通量歸零，擾動會反射。
    float * __restrict old=previous.data();
    const float * __restrict now=water.data(),* __restrict x=dx2.data(),* __restrict z=dz2.data();
    const float * __restrict damp=drag.data();
    float * __restrict f=foam.data();
    float decay=zone==1?.9934f:.984f;
    for(int j=1;j<N-1;j++)for(int i=j*N+1;i<(j+1)*N-1;i++){
        float h=now[i],v=h-old[i];
        float force=x[i]*(now[i+1]-h)+x[i-1]*(now[i-1]-h)+z[i]*(now[i+N]-h)+z[i-N]*(now[i-N]-h);
        old[i]=h+damp[i]*v+force;
        f[i]*=decay;
    }
    previous.swap(water);
    if(zone==1&&at%2==0)advect();
}
// 把表面速度與泡沫壽命分開處理。由水面壓力梯度和衝擊區的外流求得速度，
// 逆向追跡到上一個時間步，用雙線性內插搬運泡沫並阻止它穿過乾岸。
void Pool::advect(){
    const float step=2.f*dt,ratio=step/dx;
    auto texel=[&](const auto& data,float a,float b){
        int x=int(a),y=int(b),i=y*N+x;
        return mix(mix(data[i],data[i+1],a-x),mix(data[i+N],data[i+N+1],a-x),b-y);
    };
    float t=at*dt;
    // 岩唇的位置和流量在一列的所有格子都相同。
    std::array<T,N> lip;
    for(int i=27;i<N-27;i++){
        float x=x0+(i+.5f)*dx;
        lip[i]={sillZ(x)+spillSpeed(x,t-.95f),.43f+.74f*discharge(x,t-.95f)};
    }
    for(int j=28;j<N-28;j++)for(int i=27;i<N-27;i++){
        int k=j*N+i;
        if(bed[k]>=0){transported[k]=0;nextDrift[k]=F{};continue;}
        float x=x0+(i+.5f)*dx,z=z0+(j+.5f)*dx;
        float h=water[k];
        T slope={water[k+1]-water[k-1],water[k+N]-water[k-N]};
        if(terrain[k-1]>=0||terrain[k+1]>=0)slope.x=0;
        if(terrain[k-N]>=0||terrain[k+N]>=0)slope.y=0;
        float s=z-lip[i].x;
        float flow=lip[i].y*expf(-.29f*s*s);
        float churn=flow*std::min(1.f,fabsf((h-previous[k])/dt));
        T spray={.38f*flow*sinf(4.81f*z+2.17f*x+t),flow*tanhf(s*3.7f)};
        T v=mix(current[k],spray*1.63f,.064f)-slope*(.31f*gravity*ratio);
        if(bed[k+(v.x<0?-1:1)]>=0)v.x=0;
        if(bed[k+(v.y<0?-N:N)]>=0)v.y=0;
        current[k]=simd::clamp(v,T{-2.28f,-2.28f},T{2.28f,2.28f});
        T q=T{float(i),float(j)}-current[k]*ratio;
        transported[k]=std::min(1.f,texel(foam,q.x,q.y)+.047f*churn*churn);
        // 記錄相對位移，兩組水紋每半秒交替由未變形的狀態重新開始。
        // 混合權重降到零時才歸零，避免快速剪切把泡沫拉成貫穿水池的直線。
        T shift=current[k]*step;
        F m=texel(drift,q.x,q.y)-F{shift.x,shift.y,shift.x,shift.y};
        if(at%120==0)m.x=m.y=0;
        if(at%120==60)m.z=m.w=0;
        nextDrift[k]=m;
    }
    drift.swap(nextDrift);
    for(int j=28;j<N-28;j++){
        auto k=j*N+27;
        std::copy_n(transported.data()+k,N-54,foam.data()+k);
    }
}
float Pool::ground(float x,float z)const{
    float u=std::clamp((x-x0)/dx-.5f,0.f,N-1.001f),v=std::clamp((z-z0)/dx-.5f,0.f,N-1.001f);
    int k=int(v)*N+int(u);
    auto atX=[&](int i){return mix(terrain[i],terrain[i+1],u-int(u));};
    return mix(atX(k),atX(k+N),v-int(v));
}
void Pool::disturb(float x,float z,float power,float radius,float bubbles){
    float a=(x-x0)/dx-.5f,b=(z-z0)/dx-.5f,r=std::max(.93f,radius/dx);
    int len=1+int(r*2.65f);
    int left=std::max(1,int(a)-len),right=std::min(N-2,int(a)+len);
    int top=std::max(1,int(b)-len),bottom=std::min(N-2,int(b)+len);
    // 只在水面上做體積守恆。岸邊截掉半圈波峰時，仍須補回中心的排水量。
    float area=0,volume=0;
    auto footprint=[&](auto visit){
        for(int j=top;j<=bottom;j++)for(int i=left;i<=right;i++){
            int k=j*N+i;if(bed[k]>=0)continue;
            float d=((i-a)*(i-a)+(j-b)*(j-b))/(r*r);
            if(d<=6.7f)visit(k,d,expf(-d));
        }
    };
    footprint([&](int,float d,float m){area+=m;volume+=m*d;});
    if(area<.0001f)return;
    float bias=volume/area;
    footprint([&](int k,float d,float m){
        previous[k]+=power*(bias-d)*m;
        foam[k]=std::min(1.f,foam[k]+bubbles*m);
    });
}
void Pool::pack(){
    float cap=zone==0?.013f:(zone==1?.24f:.18f);
    for(int i=0;i<N*N;i++){
        float h=water[i];
        float level=h/sqrtf(1.f+h*h/(cap*cap));
        image[i]={level,(water[i]-previous[i])/dt,foam[i],edge[i]};
    }
    for(auto& ex:apron){
        F sum={};
        for(int i=0;i<ex.n;i++)sum+=image[ex.source[i]];
        image[ex.cell].x=sum.x/ex.n;image[ex.cell].y=sum.y/ex.n;
    }
}
Hydrology::Hydrology(const World& w):islandImpacts(w.islandImpacts),westImpacts(w.westImpacts){
    for(int i=0;i<3;i++)zone[i].setup(w,i);
    // 島岸每格有 22 公分，從水道末端往湖心找相鄰的濕格，避免把水量放進岩石。
    auto& lake=zone[2];
    for(auto& hit:islandImpacts){
        for(int j=0;j<13&&lake.ground(hit.x,hit.z)>-.074f;j++)hit.z-=lake.dx*.5f;
    }
    for(auto& hit:westImpacts){
        for(int j=0;j<13&&lake.ground(hit.x,hit.z)>-.074f;j++)hit.x+=lake.dx*.5f;
    }
    spray.resize(foamX*foamY*foamZ);
    cells.resize(1+binX*binY*binZ);
    parcels.reserve(68000);
    seams={
        {{7.037f,1.953f,29.406f},16.988f,.682f,.00684f},
        {{7.479f,1.988f,29.720f},17.038f,.369f,.00567f},
        {{7.120f,2.049f,29.777f},16.968f,.572f,.00593f},
        {{6.289f,2.185f,29.585f},16.875f,.511f,.00314f},
        {{6.311f,2.707f,30.353f},16.795f,.439f,.00386f},
        {{7.047f,1.970f,29.352f},17.014f,.237f,.00263f},
        {{7.073f,1.992f,29.528f},17.019f,.598f,.00267f},
        {{5.822f,2.121f,30.443f},16.916f,.188f,.00498f},
        {{6.637f,2.026f,29.531f},16.736f,.319f,.00372f},
        {{6.856f,1.992f,29.327f},16.881f,.324f,.00501f},
        {{6.888f,2.005f,29.291f},16.874f,.463f,.00331f},
        {{6.825f,2.005f,29.658f},17.124f,.446f,.00427f},
        {{5.31f,1.06f,31.362f},17.305f,.174f,.00711f},
        {{5.426f,1.11f,31.385f},17.237f,.311f,.00484f},
        {{5.53f,1.24f,31.386f},17.336f,.237f,.00429f},
        {{5.74f,1.29f,31.252f},17.284f,.142f,.00821f},
        {{5.84f,1.41f,31.266f},17.217f,.207f,.00326f},
        {{6.09f,1.73f,31.334f},17.081f,.207f,.00515f},
        {{6.29f,1.84f,31.336f},17.067f,.315f,.00634f},
        {{6.44f,2.01f,31.409f},17.226f,.138f,.00784f}
    };
    // 由實際岩簷找下緣，跟隨幾何細分與岩石外形的變化。
    auto low=seams;
    for(auto& source:low)source.tip.y=100.f;
    for(auto& vert:w.vertices){
        if(int(vert.p.w)!=Overhang||vert.p.z<31.1f||vert.p.z>31.55f)continue;
        V p=pos(vert.p);
        for(size_t i=12;i<seams.size();++i){
            V delta=p-seams[i].tip;
            if(simd::length_squared(T{delta.x,delta.z})>.0041f||fabsf(delta.y)>.26f)continue;
            if(p.y<low[i].tip.y)low[i].tip=p;
        }
    }
    for(size_t i=12;i<seams.size();++i){
        if(low[i].tip.y<99.f)seams[i].tip=low[i].tip+up*.002f;
    }
}

// 離開岩緣後的水束由重力加速。觸岩時把部分動能分給回濺的水滴，
// 落水後的動量則送入湖面求解器。隨機序列只依固定物理步進推進。
void Hydrology::splash(Pool& pool,float t){
    float dt=pool.dt;
    // 在同一個半開時間區間判定離岩時刻，避免浮點捨入讓水珠重複生成。
    double start=double(pool.at)/(pool.steps*kFrameRate),end=double(pool.at+1)/(pool.steps*kFrameRate);
    for(auto& source:seams){
        for(int j=0;j<3;j++){
            double first=source.reference+.009*j+.0048*j*j;
            double birth=first+floor((end-first)/source.period)*source.period;
            if(birth<=start)continue;
            float delta=float(start-birth);
            float r=source.radius*(j==0?1.f:j==1?.394f:.242f);
            if(r<.0014f)continue;
            V p=source.tip-up*(.5f*gravity*delta*delta);
            V v={.019f*j,-gravity*delta,-.017f*j};
            parcels.push_back({p,v,(r-.00135f)/.01037f,Drip});
        }
    }
    // 快水束邊緣被空氣剝離的碎水保留垂向加速，較小的水平初速
    // 令這層獨立水珠位於水簾前方，不會跟著整片水膜拉成平行條紋。
    for(int j=0;j<89;j++){
        float x=3.66f+(j+spritz())*(8.06f/89.f);
        float flux=discharge(x,t);
        if(spritz()>.22f+.62f*flux)continue;
        V p={x,sillHeight(x),sillZ(x)};
        V v={spritz(-.39f,.37f),-.4f,spritz(-.59f,.623f)};
        float m=spritz(.09f,.557f);
        parcels.push_back({p,v,m,Atomized});
    }
    for(int j=0;j<196;j++){
        float x=3.42f+(j+current())*(8.64f/196.f);
        float flow=discharge(x,t);
        V p={x,sillHeight(x),sillZ(x)};
        V v={current(-.11f,.11f),-.4f,spillSpeed(x,t)+current(-.13f,.13f)};
        if(flow>.045f)parcels.push_back({p,v,flow,0});
    }
    size_t n=parcels.size(),out=0;
    for(size_t k=0;k<n;k++){
        auto a=parcels[k];V p=a.position,v=a.velocity;
        p+=v*dt-up*(.5f*gravity*dt*dt);v.y-=dt*gravity;
        if(a.bounces&&a.bounces<Drip)v*=expf(-dt*1.32f);
        float rock=p.y<=1.62f?pool.ground(p.x,p.z):-30.f;
        if(rock>0&&p.y<=rock&&v.y>=0)continue;
        if(p.y<=std::max(0.f,rock)&&v.y<0){
            bool landed=rock<=0;
            float e=a.mass*sat(-v.y*.11f);
            if(a.bounces==0)burst(pool,{p.x,std::max(.0f,rock),p.z},v,a.mass,t,!landed);
            // 斜撞硬岩後，極少數水珠能帶走大部分入射速度，越過回流區。
            if(!landed&&a.bounces==0&&rock>.127f&&jet()<.019f*a.mass){
                float outward=p.x>7.45f?-1.f:1.f;
                V kick=unit(V{outward*jet(.09f,.41f),jet(.53f,.95f),-1.f})*simd::length(v)*jet(.83f,.988f);
                V source={p.x,rock+.016f,p.z};
                parcels.push_back({source,kick,jet(.236f,.78f),1});
            }
            if(landed){
                if(a.bounces==Drip)pool.disturb(p.x,p.z,.0071f*a.mass,.06f,.11f*e);
                pool.disturb(p.x,p.z,e*.00034f,.073f,.031f*e);
                if(!a.bounces&&current()<.05f)pool.disturb(p.x,p.z,e*current(-.021f,.021f),.21f,.34f*e);
                // 整股水束形成的壓力脈衝會越過泡沫帶，單顆水珠只激起短波。
                if(!a.bounces&&current()<.0021f)pool.disturb(p.x,p.z,e*current(-.049f,.044f),.37f,.45f*e);
            }
            if(a.bounces>=(landed?1:2)||e<.004f||(landed&&current()>.54f))continue;
            V n=up;
            if(!landed){
                float dx=pool.dx;
                n=unit(V{pool.ground(p.x-dx,p.z)-pool.ground(p.x+dx,p.z),2*dx,
                        pool.ground(p.x,p.z-dx)-pool.ground(p.x,p.z+dx)});
            }
            float speed=simd::length(v);
            V bounce=v-n*(1.64f*std::min(0.f,simd::dot(v,n)));
            float kick=current(.12f,.62f)*speed;
            v=bounce*.18f+compass(current.angle())*current(.46f,.95f)*kick;
            v.y=std::min(speed*.68f,current(.26f,.99f)*kick+(landed?.06f:1.32f));
            p.y=std::max(0.f,rock)+.012f;
            a.mass*=landed?.56f:.79f;a.bounces++;
        }
        if(p.y>=-.09f&&p.y<6.3f)parcels[out++]={p,v,a.mass,a.bounces};
    }
    if(parcels.size()>n){
        for(size_t k=n;k<parcels.size();++k)parcels[out++]=parcels[k];
    }
    parcels.resize(out);droplets(t);
}
void Hydrology::waterfall(Pool& pool,float t){
    for(auto p:islandImpacts){
        float jet=.73f+.21f*sinf(4.57f*p.x-7.52f*t)+.16f*sinf(8.2f*p.x+4.73f*t);
        float q=jet*std::min(1.f,p.y);
        pool.disturb(p.x,p.z,lakeCurrent(-.0027f,.0029f)*q,.16f+.08f*q,.043f*q);
    }
    for(auto p:westImpacts){
        float q=(.83f+.27f*sinf(2.31f*p.z+6.47f*t)+.18f*sinf(4.31f*p.z-7.37f*t))*std::min(1.73f,p.y);
        pool.disturb(p.x,p.z,lakeCurrent(-.0057f,.0074f)*q,.24f+.14f*q,.126f*q);
    }
    // 遠岸的落水點和水簾共用岩唇的位置、落差及水速。
    for(int i=0;i<streamCount;i++){
        if(feedsBasin(i))continue;
        float w=distWidth(i);
        int n=1+int(w*2.72f);
        for(int j=0;j<n;j++){
            float u=distLip(i)+w*.89f*(2.f*(j+lakeCurrent())/n-1.f);
            float age=flightTime(i,u);
            float m=distalFlux(u,t-age,w)*(.93f+.156f*sinf(i*6.1f+(t-age)*9.2f));
            float offset=impactOffset(i,u,t)+age*lakeCurrent(-.173f,.224f);
            float x=shoreX()+alongX()*u+alongZ()*offset;
            float z=shoreZ()+alongZ()*u-alongX()*offset;
            float volume=.43f+std::min(1.f,1.26f*w);
            pool.disturb(x,z,lakeCurrent(-.014f,.015f)*m,.33f+.132f*w,.146f*volume*m);
        }
    }
}
void Hydrology::foamGrid(){
    std::fill(spray.begin(),spray.end(),T{});
    for(auto p:parcels){
        if(p.position.y>2.51f)continue;
        V q=(p.position-V{sprayOriginX(),0,sprayOriginZ()})/mistWidth()-.5f;
        int x=int(floorf(q.x)),y=int(floorf(q.y)),z=int(floorf(q.z));
        if(x<0||x>=foamX-1||y<0||y>=foamY-1||z<0||z>=foamZ-1)continue;
        V f=q-simd::floor(q);
        T a=p.bounces?T{0,p.mass}:T{p.mass,0};
        for(int j=0;j<=1;j++)for(int k=0;k<=1;k++){
            int first=((z+j)*foamY+y+k)*foamX+x;
            T value=a*(j?f.z:1.f-f.z)*(k?f.y:1.f-f.y);
            spray[first]+=value*(1.f-f.x);spray[first+1]+=value*f.x;
        }
    }
}
// 以快門兩端的包圍盒登錄所有碰到的格子。先算前綴和，再填連續的球體資料。
void Hydrology::indexDrops(){
    float time=zone[1].at*zone[1].dt;
    auto beads=rimDrops(time);
    std::fill(cells.begin(),cells.end(),0);
    auto visit=[&](auto place){
        auto registerDrop=[&](Particle a){
            float r=a.bounces?.00135f+.01037f*a.mass:.00093f+.0041f*a.mass;
            if(a.bounces==RimDrop)r=.0086f*a.mass;
            V h=simd::abs(a.velocity)*(.25f/kFrameRate)+r+.00015f;
            V p=a.position-V{sprayOriginX(),0,sprayOriginZ()};
            V lo=simd::max(simd::floor((p-h)/cellWidth()),V{});
            V hi=simd::min(simd::floor((p+h)/cellWidth()),V{binX-1,binY-1,binZ-1});
            float flag=a.bounces?a.mass:-a.mass;
            if(a.bounces==Drip)flag=3.f;
            if(a.bounces==RimDrop)flag=4.f+a.mass;
            if(a.bounces==Atomized)flag=-2.f-a.mass;
            Drop drop{vec4(a.position,r),vec4(a.velocity,flag)};
            for(int z=int(lo.z);z<=hi.z;z++)for(int y=int(lo.y);y<=hi.y;y++)for(int x=int(lo.x);x<=hi.x;x++)
                place((z*binY+y)*binX+x,drop);
        };
        for(auto a:parcels)registerDrop(a);
        for(auto a:beads)registerDrop(a);
        // 滲水先在岩縫積成懸滴，接著細頸斷開。留在岩面上的水不送入自由落體求解。
        for(auto& source:seams){
            float moment=(time-source.reference)/source.period;
            float cycle=moment-floorf(moment);
            float r=source.radius*cbrtf(cycle);
            if(r<.0014f)continue;
            float length=r*(.51f+1.74f*cycle);
            for(int i=0;i<6;i++){
                float s=i*.2f;
                float size=std::max(.00143f,r*(i==5?1.f:.56f+.23f*cosf(s*6.28f)));
                registerDrop({source.tip-up*length*s,{},(size-.00135f)/.01037f,Drip});
            }
        }
    };
    visit([&](int i,Drop){++cells[i];});
    for(size_t i=1;i<cells.size();i++)cells[i]+=cells[i-1];
    drops.resize(cells.back());
    visit([&](int i,Drop d){drops[--cells[i]]=d;});
}
unsigned Hydrology::advance(int frame){
    unsigned changed=first?7u:0u;first=false;
    for(auto& pool:zone){
        int goal=frame*pool.steps;
        if(goal>pool.until||goal<=pool.at)continue;
        while(pool.at<goal){
            float t=pool.at*pool.dt;
            if(pool.zone==0){
                if(pool.at==52)pool.disturb(-.067f,0,.00107f,.016f,.004f);
                if(pool.at==77)pool.disturb(-.067f,0,.00061f,.014f,.002f);
                if(pool.at==295)pool.disturb(.33f,.613f,.00141f,.013f,.004f);
                for(int i=0;i<roofDropCount;i++){
                    auto e=roofDrop(i);
                    if(pool.at==e.tick)pool.disturb(e.x,e.z,.83f*e.r,.013f,.001f);
                    if(pool.at==e.tick+5)pool.disturb(e.x,e.z,.41f*e.r,.011f,.001f);
                }
                if(pool.at>884&&pool.at%13==7)pool.disturb(rain(-.81f,.22f),rain(2.39f,3.16f),.0011f,.016f,.005f);
            }else if(pool.zone==1)splash(pool,t);
            else waterfall(pool,t);
            pool.waveStep();
            ++pool.at;
        }
        pool.pack();changed|=1u<<pool.zone;
        if(pool.zone==1){foamGrid();indexDrops();}
    }
    return changed;
}
} // namespace grotto
