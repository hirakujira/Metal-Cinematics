#include "world.hpp"
namespace grotto {
#include "fracture.hpp"
namespace {
using D=simd::double3;
using Polygon=std::vector<D>;
struct HalfSpace {D n;double w;};
struct Panel {D normal;int face;Polygon points;};

HalfSpace planeOf(F f){return {{f.x,f.y,f.z},f.w};}
// 裁掉外凸的缺角時，保留每個裁面外的部分，再以剩下的部分裁下一刀。
// 一條裂隙可以碰到另一條裂隙，兩個負體積之間不應該有看不見的內壁。
Polygon clip(const Polygon& in,HalfSpace h,double sign=1.){
    Polygon out;
    if(in.empty())return out;
    D a=in.back();
    double da=(simd::dot(h.n,a)-h.w)*sign;
    for(D b:in){
        double db=(simd::dot(h.n,b)-h.w)*sign;
        if((db<=0)!=(da<=0))out.push_back(a+(b-a)*(da/(da-db)));
        if(db<=0)out.push_back(b);
        a=b;da=db;
    }
    return out;
}
void fracturedHull(World& scene,const Crystal& g,int id,int start,int count){
    std::vector<Panel> panels;
    const int last=kPlanes+5*count;
    auto plane=[&](int face){
        if(face<kPlanes)return planeOf(g.plane[face]);
        return planeOf(breaks[start+(face-kPlanes)/5].wall[(face-kPlanes)%5]);
    };
    for(int i=0;i<last;i++){
        HalfSpace h=plane(i);
        bool recess=i>=kPlanes;
        int own=recess?(i-kPlanes)/5:-1;
        D center=h.n*(h.w/simd::length_squared(h.n));
        D n=simd::normalize(h.n)*(recess?-1.:1.);
        D a=simd::normalize(simd::cross(n,fabs(n.y)>.86?D{1,0,0}:D{0,1,0}))*16.;
        D b=simd::cross(n,a);
        Polygon polygon={center-a-b,center+a-b,center+a+b,center-a+b};
        for(int k=0;k<kPlanes&&polygon.size()>=3;k++)if(k!=i)polygon=clip(polygon,plane(k));
        if(recess)for(int k=0;k<5;k++){
            int j=kPlanes+own*5+k;
            if(j!=i)polygon=clip(polygon,plane(j));
        }
        if(polygon.size()<3)continue;
        std::vector<Polygon> keep{polygon};
        for(int j=0;j<count;j++){
            if(j==own)continue;
            std::vector<Polygon> pieces;
            for(auto& original:keep){
                Polygon part=original;
                size_t before=pieces.size();
                for(auto f:breaks[start+j].wall){
                    if(part.size()<3)break;
                    auto outside=clip(part,planeOf(f),-1.);
                    if(outside.size()>=3)pieces.push_back(std::move(outside));
                    part=clip(part,planeOf(f));
                }
                if(part.size()<3){
                    pieces.resize(before);
                    pieces.push_back(std::move(original));
                }
            }
            keep.swap(pieces);
        }
        for(auto& poly:keep)panels.push_back({n,i,std::move(poly)});
    }
    // 共線邊在不同面上可能被切成不同段數。先補齊兩側的分點，再轉回
    // 單精度世界座標，讓接縫在特寫與掠射角的陰影中都保持封閉。
    Polygon nodes;
    for(auto& face:panels)for(auto& p:face.points){
        auto same=[&](D q){return simd::length_squared(p-q)<1.e-14;};
        auto it=std::find_if(nodes.begin(),nodes.end(),same);
        if(it==nodes.end())nodes.push_back(p);else p=*it;
    }
    // 在斷面及其周圍約半公尺內加密。共邊是否對分只由兩端決定，
    // 不受第三個頂點或鄰面細分順序影響。
    struct Sample {D p;float depth;V position;};
    auto sample=[&](D posLocal){
        V p={float(posLocal.x),float(posLocal.y),float(posLocal.z)};
        float depth=12.f;
        for(int j=0;j<count;j++){
            float gap=-12.f;
            for(F f:breaks[start+j].wall)
                gap=std::max(gap,(simd::dot(p,pos(f))-f.w)/simd::length(pos(f)));
            depth=std::min(depth,gap);
        }
        float k=smooth(.163f,.0f,depth);
        V displaced=p;
        if(k>0.f){
            // 不以面的法線偏移。晶格內同一點共用沿三個方向的位移，
            // 將同一層片的紋路延續到鄰面，同時避免稜線裂開。
            float u=.793f*p.x-.54f*p.z+.267f*p.y;
            float v=p.y+.346f*p.x-.113f*p.z,w=p.z+.32f*p.x;
            float streak=rough(5.26f*u-.18f*w,2.71f*v+.73f*w);
            float chip=rough(5.12f*w-.33f*v,7.36f*v-.38f*u);
            float edge=rough(7.67f*u+1.13f*w,6.63f*w-1.684f*v);
            float fissure=rough(13.13f*u-.71f*v,19.73f*v-4.71f*w);
            float flakes=rough(23.41f*w+.63f*v,17.39f*u-.51f*w);
            V delta={.036f*streak-.016f*edge+.006f*fissure,
                     .034f*chip+.009f*fissure+.012f*streak,
                     .023f*edge+.017f*streak+.007f*flakes};
            displaced+=k*delta;
        }
        V wp=pos(g.base)+g.base.w*(pos(g.ex)*displaced.x+pos(g.ey)*displaced.y+pos(g.ez)*displaced.z);
        return Sample{posLocal,depth,wp};
    };
    auto piece=[&](const Panel& face,const Sample& a,const Sample& b,const Sample& c){
        V normal=crossp(b.position-a.position,c.position-a.position);
        if(simd::length_squared(normal)<1.e-22f)return;
        normal=unit(normal);
        int first=int(scene.vertices.size());
        for(V p:{a.position,b.position,c.position})scene.add(p,normal,id,float(face.face));
        scene.tri(first,first+1,first+2);
    };
    auto divide=[&](auto& self,const Panel& face,Sample a,Sample b,Sample c)->void{
        const Sample q[3]={a,b,c};
        int longest=-1;
        double maxLength=0;
        for(int i=0;i<3;i++){
            auto &u=q[i],&v=q[(i+1)%3];
            float distance=std::max(.0f,std::min(u.depth,v.depth)-.021f);
            double target=(scene.draft?.029:.017)+std::min(.24f,.52f*distance);
            double length=simd::length_squared(u.p-v.p);
            if(length>target*target&&length>maxLength){longest=i;maxLength=length;}
        }
        if(longest<0){piece(face,a,b,c);return;}
        Sample x=q[longest],y=q[(longest+1)%3],z=q[(longest+2)%3];
        Sample mid=sample((x.p+y.p)*.5);
        self(self,face,x,mid,z);self(self,face,mid,y,z);
    };
    for(auto& face:panels){
        Polygon loop;
        D a=face.points.back();
        for(D b:face.points){
            D e=b-a;
            double den=simd::length_squared(e);
            if(den<1.e-14)continue;
            size_t first=loop.size();
            for(D p:nodes){
                double u=simd::dot(p-a,e)/den;
                if(u>0.&&u<1.&&simd::length_squared(p-a-e*u)<1.e-15)loop.push_back(p);
            }
            std::sort(loop.begin()+first,loop.end(),[&](D u,D v){return simd::dot(e,u-v)<0;});
            loop.push_back(b);a=b;
        }
        if(loop.size()<3)continue;
        D center={};
        for(D p:loop)center+=p;
        center/=double(loop.size());
        auto middle=sample(center),before=sample(loop.back());
        for(D p:loop){
            auto after=sample(p);
            divide(divide,face,middle,before,after);
            before=after;
        }
    }
}
// 主晶朝湖的下段仍是凸形。軸心埋在晶內、切面卻從晶窗冒出的共生柱才需要排除。
// 用削過晶尖的實際頂點判斷，保留完全內含的礦物和只在根部接觸的晶簇。
bool crossesWindow(const World& world,const Crystal& stem,size_t first){
    int hue=int(stem.ez.w);
    if((hue!=Frost&&hue!=Sea)||stem.base.w<.045f||stem.base.w>.6f)return false;
    V mid=pos(stem.base)+pos(stem.ey)*(.5f*stem.ey.w*stem.base.w);
    if(mid.z<74.f||mid.z>79.f||mid.y<2.91f||mid.y>6.f)return false;
    for(const Crystal& g:world.gems){
        if(int(g.ez.w)!=Heart||g.base.w<2.f)continue;
        auto local=[&](V p){
            V d=(p-pos(g.base))/g.base.w;
            return V{simd::dot(d,pos(g.ex)),simd::dot(d,pos(g.ey)),simd::dot(d,pos(g.ez))};
        };
        auto inside=[&](V p){
            for(F h:g.plane)if(simd::dot(p,pos(h))>h.w+.00001f)return false;
            return true;
        };
        V q=local(mid);
        if(q.z<.60f||fabsf(q.x)>.34f||!inside(q))return false;
        for(size_t i=first;i<world.vertices.size();i++)
            if(!inside(local(pos(world.vertices[i].p))))return true;
        break;
    }
    return false;
}
} // namespace
// 交疊的六面體以切平面定義。BVH 的外殼和晶內射線共用同一組面，避免尖端漏光。
Crystal World::prism(V base,V axis,float radius,int hue,float distortion,float spin){
    V n=unit(axis),p=unit(crossp(fabsf(n.y)<.87f?up:front,n)),q=crossp(p,n);
    float phi=spin<0?rng.angle():spin, h=simd::length(axis)/radius;
    V u=p*cosf(phi)+q*sinf(phi),w=crossp(u,n);
    Crystal g{};
    g.base=vec4(base,radius);g.ex=vec4(u,rng());g.ey=vec4(n,h);g.ez=vec4(w,float(hue));
    float taper=rng(.025f,.16f);
    T apex{rng(-1,1)*distortion,rng(-1,1)*distortion};
    if(hue==Heart)taper=.229f;
    bool hanging=hue==Violet&&radius>2.f;
    if(hanging){
        taper=.064f;
        apex=T{-.033f,.436f};
    }
    if(hue==Frost&&radius>.9f&&base.x>7.f&&base.z<21.f)taper=.253f;
    for(int i=0;i<6;i++){
        float theta=kPi*i/3+rng(-.38,.38)*distortion;
        V side={cosf(theta),0,sinf(theta)};
        float rim=.866025f+rng(-.52,.52)*distortion;
        V cut=side+(taper/h)*up;
        g.plane[i]=vec4(cut,rim)/simd::length(cut);
        float a=rng(.62f,.86f)*(i%2?.88f:1.12f);
        float offset=rng(-1,1)*distortion;
        if(hanging){
            // 生長速度不同的六個晶面共用偏心的頂點。微小崩口在切面相交後再做。
            constexpr float slopes[]={1.14f,.43f,.497f,.87f,1.75f,1.43f};
            a=slopes[i];offset=0;
        }
        V tip=side+up*a;
        g.plane[i+6]=vec4(tip,h*a+apex.x*side.x+apex.y*side.z+offset)/simd::length(tip);
    }
    g.plane[12]={0,-1,0,0};
    g.plane[13]=vec4(unit(up+u*rng(-.23,.23)),h-rng(.02f,.22f)*distortion);
    for(int i=14;i<16;i++){
        V dir=compass((.5f+rng.pick(6))*(kPi/3));dir.y=rng(0,.012);
        g.plane[i]=vec4(unit(dir),rng(.90f,1.04f));
    }
    // 切去偶發的破損尖角，主晶另保留大面積可觀察內含物的透明面。
    if(hue==Heart){
        g.plane[13]=vec4(unit(V{.086f,1,.064f}),h-.104f);
        g.plane[14]=vec4(unit(V{.891f,.0237f,.454f}),.848f);
    }
    // 在實際稜邊切出大小不一的缺角。混合已知切平面可保持外殼凸性，
    // 而內部折射、全反射和光線追蹤仍共享同一組交點。
    Random facet(37491u+nextSeed*73u);
    for(int i=16;i<kPlanes;i++){
        int j=(i-16+int(g.ex.w*6))%6;
        F a=g.plane[j],b=g.plane[(j+1)%6];
        F cut=mix(a,b,facet(.21f,.79f));
        float depth=facet(.003f,.023f);
        if(i>18){
            F tip=g.plane[j+6];
            if(i%2==0)tip=mix(tip,g.plane[(j+1)%6+6],facet(.11f,.53f));
            cut=mix(cut,tip,facet(.39f,.93f));
            depth=facet(.036f,.124f);
        }
        cut.w-=depth;
        g.plane[i]=cut/simd::length(pos(cut));
    }
    // 倒懸紫晶的迎光面有兩條舊磨蝕帶，尖端的斜斷口隨鏡頭掠過而改變反射。
    if(hanging){
        g.plane[13]=vec4(unit(V{.075f,1,.04f}),h-.046f);
        auto nick=[&](int face,int a,int b,float mixAmount,float depth){
            F cut=mix(g.plane[a],g.plane[b],mixAmount);
            cut.w-=depth;
            g.plane[face]=cut/simd::length(pos(cut));
        };
        nick(14,0,5,.29f,.011f);
        nick(15,0,6,.53f,.007f);
        nick(16,6,11,.46f,.012f);
        nick(17,6,7,.72f,.022f);
        nick(18,0,1,.47f,.021f);
        nick(19,10,11,.43f,.014f);
        nick(20,5,11,.48f,.029f);
        nick(21,1,7,.54f,.016f);
        nick(22,2,8,.35f,.009f);
        nick(23,1,2,.36f,.011f);
    }
    // 主晶迎光側的舊稜被截去兩道不同寬度的斜面，留出一整片透明晶窗。
    // 法線與截距必須一起正規化，否則相機和晶內全反射看到的不是同一條稜。
    if(hue==Heart){
        auto cut=[&](int face,V n,float distance){g.plane[face]=vec4(n,distance)/simd::length(n);};
        cut(15,V{0.709f,0.036f,0.705f},0.828f);
        cut(16,V{-0.239f,0.049f,0.971f},0.897f);
        cut(17,V{0.821f,0.033f,0.571f},0.821f);
        cut(18,V{0.171f,0.048f,0.985f},0.943f);
        // 與晶尖相鄰的兩處解理以相交面裁出。由水面、晶腰和上方
        // 觀察時，亮面會依照視角在三個折面間轉移。
        auto cleave=[&](int i,int j,float k,float chip){
            F t=mix(g.plane[i],g.plane[j],k);
            return vec4(pos(t),t.w-chip)/simd::length(pos(t));
        };
        g.plane[19]=cleave(7,13,.37f,.078f);
        g.plane[20]=cleave(7,23,.52f,.115f);
    }
    // 側晶的迎光邊有兩塊沿斜向解理剝落的斷面。靠近時可以從斷面望見晶芯。
    if(hue==Honey&&radius>1.35f&&base.z>70.f){
        auto cut=[&](int face,V n,float distance){g.plane[face]=vec4(n,distance)/simd::length(n);};
        cut(14,V{-.71f,.029f,.699f},.921f);
        cut(15,V{-.891f,.063f,.446f},1.126f);
        cut(16,V{-.377f,.176f,.909f},1.969f);
        cut(19,V{-.681f,.197f,.719f},1.918f);
        cut(20,V{-.894f,.258f,-.341f},2.287f);
    }
    // 晶島邊緣的小晶柱受落石撞斷，斜劈面從一側切到晶尖以下。
    // 保留部分完整晶尖，其他晶柱的三個切面以同一條斷稜為基準，一起參與折射。
    bool margin=base.z>68.f&&base.z<89.f&&fabsf(base.x+1.f)<13.f;
    if(margin&&radius<.826f&&radius>.043f&&h>2.07f&&hue!=Heart&&facet()<.484f){
        float y=h*facet(.54f,.91f);
        V along=compass(facet.angle()),side=crossp(up,along);
        V fault=up+along*facet(.21f,.818f);
        float angle=facet(.37f,.97f);
        V edge=unit(along*facet(-.57f,.79f)+side);
        auto part=[&](int face,V n,float shift){g.plane[face]=vec4(n,y+shift)/simd::length(n);};
        part(13,fault,0);
        part(22,fault+edge*angle,angle*facet(.16f,.59f));
        part(23,fault-along*facet(.62f,1.37f)-side*.31f,facet(.12f,.394f));
    }
    // 左岸水下的晶種不能穿過整片鈣華岩棚。先用完該枝的亂數，保留同簇其餘晶柱。
    V tip=base+axis;
    if(hue==Violet&&base.y<0.f&&tip.y>1.31f&&tip.x>-5.f&&tip.x<-3.f&&tip.z>23.f&&tip.z<25.f){
        ++nextSeed;
        return g;
    }
    size_t first=vertices.size(),begin=indices.size();
    facets(g);
    if(crossesWindow(*this,g,first)){
        vertices.resize(first);
        indices.resize(begin);
        gems.pop_back();
        gemSeeds.pop_back();
    }
    return g;
}
// 淺水晶脈是一塊沿節理剝開的板晶，前後的大片解理面只有輕微的夾角。
// 上緣保留崩裂形成的稜帶，讓氣泡可以附著在真的幾何邊上。
void World::plate(V base,V axis,float radius,float spin){
    V n=unit(axis),b=unit(crossp(n,up));
    V u=b*cosf(spin)+crossp(b,n)*sinf(spin),w=crossp(u,n);
    float h=simd::length(axis)/radius;
    Crystal g{};
    g.base=vec4(base,radius);g.ex=vec4(u,spin);g.ey=vec4(n,h);g.ez=vec4(w,float(Tabular));
    auto cut=[&](int k,V normal,float extent){
        g.plane[k]=vec4(normal,extent)/simd::length(normal);
    };
    cut(0,V{-1,.038f/h,.017f},.574f);
    cut(1,V{1,-.147f/h,-.071f},.732f);
    cut(2,V{.121f,.142f/h,1},.862f);
    cut(3,V{-.55f,.16f/h,1},.889f);
    cut(4,V{.741f,.21f/h,.91f},.995f);
    cut(5,V{.013f,-.041f/h,-1},.921f);
    cut(6,V{-.94f,-.048f/h,-.51f},.821f);
    cut(7,V{.76f,-.154f/h,-1},1.073f);
    cut(8,V{-.236f,-1,.177f},.013f);
    cut(9,V{.147f,1,-.137f},h);
    cut(10,V{-.73f,-.43f,.17f},.26f);
    cut(11,V{-.034f,-.88f,1},.373f);
    cut(12,V{.6f,-.83f,.26f},.317f);
    cut(13,V{.052f,-.46f,-1},.531f);
    cut(14,V{.37f,1,.81f},h+.339f);
    cut(15,V{-.87f,.64f,.23f},h*.64f+.21f);
    cut(16,V{-.87f,.17f/h,.43f},.742f);
    cut(17,V{-.33f,.18f/h,.99f},.821f);
    cut(18,V{-.97f,.26f/h,.112f},.696f);
    cut(19,V{.362f,-.061f/h,1},.893f);
    cut(20,V{.58f,.69f,.164f},h*.69f+.392f);
    cut(21,V{-.158f,.7f,1},.7f*h+.437f);
    cut(22,V{.028f,.88f,-.46f},.88f*h+.292f);
    cut(23,V{-.15f,-.291f,.82f},.372f);
    if(base.z<.4f){
        // 淺灘斷口沿短軸劈開，只讓幾個角欠缺小塊，保留板狀的透光面。
        cut(8,V{.034f,-1,.024f},.055f);
        if(base.x>.13f||radius<.018f){
            cut(0,V{-1,.018f/h,.007f},.649f);
            cut(6,V{-.94f,-.018f/h,-.51f},.954f);
            cut(16,V{-.87f,.11f/h,.43f},.799f);
            cut(18,V{-.97f,.06f/h,.112f},.801f);
        }
        cut(10,V{-.71f,-.43f,.11f},.406f);
        cut(11,V{-.012f,-.88f,1},.686f);
        cut(12,V{.6f,-.83f,.16f},.522f);
        cut(13,V{.062f,-.46f,-1},.799f);
        cut(23,V{-.15f,-.291f,.82f},.628f);
    }
    facets(g);
    if(base.y>-.25f)return;
    // 沿板晶的上緣在相鄰切面間取最小上界，氣泡根部略嵌進表面。
    // 氣泡由下游往上游排列，位置和晶體用同一個座標系，不依賴取景位置。
    Random sample(92846);
    for(int i=0;i<128;i++){
        float f=(i+sample(.03f,.97f))/128.f;
        float y=h*(.048f+.89f*f);
        float x=sample(-.302f,.05f)+.029f*sinf(7.6f*y);
        float z=2;
        for(F cut:g.plane)if(cut.z>.0001f)
            z=std::min(z,(cut.w-x*cut.x-y*cut.y)/cut.z);
        float r=.00081f+.00336f*powf(sample(),2.85f);
        if(i%17==8)r=sample(.00374f,.00747f);
        if(i==47)r=.00687f;
        if(i==82)r=.00437f;
        V spot=base+(u*x+n*y+w*z)*radius;
        if(z<.19f||spot.y+r*2>-.001f)continue;
        spot+=w*(r*.734f);
        if(!bubbles.empty()&&simd::length(spot-pos(bubbles.back()))<.93f*(r+bubbles.back().w))continue;
        bubbles.push_back(vec4(spot,r));
    }
}
void World::facets(const Crystal& g){
    V base=pos(g.base),u=pos(g.ex),n=pos(g.ey),w=pos(g.ez);
    float radius=g.base.w;
    int id=int(gems.size())+kGem;
    gems.push_back(g);
    gemSeeds.push_back(nextSeed++);
    unsigned mask=fractureMask(int(g.ez.w),radius,base.z);
    if(mask==2)return fracturedHull(*this,g,id,0,heartBreaks);
    if(mask==4)return fracturedHull(*this,g,id,heartBreaks,amberBreaks);
    for(int i=0;i<kPlanes;i++){
        V points[32];int m=0;
        V a=pos(g.plane[i]);
        for(int j=0;j<kPlanes;j++)if(j!=i){
            V b=pos(g.plane[j]);
            for(int k=j+1;k<kPlanes;k++)if(k!=i){
                V c=pos(g.plane[k]),bc=crossp(b,c);
                float det=simd::dot(a,bc);
                if(fabsf(det)<1e-6f)continue;
                V x=(bc*g.plane[i].w+crossp(c,a)*g.plane[j].w+crossp(a,b)*g.plane[k].w)/det;
                bool ok=true;
                for(int l=0;l<kPlanes;l++)if(simd::dot(pos(g.plane[l]),x)>g.plane[l].w+.000015f){ok=false;break;}
                for(int l=0;ok&&l<m;l++)if(simd::length_squared(points[l]-x)<1.e-9f)ok=false;
                if(ok&&m<32)points[m++]=x;
            }
        }
        if(m<3)continue;
        V center={};
        for(int j=0;j<m;j++)center+=points[j];center/=float(m);
        V ax=unit(points[0]-center),az=crossp(a,ax);
        auto ang=[&](V x){return atan2f(simd::dot(az,x-center),simd::dot(ax,x-center));};
        std::sort(points,points+m,[&](V x,V y){return ang(x)<ang(y);});
        auto world=[&](V v){return u*v.x+n*v.y+w*v.z;};
        int first=vertices.size();
        for(int j=0;j<m;j++){
            add(base+radius*world(points[j]),world(a),id,float(i));
            if(j>1)tri(first,first+j-1,first+j);
        }
    }
}
void World::fan(V base,V axis,float length,int count,int hue,float spread){
    axis=unit(axis);
    V a=unit(crossp(axis,fabsf(axis.y)>.85f?front:up)),b=crossp(axis,a);
    float phase=rng.angle();
    for(int i=0;i<count;i++){
        float r=sqrtf((float)i/count),q=phase+2.39996f*i+rng(-.23f,.23f);
        V lateral=a*cosf(q)+b*sinf(q);
        V d=unit(axis+lateral*(spread*r*rng(.75,1.45)));
        float h=length*(i==0?1.f:mix(.93f,.21f,r)*rng(.52,1.34));
        V o=base+lateral*(length*r*.29f)-axis*length*.04f;
        prism(o,d*h,h*rng(.094f,.228f),i&&rng()<.29f?Frost:hue,rng(.035,.215));
    }
}
void World::crystalIsland(){
    prism({-2.94f,.67f,78.69f},{7.18f,19.83f,.71f},3.62f,Heart,.069f,.28f);
    prism({-4.149f,1.39f,78.54f},{-4.81f,11.49f,-.424f},1.583f,Honey,.184f,.143f);
    prism({-5.9f,1.12f,78.63f},{-4.12f,5.33f,-1.17f},1.013f,Frost,.16f,.06f);
    prism({-.86f,.6f,81.18f},{4.48f,3.41f,1.63f},.617f,Sea,.17f,.09f);
    prism({-2.79f,1.19f,81.94f},{.17f,7.81f,2.91f},.94f,Frost,.13f,.5f);
    for(int i=0;i<32;i++){
        float a=rng.angle(),r=rng(.5f,.85f);
        V p={-1.2f+9.38f*r*cosf(a),0,79.71f+6.84f*r*sinf(a)};
        p.y=height(p.x,p.z)-.34f;
        V dir={.71f*cosf(a),1.15f,.53f*sinf(a)};
        float ebb=smooth(2.6f,6.75f,p.x);
        float chip=smooth(-.18f,.42f,rough(.73f*p.x,.31f*p.z));
        float length=(1.f-.38f*ebb)*(.764f+.33f*chip);
        p.y+=.11f*ebb;
        dir.x+=.55f*ebb*(chip-.52f);
        fan(p,dir,length*(rng(1.11f,2.74f)+.29f*cosf(a)),rng.pick(4)+3,rng.pick(4)?Frost:Sea,.56f);
    }
    for(int i=0;i<136;i++){
        float a=rng.angle(),r=rng(.65f,1.15f);
        V p={-1.f+9.82f*r*cosf(a),0,79.28f+6.46f*r*sinf(a)};
        p.y=height(p.x,p.z)-.19f;
        fan(p,{.4f*cosf(a),1,.5f*sinf(a)},rng(.3f,1.16f),2+rng.pick(3),rng.pick(4)?Frost:Honey,.92f);
    }
}
} // namespace grotto
