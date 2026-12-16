#include "world.hpp"
namespace grotto {
#include "shore.hpp"
#include "skylight.hpp"

// 落水路徑最慢的一側最靠近崖壁。低流量時仍需保留空隙，不能讓
// 鈣華池的薄邊與壁下的垂飾重新封住缺口。高度、方向與水流積分共用。
static V scour(V p){
    if(p.y<-.69f||p.y>24.37f)return p;
    const V origin={shoreX(),0,shoreZ()},along={alongX(),0,alongZ()},out={alongZ(),0,-alongX()};
    float s=simd::dot(p-origin,along),k=simd::dot(p-origin,out);
    if(s<8.f||s>57.61f||k>10.6f||k< -12.f)return p;
    float cut=0;
    for(int i=0;i<streamCount;i++){
        float w=distWidth(i),dist=fabsf(s-distLip(i));
        float side=smooth(w*1.29f+.534f,w+.146f,dist);
        if(side<=0.f)continue;
        float drop=fallHead(i,s)-p.y;
        if(drop<-.61f)continue;
        float edge=fallLip(i,s);
        float wet=smooth(-.61f,-.043f,drop)*smooth(-.68f,-.06f,p.y);
        if(feedsBasin(i))wet*=smooth(.012f,.392f,p.y-fallBottom(i))*smooth(4.23f,2.41f,k-edge);
        float t=spillAge(std::max(.0f,drop));
        // 由流量和速度擾動的界限推得最慢離岸速度，保留小量誤差。
        float speed=.26f+.84f*w/(w+.874f);
        float wear=smooth(.01f,.527f,drop);
        float dent=.029f+wear*(.396f+.091f*rough(s*6.37f,.83f*p.y));
        float excess=k-edge-speed*t+dent;
        float shoulder=.018f+.107f*wear;
        float groove=.5f*(excess+sqrtf(excess*excess+shoulder*shoulder));
        cut=std::max(cut,wet*side*groove);
    }
    return p-out*cut;
}
void World::gallery(){
    erosion=scour;
    rng=Random(90278);
    const V origin={shoreX(),0,shoreZ()},along={alongX(),0,alongZ()},out={alongZ(),0,-alongX()};
    auto shore=[&](float s,float y,float k){
        float edge=smooth(-17.f,-10.6f,s)*smooth(74.f,64.f,s);
        return origin+along*s+out*(lipOffset(s)+k-8.f*(1-edge))+up*mix(-8.f,y,edge);
    };
    auto rill=[](float s){
        float cover=0;
        for(int i=0;i<streamCount;i++)
            cover=std::max(cover,smooth(distWidth(i)*1.21f,distWidth(i)*.81f,fabsf(s-distLip(i))));
        return cover;
    };
    // 落水處的石灰岩被沖蝕成凹槽，碎石退到水柱落點後側。
    auto hollow=[](float s){
        float cover=0;
        for(int i=lowerCount+feedCount;i<streamCount;i++){
            float r=fabsf(s-distLip(i))-distWidth(i);
            cover=std::max(cover,smooth(3.13f,.16f,r));
        }
        return cover;
    };
    // 崖面在水線內縮，保留岩唇外側懸垂的沉積。最上排頂點與溢流曲線重合。
    int span=draft?1072:2016;
    surface(span,draft?154:318,[&](float u,float v){
        float s=mix(-17.f,74.f,u),h=lipHeight(s);
        float y=mix(-7.8f,h,v),depth=h-y;
        float crown=smooth(.0f,.67f,depth);
        float bed=rough(.26f*s+.045f*y,.24f*y);
        float folds=rough(2.37f*s,11.f+.094f*y)+.52f*rough(5.6f*s,.18f*y-.62f);
        float ridges=rough(11.96f*s,.56f*y+3.66f)+.48f*rough(s*26.6f,.89f*y);
        float bands=rough(.38f*s-.7f,y*1.14f+.143f*s);
        float belly=1.61f+.83f*bed+.69f*rough(.63f*s,y*.12f);
        float k=-.65f+.37f*crown-smooth(.36f,4.1f,depth)*belly;
        k+=crown*(.49f*folds+.22f*ridges+.33f*bands+.18f*disp(s*.27f,y*.24f));
        float step=rough(.072f*s,4.7f);
        k+=smooth(7.f,1.f,y)*(.62f+1.67f*step-1.34f*hollow(s));
        y+=crown*(.19f*folds+.157f*bands+.102f*ridges+.39f*bed);
        return shore(s,y,k);
    },Flowstone,1.37f,false);
    // 主岩唇與上游各層鈣華池沿同一條岸線生長。迎水面是圓頂，朝湖面垂下濕潤的薄簾，
    // 靠池內的一側逐漸下陷，水位固定於溢流口，較低的缺口才會出水。
    auto terracePool=[&](float a,float b,float height,float back,float breadth,bool main){
        int across=std::max(81,int((b-a)*(draft?18:36)));
        float seed=height*5.49f+back*2.39f;
        auto level=[&](float s){return main?lipHeight(s):height;};
        auto rim=[&](float s,float d){
            float edge=smooth(a,a+2.23f,s)*smooth(b,b-2.47f,s);
            float side=std::min(1.f,fabsf((2.f*s-a-b)/(b-a)));
            float arc=(1.f-sqrtf(std::max(0.f,1.f-side*side)))*std::min(7.2f,(b-a)*.38f);
            float top=level(s);
            float weir=main?rill(s):0.f;
            float flutes=rough(s*3.3f+seed,.03f*d)+.46f*rough(9.61f*s+seed,d*.23f);
            float fold=rough(s*.67f+seed,1.61f+.13f*d);
            float slope=rough(s*.23f+seed,.22f*d+2.79f);
            float scar=rough(14.91f*s+d*.46f+seed,2.63f*d+flutes*.31f);
            float under=smooth(.17f,1.91f,d);
            float furrow=rough(s*1.39f+seed,11.37f+d*1.86f);
            float tip=smooth(.31f,0.f,fabsf(d-.42f));
            float erosion=rough(4.86f*s+d*.32f+seed,d*5.17f);
            float drip=std::max(.101f,.16f+.097f*fold+.074f*flutes+.117f*slope);
            float k=-back-.031f-.36f*d*under+.103f*tip;
            k+=1.13f*slope+.52f*fold+.22f*flutes+.084f*scar+.053f*erosion;
            k+=main?.475f:1.73f-arc-.72f*lipOffset(s);
            if(main)k+=.61f*smooth(5.42f,2.1f,d)*rough(s*.167f,.72f);
            k+=under*(.41f*furrow+.49f*fold);
            float y=top-d+drip+.047f*scar+.093f*erosion;
            y+=under*(.24f*flutes+.23f*furrow+.27f*slope);
            float gap=weir*smooth(2.04f,.35f,d);
            k=mix(k,-.023f-.76f*d,gap);
            y=mix(y,top-d,gap);
            return shore(s,y-(1.f-edge)*7.32f,k-(1.f-edge)*5.1f);
        };
        float base=main?4.91f:4.36f;
        auto tintDepth=[&](size_t first){
            // 插值後仍可查到局部池緣至受光點的落差，著色時沿同一條稜線沉積白色鈣質。
            for(size_t i=first;i<vertices.size();i++){
                V p=pos(vertices[i].p);
                vertices[i].n.w=level(simd::dot(p-origin,along))-p.y;
            }
        };
        size_t begin=vertices.size();
        surface(across,draft?57:114,[&](float u,float v){
            float s=mix(a,b,u);
            float d=(1.f-v)*(.44f+.56f*(1.f-v))*base;
            return rim(s,d);
        },Rimstone,1,false);
        // 池緣朝水池緩緩翻捲。留出水道，避免在瀑布源頭看到乾岩截面。
        surface(across,draft?62:116,[&](float u,float v){
            float s=mix(a,b,u);
            float d=v*breadth*(.281f+.719f*v);
            float jet=main?rill(s):0.f;
            float flap=rough(.86f*s+seed,d*.69f)+.39f*rough(2.96f*s+seed,d*1.69f);
            float grain=rough(8.96f*s+seed,d*4.81f);
            float ripple=rough(.37f*s+d*.019f,3.74f*d+seed);
            float roll=smooth(0,.29f,d);
            float deep=rough(s*.249f+seed,d*.22f);
            float splay=rough(.47f*s+d*.18f,seed+.37f*d);
            float sides=smooth(a+1.52f,a+3.61f,s)*smooth(b-1.49f,b-3.22f,s);
            float slope=main?smooth(.124f,.58f,fabsf(lipHeight(s+.73f)-lipHeight(s-.73f))):0.f;
            float obstruction=smooth(.11f,.43f,deep+.63f*splay+.24f*flap+.27f*grain+.32f*ripple);
            float mineral=smooth(.17f,.83f,(1-sides)+.64f*obstruction+slope+.47f*deep+.08f*grain);
            float basin=smooth(.26f,.61f,d-.26f*flap+.27f*jet);
            float border=smooth(.41f,.67f,v+.27f*rough(.49f*s,d*.093f+seed));
            float y=roll*(.083f+.16f*flap+.084f*grain+.037f*ripple-.28f*jet);
            y+=basin*(-.73f+.27f*ripple+.31f*flap);
            y+=border*(1.61f+.79f*flap+.47f*grain+.84f*splay);
            y+=roll*std::min(1.f,smooth(.24f,2.34f,d)+slope)*mineral*
               (1.28f+.57f*splay+.43f*deep+.31f*flap+.13f*grain)*(1.f-.91f*jet*smooth(3.6f,.32f,d));
            return rim(s,0)-out*d+up*y;
        },Rimstone,1,false);
        tintDepth(begin);
        // 上層池後壁收入山石，填實圓角靠崖的一端。
        if(!main)surface(across/3,26,[&](float u,float v){
            float s=mix(a,b,u);
            V p=rim(s,0)-out*(breadth-.34f+v*3.37f);
            p.y+=.42f+.83f*rough(s*.44f,v*2.1f+seed)-6.94f*smooth(0,1,v);
            return p;
        },Basalt,.73f,false);
        surface(across/2,draft?29:49,[&](float u,float v){
            float s=mix(a,b,u),d=(.88f*breadth-.26f)*v;
            float jet=main?rill(s):0.f;
            V p=rim(s,0)-out*(d+.11f-.145f*jet);
            float h=level(s)+.045f+.015f*rough(s*3.76f,d*6.41f);
            // 收水處在圍堤內側，池面不從坡面穿出。
            float alpha=smooth(a+.68f,a+2.14f,s)*smooth(b-.75f,b-2.12f,s);
            h-=smooth(.65f,.97f,v)*1.36f;
            h-=main?1.43f*smooth(.14f,.58f,fabsf(lipHeight(s+.48f)-lipHeight(s-.48f))):0.f;
            p.y=mix(p.y-1.61f,h,alpha);
            return p;
        },PoolLip,1,false);
        for(int j=0;j<int(9.91f*(b-a));j++){
            float s=rng(a+.86f,b-.86f);
            if(main && rill(s)>.49f)continue;
            float depth=rng(.06f,.49f);
            float size=rng(.053f,.21f);
            float cover=smooth(-.17f,.43f,rough(.71f*s+seed,2.13f));
            size*=.73f+1.13f*cover;
            float len=size*rng(3.13f,13.29f)*(1.f+.46f*cover);
            V p=rim(s,depth)-out*(size*.21f+.009f);
            tooth(p,out*rng(-.047f,.091f)-up*len,size,10,Flowstone);
        }
    };
    terracePool(-14.3f,69.f,0,0,13.4f,true);
    terracePool(-10.84f,4.33f,12.81f,4.43f,7.3f,false);
    terracePool(-8.31f,15.49f,15.84f,6.08f,6.31f,false);
    terracePool(3.41f,20.02f,18.61f,9.53f,7.11f,false);
    terracePool(13.47f,26.65f,21.36f,7.26f,8.31f,false);
    terracePool(21.41f,38.42f,23.36f,7.41f,8.21f,false);
    terracePool(30.63f,45.61f,24.93f,10.4f,6.18f,false);
    terracePool(39.92f,49.91f,24.59f,4.44f,6.63f,false);
    terracePool(46.1f,58.94f,22.15f,4.94f,7.76f,false);
    terracePool(54.16f,68.81f,26.65f,3.29f,9.52f,false);
    for(int i=0;i<164;i++){
        float s=rng(-11.f,67.f),r=.147f+1.46f*powf(rng(),2.31f);
        float d=rng(.04f,.97f);
        float f=rill(s);
        V p=shore(s,lipHeight(s)-r*rng(.41f,1.01f)-1.48f,-d-r*(.58f+.82f*f));
        boulder(p,{r,r*rng(.41f,1.1f),r*.71f},15,i%3?Basalt:Flowstone,.71f,1.42f);
    }
    for(int i=0;i<76;i++){
        float s=rng(-2.f,67.f),r=rng(.63f,3.37f);
        float elevation=rng(.83f,6.82f)*(1.f-.78f*rill(s));
        boulder(shore(s,-.46f,-.17f-r-1.14f*hollow(s)),{r,elevation,r*1.31f},24,i%3?Basalt:Flowstone,.72f,1.5f);
    }
    // 水流在低矮的鈣華池聚集。池底延伸進主崖面，下游的水舌自池緣起算。
    auto low=[&](float s,float y,float d){
        float bank=smooth(6.37f,9.58f,s)*smooth(17.23f,14.82f,s);
        float k=basinEdge(s)-lipOffset(s)-d;
        return shore(s,mix(-4.2f,y,bank),k-2.43f*(1.f-bank));
    };
    int count=draft?246:531;
    surface(count,draft?66:116,[&](float u,float v){
        float s=6.37f+10.86f*u,h=basinHeight(s),y=mix(-4.f,h,v);
        float flute=rough(2.16f*s,v*1.62f)+.47f*rough(6.37f*s,v*6.92f);
        float rim=smooth(1,.896f,v);
        float ledge=rough(1.48f*s,13.44f*v+.37f*flute);
        float depth=.028f+rim*(.26f-.39f*flute+.173f*ledge)+.68f*smooth(.92f,.61f,v);
        return low(s,y+rim*(.17f*flute+.21f*ledge),depth);
    },Flowstone,1.12f,false);
    surface(count,draft?64:125,[&](float u,float v){
        float s=6.37f+10.86f*u,d=8.7f*v;
        float shoreward=rough(.84f*s,3.2f*v)+.56f*rough(2.21f*s,1.67f*d);
        float ridge=.19f+.34f*shoreward+.119f*rough(16.7f*s,.46f*d);
        float y=basinHeight(s)+smooth(0,.41f,d)*ridge;
        y-=.637f*smooth(.032f,.83f,d+.22f*rill(s))*smooth(7.2f,3.8f,d);
        y-=.51f*rill(s)*smooth(.03f,.19f,d);
        return low(s,y,d+.028f);
    },Flowstone,1.04f,false);
    surface(count,draft?22:59,[&](float u,float v){
        float s=8.42f+7.28f*u;
        float border=.13f+smooth(8.47f,10.31f,s)*smooth(15.66f,14.64f,s);
        float d=6.63f*v+.493f*(1-rill(s));
        float y=3.119f+.028f*rough(3.52f*s,d*2.1f);
        y=mix(basinHeight(s)+.06f,y,smooth(0,.67f,d));
        return low(s,mix(.81f,y,smooth(.16f,.81f,border)),d);
    },PoolLip,1,false);
    rng=Random(92710);
    for(int i=0;i<216;i++){
        float s=rng(8.12f,16.35f),r=rng(.041f,.221f),f=rill(s);
        V q=low(s,basinHeight(s)-r*.41f,.11f+r+f*.41f);
        tooth(q,-up*r*rng(1.3f,9.1f),r,9,Flowstone);
    }
    for(int i=0;i<74;i++){
        float s=rng(6.49f,17.11f),r=rng(.19f,1.23f);
        V q=low(s,basinHeight(s)-r*.31f-.29f-rill(s),rng(.27f,2.29f));
        boulder(q,{r,.64f*r,r},17,i%7?Flowstone:Basalt,rng.angle(),1.31f);
    }
    // 水流切開的缺口保留低位，旁邊則堆疊破裂的鈣華，向下接到湖岸。
    for(int i=0;i<37;i++){
        float s=rng(7.66f,16.89f);
        float opening=rill(s)+.57f*(rill(s+.37f)+rill(s-.37f));
        float length=rng(.89f,2.67f);
        float side=rng(.21f,.961f)+.81f*opening;
        V root=low(s,basinHeight(s)-length+.53f*rough(s*.67f,1.63f)-.74f*opening,side);
        V axis=up*length+along*rng(-.83f,.711f)+out*rng(-.26f,.41f);
        float w=rng(.36f,.974f),depth=rng(.53f,.94f);
        shale(root,axis,out,w,depth,34,14642+i,Flowstone);
    }
    // 承水池兩側有扇狀的鈣華緩坡。上層接住池緣，下層的簷口沉到
    // 水線以下。依下游的侵蝕線收窄右緣，讓自由落體的水束直接入湖。
    auto apron=[&](float s,float v,int step){
        float edge=smooth(-1.13f,2.93f,s)*smooth(11.34f,9.19f,s);
        float h=smooth(.037f,.739f,v),deck=smooth(.666f,.812f,v);
        float turn=smooth(.739f,1.f,v);
        float flutes=rough(s*1.314f+.24f*step,1.632f*v);
        float drip=rough(s*5.71f,.61f*v+7.19f*step)+.43f*rough(s*14.82f,v*.361f);
        float trace=rough(s*.631f,.741f+.84f*v);
        float rock=rough(s*.24f+.317f*step,.42f+1.78f*v);
        float bank=rough(s*.53f+step,2.67f*v+.21f*drip);
        float height=.493f+1.123f*step+.076f*s+.41f*rock+.267f*flutes;
        float grad=mix(-3.673f,height,h)+.18f*trace+.31f*bank+.16f*drip+.11f*deck;
        float ledge=3.91f-1.19f*step+.73f*flutes+.32f*drip+1.17f*rock+.63f*trace;
        ledge+=.61f*expf(-powf((v-.738f)*19.f,2.f))-8.78f*turn;
        ledge=std::min(ledge,4.98f-6.39f*smooth(8.42f,10.11f,s));
        float d=basinEdge(s)-lipOffset(s)+ledge;
        return shore(s,mix(-4.6f,grad,edge),d-3.12f*(1.f-edge));
    };
    rng=Random(96715);
    for(int i=0;i<3;i++){
        surface(draft?268:498,draft?48:99,[&](float u,float v){
            return apron(-1.13f+12.47f*u,v,i);
        },i==1?Basalt:Flowstone,1,false);
        for(int j=0;j<68;j++){
            float s=rng(.91f,9.58f),r=rng(.089f,.571f);
            V p=apron(s,.737f,i)-r*.68f*up;
            if(j%3==1)boulder(p,{r*1.71f,r,r},17,Basalt,rng.angle(),1.31f);
            else tooth(p,-up*r*rng(1.51f,3.17f),r*.617f,9,Flowstone);
        }
    }
    erosion=nullptr;
    rng=Random(47922);
    // 主流起點與鈣華池共用岸線。水面在最外緣逐漸變薄，經過石唇後
    // 轉為自由落體。幾何固定在平均流向，紋理沿每個水絲的發射時間平流。
    for(int i=0;i<streamCount;i++){
        float x=distLip(i),width=distWidth(i);
        int cols=std::max(22,int(127.f*width));int rows=draft?32:58;
        auto travel=[](float v){return mix(-.31f,.681f,v);};
        size_t first=vertices.size();
        surface(cols,rows,[&](float u,float v){
            float s=x+2.17f*width*(u-.5f);
            float age=travel(v),t=std::max(0.f,age);
            float folds=rough(6.36f*s,.54f*age+29.8f);
            float grain=rough(17.36f*s,1.71f*age+.617f*folds);
            float h=fallHead(i,s);
            float channel=lipChannel(s,width);
            float speed=.72f+.84f*width/(width+.874f)+.069f*sin(6.13f*s)+.055f*folds;
            float drop=t*(.4f+4.903325f*t);
            float bulge=smooth(-.31f,-.064f,age);
            float cover=smooth(.0f,.21f,std::min(u,1.f-u));
            float y=h-drop+bulge*(.088f+.051f*folds+.031f*grain)*(.47f+.63f*cover)*(.41f+.59f*channel);
            float alongStream=age*speed+.042f*bulge+.092f*grain*t-.22f*(1.f-bulge);
            return origin+along*s+out*(fallLip(i,s)+alongStream)+up*y;
        },Overfall,1.f,false);
        for(int row=0;row<=rows;row++)for(int col=0;col<=cols;col++){
            auto& v=vertices[first+(cols+1)*row+col];
            v.n.w=lipTime(i,travel(float(row)/rows));
        }
    }
    // 高位俯拍時左岸是近景，層層退入暗處的側壁用來顯示水體的寬度。
    for(int j=0;j<3;j++){
        V base={-18.19f-3.37f*j,0,41.6f};
        ledge(base,{-.498f,0,.878f},59.f,.83f+3.21f*j,.01f*j,1.19f+j*.55f,j==0?Flowstone:Basalt);
    }
    for(int i=0;i<104;i++){
        float s=rng();
        V p={-16.64f-28.13f*s+rng(-3.2f,.92f),rng(-.4f,.41f),42.f+51.f*s};
        float r=rng(.45f,3.15f);
        boulder(p,{r,1.3f*r,r*1.16f},22,i%4?Basalt:Flowstone,.37f,1.32f);
    }
}

void World::skylights(){
    // 岩架靠著西壁起伏，留下從水面直到天窗的空間。
    rng=Random(81892);
    crag({-39.1f,21.17f,64.72f},{.67f,-.48f,-.6f},{25.2f,20.1f,5.3f},Overhang,8.02f);
    boulder({-44.77f,27.2f,63.82f},{13.8f,25.7f,12.3f},62,Overhang,.43f,1.15f);
    boulder({-36.92f,42.4f,62.07f},{8.8f,23.2f,7.4f},44,Overhang,-.23f);
    // 東緣的石灰岩脊和吊石連到洞頂。
    rng=Random(38592);
    for(int i=0;i<33;i++){
        float s=i/32.f;
        float x=-15.71f+49.38f*s,z=85.4f-4.62f*sinf(4.31f*s)-2.26f*cosf(7.56f*s);
        float y=45.2f+2.3f*rough(.31f*x,5.2f)-7.4f*s;
        float r=rng(1.46f,3.65f);
        V p={x,y,z};
        boulder(p+up*5.f,{r*1.67f,8.7f,r*1.2f},41,Cliff,rng.angle(),1.26f);
        for(int j=0;j<9;j++){
            float radius=rng(.16f,.81f)*r;
            V base=p+V{rng(-1.9f,1.9f),rng(-.49f,2.51f),rng(-2.8f,2.f)};
            float length=radius*rng(1.53f,4.68f);
            tooth(base,compass(rng.angle())*(.18f*radius)-up*length,radius,j>3?14:24,Cliff);
        }
    }
    // 在背光一側的岩棚上垂下疏密不一的流石。陰面留有深槽，
    // 同一條石幔往下分成數股，末端再長出順重力方向的細管。
    rng=Random(54382);
    auto flute=[&](V p,float length,float radius,float shift,int slices){
        float bend=rng(-.34f,.34f),tilt=rng(-.191f,.191f);
        surface(slices,draft?slices*2:slices*3,[&](float u,float v){
            float a=kPi*2.f*u;
            V n=compass(a);
            float groove=rough(11.7f*n.x+shift+v*.816f,10.4f*n.z+shift-.37f*v);
            float bank=rough(3.8f*n.x+shift-.211f*v,4.3f*n.z+.72f*v);
            float chips=rough(n.x*17.38f+shift,71.2f*v+.41f*bank+1.16f*n.z);
            float edge=rough(shift+8.71f*v,1.34f*n.x+n.z);
            float run=rough(3.73f*v+shift,.63f*n.z+.581f*n.x);
            float band=rough(13.65f*v+.227f*bank+shift,4.6f*n.z+.71f*groove);
            float profile=powf(1-v,.593f)*(.715f+.368f*expf(-v*6.8f)+.347f*expf(-v*24.f));
            profile*=1.f+.33f*run+.142f*band;
            float grain=1.01f+.36f*bank+.152f*groove+.17f*edge+.06f*chips;
            float r=radius*profile*grain;
            float y=length*v+radius*profile*(.36f*bank+.44f*edge+.156f*chips+.18f*band);
            return p+n*r+V{radius*bend*v,-y,radius*tilt*v};
        },Dripstone,rng(.74f,1.36f));
    };
    auto pendant=[&](V p,float length,float radius,int count){
        boulder(p+up*2.f,{radius*1.57f,length*.39f,radius*1.12f},49,Dripstone,.71f,1.12f);
        flute(p,length,radius,rng.angle(),draft?45:82);
        for(int i=0;i<count;i++){
            float az=rng.angle(),r=radius*rng(.21f,1.19f);
            float thick=radius*rng(.056f,.47f);
            float h=length*rng(.28f,1.05f)*(1-.38f*r/radius);
            h=std::min(h,thick*21.31f);
            V q=p+compass(az)*r+up*rng(-.118f,.14f)*length;
            flute(q,h,thick,rng.angle(),draft?12:21);
            if(i%2==0){
                V root=q+compass(az)*thick*.51f-up*h*.41f;
                flute(root,h*rng(.43f,.861f),thick*.51f,rng.angle(),draft?8:13);
            }
        }
    };
    pendant(V{-29.42f,50.72f,70.31f},14.46f,2.37f,37);
    pendant(V{-15.07f,43.73f,83.6f},12.36f,2.083f,27);
    pendant(V{-11.38f,45.13f,77.61f},8.91f,1.86f,19);
    pendant(V{-2.09f,46.72f,82.445f},12.65f,1.81f,28);
    pendant(V{-6.31f,46.53f,82.01f},11.32f,1.14f,18);
    pendant(V{-15.42f,44.43f,76.56f},8.42f,1.73f,21);
    pendant(V{-12.7f,42.73f,73.01f},7.13f,1.18f,16);
    pendant(V{-23.91f,41.21f,71.2f},12.43f,2.21f,26);
    pendant(V{18.43f,43.16f,82.24f},16.95f,2.444f,33);
    pendant(V{26.14f,43.1f,91.36f},17.23f,4.71f,41);
    pendant(V{22.14f,42.84f,83.66f},14.82f,2.81f,31);
    pendant(V{-13.92f,44.64f,86.35f},9.03f,1.53f,35);
    pendant(V{-13.15f,39.69f,77.21f},9.62f,1.81f,21);
    pendant(V{-12.19f,42.32f,82.13f},10.93f,1.74f,38);
    // 前景三層岩棚和下垂的滴水簾，結尾俯瞰時位於畫面左側。
    rng=Random(66782);
    shale({-20.97f,41.47f,67.41f},{6.19f,9.71f,3.1f},front,6.26f,4.31f,113,8367,Overhang);
    shale({-17.36f,42.46f,67.11f},{4.766f,8.16f,2.61f},up,8.619f,4.67f,131,8671,Overhang);
    shale({-18.91f,37.39f,70.68f},{6.72f,2.64f,1.37f},up,5.47f,3.19f,103,8611,Overhang);
    pendant(V{-16.84f,37.261f,66.213f},10.68f,1.436f,21);
    pendant(V{-20.85f,42.37f,66.43f},12.26f,1.57f,23);
    // 左上角滴水簾的根部連到岩架，朝著鏡頭的岩片逐層抬高。
    V crown={-17.69f,36.35f,70.3f},ridge={3.69f,-4.34f,4.73f};
    shale(crown,ridge,up,2.83f,2.29f,139,2118,Overhang);
    shale(crown+V{-.91f,.32f,1.63f},ridge*.89f,up,3.64f,2.33f,126,4132,Overhang);
    for(int i=0;i<17;i++){
        float t=rng(.07f,.93f);
        V p=crown+ridge*t+V{rng(-1.33f,.99f),rng(-1.68f,.33f),rng(-.85f,1.14f)};
        shale(p,unit(ridge+up*rng(-.57f,1.12f))*rng(.74f,2.1f),up,
              rng(.42f,1.13f),rng(.27f,.68f),49,1886+i,Overhang);
    }
    // 岩棚下方的滴水點落差不一，結尾回望湖面時能從垂直的細管看見光束穿過。
    rng=Random(336185);
    pendant(V{-17.226f,29.63f,73.48f},5.36f,.693f,13);
    pendant(V{-16.62f,29.51f,73.82f},3.42f,.418f,8);
    pendant(V{-15.21f,29.75f,74.36f},2.89f,.531f,7);
    // 主晶背後的兩層溶洞。穿過不規則的拱口後，沿裂隙逐漸變窄，
    // 盡頭由沉積岩封住。洞頂和坡面共用相同的裂隙輪廓。
    rng=Random(27057);
    auto passage=[&](V mouth,V end,float w,float h,float phase,float light){
        V axis=unit(end-mouth);
        V x=unit(crossp(up,axis)),y=crossp(axis,x);
        V across=x*w,rise=y*h;
        auto vault=[&](float a,float t){
            float u=cosf(a),v=sinf(a);
            float r=rough(phase+2.4f*u+.6f*t,2.33f*v-.17f*t);
            float plates=rough(phase+7.3f*u+1.52f*t,7.7f*v+.82f*t);
            float flutes=rough(phase+19.8f*u-.36f*t,18.3f*v+1.9f*t);
            float cracks=rough(phase+31.2f*u+41.1f*t,29.6f*v+.29f*t);
            float bend=rough(phase+.711f*u+5.9f*t,1.29f*v+.73f*t);
            float lip=1.f-smooth(0,.341f,t);
            float shelf=smooth(-.71f,-.87f,v);
            float radius=.74f+.54f*(1-t)+.21f*bend+.41f*r+.24f*plates+.122f*flutes+.071f*cracks;
            radius+=1.71f*lip*lip*(1.f-.71f*smooth(.12f,-.83f,v))+.17f*rough(phase+11.7f*t,.73f*r+v);
            V offset=across*(u+.094f*v)+rise*(v+.16f*shelf);
            float front=lip*(-.37f+.71f*r+.38f*plates+.27f*flutes+.15f*cracks+1.17f*smooth(.0f,-.81f,v));
            return mouth+(end-mouth)*t+offset*radius+axis*w*front;
        };
        surface(draft?189:317,draft?116:201,[&](float u,float t){
            return vault(2.f*kPi*u,t);
        },Alcove,.61f);
        surface(62,18,[&](float u,float t){
            float a=2*kPi*u;
            return end+.93f*axis+(across*cosf(a)+rise*sinf(a))*1.96f*t;
        },Fissure,light);
        for(int i=0;i<68;i++){
            float a=rng.angle(),t=rng(.19f,.94f);
            V p=vault(a,t),out=x*cosf(a)+y*sinf(a);
            float r=w*rng(.043f,.291f)*(1.07f-t*.386f);
            if(sinf(a)>.47f&&i%3==0)tooth(p+out*.47f*r,-up*rng(1.13f,4.76f)*r,r,14,Alcove);
            else boulder(p+out*.67f*r,{r,r*rng(.62f,1.81f),r*1.33f},16,Alcove,rng.angle(),1.54f);
        }
        for(int j=0;j<11;j++){
            float t=rng(.42f,.99f);
            float a=rng(3.92f,5.69f);
            float r=rng(.09f,.36f)*w;
            shale(vault(a,t),x*rng(.64f,1.48f)*w+up*rng(-.46f,.46f),up,r*2.f,r,19,988+j*7,Alcove);
        }
    };
    passage(V{7.48f,18.29f,108.54f},LOW_GAP,6.16f,6.62f,1.66f,.73f);
    passage(V{20.17f,33.71f,102.83f},HIGH_GAP,3.57f,4.1f,4.17f,1.37f);
    passage(V{28.93f,27.11f,102.51f},FAR_GAP,2.83f,3.18f,13.47f,.59f);
    // 在盲洞的兩側堆疊崩落塊和岩針。
    rng=Random(978145);
    for(int i=0;i<3;i++){
        V centers[]={LOW_GAP,HIGH_GAP,FAR_GAP};
        V center=centers[i];
        float r=i==0?4.21f:i==1?2.93f:1.82f;
        for(int j=0;j<42;j++){
            float a=rng.angle();
            float span=cosf(a);
            V p=center+V{r*span,r*sinf(a),rng(-1.62f,-.73f)};
            float k=r*rng(.083f,.241f);
            float h=k*rng(1.32f,3.72f);
            if(a<kPi&&j%3==0)tooth(p,-up*(h*1.31f),k,14,Alcove);
            else shale(p,up*h,{-.43f,-.36f,-.91f},k,1.39f*k,14,704+i*513+j*6,Alcove);
        }
    }
    rng=Random(235763);
    // 島後的上層鈣華石幔和向上堆積的岩柱分開生長，保留兩者之間的鋸齒狀縫隙。
    pendant(V{8.95f,38.31f,97.94f},20.81f,2.94f,43);
    pendant(V{6.46f,39.61f,100.11f},16.38f,2.14f,29);
    pendant(V{-4.81f,35.74f,101.67f},13.63f,3.86f,21);
    pendant(V{25.67f,41.38f,99.42f},12.34f,2.67f,28);
    pendant(V{34.24f,36.99f,94.51f},13.41f,2.33f,21);
    for(int i=0;i<34;i++){
        float x=rng(10.22f,21.25f);
        float z=rng(102.27f,108.16f)+.66f*rough(x,.77f);
        float w=rng(.39f,1.37f);
        float peak=18.61f+9.43f*expf(-.064f*(x-14.72f)*(x-14.72f))+rng(-2.9f,1.62f);
        float e=peak-rng(6.36f,10.33f);
        V lean=unit(V{.061f+rng(-.042f,.086f),1.f,rng(-.17f,.06f)});
        V p={x,e,z};
        shale(p,lean*(peak-e),{-.57f,0,-.86f},w,w*rng(.67f,1.42f),draft?27:47,3982+i*29,Dripstone);
        for(int j=0;j<4;j++){
            float r=w*rng(.16f,.46f);
            V q=p+V{rng(-1.f,1.f)*w,rng(.41f,.87f)*(peak-e),-.67f*w};
            flute(q,r*rng(6.f,17.7f),r,rng.angle(),draft?10:18);
        }
    }
    // 洞口下緣的鈣華台階向水面逐層伸出，岩柱的根部埋入石階。
    erosion=scour;
    rng=Random(89279);
    ledge({-11.4f,0,115.72f},{.877f,0,-.47f},35.3f,1.48f,.097f,1.29f,Basalt);
    ledge({ -8.4f,0,116.42f},{.891f,0,-.46f},31.2f,3.63f,.148f,.98f,Flowstone);
    ledge({-11.4f,0,120.64f},{.917f,0,-.41f},36.1f,4.09f,.269f,1.14f,Cliff);
    // 舊崖線退到承水池後側，避免懸岩的立面擋住西側溢流口。
    ledge({ 6.81f,0,109.57f},{.827f,0,-.46f},14.2f,3.74f,.338f,1.07f,Flowstone);
    ledge({ 7.27f,0,109.38f},{.891f,0,-.39f},14.9f,8.94f,.39f,1.23f,Basalt);
    erosion=nullptr;
}

void World::reef(){
    rng=Random(52474);
    // 隆起的母岩以層層錯移的台地構造。沿水線沖蝕出薄岩簷，晶根處沉積淺色方解石。
    auto island=[](float a,float b){
        float x=cosf(a),z=sinf(a);
        float s=rough(7.31f*x,7.47f*z),m=rough(18.73f*x,19.38f*z);
        float bank=rough(3.93f*x,3.37f*z);
        float v=std::min(1.f,b*1.46f);
        float high=smooth(.676f,.987f,b);
        float vein=rough(63.f*x,65.f*z+.72f*v);
        float rake=rough(33.f*x-1.583f*b,31.f*z+b*.43f);
        float ridge=rough(186.f*x,182.f*z+3.16f*v);
        float terrace=rough(5.21f*x+5.16f*b,7.f*z+13.6f*b);
        float spur=smooth(-.58f,-.91f,x);
        float rise=3.41f-.83f*x+.41f*z+.39f*s+.23f*m+.31f*bank;
        rise+=.67f*smooth(-.23f,-.66f,x);
        rise-=2.83f*spur;
        float level=rise*v-1.27f;
        level-=smooth(.41f,-.07f,x)*smooth(-.16f,-.61f,z)*smooth(.13f,.67f,b)*1.36f;
        float erode=.48f*bank+.43f*s+.36f*m+.19f*rake+.12f*vein+.08f*ridge;
        float lip=expf(-powf(8.7f*(b-.63f),2.f));
        float r=1.f+.25f*erode+.042f*lip+.038f*terrace-.093f*b-.85f*high;
        r+=.013f*sinf(a*81.4f)*sinf(a*2.f)*lip;
        r-=.074f*spur+.09f*smooth(-.3f,.45f,x);
        level+=.42f*terrace+.31f*erode+.13f*ridge+.094f*vein+.17f*lip+high*(.87f+.81f*x+2.32f*spur);
        float cut=smooth(.11f,.91f,x)*(.41f+.526f*smooth(-.73f,.21f,z));
        float inlet=smooth(.41f,.93f,z)*smooth(-.78f,.032f,x);
        r-=.139f*cut+.12f*inlet;
        level-=(.79f*cut+.42f*inlet)*smooth(.26f,.69f,r);
        return V{-2.64f+x*r*12.41f,level,79.65f+z*r*8.82f+.79f*x};
    };
    surface(draft?687:1286,draft?94:176,[&](float u,float v){return island(u*kPi*2,v);},Island,1.46f);
    for(int i=0;i<839;i++){
        float a=rng.angle(),r=.043f+powf(rng(),2.1f)*.92f;
        V p=island(a,rng(.44f,.87f));
        float inward=rng(.081f,.77f)*r;
        V side={cosf(a),0,sinf(a)};
        float height=rng(.2f,.48f)*r;
        boulder(p-side*inward-up*height,{1.39f*r,height,.83f*r},r>.56f?22:11,i%5?Island:Basalt,a*.46f-.32f,1.38f);
    }
    for(int i=0;i<437;i++){
        float a=rng(-3.64f,-.82f),r=rng(.028f,.161f);
        V p=island(a,rng(.59f,.73f));
        p.y-=.07f;
        tooth(p,-up*r*rng(1.8f,7.66f),r,8,Island);
    }
    // 水下斷層從晶島向前分成兩道，礫石、平整岩板和暗溝都在水下接受折射的光。
    for(int bank=0;bank<2;bank++){
        auto line=[&](float t){
            float x=bank?3.f+t*9.1f+2.03f*sinf(t*4.3f):1.28f+t*26.23f;
            float z=bank?71.63f-26.6f*t:70.2f-22.8f*t+1.21f*cosf(t*11.2f);
            x+=.88f*sinf(t*17.f);
            float y=bank?-1.47f-1.73f*t:-.68f-2.61f*t;
            y-=2.1f*smooth(.68f,.96f,t);
            return V{x,y,z};
        };
        for(int j=0;j<(bank?74:101);j++){
            float s=rng(),phase=rng(.031f,.94f);
            float gap=rough(14.8f*s,1.61f*bank);
            if(gap<-.07f&&j%4)continue;
            V p=line(s)+V{rng(-2.6f,2.1f),rng(-1.37f,.66f),rng(-2.3f,2.6f)};
            float width=rng(.31f,1.42f);
            if(bank)width*=.62f;
            V sc={1.17f*width,rng(.17f,.44f)*width,1.19f*width};
            p.y=std::min(-.27f-1.42f*sc.y,p.y+.143f);
            size_t start=vertices.size();
            // 淹沒在水下的上層是沿節理崩落的片岩，邊緣凹口讓下層露出。
            if(!bank&&j%4!=0){
                boulder(p-up*(sc.y*1.31f),sc,21,Reef,phase,1.06f);
                V axis=unit(compass(1.67f+phase)+up*(.37f*gap-.084f));
                V tilt=unit(up+compass(2.91f+phase)*(.21f-.58f*phase));
                shale(p,axis*sc.x*1.23f,tilt,sc.z*.79f,sc.y,45,9104+j,Reef);
            }else boulder(p,sc,27,j%7?Reef:Basalt,phase,1.21f);
            V base={p.x,p.y-2.42f*width,p.z};
            boulder(base,{sc.x*1.16f,2.08f*width,sc.z*1.17f},18,Reef,phase,1.13f);
            for(int i=0;i<5;i++){
                float r=width*rng(.071f,.52f);
                V q=p+V{rng(-1.4f,1.39f),rng(-.34f,.25f),rng(-1.43f,1.27f)}*width;
                boulder(q,{r,.49f*r,r*1.35f},11,i%3?Reef:Pebble,phase,1.32f);
            }
            float height=-30.f;
            for(size_t v=start;v<vertices.size();v++)height=std::max(height,vertices[v].p.y);
            float down=std::max(.0f,height+.261f);
            if(down>0)for(size_t v=start;v<vertices.size();v++)vertices[v].p.y-=down;
        }
    }
    // 晶島崩落的岩屑沿原來的沉積層堆到水下，外緣斷成不規則的淺灘。
    // 只平移整塊岩板，避免削平高出預定水深的邊角。
    Random chips(91072);
    auto rubble=[&](V p,float l,float az,float depth,int seed){
        float h=l*chips(.168f,.461f);
        float width=l*chips(.36f,.89f);
        V axis=unit(compass(az)+up*chips(-.261f,.362f));
        V tilt=unit(up+compass(az+1.47f)*chips(-.31f,.24f));
        V root=p-up*h;
        int n=l>1.21f?38:l>.64f?27:16;
        size_t first=vertices.size();
        shale(root,axis*l,tilt,width,h,n,seed,Reef);
        float y=-1.e4f;
        for(size_t v=first;v<vertices.size();v++)y=std::max(y,vertices[v].p.y);
        float move=std::max(0.f,y+depth);
        if(move>0)for(size_t v=first;v<vertices.size();v++)vertices[v].p.y-=move;
    };
    auto fan=[&](float az,float r){
        float e=rough(cosf(az)*5.87f,sinf(az)*4.81f);
        float x=-2.41f+cosf(az)*(15.87f+1.48f*e)*r;
        float z=79.27f+sinf(az)*(10.41f+2.11f*e)*r+1.06f*cosf(az);
        float block=rough(.36f*x,.33f*z);
        float slope=smooth(.91f,1.43f,r);
        return V{x,-.34f-slope*(2.91f+.71f*e)+1.26f*block,z};
    };
    for(int i=0;i<417;i++){
        float az=chips.angle();
        float r=chips(.73f,1.57f);
        V p=fan(az,r);
        float gap=rough(5.16f*cosf(az),7.38f*sinf(az));
        if(gap<-.033f&&chips.pick(3))continue;
        float scale=chips(.47f,1.71f)*(.69f+.63f*sat(1.42f-r));
        float d=.157f+chips(.0f,.49f)*r;
        rubble(p,scale,az+chips(-.54f,.52f),d,2713+i);
        int layers=1+chips.pick(6);
        for(int j=0;j<layers;j++){
            float a=az+chips(-.89f,1.26f);
            V q=p+compass(a)*scale*chips(.81f,1.87f)-up*chips(.06f,.68f);
            float length=scale*chips(.113f,.741f);
            rubble(q,length,az+chips(-.41f,.34f),d+.119f,99171+i*9+j);
        }
    }
    // 兩道岩脈之間留一個暗溝，薄石板朝湖心階梯狀延伸，遠端逐漸沉入水色中。
    for(int i=0;i<272;i++){
        float s=chips(0.f,1.19f);
        float x=1.31f+s*25.6f+1.84f*sinf(s*14.87f);
        float z=69.73f-s*20.72f+1.16f*cosf(s*6.83f);
        float width=chips(-4.39f,3.53f);
        float tail=smooth(.49f,.95f,s);
        float scale=chips(.093f,1.21f)*(.91f+.31f*tail);
        float depth=.52f+1.91f*s+1.67f*tail+.391f*fabsf(width);
        depth+=.91f*rough(.41f*x,2.46f*width);
        if(rough(14.21f*s,width*.21f)<-.08f&&i%3)continue;
        V p={x+.56f*width,-depth,z+.87f*width};
        rubble(p,scale,3.93f+chips(-.47f,.49f),.34f+.71f*s,7116+i);
    }

    // 近岸斷層被水切成高低錯開的平台。兩列岩脊之間留出深槽，
    // 頂層的薄板與下方的塊岩共用傾角，穿過水面的光會照到側緣。
    struct Bank {float x,z,depth,radius;};
    constexpr Bank ledges[]={
        {7.67f,47.3f,1.14f,1.32f},{8.36f,47.83f,.77f,1.17f},{9.39f,47.63f,.51f,.72f},
        {8.21f,49.08f,.73f,.81f},{8.86f,49.44f,.69f,.77f},{7.51f,50.68f,1.13f,1.14f},
        {8.33f,51.97f,1.47f,.96f},{9.54f,54.03f,1.49f,1.03f},{10.37f,54.73f,1.86f,1.74f},
        {11.31f,47.76f,1.52f,.94f},{11.57f,48.71f,.86f,1.09f},{12.13f,49.18f,.67f,1.32f},
        {11.52f,50.32f,.59f,.77f},{12.96f,50.66f,.95f,1.08f},{13.23f,51.93f,1.22f,1.02f},
        {12.07f,51.91f,.84f,.78f},{11.73f,52.73f,.61f,1.19f},{13.47f,53.12f,1.39f,1.51f},
        {11.36f,54.08f,.92f,.87f},{12.77f,55.18f,.71f,1.15f},{10.17f,56.36f,1.11f,1.41f},
        {12.11f,56.84f,.91f,1.42f},{14.32f,57.42f,1.11f,1.89f},{15.43f,59.08f,1.41f,1.23f}
    };
    int seed=30981;
    for(auto [x,z,depth,r]:ledges){
        Random joint(seed);
        V p={x,-depth,z};
        float az=joint(1.39f,2.26f);
        V axis=unit(compass(az)+up*joint(-.143f,.103f));
        V tilt=unit(up+compass(az+1.57f)*joint(-.16f,.22f));
        float width=joint(.49f,.87f)*r,thick=joint(.13f,.37f)*r;
        shale(p-up*thick,axis*r,tilt,width,thick,64,seed++,Reef);
        shale(p-up*(.74f*r+thick),axis*r*1.09f,tilt,width*1.19f,.74f*r,32,seed++,Reef);
        float base=std::max(1.38f*r,-height(x,z)-depth+1.1f*r);
        shale(p-up*(r+base*.5f),axis*r*1.17f,up,width*1.24f,base*.53f,26,seed++,Reef);
        for(int i=0;i<11;i++){
            float a=joint.angle();
            V q=p+axis*(r*cosf(a))+crossp(axis,tilt)*(width*sinf(a));
            q.y-=joint(.91f,3.12f)*thick;
            float rad=r*joint(.091f,.348f);
            rubble(q,rad,az+joint(-.24f,.26f),depth+.041f,seed++);
        }
    }
}
} // namespace grotto
