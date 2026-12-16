// 以同一組餘弦權重遞迴傳光。第一遍只有可見度、天窗與晶體焦散，後續讀完整的上一遍。
// 洞壁由開口曲面和封閉石塊組成，法線朝向不一定相同，兩側都計入餘弦權重。
kernel void irradiance(constant Settings& f [[buffer(0)]],instance_acceleration_structure tree [[buffer(1)]],
    device const RockVertex* points [[buffer(2)]],device const uint* indices [[buffer(3)]],
    device const Crystal* crystals [[buffer(4)]],device const float4* visible [[buffer(5)]],
    device float4* cache [[buffer(6)]],device const float4* previous [[buffer(7)]],
    RockMaps maps [[texture(0)]],texture2d_array<float> shafts [[texture(MINERAL_COUNT)]],
    texture2d<float> spectrum [[texture(MINERAL_COUNT+1)]],texture3d<float> fluence [[texture(MINERAL_COUNT+2)]],uint tid [[thread_position_in_grid]]){
    uint lanes=f.run.z,index=tid/lanes+f.run.x,first=tid%lanes;
    RockVertex v=points[index];
    bool gem=v.p.w>=32;
    float3 p=v.p.xyz;
    float altitude=fade(.9f,11.f,p.z);
    float eps=mix(.00042f,.014f,altitude),reach=mix(.51f,9.2f,altitude);
    uint n=f.run.y;
    float start=rnd(index+652731);
    float weights=0,contact=0;
    float3 sum=0;
    Scene sc={points,indices,crystals,visible,f.run.w?previous:nullptr};
    if(gem){
        // 晶面法線已統一朝外，由外側半球接收回光，避開晶內的同一個凸殼。
        eps=min(eps,.026f*crystals[int(v.p.w)-32].base.w);
        p+=v.n.xyz*eps;
    }
    for(uint i=first;i<n;i+=lanes){
        float3 d=rndSphere(i,n,start);
        float w=dot(d,v.n.xyz);
        if(gem&&w<0.f)continue;
        w=abs(w);
        weights+=w;
        Hit h=castRay(tree,sc,p,d,eps,reach);
        if(h.kind<0||(h.kind==int(v.p.w)&&gem))continue;
        float3 q=p+d*h.t;
        float3 incident;
        if(h.kind<32){
            float cone=max(.0001f,h.t*.164f);
            auto stone=wetRock(q,h,d,0.f,cone,maps);
            incident=stone.radiance;
            if(q.z>52.f&&q.y<23.f){
                float2 rim=wellLight(q,cone,shafts,1);
                float2 cut=saturate(float2(dot(stone.normal,WEST_RIM),dot(stone.normal,EAST_RIM)));
                float3 transmitted=dispersion(spectrum,q,cone)*fade(3.f,-.29f,q.y);
                incident+=stone.diffuse*(1.78f*GOLD*dot(cut,rim)+.68f*transmitted);
            }
            // 很小的飽和鏡射不當作新的面光源，限制亮度時保留色相。
            incident*=min(1.f,1.12f/max(.001f,peak(incident)));
        }else{
            device const Crystal& g=crystals[h.kind-32];
            float3 pigment=tintAt(g);
            float3 l=regionKey(q);
            float exposure=.61f*sat(dot(l,h.n))+.39f*sat(dot(l,d));
            float back=0;
            if(q.z>38.f){
                float2 open=wellLight(q,.147f,shafts);
                back=dot(open,float2(.79f,.48f))*(.48f+.52f*beam(projection(q)));
            }
            float end=sat(dot(q-g.base.xyz,g.ey.xyz)/(g.ey.w*g.base.w));
            float3 inner=mix(pigment*sqrt(pigment),WHITE,.17f*sq(end));
            // 從受光面往內求真實光程。短路徑偏白，穿過晶體深處則逐色吸收。
            float3 ray=refract(d,oriented(h.n,d),q.y<0.f?.863f:.648f);
            float3 local=localVector(g,q-g.base.xyz)/g.base.w,normal=Y;
            float chord=exitBody(tree,sc,g,local,localVector(g,ray),normal);
            float3 glass=exp(-min(chord,3.f)*(.12f+1.67f*(1.f-pigment)));
            float spec=powr(sat(dot(l,reflect(d,h.n))),61.f);
            incident=inner*(.091f+.76f*exposure+.41f*end+.59f*back)+
                glass*(.083f+.38f*exposure+.57f*back)+GOLD*spec*(.057f+.59f*back);
            if(int(g.ez.w)==4&&g.base.w>2.f){
                // 在受光的出口內側量回光，斷口露出的晶芯也會照亮相鄰岩面。
                float3 q=local+.031f*localVector(g,ray);
                float3 lit=incidentFluence(fluence,q,1.73f);
                incident=incident*.62f+mix(inner,GOLD,.56f)*min(float3(2.71f),lit)*(.57f+.37f*glass);
            }
            incident+=h.indirect.rgb*(.13f*inner+.29f*glass);
            contact+=w*gauss(h.t/max(.003f,g.base.w*.26f));
        }
        float submerged=sat(-min(q.y,p.y)/max(.0001f,abs(q.y-p.y)));
        incident*=exp(-float3(.76f,.34f,.28f)*h.t*submerged);
        sum+=incident*(w*fade(1.f,.04f,h.t/reach));
    }
    if(lanes>1){
        sum=simd_sum(sum);contact=simd_sum(contact);weights=simd_sum(weights);
        if(first!=0)return;
    }
    cache[index]=float4(sum,contact)/max(.001f,weights);
}
