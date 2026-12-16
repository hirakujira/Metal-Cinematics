#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#include "scene.hpp"
#include "dials.hpp"
#include <string>
#include <chrono>
#include <stdexcept>
#include <filesystem>
#include <fstream>

using Clock=std::chrono::steady_clock;
using Tex=id<MTLTexture>;
using Cmd=id<MTLCommandBuffer>;
using RP=id<MTLRenderPipelineState>;
using CP=id<MTLComputePipelineState>;
using Buf=id<MTLBuffer>;
constexpr MTLPixelFormat HDR=MTLPixelFormatRGBA16Float;
constexpr MTLPixelFormat Z=MTLPixelFormatDepth32Float;
static void check(bool pass,const char *name,NSError* e=nil){
    if(!pass)throw std::runtime_error(std::string(name)+(e?e.localizedDescription.UTF8String:""));
}
static float halton(int n,int base){
    float f=1,x=0;
    while(n){f/=base;x+=f*(n%base);n/=base;}
    return x;
}
struct Renderer {
    id<MTLDevice> dev;
    id<MTLCommandQueue> queue;
    id<MTLLibrary> lib;
    id<MTLDepthStencilState> ds;
    RP shadow,sky,surface;
    CP atmosphere,finish,resolve,diffraction,measure;
    Buf verts,indices,result,light;
    Tex image[17],depth,mainColor,reflectionZ,mirrorZ,windshield,windshieldZ,dust,acc,avg,out,streak,lakeZ,meter;
    int width,height;
    std::vector<Batch> batches;
    Tex texture(int w,int h,MTLPixelFormat format,bool mips=false,bool upload=false){
        auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:mips];
        desc.storageMode=upload?MTLStorageModeShared:MTLStorageModePrivate;
        desc.usage=MTLTextureUsageShaderRead;
        if(!upload){
            desc.usage|=MTLTextureUsageRenderTarget;
            if(format!=Z)desc.usage|=MTLTextureUsageShaderWrite;
        }
        auto t=[dev newTextureWithDescriptor:desc];check(t!=nil,"Texture allocation");
        return t;
    }
    Tex load(NSString *path,Cmd cmd){
        auto source=CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path],nullptr);
        check(source!=nullptr,path.UTF8String);
        CGImageRef pic=CGImageSourceCreateImageAtIndex(source,0,nullptr);
        check(pic!=nullptr,"PNG decode");
        size_t w=CGImageGetWidth(pic),h=CGImageGetHeight(pic);
        std::vector<unsigned char> buf(w*h*4);
        auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        auto ctx=CGBitmapContextCreate(buf.data(),w,h,8,w*4,space,kCGImageAlphaPremultipliedLast);
        CGContextDrawImage(ctx,CGRectMake(0,0,w,h),pic);
        CGContextRelease(ctx);CGColorSpaceRelease(space);
        CGImageRelease(pic);CFRelease(source);
        auto t=texture(w,h,MTLPixelFormatRGBA8Unorm,true,true);
        [t replaceRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0 withBytes:buf.data() bytesPerRow:4*w];
        mip(cmd,t);
        return t;
    }
    void mip(Cmd c,Tex t){
        auto blit=[c blitCommandEncoder];[blit generateMipmapsForTexture:t];[blit endEncoding];
    }
    RP pipeline(NSString *vs,NSString *fs,bool depthOnly=false){
        MTLRenderPipelineDescriptor* desc=[MTLRenderPipelineDescriptor new];
        desc.vertexFunction=[lib newFunctionWithName:vs];desc.fragmentFunction=[lib newFunctionWithName:fs];
        if(!depthOnly)desc.colorAttachments[0].pixelFormat=HDR;
        desc.depthAttachmentPixelFormat=Z;
        NSError* e=nil;RP p=[dev newRenderPipelineStateWithDescriptor:desc error:&e];
        check(p!=nil,fs.UTF8String,e);return p;
    }
    CP kernel(NSString *s){
        NSError* e=nil;
        auto p=[dev newComputePipelineStateWithFunction:[lib newFunctionWithName:s] error:&e];
        check(p!=nil,s.UTF8String,e);return p;
    }
    double run(Cmd c){
        [c commit];[c waitUntilCompleted];
        check(c.status==MTLCommandBufferStatusCompleted,"GPU ",c.error);
        return c.GPUEndTime-c.GPUStartTime;
    }
    void bounce(const Mesh& mesh,int rays){
        auto start=Clock::now();
        auto geo=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
        geo.vertexBuffer=verts;geo.vertexStride=sizeof(Vertex);
        geo.vertexFormat=MTLAttributeFormatFloat3;
        geo.indexBuffer=indices;geo.indexType=MTLIndexTypeUInt32;
        auto moving=std::find_if(batches.begin(),batches.end(),[](const Batch& b){return b.type==4||b.type==2;});
        check(moving!=batches.end(),"Dynamic scene range");
        geo.triangleCount=moving->first/3;geo.opaque=YES;
        auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];
        desc.geometryDescriptors=@[geo];
        auto sizes=[dev accelerationStructureSizesWithDescriptor:desc];
        auto bvh=[dev newAccelerationStructureWithSize:sizes.accelerationStructureSize];
        auto scratch=[dev newBufferWithLength:sizes.buildScratchBufferSize options:MTLResourceStorageModePrivate];
        Cmd c=[queue commandBuffer];auto build=[c accelerationStructureCommandEncoder];
        [build buildAccelerationStructure:bvh descriptor:desc scratchBuffer:scratch scratchBufferOffset:0];
        [build endEncoding];run(c);
        CP integrate=kernel(@"indirect");
        size_t length=mesh.v.size();
        fprintf(stderr,"Ray tracing %.2f M vertices at %d rays / surface point\n",length/1e6,rays);
        light=[dev newBufferWithLength:length*8 options:MTLResourceStorageModeShared];
        for(size_t i=0,checkpoint=0;i<length;)@autoreleasepool{
            // 將光線查詢切成短批次，讓共用同一 GPU 的其他工作可以交錯執行。
            size_t count=std::min(length-i,size_t(std::clamp(262144/std::max(rays,1),64,24576)));
            Frame f=camera(0,width,height,0,0,0,0,3,0);
            f.data.y=rays;f.data.z=i;
            Cmd c=[queue commandBuffer];
            auto enc=[c computeCommandEncoder];[enc setComputePipelineState:integrate];
            [enc setBytes:&f length:sizeof(f) atIndex:0];
            [enc setBuffer:verts offset:0 atIndex:1];
            [enc setBuffer:indices offset:0 atIndex:2];
            [enc setAccelerationStructure:bvh atBufferIndex:3];
            [enc setBuffer:light offset:0 atIndex:4];
            for(int j:{0,5,6,7,12})[enc setTexture:image[j] atIndex:j];
            [enc dispatchThreads:MTLSizeMake(count*integrate.threadExecutionWidth,1,1) threadsPerThreadgroup:MTLSizeMake(integrate.threadExecutionWidth*2,1,1)];
            [enc endEncoding];run(c);i+=count;
            if(i>checkpoint+length/5){
                fprintf(stderr,"  %.0f%%, %.2fs\n",100.*i/length,std::chrono::duration<double>(Clock::now()-start).count());
                checkpoint=i;
            }
        }
        fprintf(stderr,"Sky and indirect visibility %.2fs\n",std::chrono::duration<double>(Clock::now()-start).count());
    }
    Renderer(int w,int h,int rays,const char* cache):width(w),height(h){
        dev=MTLCreateSystemDefaultDevice();
        check(dev!=nil,"Metal device unavailable");
        fprintf(stderr,"Metal / %s / %d x %d\n",dev.name.UTF8String,w,h);
        queue=[dev newCommandQueue];
        NSError* e=nil;
        NSString *source=[NSString stringWithContentsOfFile:@"src/alpenglow/light.metal" encoding:NSUTF8StringEncoding error:&e];
        check(source!=nil,"Shader file",e);
        NSString* indirect=[NSString stringWithContentsOfFile:@"src/alpenglow/bounce.metal" encoding:NSUTF8StringEncoding error:&e];
        check(indirect!=nil,"Ray shader",e);
        source=[source stringByAppendingString:indirect];
        lib=[dev newLibraryWithSource:source options:nil error:&e];
        if(e)fprintf(stderr,"%s\n",e.localizedDescription.UTF8String);
        check(lib!=nil,"Shader compilation");
        shadow=pipeline(@"shadowVS",@"shadowFS",true);
        sky=pipeline(@"skyVS",@"skyFS");
        surface=pipeline(@"worldVS",@"worldFS");
        atmosphere=kernel(@"aerial");finish=kernel(@"film");resolve=kernel(@"resolve");
        auto state=[MTLDepthStencilDescriptor new];
        state.depthWriteEnabled=YES;state.depthCompareFunction=MTLCompareFunctionGreaterEqual;
        ds=[dev newDepthStencilStateWithDescriptor:state];
        measure=kernel(@"solarMeter");meter=texture(1,1,MTLPixelFormatRGBA32Float);
        diffraction=kernel(@"scatterLine");streak=texture(1024,512,HDR,true);
        depth=texture(w,h,Z);
        mainColor=texture(w,h,HDR);
        acc=texture(w,h,MTLPixelFormatRGBA32Float);
        avg=texture(w,h,HDR,true);
        out=texture(w,h,MTLPixelFormatRGBA16Unorm);
        result=[dev newBufferWithLength:size_t(w)*h*8 options:MTLResourceStorageModeShared];
        int rw=std::max(1152,w/2),rh=rw*7/16;
        image[8]=texture(rw,rh,HDR,true);reflectionZ=texture(rw,rh,Z);
        image[9]=texture(960,384,HDR,true);mirrorZ=texture(960,384,Z);
        int glassWidth=1920,glassHeight=int(lround(double(h)*glassWidth/w));
        windshield=texture(glassWidth,glassHeight,HDR,true);windshieldZ=texture(glassWidth,glassHeight,Z);
        dust=texture(6144,3072,MTLPixelFormatRGBA8Unorm,true);
        int lakeWidth=3072,lakeHeight=int(lround(double(h)*lakeWidth/w));
        image[14]=texture(lakeWidth,lakeHeight,HDR,true);lakeZ=texture(lakeWidth,lakeHeight,Z);
        image[0]=texture(16384,8192,Z);
        Cmd c=[queue commandBuffer];
        int j=1;
        for(NSString* name in @[@"range",@"bark",@"asphalt",@"duff",@"pine",@"aspen",@"grass"]){
            image[j++]=load([NSString stringWithFormat:@"assets/alpenglow/%@.png", name],c);
        }
        image[10]=load(@"assets/alpenglow/west.png",c);
        image[11]=load(@"assets/alpenglow/granite.png",c);
        image[12]=load(@"assets/alpenglow/fir.png",c);
        image[15]=load(@"assets/alpenglow/east.png",c);
        image[16]=load(@"assets/alpenglow/summit.png",c);
        auto artwork=dials(768);
        image[13]=texture(2304,768,MTLPixelFormatRGBA8Unorm,true,true);
        [image[13] replaceRegion:MTLRegionMake2D(0,0,2304,768) mipmapLevel:0 withBytes:artwork.data() bytesPerRow:2304*4];
        mip(c,image[13]);
        CP glass=kernel(@"glassSurface");
        auto init=[c computeCommandEncoder];
        [init setComputePipelineState:glass];[init setTexture:dust atIndex:0];
        [init dispatchThreads:MTLSizeMake(dust.width,dust.height,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];
        [init endEncoding];mip(c,dust);
        run(c);
        Mesh mesh;
        mesh.landscape();
        verts=[dev newBufferWithBytes:mesh.v.data() length:mesh.v.size()*sizeof(Vertex) options:MTLResourceStorageModeShared];
        indices=[dev newBufferWithBytes:mesh.indices.data() length:mesh.indices.size()*4 options:MTLResourceStorageModeShared];
        check(verts&&indices,"Scene buffers");
        batches=mesh.batches;
        Cmd bake=[queue commandBuffer];
        draw(bake,camera(0,w,h,0,0,0,0,3,0),nil,image[0],3);
        fprintf(stderr,"Sun visibility pass %.3fs\n",run(bake));
        if(!cache){
            bounce(mesh,rays);
            return;
        }
        // 快取僅供同一場景續算。場景、著色器或貼圖更改後請換用新檔名。
        std::array<uint64_t,4> tag{0x414c50474c4f5701ULL,mesh.v.size(),mesh.indices.size(),uint64_t(rays)};
        auto length=mesh.v.size()*8;
        if(std::filesystem::exists(cache)){
            check(std::filesystem::file_size(cache)==sizeof(tag)+length,"Incomplete irradiance cache");
            std::ifstream in(cache,std::ios::binary);
            std::array<uint64_t,4> header{};
            in.read(reinterpret_cast<char*>(header.data()),sizeof(header));
            check(in.good()&&header==tag,"Irradiance cache mismatch");
            light=[dev newBufferWithLength:length options:MTLResourceStorageModeShared];
            check(light!=nil,"Irradiance cache buffer");
            in.read(static_cast<char*>(light.contents),length);
            check(in.good(),"Reading irradiance cache");
            fprintf(stderr,"Loaded irradiance cache / %zu vertices\n",mesh.v.size());
        }else{
            bounce(mesh,rays);
            std::string part=std::string(cache)+".part";
            std::ofstream file(part,std::ios::binary);
            file.write(reinterpret_cast<const char*>(tag.data()),sizeof(tag));
            file.write(static_cast<const char*>(light.contents),length);
            file.close();
            check(file.good()&&rename(part.c_str(),cache)==0,"Writing irradiance cache");
        }
    }
    void draw(Cmd cmd,const Frame& f,Tex color,Tex z,int pass){
        MTLRenderPassDescriptor* desc=[MTLRenderPassDescriptor renderPassDescriptor];
        desc.depthAttachment.texture=z;
        desc.depthAttachment.loadAction=MTLLoadActionClear;
        desc.depthAttachment.clearDepth=0;
        desc.depthAttachment.storeAction=pass==3?MTLStoreActionStore:MTLStoreActionDontCare;
        if(color){
            auto a=desc.colorAttachments[0];
            a.clearColor=MTLClearColorMake(0,0,0,0);
            a.texture=color;a.loadAction=(pass==4||pass==5)?MTLLoadActionClear:MTLLoadActionDontCare;a.storeAction=MTLStoreActionStore;
        }
        auto enc=[cmd renderCommandEncoderWithDescriptor:desc];
        [enc setDepthStencilState:ds];
        [enc setVertexBuffer:verts offset:0 atIndex:0];
        if(light)[enc setVertexBuffer:light offset:0 atIndex:2];
        [enc setVertexBytes:&f length:sizeof(f) atIndex:1];
        [enc setFragmentBytes:&f length:sizeof(f) atIndex:1];
        for(int i=0;i<=16;i++){
            Tex t=image[i];
            if(pass==3&&i==0)continue;
            if(t==color)t=image[1];
            [enc setFragmentTexture:t atIndex:i];
        }
        if(pass!=3&&pass!=4&&pass!=5){
            [enc setRenderPipelineState:sky];[enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        }
        [enc setRenderPipelineState:pass==3?shadow:surface];
        uint32_t offset=0,count=0;
        auto flush=[&](){
            if(!count)return;
            [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:count indexType:MTLIndexTypeUInt32
                            indexBuffer:indices indexBufferOffset:offset*4];
            count=0;
        };
        for(auto& b:batches){
            if(pass==4&&b.type!=2)continue;
            if(pass==5&&b.type!=3&&b.type!=4)continue;
            if(pass==3&&b.type==4)continue;
            if(pass!=0&&pass!=4&&b.type==2)continue;
            if(pass!=3&&b.type!=2){
                float behind=(pass==2?f.eye.z-b.lo:b.hi-f.eye.z);
                float ahead=(pass==2?f.eye.z-b.hi:b.lo-f.eye.z);
                if(behind< -5||ahead>(pass==2?std::min(165.f,b.limit):b.limit))continue;
            }
            if(offset+count!=b.first)flush();
            if(count==0)offset=b.first;
            count+=b.n;
        }
        flush();
        [enc endEncoding];
    }
    void compute(Cmd cmd,CP p,const Frame& f,Tex a,Tex b,Tex c){
        auto enc=[cmd computeCommandEncoder];[enc setComputePipelineState:p];
        [enc setBytes:&f length:sizeof(f) atIndex:0];[enc setTexture:a atIndex:0];
        [enc setTexture:b atIndex:1];[enc setTexture:c atIndex:2];
        [enc setTexture:windshield atIndex:3];[enc setTexture:dust atIndex:4];
        if(p==finish){
            [enc setTexture:streak atIndex:5];[enc setTexture:meter atIndex:6];
        }
        if(p==measure){
            [enc dispatchThreads:MTLSizeMake(256,1,1) threadsPerThreadgroup:MTLSizeMake(256,1,1)];
        }else if(p==diffraction){
            [enc dispatchThreads:MTLSizeMake(256,b.height,1) threadsPerThreadgroup:MTLSizeMake(256,1,1)];
        }else{
            [enc dispatchThreads:MTLSizeMake(width,height,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];
        }
        [enc endEncoding];
    }
    void render(int number,int samples,const std::string& path,float aperture){
        auto start=Clock::now();
        float time=number/kFrameRate;
        Frame ref=camera(time,width,height,0,0,0,0,0,0);
        double gpu=0;
        // 高取樣時分別更新近處反射與遠方湖中倒影，快門角度為 210 度。
        int reflections=std::clamp(samples/3,1,30);
        int lakeSamples=std::clamp(samples/18,1,5);
        constexpr float shutter=210.f/360.f/kFrameRate;
        // 限制每個指令緩衝區的工作量，讓高解析度輸出期間仍能更新桌面。
        const int group=std::clamp(18100000/(width*height),1,4);
        for(int first=0;first<samples;first+=group)@autoreleasepool{
            Cmd cmd=[queue commandBuffer];
            for(int k=first;k<std::min(samples,first+group);k++){
                float r=sqrtf(halton(k+1,5)),a=halton(k+1,7)*kPi*2;
                float dt=((k+.5f)/samples-.5f)*shutter;
                if(k==0||k*lakeSamples/samples!=(k-1)*lakeSamples/samples){
                    float tLake=time+((k*lakeSamples/samples+.5f)/lakeSamples-.5f)*shutter;
                    draw(cmd,camera(tLake,image[14].width,image[14].height,0,0,0,0,5,0),image[14],lakeZ,5);
                    mip(cmd,image[14]);
                }
                if(k==0||k*reflections/samples!=(k-1)*reflections/samples){
                    float tRef=time+((k*reflections/samples+.5f)/reflections-.5f)*shutter;
                    for(int pass:{1,2,4}){
                        Tex target=pass==4?windshield:image[pass+7];
                        auto f=camera(tRef,target.width,target.height,0,0,0,0,pass,0);
                        draw(cmd,f,target,pass==1?reflectionZ:pass==2?mirrorZ:windshieldZ,pass);
                        mip(cmd,target);
                    }
                }
                Frame f=camera(time+dt,width,height,halton(k+1,2)-.5f,halton(k+1,3)-.5f,
                             .00214f*aperture*r*cosf(a),.00372f*aperture*r*sinf(a),0,k);
                f.data.y=samples;f.data.z=number;
                draw(cmd,f,mainColor,depth,0);
                compute(cmd,atmosphere,f,mainColor,acc,image[0]);
            }
            gpu+=run(cmd);
        }
        @autoreleasepool{
            Cmd cmd=[queue commandBuffer];ref.data.y=samples;ref.data.z=number;
            compute(cmd,resolve,ref,acc,avg,nil);mip(cmd,avg);
            compute(cmd,measure,ref,avg,meter,nil);
            compute(cmd,diffraction,ref,avg,streak,nil);mip(cmd,streak);
            compute(cmd,finish,ref,avg,out,image[0]);
            auto blit=[cmd blitCommandEncoder];
            [blit copyFromTexture:out sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
                       sourceSize:MTLSizeMake(width,height,1) toBuffer:result destinationOffset:0
                      destinationBytesPerRow:width*8 destinationBytesPerImage:width*height*8];
            [blit endEncoding];gpu+=run(cmd);
        }
        std::string tmp=path+".part";
        FILE* fp=fopen(tmp.c_str(),"wb");check(fp,"Output file");
        size_t bytes=size_t(width)*height*8;
        size_t written=fwrite(result.contents,1,bytes,fp);
        check(fclose(fp)==0&&written==bytes,"Writing frame");
        check(rename(tmp.c_str(),path.c_str())==0,"Finalizing frame");
        fprintf(stderr,"frame %04d (%d spp)  GPU %.3fs  wall %.3fs\n",number,samples,gpu,
                std::chrono::duration<double>(Clock::now()-start).count());
    }
};
int main(int argc,const char** argv){
    @autoreleasepool{
        try{
            if(argc<7){
                fprintf(stderr,"Usage: %s prefix width height samples startFrame endExclusive [step] [bounceRays] [aperture] [secondsPerFrame | @samplesFile] [irradianceCache]\n",argv[0]);return 2;
            }
            int w=atoi(argv[2]),h=atoi(argv[3]),spp=atoi(argv[4]);
            int start=atoi(argv[5]),end=atoi(argv[6]),step=argc>7?atoi(argv[7]):1;
            int rays=argc>8?atoi(argv[8]):8;
            float aperture=argc>9?atof(argv[9]):1.f;
            check(w>0&&w%16==0&&h>0&&w<=16384&&h<=16384&&spp>0&&step>0&&start>=0&&end>start&&
                  rays>=0&&rays<=32768&&aperture>=0&&aperture<=4,"Invalid dimensions, range or samples");
            double seconds=0;
            std::vector<int> recorded;
            int target=std::min(spp,argc>11?180:540);
            if(argc>10){
                if(argv[10][0]=='@'){
                    std::ifstream list(argv[10]+1);
                    int n=0;
                    while(list>>n){
                        check(n>0&&n<=spp,"Invalid sample count");
                        recorded.push_back(n);
                    }
                    check(int(recorded.size())>=end,"Incomplete sample list");
                }else{
                    seconds=atof(argv[10]);
                    check(seconds>0&&std::isfinite(seconds),"Invalid time budget");
                }
            }
            auto directory=std::filesystem::path(argv[1]).parent_path();
            if(!directory.empty())std::filesystem::create_directories(directory);
            auto process=[NSProcessInfo processInfo];
            id activity=[process beginActivityWithOptions:NSActivityUserInitiated reason:@"Alpenglow GPU render"];
            Renderer renderer(w,h,rays,argc>11?argv[11]:nullptr);
            std::ofstream record;
            if(seconds>0){
                record.open(std::string(argv[1])+".sampling",std::ios::app);
                check(record.good(),"Sampling log");
            }
            // 先完整取樣整段快門，再依已完成影格的耗時調整下一格的密度。
            // 以 30 為單位讓所有反射相機在每一格取得相同的時間中心。
            double rate=0,balance=0;
            int measured=0;
            for(int i=start;i<end;i+=step)@autoreleasepool{
                char ext[48];snprintf(ext,sizeof(ext),".%04d.rgba",i);
                auto path=std::string(argv[1])+ext;
                if(std::filesystem::exists(path)&&std::filesystem::file_size(path)==size_t(w)*h*8)continue;
                int samples=recorded.empty()?(seconds>0?target:spp):recorded[i];
                auto before=Clock::now();
                renderer.render(i,samples,path,aperture);
                if(seconds>0){
                    record<<i<<' '<<samples<<std::endl;
                    check(record.good(),"Sampling log write");
                    double elapsed=std::chrono::duration<double>(Clock::now()-before).count();
                    balance+=seconds-elapsed;
                    double observed=elapsed/samples;
                    rate=measured?rate*.71+observed*.29:observed;
                    ++measured;
                    if(measured%4==0){
                        double ideal=seconds+std::clamp(balance/32.,-seconds*.14,seconds*.14);
                        int fit=int(std::round(ideal/(rate*30)))*30;
                        if(std::abs(ideal-target*rate)>seconds*.034){
                            target=std::clamp(std::clamp(fit,target-90,target+60),std::min(90,spp),spp);
                        }
                    }
                }
            }
            [process endActivity:activity];
        }catch(const std::exception& e){fprintf(stderr,"Error: %s\n",e.what());return 1;}
    }
}
