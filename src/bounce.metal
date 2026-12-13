#include <metal_raytracing>
using namespace metal::raytracing;

// 以餘弦加權的半球取樣積分天空與一次漫反射。樹葉以命中點的 UV 判斷遮蔽。
float3 gatherRay(primitive_acceleration_structure bvh,device const Vertex* verts,device const uint* tris,
                 float3 origin,float3 dir,float rnd,constant Frame& f,depth2d<float> map,
                 texture2d<float> pine,texture2d<float> leaf,texture2d<float> grass,texture2d<float> fir){
    intersector<triangle_data> it;
    it.assume_geometry_type(geometry_type::triangle);
    it.force_opacity(forced_opacity::opaque);
    metal::raytracing::ray probe(origin,dir,.022f,54.f);
    float3 sky=mix(float3(.29,.312,.365),float3(.382,.456,.594),saturate(dir.y*1.68f));
    float skyAngle=saturate(dot(dir,f.sun.xyz));
    sky+=float3(.64,.303,.102)*pow(skyAngle,19.f);
    sky=mix(float3(.042,.048,.066),sky,smoothstep(-.114f,.061f,dir.y));
    for(int skip=0;skip<13;skip++){
        auto h=it.intersect(probe,bvh);
        if(h.type==intersection_type::none)return sky;
        uint base=h.primitive_id*3;
        Vertex a=verts[tris[base]],b=verts[tris[base+1]],c=verts[tris[base+2]];
        float2 bc=h.triangle_barycentric_coord;
        float3 w=float3(1-bc.x-bc.y,bc);
        float3 n=normalize(float3(a.n)*w.x+float3(b.n)*w.y+float3(c.n)*w.z);
        float3 rgb=float3(a.rgb)*w.x+float3(b.rgb)*w.y+float3(c.rgb)*w.z;
        float2 uv=a.uv*w.x+b.uv*w.y+c.uv*w.z;
        float lod=clamp(log2(h.distance*2.f),0.f,5.f);
        float3 albedo=float3(.12,.082,.057);
        if((a.mat>=4&&a.mat<=6)||a.mat==12){
            float4 rgba=float4(0);
            if(a.mat==12)rgba=fir.sample(lin,uv,level(lod));
            if(a.mat==4)rgba=pine.sample(lin,uv,level(lod));
            if(a.mat==5)rgba=leaf.sample(lin,uv,level(min(lod,3.f)));
            if(a.mat==6)rgba=grass.sample(lin,uv,level(lod));
            float3 tex=rgba.rgb/max(.001f,rgba.a);
            float alpha=rgba.a;
            if(a.mat==5)alpha=smoothstep(.41f,.91f,alpha)*smoothstep(.072f,.32f,max(tex.r,tex.g)-tex.b+.39f*(1-tex.g));
            if(fract(rnd+.618034f*skip)>alpha*.91f){
                probe.min_distance=h.distance+.004f;
                continue;
            }
            albedo=saturate(tex*tex*rgb);
        }else if(a.mat==0){
            albedo=abs(uv.x)<3.63f?float3(.079,.079,.082):float3(.161,.117,.076);
        }else if(a.mat==2){
            albedo=rgb*.32f;
        }else if(a.mat==3||a.mat==8||a.mat==9){
            albedo=rgb*.61f;
        }
        if(dot(n,dir)>0)n=-n;
        float3 p=origin+h.distance*dir;
        float3 q=shadowCoord(p,f);
        float vis=map.sample_compare(compare,q.xy,q.z+.000067f,level(0));
        float nl=saturate(dot(n,f.sun.xyz));
        if((a.mat>=4&&a.mat<=6)||a.mat==12)nl=.27f+.5f*nl;
        float3 reflected=albedo*(skyDiffuse(n)*.62f+solar*vis*nl);
        float haze=1-exp(-.0046f*h.distance);
        return mix(reflected,sky,haze);
    }
    return float3(.038,.042,.032);
}
kernel void indirect(uint tid [[thread_position_in_grid]],uint lane [[thread_index_in_simdgroup]],uint lanes [[threads_per_simdgroup]],constant Frame& f [[buffer(0)]],
                     device const Vertex* verts [[buffer(1)]],device const uint* tris [[buffer(2)]],
                     primitive_acceleration_structure bvh [[buffer(3)]],device half4* irradiance [[buffer(4)]],
                     depth2d<float> map [[texture(0)]],texture2d<float> pine [[texture(5)]],
                     texture2d<float> leaf [[texture(6)]],texture2d<float> grass [[texture(7)]],texture2d<float> fir [[texture(12)]]){
    uint i=tid/lanes+uint(f.data.z);
    Vertex a=verts[i];float3 p=a.p,n=a.n;
    if(a.mat>=15||f.data.y<1||abs(p.x)>51||p.z< -54||p.z>666||p.y>35){
        if(lane==0)irradiance[i]=half4(half3(skyDiffuse(n)),1.h);
        return;
    }
    float3 tangent=normalize(cross(n,abs(n.y)>.88f?float3(1,0,0):float3(0,1,0)));
    float3 bitangent=cross(n,tangent);
    int spp=int(f.data.y);
    if(a.mat==4||a.mat==5||a.mat==6||a.mat==10||a.mat==12||a.mat==13)spp=max(spp/4,4);
    if(abs(p.x)>30||p.z>545)spp=max(spp/3,4);
    float3 subtotal=0;
    float scramble=hash(p.xz+p.yx*.71f);
    for(int k=lane;k<spp;k+=lanes){
        float phi=6.2831853f*fract(k*.61803399f+scramble);
        float r2=(k+.5f)/spp;
        float3 dir=n*sqrt(1-r2)+sqrt(r2)*(tangent*cos(phi)+bitangent*sin(phi));
        subtotal+=gatherRay(bvh,verts,tris,p+n*.017f,dir,fract(scramble+.414214f*k),f,map,pine,leaf,grass,fir);
    }
    float3 integral=simd_sum(subtotal)/spp;
    if(lane==0)irradiance[i]=half4(half3(integral),1.h);
}
