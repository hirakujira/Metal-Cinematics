kernel void combine(constant Settings& f [[buffer(0)]],
    texture2d<float,access::read> src [[texture(0)]],texture2d<float,access::write> dst [[texture(1)]],
    uint2 id [[thread_position_in_grid]]){
    float3 c=src.read(id).rgb/float(f.pixels.w);
    // 亮量在產生縮圖前抽取，遠方小於一個像素的反光也能在鏡頭裡留下光帶。
    float l=luma(c);
    float energy=fade(.66f,1.86f,l)*min(max(l-.61f,0.f),9.6f);
    dst.write(float4(c,energy),id);
}
inline float3 printColor(float3 x){
    x=max(0.f,x);
    float3 c=saturate(x*(2.47f*x+.032f)/(x*(2.44f*x+.571f)+.14f));
    return powr(c,float3(.451f));
}
inline float4 halation(texture2d<float> src,float2 uv,float2 offset,float lod){
    float4 c=src.sample(linearEdge,uv+offset,level(lod));
    c+=src.sample(linearEdge,uv-offset,level(lod));
    offset.x=-offset.x;
    c+=src.sample(linearEdge,uv+offset,level(lod));
    c+=src.sample(linearEdge,uv-offset,level(lod));
    return c*.25f;
}
inline float shadeInside(float2 uv){
    float2 d=abs(uv-.5f);
    return fade(.51f,.481f,max(d.x,d.y));
}
// 小切面反射在鏡頭前產生繞射，取實際 HDR 輝度驅動光芒，遮擋與離軸時歸零。
inline float3 facetStar(constant Settings& f,texture2d<float> src,float2 uv,float2 aspect,float lod,PolishChip chip){
    float3 p=chip.point-.5f*(f.a.eye.xyz+f.b.eye.xyz);
    float z=dot(.5f*(f.a.forward.xyz+f.b.forward.xyz),p);
    if(z<.23f)return 0;
    float k=chipGlint(safeUnit(p),chip);
    if(k<.00012f)return 0;
    float4 u=(f.a.u+f.b.u)*.5f,v=(f.a.v+f.b.v)*.5f;
    float2 spot=.5f+float2(dot(u.xyz,p)/u.w,-dot(v.xyz,p)/v.w)*(.5f/z);
    float lum=luma(src.sample(linearEdge,spot,level(max(0.f,lod+.92f))).rgb);
    float scale=shadeInside(spot)*fade(.57f,8.7f,lum)*sqrt(k);
    float2 a=(uv-spot)*aspect;
    float radius=length(a);
    float width=.00057f+.0087f*radius;
    float blades=gauss((.866025f*a.x-.5f*a.y)/width)+gauss((.866025f*a.x+.5f*a.y)/width);
    float line=gauss(a.y/(.00059f+.00127f*radius));
    float halo=.213f*exp(-radius*86.f)+.014f*exp(-radius*19.f);
    float diffraction=blades*.841f*exp(-radius*111.f)+line*.297f*exp(-radius*23.f);
    return scale*(halo*float3(1.29f,.611f,.207f)+diffraction*float3(1.36f,.754f,.312f));
}
kernel void finish(constant Settings& f [[buffer(0)]],texture2d<float> src [[texture(0)]],
    texture2d<float,access::write> dst [[texture(1)]],uint2 id [[thread_position_in_grid]]){
    float2 size=float2(f.pixels.xy);
    float2 screen=(float2(id)+.5f)/size;
    float2 aspect=float2(1.f,size.y/size.x);
    float2 q=(screen-.5f)*aspect;
    float rad=dot(q,q),lod=log2(size.x/960.f);
    float2 uv=.5f+(screen-.5f)*(.9894f+float2(.032f,.039f)*rad);
    float2 fringe=(uv-.5f)*rad*.00274f;
    float3 c=src.sample(linearEdge,uv,level(0)).rgb;
    c.r=src.sample(linearEdge,uv+fringe,level(0)).r;
    c.b=src.sample(linearEdge,uv-fringe,level(0)).b;
    float3 near=halation(src,uv,1.14f/size,.67f).rgb;
    float3 soft=halation(src,uv,.0039f/aspect,max(.09f,lod+2.07f)).rgb;
    float contrast=clamp((luma(c)-luma(near))/(.048f+luma(near)),-.37f,.47f);
    contrast+=clamp((luma(c)-luma(soft))/(.044f+luma(soft)),-.44f,.63f)*.47f;
    float gallery=fade(34.f,42.2f,f.a.eye.z);
    float hall=fade(3.4f,6.61f,f.a.eye.z)*fade(24.41f,18.93f,f.a.eye.z);
    float slit=fade(16.f,19.61f,f.a.eye.z)*fade(29.1f,25.3f,f.a.eye.z);
    c*=1.f+(.217f+.124f*gallery+.184f*hall+.121f*slit)*contrast;
    // 多尺度散射與感光層邊緣的暖色暈光都從線性輻射量計算。
    float3 bloom=0;
    for(int i=0;i<7;i++){
        float width=.00141f*exp2(float(i));
        float4 b=halation(src,uv,.61f*width/aspect,max(0.f,lod+.58f+i));
        float3 gold=mix(float3(.88f,.94f,1.f),float3(1.21f,.85f,.56f),fade(.086f,.88f,luma(b.rgb)));
        float3 glow=max(b.rgb-.113f,0.f)*.013f+.006f*b.rgb;
        bloom+=gold*glow*(1-.077f*i);
        bloom+=float3(.0027f,.0017f,.00123f)*b.a;
    }
    c+=bloom+float3(.034f,.0091f,.0023f)*max(near-.76f,0.f);
    // 柱面鏡頭將局部高亮沿水平方向展開。鍍膜的微弱二次反射向下偏移。
    float band=0,ghost=0;
    for(int i=-49;i<=49;i++){
        float t=float(i)/49.f,s=abs(t),w=t*s;
        float2 p=uv+float2(.314f*w,.00131f*w*q.y);
        float levelF=max(.04f,lod+.21f+3.32f*s);
        float a=src.sample(linearEdge,p,level(levelF)).a;
        band+=shadeInside(p)*a*(.011f+.04f*s)*exp(-2.91f*s);
        float2 shifted=p+.00286f*float2(2.4f,1.11f)/aspect;
        ghost+=src.sample(linearEdge,shifted,level(levelF+1.29f)).a*shadeInside(shifted)*.0033f;
    }
    c+=float3(.015f,.039f,.092f)*min(band,1.27f)+float3(.007f,.024f,.061f)*min(ghost,.57f);
    for(uint i=0;i<6;i++){
        float k=float(i),ratio=.32f+.23f*k;
        float2 pos=.5f-q/(aspect*ratio);
        float width=.016f+.031f*rnd(i+46);
        float4 image=halation(src,pos,.27f*width/aspect,max(1.f,lod+log2(width*673.f)));
        float3 tint=mix(float3(.19f,.62f,1.f),float3(.94f,.36f,.103f),rnd(i+17));
        c+=shadeInside(pos)*tint*min(.042f,.0056f*image.a);
    }
    // 鍍膜光暈在變焦和遮蔽時隨光源一起退去，暗處不抬高黑位。
    c+=facetStar(f,src,uv,aspect,lod,glossChips[0]);
    c+=.67f*facetStar(f,src,uv,aspect,lod,glossChips[1]);
    float exposure=1.19f*(1.047f-1.13f*rad);
    float3 balance=mix(float3(1.036f,1.f,.949f),float3(1.066f,.982f,.926f),fade(.13f,.81f,luma(c)));
    c=c*exposure*balance;
    float3 shadow=float3(.00174f,.00281f,.0039f);
    float scale=.83f+.42f*fade(.041f,.39f,luma(c));
    c*=mix(1.f,scale,gallery);
    c*=mix(1.f,.975f+.357f*fade(.067f,.384f,luma(c)),hall);
    c*=mix(1.f,.744f+.494f*fade(.051f,.306f,luma(c)),slit);
    c=printColor(max(.0f,c-.0044f-.00161f*gallery)+shadow*(1-.343f*gallery-.37f*slit));
    float y=luma(c);
    float deep=fade(.54f,.053f,y);
    float bright=fade(.54f,1.f,y);
    c=mix(float3(y),c,1.014f-.13f*bright-.072f*deep+.069f*gallery);
    c+=float3(-.011f,.002f,.006f)*deep*deep;
    c+=float3(.008f,.004f,-.006f)*bright;
    uint seed=scramble(id.x*71933u+id.y*19847u+f.pixels.z*33703u);
    float grain=(rnd(seed)+rnd(seed+1)-1.f);
    c+=grain*(.0054f+.019f*y*(1-y));
    dst.write(float4(saturate(c),1.f),id);
}
