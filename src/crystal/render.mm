#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "hydrology.hpp"
#include <fstream>
#include <filesystem>
#include <chrono>
#include <charconv>
#include <future>
#include <memory>
#include <unistd.h>
namespace fs=std::filesystem;
namespace grotto {
#include "fracture.hpp"
#include "fluence.hpp"
using Clock=std::chrono::steady_clock;
using Tex=id<MTLTexture>;
using Buf=id<MTLBuffer>;
using Cmd=id<MTLCommandBuffer>;
using Program=id<MTLComputePipelineState>;
using Pass=id<MTLComputeCommandEncoder>;
constexpr MTLPixelFormat hdr=MTLPixelFormatRGBA16Float;
static void check(bool test,const std::string& msg,NSError* e=nil){
    if(!test)throw std::runtime_error(msg+(e?e.localizedDescription.UTF8String:""));
}
static double elapsed(Clock::time_point a){return std::chrono::duration<double>(Clock::now()-a).count();}
struct Interrupted : std::runtime_error {using std::runtime_error::runtime_error;};
struct GPU {
    id<MTLDevice> dev;
    id<MTLCommandQueue> queue;
    id<MTLLibrary> lib;
    id<MTLAccelerationStructure> hierarchy,breaking;
    NSMutableArray<id<MTLAccelerationStructure>> *trees;
    WaterMesh sheets;
    PortFilm port;
    Buf sprayV,sprayI;
    Program trace,bake,transfer,combine,film,focus,develop,project,emitPrism,developPrism,resolveFluence;
    Tex rock[std::size(minerals)],acc[2],avg,out,ripples,spray,whitewater,housing,caustics,shafts,spectrum,fluence;
    std::unique_ptr<Hydrology> water;
    Buf v,ix,gem,sky,diffuse,bubbles,cells,drops,flux,readback[2];
    static constexpr int levels=6,nearLevels=4,atlas=1024;
    int w,h,bakeCount,tileLimit=327680;
    size_t nVerts,nBubbles;
    std::future<void> writing[2];
    Program kernel(NSString* name){
        auto f=[lib newFunctionWithName:name];
        check(f!=nil,"Missing Metal entry "+std::string(name.UTF8String));
        NSError* err=nil;
        Program p=[dev newComputePipelineStateWithFunction:f error:&err];
        check(p!=nil,"Compute pipeline ",err);return p;
    }
    void execute(Cmd cmd){
        [cmd commit];[cmd waitUntilCompleted];
        if(cmd.status==MTLCommandBufferStatusError&&
           [cmd.error.localizedDescription containsString:@"kIOGPUCommandBufferCallbackErrorImpactingInteractivity"])
            throw Interrupted(cmd.error.localizedDescription.UTF8String);
        check(cmd.status==MTLCommandBufferStatusCompleted,"GPU submission ",cmd.error);
    }
    Tex texture(int x,int y,MTLPixelFormat format,bool mips=false,bool cpu=false){
        auto d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:x height:y mipmapped:mips];
        d.storageMode=cpu?MTLStorageModeShared:MTLStorageModePrivate;
        d.usage=MTLTextureUsageShaderRead;
        if(!cpu)d.usage|=MTLTextureUsageShaderWrite;
        auto t=[dev newTextureWithDescriptor:d];check(t!=nil,"Texture allocation");return t;
    }
    void mip(Cmd cmd,Tex image){
        auto b=[cmd blitCommandEncoder];[b generateMipmapsForTexture:image];[b endEncoding];
    }
    void materials(World& world){
        Cmd cmd=[queue commandBuffer];
        for(unsigned j=0;j<std::size(minerals);j++){
            std::vector<uint8_t> bytes;int width,height;
            bool gray=j==3||j==6||j==9||j==11||j==12||j==18||j==19||j==23||j==26;
            readRockMap(minerals[j],gray,width,height,bytes);
            rock[j]=texture(width,height,gray?MTLPixelFormatR8Unorm:MTLPixelFormatRGBA8Unorm,true,true);
            [rock[j] replaceRegion:MTLRegionMake2D(0,0,width,height) mipmapLevel:0 withBytes:bytes.data() bytesPerRow:width*(gray?1:4)];
            mip(cmd,rock[j]);
            if(j==3){world.mapW=width;world.mapH=height;world.displacement=std::move(bytes);}
            if(j==9){world.reliefW=width;world.reliefH=height;world.relief=std::move(bytes);}
        }
        execute(cmd);
    }
    void pools(const World& world){
        water=std::make_unique<Hydrology>(world);
        auto d=[MTLTextureDescriptor new];
        d.textureType=MTLTextureType2DArray;d.pixelFormat=MTLPixelFormatRGBA32Float;
        d.width=gridSize;d.height=gridSize;d.arrayLength=4;
        d.storageMode=MTLStorageModeShared;d.usage=MTLTextureUsageShaderRead;
        ripples=[dev newTextureWithDescriptor:d];
        d.textureType=MTLTextureType3D;d.pixelFormat=MTLPixelFormatRG32Float;
        d.width=foamX;d.height=foamY;d.depth=foamZ;d.arrayLength=1;
        spray=[dev newTextureWithDescriptor:d];
        d.width=airX;d.height=airY;d.depth=airZ;d.pixelFormat=MTLPixelFormatR8Unorm;
        whitewater=[dev newTextureWithDescriptor:d];
        cells=upload(water->cells);
        drops=[dev newBufferWithLength:sizeof(Drop)*65536 options:MTLResourceStorageModeShared];
        port.prepare();
        d.textureType=MTLTextureType2DArray;d.pixelFormat=MTLPixelFormatRGBA32Float;
        d.width=portWidth;d.height=portHeight;d.depth=1;d.arrayLength=2;
        housing=[dev newTextureWithDescriptor:d];
        d.pixelFormat=MTLPixelFormatR16Float;
        d.width=atlas;d.height=atlas;d.depth=1;d.arrayLength=levels+nearLevels;
        d.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;d.storageMode=MTLStorageModePrivate;
        caustics=[dev newTextureWithDescriptor:d];
        flux=[dev newBufferWithLength:(levels+nearLevels)*atlas*atlas*sizeof(uint32_t) options:MTLResourceStorageModePrivate];
        check(housing&&spray&&whitewater&&ripples&&cells&&drops&&caustics&&flux,"Water textures");
    }
    void advance(int frame){
        unsigned changed=water->advance(frame);
        for(int i=0;i<3;i++)if(changed&(1u<<i)){
            [ripples replaceRegion:MTLRegionMake2D(0,0,gridSize,gridSize) mipmapLevel:0 slice:i
                         withBytes:water->zone[i].image.data() bytesPerRow:gridSize*sizeof(F)
                     bytesPerImage:gridSize*gridSize*sizeof(F)];
        }
        if(changed&2u){
            [ripples replaceRegion:MTLRegionMake2D(0,0,gridSize,gridSize) mipmapLevel:0 slice:3
                         withBytes:water->zone[1].drift.data() bytesPerRow:gridSize*sizeof(F)
                     bytesPerImage:gridSize*gridSize*sizeof(F)];
            memcpy(cells.contents,water->cells.data(),cells.length);
            size_t bytes=water->drops.size()*sizeof(Drop);
            if(bytes>drops.length){
                drops=[dev newBufferWithLength:bytes*2 options:MTLResourceStorageModeShared];
                check(drops!=nil,"Water particles");
            }
            if(bytes)memcpy(drops.contents,water->drops.data(),bytes);
            [spray replaceRegion:MTLRegionMake3D(0,0,0,foamX,foamY,foamZ) mipmapLevel:0 slice:0
                                 withBytes:water->spray.data() bytesPerRow:foamX*sizeof(T) bytesPerImage:foamX*foamY*sizeof(T)];
        }
    }
    template<class X> Buf upload(const std::vector<X>& data){
        auto result=[dev newBufferWithBytes:data.data() length:data.size()*sizeof(X) options:MTLResourceStorageModeShared];
        check(result!=nil,"Mesh buffer allocation");return result;
    }
    // 岩體的加速結構全片共用。接觸水面的薄片另建小型動態結構，取快門首尾
    // 的位置作為 Metal 運動關鍵幀，讓每個樣本都在各自的曝光時刻求交點。
    void foamMesh(float time,float shutter){
        bool active=time>5.02f&&time<20.98f;
        if(!active&&breaking&&sheets.indices.size()==3)return;
        if(active)sheets.form(water->zone[1],water->impacts,time,shutter);
        else sheets.form(water->zone[1],{},time,shutter);
        if(!sheets.air.empty()){
            [whitewater replaceRegion:MTLRegionMake3D(0,0,0,airX,airY,airZ) mipmapLevel:0 slice:0
                        withBytes:sheets.air.data() bytesPerRow:airX bytesPerImage:airX*airY];
        }
        sprayV=upload(sheets.points);sprayI=upload(sheets.indices);
        auto a=[MTLMotionKeyframeData new],b=[MTLMotionKeyframeData new];
        a.buffer=sprayV;b.buffer=sprayV;
        a.offset=offsetof(WaterVertex,a);b.offset=offsetof(WaterVertex,b);
        auto g=[MTLAccelerationStructureMotionTriangleGeometryDescriptor descriptor];
        g.vertexBuffers=@[a,b];g.vertexStride=sizeof(WaterVertex);g.vertexFormat=MTLAttributeFormatFloat3;
        g.indexBuffer=sprayI;g.indexType=MTLIndexTypeUInt32;g.triangleCount=sheets.indices.size()/3;g.opaque=YES;
        auto d=[MTLPrimitiveAccelerationStructureDescriptor descriptor];d.geometryDescriptors=@[g];
        d.motionKeyframeCount=2;d.motionStartTime=0.f;d.motionEndTime=1.f;
        d.usage=MTLAccelerationStructureUsagePreferFastBuild;
        auto sizes=[dev accelerationStructureSizesWithDescriptor:d];
        breaking=[dev newAccelerationStructureWithSize:sizes.accelerationStructureSize];
        auto tmp=[dev newBufferWithLength:sizes.buildScratchBufferSize options:MTLResourceStorageModePrivate];
        check(tmp&&breaking,"Building splash BVH");
        auto cmd=[queue commandBuffer];auto enc=[cmd accelerationStructureCommandEncoder];
        [enc buildAccelerationStructure:breaking descriptor:d scratchBuffer:tmp scratchBufferOffset:0];
        [enc endEncoding];
        try{execute(cmd);}
        catch(const Interrupted&){breaking=nil;throw;}
    }
    id<MTLAccelerationStructure> buildTree(MTLAccelerationStructureDescriptor *descriptor){
        auto sizes=[dev accelerationStructureSizesWithDescriptor:descriptor];
        auto result=[dev newAccelerationStructureWithSize:sizes.accelerationStructureSize];
        auto tmp=[dev newBufferWithLength:sizes.buildScratchBufferSize options:MTLResourceStorageModePrivate];
        check(tmp&&result,"Building BVH");
        auto cmd=[queue commandBuffer];auto enc=[cmd accelerationStructureCommandEncoder];
        [enc buildAccelerationStructure:result descriptor:descriptor scratchBuffer:tmp scratchBufferOffset:0];
        [enc endEncoding];
        execute(cmd);
        return result;
    }
    void prepare(const World& world){
        v=upload(world.vertices);gem=upload(world.gems);nVerts=world.vertices.size();
        bubbles=upload(world.bubbles);nBubbles=world.bubbles.size();
        sky=[dev newBufferWithLength:nVerts*sizeof(F) options:MTLResourceStorageModeShared];
        diffuse=[dev newBufferWithLength:nVerts*sizeof(F) options:MTLResourceStorageModePrivate];
        check(sky&&diffuse,"Light cache allocation");
        // 把微距礦皮、近岸與大廳的三角形分開建樹。場景從亞毫米碎屑延伸到
        // 百米外的洞壁，若共用單一包圍盒，小三角形容易集中在同一搜尋區域。
        // 主晶與側晶分樹。晶內光路用遮罩選回同一個三角網格。
        constexpr unsigned groups=5;
        constexpr unsigned masks[groups]={1,1,1,2,4};
        std::array<size_t,groups> counts{},base{};
        std::vector<uint8_t> batch(world.indices.size()/3);
        for(size_t i=0;i<batch.size();i++){
            float distance=0;
            for(unsigned j=0;j<3;j++){
                V p=pos(world.vertices[world.indices[3*i+j]].p);
                distance=std::max(distance,simd::length_squared(p));
            }
            batch[i]=distance<.36f*.36f?0:distance<4.f*4.f?1:2;
            int id=int(world.vertices[world.indices[3*i]].p.w)-kGem;
            if(id>=0){
                auto& g=world.gems[id];
                auto mask=fractureMask(int(g.ez.w),g.base.w,g.base.z);
                if(mask>1)batch[i]=mask==2?3:4;
            }
            counts[batch[i]]++;
        }
        for(size_t i=1;i<counts.size();i++)base[i]=base[i-1]+counts[i-1];
        auto cursor=base;
        std::vector<uint32_t> order(world.indices.size());
        for(size_t i=0;i<batch.size();i++)
            std::copy_n(world.indices.data()+3*i,3,order.data()+3*cursor[batch[i]]++);
        ix=upload(order);
        std::vector<MTLAccelerationStructureUserIDInstanceDescriptor> instances;
        trees=[NSMutableArray array];
        for(size_t i=0;i<counts.size();i++)@autoreleasepool{
            if(!counts[i])continue;
            auto g=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
            g.vertexBuffer=v;g.vertexStride=sizeof(RockVertex);g.vertexFormat=MTLAttributeFormatFloat3;
            g.indexBuffer=ix;g.indexType=MTLIndexTypeUInt32;g.triangleCount=counts[i];g.opaque=YES;
            g.indexBufferOffset=base[i]*3*sizeof(uint32_t);
            auto d=[MTLPrimitiveAccelerationStructureDescriptor descriptor];d.geometryDescriptors=@[g];
            MTLAccelerationStructureUserIDInstanceDescriptor desc{};
            desc.transformationMatrix=MTLPackedFloat4x3({1,0,0},{0,1,0},{0,0,1},{0,0,0});
            desc.options=MTLAccelerationStructureInstanceOptionOpaque;
            desc.mask=masks[i];desc.accelerationStructureIndex=uint32_t(instances.size());
            desc.userID=uint32_t(base[i]);
            instances.push_back(desc);
            [trees addObject:buildTree(d)];
        }
        auto root=[MTLInstanceAccelerationStructureDescriptor descriptor];
        root.instanceDescriptorType=MTLAccelerationStructureInstanceDescriptorTypeUserID;
        root.instanceDescriptorBuffer=upload(instances);
        root.instanceDescriptorStride=sizeof(MTLAccelerationStructureUserIDInstanceDescriptor);
        root.instanceCount=instances.size();
        root.instancedAccelerationStructures=trees;
        hierarchy=buildTree(root);
    }
    void bindTree(Pass pass,unsigned slot=1){
        [pass setAccelerationStructure:hierarchy atBufferIndex:slot];
        for(id<MTLAccelerationStructure> child in trees)[pass useResource:child usage:MTLResourceUsageRead];
    }
    void bind(Pass pass,Program p,const Settings& f){
        [pass setComputePipelineState:p];
        [pass setBytes:&f length:sizeof(f) atIndex:0];
        bindTree(pass);
        [pass setBuffer:v offset:0 atIndex:2];[pass setBuffer:ix offset:0 atIndex:3];
        [pass setBuffer:gem offset:0 atIndex:4];[pass setBuffer:sky offset:0 atIndex:5];
        [pass setBuffer:diffuse offset:0 atIndex:6];
        for(unsigned j=0;j<std::size(minerals);j++)[pass setTexture:rock[j] atIndex:j];
    }
    void skylight(const World& world,Program program,int rays,Buf previous=nil,unsigned order=0){
        auto since=Clock::now();
        unsigned losses=0,quarter=1,clean=0;
        // 同一頂點的光線由一組 SIMD 執行緒共同計算。保留每個方向的索引，
        // 只在分塊遭到系統中斷時縮小該塊，避免正常批次長期落在低使用率。
        size_t lanes=rays>=16?program.threadExecutionWidth:1;
        size_t batch=std::clamp(393216/rays,128,32768);
        const size_t nominal=batch;
        const char* name=program==bake?"天光":order==0?"間接光 1/3":order==1?"間接光 2/3":"間接光 3/3";
        for(size_t i=0;i<nVerts;)@autoreleasepool{
            auto cmd=[queue commandBuffer];auto e=[cmd computeCommandEncoder];
            size_t n=std::min(batch,nVerts-i);
            // 微距礦皮在幾公分內有數千個頂點。射線要穿過許多重疊的
            // 包圍盒，先以空間跨度辨識密集區，切小派送並維持每點取樣數。
            size_t limit=std::max(256,65536/rays);
            if(n>limit){
                V lo=pos(world.vertices[i].p),hi=lo;
                for(size_t k=16;k<limit;k+=16){
                    V p=pos(world.vertices[i+k].p);
                    lo=simd::min(lo,p);hi=simd::max(hi,p);
                }
                if(simd::length_squared(hi-lo)<.17f*.17f)n=limit;
            }
            Settings f{};f.run={uint32_t(i),uint32_t(rays),uint32_t(lanes),order};
            bind(e,program,f);
            if(previous){
                [e setBuffer:previous offset:0 atIndex:7];
                [e setTexture:shafts atIndex:std::size(minerals)];
                [e setTexture:spectrum atIndex:std::size(minerals)+1];
                [e setTexture:fluence atIndex:std::size(minerals)+2];
            }
            [e dispatchThreads:MTLSizeMake(n*lanes,1,1) threadsPerThreadgroup:MTLSizeMake(64,1,1)];
            [e endEncoding];
            try{execute(cmd);}
            catch(const Interrupted& e){
                // 光照分塊只寫自己的頂點，重新送出當前分塊不會重複累加能量。
                // 共用 GPU 忙碌時可能連續中斷幾秒。保留先前分塊的光照，
                // 避免一次前景尖峰就必須從第一個頂點重做。
                if(++losses>5)throw;
                batch=std::max(size_t(128),batch/2);clean=0;
                fprintf(stderr,"Metal paused at vertex %zu (%s), retry %u/5\n",i,e.what(),losses);
                [NSThread sleepForTimeInterval:.25*double(1u<<losses)];
                continue;
            }
            i+=n;losses=0;
            if(batch<nominal&&++clean>=384){batch=std::min(nominal,batch*2);clean=0;}
            if(i*4>=nVerts*quarter&&quarter<4){
                if(elapsed(since)>8.)fprintf(stderr,"%s  %u%%\n",name,25*quarter);
                quarter++;
            }
        }
        fprintf(stderr,"%s  100%%  %.1f 秒\n",name,elapsed(since));
    }
    void castShadows(){
        constexpr int size=1536;
        auto d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:hdr width:size height:size mipmapped:YES];
        d.textureType=MTLTextureType2DArray;
        d.arrayLength=2;
        d.storageMode=MTLStorageModePrivate;
        d.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
        shafts=[dev newTextureWithDescriptor:d];
        check(shafts!=nil,"Skylight depth maps");
        for(int i=0;i<size;i+=192)@autoreleasepool{
            auto cmd=[queue commandBuffer];auto e=[cmd computeCommandEncoder];
            [e setComputePipelineState:project];
            [e setBytes:&i length:sizeof(i) atIndex:0];
            bindTree(e);
            [e setTexture:shafts atIndex:0];
            [e dispatchThreads:MTLSizeMake(size,192,d.arrayLength) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
            [e endEncoding];
            if(i+192==size)mip(cmd,shafts);
            execute(cmd);
        }
    }
    void projectCrystal(const World& world){
        auto it=std::find_if(world.gems.begin(),world.gems.end(),[](auto& g){return int(g.ez.w)==Heart&&g.base.w>2.f;});
        check(it!=world.gems.end(),"No central crystal");
        int hero=kGem+int(it-world.gems.begin());
        constexpr unsigned width=1024;
        unsigned size=bakeCount<64?1536:3072;
        spectrum=texture(width,width,hdr,true);
        auto d=[MTLTextureDescriptor new];
        d.textureType=MTLTextureType3D;d.pixelFormat=hdr;
        d.width=volumeWidth;d.height=volumeHeight;d.depth=volumeWidth;d.mipmapLevelCount=7;
        d.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
        d.storageMode=MTLStorageModePrivate;
        fluence=[dev newTextureWithDescriptor:d];
        Buf paths=[dev newBufferWithLength:size_t(volumeCount)*3*sizeof(uint32_t) options:MTLResourceStorageModePrivate];
        check(paths&&fluence,"Crystal fluence volume");
        auto cmd=[queue commandBuffer];
        auto b=[cmd blitCommandEncoder];
        [b fillBuffer:flux range:NSMakeRange(0,flux.length) value:0];
        [b fillBuffer:paths range:NSMakeRange(0,paths.length) value:0];
        [b endEncoding];execute(cmd);
        simd::uint4 data={width,size,0,0};
        for(unsigned source=0;source<2;source++){
            for(unsigned row=0;row<size;row+=128)@autoreleasepool{
                data.z=row;data.w=source;
                auto c=[queue commandBuffer];auto e=[c computeCommandEncoder];
                [e setComputePipelineState:emitPrism];
                [e setBytes:&data length:sizeof(data) atIndex:0];
                [e setBuffer:gem offset:sizeof(Crystal)*(it-world.gems.begin()) atIndex:1];
                [e setBuffer:flux offset:0 atIndex:2];
                bindTree(e,3);
                [e setBuffer:v offset:0 atIndex:4];[e setBuffer:ix offset:0 atIndex:5];
                [e setBytes:&hero length:sizeof(hero) atIndex:6];
                [e setBuffer:paths offset:0 atIndex:7];
                [e dispatchThreads:MTLSizeMake(size,128,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
                [e endEncoding];execute(c);
            }
        }
        cmd=[queue commandBuffer];auto e=[cmd computeCommandEncoder];
        [e setComputePipelineState:developPrism];
        [e setBytes:&data length:sizeof(data) atIndex:0];
        [e setBuffer:flux offset:0 atIndex:2];[e setTexture:spectrum atIndex:0];
        [e dispatchThreads:MTLSizeMake(width,width,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
        [e endEncoding];mip(cmd,spectrum);
        e=[cmd computeCommandEncoder];
        [e setComputePipelineState:resolveFluence];
        [e setBytes:&data length:sizeof(data) atIndex:0];
        [e setBuffer:paths offset:0 atIndex:1];
        [e setTexture:fluence atIndex:0];
        [e dispatchThreads:MTLSizeMake(volumeWidth,volumeHeight,volumeWidth)
          threadsPerThreadgroup:MTLSizeMake(8,4,4)];
        [e endEncoding];mip(cmd,fluence);execute(cmd);
    }
    GPU(int x,int y,int samples):w(x),h(y),bakeCount(samples){
        auto since=Clock::now();
        dev=MTLCreateSystemDefaultDevice();
        check(dev&&dev.supportsRaytracing,"Metal ray tracing unavailable");
        fprintf(stderr,"%s  ·  建立場景與光照\n",dev.name.UTF8String);
        check(dev.supportsPrimitiveMotionBlur,"Metal primitive motion blur unavailable");
        queue=[dev newCommandQueue];
        NSMutableString *shaders=[NSMutableString stringWithFormat:@"#define MINERAL_COUNT %zu\n",std::size(minerals)];
        for(NSString *name in @[@"skylight.hpp",@"lens.hpp",@"fluence.hpp",@"common",@"fracture.hpp",@"shore.hpp",@"light",@"water",@"caustic",@"gem",@"cleavage",@"heart",@"island",@"prism-light",@"bounce",@"trace",@"film"]){
            NSString* file=name.pathExtension.length?name:[name stringByAppendingPathExtension:@"metal"];
            NSString* path=[@"src/crystal" stringByAppendingPathComponent:file];
            auto source=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
            check(source!=nil,"Missing "+std::string(path.UTF8String));
            [shaders appendFormat:@"\n#line 1 \"%@\"\n%@\n",path,source];
        }
        NSError* err=nil;
        lib=[dev newLibraryWithSource:shaders options:nil error:&err];
        if(err)fprintf(stderr,"%s\n",err.localizedDescription.UTF8String);
        check(lib!=nil,"Metal compilation");
        project=kernel(@"projectSun");emitPrism=kernel(@"emitPrism");developPrism=kernel(@"developPrism");
        resolveFluence=kernel(@"resolveFluence");
        focus=kernel(@"focusWater");develop=kernel(@"resolveWater");
        trace=kernel(@"radiance");bake=kernel(@"visibility");transfer=kernel(@"irradiance");combine=kernel(@"combine");film=kernel(@"finish");
        for(auto& t:acc)t=texture(w,h,MTLPixelFormatRGBA32Float);
        avg=texture(w,h,hdr,true);
        out=texture(w,h,MTLPixelFormatRGBA16Unorm);
        for(auto &r:readback){
            r=[dev newBufferWithLength:size_t(w)*h*8 options:MTLResourceStorageModeShared];
            check(r!=nil,"Output buffer");
        }
        World world;world.draft=bakeCount<64;
        materials(world);world.build();pools(world);prepare(world);castShadows();projectCrystal(world);
        skylight(world,bake,bakeCount);
        // 所有分塊完成後才交換讀寫面。每一遍重新求「直接項 + 上一遍的散射」，
        // 中斷重送及分塊的先後順序都不會重複加入前一次的能量。
        Buf previous=[dev newBufferWithLength:nVerts*sizeof(F) options:MTLResourceStorageModePrivate];
        check(previous!=nil,"Indirect light buffer");
        for(unsigned order=0;order<3;order++){
            if(order)std::swap(diffuse,previous);
            skylight(world,transfer,std::max(8,bakeCount/2),previous,order);
        }
        fprintf(stderr,"場景準備完成，用時 %.1f 秒。\n",elapsed(since));
    }
    void post(Cmd c,Program p,const Settings& f,Tex input,Tex dest){
        auto e=[c computeCommandEncoder];
        [e setComputePipelineState:p];[e setBytes:&f length:sizeof(f) atIndex:0];
        if(input)[e setTexture:input atIndex:0];
        [e setTexture:dest atIndex:1];
        [e dispatchThreads:MTLSizeMake(w,h,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
        [e endEncoding];
    }
    void underwater(Settings f){
        if(f.values.x>8.6f&&f.values.x<18.06f)return;
        int tiles=bakeCount<64?2:3;
        f.run={atlas,levels,static_cast<unsigned>(tiles),0};
        Cmd cmd=[queue commandBuffer];
        auto b=[cmd blitCommandEncoder];
        [b fillBuffer:flux range:NSMakeRange(0,flux.length) value:0];
        [b endEncoding];
        // 四層近景焦散依序覆蓋水滴下方、沿板晶傾斜的砂床和湖心淺灘。
        bool detail=f.values.x<6.87f||f.values.x>=18.06f;
        for(int i=0;i<=(detail?1:0);i++){
            f.run.y=i?nearLevels:levels;f.run.w=i?levels:0;
            auto e=[cmd computeCommandEncoder];[e setComputePipelineState:focus];
            [e setBytes:&f length:sizeof(f) atIndex:0];[e setBuffer:flux offset:0 atIndex:1];[e setTexture:ripples atIndex:0];
            [e dispatchThreads:MTLSizeMake(atlas*tiles,atlas*tiles,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
            [e endEncoding];
        }
        auto e=[cmd computeCommandEncoder];[e setComputePipelineState:develop];
        [e setBytes:&f length:sizeof(f) atIndex:0];[e setBuffer:flux offset:0 atIndex:1];[e setTexture:caustics atIndex:0];
        [e dispatchThreads:MTLSizeMake(atlas,atlas,levels+(detail?nearLevels:0)) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
        [e endEncoding];execute(cmd);
    }
    void flush(int i){if(writing[i].valid())writing[i].get();}
    void render(const std::string &path,int frame,int spp,int slot){
        const bool interactive=isatty(STDERR_FILENO);
        advance(frame);
        float t=frame/kFrameRate;
        float shutter=viewpoint(t).lens.y;
        Settings f{};
        f.a=viewpoint(t-.5f*shutter,float(w)/h);f.b=viewpoint(t+.5f*shutter,float(w)/h);
        f.pixels={unsigned(w),unsigned(h),unsigned(frame),unsigned(spp)};
        f.values={t,shutter,float(bakeCount),float(nBubbles)};
        bool contact=port.active(t);
        if(contact)for(int i=0;i<2;i++){
            port.sample(i?f.b.eye.w:f.a.eye.w);
            [housing replaceRegion:MTLRegionMake2D(0,0,portWidth,portHeight) mipmapLevel:0 slice:i
                withBytes:port.surface.data() bytesPerRow:portWidth*sizeof(F) bytesPerImage:portWidth*portHeight*sizeof(F)];
        }
        foamMesh(t,shutter);
        underwater(f);
        // 穿過密集的水簾與飛沫時，每條光線可能有十幾次求交。用較矮的
        // 分區控制單次派送時間，所有分區皆以絕對像素座標取樣。
        int nominal=t>15.f&&t<18.65f?98304:327680;
        int pixels=std::min(tileLimit,nominal);
        int lines=std::min(h,std::max(8,((pixels/w)/8)*8));
        // 每次寫入另一張累積圖。當系統打斷派送時，只要重算未完成的分區，
        // 不會覆寫上一個樣本，也不必重算已完成的光線。
        unsigned losses=0,clean=0;
        for(int j=0;j<spp;j++)for(int y=0;y<h;)@autoreleasepool{
            Cmd c=[queue commandBuffer];auto pass=[c computeCommandEncoder];
            f.run={unsigned(j),unsigned(y),unsigned(contact),0};
            bind(pass,trace,f);[pass setTexture:acc[j%2] atIndex:std::size(minerals)];
            [pass setTexture:acc[1-j%2] atIndex:std::size(minerals)+7];
            [pass setBuffer:cells offset:0 atIndex:7];[pass setBuffer:drops offset:0 atIndex:8];
            [pass setAccelerationStructure:breaking atBufferIndex:9];
            [pass setBuffer:sprayV offset:0 atIndex:10];[pass setBuffer:sprayI offset:0 atIndex:11];
            [pass setBuffer:bubbles offset:0 atIndex:12];
            [pass setTexture:ripples atIndex:std::size(minerals)+1];
            [pass setTexture:spray atIndex:std::size(minerals)+2];
            [pass setTexture:caustics atIndex:std::size(minerals)+3];
            [pass setTexture:shafts atIndex:std::size(minerals)+4];
            [pass setTexture:spectrum atIndex:std::size(minerals)+5];
            [pass setTexture:whitewater atIndex:std::size(minerals)+6];
            [pass setTexture:housing atIndex:std::size(minerals)+8];
            [pass setTexture:fluence atIndex:std::size(minerals)+9];
            [pass dispatchThreads:MTLSizeMake(w,std::min(lines,h-y),1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
            [pass endEncoding];
            try{execute(c);}
            catch(const Interrupted& err){
                if(++losses>5)throw;
                lines=std::max(8,(lines/16)*8);
                tileLimit=std::min(tileLimit,lines*w);clean=0;
                fprintf(stderr,"Metal paused at %04d sample %d row %d (%s), retry %u/5, %d lines\n",
                        frame,j,y,err.what(),losses,lines);
                [NSThread sleepForTimeInterval:.25*double(1u<<losses)];
                continue;
            }
            y+=lines;losses=0;
            if(interactive&&y>=h)
                fprintf(stderr,"\rF%04d  取樣 %d/%d     ",frame,j+1,spp);
            // 暫時的系統負載消失後逐漸恢復批次大小，保留完整樣本數。
            if(tileLimit<nominal&&++clean>=192){
                tileLimit=std::min(nominal,2*tileLimit);
                lines=std::min(h,std::max(8,((tileLimit/w)/8)*8));
                clean=0;
            }
        }
        flush(slot);
        Cmd c=[queue commandBuffer];
        post(c,combine,f,acc[(spp-1)%2],avg);mip(c,avg);
        post(c,film,f,avg,out);
        auto b=[c blitCommandEncoder];
        [b copyFromTexture:out sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
            sourceSize:MTLSizeMake(w,h,1) toBuffer:readback[slot] destinationOffset:0 destinationBytesPerRow:w*8 destinationBytesPerImage:w*h*8];
        [b endEncoding];execute(c);
        Buf buffer=readback[slot];
        // 直到同一個回讀緩衝區要再用時才等待，避免每格落盤時 GPU 閒置。
        writing[slot]=std::async(std::launch::async,[path,buffer](){
            @autoreleasepool{
                auto temporary=path+".part";
                std::ofstream outFile(temporary,std::ios::binary);
                outFile.write((const char*)buffer.contents,buffer.length);outFile.close();
                check(outFile.good()&&rename(temporary.c_str(),path.c_str())==0,"Writing "+path);
            }
        });
    }
};
static int number(const char* s,int lo,int hi){
    int n=0;auto end=s+strlen(s);auto code=std::from_chars(s,end,n);
    check(code.ec==std::errc()&&code.ptr==end&&lo<=n&&n<=hi,"Invalid argument "+std::string(s));
    return n;
}
int run(int argc,char** argv){
    if(argc!=8){
        fprintf(stderr,"Usage: build/crystal folder width height samples start endExclusive skyRays\n");return 2;
    }
    fs::path folder=argv[1];
    int w=number(argv[2],16,8192),h=number(argv[3],16,8192);
    int spp=number(argv[4],1,4096),start=number(argv[5],0,kFrames-1);
    int stop=number(argv[6],start+1,kFrames),rays=number(argv[7],1,4096);
    check(w%8==0,"Width must be a multiple of eight");
    fs::create_directories(folder);
    auto filename=[&](int i){
        char file[64];snprintf(file,sizeof(file),"f.%04d.rgba",i);
        return folder/file;
    };
    // 續算時扣除已完整寫入的格，只用本次工作量估計剩餘時間。
    const int total=stop-start;
    std::vector<int> pending;
    const size_t bytes=size_t(w)*h*8;
    for(int i=start;i<stop;i++){
        auto dest=filename(i);
        if(!fs::exists(dest)||fs::file_size(dest)!=bytes)pending.push_back(i);
    }
    int remaining=int(pending.size());
    fprintf(stderr,"已完成 %d/%d 格，本次需渲染 %d 格。\n",total-remaining,total,remaining);
    if(pending.empty())return 0;
    auto available=fs::space(folder).available;
    // 另留 2 GiB 給封裝與最後一格的暫存檔。
    auto need=bytes*pending.size()+(2ULL<<30);
    if(available<need){
        fprintf(stderr,"磁碟空間不足，需要 %.1f GiB，目前可用 %.1f GiB。\n",need/1073741824.,available/1073741824.);
        return 1;
    }
    auto process=[NSProcessInfo processInfo];
    auto activity=[process beginActivityWithOptions:NSActivityUserInitiated reason:@"Crystal Depths / Metal"];
    std::unique_ptr<GPU> renderer;int done=0;auto startTime=Clock::now();
    for(int i:pending)@autoreleasepool{
        // 前景工作可能讓 Metal 中斷派送。已完成的靜態光照及水流狀態可以沿用，
        // 當前幀必須從第一個樣本重算，以覆寫未完成的累積緩衝。
        for(int attempt=0;;attempt++)try{
            @autoreleasepool{
                if(!renderer){
                    renderer=std::make_unique<GPU>(w,h,rays);
                    startTime=Clock::now();
                }
                renderer->render(filename(i).string(),i,spp,done%2);
            }
            done++;break;
        }catch(const Interrupted& e){
            if(attempt>=3)throw;
            if(renderer){renderer->flush(0);renderer->flush(1);}
            fprintf(stderr,"Metal paused at %04d (%s), retry %d/3\n",i,e.what(),attempt+1);
            [NSThread sleepForTimeInterval:double(1u<<attempt)];
        }
        --remaining;
        const double average=elapsed(startTime)/done;
        const auto eta=static_cast<long long>(average*remaining+.5);
        fprintf(stderr,"%s[%6.2f%%] %d/%d  F%04d  平均 %.1f 秒/格  渲染剩餘約 %02lld:%02lld:%02lld\n",
                isatty(STDERR_FILENO)?"\r":"",100.*(total-remaining)/total,total-remaining,total,i,average,
                eta/3600,(eta/60)%60,eta%60);
    }
    if(renderer){renderer->flush(0);renderer->flush(1);}
    [process endActivity:activity];
    fprintf(stderr,"已寫入 %d 格，渲染耗時 %.1f 秒。\n",done,elapsed(startTime));
    return 0;
}
} // namespace grotto
int main(int argc,char** argv){
    @autoreleasepool{
        try{return grotto::run(argc,argv);}
        catch(const std::exception& e){fprintf(stderr,"%s\n",e.what());return 1;}
    }
}
