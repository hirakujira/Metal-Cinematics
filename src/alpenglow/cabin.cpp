#include "scene.hpp"

void Mesh::interior(){
    // 原點是駕駛眼睛，車艙尺寸以公尺為單位。
    auto surface=[&](int nu,int nv,int kind,V tint,auto point,bool reverse=false){
        for(int j=0;j<=nv;j++)for(int i=0;i<=nu;i++){
            float s=float(i)/nu,t=float(j)/nv;
            V a=point(s+.0002f,t)-point(s-.0002f,t);
            V b=point(s,t+.0002f)-point(s,t-.0002f);
            V n=unit(crossp(a,b))*(reverse?-1.f:1.f);
            uint32_t q=vertex(point(s,t),n,{s,t},tint,kind);
            if(j&&i)quad(q-nu-2,q-1-nu,q,q-1);
        }
    };
    auto box=[&](V p,V x,V y,V z,V tint,int kind){
        for(int i=0;i<3;i++){
            for(float sign:{-1.f,1.f}){
                V center=p+z*sign;
                panel(center-x-y,center+x-y,center+x+y,center-x+y,unit(z)*sign,tint,kind);
            }
            V temp=x;x=y;y=z;z=temp;
        }
    };
    V leather{.026f,.025f,.024f},resin{.014f,.015f,.017f},metal{.27f,.26f,.233f};
    V center={-.012f,-.296f,.516f};
    V wheelUp=unit(up+.264f*front),wheelBack=unit(-front+.264f*up);
    auto rimPoint=[&](float angle,float b,float r){
        V out=right*sinf(angle)+wheelUp*cosf(angle);
        return center+out*(.174f+r*cosf(b))+wheelBack*(r*sinf(b)*1.14f);
    };
    surface(520,67,Rim,V{.056f,.05f,.043f},[&](float s,float t){
        return rimPoint((s-.5f)*2*kPi,t*2*kPi,.0182f+.002f*smooth(.10f,.23f,fabsf(s-.5f)));
    },true);
    for(float a=-1.8f;a<1.8f;a+=.024f){
        for(float b:{1.84f,2.12f}){
            tube(rimPoint(a,b,.01833f),rimPoint(a+.016f,b+.02f,.01836f),.00063f,.00062f,{.53f,.36f,.213f},Stitch,5);
        }
    }
    for(float a:{-.87f,.87f})for(int i=0;i<50;i++)
        tube(rimPoint(a,kPi*i/25,.01925f),rimPoint(a,kPi*(i+1)/25,.01925f),.00087f,.00087f,resin,Stitch);
    // 輪轂和輻條也會出現在擋風玻璃的倒影裡。
    surface(70,36,Rim,leather*.67f,[&](float s,float t){
        float h=kPi*(t-.5f);
        float a=kPi*2*s;
        return center+right*(.086f*cosf(h)*cosf(a))+wheelUp*(.069f*cosf(h)*sinf(a))+
               wheelBack*(.033f*sinf(h)-.014f);
    });
    for(float angle:{-1.58f,1.58f,kPi}){
        V axis=right*sinf(angle)+wheelUp*cosf(angle);
        tube(center+axis*.036f-wheelBack*.012f,center+axis*.169f,.032f,.019f,leather,Rim,28);
    }
    // 輪轂包皮與輻條內緣的霧面飾條。
    auto hub=[&](float a){
        return center+right*(.0829f*sinf(a))+wheelUp*(.0665f*cosf(a))-wheelBack*.005f;
    };
    for(int i=0;i<160;i++){
        float a=kPi*i/80;
        tube(hub(a),hub(a+.0393f),.0014f,.0014f,resin,Rim,6);
        tube(hub(a)+wheelBack*.0017f,hub(a+.026f)+wheelBack*.0017f,
             .00052f,.00055f,V{.164f,.132f,.101f},Stitch,5);
    }
    for(float side:{-1.f,1.f}){
        surface(68,12,Stitch,metal*.39f,[&](float s,float t){
            float offset=.075f+.084f*s;
            float curve=.012f*sinf(s*2.6f);
            return center+right*(side*offset)+wheelUp*(.014f+curve+.0045f*t)+
                   wheelBack*(.0073f-.004f*s+.0012f*sinf(t*kPi));
        });
    }
    // 儀表遮光罩與環形金屬飾邊。
    surface(112,34,Cowl,V{.044f,.041f,.039f},[&](float s,float t){
        float a=(s-.5f)*kPi;
        float x=.258f*sinf(a)*(1-.13f*t);
        float y=-.313f+.155f*powf(std::max(cosf(a),.000001f),.61f)-.119f*t*t;
        return V{x-.012f,y,.598f+.376f*t+.053f*sinf(a)*sinf(a)};
    });
    for(int i=-1;i<=1;i++){
        V c=V{-.012f+i*.147f,-.269f-.001f*abs(i),.67f-.008f*abs(i)};
        float radius=i==0?.078f:.054f;
        tube(c-front*.006f,c+front*.016f,radius+.006f,radius+.013f,resin,Rubber,84);
        surface(136,24,Chrome,metal,[&](float s,float t){
            V radial=right*cosf(2*kPi*s)+up*sinf(2*kPi*s);
            return c+radial*(radius+.0034f*cosf(2*kPi*t))+front*(.0047f*sinf(2*kPi*t)-.005f);
        });
        tube(c-front*.005f,c+front*.002f,radius-.0032f,radius-.0056f,resin,Trim,80);
        V x=right*radius,y=up*radius;
        panel(c-x-y,c+x-y,c+x+y,c-x+y,-front,V{float(i+1),0,0},Gauge);
    }
    surface(112,16,Rubber,resin,[&](float s,float t){
        float a=(s-.5f)*kPi;
        float x=.239f*sinf(a);
        float y=-.363f+(.041f+.155f*powf(std::max(cosf(a),.000001f),.61f))*t;
        return V{x-.012f,y,.695f};
    },true);
    surface(96,14,Rubber,resin*.71f,[&](float s,float t){
        float x=.466f*(s-.5f);
        return V{x-.012f,-.411f+t*(.216f-.044f*smooth(.11f,.229f,fabsf(x))),.709f-.006f*t};
    },true);
    // 遮光罩側壁收進儀表台，封住弧形邊條下緣。
    for(float side:{-1.f,1.f}){
        surface(62,19,Cowl,resin*1.17f,[&](float s,float t){
            float a=side*mix(.708f,1.571f,s);
            float y=-.313f+.155f*powf(std::max(cosf(a),.000001f),.61f);
            float z=.598f+.053f*sinf(a)*sinf(a);
            return V{.258f*sinf(a)-.012f+side*t*.037f,y-.106f*t,z+.049f*t};
        });
    }
    for(int i=0;i<112;i++){
        auto lip=[&](int j){
            float a=(j/112.f-.5f)*kPi;
            return V{.258f*sinf(a)-.012f,-.313f+.155f*powf(std::max(.00001f,cosf(a)),.61f),.598f+.053f*sinf(a)*sinf(a)};
        };
        tube(lip(i),lip(i+1),.004f,.004f,resin,Trim,12);
    }
    auto dash=[&](float s,float t){
        float x=(s-.5f)*2.17f;
        float z=.485f+.597f*t-.127f*(x-.32f)*(x-.32f);
        float y=-.264f+.055f*sinf(t*3.16f)-.059f*smooth(.47f,1,t)-.048f*smooth(.22f,0,t)
                -.024f*(x-.26f)*(x-.26f)+.011f*sinf(x*5.6f-.16f);
        // 整片儀表台沿遮光罩向下折入，避免接縫透光或縫線穿過錶面。
        y-=.16f*smooth(.238f,.161f,fabsf(x+.012f))*smooth(.582f,.397f,t);
        return V{x,y,z};
    };
    surface(248,114,Dash,V{.058f,.051f,.043f},dash,true);
    for(int i=0;i<420;i++){
        float s=.19f+i*.0019f;
        if(fabsf(dash(s,.373f).x+.012f)<.199f)continue;
        for(float t:{.373f,.387f}){
            tube(dash(s,t),dash(s+.00132f,t),.00069f,.00071f,metal,Trim,5);
        }
        tube(dash(s,.338f),dash(s+.0019f,.338f),.0015f,.0015f,resin,Rubber,7);
    }
    for(int i=0;i<2;i++){
        surface(95,32,Vent,resin*.35f,[&](float s,float t){
            float x=.347f+.31f*i+.262f*s;
            float radius=.5f-.5f*powf(fabsf(s*2-1),12);
            return dash(x,.671f+(t-.5f)*(.097f+.079f*radius))+up*.002f;
        },true);
    }
    auto hood=[&](float s,float t){
        float x=(s-.5f)*1.84f+.35f;
        float a=fabsf(x-.35f);
        float ridge=expf(-powf((a-.55f-.186f*t)*19,2.f));
        return V{x,-.385f-.045f*t-.158f*t*t-.049f*a*a+.022f*ridge,
                 .948f+t*1.36f-.097f*a*a};
    };
    surface(160,58,Hood,V{.035f,.052f,.065f},hood,true);
    for(int i=0;i<2;i++){
        V a={-.473f+.66f*i,-.383f,.99f},b=a+V{.695f,.009f,.083f};
        tube(a,b,.011f,.011f,resin,Rubber,10);
        tube(a-up*.006f,b-up*.006f,.0055f,.0055f,metal,Trim,8);
        V mount=a+V{.56f,-.057f,-.047f};
        tube(mount,mix(a,b,.55f),.013f,.008f,resin,Trim,10);
    }
    // A 柱、壓條和擋風玻璃周圍的黑色陶瓷塗層。
    auto pillar=[&](float s,float t){
        float a=2*kPi*s;
        return V{-.619f+.236f*t+.052f*cosf(a),-.43f+.722f*t,
                 .798f-.667f*t+.031f*sinf(a)+.024f*t*t};
    };
    surface(62,54,Pillar,V{.077f,.071f,.066f},pillar,true);
    for(int i=0;i<40;i++){
        float t=i/40.f,t2=(i+1)/40.f;
        for(float angle:{.013f,.259f,.53f}){
            tube(pillar(angle,t),pillar(angle,t2),.009f,.009f,resin,Rubber,10);
        }
        tube(pillar(-.07f,t),pillar(-.07f,t2),.001f,.001f,leather*1.8f,Trim,6);
    }
    box(V{-.65f,-.459f,.56f},V{.078f,0,0},V{0,.102f,0},V{0,0,.33f},leather,Dash);
    // 後視鏡的倒角與鍍層各自使用不同的粗糙度。
    V mirror={.433f,.166f,.458f};
    V mx=unit(right-front*.32f),my=unit(up-.084f*front-.028f*right),mz=unit(crossp(mx,my));
    auto outline=[&](float s,float t,float delta){
        float x=s*2-1,y=t*2-1;
        float a=.133f+delta,b=.036f+delta;
        float c=.012f+delta*.5f;
        float u=std::max(fabsf(x)*a-a+c,0.f),v=std::max(fabsf(y)*b-b+c,0.f);
        float k=1-.294f*(u*v/(c*c));
        return mirror+mx*(x*a+(k-1)*copysignf(u,x))+my*(y*b+(k-1)*copysignf(v,y)-x*.005f);
    };
    surface(66,28,Mirror,white,[&](float s,float t){return outline(s,t,0);},true);
    for(int i=0;i<4;i++){
        surface(76,28,Rubber,resin,[&](float s,float t){
            float a=s,b=0;
            if(i==1){a=1;b=s;}else if(i==2){a=1-s;b=1;}else if(i==3){a=0;b=1-s;}
            return outline(a,b,.009f*sinf(1.93f*t))+mz*(.033f*t*t-.003f*sinf(t*kPi));
        });
    }
    tube(mirror+mz*.02f,mirror+mz*.062f+up*.096f,.019f,.024f,resin,Rubber,12);
    box(mirror+mz*.022f-up*.046f,V{.019f,0,-.006f},V{0,.008f,0},V{0,0,.012f},resin,Trim);
}
