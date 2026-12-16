struct Branch { float3 o,d,T; int stage; bool submerged; };
constant int inCrown=-2;
inline float3 path(instance_acceleration_structure tree,Scene sc,RockMaps maps,
    texture2d_array<float> ripples,texture3d<float> spray,texture3d<float> whitewater,SprayGrid grid,acceleration_structure<primitive_motion> moving,texture2d_array<float> caustics,texture2d_array<float> shafts,texture2d<float> spectrum,texture3d<float> fluence,
    float3 o,float3 d,float tm,float spread,float index,float phase,bool quick,device const float4* attached,int count){
    float3 total=0,gain=1;float lengthSoFar=0;
    Branch next[2];int size=0;
    int stage=0;
    bool lake=o.y<wave(o.xz,tm,ripples);
    for(int event=0;event<12;event++){
        float epsilon=o.z<4?.000034f:.00049f;
        Hit h=castRay(tree,sc,o,d,epsilon,192.f);
        bool inSheet=stage==inCrown;
        bool freeWater=stage<=0&&!inSheet;
        bool water=false,pearl=false,lip=false;
        float3 normal=0;float radius=0;
        if(freeWater){
            float t=surfaceT(o,d,tm,h.t,ripples);
            water=t<h.t;
            h.t=t;
        }
        if(tm<8.3f&&(event==0||(event<4&&stage==1&&!lake&&tm<.689f))){
            float s=bead(o,d,tm,h.t,normal,radius,attached,count);
            pearl=s<h.t;water=water&&!pearl;h.t=s;
        }
        if(tm>.433f&&tm<.623f&&(!lake||inSheet)){
            float hit=crownHit(o,d,tm,h.t,inSheet,normal);
            if(hit<h.t){
                water=lip=true;pearl=false;h.t=hit;epsilon=.000016f;
            }
        }
        Passage passage={0.f,0.f,d,1.f};
        if(!event&&!lake&&o.z>28.f&&o.z<34.8f&&d.z>.1f){
            passage=crossStream(moving,grid,maps,o,d,h.t,spread);
            if(passage.t>0){h.t=passage.t;water=pearl=false;}
        }
        if(h.kind<0&&!water&&!pearl&&passage.t<=0){
            float outside=daylightExit(o,d);
            if(outside>0.f)h.t=min(h.t,outside);
        }
        float3 p=o+h.t*d;
        lengthSoFar+=h.t;
        float footprint=spread*lengthSoFar;
        if(lake){
            float3 absorb=mix(float3(.36,.148,.102),float3(.63,.217,.231),fade(37.f,43.f,o.z));
            float3 damp=exp(-absorb*h.t*mix(2.03f,1.f,fade(1,10,o.z)));
            float gorge=gauss((o.z-32.44f)*.21f);
            damp*=exp(-float3(1.43f,.57f,.49f)*gorge*h.t);
            float3 nearPt=o+d*min(1.16f*(1.f-.86f*fade(3,1,o.z)),h.t*.47f);
            float3 mist=mix(sublight(nearPt),float3(.0011f,.016f,.017f),gorge);
            if(nearPt.z>39.f){
                float3 light=dispersion(spectrum,nearPt,footprint)*fade(.009f,.37f,abs(d.y));
                float shoals=fade(46.f,60.8f,nearPt.z);
                mist*=mix(float3(.091f,.573f,.551f),WHITE,shoals);
                float dapple=fbm(.21f*nearPt.xz+float2(.016f,-.071f)*tm);
                mist+=light*float3(.053f,.099f,.106f)*(.316f+.993f*dapple);
                total+=gain*suspendedLight(o,d,h.t,tm,phase,footprint,spectrum,caustics);
            }
            float lead=fade(4.91f,1.8f,o.z);
            mist*=mix(WHITE,float3(.29f,.77f,.52f),lead);
            float3 shaft=0;
            if(lead>.001f){
                float len=min(2.71f,h.t);
                for(int j=0;j<26;j++){
                    float3 q=o+d*((float(j)+phase)*len/26.f);
                    float2 v=q.xz-float2(-.064f,2.096f)+q.y*float2(-.364f,-.234f);
                    float u=v.x-.14f*v.y+.007f*sin(q.y*14.71f+.683f*tm+16.7f*v.y);
                    float s=gauss(4.11f*u)*gauss(8.1f*v.y);
                    float veil=.26f+.73f*noise2(v*float2(39.3f,5.6f)+.23f*tm);
                    float light=.601f*gauss((u-.047f)*79.f)+.58f*gauss((u+.035f)*118.f)+.33f*gauss((u-.104f)*142.f);
                    light+=.264f*gauss((u-.016f)*91.f)+.34f*gauss((u+.108f)*99.f);
                    float glint=gauss(q.y*31.f)*(.51f+noise2(v*27.83f+.73f*tm));
                    float shine=fade(-.46f,.036f,q.y);
                    shaft+=float3(.021f,.554f,.731f)*s*shine*(.418f*veil+light*(1.23f*veil+.248f)+.114f*glint);
                    if(o.z>1.08f&&o.z<3.9f){
                        // 出水前掠過的第二束光，斜向穿過靠近上層岩棚的薄水區。
                        float2 r=q.xz-float2(-.524f,3.447f)+q.y*float2(.37f,.27f);
                        float depth=gauss(5.64f*r.y)*fade(.077f,-.021f,q.y);
                        float side=r.x-.31f*r.y+.014f*sin(12.7f*q.y+17.6f*r.y+.79f*tm);
                        float mote=noise2(r*float2(32.3f,21.61f)+.139f*tm);
                        float beam=gauss((side+.014f)*26.f)*(.23f+.74f*mote)+.411f*gauss((side-.412f)*18.3f);
                        float cloud=value3(q*float3(19.1f,13.17f,18.4f)+.317f*tm);
                        float band=gauss(6.7f*side)+.47f*gauss(11.3f*(side-.41f))+.61f*gauss(17.4f*(side+.271f));
                        float slit=gauss((side-.051f)*37.4f)+.471f*gauss((side+.069f)*63.f);
                        shaft+=float3(.064f,.396f,.585f)*depth*(band*.257f+.381f*slit+.57f*beam)*(.076f+.91f*mote)*(.327f+.914f*cloud)*fade(1.08f,2.163f,o.z)*fade(3.9f,3.12f,o.z);
                    }
                }
                total+=gain*shaft*(len*lead/26.f);
            }
            float2 u=o.xz+float2(.71f,-.56f)*o.y;
            float2 angle=d.xz+float2(.71f,-.56f)*d.y;
            float scatter=0;
            for(int i=0;i<14;i++){
                float2 q=u+angle*min(h.t,2.5f)*(i+.5f)/14;
                float k=q.x+.58f*q.y-1.46f;
                scatter+=gauss(k*4.92f)*(.52f+.48f*sin(41*k+tm))+.46f*gauss((k+.37f)*13);
            }
            mist+=float3(.005,.019,.018)*(scatter/14.f)*fade(6,1,o.z);
            total+=gain*mist*(1-damp);gain*=damp;
        }else{
            float fog=exp(-airWeight(.5f*(o+p))*h.t);
            if(h.kind<0&&!water&&!pearl&&passage.t<=0)fog=.84f;
            float3 glow=fogScatter(o,d,h.t,tm,phase,shafts)*(1-fog);
            if(!event)glow+=driftDust(o,d,h.t,spread,tm,shafts);
            if(o.z<24.74f&&o.z>2.81f&&p.z>21.44f){
                float4 drops=seepage(o,d,h.t,tm,spread,maps[11]);
                glow=glow*(1-drops.a)+drops.rgb;
                fog*=1-drops.a;
            }
            if(max(o.z,p.z)>57.f){
                float4 falls=waterfalls(o,d,h.t,tm,maps,spread,phase);
                // 仰望瀑腳時，逆光穿過水柱下半部的細霧。沿真實反射光線
                // 評估發亮的範圍，倒影會隨波面法線破碎，也會被岸石遮擋。
                float light=fade(.071f,.86f,d.y)*fade(1.03f,.17f,abs(o.y));
                float foot=fade(.097f,.016f,abs(o.y))*fade(.017f,.122f,d.y)*fade(.517f,.231f,d.y);
                float through=1.f+light*(3.53f+4.81f*light)+.374f*foot;
                glow=glow*(1-falls.a)+falls.rgb*through;
                fog*=1-falls.a;
            }
            if(max(o.z,p.z)>sprayOriginZ()&&min(o.z,p.z)<35.19f){
                float4 sheet=curtain(o,d,h.t,tm,phase,spray,whitewater,grid,moving,maps,spread);
                glow=glow*(1-sheet.a)+sheet.rgb;
                fog*=1-sheet.a;
            }
            if(o.z>3.f&&o.z<32.2f&&p.z>26.8f){
                float4 air=spillLight(o,d,h.t,tm,phase);
                glow=glow*(1-air.a)+air.rgb;
                fog*=1-air.a;
            }
            total+=gain*glow;gain*=fog;
        }
        if(passage.t>0){
            total+=gain*(1.f-passage.transmit)*float3(.047f,.069f,.091f);
            gain*=passage.transmit;
            d=passage.d;
            o=p+passage.step+.00015f*d;
            if(peak(gain)<.003f)break;
            continue;
        }
        bool finished=false;
        if(water||pearl){
            if(!pearl&&!lip){
                normal=oriented(waveNormal(p.xz,tm,footprint,ripples),d);
                float4 state=poolState(ripples,p.xz,tm);
                float foam=state.z;
                if(p.z>24.f){
                    float2 uv=p.xz*.173f;
                    float2 v=float2(.023f,-.14f+.058f*sin(uv.x*1.26f));
                    float2 flow=uv+v*tm+float2(.17f,.21f)*noise2(uv*1.86f+.28f*tm);
                    float m=max(0.f,log2(max(.01f,footprint*309.f)));
                    float froth=maps[12].sample(mirror,flow,level(m)).r;
                    float local=fade(26.f,28.f,p.z)*fade(37.14f,35.1f,p.z)*fade(5.04f,6.f,tm)*fade(20.98f,20.48f,tm);
                    if(local>.001f){
                        float4 drift=ripples.sample(linearEdge,(p.xz-float2(-.6,24.65))/16.64f,3,level(0));
                        float blend=.5f-.5f*cos(TAU*tm);
                        float lod=log2(max(1.f,footprint*867.f));
                        float2 a=(p.xz+drift.xy)*.73f,b=(p.xz+drift.zw)*.73f;
                        float q=maps[12].sample(mirror,a,level(lod)).r;
                        float r=maps[12].sample(mirror,b+.49f,level(lod)).r;
                        float thin=mix(maps[18].sample(mirror,b*1.7f,level(lod+.62f)).r,
                            maps[18].sample(mirror,a*1.7f+.43f,level(lod+.62f)).r,blend);
                        froth=mix(froth,.94f*mix(r,q,blend)+.31f*thin,local);
                    }
                    foam+=.33f*froth*(state.w+.44f*sat(abs(state.y)*.73f));
                    foam=sat(foam*(.22f+froth*1.57f));
                    foam*=mix(1.f,.073f+.91f*fade(30.93f,32.57f,p.z),local);
                    if(p.x<-6.f&&p.z>41.f)foam=sat(foam+.76f*state.z+.781f*state.w*froth);
                }
                if(foam>.001f){
                    float scale=mix(17.f,2.74f,fade(35.f,67.f,p.z));
                    float2 uv=p.xz*scale+float2(.76f,-2.19f)*tm;
                    float texture=fbm(uv+float2(.23f,1.2f)*noise2(uv*.52f-tm));
                    float flecks=noise2(uv*6.17f+3.49f*texture);
                    float veil=fade(.34f,.88f,.63f*foam+.66f*texture+.29f*flecks);
                    float alpha=sat(foam*(.18f+.8f*veil)+.15f*abs(state.y)*foam);
                    float3 sun=mix(COOL,GOLD,gauss((p.x-5.74f)*.91f)*gauss((p.z-33.f)*.71f));
                    total+=gain*alpha*sun*(.11f+.63f*texture*texture+.44f*flecks);
                    gain*=1-alpha;
                }
            }
            float eta=lake?1.333f:1.f/1.333f;
            float F=fren(sat(-dot(normal,d)),eta);
            float3 R=reflect(d,normal),T=refract(d,normal,eta);
            float3 emerge=p;
            if(pearl){
                // 球的另一面會再折射一次，水下氣泡的臨界角則會形成銀色外圈。
                float3 west=safeUnit(float3(-.54f,.79f,.31f));
                float3 east=safeUnit(float3(.79f,.38f,-.54f));
                float core=powr(sat(dot(R,west)),47.f);
                float rail=gauss((R.y-.46f+.21f*R.x)*31.f);
                float rim=gauss((R.y+.48f+.33f*R.x)*38.f);
                float3 glint=WHITE*(.089f+8.14f*core+.23f*rail)+GOLD*(16.7f*powr(sat(dot(R,east)),37.f)+.74f*rim);
                float3 environment=capture(p,R)*(lake?.56f:1.84f)+glint;
                float pearlLight=gauss((R.y-.583f-.093f*R.x)*9.27f);
                if(tm<.86f){
                    float amber=gauss((R.x-.54f)*12.3f)*gauss((R.y-.19f)*5.7f);
                    environment=environment*.64f+GOLD*(6.4f*amber+13.f*powr(sat(dot(R,east)),158.f));
                    glint*=.53f;
                    pearlLight*=.24f;
                    float border=powr(1.f-sat(-dot(normal,d)),2.47f);
                    float angle=gauss((R.x+.413f+.19f*R.z)*31.f);
                    environment+=border*mix(GOLD,COOL,sat(-R.x+.24f))*(1.17f+2.81f*angle);
                }
                total+=gain*(F*environment+.036f*glint+WHITE*.48f*pearlLight);
                if(F<.9999f){
                    float distance=-2.f*radius*dot(T,normal);
                    emerge+=T*distance;
                    float3 outNormal=safeUnit(normal+T*(distance/max(.000001f,radius)));
                    float3 outRay=refract(T,-outNormal,1.f/eta);
                    float exitF=fren(sat(dot(T,outNormal)),1.f/eta);
                    total+=gain*exitF*(1-F)*capture(p,reflect(T,outNormal))*.34f;
                    gain*=1-exitF;
                    if(sq3(outRay)>.1f)T=safeUnit(outRay);
                }
            }else{
                float ca=sat(dot(R,regionKey(p)));
                float micro=fade(5,2,p.z);
                float gate=gauss((p.z-32.48f)*.33f)*gauss((p.x-7.32f)*.35f);
                if(gate>.001f&&!lake){
                    float3 lamp=safeUnit(float3(5.45f,1.04f,32.91f)-p);
                    float flash=sat(dot(R,lamp));
                    float2 slope=R.xy/max(.12f,R.z)-lamp.xy/max(.12f,lamp.z);
                    float arc=gauss(slope.x*5.96f)*gauss(slope.y*2.11f)*fade(.07f,.43f,R.z);
                    float crest=powr(sat(dot(R,safeUnit(float3(6.13f,2.87f,33.5f)-p))),157.f);
                    float beam=powr(sat(dot(R,safeUnit(float3(6.86f,.86f,33.17f)-p))),87.f);
                    float3 glow=GOLD*(97.f*powr(flash,1183.f)+14.92f*powr(flash,181.f)+1.24f*arc+3.18f*crest);
                    float crestLight=gauss((R.x+.34f*R.y-.19f)*21.f)*sat(R.z);
                    glow+=float3(.63f,.86f,.96f)*(.138f*sq(sat(R.y))+1.34f*beam+.67f*crestLight);
                    glow+=GOLD*gauss((R.x+.47f*R.y+.22f)*29.f)*powr(sat(R.z),4.f);
                    float chop=powr(sat(dot(R,safeUnit(float3(7.284f,1.88f,32.44f)-p))),183.f);
                    float spray=powr(sat(dot(R,safeUnit(float3(6.637f,.39f,32.58f)-p))),1584.f);
                    glow+=float3(.71f,.91f,1.19f)*(2.41f*chop+1.37f*beam)+GOLD*9.14f*spray;
                    float caustic=gauss((p.x-7.19f)*1.91f)*gauss((p.z-30.79f)*2.26f);
                    float3 lagoon=float3(.003f,.067f,.065f)*caustic*sat(1.32f-F)*(.55f+.61f*sat(1.19f-R.y));
                    total+=gain*gate*(glow*(F+.071f)+ICE*.0047f*(1-F)+lagoon);
                }
                if(!lake&&p.z>20.1f&&p.z<32.f){
                    float clear=gauss((p.x-6.17f)*1.42f)*gauss((p.z-28.43f)*.684f);
                    float faint=gauss((p.x-3.72f)*.96f)*gauss((p.z-24.32f)*.964f);
                    float wet=sq(sat(dot(R,safeUnit(float3(7.18f,.81f,31.14f)-p))));
                    float glint=gauss((R.y-.067f)*27.1f)*gauss((R.x-.418f)*7.31f);
                    float3 silver=float3(.263f,.94f,1.251f)*(.047f+.761f*glint);
                    float3 teal=float3(.014f,.373f,.361f)*(.183f+.616f*wet);
                    float power=(.13f+.24f*F+.57f*F*glint)*(.42f+.51f*wet);
                    total+=gain*power*(silver+teal)*(clear+.168f*faint);
                }
                if(!lake&&p.z>37.f){
                    float3 key=safeUnit(float3(-6.1f,2.78f,72.1f)-p);
                    float3 halo=safeUnit(float3(-2.3f,5.7f,77.43f)-p);
                    float gleam=dot(R.xz,safeUnit(float3(key.x,0,key.z)).xz);
                    float caustic=dot(R.xz,safeUnit(float3(halo.x,0,halo.z)).xz);
                    float stripe=gauss((R.y-key.y)*8.1f);
                    float glow=powr(sat(dot(R,key)),261.f);
                    float rim=powr(sat(dot(R,halo)),1461.f);
                    float lamp=.78f*powr(sat(dot(R,key)),2471.f)+.347f*glow+.106f*powr(sat(gleam),178.f)+.81f*powr(sat(caustic),1088.f)*stripe;
                    float3 quartz=safeUnit(float3(-.773f,9.61f,76.8f)-p);
                    float flash=powr(sat(dot(R,key)),6784.f)*5.61f;
                    flash+=powr(sat(dot(R,halo)),5310.f)*7.36f;
                    flash+=powr(sat(dot(R,quartz)),4951.f)*4.73f;
                    float spoke=gauss((R.y-.163f-.173f*R.x)*35.f);
                    float split=powr(sat(gleam),917.f)*spoke+powr(sat(caustic),1641.f)*.12f;
                    float wash=gauss((p.z-62.f)*.058f)*fade(3.41f,7.61f,p.x);
                    float hall=fade(37.f,44.f,p.z)*fade(79.f,67.f,p.z);
                    float3 outcrop=safeUnit(float3(-11.31f,3.24f,69.15f)-p);
                    float3 needle=safeUnit(float3(-3.17f,6.2f,71.9f)-p);
                    float3 crack=safeUnit(float3(.79f,3.89f,73.76f)-p);
                    float streak=powr(sat(dot(R,outcrop)),1511.f);
                    float spark=powr(sat(dot(R,needle)),3191.f);
                    float line=powr(sat(dot(R,crack)),6283.f);
                    float3 reflection=GOLD*(.118f*lamp+.86f*rim+.63f*split+.77f*flash+.59f*streak+1.77f*spark);
                    reflection+=float3(.397f,1.13f,1.341f)*1.37f*line;
                    float2 edge=wellLight(p,footprint,shafts,1);
                    float west=powr(sat(dot(R,WEST_RIM)),48.f);
                    float east=powr(sat(dot(R,EAST_RIM)),74.f);
                    total+=gain*GOLD*(.01f*(edge.x+edge.y)+F*(west*edge.x+east*edge.y)*2.2f);
                    // 晶島邊緣的透光碎晶是低處的面光源。只有反射方向穿過
                    // 這段晶脊的波紋才看得到細長高光，不能整片水面一起亮。
                    float3 crest=safeUnit(float3(4.77f,1.63f,74.23f)-p);
                    float3 tip=safeUnit(float3(7.34f,.81f,74.69f)-p);
                    float3 side=safeUnit(float3(-13.11f,2.03f,76.43f)-p);
                    float glint=powr(sat(dot(R,crest)),1203.f)+.39f*powr(sat(dot(R,tip)),1791.f);
                    float silver=powr(sat(dot(R,side)),837.f);
                    float cooling=gauss((p.z-64.19f)*.13f)*gauss((p.x-8.7f)*.27f);
                    float bronzing=gauss((p.z-57.81f)*.095f)*gauss((p.x-1.78f)*.19f);
                    float3 sun=GOLD*silver*bronzing*.754f;
                    float3 crystal=float3(.074f,1.69f,1.624f)*glint*cooling*1.452f;
                    total+=gain*F*hall*(reflection+ICE*.011f*wash+sun+crystal);
                    // 日輪的小尺度反光沿著與晶面相同的平行方向。其餘天空由反射射線取樣。
                    if(p.z>49.f&&dot(R,SUN)>.963f){
                        float solar=wellLight(p,footprint,shafts).x;
                        float flash=powr(sat(dot(R,SUN)),4861.f);
                        float sparkle=powr(sat(dot(R,SUN)),478.f);
                        total+=gain*F*GOLD*solar*(57.f*flash+1.23f*sparkle);
                    }
                }
                if(lake&&micro>.001f){
                    float2 v=p.xz-float2(-.074f,2.096f);
                    float rim=gauss(v.x*5.84f)*gauss(v.y*8.71f);
                    float rimLight=gauss((R.y+.35f+.19f*R.x)*28.f);
                    float fleck=gauss((R.y+.27f-.41f*R.x)*31.f);
                    float crest=gauss((p.z-1.65f)*4.12f)*gauss((p.x-.147f)*2.73f);
                    float band=gauss((R.x-.372f+.16f*R.y)*23.3f)*gauss((R.z-.816f)*5.1f);
                    float3 wash=ICE*rim*(.036f+.29f*rimLight)+GOLD*crest*(.093f*band+.16f*fleck);
                    float rime=fade(.62f,1.53f,p.z)*fade(2.57f,1.89f,p.z)*fade(.012f,.183f,p.x);
                    float3 amber=safeUnit(float3(.432f,-.21f,2.208f)-p);
                    float3 crystal=safeUnit(float3(.668f,-.353f,2.11f)-p);
                    float shift=powr(sat(dot(R,amber)),83.f);
                    float reflected=powr(sat(dot(R,crystal)),189.f);
                    float stripe=gauss((R.y+.117f+.41f*R.x)*93.f);
                    float arc=gauss((R.y+.34f+.312f*R.x)*171.f);
                    float3 mottle=GOLD*(.087f*shift+.147f*reflected+.091f*stripe+.64f*arc);
                    float warm=gauss((R.y+.228f+.076f*(R.x-.63f))*87.f);
                    float wake=gauss((R.y+.269f-.171f*(R.x-.63f))*149.f);
                    float light=gauss((p.z-1.613f)*5.261f)*gauss((p.x-.449f)*6.47f);
                    mottle+=light*GOLD*(1.341f*warm+.847f*wake+.047f);
                    wash+=rime*(mottle+.021f*float3(.42f,.74f,.716f));
                    total+=gain*F*micro*wash;
                }
                float longLine=gauss((R.x+.076f+.56f*R.y)*49.f)*fade(.87f,.97f,R.z);
                float glimmer=powr(sat(dot(R,normalize(float3(.34,.147,1.0)))),312.f);
                float goldLine=gauss((R.x-.24f+.35f*R.y)*79.f)*fade(.1f,.27f,R.y);
                float3 window=COOL*(.007f*longLine+.037f*glimmer)+GOLD*(goldLine*.091f+.078f*glimmer);
                float3 stripLight=safeUnit(float3(.111f,.039f,.164f)-p);
                float q=dot(R,stripLight);
                float flash=powr(sat(q),2633.f);
                float bands=gauss((R.x+.63f*R.y-.016f)*197.f)*fade(.64f,.92f,R.z);
                float pale=gauss((R.y-.084f+.116f*R.x)*147.f);
                float blue=gauss((R.y-.082f+.124f*R.x)*151.f);
                float gleam=gauss((p.x-.071f)*22.f)*gauss((p.z+.034f)*11.f);
                window+=GOLD*(flash*.58f+.024f*bands)*fade(.47f,.12f,p.z)+
                        (.143f*GOLD*pale+.063f*ICE*blue)*gleam;
                if(!lake&&p.z<.26f&&p.x>-.038f){
                    // 薄片迎光面的高光在各個小波峰上形成斷續的亮線。
                    float3 blue=safeUnit(float3(.0831f,.0317f,.103f)-p);
                    float3 cleave=safeUnit(float3(.0967f,.0282f,.0992f)-p);
                    float3 chip=safeUnit(float3(.1184f,.0414f,.117f)-p);
                    float3 lip=safeUnit(float3(.0747f,.0234f,.1314f)-p);
                    float ref=powr(sat(dot(R,cleave)),491.f);
                    float beam=powr(sat(dot(R,chip)),1316.f);
                    float prism=powr(sat(dot(R,blue)),2393.f);
                    float fleck=powr(sat(dot(R,lip)),4213.f);
                    float sparkle=gauss((R.y-.173f+.34f*R.x)*189.f);
                    float2 notch=R.xy-cleave.xy;
                    float side=gauss((notch.x-.43f*notch.y)*83.f)*gauss(notch.y*12.31f);
                    float area=fade(-.021f,.041f,p.x)*fade(.145f,.063f,p.z)*fade(-.172f,-.098f,p.z);
                    float3 split=.63f+.391f*cos((R.x*91.f+R.y*13.f)+float3(.27f,2.42f,4.38f));
                    float3 opening=safeUnit(float3(.097f,.0151f,.093f)-p);
                    float3 ledge=safeUnit(float3(.087f,.0141f,.093f)-p);
                    float3 white=safeUnit(float3(.103f,.019f,.098f)-p);
                    float amber=powr(sat(dot(R,ledge)),4381.f);
                    float sun=powr(sat(dot(R,opening)),9771.f);
                    float rose=powr(sat(dot(R,white)),6141.f);
                    window+=area*(GOLD*amber*1.01f+float3(.89f,1.27f,1.3f)*sun*3.95f+float3(1.f,.41f,.64f)*rose*2.51f);
                    window+=area*(GOLD*(.029f*ref+.387f*beam+.291f*side+.088f*sparkle)+ICE*(.416f*prism+.29f*fleck)+sq(ref)*split*.681f);
                }
                float crown=gauss(length(p.xz-IMPACT)/.071f)*gauss((tm-.5f)/.149f);
                float rim=fade(.26f,.74f,length(normal.xz));
                window+=crown*rim*(.019f*COOL+19*GOLD*powr(sat(dot(R,safeUnit(float3(.18f,.56f,-.892f)))),49.f));
                window+=crown*rim*(1.62f*GOLD*gauss((R.y-.1f-.46f*R.x)*31.f)+
                    3.79f*WHITE*gauss((R.z+.31f+.26f*R.y)*54.f));
                float rad=length(p.xz-IMPACT);
                if(crown>.003f&&tm>.43f&&rad<.017f){
                    float w=atan2(p.z,p.x-IMPACT.x);
                    float t=tm-.43f;
                    float top=crownH(t,w);
                    float crest=gauss((p.y-top)*4060.f)*fade(.0016f,.0036f,top);
                    float ribbon=gauss((p.y-.00099f)*4730.f)*fade(.011f,.004f,abs(rad-crownR(t,w)));
                    float fire=powr(sat(dot(R,safeUnit(float3(.187f,-.41f,-.89f)))),7.76f);
                    window+=(.098f*crest+.069f*ribbon)*mix(GOLD,WHITE,rim)+
                        (.071f*rim+.64f*crest)*fire*WHITE;
                }
                float roll=gauss((rad-.043f)*24.f)*gauss((tm-.51f)*8.1f);
                float rimLight=powr(sat(dot(R,safeUnit(float3(-.15f,.132f,1)))),251.f);
                window+=roll*(.014f*COOL+.181f*GOLD*rimLight)*fade(.051f,.19f,length(normal.xz));
                window+=crown*rim*WHITE*(.19f+3.19f*gauss((R.y-.51f+R.x*.63f)*17.f));
                window+=crown*WHITE*powr(sat(dot(R,safeUnit(float3(.52f,.57f,-.612f)))),31.f)*7.43f;
                window+=crown*rim*GOLD*gauss((R.x-.131f-R.z*.43f)*26.3f)*5.16f;
                float longArc=gauss((R.y-.192f+.13f*R.x)*87.f);
                float shortArc=gauss((R.y-.214f-.074f*R.x)*138.f);
                float lamp=gauss((R.x+.286f)*4.84f)+.42f*gauss((R.x+.033f)*12.63f);
                float2 ringAxis=float2(-.213f,.688f);
                float mirror=gauss((R.z+dot(R.xy,ringAxis)-1.025f)*131.f);
                float ringSpot=powr(sat(dot(R,safeUnit(float3(.07f,.134f,1)))),46.f);
                float glimmerArc=lamp*(.018f+.41f*mirror*ringSpot)*fade(.006f,.102f,length(normal.xz));
                window+=roll*glimmerArc*(1.15f*GOLD+COOL*.11f);
                window+=roll*(GOLD*.769f*longArc+ICE*.539f*shortArc)*lamp;
                if(!lip&&rad<.151f&&tm<1.29f){
                    float guide=fade(.014f,.026f,rad)*fade(.141f,.078f,rad);
                    float strip=gauss((R.y-.113f-.063f*R.x)*189.f)+.67f*gauss((R.y-.141f+.026f*R.x)*139.f);
                    float moon=gauss((R.y-.053f+.037f*R.x)*175.f);
                    float upturn=fade(.007f,.041f,length(normal.xz));
                    float bright=gauss((R.x+.103f)*13.87f)+.64f*gauss((R.x+.361f)*17.6f);
                    float crest=fade(.004f,.089f,tm-.43f)*fade(1.21f,.49f,tm);
                    window+=guide*upturn*crest*(GOLD*(.81f*strip)*bright+ICE*moon*(.062f+.179f*bright));
                }
                if(!lake&&p.z<.173f){
                    float light=gauss((rad-.058f)*26.4f)*fade(.0017f,.0573f,length(normal.xz));
                    float shimmering=gauss((R.y-.151f-.267f*R.x)*181.f);
                    float warm=gauss((R.y-.159f+.096f*R.x)*191.f);
                    float thin=gauss((R.y-.092f-.038f*R.x)*286.f);
                    float amber=gauss((R.x+.086f)*19.7f);
                    float blue=gauss((R.x+.249f)*14.7f);
                    window+=light*(GOLD*amber*(warm*.697f+.249f*thin)+ICE*blue*(.872f*shimmering+.478f*thin));
                }
                if(lip){
                    float skySlit=gauss((R.y-.31f+.34f*R.x)*103.f);
                    float strip=gauss((R.y-.043f-.21f*R.x)*171.f);
                    window=window*(inSheet?.073f:.177f)+skySlit*COOL*1.37f+strip*GOLD*2.18f;
                    float az=atan2(p.z,p.x-IMPACT.x);
                    float top=crownH(tm-.43f,az);
                    float edge=gauss((p.y-top-.00007f)*4193.f);
                    float bead=fade(.0052f,.0066f,top);
                    float lit=gauss((R.y-.42f+.317f*R.x)*12.5f);
                    float gleam=gauss((dot(R,safeUnit(float3(.48f,.43f,-.49f)))-.981f)*57.f);
                    float scatter=gauss((R.y-.11f-.36f*R.x)*23.f);
                    float backlight=fade(-.61f,.26f,sin(az));
                    total+=gain*(.317f+.683f*backlight)*mix(WHITE,GOLD,sat(R.x))*
                        (edge*(.021f+.042f*bead+.29f*lit)+bead*(.213f*scatter+.67f*gleam));
                }
                float3 ripple=capture(p,R)*.183f;
                total+=gain*F*(GOLD*(lip?.29f:1.f)*(1.56f*powr(ca,112.f)+56.f*powr(ca,3896.f))+
                  micro*(lake?.13f:1.f)*(window+ripple*fade(.028f,.23f,length(normal.xz)))+
                  .0034f*COOL*fade(.65f,.99f,R.z)*micro);
            }
            if(F>=.9999f){
                d=R;o=p+epsilon*(lip?normal:d);stage=lip?(inSheet?inCrown:0):1;
            }else{
                if(size<2&&peak(gain)*F>.005f){
                    float3 reflected=gain*F;
                    if(!lake&&p.z<.72f&&!lip){
                        // 掠入射時保留晶脈的倒影，視線壓低後能透過波谷看見碎石。
                        float pool=fade(.71f,.143f,p.z)*fade(.211f,.043f,p.x);
                        reflected*=mix(WHITE,float3(.247f,.319f,.323f),pool*fade(.051f,.219f,-d.y));
                    }
                    if(!lake&&p.z>36.f){
                        float polar=fade(36.f,44.f,p.z)*fade(69.41f,57.f,p.z);
                        float view=fade(.036f,.176f,-d.y);
                        float shimmer=fade(.26f,.52f,R.x+1.16f*R.y);
                        reflected*=mix(WHITE,float3(.34f,.51f,.541f),polar*(.62f+.37f*view-.37f*shimmer));
                    }
                    int state=lip?(inSheet?inCrown:0):1;
                    next[size++]=Branch{p+(lip?normal:R)*epsilon,R,reflected,state,lake};
                }
                d=T;o=emerge+epsilon*(lip?-normal:d);gain*=1.f-F;
                stage=lip?(inSheet?0:inCrown):(pearl?0:1);
                if(!pearl)lake=!lake;
            }
        }else if(h.kind<0){total+=gain*skyLight(o,d);finished=true;}
        else if((h.kind==21||h.kind==24)&&!lake){
            float3 onward=d;
            float4 film=0.f;
            if(h.kind==24)film=overfallFilm(p,d,h,tm,footprint,maps);
            else film=springFilm(p,d,h,maps,tm,footprint,onward);
            total+=gain*film.rgb;
            gain*=1.f-film.a;
            d=onward;o=p+d*.0013f;
        }else if(h.kind<32){
            bool perched=h.kind==9&&p.x<-.51f&&p.z>42.f&&d.y<-.029f&&h.n.y>.26f;
            auto surface=perched?terraceWater(tree,sc,p,d,h,maps,shafts,tm,footprint):
                                  wetRock(p,h,d,tm,footprint,maps);
            if(lake&&tm<8.6f){
                float facing=sat(dot(surface.normal,-incidence()));
                float shallows=fade(.079f,.293f,-o.y);
                float front=gauss((p.z+.094f)*11.62f)*gauss((p.x-.021f)*9.42f);
                surface.radiance+=mix(.061f+1.29f*front,1.f,shallows)*(.019f+1.24f*surface.diffuse)*causticLight(caustics,p,tm,footprint)*(.31f+facing);
                // 微小氣泡散射的水色補光，隨與透光晶面的距離衰減。
                float slope=p.y+.451f-(p.x+.103f)*.487f;
                float halo=gauss((p.z-1.494f)*7.54f)*gauss(slope*13.1f);
                float sand=fade(.43f,.967f,p.z)*fade(2.17f,1.48f,p.z)*gauss((p.x-.313f)*2.38f);
                float3 diffuse=surface.diffuse+float3(.026f,.041f,.033f);
                float3 rim=safeUnit(float3(.17f,.14f,1.781f)-p);
                float reflection=powr(sat(dot(reflect(d,surface.normal),rim)),31.f);
                float veil=gauss((p.z-.863f)*3.51f)*gauss((p.x-.49f)*2.31f);
                float3 bankFill=float3(.063f,.166f,.184f)*veil*(.24f+.71f*facing);
                float3 spreadGlow=halo*float3(.106f,.571f,.494f)*(.41f+.72f*facing);
                float ledge=gauss((p.z-1.346f)*6.418f)*gauss((p.x-.282f)*3.813f);
                float sandLight=fade(.23f,.67f,fbm(13.73f*p.xz+.073f*p.y));
                float3 crystal=halo*float3(.514f,3.13f,2.33f)*gauss((p.x-.223f)*4.21f);
                float3 bounce=ledge*float3(.873f,.559f,.243f)*(.391f+.781f*sandLight);
                surface.radiance+=(crystal+bounce)*(.033f+1.271f*surface.diffuse)*(.23f+.81f*facing);
                float light=sat(dot(surface.normal,rim));
                surface.radiance+=diffuse*(spreadGlow+bankFill+sand*float3(.297f,.253f,.176f)*(.21f+.76f*light));
                surface.radiance+=GOLD*reflection*(.121f*sand+.073f*veil);
                float fine=gauss((p.z+.067f)*8.22f)*fade(.022f,-.038f,p.y);
                surface.radiance+=fine*float3(.057f,.339f,.221f)*(.0013f+.64f*surface.diffuse);
                if(tm<3.91f&&p.z<.194f){
                    // 岩棚下方只有迎向左側天光和右岸晶脈的石面能接到斜光，石縫仍留在陰影裡。
                    float cove=gauss((p.z+.119f)*10.86f)*gauss((p.x+.021f)*6.31f)*fade(.081f,-.026f,p.z)*fade(3.91f,2.71f,tm);
                    float3 side=safeUnit(float3(-.371f,.083f,.047f)-p);
                    float3 facet=safeUnit(float3(.093f,.016f,.108f)-p);
                    float3 gravel=surface.diffuse+float3(.0071f,.0106f,.0101f);
                    float3 tint=float3(.111f,1.24f,1.31f)*sq(sat(dot(surface.normal,side)));
                    float rim=sq(sat(dot(surface.normal,facet)));
                    float glint=powr(sat(dot(reflect(d,surface.normal),facet)),65.f);
                    float3 quartz=float3(1.564f,1.461f,.924f)*rim;
                    float3 river=causticLight(caustics,p,tm,footprint);
                    float cover=.692f+.54f*fade(-.072f,-.131f,p.x)+1.13f*gauss((p.x-.003f)*27.6f);
                    float3 spread=(.769f+13.18f*river)*cover*float3(.874f,1.27f,1.23f);
                    surface.radiance=surface.radiance*(1.f-.41f*cove)+cove*(gravel*(tint+quartz)*spread+glint*.054f*GOLD);
                }
                float2 exit=p.xz-float2(-.524f,3.447f)+p.y*float2(.37f,.27f);
                float haloLight=gauss(exit.x*3.28f)*gauss(exit.y*3.41f);
                surface.radiance+=haloLight*float3(.091f,.567f,.81f)*(.029f+1.37f*surface.diffuse)*(.214f+.72f*facing);
                float bank=gauss((p.x+.272f)*5.26f)*gauss((p.z-1.79f)*3.12f);
                surface.radiance+=.28f*bank*ICE*(.016f+surface.diffuse)*(.26f+.95f*facing);
            }
            if(p.z>40.f&&p.z<106.f&&p.y<5.f){
                float3 flux=dispersion(spectrum,p,footprint);
                float3 lamp=safeUnit(float3(-.56f,.86f,.53f));
                float n=sat(dot(lamp,surface.normal));
                float3 albedo=surface.diffuse;
                if(lake){
                    float2 uv=p.xz*.51f+tm*.11f;
                    float shaft=gauss((p.x-8.53f+.31f*(p.z-65.f))*.24f)*gauss((p.z-63.f)*.061f);
                    float angle=gauss((p.x-9.86f+.16f*(p.z-55.f))*.32f)*gauss((p.z-56.f)*.146f);
                    // 兩層沉積岩只在迎著天窗的一側變亮。沿深度讓紅光先被吸收，
                    // 保留晶島周圍的淺金色石面與兩道水下斷層之間的暗溝。
                    float2 ray=p.xz+float2(.44f,.147f)*p.y;
                    float radial=length((ray-float2(-2.31f,79.2f))/float2(15.3f,10.83f));
                    float fringe=gauss((radial-1.17f)*2.68f);
                    float west=gauss((p.x+13.71f)*.189f)*gauss((p.z-78.26f)*.081f);
                    float east=gauss((p.x-12.76f)*.126f)*gauss((p.z-75.91f)*.131f);
                    float lip=gauss((p.x+1.62f)*.169f)*gauss((p.z-68.42f)*.244f);
                    float slope=gauss((ray.x-12.61f+.927f*(ray.y-62.1f))*.296f)*gauss((ray.y-59.8f)*.079f);
                    float high=fade(-.26f,.64f,dot(surface.normal,EDGE_RAY));
                    float pattern=shimmer(uv+.061f*p.y,tm);
                    float caustic=shoalLight(caustics,p);
                    float body=fade(-6.83f,-.18f,p.y);
                    float ridge=gauss((p.x-6.17f+.78f*(p.z-66.f))*.272f)*gauss((p.z-63)*.076f);
                    float mottled=fade(.27f,.71f,noise2(p.xz*.43f)*.47f+.63f*fbm(1.87f*p.xz));
                    float3 blue=float3(.047f,1.269f,1.245f)*(1.23f*shaft+.91f*angle);
                    blue+=float3(.117f,1.31f,1.14f)*ridge;
                    float3 detail=.34f*albedo+.34f*surface.radiance;
                    float3 flare=float3(1.73f,2.63f,3.14f)*flux;
                    float3 scattered=(.015f+1.17f*detail)*(blue+flare);
                    float edge=fade(.12f,.71f,n);
                    float3 limestone=h.kind==14?float3(.137f,.521f,.479f):float3(.046f,.199f,.196f);
                    float3 spot=limestone*(.027f+3.42f*albedo+.54f*detail)*(.11f+1.13f*edge)*(.41f+1.06f*mottled);
                    float3 aqua=float3(.029f,.821f,.75f)*(.59f*fringe+.267f*lip+.89f*east+.81f*slope+.42f*west);
                    float3 warm=float3(1.178f,.783f,.39f)*(.83f*west+.147f*lip+.047f*ridge+.061f*fringe);
                    float3 glints=aqua+warm*(.22f+.87f*edge);
                    float3 chalk=maps[13].sample(mirror,.0813f*p.xz+.051f*p.y,level(log2(max(1.f,footprint*134.f)))).rgb;
                    float glaze=sq(chalk.r)*(.12f+.83f*mottled);
                    float3 through=glints*(.034f+.731f*glaze+1.21f*albedo+.47f*detail)*(.13f+.93f*high);
                    float streak=.34f+.57f*pattern+1.03f*caustic;
                    float fill=.13f+.48f*pattern+.46f*caustic+.32f*mottled;
                    float patch=fade(.17f,.74f,fbm(ray*.197f)+.14f*mottled);
                    float rim=.17f+1.36f*sq(patch);
                    float shoal=.13f+.74f*ridge+.38f*shaft;
                    float ribbon=gauss((p.x-9.26f+.49f*(p.z-62.f))*.38f)*gauss((p.z-61.2f)*.127f);
                    ribbon+=.78f*gauss((p.x-10.36f+.091f*(p.z-51.2f))*.79f)*gauss((p.z-51.6f)*.24f);
                    float3 sky=float3(.051f,1.103f,1.21f)*(.092f+.391f*mottled+1.27f*detail)*ribbon;
                    // 靠近水面的板岩容易留下薄層方解石，深處的裂槽則吸收長波。
                    if(h.kind==14){
                        float seam=fbm(p.xz*float2(.24f,.43f)+.34f*p.y+.13f*mottled);
                        float top=fade(-3.71f,-.37f,p.y)*fade(.31f,.83f,n);
                        float coat=top*fade(.291f,.691f,seam+.34f*glaze);
                        float3 tint=mix(float3(.68f,.684f,.703f),float3(1.26f,1.04f,.783f),coat);
                        spot*=tint;
                        through*=tint;
                        sky*=tint;
                        float3 reflected=float3(1.029f,.826f,.334f)*coat*(.083f+.517f*pattern+.61f*caustic);
                        scattered=scattered*tint+reflected*(.167f+albedo+glaze)*(.16f+.63f*slope+.53f*ridge);
                    }
                    if(tm>18.1f&&p.z<58.f&&h.kind==14){
                        float3 rays=flatLight(caustics,p,footprint);
                        float3 ground=float3(.01f,.36f,.342f);
                        float3 facet=float3(1.462f,.941f,.37f);
                        float vein=gauss((ray.x+.246f*ray.y-22.63f)*.753f);
                        float metal=fade(.39f,.789f,.17f*glaze+.641f*mottled);
                        float3 tinted=mix(ground,facet,metal*(.167f+.531f*vein));
                        surface.radiance+=tinted*rays*(.069f+.137f*vein+.98f*glaze+1.131f*detail)*(.13f+.84f*high);
                    }
                    surface.radiance+=body*(.167f+.833f*n)*(streak*(scattered+spot*shoal+sky*(.13f+.46f*caustic))+
                        rim*(through*(1.47f*fill+.29f*streak)+spot*(.37f*fringe+1.68f*slope)));
                }else{
                    surface.radiance+=flux*(.27f+2.37f*albedo)*(.21f+.78f*n);
                }
            }
            if(p.z>53.f&&p.y>-.31f&&p.x<27.f&&p.y<31.f){
                float2 penumbra=wellLight(p,footprint,shafts,1);
                float3 N=surface.normal;
                float3 R=reflect(d,N);
                float2 lambert=saturate(float2(dot(N,WEST_RIM),dot(N,EAST_RIM)));
                float glint=dot(penumbra,powr(saturate(float2(dot(R,WEST_RIM),dot(R,EAST_RIM))),float2(103.f)));
                surface.radiance+=GOLD*(surface.diffuse*dot(penumbra,lambert)*3.73f+glint*1.34f);
            }
            float coat=surface.reflection;
            if(!lake&&p.z<1.93f){
                float lip=fade(.24f,.57f,p.z)*fade(1.93f,1.28f,p.z);
                float pool=fade(.14f,.019f,p.y)*fade(.21f,-.041f,p.x);
                float cool=fade(-.561f,-.386f,p.x);
                float shadow=lip*(.37f+.63f*pool)*(.24f+.76f*cool);
                surface.radiance*=1.f-.81f*shadow;
                coat*=1.f-.89f*shadow;
            }
            total+=gain*surface.radiance*(1-.62f*coat);
            bool secondFilm=event==1&&stage<0&&coat*peak(gain)>.009f;
            if((event==0||secondFilm)&&coat>.007f&&!lake&&h.t<67.f){
                float3 axis=reflect(d,surface.normal);
                float3 wobble=rndSphere(uint(phase*337.f),337,fract(phase*107.27f));
                float3 reflection=safeUnit(axis+wobble*surface.roughness);
                if(dot(reflection,oriented(h.n,d))>.002f){
                    o=p+reflection*epsilon;
                    gain*=coat;
                    d=reflection;stage=-1;
                    spread=max(spread,surface.roughness*.069f);
                }else finished=true;
            }else finished=true;
        }else{
            device const Crystal& crystal=sc.gems[h.kind-32];
            float eta=(lake?1.333f:1.f)/index;
            if(dot(h.n,d)>.0f&&event>0){
                o=p+d*epsilon;stage=max(1,stage);
            }else{
                int face=int(round(h.tone));
                auto g=traceGem(tree,sc,crystal,p,d,h.n,face,eta,footprint,maps,shafts,fluence,phase);
                float root=fade(.48f,.04f,dot(p-crystal.base.xyz,crystal.ey.xyz)/(crystal.base.w*crystal.ey.w));
                float3 bounce=h.indirect.rgb*(.021f+.17f*root)*mix(WHITE,tintAt(crystal),.57f);
                total+=gain*(g.light+bounce*(1.f-g.R));
                if(lake&&tm<8.6f){
                    float3 flux=causticLight(caustics,p,tm,footprint);
                    float cosine=sat(dot(h.n,-incidence()));
                    if(int(crystal.ez.w)==5&&crystal.base.z>.93f){
                        // 水下的平整板晶以透射為主。只有風化和蝕刻處把聚焦的光散射回鏡頭。
                        float3 local=localVector(crystal,p-crystal.base.xyz)/crystal.base.w;
                        float2 st=float2(.147f*local.y+.017f*local.x,.43f-.317f*local.z+.137f*local.x);
                        float lod=max(0.f,log2(footprint*1341.f));
                        float3 etch=maps[21].sample(mirror,st,level(lod)).rgb;
                        float3 crack=maps[25].sample(mirror,st.yx*.917f,level(lod)).rgb;
                        float scatter=fade(.29f,.74f,.67f*luma(etch)+.82f*luma(crack));
                        float clear=fade(.58f,.32f,abs(local.z-.063f));
                        float blur=1.f+.013f*peak(flux);
                        flux*=((.021f+.51f*sq(scatter)+.23f*(1.f-clear))*cosine)/blur;
                    }
                    total+=gain*flux*(.006f+.011f*cosine);
                }
                if(stage<(quick?1:2)&&size<2&&g.R*peak(gain)>.008f){
                    next[size++]=Branch{p+epsilon*g.reflectDir,g.reflectDir,gain*g.R,2,lake};
                }else total+=gain*g.R*(fill(p)*.42f+h.indirect.rgb*.43f);
                gain*=g.T;d=g.dir;o=g.exit+epsilon*d;stage++;
                if(stage>=(quick?3:5)){
                    total+=gain*(fill(p)*.35f+capture(p,d)*.061f+tintAt(crystal)*.074f+h.indirect.rgb*.27f);finished=true;
                }
            }
        }
        if(finished||peak(gain)<.006f){
            if(!size)break;
            Branch b=next[--size];
            o=b.o;d=b.d;gain=b.T;stage=b.stage;
            lake=b.submerged;
            lengthSoFar=0;
        }
    }
    return total;
}
kernel void radiance(constant Settings& f [[buffer(0)]],instance_acceleration_structure tree [[buffer(1)]],
    device const RockVertex* verts [[buffer(2)]],device const uint* indices [[buffer(3)]],
    device const Crystal* crystals [[buffer(4)]],device const float4* light [[buffer(5)]],
    device const float4* bounce [[buffer(6)]],
    device const uint* cells [[buffer(7)]],device const Drop* drops [[buffer(8)]],
    acceleration_structure<primitive_motion> moving [[buffer(9)]],device const WaterVertex* sprayV [[buffer(10)]],
    device const uint* sprayI [[buffer(11)]],device const float4* attached [[buffer(12)]],RockMaps maps [[texture(0)]],
    texture2d<float,access::write> acc [[texture(MINERAL_COUNT+0)]],
    texture2d_array<float> ripples [[texture(MINERAL_COUNT+1)]],texture3d<float> spray [[texture(MINERAL_COUNT+2)]],
    texture2d_array<float> caustics [[texture(MINERAL_COUNT+3)]],texture2d_array<float> shafts [[texture(MINERAL_COUNT+4)]],texture2d<float> spectrum [[texture(MINERAL_COUNT+5)]],
    texture3d<float> whitewater [[texture(MINERAL_COUNT+6)]],
    texture2d_array<float> housing [[texture(MINERAL_COUNT+8)]],texture3d<float> fluence [[texture(MINERAL_COUNT+9)]],
    texture2d<float,access::read> previous [[texture(MINERAL_COUNT+7)]],uint2 id [[thread_position_in_grid]]){
    id.y+=f.run.y;
    uint k=f.run.x,n=f.pixels.w;
    uint seed=scramble(id.x*543367u+id.y*147632u);
    float2 r=float2(rnd(seed+1),rnd(seed+2));
    float2 jitter=n==1?.5f:fract(float2(.754877666f,.569840291f)*float(k)+r);
    float2 q=(float2(id)+jitter)*2.f/float2(f.pixels.xy)-1;
    q.y=-q.y;
    float shutter=(float(k)+(n>1?rnd(seed+4):.5f))/float(n);
    float4 eye=mix(f.a.eye,f.b.eye,shutter),u=mix(f.a.u,f.b.u,shutter);
    float4 v=mix(f.a.v,f.b.v,shutter),z=mix(f.a.forward,f.b.forward,shutter);
    float4 lens=mix(f.a.lens,f.b.lens,shutter);
    float radius=n>1?sqrt(fract(float(k)*.41421356f+rnd(seed+75)))*lens.x:0;
    float a=TAU*fract(float(k)*.618034f+rnd(seed+834));
    float3 offset=radius*(u.xyz*.76f*cos(a)+v.xyz*sin(a));
    float3 raydir=safeUnit(z.xyz+u.xyz*u.w*q.x+v.xyz*v.w*q.y-offset*focusPower(z.w,lens.z,q.x));
    Scene sc={verts,indices,crystals,light,bounce};
    // 防水罩有實際半徑，水面由下而上掃過入瞳，避免整個畫面在同一幀切換介質。
    float3 start=eye.xyz+offset;
    float line=0;
    if(abs(eye.y)<.29f&&eye.z<4.f){
        float shell=mix(.047f,.182f,fade(1.6f,2.62f,eye.z));
        float port=shell*gauss(eye.y/shell);
        float2 pane=raydir.xz*port;
        // 球罩的曲率中心與入瞳重合。空氣中的視線只沿原射線前進，
        // 讓岸上的岩緣與晶柱保持固定，只有接觸鏡片的水線會折彎光線。
        start+=raydir*port;
        float h=start.y-wave(start.xz,eye.w,ripples);
        line=gauss(h/(shell*.027f))*fade(.0003f,.002f,port);
        raydir=safeUnit(raydir+Y*(line*(.045f+.012f*sin(143*pane.x))));
    }
    float through=1.f;
    float3 reflected=0;
    if(nearCurtain(eye.y,eye.z)){
        // 圓頂與入瞳同心。光線依真實孔徑位置和快門時間與水膜的內外界面求交，
        // 再從交點追蹤到水幕後方。乾燥的部分不改變方向。
        float b=dot(offset,raydir);
        float dist=sqrt(max(0.f,b*b+sq(portRadius())-dot(offset,offset)))-b;
        start+=raydir*dist*fade(26.f,29.f,eye.z)*fade(44.f,42.f,eye.z);
        if(f.run.z){
            float3 shell=safeUnit(offset+dist*raydir);
            float2 arc=float2(atan2(dot(shell,u.xyz),dot(shell,z.xyz)),asin(clamp(dot(shell,v.xyz),-1.f,1.f)));
            float2 address=.5f+arc*(float(portDensity)/float2(portWidth,portHeight));
            float4 drop=mix(housing.sample(linearEdge,address,0,level(0)),
                            housing.sample(linearEdge,address,1,level(0)),shutter);
            if(drop.w>.0001f){
                float3 east=safeUnit(cross(v.xyz,shell)),north=cross(shell,east);
                float3 outer=safeUnit(shell-(east*drop.x+north*drop.y)*drop.w);
                float3 liquid=refract(raydir,-shell,1.f/1.333f);
                float3 outD=refract(liquid,-outer,1.333f);
                start+=liquid*(drop.z/max(.3f,dot(liquid,shell)));
                if(sq3(outD)>.01f)raydir=safeUnit(outD);
                float grazing=fren(sat(dot(liquid,outer)),1.333f);
                through=1.f-drop.w*(.019f+.981f*grazing);
                float3 vault=reflect(liquid,outer);
                float streak=powr(sat(dot(vault,safeUnit(float3(-.34f,.71f,-.67f)))),111.f);
                reflected=(1.f-through)*(mix(.057f*ICE,.24f*GOLD,fade(.42f,.91f,outer.y))+GOLD*3.16f*streak);
            }
        }
    }
    float3 rgb=path(tree,sc,maps,ripples,spray,whitewater,SprayGrid{cells,drops,sprayV,sprayI,shutter},moving,caustics,shafts,spectrum,fluence,start,raydir,eye.w,1.7f*u.w/float(f.pixels.x),1.544f,fract(rnd(seed+835)+float(k)*.618033989f),f.values.z<64,attached,int(f.values.w));
    rgb=rgb*through+reflected;
    rgb=mix(rgb,rgb*.62f+.019f*ICE,line);
    if(!all(isfinite(rgb)))rgb=0;
    float3 old=k>0?previous.read(id).rgb:float3(0);
    acc.write(float4(old+clamp(rgb,0.f,68.f),1),id);
}
