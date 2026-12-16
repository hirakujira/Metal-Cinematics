#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#include "survey-model.hpp"

namespace {
using namespace grotto;
using namespace grotto::survey;
NSString *const body=@"PingFangTC-Regular",*const title=@"PingFangTC-Semibold",*const mono=@"Menlo-Regular";
constexpr unsigned paper=0x091316,whiteInk=0xf4f0e6,muted=0xb1c3c6,divider=0x394b50;
constexpr unsigned mint=0x86eee0,blue=0x7bcaff,rose=0xff91b5,ochre=0xff9a64,gold=0xffd784;
CGContextRef bitmap(int w,int h){
    auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    auto ctx=CGBitmapContextCreate(nullptr,w,h,8,w*4,space,kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(space);
    if(!ctx)throw std::runtime_error("Cannot allocate survey bitmap");
    return ctx;
}
struct Page {
    int W,H;
    CGContextRef ctx;
    Page(int w,int h,NSString* name,NSString *code):W(w),H(h),ctx(bitmap(w,h)){
        box(0,0,W,H,paper);
        label(@"A S T R A     /     V I I",mono,27,66,64,mint);
        label(code,mono,27,W-66,64,muted,true);
        label(@"CRYSTAL DEPTHS",@"Baskerville",84,64,164,whiteInk,false,6);
        label(name,title,48,W-66,156,gold,true,2);
        box(66,199,W-132,2,divider);
    }
    ~Page(){CGContextRelease(ctx);}
    void ink(unsigned c,float alpha=1){
        float r=(c>>16)/255.f,g=((c>>8)&255)/255.f,b=(c&255)/255.f;
        CGContextSetRGBStrokeColor(ctx,r,g,b,alpha);
        CGContextSetRGBFillColor(ctx,r,g,b,alpha);
    }
    void box(float x,float y,float w,float h,unsigned c,float alpha=1){
        ink(c,alpha);CGContextFillRect(ctx,CGRectMake(x,H-y-h,w,h));
    }
    double label(NSString* s,NSString* font,float pt,float x,float y,unsigned color,
                 bool alignRight=false,float kern=.4f,bool plate=false){
        auto f=CTFontCreateWithName((__bridge CFStringRef)font,pt,nullptr);
        auto attr=@{(__bridge NSString*)kCTFontAttributeName:(__bridge id)f,
                    (__bridge NSString*)kCTForegroundColorFromContextAttributeName:@YES,
                    (__bridge NSString*)kCTKernAttributeName:@(kern)};
        auto str=[[NSAttributedString alloc]initWithString:s attributes:attr];
        auto row=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)str);
        double len=CTLineGetTypographicBounds(row,nullptr,nullptr,nullptr);
        if(alignRight)x-=len;
        if(plate)box(x-10,y-pt-5,len+20,pt+18,paper,.9f);
        ink(color);CGContextSetTextPosition(ctx,x,H-y);CTLineDraw(row,ctx);
        CFRelease(row);CFRelease(f);
        return len;
    }
    void stroke(T a,T b,unsigned c,float width,float alpha=1,float dash=0){
        CGContextSaveGState(ctx);
        ink(c,alpha);CGContextSetLineWidth(ctx,width);
        CGFloat lengths[2]={dash,dash*.74};
        if(dash)CGContextSetLineDash(ctx,0,lengths,2);
        CGContextMoveToPoint(ctx,a.x,H-a.y);CGContextAddLineToPoint(ctx,b.x,H-b.y);
        CGContextStrokePath(ctx);CGContextRestoreGState(ctx);
    }
    void dot(T a,unsigned c,int r){
        auto circle=[&](int s,unsigned k){
            ink(k);CGContextFillEllipseInRect(ctx,CGRectMake(a.x-s,H-a.y-s,s*2,s*2));
        };
        circle(r+3,paper);circle(r,c);
    }
    void note(T a,T d,NSString *text,unsigned c,int size=29){
        T b=a+d;
        stroke(a,b,paper,6);stroke(a,b,c,2.5);
        dot(a,c,7);
        label(text,title,size,b.x+(d.x<0?-11:11),b.y+.35f*size,c,d.x<0,.5f,true);
    }
    void panel(int x,int y,int w,NSString* caption,NSString *detail){
        label(caption,title,35,x,y,whiteInk);
        label(detail,mono,26,x+w,y-1,muted,true);
    }
    void key(int x,int y,unsigned color,NSString *name){
        box(x,y-22,24,22,color);label(name,body,30,x+41,y,whiteInk);
    }
    void write(NSString *folder,NSString *name){
        auto path=[folder stringByAppendingPathComponent:
            [NSString stringWithFormat:@"Crystal-Depths-%@.png",name]];
        auto image=CGBitmapContextCreateImage(ctx);
        NSMutableData *data=[NSMutableData data];
        auto dst=CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data,CFSTR("public.png"),1,nullptr);
        CGImageDestinationAddImage(dst,image,nullptr);
        bool ok=CGImageDestinationFinalize(dst);
        CFRelease(dst);CGImageRelease(image);
        if(!ok||![data writeToFile:path atomically:YES])throw std::runtime_error(path.UTF8String);
        fprintf(stderr,"%s\n",path.UTF8String);
    }
};

struct Plot {
    Page& page;
    T at;
    Plane plane;
    T operator()(V p)const{return at+plane.paper(p);}
    Surface draw(const World& world,int grid=10,bool sky=false,bool solid=false,int crystal=-1){
        auto hi=plane;hi.width*=2;hi.height*=2;
        Surface field(hi);field.render(world);
        if(solid)field.section(world);
        if(crystal>=0)field.section(world,crystal);
        int w=plane.width,h=plane.height;
        auto im=bitmap(w,h);
        auto data=static_cast<uint8_t*>(CGBitmapContextGetData(im));
        for(int y=0;y<h;y++)for(int x=0;x<w;x++){
            V v={};
            for(int j=0;j<2;j++)for(int i=0;i<2;i++){
                int u=2*x+i,t=2*y+j;
                v+=sky&&field.layer[t*hi.width+u].kind<0?V{255,227,163}:field.shade(u,t);
            }
            for(int i=0;i<3;i++)data[(w*y+x)*4+i]=std::clamp(v[i]*.25f+.5f,0.f,255.f);
        }
        auto img=CGBitmapContextCreateImage(im);
        CGContextDrawImage(page.ctx,CGRectMake(at.x,page.H-at.y-h,w,h),img);
        CGImageRelease(img);CGContextRelease(im);
        float pitch=grid*plane.scale();
        T o=plane.paper(V{0,0,0});
        for(float x=o.x-floorf(o.x/pitch)*pitch;x<w;x+=pitch)page.box(at.x+x,at.y,1,h,blue,.113f);
        for(float y=o.y-floorf(o.y/pitch)*pitch;y<h;y+=pitch)page.box(at.x,at.y+y,w,1,blue,.113f);
        return field;
    }
    void bar(float metres,bool upper=false){
        float x=at.x+30,y=at.y+(upper?66:plane.height-37),length=metres*plane.scale();
        page.box(x-13,y-49,length+26,68,paper,.81f);
        page.label([NSString stringWithFormat:@"%.0f m",metres],mono,23,x,y-16,whiteInk);
        page.box(x,y,length,3,whiteInk);
        for(float dx:{0.f,length})page.box(x+dx-1,y-6,3,15,whiteInk);
    }
    void level(){
        float y=(*this)(V{0,kWater,0}).y;
        page.stroke({at.x,y},{at.x+plane.width,y},blue,2.5f,.93f,11);
    }
    void route(bool ticks){
        auto loc=[&](int f){return (*this)(pos(viewpoint(f/kFrameRate).eye));};
        for(int i=0;i<2;i++){
            page.ink(i?rose:paper,i?1:.85f);
            CGContextSetLineWidth(page.ctx,i?5:11);
            CGContextSetLineJoin(page.ctx,kCGLineJoinRound);
            for(int f=0;f<kFrames;f++){
                auto p=loc(f);
                if(!f)CGContextMoveToPoint(page.ctx,p.x,page.H-p.y);
                else CGContextAddLineToPoint(page.ctx,p.x,page.H-p.y);
            }
            CGContextStrokePath(page.ctx);
        }
        if(ticks)for(int f=600;f<kFrames;f+=300)page.dot(loc(f),rose,6);
        for(int f:{0,kFrames-1})page.dot(loc(f),rose,10);
    }
    // 從實際頂點依序投影洞口的外側邊界，不使用圓或橢圓代替。
    void outline(const Survey& s){
        std::vector<T> ring;
        for(unsigned i=0;i<s.w.roofMesh.segments;i++)ring.push_back((*this)(s.edge(true,i)));
        for(int k=0;k<2;k++){
            auto ctx=page.ctx;
            CGContextSaveGState(ctx);page.ink(k?ochre:paper,k?1:.89f);
            CGContextSetLineWidth(ctx,k?3.5f:9);
            CGFloat dash[]={13,8};CGContextSetLineDash(ctx,0,dash,2);
            CGContextMoveToPoint(ctx,ring[0].x,page.H-ring[0].y);
            for(size_t i=1;i<ring.size();i++)CGContextAddLineToPoint(ctx,ring[i].x,page.H-ring[i].y);
            CGContextClosePath(ctx);CGContextStrokePath(ctx);CGContextRestoreGState(ctx);
        }
    }
    void arrow(V a,V b,unsigned c){
        T A=(*this)(a),B=(*this)(b),d=simd::normalize(B-A),n={-d.y,d.x};
        for(float i:{0.f,1.f}){
            unsigned color=i?c:paper;
            page.stroke(A,B,color,i?4:9);
            for(float s:{-1.f,1.f})page.stroke(B,B-d*23.f+s*n*10.f,color,i?4:9);
        }
    }
};
Aperture section(const Survey& s,NSString *folder){
    Page p(2976,2036,@"山壁裂口    /    日照剖面",@"03    /    SOLAR SECTION");
    V u=unit(V{-SUN.x,0,-SUN.z}),w=crossp(u,up);
    float z=simd::dot(w,s.mouth);
    const auto& main=s.rays[0];
    float center=simd::dot(.5f*(s.mouth+main.contact()),u);
    Plot a{p,{66,295},{u,up,w,center,27,74,z-2.12f,z+4.8f,1580,1580}};
    p.panel(66,264,1580,@"A    從洞外到主晶",@"6.92 m SLAB   /   5 m GRID");
    a.draw(s.w,5,false,true);a.level();
    auto mark=[&](const Plot& view){
        p.dot(view(main.contact()),gold,9);
        for(int i:{1,2})p.dot(view(s.rays[i].contact()),mint,9);
    };

    a.arrow(main.above(20),main.contact(),gold);
    mark(a);
    p.note(a(main.above(20)),{106,-33},@"洞外日光",gold);
    p.note(a(main.contact()),{-131,35},@"直射落點",gold);
    p.note(a(s.rays[2].contact()),{102,-30},@"上段晶稜",mint);
    p.note(a(s.rays[1].contact()),{106,64},@"中段晶稜",mint);
    a.bar(10);
    // B、C 的紙面軸和比例完全相同。交換方向後，主晶上直接看得到天空的
    // 部位，必須也是從洞外射入時最先被照到的部位。
    V across=unit(crossp(up,SUN)),high=crossp(SUN,across);
    float d=simd::dot(SKYLIGHT,SUN);
    Plane face{across,high,SUN,simd::dot(s.mouth,across),simd::dot(s.mouth,high)+1.7f,48,d-14,d+skylightDepth(),1216,624};
    Plot b{p,{1694,295},face};
    p.panel(1694,264,1216,@"B    從洞內沿平行光往外看",@"48.0 × 24.6 m");
    auto outward=b.draw(s.w,5,true);b.bar(5);mark(b);
    face.w=-SUN;face.near=-d-skylightDepth();face.far=-d+64;
    Plot c{p,{1694,1094},face};
    p.panel(1694,1063,1216,@"C    從洞外看第一個交點",@"48.0 × 24.6 m");
    auto inward=c.draw(s.w,5);c.bar(5);mark(c);
    Aperture mask;
    mask.measure(s,outward,inward);
    p.label([NSString stringWithFormat:@"金色是沒有撞到岩石的視線，投影面積約 %.1f m²。",mask.area],
            body,31,1694,974,whiteInk);
    p.label([NSString stringWithFormat:@"主晶迎光投影的 %.1f%% 可直達洞外。",100*mask.fraction()],body,33,1694,1785,whiteInk);
    p.label(@"兩張圖的三個標記對應同一組光線，方向相反。",body,30,1694,1840,muted);
    p.box(66,1914,2844,2,divider);
    p.key(66,1978,ochre,@"裂口斷面");
    p.key(361,1978,gold,@"日光中心線");
    p.key(765,1978,mint,@"晶稜的受光點");
    p.key(1182,1978,blue,@"平均水位");
    p.label(@"斜線是切開的岩層，面積依日照方向投影。",body,30,2910,1978,muted,true);
    p.write(folder,@"Section");
    return mask;
}
// 同一個方向的平行光，落在三個不同深度。分別沿光線剖切，避免
// 把前後互不相交的岩緣和晶稜合併成一條被岩石阻擋的路徑。
void paths(const Survey& s,NSString *folder){
    Page p(3272,1652,@"山壁與主晶    /    逐線剖面",@"05    /    DIRECT SUNLIGHT");
    V u=unit(V{-SUN.x,0,-SUN.z}),w=crossp(u,up);
    float center=simd::dot(.5f*(s.mouth+s.rays[0].contact()),u);
    NSArray *names=@[@"A    日照中心線",@"B    中段晶稜",@"C    上段晶稜"];
    for(int i=0;i<3;i++){
        int offset=66+1062*i;
        const auto& r=s.rays[i];
        V hit=r.contact();
        float z=simd::dot(hit,w);
        Plot a{p,{float(offset),295},{u,up,w,center,26,68,z,z+1.f,1016,1056}};
        p.panel(offset,264,1016,names[i],[NSString stringWithFormat:@"W  %.2f m",z]);
        a.draw(s.w,5,false,true,s.primary);a.level();
        a.arrow(r.above(16),hit,gold);
        p.dot(a(r.above(16)),gold,7);
        p.note(a(hit),{62,-48},@"主晶",mint);
        a.bar(10);
        p.label([NSString stringWithFormat:@"交點高於湖面   %.2f m　　　 距洞頂最近   %.2f m",hit.y-kWater,r.clearance],title,31,offset,1417,whiteInk);
        p.label([NSString stringWithFormat:@"X %+.2f      Y %+.2f      Z %+.2f",hit.x,hit.y,hit.z],mono,27,offset,1478,muted);
    }
    p.box(66,1531,3140,2,divider);
    p.key(66,1598,0x506975,@"連續岩層");p.key(379,1598,mint,@"主晶剖面");
    p.key(690,1598,gold,@"洞外日照");p.key(998,1598,blue,@"平均水位");
    p.label(@"每格 5 m。W 是剖面深度，後方 1 m 岩景保留作參照。淨距沿垂直光線的方向量測。",body,30,3206,1598,muted,true);
    p.write(folder,@"Support");
}
void inside(const Survey& s,NSString *folder){
    Page p(2976,2086,@"晶洞內部    /    三視圖",@"02    /    INTERIOR CUTS");
    Plot top{p,{66,295},{right,front,-up,-3,51,90,-4.4f,12,1260,1680}};
    float skew=-SUN.z/SUN.x,z=s.mouth.z+s.mouth.x*skew;
    Plot frontCut{p,{1374,295},{right,up,front,-13,28,128,z,z+5.2f,1536,816,skew}};
    Plot side{p,{1374,1207},{front,up,right,53,24,120,-3,11,1536,768}};
    p.panel(66,264,1260,@"俯視　切開上層岩體",@"X →  Z ↑     Y −12 … 4.4 m");
    p.panel(1374,264,1536,@"正視　沿日照方向切開洞頂",@"X →  Y ↑     ΔZ 5.2 m");
    p.panel(1374,1176,1536,@"側視　從入口到晶島",@"Z →  Y ↑     X −3 … 11 m");
    auto eye=[](float t){return pos(viewpoint(t).eye);};
    const auto& ray=s.rays[0];
    top.draw(s.w);top.route(true);top.outline(s);top.bar(10);
    top.arrow(ray.above(5),ray.contact(),gold);
    p.note(top(s.mouth),{85,90},@"洞口投影",ochre);
    p.note(top(s.hero),{55,-156},@"晶島",mint);
    p.note(top(eye(0)),{94,0},@"起點",rose);
    p.note(top(eye(18)),{-135,24},@"18 s　水簾",rose);
    p.note(top(eye(25)),{70,56},@"25 s",rose);
    p.note(top(eye(40)),{116,0},@"終點",rose);
    p.note(top(eye(32)),{-128,93},@"32 s",rose);
    frontCut.draw(s.w,10,false,true,s.primary);frontCut.level();frontCut.bar(10);
    frontCut.arrow(ray.above(21),ray.contact(),gold);
    p.note(frontCut(ray.above(21)),{99,-28},@"日光",gold);
    p.note(frontCut(mix(s.hero,s.tip,.73f)),{102,-30},@"主晶",mint);
    side.draw(s.w,10,false,true,s.primary);side.level();side.route(true);side.bar(10,true);
    for(auto t:{18,25,32,36}){
        T dir=t==18?T{-38,-111}:t==25?T{-85,-74}:t==32?T{126,-23}:T{115,-4};
        p.note(side(eye(float(t))),dir,[NSString stringWithFormat:@"%d s",t],rose);
    }
    p.note(side(eye(40)),{-80,1},@"終點",rose);
    p.note(side(eye(0)),{54,-95},@"起點",rose);
    p.box(66,2002,2844,2,divider);
    p.key(66,2056,rose,@"40 秒鏡頭路徑");
    p.key(468,2056,mint,@"晶體");
    p.key(712,2056,ochre,@"洞緣");
    p.key(948,2056,gold,@"外部直射光");
    p.key(1374,2056,blue,@"平均水位");
    p.label(@"每格 10 m。斜線是切開的岩層，標記為投影。",body,30,2910,2056,muted,true);
    p.write(folder,@"Views");
}

void outside(const Survey& s,NSString *folder){
    Page p(3272,1664,@"完整洞殼    /    三視圖",@"01    /    FULL GEOMETRY");
    Plot top{p,{66,295},{right,front,-up,-39,110,360,-109,39,1680,1222}};
    Plot face{p,{1794,295},{right,up,front,-39,26,360,-16,242,1412,522}};
    Plot side{p,{1794,903},{front,up,right,110,26,282,-217,138,1412,614}};
    p.panel(66,264,1680,@"俯視    /    整座洞頂",@"X →  Z ↑     50 m GRID");
    p.panel(1794,264,1412,@"正視    /    從入口看向湖區",@"X →  Y ↑");
    p.panel(1794,877,1412,@"側視    /    入口在左側",@"Z →  Y ↑");
    V span=s.hi-s.lo;
    for(auto item:{top,face,side}){
        item.draw(s.w,50);item.route(false);item.bar(50);
        item.outline(s);
        p.dot(item(s.hero),mint,9);
    }
    p.note(top(pos(viewpoint(0).eye)),{110,13},@"入口",rose);
    p.note(top(s.hero),{108,-10},@"晶島",mint);
    p.note(top(s.mouth),{-112,-128},@"洞口投影",ochre);
    p.note(side(pos(viewpoint(39.98f).eye)),{-71,-18},@"鏡頭終點",rose);
    p.note(side(s.hero),{134,-14},@"晶島",mint);
    p.box(66,1552,3140,2,divider);
    p.label([NSString stringWithFormat:@"場景範圍    X  %.1f m       Y  %.1f m       Z  %.1f m",span.x,span.y,span.z],
            title,32,66,1612,whiteInk);
    p.label(@"正式靜態網格，未裁切。晶島、洞口與攝影機路徑以投影標記疊在外殼上。",body,30,3206,1612,muted,true);
    p.write(folder,@"Shell");
}

template<class T> NSString* base64(const std::vector<T>& data){
    NSData *buf=[NSData dataWithBytes:data.data() length:data.size()*sizeof(T)];
    return [buf base64EncodedStringWithOptions:0];
}
// 從片中四個機位投影完整網格，獨立於影片渲染及快取。
void apertureViews(const World& world,NSString* folder){
    struct Sample {int f,x,y;};
    constexpr Sample shots[]={{1260,28,0},{1440,0,0},{1720,119,116},{1860,10,71}};
    constexpr int width=280,height=160,scale=4,pitch=width*scale+20,pad=66;
    constexpr int row=738,top=346;
    Page page(2*pad+2*pitch-20,top+4*row+69,@"天窗    /    片中視角",@"04    /    APERTURE");
    page.label(@"A   岩層與裂口斷面",title,36,pad,265,whiteInk);
    page.label(@"B   直通天空的視線",title,36,pad+pitch,265,whiteInk);
    int r=0;
    for(auto [f,x0,y0]:shots)@autoreleasepool{
        const int margin=26,nx=4*width+2*margin,ny=4*height+2*margin;
        View cam=viewpoint(f/60.f);
        V center=pos(cam.eye),u=pos(cam.u),v=pos(cam.v),w=pos(cam.forward);
        float focus=1920/cam.u.w;
        T offset={1920.f-x0*4+margin,1080.f-y0*4+margin};
        auto view=[&](V p){
            V a=p-center;return V{simd::dot(a,u)*focus,-simd::dot(a,v)*focus,simd::dot(a,w)};
        };
        auto image=[&](V p){return V{p.x/p.z+offset.x,p.y/p.z+offset.y,-1/p.z};};
        Plane plane{u,v,w,0,0,float(nx)/(focus*simd::length(center-SKYLIGHT)),-1.e3f,0,nx,ny};
        Surface field(plane);
        int xMin=x0*4,yMin=y0*4;
        for(size_t t=0;t<world.indices.size();t+=3){
            const auto& verts=world.vertices;const auto& idx=world.indices;
            F p=verts[idx[t]].p;int k=int(p.w);
            V a=pos(p),b=pos(verts[idx[t+1]].p),c=pos(verts[idx[t+2]].p);
            V x=view(a),y=view(b),z=view(c);
            if(std::max({x.z,y.z,z.z})<.001f)continue;
            if(k>=kGem)k=kGem+int(world.gems[k-kGem].ez.w);
            if(std::min({x.z,y.z,z.z})>=.001f)field.face(image(x),image(y),image(z),k);
            else{
                V clip[4],p[3]={x,y,z};int n=0;
                for(int j=0;j<3;j++){
                    V u=p[j],v=p[(j+1)%3];
                    if(u.z>=.001f)clip[n++]=u;
                    if((u.z>=.001f)!=(v.z>=.001f))clip[n++]=mix(u,v,(.001f-u.z)/(v.z-u.z));
                }
                for(int j=2;j<n;j++)field.face(image(clip[0]),image(clip[j-1]),image(clip[j]),k);
            }
        }
        float minAngle=180,maxAngle=0;
        int visible=0;
        auto b=bitmap(width*4,height*4),c=bitmap(width*4,height*4);
        auto mid=static_cast<uint8_t*>(CGBitmapContextGetData(b));
        auto last=static_cast<uint8_t*>(CGBitmapContextGetData(c));
        for(int j=0;j<height*4;j++)for(int i=0;i<width*4;i++){
            // 依照 film.metal 的中心波段畸變取樣，不模擬像差和鏡頭散射。
            float dx=xMin+i+.5f-1920,dy=yMin+j+.5f-1080;
            float radius=(dx*dx+dy*dy)/(3840.f*3840.f);
            float sx=dx*(.9894f+.032f*radius),sy=dy*(.9894f+.039f*radius);
            int x=int(floorf(sx+offset.x)),y=int(floorf(sy+offset.y));
            if(x<0||x>=nx||y<0||y>=ny)throw std::runtime_error("Film crop outside lens margin");
            int q=y*nx+x;
            V full=field.shade(x,y);
            V sky=.31f*full;
            if(field.layer[q].kind<0){
                ++visible;
                full=V{154,199,221};sky=V{255,224,146};
                V dir=unit(w+u*(sx/focus)-v*(sy/focus));
                float angle=acosf(std::clamp(simd::dot(dir,SUN),-1.f,1.f))*180.f/kPi;
                minAngle=std::min(minAngle,angle);maxAngle=std::max(maxAngle,angle);
            }
            for(int k=0;k<3;k++){
                mid[k]=std::clamp(full[k],0.f,255.f);
                last[k]=std::clamp(sky[k],0.f,255.f);
            }
            mid+=4;last+=4;
        }
        int y=top+r*row;
        page.label([NSString stringWithFormat:@"F %04d   /   %05.2f s",f,f/60.],mono,30,pad,y-22,mint);
        if(visible)page.label([NSString stringWithFormat:@"天空與日心相隔 %.1f° – %.1f°",minAngle,maxAngle],
                              body,28,pad+460,y-22,muted);
        page.label([NSString stringWithFormat:@"天空占裁切畫面的 %.2f%%",100.*visible/(width*height*16.)],
                   body,28,pad+pitch,y-22,gold);
        int tile=0;
        for(auto ctx:{b,c}){
            auto im=CGBitmapContextCreateImage(ctx);
            CGContextSetInterpolationQuality(page.ctx,kCGInterpolationHigh);
            CGContextDrawImage(page.ctx,CGRectMake(pad+tile*pitch,page.H-y-height*scale,width*scale,height*scale),im);
            CGImageRelease(im);CGContextRelease(ctx);tile++;
        }
        r++;
    }
    page.box(pad,page.H-123,page.W-pad*2,2,divider);
    page.key(pad,page.H-55,gold,@"天空");page.key(pad+258,page.H-55,ochre,@"斷面");
    page.label(@"各機位均使用完整網格，省略景深、運動模糊、霧與光暈。",body,30,page.W-pad,page.H-55,muted,true);
    page.write(folder,@"Aperture");
}
void interactive(const Survey& s,const Aperture& mask,NSString *folder){
    Model model(s);
    auto xyz=[](V p){return @[@(p.x),@(p.y),@(p.z)];};
    NSMutableArray *rim=[NSMutableArray array],*paths=[NSMutableArray array];
    for(uint32_t i=0;i<s.w.roofMesh.segments;i++)[rim addObject:xyz(s.edge(true,i))];
    for(auto& r:s.rays)[paths addObject:@[xyz(r.above(22)),xyz(r.contact())]];
    auto data=@{@"origin":xyz(s.mouth),@"sun":xyz(SUN),@"paths":paths,@"rim":rim,
                @"base":xyz(s.hero),@"tip":xyz(s.tip),@"bounds":@[xyz(s.lo),xyz(s.hi)],
                @"roof":@[@(model.roof.first),@(model.roof.count)],@"crystal":@[@(model.crystal.first),@(model.crystal.count)],
                @"gaps":@[@(s.rays[0].clearance),@(s.rays[1].clearance),@(s.rays[2].clearance)],
                @"count":@(model.indices.size()),@"area":@(mask.area),@"lit":@(mask.fraction()),
                @"samples":@(mask.projected),@"exposed":@(mask.exposed),
                @"verts":base64(model.vertices),@"indices":base64(model.deltas()),@"track":base64(model.track)};
    NSData *json=[NSJSONSerialization dataWithJSONObject:data options:NSJSONWritingWithoutEscapingSlashes error:nil];
    auto page=[NSString stringWithContentsOfFile:@"scripts/crystal/survey.html" encoding:NSUTF8StringEncoding error:nil];
    if(!page||!json||![page containsString:@"__SCENE__"])throw std::runtime_error("Invalid survey template");
    page=[page stringByReplacingOccurrencesOfString:@"__SCENE__"
          withString:[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding]];
    auto file=[folder stringByAppendingPathComponent:@"Crystal-Depths-Survey.html"];
    if(![page writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil])
        throw std::runtime_error(file.UTF8String);
    fprintf(stderr,"%s  %zu triangles\n",file.UTF8String,model.indices.size()/3);
}
} // namespace

int main(int argc,char **argv){@autoreleasepool{
    try{
        if(argc>2)return 2;
        NSString* folder=argc>=2?@(argv[1]):@"output/crystal";
        World w;w.build();
        Survey s(w);
        auto mask=section(s,folder);inside(s,folder);outside(s,folder);paths(s,folder);
        apertureViews(w,folder);interactive(s,mask,folder);
    }catch(const std::exception& e){
        fprintf(stderr,"Survey failed: %s\n",e.what());return 1;
    }
    return 0;
}}
