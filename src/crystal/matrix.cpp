#include "world.hpp"
#include "fracture.hpp"
namespace grotto {
// 由三角形邊和晶體的凸半空間求相交線。只在實際接觸位置沉積礦皮，
// 傾斜倒生的晶柱和部分淹沒的淺灘都能沿用相同的邊界。
struct ClusterBox {V lo,hi; size_t first,last;};
struct Deposit {V a,b,normal;float end;};
static V local(const Crystal& g,V p){
    V d=(p-pos(g.base))/g.base.w;
    return {simd::dot(d,pos(g.ex)),simd::dot(d,pos(g.ey)),simd::dot(d,pos(g.ez))};
}
static void edgeIntersections(const Crystal& g,V a,V b,V *hits,int& k){
    V p=local(g,a),q=local(g,b);
    float begin=0,end=1;
    for(auto plane:g.plane){
        float h=simd::dot(pos(plane),p)-plane.w,j=simd::dot(pos(plane),q)-plane.w;
        if(h>0&&j>0)return;
        if(h>0)begin=std::max(begin,h/(h-j));
        else if(j>0)end=std::min(end,h/(h-j));
        if(begin>end)return;
    }
    if(begin>0)hits[k++]=mix(a,b,begin);
    if(end<1)hits[k++]=mix(a,b,end);
}
void World::matrix(){
    std::vector<ClusterBox> groups;
    auto point=[&](size_t i){return pos(vertices[indices[i]].p);};
    for(size_t i=0;i<indices.size();i+=192){
        size_t last=std::min(indices.size(),i+192);
        V lo=point(i),hi=lo;
        for(size_t j=i+1;j<last;j++){
            V p=point(j);lo=simd::min(lo,p);hi=simd::max(hi,p);
        }
        groups.push_back({lo,hi,i,last});
    }
    const size_t pieces=gems.size();
    std::vector<Deposit> join;
    for(size_t index=0;index<pieces;index++){
        Crystal g=gems[index];
        float r=g.base.w;
        // 窄隙岩拱後移會改變交線長度和沉積量。從主晶起另開一段固定的切面序列。
        if(int(g.ez.w)==Heart&&r>2.f)nextSeed=3116u;
        if(r<(g.base.z<5.f?.016f:.44f))continue;
        V A=pos(g.base),B=A+pos(g.ey)*g.ey.w*r;
        V small=simd::min(A,B)-r*1.23f,big=simd::max(A,B)+r*1.23f;
        float length=0;
        join.clear();
        for(auto box:groups){
            if(simd::any((small>box.hi)|(big<box.lo)))continue;
            for(size_t i=box.first;i<box.last;i+=3){
                if(vertices[indices[i]].p.w>=kGem)continue;
                V a=point(i),b=point(i+1),c=point(i+2);
                V lo=simd::min(a,simd::min(b,c)),hi=simd::max(a,simd::max(b,c));
                if(simd::any((small>hi)|(big<lo)))continue;
                V hits[6];int k=0;
                edgeIntersections(g,a,b,hits,k);edgeIntersections(g,b,c,hits,k);edgeIntersections(g,c,a,hits,k);
                if(k<2)continue;
                V n=crossp(b-a,c-a);
                if(simd::length_squared(n)<1.e-18f)continue;
                n=unit(n);if(simd::dot(n,B-a)<0)n=-n;
                for(int m=1;m<k;m+=2){
                    float gap=simd::length(hits[m]-hits[m-1]);if(gap<1.e-5f)continue;
                    length+=gap;join.push_back({hits[m-1],hits[m],n,length});
                }
            }
        }
        if(join.empty())continue;
        rng=Random(99031+gemSeeds[index]*131);
        int count=std::min(int(14.f*length/r),r<.6f?160:560);
        for(int m=0;m<count;m++){
            float s=length*(m+rng())/count;
            auto it=std::lower_bound(join.begin(),join.end(),s,[](const Deposit& a,float h){return a.end<h;});
            if(it==join.end())continue;
            V p=mix(it->a,it->b,rng());
            V f=local(g,p);
            float patch=smooth(-.54f,.58f,rough(4.51f*f.x+1.76f*f.z,2.71f*f.y+g.ex.w));
            float size=r*(.017f+.081f*patch)*rng(.36f,1.35f);
            V outward=it->normal;
            p-=outward*size*.19f;
            boulder(p,{.96f*size,.81f*size,1.22f*size},m%5?8:14,m%7?Mineral:Obsidian,rng.angle(),1.42f);
            if(patch>.33f&&rng()<.36f){
                V direction=unit(pos(g.ey)*.47f+outward+compass(rng.angle())*.36f);
                float h=rng(1.06f,2.56f)*size;
                prism(p,direction*h,h*rng(.18f,.35f),rng.pick(3)?Frost:(int(g.ez.w)==Tabular?Sea:int(g.ez.w)),.192f);
            }
        }
    }
}
// 在完整外殼上選的稜段可能已隨崩口脫落。扣掉位移帶的寬度後才保留舊晶皮。
static bool intactRidge(bool main,V q){
    int begin=main?0:heartBreaks,end=main?heartBreaks:heartBreaks+amberBreaks;
    for(int j=begin;j<end;j++){
        bool cut=true;
        for(auto h:breaks[j].wall){
            if(simd::dot(q,pos(h))>h.w+.076f*simd::length(pos(h))){cut=false;break;}
        }
        if(cut)return false;
    }
    return true;
}
// 以兩個面交線的最近點為原點，逐一裁入其餘半空間，留下真正可見的稜段。
// 風化薄片嵌在稜上而非貼在相機前方，旋轉時才能在輪廓邊看見缺口和落影。
static void crystalScales(World& world,Crystal g,int id){
    bool main=int(g.ez.w)==Heart;
    Random dice(main?78291u:89137u);
    auto toWorld=[&](V p){return pos(g.ex)*p.x+pos(g.ey)*p.y+pos(g.ez)*p.z;};
    auto plate=[&](V point,V axis,V normal,float size,float length,float thickness){
        V u=unit(crossp(axis,normal)),w=unit(crossp(u,axis));
        if(simd::dot(w,normal)<0)w=-w;
        Crystal f{};
        float h=length/size;
        f.base=vec4(point-.5f*length*axis-.23f*size*thickness*w,size);
        f.ex=vec4(u,dice());f.ey=vec4(axis,h);f.ez=vec4(w,Frost);
        for(int i=0;i<kPlanes;i++){
            float az=(float(i%8)+dice(-.28f,.28f))*kPi*.25f;
            float slope=i<8?dice(-.16f,.16f):dice(.41f,1.21f)*(i<16?-1.f:1.f);
            float z=i<8?dice(-.26f,.26f):(i<16?-1.f:1.f);
            V n={cosf(az),2.f*sinf(az)/h,z/thickness};
            if(i>=8)n.y+=.57f*slope/h;
            float a=dice(.691f,1.19f)+n.y*h*.5f;
            f.plane[i]=vec4(n,a)/simd::length(n);
        }
        world.facets(f);
    };
    for(int i=1;i<kPlanes;i++)for(int j=0;j<i;j++){
        V a=pos(g.plane[i]),b=pos(g.plane[j]);
        V u=crossp(a,b);float s=simd::length_squared(u);
        if(s<.00003f)continue;
        V p=(g.plane[i].w*crossp(b,u)+g.plane[j].w*crossp(u,a))/s;
        V axis=unit(u);float lo=-50.f,hi=50.f;
        for(auto plane:g.plane){
            float den=simd::dot(pos(plane),axis),gap=plane.w-simd::dot(pos(plane),p);
            if(den>.00001f)hi=std::min(hi,gap/den);
            else if(den<-.00001f)lo=std::max(lo,gap/den);
            else if(gap<-.00003f)hi=-80;
        }
        if((hi-lo)*g.base.w<.063f)continue;
        V mid=p+axis*((lo+hi)*.5f);
        if(mid.y<.4f||mid.z<-.42f)continue;
        bool tip=mid.y>g.ey.w*(main?.77f:.697f);
        int count=int((hi-lo)*g.base.w*(main?(tip?1.57f:.769f):(tip?6.1f:1.31f))+dice());
        for(int k=0;k<count;k++){
            float seed=dice(lo,hi);
            float scale=(main?dice(.009f,.034f):dice(.019f,.071f))*(tip?1.57f:1.f);
            int pieces=dice.pick(tip?13:6)+2;
            for(int t=0;t<pieces;t++){
                float size=scale*dice(.36f,1.28f),length=size*dice(1.33f,4.21f);
                float at=std::clamp(seed+dice(-2.6f,2.6f)*scale/g.base.w,lo,hi);
                V q=p+axis*at;
                if(!intactRidge(main,q)||(main&&q.y<1.11f))continue;
                // 近距離掠過主晶時，保留沿稜附著的薄片，避免厚礦殼擋住後方解理的色散。
                if(main&&!tip){
                    float layer=mix(.37f,.83f,smooth(1.74f,3.38f,q.y));
                    size*=layer;
                    length*=layer;
                }
                if(main&&!tip&&q.x<.21f)continue;
                if(main&&simd::length(q-V{.57266f,2.36f,.47805f})<.127f)continue;
                V normal=unit(mix(a,b,dice(.11f,.86f)));
                V side=crossp(normal,axis);
                V offset=side*(dice(-.35f,.35f)*size)+normal*(size*dice(-.21f,-.082f));
                V direction=unit(axis+side*dice(-.46f,.46f));
                plate(pos(g.base)+toWorld(q*g.base.w+offset),toWorld(direction),toWorld(normal),
                      size,length,dice(.176f,.55f));
            }
        }
    }
    // 新鮮剝落的劈面有少數二次結晶。以實際變形後的三角形面積取樣，
    // 讓每一簇都埋進斷層，避免在已挖空的晶柱側面留下懸浮的碎屑。
    struct Face {V a,b,c,n; float area;};
    std::vector<Face> faults;
    float sum=0;
    for(size_t k=0;k<world.indices.size();k+=3){
        auto& v=world.vertices[world.indices[k]];
        if(int(v.p.w)!=id||v.n.w<kPlanes)continue;
        V a=pos(v.p),b=pos(world.vertices[world.indices[k+1]].p),c=pos(world.vertices[world.indices[k+2]].p);
        float area=.5f*simd::length(crossp(b-a,c-a));
        sum+=area;
        faults.push_back({a,b,c,pos(v.n),sum});
    }
    if(faults.empty())return;
    Random rind(main?65194u:36147u);
    for(int j=0;j<(main?126:74);j++){
        auto it=std::lower_bound(faults.begin(),faults.end(),rind()*sum,[](auto& a,float x){return a.area<x;});
        if(it==faults.end())continue;
        V n=it->n;
        V l=unit(crossp(n,fabsf(n.y)>.91f?right:up));
        V t=unit(crossp(n,l));
        float scale=(main?.111f:.071f)*powf(rind(.24f,1.f),1.74f);
        float tilt=rind(-.39f,.78f);
        float u=rind(.31f,.98f),v=rind(.09f,.91f);
        int count=1+rind.pick(4);
        for(int i=0;i<count;i++){
            float size=scale*rind(.27f,.91f);
            V p=mix(it->a,mix(it->b,it->c,sat(v+rind(-.187f,.187f))),sat(u+rind(-.27f,.14f)));
            V axis=unit(l+t*(tilt+rind(-.19f,.19f)));
            plate(p,axis,n,size,size*rind(1.37f,3.26f),rind(.21f,.71f));
        }
    }
}
// 沿主晶的實際半空間求表面，不讓局部共生的小晶簇浮在晶體外。
void World::overgrowth(){
    const size_t n=gems.size();
    for(size_t i=0;i<n;i++){
        auto g=gems[i];float r=g.base.w;
        bool macro=g.base.z<2.24f&&r>.024f;
        int kind=int(g.ez.w);
        if(!macro&&r<1.01f)continue;
        rng=Random(870499u+561u*gemSeeds[i]);
        // 有些斷面會遮住背後的切線。讓方解石沿著實際稜柱在斷面外續長，
        // 先構造細碎母岩，再由各處長出方向稍有不同的透明小柱。
        bool blade=kind==Violet&&r>1.f&&g.base.z>20.f&&g.base.z<23.f;
        bool amethyst=kind==Violet&&r>2.f;
        bool hero=kind==Heart;
        if(hero)nextSeed=7991u;
        if(blade||amethyst||hero){
            int amount=hero?390:(blade?310:246);
            for(int c=0;c<amount;c++){
                float a=rng.angle();
                V dir={cosf(a),0,sinf(a)};
                float span=blade?.068f:(amethyst?.351f:.091f);
                float border=span+.055f*rough(dir.x*4.f,dir.z*3.f)+rng(-.044f,.027f);
                float h=border*g.ey.w,extent=4.f;
                for(auto face:g.plane){
                    float d=simd::dot(pos(face),dir);
                    if(d>1.e-4f)extent=std::min(extent,(face.w-h*face.y)/d);
                }
                V outward=pos(g.ex)*dir.x+pos(g.ez)*dir.z,axis=pos(g.ey);
                V p=pos(g.base)+r*(axis*h+extent*outward);
                float size=r*rng(hero?.018f:.048f,hero?.133f:(blade?.162f:.188f));
                if(blade)size*=.52f;
                V s=p-outward*(size*.27f)-axis*(size*.34f);
                int type=rng.pick(5)?Mineral:Obsidian;
                boulder(s,{size*1.1f,size*1.44f,size},13,type,rng.angle(),1.48f);
                if(c%3!=1){
                    V direction=unit(axis+outward*rng(.35f,1.36f)+compass(rng.angle())*.34f);
                    float length=size*rng(1.01f,hero?3.71f:2.28f);
                    prism(p,direction*length,length*rng(.112f,.32f),rng.pick(5)?Frost:(hero?Honey:Violet),.217f);
                }
            }
        }
        int sites=macro?13:(kind==Heart?42:17);
        for(int j=0;j<sites;j++){
            float at=rng(.011f,macro?.43f:(blade?.093f:(hero?.232f:.296f)));
            float a=(rng.pick(6)+rng(.27f,.73f))*(kPi/3.f);
            int count=rng.pick(7)+2;
            for(int k=0;k<count;k++){
                float angle=a+rng(-.13f,.13f);
                float h=std::max(.021f,g.ey.w*at+rng(-.14f,.14f));
                V along=pos(g.ey),radial={cosf(angle),0,sinf(angle)};
                float edge=4.f;
                for(auto face:g.plane){
                    float projected=simd::dot(pos(face),radial);
                    if(projected>1.e-5f)edge=std::min(edge,(face.w-h*face.y)/projected);
                }
                if(edge<=0||edge>1.28f)continue;
                float radius=r*rng(.011f,.073f)*(1-at*.76f);
                V dir=pos(g.ex)*radial.x+pos(g.ez)*radial.z;
                V p=pos(g.base)+r*(along*h+dir*edge);
                if(p.y>.06f&&p.z<1.f&&p.x<.085f)continue;
                if(g.base.z<.41f&&kind==Tabular&&dir.z<-.37f&&radial.z>-.61f)radius*=.26f;
                if(rng()<.29f&&at<.127f){
                    boulder(p-dir*.34f*radius,{radius*1.44f,radius*.92f,radius},9,Mineral,rng.angle(),1.39f);
                }else{
                    float length=radius*rng(1.14f,5.16f);
                    V axis=unit(along+dir*rng(.074f,.36f));
                    prism(p-dir*radius*.51f-axis*length*.56f,axis*length,radius,
                        rng()<.68f?(kind==Heart||kind==Tabular?Sea:kind):Frost,.19f);
                }
            }
        }
    }
    rng=Random(274178u);
    prism({-5.01f,2.21f,76.27f},{1.203f,3.121f,.338f},.297f,Frost,.135f,.325f);
    for(size_t i=0;i<n;i++){
        const auto& g=gems[i];
        if(int(g.ez.w)==Heart||(int(g.ez.w)==Honey&&g.base.w>1.35f&&g.base.z>70.f))
            crystalScales(*this,g,int(i)+kGem);
    }
}
} // namespace grotto
