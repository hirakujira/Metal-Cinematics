#pragma once
#include "world.hpp"

namespace grotto {
#include "skylight.hpp"
namespace survey {

// 所有切面只裁視線深度，不改場景頂點。u、v 是紙面向右、向上，w 是向內的觀察方向。
struct Plane {
    V u,v,w;
    float x,y,span,near,far;
    int width,height;
    // 正視仍採 XY 正交投影，只有截面隨日照方向向後傾斜。
    float skew=0.f;
    float scale()const{return width/span;}
    T paper(V p)const{
        return T{width*.5f,height*.5f}+T{simd::dot(p,u)-x,y-simd::dot(p,v)}*scale();
    }
    V project(V p)const{
        T st=paper(p);
        return {st.x,st.y,simd::dot(p,w)+skew*simd::dot(p,u)};
    }
};

// 和 Metal 投影共用方向。由山壁外側出發，記錄完整網格中第一個交點。
struct SunRay {
    V start;
    float t=INFINITY,clearance=INFINITY;
    int hit=-1;
    explicit SunRay(V p):start(p+SUN*(skylightDepth()-simd::dot(p-SKYLIGHT,SUN))){}
    V at(float distance)const{return start-SUN*distance;}
    V contact()const{return at(t);}
    V above(float height)const{return at(skylightDepth()-rimDepth()-height);}
    // 光線已驗證未穿過頂板。沿日照方向投影後，離它最近的點必在一條網格邊上。
    void roofEdge(V a,V b){
        V d=b-a,q=a-start;
        d-=SUN*simd::dot(d,SUN);
        q-=SUN*simd::dot(q,SUN);
        float u=sat(-simd::dot(q,d)/std::max(1.e-16f,simd::dot(d,d)));
        clearance=std::min(clearance,simd::length(q+u*d));
    }
    void test(V a,V b,V c,int kind){
        V e=b-a,g=c-a,s=start-a,q=crossp(-SUN,g);
        float det=simd::dot(e,q);
        if(fabsf(det)<1.e-11f)return;
        float u=simd::dot(s,q)/det;
        if(u<-.00001f||u>1.00001f)return;
        V r=crossp(s,e);
        float v=simd::dot(r,-SUN)/det;
        if(v<-.00001f||u+v>1.00001f)return;
        float d=simd::dot(r,g)/det;
        if(d>.0001f&&d<t){t=d;hit=kind;}
    }
};
struct Survey {
    const World& w;
    std::array<SunRay,3> rays={SunRay(SKYLIGHT),SunRay(LOW_CHIP),SunRay(HIGH_CHIP)};
    V lo=white*INFINITY,hi=-lo;
    V hero{},tip{},mouth=SKYLIGHT+rimDepth()*SUN;
    int primary=-1;
    V edge(bool outer,int i)const{
        auto r=w.roofMesh;
        return pos(w.vertices.at((outer?r.rim:r.first)+i).p);
    }
    explicit Survey(const World& world):w(world){
        for(auto& v:w.vertices){
            lo=simd::min(lo,pos(v.p));hi=simd::max(hi,pos(v.p));
        }
        float largest=0;
        for(auto& g:w.gems)if(int(g.ez.w)==Heart&&g.base.w>largest){
            largest=g.base.w;
            primary=kGem+int(&g-w.gems.data());
            hero=pos(g.base);tip=hero+pos(g.ey)*g.ey.w*g.base.w;
        }
        if(!largest||!w.roofMesh.segments)throw std::runtime_error("Missing crystal or skylight");
        V low=hero-5.f,high=hero+5.f;
        for(auto& ray:rays){
            low=simd::min(low,ray.start);high=simd::max(high,ray.start);
        }
        for(size_t j=0;j<w.indices.size();j+=3){
            F p=w.vertices[w.indices[j]].p;
            V a=pos(p),b=pos(w.vertices[w.indices[j+1]].p),c=pos(w.vertices[w.indices[j+2]].p);
            if(simd::any(simd::max(a,simd::max(b,c))<low)||simd::any(simd::min(a,simd::min(b,c))>high))continue;
            for(auto& ray:rays)ray.test(a,b,c,int(p.w));
        }
        for(auto& ray:rays)if(ray.hit!=primary)throw std::runtime_error("Daylight obstructed");
        if(simd::length(rays[1].contact()-LOW_CHIP)>.013f||simd::length(rays[2].contact()-HIGH_CHIP)>.013f)
            throw std::runtime_error("Daylight missed crystal edge");
        for(size_t j=w.roofMesh.index;j<w.roofMesh.endIndex;j+=3){
            V a=pos(w.vertices[w.indices[j]].p),b=pos(w.vertices[w.indices[j+1]].p),c=pos(w.vertices[w.indices[j+2]].p);
            for(auto& ray:rays){ray.roofEdge(a,b);ray.roofEdge(b,c);ray.roofEdge(c,a);}
        }
    }
};
struct Surface {
    struct Pixel {float depth=INFINITY;float shade=0;int kind=-1;};
    Plane plane;
    std::vector<Pixel> layer;
    explicit Surface(Plane p):plane(p),layer(p.width*p.height){}
    void face(V a,V b,V c,int kind){
        const auto& p=plane;
        V lo=simd::min(a,simd::min(b,c)),hi=simd::max(a,simd::max(b,c));
        if(hi.z<p.near||lo.z>p.far||hi.x<.5f||lo.x>=p.width||hi.y<.5f||lo.y>=p.height)return;
        int x0=std::max(0,int(ceilf(lo.x-.5f))),y0=std::max(0,int(ceilf(lo.y-.5f)));
        int x1=std::min(p.width-1,int(floorf(hi.x-.5f))),y1=std::min(p.height-1,int(floorf(hi.y-.5f)));
        if(x1<x0||y1<y0)return;
        V e=b-a,g=c-a;
        float d=e.x*g.y-e.y*g.x;
        if(fabsf(d)<1.e-9f)return;
        e.z=e.z*p.scale()-plane.skew*e.x;g.z=g.z*p.scale()-plane.skew*g.x;
        V n=unit(crossp(e,g))*copysignf(1.f,-d);
        float light=sat(simd::dot(n,V{-.42f,-.715f,-.562f}));
        float fill=sat(simd::dot(n,V{.63f,.52f,-.565f}));
        float shade=.34f+.78f*light+.22f*fill+.115f*powf(1.f+n.z,3);
        float dx=g.y/d,dy=-g.x/d,sx=-e.y/d,sy=e.x/d;
        float dz=b.z-a.z,sz=c.z-a.z;
        for(int y=y0;y<=y1;y++){
            float cy=y+.5f-a.y;
            Pixel* row=&layer[y*p.width];
            for(int x=x0;x<=x1;x++){
                float cx=x+.5f-a.x,u=dx*cx+dy*cy,v=sx*cx+sy*cy;
                if(u<0||v<0||u+v>1)continue;
                float z=a.z+u*dz+v*sz;
                if(z>=p.near&&z<=p.far&&z<row[x].depth)row[x]={z,shade,kind};
            }
        }
    }
    void render(const World& w,int only=-1){
        // 逐三角形投影，兩面皆可見。剖到開放曲面時不虛構實心填充。
        for(size_t j=0;j<w.indices.size();j+=3){
            F a=w.vertices[w.indices[j]].p;
            V b=pos(w.vertices[w.indices[j+1]].p),c=pos(w.vertices[w.indices[j+2]].p);
            int k=int(a.w);
            if(only>=0&&k!=only)continue;
            if(k>=kGem)k=kGem+int(w.gems[k-kGem].ez.w);
            face(plane.project(pos(a)),plane.project(b),plane.project(c),k);
        }
    }
    // 只對封閉的山體或主晶求交線，以奇偶規則填滿實際剖切到的體積。
    void section(const World& w,int crystal=-1){
        auto& p=plane;
        std::vector<std::vector<float>> spans(p.height);
        auto cut=[&](V a,V b,V c){
            if((a.z<p.near)==(b.z<p.near)&&(a.z<p.near)==(c.z<p.near))return;
            if((a.z<p.near)==(b.z<p.near))std::swap(a,c);
            else if((a.z<p.near)==(c.z<p.near))std::swap(a,b);
            auto point=[&](V v){
                V lo=a,hi=v;
                if(hi.z<lo.z)std::swap(lo,hi);
                return mix(lo,hi,(p.near-lo.z)/(hi.z-lo.z));
            };
            V u=point(b),v=point(c);
            if(u.y>v.y)std::swap(u,v);
            int end=std::min(p.height,int(ceilf(v.y-.5f)));
            for(int j=std::max(0,int(ceilf(u.y-.5f)));j<end;j++)
                spans[j].push_back(u.x+(v.x-u.x)*((j+.5f-u.y)/(v.y-u.y)));
        };
        auto r=w.roofMesh;
        size_t stop=crystal<0?r.endIndex:w.indices.size();
        for(size_t j=crystal<0?r.index:0;j<stop;j+=3){
            if(crystal>=0&&int(w.vertices[w.indices[j]].p.w)!=crystal)continue;
            auto point=[&](int k){return p.project(pos(w.vertices[w.indices[j+k]].p));};
            cut(point(0),point(1),point(2));
        }
        for(int j=0;j<p.height;j++){
            auto& row=spans[j];
            std::sort(row.begin(),row.end());
            if(row.size()%2)throw std::runtime_error("Unclosed mesh section");
            for(size_t k=0;k<row.size();k+=2){
                int end=std::min(p.width,int(ceilf(row[k+1]-.5f)));
                for(int i=std::max(0,int(ceilf(row[k]-.5f)));i<end;i++)
                    layer[j*p.width+i]={p.near,1.f,crystal<0?31:kGem+Heart};
            }
        }
    }
    V shade(int x,int y)const{
        auto& p=plane;
        auto h=layer[x+p.width*y];
        int k=h.kind;
        if(k<0)return {14,25,30};
        if(k==31)return (x+y)%21<3?V{78,99,110}:V{52,70,79};
        V c={131,150,160};
        if(k==Wall)c={118,137,150};
        if(k==Overhang)c={170,161,148};
        if(k==SkylightRim)c={242,133,84};
        if(k==Island||k==Shale||k==Ledge)c={148,161,153};
        if(k>=kGem)c=k==kGem+Heart?V{90,243,223}:V{121,191,201};
        // 用多尺度的相對深度表現邊緣接觸，無關片中的實際照明。
        float obscured=0;
        constexpr int step[][2]={{0,1},{1,1},{1,0},{1,-1},{0,-1},{-1,-1},{-1,0},{-1,1}};
        for(auto& v:step){
            float occ=0;
            for(int s:{2,6,17,43}){
                int i=x+s*v[0],j=y+s*v[1];
                if(i<0||j<0||i>=p.width||j>=p.height)continue;
                float delta=(h.depth-layer[j*p.width+i].depth)*p.scale();
                if(delta>0)occ=std::max(occ,delta/(delta+s)*(1-smooth(73,306,delta)));
            }
            obscured+=occ;
        }
        float depth=sat((h.depth-p.near)/(p.far-p.near));
        float occlusion=std::max(.24f,1.f-.123f*obscured);
        V lit=c*((.99f-depth*.24f)*h.shade*occlusion);
        if(k>=kGem)lit+=V{6,28,31};
        if(k==SkylightRim)lit+=V{32,14,4};
        return lit+V{2,6,9};
    }
};

struct Aperture {
    size_t projected=0,exposed=0;
    float area=0;
    float fraction()const{return float(exposed)/projected;}
    // 上行無交點是開口。下行第一個交點與單獨投影的主晶相符，才計入直射面積。
    void measure(const Survey& s,const Surface& outward,const Surface& inward){
        Surface isolated(inward.plane);
        isolated.render(s.w,s.primary);
        if(inward.layer.size()!=outward.layer.size())throw std::runtime_error("Mismatched daylight planes");
        size_t open=0;
        for(size_t i=0;i<inward.layer.size();i++){
            if(outward.layer[i].kind<0)++open;
            if(isolated.layer[i].kind<0)continue;
            ++projected;
            if(inward.layer[i].depth==isolated.layer[i].depth)++exposed;
        }
        const float scale=outward.plane.scale();
        area=open/(scale*scale);
        if(!open||!projected||!exposed)throw std::runtime_error("No direct daylight");
    }
};
} // namespace survey
} // namespace grotto
