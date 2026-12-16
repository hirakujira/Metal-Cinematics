constant float2 IMPACT=float2(-.067f,0);
inline float crownR(float a,float w){
    float motion=.41f*sin(3.f*w-.63f)+.59f*sin(5.f*w+1.62f);
    return (.00616f+.067f*a)*(1.f+.019f*motion+.013f*sin(7.f*w)+.021f*sin(4.f*w+1.39f));
}
// 水冠的唇緣被八束細流牽引，珠頭和薄膜共享同一條展開的弧。
inline float rimPhase(float w){
    return w*8.f+.524f*sin(3.f*w+.74f)+.193f*sin(2.f*w+.19f)+.22f;
}
inline float rimLift(float a,float w){
    return .000384f*sin(3.f*w+.31f)+.00021f*sin(6.f*w-1.11f)
           +.00019f*cos(2.f*w+.63f-a*6.71f)+.000111f*cos(13.f*w+a*9.17f);
}
inline float rimMotion(float a){
    return gauss((a-.065f)/.063f)*fade(.001f,.018f,a)*fade(.197f,.143f,a);
}
inline float rimTip(float a,float w){
    return .00637f+.00079f*sin(w)+rimLift(a,w)+.00031f*cos(4.f*w+.43f)+.00023f*sin(5.f*w+8.41f*a);
}
inline float crownH(float a,float w){
    float phi=rimPhase(w);
    float scallop=powr(sat(1.053f-sqrt(.0028f+sq(sin(.5f*phi)))),1.59f);
    float h=mix(.00283f+.31f*rimLift(a,w),rimTip(a,w),scallop);
    return h*rimMotion(a);
}
inline float crownDistance(float3 p,float a){
    float w=atan2(p.z,p.x);
    float y=crownH(a,w);
    float brim=fade(.00114f,.00391f,y);
    float r=length(p.xz)-crownR(a,w);
    float u=sat(p.y/max(.00014f,y));
    float flare=min(y,.00571f)*(.36f+.041f*sin(4.f*w+.43f))*(1.f-u*u);
    float thickness=(.000057f+.000282f*exp(-max(p.y,0.f)*1430.f))*brim;
    float film=max(abs(r+flare)-thickness,.58f*(p.y-y));
    float rim=(.000131f+.000029f*sin(4.7f+5.f*w)+.000091f*fade(.004f,.007f,y))*brim;
    float roll=length(float2(r,(p.y-y)*.781f))-rim;
    float phase=rimPhase(w);
    float peak=.5f+.5f*cos(phase);
    float yPeak=rimTip(a,w)*rimMotion(a);
    float width=2.f*crownR(a,w)/(8.f+1.572f*cos(3.f*w+.74f)+.386f*cos(2.f*w+.19f));
    float dropSize=.000491f+.000112f*cos(4.f*w-1.6f)+.000087f*sin(3.f*w);
    float head=length(float3(r-.00013f,p.y-yPeak,sqrt(max(0.f,1.f-peak))*width))-dropSize*brim;
    float ball=min(roll,head);
    float join=.000136f;
    return min(film,ball)-.25f*join*sq(max(0.f,1.f-abs(film-ball)/join));
}
// 從水膜兩側尋找交點。貼水的掠射光會先經過前緣，再透過後緣看見倒影。
inline float crownHit(float3 o,float3 d,float tm,float stop,bool inside,thread float3& normal){
    float a=tm-.43f;
    if(a<=.003f||a>=.193f)return stop;
    o.xz-=IMPACT;
    float r=.00739f+.073f*a;
    float3 inv=1.f/select(d,float3(1.e-7f),abs(d)<1.e-7f);
    float3 p=(float3(-r,-.00071f,-r)-o)*inv;
    float3 q=(float3(r,.0091f,r)-o)*inv;
    float3 lo=min(p,q),hi=max(p,q);
    float s=max(.000002f,max(max(lo.x,lo.z),lo.y));
    float end=min(stop,min(min(hi.x,hi.z),hi.y));
    if(s>=end)return stop;
    float sign=inside?-1.f:1.f;
    for(int i=0;i<155&&s<end;i++){
        float3 pos=o+d*s;
        float v=crownDistance(pos,a)*sign;
        if(v<.0000031f){
            if(pos.y<-.00037f||crownH(a,atan2(pos.z,pos.x))<.00116f)return stop;
            float3 e=float3(.000013f,0,0);
            float3 n=float3(crownDistance(pos+e.xyz,a)-crownDistance(pos-e.xyz,a),
                            crownDistance(pos+e.zxy,a)-crownDistance(pos-e.zxy,a),
                            crownDistance(pos+e.yzx,a)-crownDistance(pos-e.yzx,a));
            normal=oriented(safeUnit(n),d);
            return s;
        }
        s+=max(.0000031f,v*.512f);
    }
    return stop;
}
inline float dropWave(float2 p,float t){
    float a=t-.43f;
    if(a<0||a>3.7f)return 0;
    float2 delta=p-IMPACT;
    float r=length(delta);
    float front=r-.361f*a;
    float rings=sin(front*311.f+22.71f*a)*gauss(front/(.016f+.127f*a))*.000286f;
    float film=r-.596f*a;
    rings+=sin(film*569.f+67.1f*a+.36f)*gauss(film/(.0126f+.046f*a))*.000093f*exp(-4.3f*a);
    float lead=r-.81f*a;
    rings+=sin(lead*866.f+143.2f*a+1.33f)*gauss(lead/(.013f+.083f*a))*.000027f*exp(-5.8f*a);
    rings*=exp(-a*1.98f)*fade(0,.049f,a);
    float w=atan2(delta.y,delta.x);
    float h=crownH(a,w);
    float collar=r-crownR(a,w);
    float crown=.186f*h*gauss((collar+min(.00571f,h)*.37f)/.00121f);
    return rings+crown+.0073f*gauss(r/.0023f)*gauss((a-.158f)/.033f)-.0036f*gauss(r/.0059f)*gauss((a-.035f)/.036f);
}
// 三個水域分別以 1、4、22 公分取樣。擷取絕對時刻，以最近一格的速度內插曝光時間。
inline float4 poolState(texture2d_array<float> fields,float2 p,float tm){
    int i=p.y<5.f?0:(p.y<39.f?1:2);
    float window=i==0?fade(8.8f,8.98f,tm):i==1?1-fade(5.04f,6.0f,tm)+fade(20.48f,20.98f,tm):1-fade(13.02f,14.f,tm);
    if(window>=1.f)return 0;
    float2 uv=i==0?(p-float2(-1.96,-.7))/4.16f:i==1?(p-float2(-.6,24.65))/16.64f:(p-float2(lakeFieldX(),lakeFieldZ()))/lakeFieldSize();
    float edge=.5f-max(abs(uv.x-.5f),abs(uv.y-.5f));
    if(edge<=0.f)return 0;
    float4 m=fields.sample(linearEdge,uv,i,level(0));
    m.x+=clamp(tm-round(tm*60.f)/60.f,-.00417f,.00417f)*clamp(m.y,-3.f,3.f);
    return m*fade(0.f,.052f,edge)*(1.f-window);
}
// 公分級波峰隨相鄰的波包收縮或擴張。焦散與主射線使用同一個平滑
// 高度場，避免把亮紋固定在斜坡上或在相機跨過水面時交換兩套法線。
inline float capillaryRidge(float2 p,float t){
    float2 q=p*float2(9.61f,10.53f);
    q+=.096f*float2(sin(.38f*q.y+2.86f*t),sin(.54f*q.x-3.13f*t));
    int2 cell=int2(floor(q));
    float2 w=fract(q)-.5f;
    float dist=12.f;
    for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
        int2 offset=int2(i,j);
        float phase=TAU*chash(cell+offset);
        float2 v=float2(offset)-w+.293f*sin(float2(phase,phase*4.7f)+t*float2(2.31f,-2.94f));
        float gap=sq2(v);
        float h=max(0.f,.177f-abs(gap-dist));
        dist=min(gap,dist)-h*h*(.25f/.177f);
    }
    return dist-.19f;
}
inline float wave(float2 p,float t,texture2d_array<float> fields){
    float k=fade(3.f,31.f,p.y);
    float scale=mix(.091f,1.f,k);
    float2 q=p/scale;
    float s=t*mix(1.7f,1.f,k);
    float h=.009f*sin(dot(q,float2(1.5,.77))-s*1.61f)+.007f*sin(dot(q,float2(-.65f,2.74))+s*1.52f);
    h+=.0034f*sin(dot(q,float2(-5.44f,1.43f))+s*2.07f+2.47f*noise2(q*1.36f+s*.3f));
    h+=.024f*(noise2(float2(q.x*1.07f,q.y*2.3f)+float2(.3f*s,-.48f*s))-.5f);
    h+=.0047f*(noise2(q*6.4f+.31f*s)-.5f);
    float4 state=poolState(fields,p,t);
    float current=fade(7.5f,47.f,p.y);
    // 淺灘的毛細波和水滴的重力波共用水面法線，倒影、焦散與水線同步改變。
    float capillary=0;
    if(p.y<4.86f){
        float tide=fade(4.86f,2.74f,p.y);
        float wriggle=2.76f*noise2(p*7.7f+t*.84f)+.52f*sin(t*3.13f+p.x*21.2f);
        float fine=dot(p,float2(-98.2f,134.4f))-48.33f*t+.82f*wriggle;
        float cross=dot(p,float2(59.41f,93.2f))-34.67f*t+1.71f*wriggle;
        float mid=dot(p,float2(-19.43f,51.3f))+22.4f*t+1.3f*noise2(p*6.42f+t*.42f);
        float gain=.56f+.73f*noise2(p*2.16f-.72f*t);
        capillary=tide*gain*(.00149f*sin(mid)+.00109f*sin(cross)+.00065f*sin(fine)+.00036f*sin(dot(p,float2(142.3f,88.6f))+48.f*t-1.2f*wriggle))*
            mix(.156f,.261f,fade(.04f,1.05f,p.y));
        float run=fade(.54f,1.06f,p.y)*fade(2.81f,1.84f,p.y);
        if(run>.001f)capillary+=.00673f*capillaryRidge(p,t)*run;
        float still=fade(.156f,-.042f,p.y);
        float lens=fade(-.038f,-.121f,p.y)*fade(-.431f,-.231f,p.y);
        if(lens>.001f)capillary+=.00163f*capillaryRidge(p*3.19f,1.06f*t)*lens;
        float ledge=fade(.007f,.046f,p.x)*fade(-.197f,-.104f,p.y)*fade(.173f,.086f,p.y);
        if(ledge>.001f){
            float wave=sin(dot(p,float2(118.6f,411.53f))-80.37f*t+1.79f*wriggle);
            float crossRipple=sin(dot(p,float2(-74.91f,187.4f))+48.79f*t-.69f*wriggle);
            capillary+=ledge*(.000071f*wave+.000107f*crossRipple+.000046f*sin(dot(p,float2(-182.f,674.f))+91.f*t+2.31f*wriggle)
                +.000038f*sin(dot(p,float2(276.f,832.f))-134.f*t+3.41f*wriggle)
                +.000041f*sin(dot(p,float2(-312.f,58.f))+59.f*t+2.84f*noise2(31.f*p+.31f*t))
                +.000197f*capillaryRidge(p*6.84f,t*.917f))*(.46f+.81f*noise2(13.7f*p+.14f*t));
        }
        float ridge=sin(dot(p,float2(-24.f,317.f))+63.2f*t+1.83f*wriggle);
        float wrinkle=sin(dot(p,float2(71.f,219.f))-51.8f*t+wriggle);
        capillary+=still*(.000077f*ridge+.000098f*wrinkle);
        float calm=1.f-.913f*gauss(length(p-IMPACT)*8.14f);
        capillary*=calm;
        capillary+=.000101f*tide*sin(dot(p,float2(36.7f,181.6f))+43.72f*t+3.17f*wriggle)*fade(-.11f,.25f,p.y);
    }
    if(p.y>26.f&&p.y<38.f){
        float power=gauss((p.y-31.84f)*.384f)*gauss((p.x-6.98f)*.259f);
        float2 drift=p+float2(.11f,.79f)*t;
        float2 wobble=float2(noise2(drift*1.74f),noise2(p*3.71f+.34f*t))-.5f;
        float2 front=drift+float2(.123f,.186f)*wobble;
        float chop=noise2(front*float2(3.41f,8.27f)+float2(-.31f,.17f)*t);
        float rush=noise2(front*float2(8.17f,17.64f)+2.41f*chop-.39f*t);
        float lace=noise2((front+float2(-.31f,.17f)*p.y)*25.f+float2(chop,rush)*.91f);
        float steepness=.99f+.48f*sat(abs(state.y));
        float2 sweep=front*float2(18.51f,37.14f)+.83f*float2(rush,chop);
        float bubbles=noise2(sweep+1.66f*t)+.63f*noise2(sweep.yx*1.83f-3.81f*t);
        float veer=noise2(float2(sweep.x-.66f*sweep.y,sweep.y+1.4f*sweep.x)*2.38f+t*5.4f);
        capillary=power*steepness*(.041f*(chop-.5f)+.0096f*(rush-.5f)+.00296f*(lace-.5f)+.00214f*(bubbles-.815f)+.00107f*(veer-.5f));
    }
    float2 w=float2(q.x+.91f*q.y,q.y-.56f*q.x);
    h+=.0028f*(sin(w.x*5.87f-4.32f*s+1.94f*noise2(q+s*.17f))+
                .56f*sin(w.y*12.46f+7.77f*s+3.13f*noise2(q*2.19f-s*.71f)));
    h+=.0025f*current*(noise2(float2(w.x*6.2f,w.y*13.7f)+float2(-s*2.1f,s*3.7f))-.5f);
    float calm=fade(35.f,43.f,p.y);
    float skyline=fade(.052f,.31f,state.w);
    float crest=h*scale*mix(.18f,.91f,fade(.74f,22.f,p.y))*(1.f-calm*(.29f-.24f*skyline));
    float ripple=sin(dot(p,float2(1.67f,5.74f))-7.54f*t+noise2(p*.14f)*1.23f);
    crest+=calm*(.00371f*ripple+.0036f*sin(p.y*2.18f-4.38f*t-.74f*p.x));
    if(p.y>35.f){
        // 來自兩岸、波長介於十公分至一公尺的波群。各成分以重力與表面
        // 張力合成的角速度傳播，在同一高度場中留下可折射的細波紋。
        float2 drift=p+float2(.064f,.176f)*t;
        float swash=noise2(drift*.72f+.23f*noise2(drift*2.19f));
        float cross=noise2(float2(drift.x*.56f-drift.y*1.72f,drift.y*.721f)+.17f*t);
        float2 shift=p+float2(.041f,.033f)*(float2(swash,cross)-.5f);
        float4 kx=float4(-2.76f,6.18f,12.41f,-9.73f);
        float4 kz=float4(9.67f,14.94f,-22.71f,38.52f);
        float4 k=sqrt(kx*kx+kz*kz);
        float4 omega=sqrt(9.81f*k+7.3e-5f*k*k*k);
        float4 phase=kx*shift.x+kz*shift.y+omega*t+float4(1.73f,.93f,2.97f,1.97f)*swash;
        float4 packet=sin(phase)+.078f*sin(phase*2.f+.41f);
        float spray=sin(11.16f*shift.x+62.83f*shift.y+t*25.38f-3.66f*cross);
        float relief=.46f+.96f*swash+.17f*cross;
        float energy=mix(.79f,.413f,fade(69.f,89.f,p.y))*(.56f+.72f*relief*relief);
        crest+=calm*energy*(dot(packet,float4(.00141f,.00086f,.00053f,.000271f))+.000107f*spray);
        float lee=gauss((p.x-10.44f-.152f*(p.y-48.f))*.241f)*gauss((p.y-49.06f)*.148f);
        // 靠瀑布的一側，岩脊背風面留下較長的反射。
        float shoal=gauss((p.x-18.91f-.373f*(p.y-59.f))*.19f)*gauss((p.y-59.3f)*.079f);
        crest*=(1.f-.44f*lee)*(1.f-.362f*shoal);
    }
    float meniscus=state.w*mix(.00131f,.011f,current);
    crest*=mix(.27f,1.f,fade(.13f,1.13f,p.y));
    return crest+capillary+state.x+meniscus+(t<4.3f?dropWave(p,t):0.f);
}
inline float surfaceT(float3 o,float3 d,float t,float stop,texture2d_array<float> fields){
    float h0=o.y-wave(o.xz,t,fields);
    if(h0*d.y>=0||abs(d.y)<.00001f)return stop;
    float s=clamp(-o.y/d.y,0.f,stop);
    if(o.z<.54f&&o.z>-.44f&&d.y<-.001f&&h0>0.f&&t<4.3f){
        // 第一個過零點必須從水面上方開始找。只從漣漪的包圍圓進入會跳過
        // 近處已經穿過的水面，並在整段圓弧上取到相同的反射方向。
        float axis=dot(d.xz,IMPACT-o.xz)/max(.0001f,sq2(d.xz));
        bool splash=t>.43f&&t<.714f&&sq2(o.xz+d.xz*axis-IMPACT)<.000531f;
        float top=splash?.0097f:.0036f,base=splash?.0051f:.0036f;
        float left=max(.000006f,(o.y-top)/-d.y),end=min(stop,(o.y+base)/-d.y);
        if(left>=end)return stop;
        float start=left;
        int steps=clamp(int(ceil((end-start)*(splash?1850.f:714.f))),5,114);
        for(int step=1;step<=steps;step++){
            float right=mix(start,end,float(step)/float(steps));
            float3 p=o+right*d;
            if(p.y<wave(p.xz,t,fields)){
                for(int refinement=0;refinement<9;refinement++){
                    float mid=(left+right)*.5f;
                    float3 q=o+mid*d;
                    if(q.y>wave(q.xz,t,fields))left=mid;else right=mid;
                }
                return (left+right)*.5f;
            }
            left=right;
        }
        return stop;
    }
    float maxWave=t>10.f&&t<22.f?.269f:.051f;
    if(s>=stop&&abs(o.y+d.y*stop)>maxWave)return stop;
    // 湍流區需找到眼前第一道浪，直接迭代可能跳到後面的波谷。
    if(o.z>26.2f&&o.z<34.f&&o.y>0&&d.y<-.001f){
        float lo=max(0.f,(o.y-.27f)/-d.y),hi=min(stop,(o.y+.27f)/-d.y);
        if(lo<hi&&(o.z+d.z*lo)<37.f){
            float l=lo;
            int taps=clamp(int(9.f*(hi-lo)),9,32);
            for(int i=1;i<=taps;i++){
                float r=mix(lo,hi,float(i)/taps);
                float3 p=o+d*r;
                if(p.y<wave(p.xz,t,fields)){
                    for(int b=0;b<7;b++){
                        float m=.5f*(l+r);
                        float3 q=o+d*m;
                        if(q.y>wave(q.xz,t,fields))l=m;else r=m;
                    }
                    return .5f*(r+l);
                }
                l=r;
            }
            return stop;
        }
    }
    for(int i=0;i<4;i++){
        float w=wave(o.xz+d.xz*s,t,fields);
        s=mix(s,clamp((w-o.y)/d.y,0.f,stop),.86f);
    }
    return s>.00002f?s:stop;
}
inline float3 waveNormal(float2 p,float t,float footprint,texture2d_array<float> fields){
    float e=clamp(max(footprint*.35f,.00021f+.001f*fade(1,16,p.y)),.00016f,.067f);
    float2 s=float2(e,0);
    float2 g=float2(wave(p+s.xy,t,fields)-wave(p-s.xy,t,fields),wave(p+s.yx,t,fields)-wave(p-s.yx,t,fields));
    return safeUnit(float3(-g.x,2*e,-g.y));
}
inline float sphereT(float3 o,float3 d,float3 p,float r){
    float3 v=p-o;
    float a=dot(d,v);
    float disc=r*r-sq3(v-d*a);
    if(a<.0001f||disc<0)return 1e5f;
    float hit=a-sqrt(disc);
    return hit>.00001f?hit:1.e5f;
}
inline float bead(float3 o,float3 d,float tm,float stop,thread float3& n,thread float& radius,
                  device const float4* attached,int count){
    float dt=tm-.43f;
    float best=stop;float3 pos=0;
    if(dt>-.221f&&tm<.81f){
        float a=dt*(dt<0?.326f:.732f);
        float3 x=float3(IMPACT.x,dt<0?.0018f-2.39f*a-4.905f*a*a:.0018f+.488f*a-4.905f*a*a,0);
        float hit=sphereT(o,d,x,dt>0?.00211f:.00244f);
        if(hit<best&&x.y>.002f){best=hit;pos=x;}
        if(dt>.021f&&dt<.31f)for(int i=0;i<11;i++){
            float a=TAU*(i+.3f)/11.f,r=.0067f+dt*(.087f+.078f*rnd(37+i));
            float3 c=float3(IMPACT.x+r*cos(a),.0014f+dt*(.361f+.124f*rnd(74+i))-4.905f*dt*dt,r*sin(a));
            float z=sphereT(o,d,c,(.000146f+.000211f*rnd(i+8))*fade(.021f,.034f,dt)*fade(.14f,.068f,dt));
            if(z<best&&c.y>.003f){best=z;pos=c;}
        }
    }
    if(tm>3.9f&&tm<7.36f)for(int i=0;i<roofDropCount;i++){
        auto bead=roofDrop(i);
        float age=tm-float(bead.tick)/120.f;
        if(age<-.19f||age>.337f)continue;
        float radius=bead.r*(age<0?1.f:.67f);
        float y=age<0?-.001f-age*(2.77f+4.9f*age):-.031f*(1.f-exp(-49.f*age))+.091f*age;
        float3 c=float3(bead.x+.031f*age,y,bead.z-.017f*age);
        float z=sphereT(o,d,c,radius);
        if(z<best&&abs(c.y)>1.31f*radius){best=z;pos=c;}
    }
    if(tm>3.36f&&tm<8.14f)for(int i=0;i<54;i++){
        float u=rnd(499+i);
        float3 c=float3(.056f+u*.25f+.06f*sin(3*tm+float(i))-.574f*float(i%3==1),
            -.48f+.494f*fract(rnd(i+552)+tm*(.12f+.34f*u)),.92f+rnd(i+132)*2.16f);
        float r=.00036f+.00273f*sq(rnd(i+346));
        float z=sphereT(o,d,c,r);
        if(z<best&&c.y<-r){best=z;pos=c;}
    }
    if(tm>3.36f&&tm<6.96f&&d.z>0&&o.z<1.76f){
        // 部分較大的氣泡在浮力超過附著力後脫離切面。以終端速度限制上升的速率。
        for(int i=0;i<count;i++){
            float4 b=attached[i];
            float3 c=b.xyz;
            if(i%9==3){
                float age=max(0.f,tm-4.1f-2.34f*rnd(i+4602));
                float lift=age-.037f*(1-exp(-age/.037f));
                c.y+=lift*(.149f+18.f*b.w);
                c.x+=lift*(.012f*sin(9.12f*age+i)-.022f);
                c.z-=lift*.0134f;
            }
            float z=sphereT(o,d,c,b.w);
            if(z<best&&c.y<-b.w){best=z;pos=c;}
        }
    }
    if(best<stop){
        float3 span=o+d*best-pos;
        radius=length(span);
        n=safeUnit(span);
    }
    return best;
}
inline float3 sublight(float3 p){
    float w=fade(4.f,26.f,p.z);
    float shallows=gauss((p.z-76)*.077f)*gauss((p.x+.32f)*.061f);
    float shaft=gauss((p.x-9.36f+.38f*(p.z-63.4f))*.216f)*gauss((p.z-65.7f)*.071f);
    float patch=fbm(p.xz*.149f);
    float k=beam(projection(p+Y*9));
    float3 background=float3(.001f,.040f,.071f)*(.24f+.53f*patch+.26f*k);
    float3 haze=float3(.0007f,.294f,.327f)*shallows*(.26f+.67f*fade(.4f,.7f,patch));
    haze+=float3(.001f,.246f,.277f)*shaft*(.16f+.86f*patch);
    float west=gauss((p.x+13.04f)*.117f)*gauss((p.z-89.21f)*.073f);
    float cove=gauss((p.x-9.81f)*.072f)*gauss((p.z-83.6f)*.092f);
    float ridge=gauss((p.x-16.1f+1.19f*(p.z-58.8f))*.132f)*gauss((p.z-57.f)*.086f);
    haze+=float3(.009f,.119f,.089f)*(.734f*west+.62f*cove+.247f*ridge)*(.36f+.92f*patch);
    if(p.x>19.f&&p.z>58.f){
        // 湖水的含氣量在瀑腳最高，低頻泡沫會散射來自上方的冷光。
        float2 side=float2(alongX(),alongZ());
        float2 west=p.xz-float2(shoreX(),shoreZ());
        float s=dot(west,side),t=dot(west,float2(side.y,-side.x));
        float near=t-lipOffset(s);
        float scatter=0;
        for(int i=lowerCount+feedCount;i<streamCount;i++){
            float width=distWidth(i);
            scatter+=(.064f+.39f*width)*gauss((s-distLip(i))/(1.72f+width*1.33f));
        }
        haze+=float3(.023f,.052f,.064f)*scatter*gauss((near-4.13f)*.133f)*(.26f+.94f*patch)*fade(19.f,27.f,p.x);
    }
    return mix(float3(.001,.0094,.016),background+haze,w);
}
// 積分水簾厚度。離開岩唇後的水按自由落體加速，愈近水面的水柱愈破碎。
inline float4 over(float4 front,float4 back){return front+(1-front.a)*back;}
// 高處岩口的水先以連續水膜越過岩唇，離開後才逐漸捲入空氣。
// 發射時間控制缺口與水筋，沿飛行方向加速並展寬，避免所有高度等速捲動。
inline float jetGap(float3 q,float tm,int i,thread float& age){
    float s=q.x;
    float width=distWidth(i);
    age=spillAge(max(0.f,fallHead(i,s)-q.y));
    float birth=tm-age;
    return q.z-fallLip(i,s)-age*distalSpeed(s,birth,width);
}
// 岩唇越過的同一束水裡，大水團的形狀會一路跟著質心下落。
// 只將最外側的碎滴以局部體積速度吹散，保留水束內部的明暗結構。
inline float2 clumps(float s,float age,float time,float cone,float seed,RockMaps maps){
    float birth=time-age;
    float2 p=float2(s+.117f*seed,-birth);
    float slope=fbm(p*float2(2.21f,5.73f)+.63f);
    float ripple=noise2(p*float2(5.52f,11.31f)+1.43f*slope);
    float2 wander=float2((slope-.51f)*.26f+(ripple-.53f)*.061f,(ripple-.53f)*.018f);
    float2 uv=(p+wander*min(age,1.36f))*float2(.62f,4.18f);
    float lod=log2(max(1.f,cone*396.f));
    float net=maps[23].sample(mirror,uv,level(lod)).r;
    float foam=maps[18].sample(mirror,uv*1.67f+.144f,level(lod+.64f)).r;
    float spray=maps[11].sample(mirror,uv*.647f-.68f,level(lod-.487f)).r;
    float strand=fbm(uv*float2(16.14f,5.17f)+ripple+net*.51f);
    float surge=fade(.27f,.68f,.51f*slope+.29f*ripple+.42f*net+.13f*spray);
    float lobe=fade(.299f,.691f,.52f*net+.31f*foam+.13f*spray+.56f*strand+.07f*slope);
    float light=.13f*foam+.29f*spray+.48f*net+.44f*sq(lobe);
    return float2(surge*.64f+.47f*lobe,light);
}
inline float4 streamLight(float3 q,float3 d,float age,float time,int i,float cone,RockMaps maps){
    float width=distWidth(i),center=distLip(i);
    float rise=q.y-fallBottom(i),head=fallHead(i,q.x)-q.y;
    if(head<-.073f||rise<-.086f)return 0;
    float birth=time-age;
    float thin=fade(1.18f,.082f,width);
    float free=fade(.079f,1.17f,age*(1.f+.39f*thin));
    float drift=(noise2(float2(4.1f*q.x,birth*3.41f))-.5f)*.203f*age;
    float split=sin(q.x*3.11f+center*.87f-.41f*birth)*sin(q.x*1.39f+.361f*birth);
    float s=q.x+1.21f*drift+.113f*age*sin(3.18f*birth+center)+.063f*sq(age)*split;
    float flux=distalFlux(s,birth,width);
    float r=abs(s-center)/(.049f*age+width*(.99f-.167f*free+.072f*flux));
    if(r>1.6f)return 0;
    float surge=noise2(float2(1.68f*s+.54f*drift,birth*.874f));
    float twist=fbm(float2(7.74f*s+drift*.78f,2.3f*birth));
    float eddies=fbm(float2(9.21f*s+drift*1.61f,7.13f*birth));
    float fringe=fade(1.071f+.13f*free,.84f-.38f*free,r+.37f*(twist-.54f));
    float height=fade(-.06f,.027f,head);
    float2 uv=float2(.297f*s+drift*.274f,-birth*.657f+.117f*surge);
    float lod=clamp(log2(max(.1f,cone*301.f)),0.f,9.f);
    float lace=maps[19].sample(mirror,uv,level(lod)).r;
    float mist=maps[11].sample(mirror,uv*float2(2.28f,1.43f)+.721f,level(lod+.88f)).r;
    float fly=maps[23].sample(mirror,uv*float2(1.44f,3.22f)+.14f*twist,level(lod+.56f)).r;
    float flow=fade(.13f,.71f,.63f*twist+.49f*surge);
    float bunch=fade(.31f,.67f,eddies*.61f+flow*.32f+.26f*mist+.37f*fly);
    float clear=fade(.73f,.14f,age);
    float net=(.21f+.59f*flow+.83f*lace+.47f*mist)*mix(1.28f,.16f+.86f*fly+.63f*bunch,free);
    float channel=fade(.19f,.98f,flux+.21f*twist-.17f*free);
    float fracture=fade(.26f,.78f,.21f*lace+.37f*twist+.34f*eddies+.21f*fly+.23f*flux);
    float notch=.163f+.78f*fracture+.27f*sq(channel);
    float thickness=height*fringe*net*(1.16f-.43f*thin)*(1-.86f*free)*notch*(.17f+.817f*flux);
    // 流量分布與飄移分開計算。較厚的水保留凝聚的水核，稀薄的水
    // 從兩股之間的空隙先破開。孔緣亮線跟著發射時刻向下加速。
    float lobeMass=fade(.147f,1.06f,flux);
    float neck=lipChannel(s,width);
    float lattice=fade(.12f,.76f,.57f*eddies+.361f*twist+.21f*lace);
    float membrane=fade(.161f,.73f,.36f*lobeMass+.54f*neck+.421f*lattice-free*.571f);
    float alpha=1-exp(-thickness*membrane/max(.49f,abs(d.z)));
    float lights=powr(lace+.18f*twist,3.4f)+powr(mist,4.14f);
    float rim=fade(.57f,1.05f,r);
    float facing=.382f+.61f*surge+.57f*twist+.23f*rim;
    float crest=gauss(.84f*head);
    float silver=(.34f+.76f*lace+.41f*mist+.21f*flow+.41f*fly)*facing;
    float3 col=mix(float3(.071f,.164f,.237f),float3(.29f,.437f,.601f),sat(.39f*flow+.18f*rim+.22f*clear+.57f*bunch));
    col*=silver*(.93f+.16f*crest);
    col+=float3(.63f,.83f,1.f)*(.143f*sq(flow)+.12f*crest)*(.67f+twist);
    col+=GOLD*(.049f*crest+.611f*lights)*(.27f+.73f*clear);
    float3 light=float3(.581f,.783f,.931f)*powr(sat(1.74f*fly+.39f*twist+.34f*flux-.31f),3.6f);
    col+=light*(.064f+.31f*free)*(.29f+.74f*twist);
    float weather=fade(.26f,.73f,.47f*eddies+.34f*flow+.19f*rim+.44f*fly+.13f*twist);
    float2 lobes=clumps(q.x,age,time,cone,center,maps);
    float breaking=fade(.054f,.55f,age);
    float dense=fade(.41f,.86f,lobes.x+.131f*flow);
    float core=fade(1.29f,.46f,r)*height;
    float filmWeight=fade(.33f,.818f,lobes.x*.76f+.27f*twist+.121f*flux);
    float strands=fade(.29f,.63f,flow*.276f+twist*.386f+.18f*lobes.y+.17f*channel+.18f*lace);
    float body=mix(.181f+.676f*strands,1.f,1.f-thin);
    alpha=sat(alpha*(.568f+.517f*dense)+breaking*core*body*(.174f+.63f*filmWeight)*(.14f+.831f*lobes.y));
    float3 white=float3(.139f,.208f,.253f)*(.132f+.68f*lobes.y+.912f*sq(lobes.y));
    col=mix(col*(.124f+.045f*channel+.121f*weather),white,.47f*breaking+.157f*dense);
    col*=.74f+.21f*strands;
    // 入水角由岩唇的坡度與離岸初速決定。越過池緣後，法線跟著
    // 重力加速而轉向谷底，先映出上空的冷光，再映出對岸的岩層。
    if(head<6.41f){
        float step=.043f;
        float dh=(fallHead(i,q.x+step)-fallHead(i,q.x-step))/(2.f*step);
        float dz=(fallLip(i,q.x+step)-fallLip(i,q.x-step))/(2.f*step);
        float speed=distalSpeed(q.x,birth,width);
        float tilt=speed/(.4f+9.80665f*age);
        float ripple=fbm(float2(q.x*8.91f,7.f*birth)+.61f*surge);
        float3 n=safeUnit(float3(-dz-tilt*dh+.536f*(twist-.51f),tilt+.192f*(ripple-.53f),1.f));
        n=oriented(n,d);
        float3 returned=reflect(d,n);
        float specular=fren(sat(-dot(n,d)),.75f);
        float highlight=gauss((returned.y-.573f)*2.73f);
        float narrow=fade(.241f,.768f,surge*.41f+twist*.32f+.57f*ripple+.18f*lace);
        float arcing=fade(6.41f,.08f,head);
        float surface=height*fade(1.214f,.72f,r)*arcing*sat(.327f+.614f*flux);
        float gaps=fade(.31f,.77f,.496f*surge+.398f*twist+.16f*ripple+.21f*fly+.091f*flux);
        float deep=fade(.116f,.716f,age);
        float strength=(.131f+.77f*narrow)*(.19f+.931f*gaps);
        float sheet=surface*strength;
        float3 rimColor=float3(.174f,.292f,.396f)*(.44f+.613f*fly+.491f*narrow);
        float3 reflection=float3(.412f,.576f,.687f)*(
            .19f*specular+.47f*highlight+1.21f*sq(lace)+(.112f+.216f*weather)*sq(lobes.y));
        float3 sunlight=float3(.99f,.758f,.561f)*powr(sat(dot(returned,safeUnit(float3(-.7f,.561f,.643f)))),37.f);
        float3 crestCol=rimColor*(.341f+.662f*deep)+reflection+sunlight*(.16f+.82f*lace);
        col=mix(col,crestCol,sat(sheet*(.831f+.18f*thin)));
        alpha+=(1.f-alpha)*sat(sheet*(.88f+.561f*thin));
        if(lowerLip(i)){
            // 低池分出的水在槽溝內分成細股，水柱之間仍看得見後方的濕壁。
            float notch=fbm(float2(14.7f*s+.361f*flux,2.86f*birth)+twist*.41f);
            float rope=fade(.327f,.781f,.63f*notch+.257f*twist+.23f*lobes.y+.081f*channel);
            float neck=fade(1.04f,.36f,r+.187f*(twist-.51f));
            alpha*=(.21f+.81f*rope)*(.23f+.779f*neck);
            col*=.214f+.537f*rope;
        }
    }
    float feed=fade(.063f,.73f,age)*(.31f+.69f*free);
    float holes=fade(.207f,.68f,.541f*membrane+.266f*twist+.392f*lobeMass+.073f*lace);
    float rope=(.074f+.926f*holes)*(.127f+.873f*sat(.817f*neck+.46f*lobeMass));
    float intact=fade(.088f,.816f,age)*fade(1.06f,.84f,r);
    alpha*=mix(.33f+.67f*neck,rope,.47f+.53f*feed);
    float plume=fade(.33f,.772f,.434f*eddies+.371f*twist+.19f*lobes.y+.233f*flow+.166f*flux);
    float shred=fade(.317f,.843f,.43f*twist+.521f*mist+.22f*eddies+.26f*surge);
    col*=.58f+.237f*plume+.19f*shred+.097f*thin;
    col+=float3(.37f,.473f,.537f)*intact*rope*(.036f+.128f*sq(plume)+.204f*sq(lattice))*sq(shred);
    return float4(col*alpha,alpha);
}
// 落差越大，水束的初速差便把水膜拉成有厚度的飛沫。對每一小段光程
// 分別求發射位置與空氣阻力下的滯後，連同後方的濕岩一起積分透射率。
inline float4 whiteJet(float3 q,float age,float time,int i,float gap,float stride,float cone,RockMaps maps){
    float height=q.y-fallBottom(i);
    if(age<.14f||height<-.04f)return 0;
    float center=distLip(i),width=distWidth(i);
    float thin=fade(1.644f,.18f,width);
    float aerate=fade(.108f,1.14f,age*(1.f+.39f*thin));
    float spread=(.078f+age*(.167f+.142f*age))*(1.f-.53f*thin);
    float base=fade(3.6f,0.f,height);
    float z=gap/spread;
    float lateral=abs(q.x-center)-width;
    if(abs(z)>2.83f||lateral>spread*2.4f)return 0;
    float slip=time-age-.064f*age*age-.063f*z*age;
    float s=q.x+z*.106f*age+.164f*sin(2.81f*slip+.43f*center)*age;
    float flux=distalFlux(s,slip,width);
    float rip=noise2(float2(1.46f*s+z*.38f,slip*3.471f));
    s+=age*(.081f*sq(2*rip-1.f)+.105f*sin(7.381f*slip+2.f*z+4.37f*q.x));
    float2 eddy=float2(s*1.61f+.27f*z,-slip*4.36f+z*.181f);
    float fold=fbm(eddy);
    float braid=noise2(float2(.71f*s+fold*.36f,slip*.49f-.19f*z));
    float strand=fbm(eddy*float2(2.43f,1.43f)+.32f*fold+.31f*z);
    float jitter=fold*.61f+strand*.56f-.58f;
    float r=abs(s-center)/(width*(.928f+.013f*age)+.07f*spread);
    float edge=max(0.f,r-.67f)*width/max(.057f,.271f*width+.38f*spread);
    float cut=gauss(edge+2.1f*jitter+.68f*(rip-.5f));
    float plume=gauss(1.134f*z+2.26f*jitter)*cut;
    float fine=gauss((z-.46f*braid-.231f)*.77f)*gauss(max(0.f,r-.43f)*width/(.577f*width+.71f*spread));
    float pair=.43f+.38f*braid;
    float lod=log2(max(1.f,cone*227.f));
    float2 uv=float2(.339f*s+.044f*z,-.83f*slip+.095f*z);
    uv+=float2(.18f,.127f)*jitter+.036f*fold;
    float burst=maps[23].sample(mirror,uv,level(lod)).r;
    float spray=maps[18].sample(mirror,uv*2.78f+.74f,level(lod+1.35f)).r;
    float brine=maps[19].sample(mirror,float2(uv.x*1.67f,uv.y*.47f)+.341f,level(lod+.81f)).r;
    float cloud=fade(.533f,.776f,fold*.42f+strand*.41f+burst*.43f+spray*.32f+brine*.31f);
    float texture=(.012f+.94f*cloud+.55f*burst+.56f*spray+.37f*brine);
    float pocket=fbm(float2(s*3.24f+.18f*z-.27f*fold,slip*2.12f+.24f*strand));
    float bundle=fade(.346f,.683f,pocket+.21f*jitter);
    float churn=fbm(float2(3.11f*s+1.383f*z,slip*4.17f+.61f*z)+1.53f*jitter+.417f*braid);
    float lace=fade(.269f,.781f,.39f*churn+.54f*fold+.41f*burst+.12f*spray);
    float breakup=sat(.81f*lace+.63f*sq(bundle)+.23f*flux);
    float density=aerate*(.81f-.31f*thin)/(.154f+spread)*(.066f+1.28f*breakup*breakup)*
        (.19f+1.02f*flux)*(.217f+1.043f*rip);
    float mass=plume*texture*(.43f+.77f*pair)+fine*(.003f+.021f*cloud+.094f*base);
    float skirt=gauss((z-1.34f*fold-.211f)*1.41f)*gauss((r-1.01f)*width/(.14f+.73f*spread));
    mass+=skirt*(.024f+.742f*sq(lace))*(.071f+.93f*spray);
    float2 clump=clumps(q.x,age,time,cone,center,maps);
    float continuity=fade(.184f,.83f,clump.x+.176f*rip);
    float packed=fade(.17f,.76f,clump.y+.12f*strand);
    float channel=lipChannel(s,width);
    float drift=fade(.73f,1.93f,age);
    float shed=fade(.141f,.824f,.53f*packed+.41f*rip+.21f*strand+.13f*cloud);
    float grouping=fade(.234f,.991f,.44f*channel+.59f*flux+.17f*continuity+.151f*brine);
    float neck=mix(.091f+.959f*grouping,.26f+.87f*sq(grouping),drift);
    float atomize=(.31f+.87f*sq(shed))*(.73f+.43f*continuity);
    mass*=neck*atomize;
    float alpha=1-exp(-density*mass*stride*(.203f+.61f*continuity+1.06f*sq(packed))*(1.f-.47f*thin));
    float silver=.057f+.77f*burst+.69f*spray+.37f*strand+.34f*cloud+.37f*brine;
    float shade=.42f+.43f*braid+.27f*fold+.27f*fade(-1.2f,.72f,z);
    float3 col=float3(.144f,.204f,.257f)*silver*shade*(.739f+.49f*base);
    float hot=fade(.55f,.88f,lace*.46f+.21f*burst+.15f*spray+.31f*churn+.373f*braid);
    col+=float3(.112f,.153f,.191f)*sq(hot)*(.21f+skirt+.34f*flux)*(.43f+.69f*breakup);
    float wave=fbm(float2(6.16f*s+1.34f*fold,slip*16.1f+.44f*braid)+.17f*z);
    float ripple=fade(.211f,.71f,.76f*wave+.38f*burst+.13f*spray);
    float spark=fade(.43f,.84f,burst+.16f*brine+.41f*strand+.41f*spray);
    float3 glints=powr(sat(spark+.37f*sq(ripple)),3.f)*float3(.061f,.122f,.171f);
    float3 drop=(col*(.29f+.53f*ripple)+glints)*(.202f+.191f*continuity+.273f*packed);
    float shadeCore=.27f+.73f*fade(-.826f,1.24f,z);
    drop+=float3(.121f,.18f,.24f)*shadeCore*(.71f*sq(clump.y)+.29f*sq(packed));
    drop*=.544f+.17f*continuity-.136f*thin+.13f*grouping+.076f*base;
    drop+=float3(.043f,.061f,.079f)*sq(shed)*sq(clump.y)*grouping;
    return float4(drop*alpha,alpha);
}
inline float4 torrent(float3 o,float3 d,float end,float time,int i,RockMaps maps,float spread,float phase){
    float center=distLip(i),width=distWidth(i);
    float z=fallLip(i,center);
    float halfWidth=width*1.36f+1.41f,roll=min(4.1f,halfWidth*.99f);
    float3 mn=float3(center-halfWidth,fallBottom(i)-.14f,z-roll-.28f);
    float3 mx=float3(center+halfWidth,fallHead(i,center)+1.64f*halfWidth+.23f,z+roll+6.34f);
    float3 inv=copysign(1.f/max(abs(d),1.e-7f),d);
    float3 a=(mn-o)*inv,b=(mx-o)*inv;
    float3 lo=min(a,b),hi=max(a,b);
    float start=max(max(lo.x,lo.y),max(0.f,lo.z)),finish=min(min(hi.x,hi.y),min(end,hi.z));
    if(start>=finish)return 0;
    int count=clamp(int(5.f+(finish-start)*4.6f),7,74);
    float stride=(finish-start)/count;
    float4 acc=0;
    float age=0;
    float g=jetGap(o+d*start,time,i,age);
    float last=age;
    for(int j=0;j<count;j++){
        float next=start+(j+1)*stride;
        float h=jetGap(o+d*next,time,i,age);
        float t=next+(phase-1.f)*stride;
        float4 air=whiteJet(o+d*t,mix(last,age,phase),time,i,mix(g,h,phase),stride,t*spread,maps);
        if(g*h<0){
            float range=next-stride+stride*g/(g-h),span;
            float mid=jetGap(o+d*range,time,i,span);
            if(mid*h<0)range+=(next-range)*mid/(mid-h);
            else if(g*mid<0)range-=(range-next+stride)*mid/(mid-g);
            float3 q=o+d*range;
            jetGap(q,time,i,span);
            float4 sheet=streamLight(q,d,span,time,i,range*spread,maps);
            air=t<range?over(air,sheet):over(sheet,air);
        }
        acc=over(acc,air);
        if(acc.a>.994f)break;
        g=h;last=age;
    }
    return acc;
}
inline float4 vapour(float3 o,float3 d,float end,float tm,float3 center,float3 r,float density,bool lit){
    float3 q=(o-center)/r,e=d/r;
    float w=max(.0000001f,sq3(e)),mid=-dot(q,e)/w,t=clamp(mid,.0f,end);
    float3 p=q+e*t;
    if(sq3(p)>6.25f)return 0;
    float2 uv=float2(p.x-.63f*p.z+.18f*tm,p.y-.44f*tm+p.z*.51f);
    float n=fbm(uv*2.1f);
    // 取有限射線在高斯霧團內的光程，靠近霧心時保留前、後兩端的連續性。
    float span=1.24f*sqrt(w);
    // Metal 快速數學在長距離射線上可能讓雙曲正切溢位，透射率達到飽和即截斷。
    float coverage=.5f*(tanh(clamp((end-mid)*span,-7.f,7.f))+tanh(clamp(mid*span,-7.f,7.f)));
    float alpha=sat(density*exp(-sq3(q+mid*e)*1.18f)*(.43f+1.14f*n)*coverage);
    float3 c=mix(float3(.188,.36,.47),float3(.67,.583,.51),float(lit)*(.42f+.45f*n));
    return float4(c*alpha,alpha);
}
// 水柱撞擊時，先噴出貼著湖面的拋物線水花。浮起的細霧比粗水滴慢，
// 沿上升氣流捲走。取樣位置使用岩岸座標，倒影與攝影機共用同一團霧。
inline float4 plunge(float3 o,float3 d,float end,float tm,float phase,int i,float3 base,RockMaps maps,float cone){
    float width=distWidth(i);
    float height=fallHead(i,distLip(i))-fallBottom(i);
    float flux=width*sqrt(height);
    float jet=fade(.54f,9.66f,flux);
    float energy=fade(2.11f,17.96f,height);
    float size=(.458f+1.64f*jet*jet+.418f*width)*(.71f+energy*.47f);
    // 水花跟著當下的落點。較輕的懸浮水霧留在先前的落點附近，
    // 不直接套用新水團的位置，避免整片白霧跟著水柱左右搖動。
    float s=distLip(i);
    float3 recent=base;
    recent.z=(base.z+impactOffset(i,s,tm-.257f)+impactOffset(i,s,tm-.711f)+
              impactOffset(i,s,tm-1.371f))*.25f;
    float3 center=recent+float3(-.19f,.62f,.28f)*size;
    float3 extent=float3(3.01f,2.89f,2.41f)*size;
    float3 q=(o-center)/extent,e=d/extent;
    float denom=max(1.e-7f,sq3(e));
    float t=-dot(q,e)/denom;
    float delta=1.f-sq3(q+t*e);
    if(delta<0.f)return 0;
    float span=sqrt(delta/denom);
    float start=max(.0f,t-span),finish=min(end,t+span);
    if(finish<=start)return 0;
    int count=clamp(int(3+(finish-start)*3.9f/size),6,31);
    float stride=(finish-start)/count;
    float4 acc=0;
    for(int j=0;j<count;j++){
        float s=start+(j+phase)*stride;
        float3 p=(o+d*s-recent)/size;
        if(p.y<-.087f)continue;
        float front=(base.z-recent.z)/size;
        p.z-=front*fade(.463f,.031f,p.y);
        float clip=fade(1.f,.56f,sq3(q+e*s));
        float lateral=max(0.f,abs(p.x)-width*.73f/size);
        float r=length(float2(lateral,p.z));
        float height=max(0.f,p.y);
        float2 uv=float2(.46f*p.x+.87f*p.z+.09f*tm,1.14f*p.y-.41f*tm+.23f*p.z);
        float bend=noise2(uv*1.372f+float(i)*1.72f);
        float2 rot=float2(bend-.5f,noise2(uv.yx*1.84f+float(i)*2.38f)-.5f);
        float2 swirl=float2(1.47f*p.x-.68f*p.z+.19f*tm,p.y*1.37f+.44f*p.z-.57f*tm);
        float n=fbm(swirl+1.03f*rot+1.92f*i);
        float b=fbm(2.42f*uv.yx+2.4f*rot-.53f*n);
        float var=fade(.287f,.773f,.67f*n+.34f*b+.17f*rot.x);
        float wind=.29f*height+.3f*rot.y;
        float radial=length(float2(p.x+wind,p.z-.41f*height));
        float puff=gauss((radial-.74f+.27f*n)*.843f)*gauss((p.y-.49f+.32f*rot.x)*.91f);
        float hollow=fade(.23f,.94f,radial)+.12f;
        float cloud=clip*puff*hollow*var*var*(.44f+1.62f*b);
        float surge=gauss(r*.83f)*gauss((p.y-.04f)*3.3f);
        float angle=atan2(p.x,p.z)/TAU;
        float age=r*.66f;
        float2 st=float2(angle*4.7f+.19f*p.y,(tm-age)*1.14f+.49f*p.y);
        float lod=log2(max(1.f,s*cone*786.f/size));
        float droplets=maps[23].sample(mirror,st+.096f*b,level(lod)).r;
        float arc=r*(.76f-.57f*r)*(.6f+.92f*b);
        float spray=gauss((p.y-arc)*5.91f)*fade(1.66f,.34f,r)*(.19f+1.41f*droplets);
        float shore=gauss(height*2.74f)*gauss((radial-.67f)*.591f);
        float density=noise2((uv+1.26f*swirl)*2.33f+rot);
        float loft=gauss((p.y-.73f+.246f*n)*1.36f)*gauss((radial-1.12f-.56f*rot.y)*1.43f);
        float kicked=fade(.39f,.721f,.66f*n+.42f*b+.21f*density);
        float3 gust=float3(p.x+.14f*tm,p.y-.399f*tm,p.z+.09f*tm);
        float buoyancy=value3(gust*1.431f+2.173f*i);
        float wisp=value3(gust*3.61f-.57f*rot.x+.63f*n);
        float quill=fade(.321f,.731f,.51f*buoyancy+.47f*wisp+.141f*n);
        float curl=gauss((p.x+.38f*height-.47f*rot.x)*.77f)*gauss((p.z-.46f*height+.21f*rot.y)*.88f);
        float thermal=curl*gauss((p.y-1.129f-.36f*rot.x)*1.236f)*jet*(.19f+1.57f*quill)*var;
        float rho=.52f*cloud+.046f*shore+.59f*spray+.23f*surge+.26f*loft*sq(kicked)+.48f*thermal;
        float alpha=1.f-exp(-stride*clip*rho*(.51f+.94f*jet)/size);
        float3 col=float3(.216f,.316f,.387f)*(.41f+.41f*n+.53f*var+.26f*surge);
        col+=float3(.58f,.695f,.792f)*droplets*(spray+.43f*surge)*(.73f+1.07f*density);
        acc=over(acc,float4(col*alpha,alpha));
    }
    return acc;
}
inline float4 waterfalls(float3 o,float3 d,float end,float tm,RockMaps maps,float spread,float phase){
    if(max(o.z,o.z+end*d.z)<59.f||min(o.y,o.y+end*d.y)>33.f)return 0;
    const float2 along=float2(alongX(),alongZ()),out=float2(along.y,-along.x);
    float2 delta=o.xz-float2(shoreX(),shoreZ());
    float3 a=float3(dot(delta,along),o.y,dot(delta,out));
    float3 v=float3(dot(d.xz,along),d.y,dot(d.xz,out));
    if(min(a.z,a.z+v.z*end)>15.f||max(a.z,a.z+v.z*end)<-15.f)return 0;
    float4 acc=0;
    for(int j=0;j<streamCount;j++){
        int i=v.x>0?j:streamCount-1-j;
        float s=distLip(i),w=distWidth(i);
        float3 base=float3(s,.097f+fallBottom(i),impactOffset(i,s,tm));
        float2 l=a.xz+v.xz*clamp(dot(base.xz-a.xz,v.xz)/max(sq2(v.xz),1.e-6f),0.f,end);
        if(sq2(l-base.xz)>sq(w*4.7f+6.5f))continue;
        float4 river=torrent(a,v,end,tm,i,maps,spread,phase);
        float4 mist=plunge(a,v,end,tm,phase,i,base,maps,spread);
        mist.rgb*=mix(.88f,.664f,fade(.113f,1.346f,w));
        acc=over(acc,over(mist,river));
    }
    return acc;
}

// 溢流口上方的水膜。與下游體積共用離岸時間，故高光轉下岩緣後
// 不會黏在網格上。從水膜背面仍能透見池緣和後方的碎水。
inline float4 overfallFilm(float3 p,float3 d,Hit h,float time,float footprint,RockMaps maps){
    float age=lipAge(h.tone),birth=time-age;
    int i=clamp(lipId(h.tone),0,streamCount-1);
    float2 tangent=float2(alongX(),alongZ());
    float s=dot(p.xz-float2(shoreX(),shoreZ()),tangent);
    float width=distWidth(i),x=(s-distLip(i))/width;
    float flux=distalFlux(s,birth,width);
    float lod=log2(max(1.f,footprint*384.f));
    float2 uv=float2(s*.551f,-.891f*birth);
    float rib=fbm(float2(4.175f*s,1.49f*birth)+.261f*age);
    float warp=noise2(float2(9.51f*s+.186f*flux,2.11f*birth));
    uv+=float2(.073f*rib+.022f*warp,.086f*rib);
    float run=maps[19].sample(mirror,uv,level(lod)).r;
    float bubbles=maps[23].sample(mirror,uv*float2(1.453f,2.34f),level(lod+.51f)).r;
    float braid=maps[11].sample(mirror,uv*1.31f,level(lod+.39f)).r;
    float edge=fade(.77f,1.034f,abs(x));
    float veil=fade(-.292f,-.064f,age)*fade(.663f,.291f,age);
    float flow=fade(.29f,.72f,.34f*flux+.26f*warp+.38f*rib+.24f*run);
    float slit=fade(.86f,.17f,width);
    float tear=fade(.037f,.376f,age);
    float streak=fade(.32f,.76f,.43f*rib+.17f*warp+.21f*flux+.61f*run);
    float channel=lipChannel(s,width);
    float density=veil*(1.f-edge)*(.13f+.83f*flow)*(1.f-.661f*tear*slit);
    density*=.23f+.51f*channel+.29f*sat(flux);
    float alpha=sat(density*(.718f+.43f*run+.32f*braid+.27f*bubbles));
    alpha*=1.f-.69f*(1.f-streak)*(.371f+.58f*tear);
    float3 n=oriented(safeUnit(h.n+.16f*float3(run-.34f,warp-.51f,rib-.47f)),d);
    float3 R=reflect(d,n);
    float shine=powr(sat(dot(R,safeUnit(float3(-.63f,.57f,-.721f)))),31.f);
    float fresnel=fren(sat(-dot(d,n)),.75f);
    float light=gauss((R.y-.53f)*4.64f);
    float front=fade(-.031f,.546f,age);
    float silver=gauss((age-.06f)*6.3f);
    float film=.226f*sq(braid)+.57f*sq(run)+.21f*bubbles+.063f*flow;
    float3 color=mix(float3(.021f,.069f,.087f),float3(.063f,.126f,.167f),front);
    color+=float3(.43f,.698f,.858f)*((.14f+film)*(.22f+light+silver*.41f)+.226f*fresnel+.33f*sq(bubbles));
    color+=GOLD*(.36f*shine+.097f*silver+.074f*sq(run));
    color*=(.346f+.377f*streak+.173f*edge)*(.91f-.39f*slit);
    if(lowerLip(i))alpha*=.41f+.301f*streak;
    return float4(color*alpha,alpha);
}
// 島上每一股薄水流的入射方向由坡面上的水膜法線決定。
// h.tone 是從泉口起算的飛行時間，折射後繼續追蹤後面的岩面。
// 鈣華小池比湖面高，沿水的折射方向追到真正的池底。靠近邊緣時光程縮短，
// 暖色石灰岩透出水面；較深處保留透光的青綠色及上層岩幕的反射。
inline RockSample terraceWater(instance_acceleration_structure tree,Scene sc,float3 p,float3 d,Hit h,
                               RockMaps maps,texture2d_array<float> shafts,float tm,float footprint){
    float2 uv=p.xz;
    float2 direct=wellLight(p,footprint,shafts);
    float flow=fbm(.773f*uv-tm*float2(.073f,.021f));
    float outlet=gauss((h.tone-.091f)*1.47f);
    float3 k=float3(7.43f,17.19f,47.83f);
    float3 phase=k*float3(.94f*p.x-.33f*p.z,.52f*p.x+.847f*p.z,.87f*p.z-.484f*p.x)-sqrt(9.80665f*k)*tm;
    float3 warp=float3(value3(.87f*p+.316f*tm),value3(1.73f*p-.194f*tm),value3(3.14f*p+.517f*tm));
    float3 span=k*footprint*.57f;
    float3 wave=cos(phase+flow*float3(4.1f,6.3f,14.7f)+warp*4.15f)*exp(-span*span)*float3(.041f,.023f,.018f);
    float ripple=fbm(uv*3.47f-.27f*tm+.213f*wave.yz);
    float2 offset=wave.x*float2(.94f,-.33f)+wave.y*float2(.52f,.847f)+wave.z*float2(-.484f,.87f);
    float3 up=safeUnit(float3(offset.x,1.f,offset.y));
    float3 normal=safeUnit(up+h.n*.174f);
    if(dot(normal,d)>0.f)normal=up;
    float3 t=refract(d,normal,.7502f);
    Hit floor=castRay(tree,sc,p,t,.003f,4.1f);
    float3 q=p+floor.t*t;
    float3 key=SUN;
    float3 fall=skyDirection(p);
    float3 R=reflect(d,normal);
    float3 crust=maps[13].sample(mirror,.281f*q.xz+q.y*.232f,level(log2(max(1.f,footprint*233.f)))).rgb;
    float3 stone=maps[14].sample(mirror,.418f*q.xz-q.y*.14f,level(log2(max(1.f,footprint*417.f)))).rgb;
    float breeze=fade(.21f,.71f,flow+.16f*ripple);
    float rough=fade(.27f,.69f,stone.r+.49f*crust.r);
    float rippleLight=.67f+.43f*sq(ripple)+.39f*flow;
    float mineral=sat(.27f+.391f*rough+.38f*sat(dot(key,oriented(floor.n,t))));
    float3 gravel=GOLD*crust*crust*(.41f+.72f*rough)+stone*stone*.36f+floor.indirect.rgb*.051f;
    float3 warm=float3(1.03f,.633f,.327f);
    float3 transmitted=exp(-floor.t*float3(1.46f,.843f,.792f));
    float3 pond=mix(float3(.016f,.076f,.089f),float3(.096f,.197f,.172f),breeze);
    float3 bed=gravel*(.16f+.43f*mineral)*floor.lum.x+.19f*pond;
    float3 body=mix(pond,bed,transmitted)*rippleLight;
    float mirrorSun=direct.x*powr(sat(dot(R,key)),713.f)+.041f*powr(sat(dot(R,fall)),31.f);
    float diffuse=gauss((p.z-62.f)*.117f);
    float curve=fade(.088f,.623f,h.tone);
    float foam=gauss((h.tone-.71f-.16f*flow)*6.43f)*fade(.29f,.629f,ripple);
    float3 glitter=warm*(1.533f*mirrorSun+.139f*direct.y*powr(sat(dot(R,fall)),214.f));
    // 淺池循著薄堰溢流，波峰的法線偶爾把天窗的暖色折向池底。
    float slope=dot(offset,normalize(key.xz));
    float focusing=gauss(92.f*(slope+.018f-.023f*ripple));
    float incidence=direct.x*sat(dot(key,normal))*sat(dot(oriented(floor.n,t),key));
    glitter+=warm*(.21f+.84f*flow)*focusing*incidence*transmitted*(.191f+.41f*rough)*floor.lum.x;
    float caustic=fade(.439f,.761f,ripple+.28f*flow);
    float lull=fade(.81f,.146f,h.tone);
    float air=fbm(uv*float2(.318f,.226f)+float2(.75f,1.091f));
    float patch=fade(.21f,.71f,air+.17f*ripple);
    float3 discharge=warm*sq(caustic)*(.0021f+.061f*outlet+.0071f*diffuse)*(.17f+curve);
    discharge+=float3(.76f,.621f,.418f)*(.27f*lull+.16f*foam+.061f*breeze)*patch;
    float f=fren(sat(-dot(d,normal)),.7502f);
    float3 c=body*(.61f+.641f*diffuse+.14f*foam)+glitter+discharge;
    c+=mix(WHITE,GOLD,flow)*foam*(.021f+.064f*diffuse);
    return {c,normal,.16f*pond,.014f+f,.012f+.043f*caustic};
}
inline float4 springFilm(float3 p,float3 d,Hit h,RockMaps maps,float tm,float footprint,thread float3& through){
    float release=tm-h.tone;
    bool bank=p.x<-15.f||p.z<65.1f;
    float side=bank?p.z:p.x;
    float2 st=float2(.863f*side,-release*1.22f);
    float lod=log2(max(1.f,footprint*568.f));
    float2 b=float2(side*9.7f,release*3.26f);
    float curl=fbm(b);
    float jet=fbm(float2(side*18.7f,release*.429f));
    float2 uv=st+float2(.042f*curl,.017f*jet);
    float film=maps[19].sample(mirror,uv,level(lod)).r;
    float flakes=maps[11].sample(mirror,1.61f*uv+.71f,level(lod+.47f)).r;
    float froth=maps[23].sample(mirror,float2(uv.x*.78f,uv.y*1.29f),level(lod)).r;
    float lace=maps[18].sample(mirror,uv*2.1f+.43f,level(lod+1.f)).r;
    float3 n=oriented(h.n,d);
    float fall=fade(.84f,.073f,abs(n.y));
    float thin=fade(.33f,.064f,p.y);
    float wave=fade(.16f,.921f,.43f*film+.49f*jet+.34f*curl+.27f*froth);
    float3 N=oriented(safeUnit(n+float3(.16f*(jet-.5f),.23f*(curl-.47f),.19f*(film-.31f))),d);
    float3 key=safeUnit(float3(-11.76f,12.46f,91.48f)-p);
    float3 sun=safeUnit(float3(-7.64f,5.41f,75.46f)-p);
    float3 sky=safeUnit(float3(4.82f,8.64f,76.81f)-p);
    float3 R=reflect(d,N);
    float F=fren(sat(-dot(N,d)),.75f);
    float3 T=refract(d,N,.75f);
    through=safeUnit(mix(d,T,.026f+.132f*wave));
    float west=gauss((p.x+8.83f)*.38f);
    float east=gauss((p.x+1.93f)*.621f);
    float glint=gloss(N,key,-d,.139f)+.43f*gloss(N,sun,-d,.153f);
    float bright=powr(sat(dot(R,key)),17.f)+1.61f*powr(sat(dot(R,sun)),26.f);
    float reflection=gloss(N,sky,-d,.209f)+.24f*powr(sat(dot(R,sky)),13.f);
    float3 gold=float3(1.09f,.667f,.297f);
    float3 sheen=gold*(.36f+3.66f*west)*(.28f*bright+glint)+COOL*(.61f+east)*reflection;
    float veil=sat(.74f*film+.74f*flakes+.43f*wave+.34f*lace);
    float3 tint=mix(float3(.38f,.521f,.634f),gold,sat(west*1.11f));
    float droplets=(.054f*veil+.57f*sq(veil))*(.07f+.54f*fall+.27f*thin)*(.021f+.71f*wave);
    float alpha=sat(.044f+.27f*fall+.348f*veil+.08f*F)*(.09f+.71f*wave);
    float3 water=tint*droplets*(.087f+.31f*jet+.36f*west)+float3(.007f,.023f,.029f)*alpha;
    float body=fade(-.036f,.017f,p.y)*fade(.05f,.38f,h.tone);
    if(bank){
        float speed=fade(.31f,.71f,h.tone);
        float v=fbm(float2(side*6.13f+.37f*jet,release*2.51f+curl*.37f));
        float hair=fbm(float2(side*24.73f+.49f*curl,release*3.86f+v*1.74f));
        float fibre=fade(.24f,.681f,.49f*hair+.61f*v+.19f*film-.22f*speed);
        float air=(.27f+.72f*speed)*(.13f+.72f*jet)*(.091f+.63f*veil+.36f*wave+.41f*froth);
        float spray=fade(.67f,.14f,p.y)*fade(.31f,.61f,v+.51f*lace);
        float visibility=(.046f+fibre*.91f)*(.29f+.82f*wave);
        visibility=mix(visibility,1.f,.57f*spray);
        float3 sky=mix(float3(.417f,.71f,.882f),float3(.94f,.881f,.673f),gauss((p.z-65.f)*.11f));
        water+=sky*(.071f+.92f*air+.54f*spray)*(.18f+.77f*fall+.26f*speed);
        water*=visibility;
        alpha=sat(alpha+.81f*air+.18f*spray)*visibility;
    }else{
        float fibre=fbm(float2(27.7f*side+.276f*jet,2.78f*release+.47f*film));
        float flow=fade(.33f,.683f,.76f*fibre+.41f*wave+.19f*film);
        float pulse=fade(.26f,.82f,.47f*jet+.38f*curl+.28f*froth+.17f*lace);
        float milk=flow*fall*(.146f+.79f*pulse+.47f*wave);
        float spray=fade(.42f,.047f,p.y)*fade(.16f,.59f,lace+.34f*jet+.27f*curl);
        float3 silver=mix(float3(.374f,.588f,.672f),float3(1.14f,.967f,.628f),west);
        water+=silver*(.21f*milk+.28f*spray)*(.21f+1.1f*west+.38f*east);
        water+=float3(1.069f,.917f,.726f)*(.74f*glint+.21f*bright)*(.13f+.82f*milk+.91f*west*wave);
        alpha=sat(alpha+.29f*milk+.21f*spray);
        // 水膜離開最末一階後沉入突簷的陰影。靠近水線的泡沫由
        // 湖面模擬接手，不能同時讓每一層薄膜都貢獻整束直射光。
        float shade=fade(.202f,.586f,p.y+.076f*curl);
        float soft=fade(-4.17f,-7.19f,p.x)*(1.f-shade)*fade(67.2f,70.f,p.z);
        water*=1.f-soft*(.967f-.043f*wave);
        sheen*=1.f-.982f*soft;
        alpha*=1.f-.39f*soft;
    }
    return float4(water+sheen*(.022f+.32f*alpha+.12f*F),alpha)*body;
}

struct Drop {float4 center,speed;};
struct WaterVertex {float4 a,b,detail,normal,skin;};
struct SprayGrid {
    device const uint* cells;
    device const Drop* drops;
    device const WaterVertex* vertices;
    device const uint* indices;
    float shutter;
};
// 發射座標保留流體經過岩口的時間。由水膜局部的折射與反射夾角
// 決定哪一段水束可以透出暖光，裂口的空白仍能看見後方的水霧。
inline float2 streamUV(float4 param,float x,float birth){
    float k=-param.w-1.f;
    float2 st=float2(x*(.591f+.124f*k)+k*4.24f,-birth*(3.77f+.877f*k)+.284f*x);
    st+=float2(.11f*param.x+.027f*param.y,.042f*param.x+.049f*param.y);
    return st;
}
inline float4 streaming(float3 p,float3 d,float3 n,float4 param,float4 skin,float x,float birth,
    float footprint,texture2d<float> runnel,texture2d<float> lace,texture2d<float> splash){
    float k=-param.w-1.f;
    float2 st=streamUV(param,x,birth);
    float mip=max(0.f,log2(max(.01f,footprint*(842.f+k*173.f))));
    float2 dx=float2(.00082f*exp2(mip),0);
    float film=runnel.sample(mirror,st,level(mip)).r;
    float globs=lace.sample(mirror,st*1.71f+.33f,level(mip+.48f)).r;
    float a=runnel.sample(mirror,st+dx.xy,level(mip)).r;
    float b=runnel.sample(mirror,st+dx.yx,level(mip)).r;
    float rivulet=noise2(float2(st.x*12.7f,st.y*3.96f)+param.xy);
    float activity=fade(.27f,.72f,rivulet+.24f*param.x+.28f*param.y);
    float3 N=oriented(safeUnit(n+float3(4.31f*(a-film),2.62f*(b-film),.26f*(globs-.37f))),d);
    float3 l=safeUnit(float3(5.49f,1.53f,33.49f)-p);
    float F=fren(-dot(d,N),1.f/1.333f);
    float shine=sat(dot(reflect(d,N),l));
    float through=sat(dot(refract(d,N,1.f/1.333f),l));
    float q=p.x-5.67f-.29f*(p.y-1.1f);
    float warm=gauss(.71f*q);
    float gleam=gauss(1.09f*q)*gauss((p.y-1.72f)*1.126f);
    float3 colour=mix(float3(.54f,.8f,.96f),float3(1.f,.691f,.43f),warm);
    float3 edge=mix(float3(.69f,.861f,.977f),float3(1.f,.744f,.51f),warm);
    float flash=.93f*powr(through,82.f)+2.67f*powr(shine,63.f)+21.f*powr(shine,714.f);
    float thin=sat(.57f*film+.46f*globs+.18f*activity);
    float alpha=sat(param.z*.85f)*sat(.038f*activity+1.13f*film+.164f*globs+.12f*F*activity);
    float braid=fbm(float2(st.x*3.27f,st.y*1.72f)+.54f*param.xy);
    alpha*=.42f+.58f*fade(.243f,.529f,braid+.166f*param.x);
    float3 c=colour*(.013f+.038f*activity+.053f*globs+.051f*F+.126f*gleam);
    c+=edge*(flash*(.091f+.51f*film)+sq(thin)*(.51f+.59f*activity+8.69f*gleam) + .106f*sq(globs));
    float glare=powr(sat(.97f*film+.53f*globs+.41f*activity),8.f);
    float bead=powr(sat(1.071f*film+.827f*globs+.131f*activity),14.f);
    float caustic=powr(sat(dot(2.02f*(N-d*dot(N,d)),l)),7.f);
    c+=edge*(.39f+6.54f*gleam)*glare*(.14f+.98f*sq(rivulet));
    c+=edge*bead*(.41f+2.6f*gleam)*(1.1f*caustic+1.52f*sq(globs));
    float air=splash.sample(mirror,st*.737f+float2(.53f,.17f),level(max(0.f,mip-.41f))).r;
    float frothy=fade(.168f,.641f,air+.061f*param.y+.131f*rivulet);
    float fleck=powr(sat(.66f*globs+.53f*film+.37f*F+.16f*rivulet),13.f);
    c+=edge*fleck*(.374f+1.62f*caustic+6.13f*gleam+3.21f*warm*sq(braid));
    c+=edge*gauss((q-.28f)*1.72f)*fade(1.21f,2.23f,p.y)*(.96f+6.67f*film)*sq(thin);
    float facets=powr(sat(.77f*air+.471f*F+.51f*globs+.257f*film),9.17f);
    float veil=gauss((q-.41f)*1.53f)*fade(1.37f,2.34f,p.y);
    c*=.532f+.847f*frothy;
    c+=edge*(facets*(.961f+.714f*caustic+4.7f*gleam)+veil*(.34f+26.2f*sq(air))*sq(thin));
    float split=fade(5.38f,5.92f,p.x)*(.68f+.32f*warm);
    c*=mix(.264f,.763f,split)*(.67f+.39f*fade(.19f,.56f,air));
    c+=edge*(.066f+.89f*warm)*facets*(.83f+11.2f*sq(caustic));
    alpha=sat(alpha*(.57f+.63f*frothy)+.136f*facets*sat(param.z*2.54f));
    // 背光在彎曲的水筋間集中，缺口透出的暖光隨上游的水束往下走。
    float beam=gauss((q+.13f)*2.31f)*gauss((p.y-1.33f)*2.08f);
    float streak=fade(.31f,.69f,.67f*braid+.42f*rivulet+.024f*param.x);
    c*=.393f+.097f*warm+.513f*streak;
    c+=float3(.943f,.742f,.476f)*sq(gleam)*sq(glare)*(2.12f+5.74f*streak)*sq(rivulet);
    c+=float3(1.f,.672f,.353f)*beam*sq(streak)*(.39f+21.1f*facets+26.4f*sq(glare));
    // 汽泡乳化的外緣包著較清澈的水核。以射線穿過的水量估計消光，
    // 背景能從水團中透出，孔緣和折回的薄膜只在掠射角飽和發亮。
    float rim=sat(skin.y);
    float current=fade(.001f,.012f,skin.x);
    float body=sat(.59f*skin.z+.631f*current);
    float path=skin.x/max(.26f,abs(dot(N,d)));
    float opacity=1.f-exp(-path*(9.1f+19.6f*sq(frothy)+12.4f*rim));
    float serration=fade(.291f,.613f,.38f*film+.47f*air+.37f*globs+.23f*braid);
    float portion=opacity*(.57f+.33f*serration)+sat(param.z)*(.83f*rim+.236f*body)*(.24f+.71f*serration);
    float3 upper=safeUnit(float3(5.21f,4.31f,33.61f)-p);
    float3 refl=reflect(d,N);
    float3 tr=refract(d,N,1.f/1.333f);
    float3 sky=mix(float3(.218f,.498f,.673f),float3(1.243f,.793f,.426f),warm);
    float wave=powr(sat(dot(tr,upper)),29.f)+.46f*powr(sat(dot(refl,upper)),84.f);
    float gleaming=(.021f+.49f*F+.34f*wave)*(.43f+.81f*serration);
    float3 clear=sky*gleaming+colour*(.012f+.056f*air+.126f*sq(frothy)+.135f*gleam);
    float crest=sat(.641f*rim+.31f*F+.68f*sq(serration));
    float3 rimLight=edge*(.013f+.131f*F+.091f*sq(air)+.276f*powr(shine,19.f)+.41f*gleam);
    // 清澈水舌的光澤沿同一個曲面相連，混入空氣的部分才碎成白點。
    float spine=fade(.21f,.81f,.63f*body+.39f*sq(frothy)+.36f*braid);
    float3 lobe=sky*(.091f+.137f*streak+.391f*wave+.21f*sq(rivulet));
    clear+=lobe*(.033f+.79f*current);
    c=mix(c,clear,.86f*body*(1.f-.66f*crest)*(1.f-.59f*gleam));
    c+=rimLight*(.51f+.83f*serration)*(.73f*rim+.38f*body)*(.73f+3.4f*sq(through));
    float liquid=fade(.00041f,.0127f,skin.x+.003f*skin.y);
    float chunk=sat(spine*(.47f+.57f*current))*(.74f+.39f*skin.z);
    alpha=sat(alpha+sat(portion*.83f+.71f*chunk*liquid)*(1.f-alpha));
    c*=.63f+.36f*sat(.71f*F+.91f*streak+.41f*gleam);
    // 斜向穿過厚水舌的逆光先被吸收，保留孔緣而不燒白整片水膜。
    float veilDepth=gauss((q-.18f)*.806f)*fade(.575f,1.57f,p.y);
    c*=1.f-.454f*veilDepth*(.117f+.863f*sat(.86f*chunk+.61f*current));
    c*=1.f-.21f*veilDepth;
    return float4(c*alpha,alpha);
}
struct WaterFace { float t; float4 m; float v,x,width; float3 n; float4 skin; };
inline WaterFace flowFace(acceleration_structure<primitive_motion> tree,SprayGrid grid,float3 o,float3 d,
    float start,float finish){
    WaterFace h0={finish,0,0,0,0,0,0};
    if(start>=finish)return h0;
    intersector<triangle_data,primitive_motion> test;
    test.assume_geometry_type(geometry_type::triangle);
    test.force_opacity(forced_opacity::opaque);
    auto h=test.intersect(ray(o,d,start,finish),tree,grid.shutter);
    if(h.type==intersection_type::none)return h0;
    h0.t=h.distance;
    uint k=3*h.primitive_id;
    WaterVertex a=grid.vertices[grid.indices[k]],b=grid.vertices[grid.indices[k+1]],c=grid.vertices[grid.indices[k+2]];
    float2 uv=h.triangle_barycentric_coord;
    float4 m=a.detail+(b.detail-a.detail)*uv.x+(c.detail-a.detail)*uv.y;
    if(m.z<.001f)return h0;
    float v=a.b.w+(b.b.w-a.b.w)*uv.x+(c.b.w-a.b.w)*uv.y;
    float3 q=mix(a.a.xyz,a.b.xyz,grid.shutter);
    float3 r=mix(b.a.xyz,b.b.xyz,grid.shutter);
    float3 s=mix(c.a.xyz,c.b.xyz,grid.shutter);
    float3 face=safeUnit(cross(r-q,s-q));
    float3 plane=oriented(face,d);
    // 摺返的水膜兩側都會被照亮。先把法線轉到同一側再插值，避免相消。
    float3 na=faceforward(a.normal.xyz,-plane,a.normal.xyz);
    float3 nb=faceforward(b.normal.xyz,-plane,b.normal.xyz);
    float3 nc=faceforward(c.normal.xyz,-plane,c.normal.xyz);
    float3 normal=na+(nb-na)*uv.x+(nc-na)*uv.y;
    float3 n=oriented(safeUnit(mix(plane,normal,.967f)),d);
    float thickness=a.normal.w+(b.normal.w-a.normal.w)*uv.x+(c.normal.w-a.normal.w)*uv.y;
    float x=a.a.w+(b.a.w-a.a.w)*uv.x+(c.a.w-a.a.w)*uv.y;
    float4 skin=a.skin+(b.skin-a.skin)*uv.x+(c.skin-a.skin)*uv.y;
    if(abs(skin.w)>.5f)skin.w=dot(face,d)<0.f?1.f:-1.f;
    return WaterFace{h.distance,m,v,x,thickness,n,skin};
}
// 透過水舌時追蹤入射面及背面。用離開岩唇的時間和橫向位置作為材質座標，
// 水膜厚度的梯度會隨水下落，所以後方的光束也沿水流碎裂。
struct Passage { float t; float3 step,d; float transmit; };
inline Passage crossStream(acceleration_structure<primitive_motion> tree,SprayGrid grid,RockMaps maps,
    float3 o,float3 d,float finish,float spread){
    Passage exit={0.f,0.f,d,1.f};
    float start=.0002f;
    finish=min(finish,3.61f);
    for(int j=0;j<6&&start<finish;j++){
        WaterFace h=flowFace(tree,grid,o,d,start,finish);
        if(h.t>=finish)break;
        start=h.t+.00013f;
        if(h.m.w>=0.f||h.m.z<.019f||h.skin.w<-.5f)continue;
        float2 st=streamUV(h.m,h.x,h.v);
        float k=-h.m.w-1.f;
        float mip=log2(max(2.3f,h.t*spread*(842.f+k*173.f)));
        float lace=maps[11].sample(mirror,st*1.71f+.33f,level(mip+.48f)).r;
        float4 taps=0;
        float2 delta=float2(exp2(mip)*.00146f,0);
        taps.x=maps[19].sample(mirror,st+delta.xy,level(mip)).r;
        taps.y=maps[19].sample(mirror,st-delta.xy,level(mip)).r;
        taps.z=maps[19].sample(mirror,st+delta.yx,level(mip)).r;
        taps.w=maps[19].sample(mirror,st-delta.yx,level(mip)).r;
        float thickness=sat(h.m.z*(.71f+.51f*h.width)*(.46f+.69f*lace+.57f*dot(taps,float4(.25f))));
        float strength=fade(.021f,.53f,thickness)*fade(3.61f,1.37f,h.t)*fade(.0f,.027f,h.t);
        if(strength<.003f)continue;
        float3 side=safeUnit(cross(Y,h.n));
        float3 up=cross(h.n,side);
        float2 curl=float2(taps.x-taps.y,taps.z-taps.w);
        float2 muscle=float2(noise2(st*float2(14,4.7f)+h.m.xy),noise2(st*float2(18,12)+.71f))-.5f;
        float2 slope=(float2(1.38f,.79f)*curl+.41f*muscle)*strength;
        float3 grad=(side*slope.x+up*slope.y)*(1.f-.51f*h.skin.z);
        float3 normal=oriented(safeUnit(h.n-.54f*grad),d);
        float3 inner=refract(d,normal,1.f/1.333f);
        float3 back=oriented(safeUnit(h.n+.46f*grad),inner);
        float travel=(.0013f+.0062f*thickness)*strength/max(.37f,-dot(inner,h.n));
        if(h.skin.w>.5f&&h.skin.x>.00032f){
            // 光線沿水中方向找到同一片水膜的背面。自摺、其他股水和
            // 撞到岩石的邊界可能遮住出口，這時以當地厚度作短程近似。
            float3 entry=o+d*h.t;
            travel=h.skin.x/max(.34f,-dot(inner,h.n));
            float bound=min(.097f,.0037f+2.17f*travel);
            float from=.000032f;
            for(int j=0;j<4&&from<bound;j++){
                WaterFace exit=flowFace(tree,grid,entry,inner,from,bound);
                if(exit.t>=bound)break;
                if(exit.skin.w<-.5f&&abs(exit.m.w-h.m.w)<.1f&&abs(exit.v-h.v)<.037f&&abs(exit.x-h.x)<.158f){
                    travel=exit.t;
                    back=oriented(safeUnit(exit.n+.21f*grad),inner);
                    break;
                }
                from=exit.t+.000027f;
            }
        }
        float3 air=refract(inner,back,1.333f);
        float F=fren(sat(-dot(inner,back)),1.333f);
        exit.t=h.t+.000083f;
        exit.step=inner*travel;
        exit.transmit=exp(-travel*(.53f+1.84f*h.skin.y))*(1.f-strength*(.031f+.963f*F));
        if(sq3(air)>.01f)exit.d=safeUnit(air);
        break;
    }
    return exit;
}
inline float4 crestLayer(acceleration_structure<primitive_motion> tree,SprayGrid grid,float3 o,float3 d,
    float start,float finish,float spread,RockMaps maps,thread float& range){
    WaterFace hit=flowFace(tree,grid,o,d,start,finish);
    range=hit.t;
    float4 m=hit.m;
    if(m.z<.001f)return 0;
    float3 p=o+d*range,n=hit.n;
    float thickness=hit.width,v=hit.v;
    if(m.w<0.f){
        if(hit.skin.w<-.5f)return 0;
        m.z*=.784f+.226f*thickness;
        float x=hit.x;
        return streaming(p,d,n,m,hit.skin,x,v,range*spread,maps[19],maps[11],maps[23])*fade(.012f,.146f,range);
    }
    if(m.w>5.5f){
        // 沿岩肩反彈後流回低處的薄水。依離岩時間拉長泡沫紋理，
        // 未捲入空氣的薄邊保留濕岩色，白水集中在受擠壓的溝槽裡。
        float lod=log2(max(1.f,range*spread*1296.f));
        float2 uv=m.xy*float2(1.63f,-2.53f);
        float a=maps[23].sample(mirror,uv,level(lod)).r;
        float b=maps[18].sample(mirror,uv*1.36f+.087f,level(lod+.41f)).r;
        float lace=maps[11].sample(mirror,uv*.771f+.348f,level(lod)).r;
        float area=fade(.23f,.94f,.67f*a+.417f*b+.29f*lace+.116f*hit.skin.x);
        float depth=m.z*(.137f+.863f*fade(.131f,.731f,thickness));
        float3 l=safeUnit(float3(5.57f,2.63f,34.3f)-p);
        float glint=powr(sat(dot(reflect(d,n),l)),89.f);
        float rim=fren(sat(-dot(d,n)),1.f/1.333f);
        float air=sat(.33f*area+.31f*hit.skin.x+.49f*lace);
        float opacity=1.f-exp(-depth*(.39f+1.94f*air+1.71f*area+.79f*rim));
        float3 light=float3(.43f,.73f,.87f)*(.042f+.091f*rim+.344f*sq(air)+.317f*sq(area));
        light+=float3(.824f,.914f,1.f)*(.27f*sq(b)+1.86f*glint+.34f*rim*sq(lace));
        return float4(light*opacity,opacity);
    }
    // 紋理座標隨水粒移動。水膜被拋開時越薄，邊緣會破開並形成較厚的水珠。
    float lod=max(0.f,log2(max(.01f,range*spread*891.f)));
    float bore=float(m.w>2.5f);
    m.w-=3.f*bore;
    float2 st=m.xy;
    float net=maps[18].sample(mirror,st*.86f,level(lod)).r;
    float pore=maps[12].sample(mirror,st*1.34f+.317f,level(lod+.41f)).r;
    float lobe=fbm(st*3.18f+.413f*net);
    float lip=exp(-abs(v-.984f)*48.f);
    float2 uvAir=st*.546f+float2(.15f,.494f);
    float2 delta=float2(exp2(lod)*.00097f,0);
    float milk=maps[23].sample(mirror,uvAir,level(lod)).r;
    float nx=maps[23].sample(mirror,uvAir+delta.xy,level(lod)).r-milk;
    float ny=maps[23].sample(mirror,uvAir+delta.yx,level(lod)).r-milk;
    n=oriented(safeUnit(n+float3(1.38f*nx,1.77f*ny,.276f*(net-.466f))),d);
    float F=fren(sat(-dot(n,d)),1.f/1.333f);
    float film=.64f*net+.53f*milk+.052f*thickness;
    float sheet=fade(.19f,.73f,film+.16f*pore+.031f*lobe+.041f*lip);
    float holes=fade(.363f,.772f,film+.37f*pore+.19f*lobe+.073f*lip-.61f*m.w);
    float alpha=(.012f+.49f*sheet+.059f*lip+.041f*F)*sat(m.z*(1.28f+.343f*thickness))*holes*fade(-.021f,.036f,p.y);
    alpha*=mix(.56f,.88f,fade(5.31f,7.66f,p.x))*fade(2.46f,.38f,p.y);
    alpha*=.27f+.73f*fade(.04f,.51f,milk+.19f*net+.11f*lip);
    float edge=fade(.24f,.81f,milk+.32f*pore+.15f*net);
    alpha*=mix(1.f,.27f+.41f*fade(.21f,.71f,milk+.18f*net),bore);
    alpha+=bore*sat(m.z*1.14f)*(.041f+.312f*edge+.048f*F)*fade(-.012f,.091f,p.y)*(1.f-alpha);
    // 面積拉到原本數倍時先破成薄網，再只留下同一段彈道發射的水珠。
    float cohesive=fade(.276f,.536f,thickness+.113f*(milk-.32f)+.064f*lip);
    float lifetime=fade(.091f,.511f,m.w);
    alpha*=mix(.073f+.927f*cohesive,1.f,fade(.283f,.034f,m.w));
    alpha*=1.f-bore*fade(.36f,.51f,m.w)*.53f*(1.f-.76f*edge);
    // 水冠被拉成薄網後，少量水絲的法線折疊，避免把整片摺線照成白色。
    float neck=fade(.31f,.61f,thickness+.14f*milk);
    float2 foamUV=st*float2(1.92f,2.34f)+float2(.21f*net,.037f*milk);
    float spray=maps[11].sample(mirror,foamUV,level(lod+.94f)).r;
    float recession=fade(.19f,.442f,m.w+.246f*v);
    float pin=fade(.191f,.543f,spray+.291f*net+.173f*milk);
    alpha*=mix(1.f,(.073f+.927f*neck)*(.031f+.917f*pin),recession);
    alpha*=.53f+.59f*edge;
    float warm=gauss((p.x-5.66f-.34f*p.y)*.95f);
    float3 key=safeUnit(float3(5.57f,1.89f,33.83f)-p);
    float3 L=mix(float3(.53f,.8f,.99f),float3(1.16f,.95f,.66f),warm);
    float ref=sat(dot(reflect(d,n),key));
    float spark=powr(ref,39.f)*2.6f+powr(ref,567.f)*14.57f;
    float wrap=sat(dot(n,key)*.5f+.5f);
    float light=.018f+.124f*net+.118f*pore+.187f*milk+.081f*wrap+.094f*F+.052f*lip;
    light+=(.16f*sq(net)+.62f*sq(milk))*(.46f+lobe)+(.054f+.68f*film)*spark;
    light+=powr(sat(.712f*milk+.42f*net+.27f*F),7.f)*(.56f+1.131f*wrap);
    float3 color=L*light*(.44f+.59f*lobe+1.76f*warm);
    float crest=fade(.116f,.831f,v+.18f*net);
    float shine=powr(sat(dot(reflect(d,n),safeUnit(float3(-.5f,.23f,.71f)))),23.f);
    float fine=powr(sat(milk+.47f*pore+.32f*lip+.204f*net),8.21f);
    float3 white=mix(float3(.387f,.694f,.801f),float3(1.23f,.975f,.661f),warm);
    float rough=(.033f+.21f*edge+.177f*F+.32f*sq(milk)+1.16f*sq(fine)+.163f*shine)*(.33f+.53f*crest+.14f*lifetime);
    color=mix(color,color*.237f+white*rough*(.37f+.81f*wrap+.88f*warm),bore);
    float sun=powr(sat(.72f*milk+.24f*net+.52f*pore+.13f*F),13.f);
    float foam=gauss((p.x-6.07f)*1.07f)+.24f;
    float shadow=fade(4.93f,5.77f,p.x)*.75f+.25f;
    shadow*=.59f+.37f*fade(.15f,.71f,abs(p.x-7.36f));
    color*=shadow*mix(.46f,1.19f,fade(.079f,.63f,milk+.29f*net+.14f*F));
    color+=L*sun*(.53f+foam*(3.53f*sq(F)+.92f*lip+1.62f*wrap));
    float beads=fade(.47f,.88f,spray+.22f*F);
    color+=white*(.353f+2.47f*warm+.74f*sq(F))*beads*recession;
    float shreds=fade(.31f,.753f,.29f*milk+.34f*net+.471f*spray+.312f*pore+.27f*lobe);
    float airborne=(.78f+.22f*bore)*fade(.31f,.691f,p.y)*fade(.038f,.214f,m.w);
    float lace=fade(.24f,.79f,.68f*spray+.23f*pore+.13f*net+.21f*lobe);
    alpha*=1.f-airborne*(.17f+.71f*(1.f-lace));
    alpha*=1.f-airborne*.74f*(1.f-shreds);
    color*=1.f-airborne*(.39f-.34f*shreds);
    float thinning=fade(.129f,.773f,p.y)*fade(6.87f,7.91f,p.x);
    float cell=fade(.281f,.666f,film+.321f*pore+.27f*spray-.084f*recession);
    alpha*=1.f-thinning*(.49f-.44f*cell);
    color*=1.f-thinning*(.19f-.43f*sq(cell));
    // 寬水舌的深處由含氣量消光。細泡映出逆光，未破裂的孔緣
    // 保有薄水膜的折射和晶亮輪廓，越過波峰後再由速度差拉散。
    float turbulent=fade(5.24f,6.38f,p.x)*fade(10.37f,9.13f,p.x);
    float dense=fade(.17f,.61f,m.z+.126f*thickness+.079f*net);
    float forward=fade(.086f,.43f,p.y)*fade(2.96f,1.37f,p.y);
    float rising=fade(.018f,.14f,m.w)*fade(.63f,.187f,m.w);
    float collar=fade(.192f,.594f,.31f*film+.39f*spray+.17f*pore+.276f*lobe);
    float depth=forward*(.31f+.69f*bore)*(.31f+.69f*turbulent)*rising;
    float mural=depth*(.041f+.89f*collar)*(.17f+.69f*dense+.37f*lip);
    float clear=fade(.012f,.573f,thickness+.089f*spray)*sat(m.z*1.77f);
    float bubbles=(1.f-exp(-clear*(.754f+1.947f*F+.476f*edge)))*mural;
    float3 whitecap=L*(.157f+.19f*F+.176f*sq(edge)+.681f*sq(lace)+.071f*wrap+.11f*sq(sun));
    color=mix(color,whitecap+.46f*color,sat(.21f+.61f*dense)*turbulent*forward);
    float fire=gauss((p.x-6.37f)*1.217f)*fade(.14f,.63f,p.y)*rising;
    color+=float3(1.121f,.838f,.573f)*fire*(.461f+.941f*sq(F)+.531f*sq(milk)+.87f*sq(shreds));
    alpha=sat(alpha+(1.f-alpha)*bubbles*(1.f+.361f*fire));
    return float4(color*alpha,alpha);
}
// 沿射線走訪稀疏格，採用本次曝光的粒子位置。離焦和移動模糊由相機光線積分。
inline float4 sprayLight(SprayGrid grid,float3 o,float3 d,float start,float finish,float tm,thread float& range){
    if(start>12.f||tm<5.02f||tm>20.98f)return 0;
    float3 low=float3(sprayOriginX(),0,sprayOriginZ());
    float3 q=(o-low)/cellWidth(),v=d/cellWidth();
    float3 inv=1.f/(v+1.e-8f);
    int3 size=int3(binX,binY,binZ);
    float3 a=-q*inv,b=(float3(size)-q)*inv;
    float3 mn=min(a,b),mx=max(a,b);
    start=max(start,max(mn.x,max(mn.y,mn.z)));
    finish=min(finish,min(mx.x,min(mx.y,mx.z)));
    if(start>=finish)return 0;
    int3 step=int3(select(float3(-1),float3(1),d>=0.f));
    int3 cell=clamp(int3(floor(q+v*start)),0,size-1);
    float3 next=(float3(cell)+max(float3(step),0.f)-q)*inv;
    float dt=tm-round(tm*60.f)/60.f;
    float3 center=0;
    float mass=0;
    float3 gradient=0;
    for(int j=0;j<binX+binY+binZ;j++){
        float exit=min(next.x,min(next.y,next.z));
        int id=(cell.z*binY+cell.y)*binX+cell.x;
        uint last=grid.cells[id+1];
        for(uint i=grid.cells[id];i<last;i++){
            Drop a=grid.drops[i];
            float3 p=a.center.xyz+a.speed.xyz*dt;
            float h=sphereT(o,d,p,a.center.w);
            if(h>=range)continue;
            float3 normal=o+d*h-p;
            if(a.speed.w<=1.f){
                // 從水舌拉出的水滴沿速度方向伸長。外接球只用於剔除，
                // 實際交點與反射法線由橢球決定，避免以貼片模擬拖影。
                float3 velocity=a.speed.xyz;
                float speed=dot(velocity,velocity);
                float3 axis=velocity*rsqrt(max(1.e-6f,speed));
                float stretch=fade(.18f,4.11f,speed)*fade(.0011f,.0069f,a.center.w);
                float scale=1.f/(1.f-.321f*stretch);
                float3 delta=o-p;
                float3 scaled=d+(scale-1.f)*(d-axis*dot(d,axis));
                float3 q=delta+(scale-1.f)*(delta-axis*dot(delta,axis));
                float A=dot(scaled,scaled),B=dot(scaled,q);
                float disc=sq(a.center.w)-sq3(q-scaled*(B/A));
                if(disc<0.f)continue;
                h=-B/A-sqrt(disc/A);
                float3 dir=delta+d*h;
                normal=dir+(scale*scale-1.f)*(dir-axis*dot(axis,dir));
            }
            if(h<range&&h>max(.022f,start-.025f)){
                range=h;center=p;mass=a.speed.w;gradient=normal;
            }
        }
        if(exit>=min(finish,range))break;
        int axis=next.x<=next.y&&next.x<=next.z?0:(next.y<=next.z?1:2);
        cell[axis]+=step[axis];next[axis]+=abs(inv[axis]);
        if(cell[axis]<0||cell[axis]>=size[axis])break;
    }
    if(range>=finish)return 0;
    float3 n=safeUnit(gradient),r=reflect(d,n);
    float f=fren(sat(-dot(n,d)),1.f/1.333f);
    float3 l=safeUnit(float3(5.62f,1.81f,33.59f)-center);
    float3 key=mix(COOL,GOLD,gauss((center.x-5.84f)*.93f));
    float3 through=refract(d,n,1.f/1.333f);
    float focal=powr(sat(dot(through,l)),17.f);
    float refl=sat(dot(r,l));
    float glint=powr(refl,41.f)*2.83f+powr(refl,681.f)*18.f;
    float3 colour=key*(glint+.46f*focal+.031f+.37f*f)+COOL*f*powr(sat(r.y),4.f);
    float bounced=float(mass>0);
    colour+=bounced*(.069f*COOL+key*(.063f+.79f*sq(f)+.83f*powr(sat(r.y),16.f)+1.2f*sq(focal)));
    float rim=powr(1.f-sat(-dot(n,d)),1.42f);
    colour+=bounced*COOL*(.39f*rim+1.96f*powr(sat(r.y),78.f)+.093f*sat(n.y));
    float lamp=gauss((center.x-5.89f-.37f*center.y)*1.134f);
    colour*=mix(1.f,.37f+.54f*fade(1.59f,.23f,range),bounced);
    float forward=sat(dot(l,d));
    colour+=bounced*mix(float3(.48f,.764f,.92f),float3(1.27f,.883f,.49f),lamp)*
            (.038f+.14f*rim+.143f*lamp+.54f*focal+.29f*powr(forward,5.f)+1.86f*sq(lamp)*powr(refl,9.f));
    float alpha=fade(.041f,.184f,range)*(.32f+.29f*f+.34f*bounced)*fade(28.83f,29.17f,center.z);
    if(mass<-1.5f){
        float warm=gauss((center.x-5.68f-.18f*(center.y-1.43f))*.873f);
        float3 key=mix(float3(.49f,.727f,.83f),float3(1.f,.791f,.49f),warm);
        float caustic=powr(sat(dot(through,l)),9.1f);
        float beam=gauss((center.x-5.54f-.267f*(center.y-1.26f))*1.34f);
        colour=key*(.071f+.53f*f+.66f*rim+2.14f*glint+(.69f+4.8f*beam)*caustic);
        float gleam=powr(sat(dot(r,safeUnit(float3(-.51f,.41f,.85f)))),39.f);
        float edge=powr(sat(r.y),46.f);
        float intensity=fade(.03f,.17f,center.y)*fade(2.94f,2.11f,center.y);
        colour+=GOLD*beam*(6.59f+11.7f*sq(f))*sat((-mass-2.f)*2.26f);
        colour+=intensity*key*(.287f+1.72f*beam)*(glint*2.13f+19.3f*gleam+7.6f*edge);
        alpha=(.38f+.43f*f+.08f*warm)*fade(.061f,.23f,range);
    }
    if(mass>0.f&&mass<=1.f){
        float close=fade(1.94f,.21f,range)*fade(28.83f,29.21f,center.z);
        float3 skyDir=safeUnit(float3(-.353f,.498f,.91f));
        float spark=powr(sat(dot(r,skyDir)),39.f);
        float shoulder=powr(sat(dot(r,float3(.195f,.536f,.821f))),23.f);
        float3 dark=mix(float3(.103f,.176f,.186f),GOLD,lamp);
        float slot=gauss((r.y+.39f*r.x-.618f)*9.39f)*sat(r.z);
        colour=mix(colour,colour*.394f+dark*(.053f+.194f*rim)+key*(.28f*slot+2.61f*spark)+GOLD*shoulder*.43f,close);
    }
    if(mass>2.f){
        // 球形水滴的第二次折射會倒轉透過水珠看到的明暗。
        float3 rear=n-through*(2.f*dot(n,through));
        float3 outDir=refract(through,-rear,1.333f);
        float H=1.f-sat(-dot(n,d));
        float sky=gauss((outDir.y+.36f)*3.1f);
        float slit=gauss((outDir.x+.21f*outDir.y+.14f)*4.f)*sat(outDir.z);
        float3 tin=mix(float3(.44f,.71f,.93f),float3(1.f,.81f,.51f),gauss((center.x-6.21f)*2.24f));
        float kick=powr(sat(dot(r,safeUnit(float3(-.83f,.61f,.37f)))),38.f);
        float lip=gauss((H-.424f)*7.8f)*sat(-n.y+.49f);
        float blue=powr(sat(dot(r,safeUnit(float3(.73f,.47f,.51f)))),13.f);
        float light=.008f+.11f*sky+.127f*slit+1.48f*sky*slit+.221f*H+.46f*sq(H);
        colour=tin*(light+.72f*powr(sat(r.y),11.f)+.61f*blue+1.34f*lip);
        float warm=gauss((center.x-5.822f+.17f*center.y)*1.72f);
        colour+=GOLD*((5.6f+13.f*warm)*kick+.61f*glint+(1.52f+9.8f*warm)*lip*sq(sky));
        alpha=fade(.058f,.21f,range)*.981f;
        if(mass>3.5f){
            float light=gauss((center.x-5.59f-.19f*center.y)*.81f);
            float3 tint=mix(float3(.49f,.738f,.921f),float3(1.1f,.851f,.54f),light);
            float rim=powr(sat(1.f+dot(d,n)),.56f);
            float splash=powr(sat(dot(through,l)),18.f);
            float sheet=gauss((r.y-.57f-.19f*r.x)*5.43f);
            float spec=.096f+.26f*sheet+.41f*rim+.54f*lip+1.187f*glint+.311f*sq(H)+.412f*splash;
            colour=mix(colour,tint*spec*(1.23f+light*3.17f),.73f);
            alpha*=(.49f+.26f*rim)*(.57f+.43f*fade(.083f,.316f,mass-4.f));
        }
    }
    return float4(colour*alpha,alpha);
}
// 貼在高處鈣華岩唇的水由緩慢滲流裂成不連續水珠。先在落水面解交點，
// 再沿每束的局部中心線修正，使不同深度的反射與直視影像有相同的下落速度。
inline float4 seepage(float3 o,float3 d,float end,float tm,float cone,texture2d<float> lace){
    float denom=d.z+.16f*d.x;
    if(denom<.07f)return 0.f;
    float s=(24.74f+.16f*4.82f-o.z-.16f*o.x)/denom;
    if(s<=0.f||s>end+2.f)return 0.f;
    float3 p=o+s*d;
    if(p.x<4.f||p.x>10.f||p.y<2.f||p.y>17.f)return 0.f;
    float head=max(0.f,15.88f-.065f*(p.x-4.82f)-p.y);
    float age=spillAge(head);
    s-=(.08f+.416f*age)/denom;
    p=o+s*d;
    head=15.88f-.065f*(p.x-4.82f)-p.y;
    if(s<=0.f||s>=end||head<0.f||head>14.f)return 0.f;
    float time=tm-spillAge(head);
    float x=p.x+.061f*(noise2(float2(p.x*2.16f,time*3.97f))-.48f);
    float2 uv=float2(x*.87f,-time*6.31f);
    float width=max(.001f,cone*s);
    float mip=max(0.f,log2(width*912.f));
    float run=lace.sample(mirror,uv,level(mip)).r;
    float speed=fbm(float2(x*12.81f,time*6.2f));
    float bead=lace.sample(mirror,uv*2.46f+.161f,level(mip+1.21f)).r;
    float mask=.0f;
    for(int i=0;i<9;i++){
        float c=5.41f+rnd(uint(i)+1822u)*3.43f+(.13f-.26f*rnd(uint(i)+64u))*age;
        float w=.0018f+.0123f*sq(rnd(uint(i)+81u));
        float thin=gauss((x-c)/max(w,width*.65f))*min(1.f,w/width);
        float jet=fade(.18f,.84f,noise2(float2(i,time*7.19f))+.53f*run);
        mask+=thin*jet;
    }
    float lobe=gauss((x-6.18f)*2.86f)+.46f*gauss((x-6.91f)*4.47f);
    float thinRun=lobe*(.78f*run+.36f*bead)*fade(.24f,.69f,speed);
    float tail=fade(10.74f,3.5f,head)*fade(.37f,2.39f,head);
    float alpha=sat((.26f*mask+.32f*thinRun)*tail)*(.37f+.84f*run+.14f*speed);
    float3 silver=float3(.72f,.87f,1.06f)*(.147f+.183f*speed+.63f*run+2.17f*sq(bead));
    return float4(silver*alpha,alpha);
}

// 鏡頭從背光的水簾下方穿過。以離開岩緣的時間回推各股水流，
// 柱狀主流、碎水和底部的飛沫各有自己的速度與光學厚度。
inline float4 curtain(float3 o,float3 d,float end,float tm,float phase,texture3d<float> particles,texture3d<float> whitewater,SprayGrid grid,acceleration_structure<primitive_motion> moving,RockMaps maps,float footprint){
    float3 low=float3(1.f,-.23f,sprayOriginZ()),high=float3(14.4f,6.34f,35.19f);
    float3 inv=1.f/(d+1.e-8f);
    float3 a=(low-o)*inv,b=(high-o)*inv;
    float3 mn=min(a,b),mx=max(a,b);
    float start=max(0.f,max(mn.x,max(mn.y,mn.z)));
    float finish=min(end,min(mx.x,min(mx.y,mx.z)));
    if(start>=finish)return 0;
    float4 acc=0;
    float range=finish;
    float4 drop=sprayLight(grid,o,d,start,finish,tm,range);
    float face=finish;
    float4 surge=crestLayer(moving,grid,o,d,start,finish,footprint,maps,face);
    int layers=0;
    int steps=int(clamp(25.f*(finish-start),13.f,122.f));
    float stride=(finish-start)/steps;
    for(int i=0;i<steps;i++){
        float t=start+stride*(float(i)+fract(phase+i*.618034f));
        // 由近而遠合成水滴與多個重疊的飛沫扇，保留折返水膜背面的亮邊。
        while(t>=min(range,face)&&min(range,face)<finish){
            if(range<=face){acc=over(acc,drop);drop=0;range=finish;}
            else{
                acc=over(acc,surge);
                float next=face+.00012f;
                if(++layers<16&&acc.a<.998f)surge=crestLayer(moving,grid,o,d,next,finish,footprint,maps,face);
                else {surge=0;face=finish;}
            }
        }
        float3 p=o+t*d;
        float x=p.x-7.44f,y=p.y;
        float head=sillHeight(p.x)-y;
        if(head<-.13f)continue;
        float age=spillAge(max(0.f,head));
        float released=tm-age;
        float river=discharge(p.x,released);
        float z=p.z-(sillZ(p.x)+age*spillSpeed(p.x,released));
        float bank=fade(4.45f,3.78f,abs(p.x-7.73f))*fade(-.13f,.018f,head);
        float core=fade(6.07f,6.911f,p.x)*fade(9.32f,8.14f,p.x);
        float width=mix(.082f+.038f*river+.09f*age,.022f+.058f*river+.047f*age,core);
        float bubbles=0;
        if(y>0&&y<2.24f&&tm>12.02f&&tm<20.61f){
            float3 q=(p-float3(airOriginX(),0,airOriginZ()))/(float3(airX,airY,airZ)*bubbleCell());
            if(all(q>0.f)&&all(q<1.f))bubbles=whitewater.sample(linearEdge,q,level(0)).r;
            bubbles*=fade(12.02f,13.f,tm)*fade(20.61f,20.18f,tm)*fade(2.24f,1.95f,y);
        }
        if(bank<.001f||(abs(z)>.95f+1.36f*fade(2.2f,.35f,y)&&bubbles<.001f))continue;
        float2 mass=0;
        if(y<2.56f&&tm>5.02f&&tm<20.98f){
            float3 uvw=(p-float3(sprayOriginX(),0,sprayOriginZ()))/(float3(foamX,foamY,foamZ)*mistWidth());
            if(all(uvw>0.f)&&all(uvw<1.f))mass=particles.sample(linearEdge,uvw,level(0)).rg;
        }
        float turb=fbm(float2(x*2.62f+river*.7f,3.6f*released+.31f*age));
        float shear=noise2(float2(x*6.8f+2.28f*z,5.5f*released+x));
        float u=x+age*(.039f*sin(5.82f*x+released*3.64f)+.168f*(turb-.5f)+.056f*(shear-.5f));
        float jet=noise2(float2(u*7.34f+river,released*4.27f+z*1.42f));
        float sheetOffset=z+.12f*(turb-.5f)+.146f*(jet-.5f)+.032f*(shear-.5f);

        float fine=noise2(float2(57.6f*u+1.2f*jet,52.3f*released+z*5.2f));
        float glint=noise2(float2(174.f*u+4*jet+z*22.58f,128.f*released+39*z));
        float beads=noise2(float2(82.f*x+27*z,128*released+22*z));
        float gap=fade(.27f,.69f,turb*.43f+.36f*jet+.26f*fine);
        float cloud=fbm(float2(x*3.63f+z*1.61f,3.51f*y-2.16f*tm)+.97f*float2(shear,fine));
        float fold=sheetOffset;
        float flood=gauss(fold/width)*(.16f+1.23f*river)*(.32f+.86f*jet);
        float falling=1-exp(-mass.x*1.74f),splash=1-exp(-mass.y*2.34f);
        float body=flood*(1.11f+gap*3.39f)+falling*1.86f;
        // 細霧離開落點會往上回捲。以世界座標取樣密度，避免整束柱狀水
        // 的顏色被拉到前方撞擊區；直射光隨主水流的透射深度衰減。
        float2 eddy=float2(p.x+.17f*tm+.43f*z,y-.79f*tm-.37f*z);
        float boil=fbm(eddy*3.24f+.73f*cloud);
        float rim=gauss((x+.09f-.69f*y)*.93f)*gauss((z+.41f)*1.32f);
        float surge=gauss((y-.13f-.19f*boil)/(.18f+.24f*rim));
        float3 s=p+float3(.23f,-.41f,.58f)*tm;
        float mist=fade(.384f,.724f,.43f*boil+.36f*cloud+.284f*value3(s*5.17f+.41f*fine));
        float spread=gauss((z+.43f)/1.16f);
        float froth=(.064f+.716f*mist)*surge*spread*(.27f+.97f*river);
        froth+=splash*(.86f+.9f*mist)+(.096f+1.64f*mist)*rim*fade(1.36f,.19f,y);
        float deep=gauss((z-.27f)/.214f)*(.43f+.57f*bank);
        float saltation=fbm(float2(x*31.21f+9.52f*z+tm*7.91f,47.f*y-8.f*z-15.43f*tm)+1.53f*cloud);
        float churn=0;
        if(bubbles>.002f||splash>.01f){
            float2 advect=float2(.72f*x+.33f*z-tm*.26f,-.92f*y-.37f*z+tm*.93f);
            float lod=log2(max(1.f,footprint*t*871.f));
            churn=maps[23].sample(mirror,advect+.073f*float2(boil,cloud),level(lod)).r;
        }
        float gas=bubbles*(1.77f+2.17f*mist+21.86f*sq(saltation)+16.2f*sq(churn))*mix(.211f,1.02f,fade(5.78f,7.49f,p.x));
        gas*=.57f+1.176f*fade(.131f,.793f,churn+.36f*saltation);
        float shoulder=fade(6.84f,7.96f,p.x)*fade(10.14f,8.51f,p.x)*gauss((z+.49f)*1.039f);
        float spindrift=gauss((y-.57f-.29f*boil)*1.74f)*shoulder;
        froth+=spindrift*(.091f+1.137f*mist*mist)*(.37f+.691f*river+1.83f*splash);
        float gapLight=fade(.251f,.703f,noise2(float2(p.x*5.1f,released*7.61f+z))+.26f*cloud);
        // 背面也是流束。光線穿過兩束之間的薄膜時，後方岩壁可從水絲間顯露。
        float arc=discharge(p.x+.11f*age*(turb-.46f),released+.047f);
        float braid=sq(sat(.83f*arc+.516f*jet+.417f*gap-.257f));
        float lace=fade(.287f,.671f,.54f*fine+.36f*jet+.26f*shear+.231f*river);
        body*=mix(1.f,.026f+(.641f+.83f*lace)*braid,core);
        deep*=mix(.71f+.28f*gapLight,.012f+braid*sq(.18f+.53f*gapLight)*.571f,core);
        gas*=1.f-.427f*core*fade(.34f,.91f,y);
        froth*=1.f-.66f*core*fade(.23f,.86f,y);
        float sigma=(body+froth+gas+deep*8.71f)*bank;
        float opacity=1-exp(-sigma*stride);
        float warm=gauss((x+1.47f-.16f*(y-1.f))*.86f);
        float shadow=gauss((x+1.81f-.264f*(y-1.26f))*.79f)*gauss((y-1.44f)*.91f);
        float flash=gauss((x+2.17f-.29f*y)*2.49f)*gauss((y-1.42f)*2.14f);
        flash*=.016f+.76f*sat(gapLight*sq(jet))*fade(.34f,.71f,fine);
        float sky=gauss((x+.71f-.44f*y)*.63f)*fade(.86f,2.79f,y);
        float shine=powr(glint,21.f)*1.19f+powr(beads,31.f)*1.44f;
        shine*=.12f+1.29f*fade(.24f,.72f,boil);
        float3 fill=mix(float3(.006f,.017f,.023f),float3(.079f,.056f,.041f),.64f*warm);
        float3 back=mix(float3(.086f,.14f,.191f),float3(1.06f,.67f,.41f),shadow);
        float3 edgeLight=mix(float3(.54f,.79f,.96f),float3(1.3f,1.f,.76f),warm);
        float bright=fade(.31f,.69f,.39f*cloud+.28f*turb+.18f*jet+.29f*fine);
        float3 wet=fill+back*(.23f*sq(fine)+.097f*sq(jet))*(.14f+.79f*bright);
        wet+=edgeLight*(shine+.097f*sq(sq(beads))*bright+.027f*falling);
        float3 foam=edgeLight*(.013f+.146f*sq(mist)+.091f*sq(beads)+.112f*splash+.419f*sq(sq(beads))*splash);
        foam*=.84f-.21f*rim+.39f*fade(.47f,.78f,boil+.17f*cloud);
        float3 aerosol=mix(float3(.61f,.88f,1.f),float3(1.21f,.98f,.751f),warm);
        float salt=(.009f+.049f*cloud+.19f*sq(beads)+.16f*mist+.71f*shine+.57f*sq(saltation)+.34f*sq(churn))*(.54f+.69f*warm+.79f*bright);
        salt*=.319f+1.438f*sq(churn);
        // 薄水舌透光，厚水舌在下方的泡沫投下冷陰影。取樣偏移跟著體素原點，
        // 用半步和全步的透光率保留捲起的亮邊。
        float cover=0.f;
        if((bubbles>.002f||froth>.173f)&&y<1.97f&&tm>12.02f&&tm<20.61f){
            float3 reach=float3(airX,airY,airZ)*bubbleCell();
            float3 at=(p-float3(airOriginX(),0,airOriginZ()))/reach;
            float3 shift=safeUnit(float3(5.5f,1.86f,33.67f)-p)*.17f/reach;
            if(all(at>.047f)&&all(at<.949f)){
                float front=whitewater.sample(linearEdge,at+.46f*shift,level(0)).r;
                float back=whitewater.sample(linearEdge,at+1.31f*shift,level(0)).r;
                cover=1.f-exp(-1.73f*front-1.41f*back-.48f*bubbles);
            }
        }
        float impact=fade(6.19f,7.43f,p.x)*fade(9.43f,8.26f,p.x)*fade(1.44f,.131f,y);
        float pulse=fade(.51f,.838f,.61f*cloud+.64f*boil);
        salt*=(.56f+.81f*sq(saltation)+.27f*sq(churn))*(1.f-.64f*cover);
        float loft=fade(.21f,.713f,y)*fade(5.83f,7.37f,p.x);
        salt+=fade(.26f,.74f,y)*(.043f+.157f*mist+.47f*sq(churn))*(1.f-.561f*cover);
        salt+=loft*(.079f+.21f*sq(churn)+.24f*sq(mist))*(1.f-.63f*cover);
        foam=foam*(1.f-.53f*cover)+aerosol*impact*(.007f+.162f*sq(pulse)+.39f*mist*sq(sq(saltation)));
        foam*=1.f-.51f*impact;
        wet+=float3(.033f,.048f,.049f)*sky*sq(turb);
        float3 c=(wet*body+foam*froth+gas*aerosol*salt+fill*(.51f+.94f*cloud)*(8.71f*deep))/max(.0001f,body+froth+gas+8.71f*deep);
        c+=float3(1.f,.652f,.411f)*(shadow*(.017f+.138f*sq(cloud))+.86f*flash*(.047f+7.14f*sq(sq(beads))));
        float shaft=gauss((x+2.07f-.293f*(y-1.33f))*2.63f)*gauss((y-1.34f)*2.73f);
        c+=float3(1.f,.595f,.313f)*shaft*(.014f+sq(bright)*sq(jet)*(.11f+2.61f*sq(beads)+23.4f*shine));
        c+=float3(.048f,.041f,.028f)*sky*(.46f+1.14f*cloud);
        float sparkle=gauss((x+1.68f-.33f*y)*.86f)*gauss((y-1.37f)*1.43f);
        c+=float3(1.f,.671f,.314f)*sparkle*sq(bright)*(.021f+.213f*boil+2.71f*shine);
        float feet=gauss((x+1.37f-.27f*(y-.29f))*1.13f)*gauss((y-.21f)*2.37f);
        c+=float3(1.f,.83f,.59f)*feet*(.017f+.19f*sq(boil)+.34f*sq(fine))*
            (.081f+sat(.52f*froth+.58f*gas))*(.39f+.81f*fade(.26f,.79f,boil+mist*.28f));
        float outer=sat(dot(d,normalize(float3(-.17f,.16f,1.f))));
        float glisten=powr(sat(.571f*jet+.28f*fine+.294f*turb),4.2f);
        c+=float3(.056f,.092f,.116f)*core*outer*(.068f+.176f*boil+1.49f*glisten);
        float bias=fade(4.84f,5.66f,p.x)*fade(7.83f,6.32f,p.x);
        c*=.468f+.53f*fade(4.83f,5.53f,p.x);
        c+=GOLD*shine*sq(fine)*bias*(.96f+.77f*shadow);
        c*=.58f+.42f*fade(12,2,t);
        acc=over(acc,float4(c*opacity,opacity));
        if(acc.a>.998f)break;
    }
    acc=over(acc,range<face?over(drop,surge):over(surge,drop));
    float4 mist=vapour(o,d,end,tm,float3(7.61,.18,32.81),float3(5.71f,.39f,.98f),.113f,true);
    acc=over(mist,acc);
    float4 blown=vapour(o,d,end,tm,float3(7.43,1.22,33.32),float3(2.51f,1.77f,1.22f),.079f,false);
    acc=over(acc,blown);
    float far=fade(5.21f,9.34f,start);
    acc.rgb=mix(acc.rgb,mix(float3(luma(acc.rgb)),acc.rgb,.43f)*float3(.28f,.34f,.31f),far);
    return acc;
}
