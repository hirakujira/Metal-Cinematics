#include "scene.hpp"

// 飛行姿勢與落葉翻滾在頂點著色器裡依快門時間計算，因此焦外影像與動態模糊共用取樣。
void Mesh::airborne(){
    Random rng(88471);
    for(int bird=0;bird<7;bird++){
        T uv{float(bird),rng()};
        V plumage=V{.12f,.105f,.086f}*rng(.63f,.98f);
        auto ellipsoid=[&](V origin,V size,V color){
            for(int i=0;i<=8;i++){
                float a=kPi*(i/8.f-.5f);
                for(int j=0;j<=12;j++){
                    float b=j*kPi/6;
                    V v{cosf(a)*cosf(b),cosf(a)*sinf(b),sinf(a)};
                    auto k=vertex(origin+v*size,unit(v/size),uv,color,Bird);
                    if(i&&j)quad(k-14,k-13,k,k-1);
                }
            }
        };
        ellipsoid(V{0,0,0},V{.096f,.091f,.301f},plumage);
        V black{.026f,.022f,.019f};
        ellipsoid(V{0,.024f,.319f},V{.035f,.037f,.221f},black);
        ellipsoid(V{0,.047f,.519f},V{.056f,.054f,.092f},black);
        ellipsoid(V{0,.034f,.601f},V{.03f,.016f,.08f},black);
        ellipsoid(V{0,-.012f,-.279f},V{.108f,.019f,.115f},black);
        // 腕節、初級飛羽和翼根有不同的後掠角與弦長。
        for(float side:{-1.f,1.f}){
            auto wing=[&](float t,float u){
                float sweep=.029f+.075f*sinf(kPi*t)-.17f*t*t*t;
                float chord=(.259f+.047f*sinf(t*4.51f))*(1-smooth(.697f,1.097f,t));
                float camber=.038f*sinf(t*kPi)+.014f*sinf(u*kPi);
                return V{side*(.036f+.794f*t),.014f+camber,sweep-chord*(u-.45f)};
            };
            for(int i=0;i<=17;i++)for(int j=0;j<=4;j++){
                float t=i/17.f,u=j/4.f;
                V p=wing(t,u);
                V n=unit(crossp(wing(t+.001f,u)-p,wing(t,u+.001f)-p)*side);
                auto k=vertex(p,n,uv,mix(plumage,black,smooth(.366f,.83f,t)),Bird);
                if(i&&j)quad(k-6,k-5,k,k-1);
            }
            for(int j=0;j<6;j++){
                float t=.754f+j*.042f;
                V p=wing(t,.37f);
                V d=V{side*(.065f+.068f*j/5),.008f,-.168f+.024f*j};
                V width=unit(crossp(d,up))*.023f;
                uint32_t k=vertex(p-width,up,uv,black,Bird);
                vertex(p+width,up,uv,black,Bird);
                vertex(p+d+width*.41f,up,uv,black,Bird);
                vertex(p+d-width*.31f,up,uv,black,Bird);
                quad(k,k+1,k+2,k+3);
            }
        }
    }
    finish(-1000,1000,3000,4);
    auto drift=[&](float start,float end,int count){
        for(int i=0;i<count;i++){
            float z=rng(start,end);
            float side=rng()<.59f?-1.f:1.f;
            float d=side*rng(1.05f,6.9f);
            V origin=world(d,z);
            float pass=z/12.2f;
            for(int k=0;k<4;k++)pass+=(z-distanceAt(pass))/12.2f;
            // uv.y 為落地時間，rgb 存放最終落點。
            T uv{rng(),pass+rng(-1.43f,2.93f)};
            float size=rng(.038f,.067f);
            if(fabsf(d)<2.45f&&d>0)size*=.74f;
            uint32_t center=vertex(V{},up,uv,origin,Flutter);
            for(int j=0;j<=12;j++){
                float a=j*kPi/6;
                float x=sinf(a)*size*.693f*(1-.22f*cosf(a));
                float y=.24f*fabsf(x)+.055f*size*cosf(3*a);
                float v=size*(cosf(a)+.065f*cosf(2*a));
                float tip=1+.104f*cosf(3*a);
                uint32_t k=vertex(V{x*tip,y,v},unit(up-.263f*right*sinf(a)),uv,origin,Flutter);
                if(j)indices.insert(indices.end(),{center,k-1,k});
            }
        }
        finish(start-8,end+8,121,4);
    };
    drift(37,61,9);
    drift(170,220,15);
    drift(244,309,64);
    drift(402,438,11);
    drift(451,511,28);
}
