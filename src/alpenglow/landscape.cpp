#include "scene.hpp"

void Mesh::bough(V p,V dir,V span,V tint,int kind,int tile,float anchor){
    // 將葉片分成微彎的兩段，讓交錯的枝梢有厚度。
    if(kind==Fir)anchor=.36f;
    T base={.5f*(tile%2),.5f*(tile/2)};
    V n=unit(crossp(dir,span));
    if(n.y<0)n=-n;
    V half=unit(dir+up*.8f);
    V curve=n*.061f*simd::length(dir);
    uint32_t q=v.size();
    for(int i=0;i<3;i++){
        float k=.5f*i;
        V center=p+dir*(k-.022f)+(i==1?curve:V{});
        for(int a=0;a<2;a++){
            float y=float(a);
            V pt=center+(anchor-y)*span;
            V normal=unit(n*.48f+half*.64f+unit(span)*(.5f-y));
            vertex(pt,normal,base+T{.002f+.496f*k,.002f+.496f*y},tint*(.49f+.64f*k),kind);
        }
        if(i)quad(q-2,q-1,q+1,q);
        q+=2;
    }
}
void Mesh::wildwood(V a,V b,float radius,V tint,int mat,Random& rng){
    V d=b-a;
    float len=simd::length(d);
    V axis=d/len;
    V perp=unit(crossp(axis,up));
    int count=len>.91f?7:4;
    V last=a;
    float r=radius;
    float droop=rng(-.05f,.12f);
    for(int i=1;i<=count;i++){
        float k=float(i)/count;
        V next=mix(a,b,k)+len*(perp*rng(-.053f,.053f)+up*(rng(-.057f,.06f)-droop*sinf(k*kPi)));
        float rn=radius*(1.04f-k*.93f);
        tube(last,next,r,rn,tint,mat,5);
        if(i>1&&i<count&&rng()>.31f&&len>.55f){
            V fork=unit(axis*rng(.07f,1)+perp*rng(-.86f,.86f)+up*rng(-.74f,.76f));
            float split=len*(1-k)*rng(.25f,.72f);
            V middle=next+fork*(split*.56f);
            V tip=middle+(fork+perp*rng(-.4f,.4f)+up*rng(-.35f,.35f))*(split*.44f);
            tube(next,middle,rn*.63f,rn*.26f,tint,mat,4);
            tube(middle,tip,rn*.27f,.0013f,tint,mat,4);
            if(split>.26f)tube(middle,middle+(axis+perp*rng(-1,1)+up*.56f)*split*.21f,rn*.17f,.001f,tint,mat,4);
        }
        last=next;
        r=rn;
    }
}
void Mesh::plant(V p,float h,float R,bool broad,bool far){
    Random shape(uint32_t(hash(int(p.x*26),int(p.z*59))*10000000));
    bool fir=!broad&&shape()<.42f;
    int rings=far?9:23, sides=far?8:18;
    int mat=broad?Birch:Bark;
    V tint=V{1,.97f,.92f}*rand(.72f,1.27f);
    V drift=compass(rand.angle())*h*rand(.006f,broad?.107f:.054f);
    V sway=compass(rand.angle())*h*rand(.003f,broad?.036f:.015f);
    float angle=rand.angle(),wave=rand(3,8);
    float bendiness=shape(.02f,.27f);
    V kink=compass(shape.angle())*shape(.055f,.13f);
    if(shape()<.095f)drift+=compass(shape.angle())*h*shape(.053f,.127f);
    if(h<8&&fabsf(p.x-roadX(p.z))<7)drift*=.43f;
    auto center=[&](float t){
        return p+up*h*t+drift*t*(1.38f-.38f*t)+sway*sinf(t*wave)*t+
           kink*sin(t*wave*2.38f)*(broad?1.3f:.45f);
    };
    auto rad=[&](float t){return R*(powf(std::max(1-t,0.f),.73f)+.49f*expf(-32*std::max(t,0.f))+.007f);};
    float offset=rand(0,9);
    for(int i=-1;i<=rings;i++){
        float t=i<0?-.06f:powf(float(i)/rings,1.38f);
        V c=center(t);float r=rad(t);
        uint32_t q=v.size();
        for(int j=0;j<=sides;j++){
            float u=float(j)/sides,a=2*kPi*u+angle;
            V out=compass(a);
            float ridge=sinf(a*5+t*7)*.067f+cosf(a*3-2*t)*.079f;
            V n=unit(out+right*(ridge*.54f)+up*(.023f+.245f*expf(-53*fabsf(t))));
            vertex(c+r*(1+ridge*(1+1.5f*expf(-44*fabsf(t))))*out,n,
                   T{u*ceilf(R*3.4f)+.025f*sinf(14*t+angle),-t*h*.54f+offset},
                   tint*(.44f+.56f*smooth(0,1.2f,t*h)),mat);
            if(i>=0&&j)quad(q-sides-2,q-sides-1,q,q-1);
            q++;
        }
    }
    if(!far){
        for(int i=0;i<6;i++){
            V out=compass(angle+1.0472f*i+rand(-.3f,.3f));
            V end=p+out*R*rand(2.1f,5.2f);
            end.y=std::min(p.y+.06f,terrain(end.x-roadX(end.z),end.z))-.14f;
            V mid=mix(p,end,.4f)+up*.08f;
            tube(p+up*R*rand(.47f,1.16f),mid,R*.52f,R*.33f,tint*.64f,mat);
            tube(mid,end,R*.34f,R*.04f,tint*.63f,mat);
        }
    }
    float start=rand(broad?.15f:.27f,broad?.46f:.64f);
    if(p.x< -98.f)start*=shape(.245f,.63f);
    if(h<10)start*=.44f;
    if(fir)start=std::max(.065f,start-shape(.071f,.29f));
    if(fabsf(p.x-roadX(p.z))<6.2f)start=std::max(start,std::min(.58f,3.25f/h));
    float w=std::min(h*rand(.128f,.223f),5.4f)*(broad?1.14f:1.f);
    V green=broad?V{1,.88f,.71f}*rand(.78f,1.02f):V{.84f,1.02f,.95f}*rand(.73f,1.27f);
    if(fir){green=V{.59f,.785f,.806f}*shape(.86f,1.2f);w*=.91f;}
    // 遠島上小於像素的針葉由稜角不規則的內層樹冠補足投影面積。
    if(p.x< -96.f){
        float bottom=shape(.047f,.39f);
        float skirt=w*shape(.32f,.648f);
        float phase=shape.angle();
        V needles=V{.043f,.069f,.037f}*shape(.47f,1.09f);
        for(int i=0;i<=16;i++){
            float s=float(i)/16;
            float t=mix(bottom,1.f,s);
            float r=skirt*powf(1-s,.82f)*shape(.75f,1.22f)*(i%2?.575f:1.f);
            for(int j=0;j<=10;j++){
                V dir=compass((j%10)*.6283185f+phase+.21f*sinf(i*4));
                V pos=center(t)+dir*r*shape(.57f,1.24f)-up*r*shape(.02f,.54f);
                auto k=vertex(pos,unit(dir+up*.45f),{},needles*shape(.42f,1.13f),Bole);
                if(i&&j)quad(k-12,k-11,k,k-1);
            }
        }
    }
    int autumn=broad&&rand()<.79f?2:0;
    int count=(far?22:47)+int((far?1.6f:3.65f)*h);
    if(!far)for(int i=0;i<int(1.12f*h);i++){
        float t=rand(.063f,start);
        V a=center(t),dir=compass(rand.angle());
        float len=rad(t)*rand(1.04f,3.27f)+w*powf(rand(),3)*.69f;
        float r=R*rand(.048f,.145f);
        V b=a+(dir+up*rand(-.48f,.65f))*len;
        if(len>1){
            V growth=up*rand(-.3f,.37f)+compass(rand.angle());
            b+=.162f*growth;
        }
        if(t*h<3.2f||shape()<.57f)b=a+(b-a)*shape(.28f,.73f);
        if(simd::length(b-a)>rad(t)*.84f)wildwood(a,b,r,tint*.84f,mat,shape);
    }
    int kind=broad?Leaf:fir?Fir:Pine;
    for(int i=0;i<count;i++){
        float s=(i+rand(.02f,.98f))/count;
        float t=mix(start,.997f,s);
        float k=angle+i*2.39996f+rand(-.52f,.52f);
        V out=compass(k),left=crossp(out,up);
        V a=center(t);
        float len=w*rand(.5f,1.12f)*powf(std::max(.003f,1-s),broad?.24f:.57f);
        float accent=1+.133f*cosf(k*3+s*4)+bendiness*cosf(k+s*8);
        len*=accent*(.94f+.22f*sinf(s*14+angle));
        float slope=rand(-.35f,.28f)+s*s*.40f;
        if(fir)slope-=.23f;
        if(broad)len*=.89f+.29f*sin(k*2.6f+angle);
        if(broad)slope+=.36f;
        V axis=unit(out+slope*up),vert=unit(crossp(axis,left));
        if(vert.y<0)vert=-vert;
        float r=R*(1-t*.75f)*rand(.053f,.118f);
        V b=a+axis*(len*rand(.24f,.69f));
        if(!far&&len>.66f){
            tube(a,b,r,r*.39f,tint*.79f,mat,5);
        }
        int tile=broad?autumn+rand.pick(2):rand.pick(4);
        V tint2=green*rand(.68f,1.2f);
        float phi=rand(-1.3f,1.3f);
        V span=(vert*cosf(phi)+left*sinf(phi))*(len*rand(.48f,.82f));
        bough(a,axis*len,span,tint2,kind,tile,broad?.644f:.583f);
        if(!far&&len>.57f){
            if(fir||shape()<.36f){
                int splits=shape.pick(3)+2;
                for(int j=0;j<splits;j++){
                    float k=shape(.38f,.83f);
                    V start=a+axis*k*len;
                    V fork=unit(axis*.54f+left*(j%2?1.f:-1.f)*shape(.65f,1.25f)+up*shape(-.26f,.3f));
                    bough(start,fork*len*.41f,vert*len*.256f,tint2*shape(.85f,1.27f),kind,tile,.56f);
                }
            }
            V v2=(vert*cosf(phi+1.4f)+left*sinf(phi+1.4f));
            bough(mix(a,b,.37f),(axis+left*rand(-.33f,.33f))*len*.93f,v2*len*.68f,tint2,kind,
                    broad?autumn+rand.pick(2):rand.pick(4),.6f);
            if(rand()<.57f) bough(b,unit(out+left*rand(-1,1)+up*(slope+.25f))*len*.64f,vert*len*.43f,
                                  tint2*1.14f,kind,tile,.57f);
        }
    }
    bough(center(.9f),up*h*.12f,compass(angle)*h*.076f,green,kind,autumn,.59f);
    // 最上層一年生短枝向上轉折，填入從側面看主梢時的稀疏部分。
    if(!broad&&p.x>-92.f){
        Random leader(uint32_t(hash(int(p.x*100),int(p.z*55))*16000000));
        int tips=leader.pick(9)+8;
        for(int j=0;j<tips;j++){
            float l=(j+leader(.1f,.88f))/tips;
            float t=.905f+.093f*l;
            float a=j*2.39996f+angle+leader(-.42f,.42f);
            V dir=unit(compass(a)+up*(leader(.1f,.75f)+l*.74f));
            V side=unit(crossp(dir,up));
            float length=w*(.22f-.154f*l)*leader(.54f,1.25f);
            V span=unit(side*leader(-.77f,.77f)+up)*length*.71f;
            bough(center(t),dir*length,span,green*leader(.76f,1.21f),kind,leader.pick(4),.56f);
        }
    }
    if(!broad&&(far||p.z>484.f)){
        int n=int(57+4.14f*h);
        for(int j=0;j<n;j++){
            float s=(j+shape())/n,t=mix(start,1.f,s);
            float theta=angle+j*2.39996f+shape(-.35f,.35f);
            V out=compass(theta),side=compass(theta+1.57f);
            V base=center(t);
            float radius=w*sqrtf(1-s)*shape(.48f,1.23f);
            V dir=out+up*(shape(-.44f,.17f)+.42f*s);
            float tilt=shape(-.91f,.91f);
            V span=(up*cosf(tilt)+side*sinf(tilt))*(radius*shape(.55f,.98f));
            bough(base,dir*radius,span,green*shape(.68f,.98f),kind,shape.pick(4),.55f);
        }
    }
}
void Mesh::granite(V p,V scale,int quality){
    int sides=quality?22:8,rings=quality?13:4;
    float yaw=rand.angle();
    V color=V{.34f,.327f,.307f}*rand(.52f,1.27f);
    float lean=rand(-.45f,.45f),edge=rand(.52f,.94f);
    auto curve=[&](float x){return copysignf(powf(fabsf(x),edge),x);};
    for(int i=0;i<=rings;i++){
        float b=(float(i)/rings-.5f)*kPi;
        uint32_t q=v.size();
        for(int j=0;j<=sides;j++){
            float a=float(j)*2*kPi/sides;
            V v0={curve(cosf(b)*cosf(a)),curve(sinf(b)),curve(cosf(b)*sinf(a))};
            v0.x+=lean*v0.y;
            float grain=noise(p.x+v0.x*3+v0.y*2,p.z+v0.z*3);
            V v=v0*scale*(.784f+.391f*grain+.059f*noise(p.x+v0.x*8-v0.z*5,p.z+v0.y*8));
            V point=p+compass(yaw)*v.x+compass(yaw+1.57f)*v.z+up*v.y;
            V n=unit((point-p)/(scale+.01f));
            vertex(point,n,{0,0},color*(.53f+.47f*smooth(-.6f,.34f,v0.y)),Granite);
            if(i&&j)quad(q-sides-2,q-sides-1,q,q-1);
            q++;
        }
    }
}
void Mesh::landscape(){
    v.reserve(4100000);indices.reserve(13500000);
    for(int z0=-176;z0<800;z0+=16){
        int z1=z0+16;
        std::vector<float> lateral;
        for(float d=-74;d<-11;d+=.8f)lateral.push_back(d);
        for(int i=-55;i<=55;i++)lateral.push_back(i*.20f);
        for(float d=11.8f;d<=92;d+=.8f)lateral.push_back(d);
        for(int row=0;row<=64;row++){
            float z=z0+row*.25f;
            for(int i=0;i<int(lateral.size());i++){
                float d=lateral[i];
                uint32_t q=vertex(world(d,z),terrainNormal(d,z),{d,z},white,Ground);
                if(row&&i)quad(q-1-lateral.size(),q-lateral.size(),q,q-1);
            }
        }
        finish(z0,z1,650,1);
    }
    std::vector<V> trees;
    for(int z0=-152;z0<776;z0+=8){
        int z1=z0+8;
        for(int i=0;i<47;i++){
            float z=rand(z0,z1),d=rand(-55,67);
            if(fabsf(d)<4.88f)continue;
            V p=world(d,z);
            if(p.y<.53f)continue;
            float clearing=opening(z);
            if(d<0&&rand()<clearing*.932f)continue;
            if(d>0&&clearing>.55f&&rand()<.36f)continue;
            if(rand()>noise(p.x*.067f,z*.064f)*1.45f+.14f)continue;
            bool broad=rand()<(.062f+.55f*smooth(.43f,.93f,noise(.025f*d+.29f,.032f*z)));
            bool grove=z>239&&z<305&&fabsf(d)<17.f&&hash(i,z0)>.22f;
            if(grove)broad=true;
            float h=rand(12,26)*(broad?.69f:1.f);
            if(z>500.f&&z<602.f)h*=mix(.69f,.985f,smooth(11,27,fabsf(d)));
            if(z>494&&z<614&&fabsf(d)<10&&hash(i,z0)>.64f)continue;
            if(rand()<.19f)h*=rand(.19f,.56f);
            float radius=h*rand(.0102f,.018f)*(broad?.67f:1.f);
            float space=std::clamp(.146f*h,1.7f,4.f);
            bool collides=false;
            for(auto j=trees.rbegin();j!=trees.rend()&&j->z>z0-9;j++)
                if(simd::length_squared(*j-p)<space*space){collides=true;break;}
            if(collides)continue;
            trees.push_back(p);
            auto v0=v.size(),i0=indices.size();
            plant(p,h,radius,broad,fabsf(d)>27||z>635||z<-80);
            bool atSun=z>3&&z<59&&fabsf(p.x-3.32f+.451f*z)<(z<27?3.4f:4.1f);
            float peak=roadX(490)+1.35f+.163f*(z-490);
            bool first=z>0&&z<64&&fabsf(p.x-(3.6f+.16f*z))<2.36f+.057f*z;
            bool ridge=z>490&&z<561&&fabsf(p.x-peak)<.066f*(z-490)+2.08f;
            bool atDusk=z>491&&z<530&&fabsf(p.x-roadX(490)-1.3f+.451f*(z-490))<1.82f;
            if(first||atSun||ridge||atDusk){
                v.resize(v0);indices.resize(i0);trees.pop_back();
            }
        }
        finish(z0-8,z1+8,410);
    }
    fprintf(stderr,"%zu trees, %.2f M triangles (terrain and forest)\n",trees.size(),indices.size()/3e6);
    for(int z0=-104;z0<672;z0+=8){
        for(int i=0;i<80;i++){
            float z=rand(z0,z0+8),d=(rand()>.47f?1:-1)*(4.24f+powf(rand(),1.67f)*29);
            V p=world(d,z);
            if(p.y<-.72f)continue;
            float r=std::min((fabsf(d)-3.84f)*.65f,rand(.043f,.27f)+powf(rand(),5)*1.81f);
            if(d>8&&noise(d*.16f,z*.032f)>.72f)r*=1.6f;
            V scale={r*rand(.71f,1.24f),r*rand(.39f,1.12f),r*rand(.76f,1.5f)};
            granite(p-.11f*up*r,scale,r>.47f);
        }
        if(rand()<.56f){
            float z=rand(z0,z0+8),d=rand(6,14)*(rand()<.5f?-1:1);
            V a=world(d,z),b=world(d+rand(-1.2f,1.2f),z+rand(3.1f,8.7f));
            tube(a,b,.19f,.12f,white*.66f,Bark,10);
        }
        finish(z0-5,z0+17,156);
        for(int i=0;i<2150;i++){
            float z=rand(z0,z0+8);
            float d=(rand()<.52f?1:-1)*(3.86f+powf(rand(),1.6f)*16);
            V p=world(d,z);
            float patch=noise(p.x*.44f,z*.45f);
            if(p.y<.085f||rand()>patch*1.15f+.09f)continue;
            float size=rand(.16f,.66f)*(.55f+patch)*smooth(3.72f,4.75f,fabsf(d));
            bool shrub=rand()<.029f&&fabsf(d)>5.f;
            if(shrub)size=rand(.68f,1.79f);
            float a=rand.angle(),h=size*rand(.55f,1.08f);
            int tile=rand.pick(4);
            V tint=V{1,.92f,.75f}*rand(.52f,1.12f);
            if(shrub){
                for(int j=0;j<10;j++){
                    V b=unit(compass(rand.angle())+up*rand(.36f,2));
                    bough(p,b*size*rand(.5f,1.15f),unit(crossp(b,compass(a+j)))*size*.6f,
                          tint*.74f,Leaf,rand.pick(2),.65f);
                }
            }else{
                for(int j=0;j<2;j++){
                    T base={.5f*(tile%2),.5f*(tile/2)};
                    V side=compass(a+j*1.57f)*size*.79f;
                    V bottom=p-up*(.145f*h+.014f),top=bottom+up*h+compass(a+.82f)*h*.2f;
                    uint32_t q=v.size();
                    vertex(bottom-side,up,base+T{.001f,.499f},tint*.13f,Tuft);
                    vertex(bottom+side,up,base+T{.499f,.499f},tint*.13f,Tuft);
                    vertex(top+side,unit(up+side),base+T{.499f,.001f},tint*1.35f,Tuft);
                    vertex(top-side,unit(up-side),base+T{.001f,.001f},tint*1.35f,Tuft);
                    quad(q,q+1,q+2,q+3);
                }
            }
        }
        finish(z0-2,z0+10,95);
    }
    for(int z0=-80;z0<665;z0+=8){
        if(opening(z0)>.17f){
            for(int i=0;i<2;i++){
                float z=z0+4*i;
                V p=world(-4.27f,z),p2=world(-4.27f,z+4);
                V top=p+up*rand(.67f,.82f)+right*rand(-.04f,.04f);
                tube(p-up*.22f,top,.104f,.091f,white*.84f,Wood,5);
                tube(top-up*.12f,top-up*.067f,.094f,.094f,{.86f,.76f,.45f},Reflector,5);
                if(i==0||opening(z0+8)>.17f){
                    for(int j=0;j<2;j++){
                        V h=up*(.32f+.262f*j);
                        tube(p+h,p2+h,.013f,.013f,white*.19f,Steel,6);
                    }
                }
            }
        }
        if(z0%32==0){
            V p=world(4.06f,z0);
            tube(p-up*.12f,p+up*.83f,.043f,.041f,white*.46f,Steel,6);
            tube(p+up*.63f,p+up*.81f,.05f,.05f,white*.08f,Steel,6);
            panel(p+V{-.029f,.68f,-.051f},p+V{.029f,.68f,-.051f},p+V{.029f,.78f,-.051f},p+V{-.029f,.78f,-.051f},-front,white,Reflector);
        }
        finish(z0-1,z0+9,245);
    }
    // 林地邊緣的矮生灌木，保留露出針葉層與石塊的間隙。
    Random understorey(58104);
    for(int z0=-64;z0<640;z0+=8){
        for(int i=0;i<217;i++){
            float z=understorey(z0,z0+8);
            float d=understorey(8.9f,39.6f)*(understorey()<.76f?1.f:-1.f);
            V p=world(d,z);
            float density=noise(.153f*p.x,.167f*p.z);
            if(p.y<.17f||understorey(.21f,1.06f)>density)continue;
            float height=understorey(.26f,.91f)*(.53f+.72f*density);
            float angle=understorey.angle();
            V color=V{.56f,.72f,.49f}*understorey(.61f,1.04f);
            bool needles=understorey()<.41f;
            for(int j=0;j<5;j++){
                V axis=compass(angle+j*2.4f);
                V dir=unit(axis+up*understorey(.31f,2.6f));
                V span=unit(crossp(dir,compass(angle+j+.45f)));
                bough(p-up*.067f,dir*(height*understorey(.65f,1.28f)),span*height*.85f,
                      color*understorey(.79f,1.17f),needles?Fir:Leaf,understorey.pick(needles?4:2),.59f);
            }
        }
        finish(z0-2,z0+10,112);
    }
    roadside();
    islands();
    airborne();
    interior();
    finish(-1000,1000,3000,2);
    fprintf(stderr,"Total %.2f M triangles, %.1f MB\n",indices.size()/3e6,(indices.size()*4+v.size()*sizeof(Vertex))/1e6);
}

void Mesh::roadside(){
    Random scatter(370155);
    auto basePoint=[&](float d,float z){
        // 貼地小物件沿用鋪面網格的三角形插值，避免在曲線或路拱上懸空。
        float x=floorf(d*5)*.2f,y=floorf(z*4)*.25f;
        float u=(d-x)*5,v=(z-y)*4;
        V a=world(x,y),b=world(x+.2f,y),c=world(x+.2f,y+.25f),e=world(x,y+.25f);
        return u>v?a+(b-a)*u+(c-b)*v:a+(e-a)*v+(c-e)*u;
    };
    for(int z0=-64;z0<604;z0+=8){
        for(int j=0;j<185;j++){
            float z=scatter(z0,z0+8);
            float d=(scatter(3.51f,4.76f))*(scatter()<.5f?1:-1);
            V p=basePoint(d,z);
            float size=.012f+.084f*powf(scatter(),3);
            V c=V{.287f,.213f,.123f}*scatter(.32f,1.21f);
            V top=p+up*size*scatter(.35f,1.13f);
            int k=vertex(top,up,{},c,Granite);
            for(int i=0;i<6;i++){
                float a=1.256637f*i;
                V n=compass(a);
                vertex(p+n*size-up*.008f,unit(n+up*.24f),{},c*.52f,Granite);
                if(i)indices.insert(indices.end(),{uint32_t(k),uint32_t(k+i),uint32_t(k+i+1)});
            }
        }
        for(int j=0;j<265;j++){
            float z=scatter(z0,z0+8);
            float d=(4.44f-powf(scatter(),3)*1.29f)*(scatter()>.5f?1:-1);
            float pile=noise(z*.32f,d*.47f+16);
            if(j%6==0)d*=scatter(.02f,.99f);
            if(scatter()>pile*.95f||pile<.26f)continue;
            V p=basePoint(d,z)+up*.0045f;
            float size=scatter(.018f,.063f);
            V n=terrainNormal(d,z);
            V side=unit(crossp(n,compass(scatter.angle()))),dir=crossp(side,n);
            V tint=mix(V{.193f,.067f,.011f},V{.763f,.378f,.042f},powf(scatter(),1.45f));
            V a=p-dir*size,b=p+dir*size;
            b+=n*size*scatter(.06f,.42f);
            V c=p+side*size*.648f+n*(.12f*size),e=p-side*size*.721f+n*(.24f*size);
            panel(a,c,b,e,n,tint,Litter);
        }
        finish(z0-.6f,z0+8.6f,61);
        for(int j=0;j<160;j++){
            float z=scatter(z0,z0+8);
            float d=(3.83f+powf(scatter(),1.85f)*5.81f)*(scatter()<.54f?1:-1);
            V p=basePoint(d,z);
            float patch=noise(p.x*.52f,z*.63f);
            if(patch<.256f||p.y<.16f)continue;
            int blades=scatter.pick(13)+6;
            float scale=smooth(3.65f,4.37f,fabsf(d))*scatter(.21f,.83f);
            V color=mix(V{.214f,.184f,.055f},V{.743f,.513f,.186f},scatter());
            for(int j=0;j<blades;j++){
                V g=compass(scatter.angle()),out=crossp(up,g);
                V bottom=p+g*scatter(.01f,.16f)-up*.082f;
                V tint=color*scatter(.56f,1.08f);
                float h=scale*scatter(.46f,1.34f);
                V top=bottom+(up+g*scatter(.04f,.79f))*h;
                V mid=mix(bottom,top,.57f)+up*scatter(.04f,.17f)*h;
                V width=out*scatter(.0017f,.0058f);
                V n=unit(up+g*.47f);
                panel(bottom-width,bottom+width,mid+width,mid-width,n,tint*.44f,Seed);
                panel(mid-width,mid+width,top+width*.15f,top-width*.15f,n,tint,Seed);
                if(j%5==0){
                    V floret=top+unit(top-mid)*h*.135f;
                    V w=width*1.28f;
                    V mid=mix(top,floret,.32f)+g*(h*.0067f);
                    panel(top-w*.28f,top+w*.28f,mid+w,mid-w,up,tint*1.14f,Seed);
                    panel(mid-w,mid+w,floret+width*.086f,floret-width*.086f,up,tint*1.52f,Seed);
                }
            }
        }
        finish(z0-2,z0+10,61);
        // 中央反光路釘的棱鏡面與瀝青底座。
        if(z0%16==0){
            V p=basePoint(0,z0)+up*.0015f;
            V along=unit(world(0,z0+.5f)-world(0,z0-.5f));
            V across=unit(crossp(up,along));
            V high=up*.013f;
            V yellow={.85f,.493f,.053f};
            panel(p-.049f*across-.064f*along,p+.049f*across-.064f*along,
                  p+.046f*across-.033f*along+high,p-.046f*across-.033f*along+high,
                  unit(up-front*.46f),yellow,Reflector);
            panel(p-.046f*across-.033f*along+high,p+.046f*across-.033f*along+high,
                  p+.046f*across+.033f*along+high,p-.046f*across+.033f*along+high,
                  up,yellow*.49f,Steel);
        }
        finish(z0-1,z0+2,124);
    }
}

void Mesh::islands(){
    // 岩岸與林線在水面上下共用幾何，倒影由水面反射視點產生。
    auto island=[&](float x0,float z0,float width,float depth,float cap,int trees){
        auto floor=[&](float x,float z){
            float u=(x-x0)/width,v=(z-z0)/depth;
            float ridges=rough(x*.063f,z*.061f)*.37f+rough(x*.24f,z*.21f)*.152f;
            return cap*(.72f-u*u-v*v+.27f*sinf(u*4+v)+ridges)-.4f;
        };
        int steps=int(width*1.5f+66);
        for(int i=0;i<=steps;i++)for(int j=0;j<=steps;j++){
            float x=x0+width*(float(i)/steps-.5f)*2.81f,z=z0+depth*(float(j)/steps-.5f)*2.86f;
            float h=floor(x,z);
            V n=unit(V{floor(x-.25f,z)-floor(x+.25f,z),.5f,floor(x,z-.25f)-floor(x,z+.25f)});
            V tint=mix(V{.44f,.392f,.321f},V{.13f,.138f,.083f},smooth(1,cap*.64f,h));
            auto k=vertex({x,h,z},n,{},tint,Granite);
            if(i&&j)quad(k-steps-2,k-steps-1,k,k-1);
        }
        for(int j=0;j<int(width+depth)*2;j++){
            float theta=rand.angle(),r=rand(.69f,1.09f);
            float x=x0+width*r*sinf(theta),z=z0+depth*r*cosf(theta);
            float y=floor(x,z);
            if(y< -1.29f)continue;
            V scale=V{rand(.76f,2.18f),rand(.5f,1.61f),rand(.8f,2.54f)}*rand(.48f,1.81f);
            granite({x,y,z},scale,0);
        }
        for(int j=0;j<trees;j++){
            float theta=rand.angle(),r=sqrtf(rand());
            float x=x0+width*r*sinf(theta),z=z0+depth*r*cosf(theta);
            float y=floor(x,z);
            if(y<.6f)continue;
            float height=rand(5.2f,15.2f)*(.56f+.84f*noise(x*.077f,z*.074f));
            if(j%12==0)height*=1.4f;
            plant({x,y-.32f,z},height,.015f*height,false,true);
        }
        finish(z0-depth*1.5f,z0+depth*1.5f,1140,3);
    };
    island(-199,262,41,36,6.12f,352);
    island(-234,214,31,49,4.1f,206);
    island(-172,263,19,25,2.1f,56);
    island(-413,426,72,39,7.94f,520);
    island(-163,546,13,11,2.76f,28);
    island(-272,641,9,12,1.32f,11);
    island(-509,699,102,66,11.9f,730);
}
