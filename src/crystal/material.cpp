#include "world.hpp"
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>
#include <filesystem>

namespace grotto {
// 山壁網格與 Metal 貼圖共用同一份高度資料，保留相同的置換細節。
void readRockMap(const char* name,bool gray,int& w,int& h,std::vector<uint8_t>& dst){
    auto path=std::filesystem::absolute(std::string("assets/crystal/")+name).string();
    auto url=CFURLCreateFromFileSystemRepresentation(nullptr,(const UInt8*)path.data(),path.size(),false);
    if(!url)throw std::runtime_error("Invalid path "+path);
    auto source=CGImageSourceCreateWithURL(url,nullptr);
    CFRelease(url);
    if(!source)throw std::runtime_error("Missing texture "+path);
    auto photo=CGImageSourceCreateImageAtIndex(source,0,nullptr);CFRelease(source);
    if(!photo)throw std::runtime_error("Decoding texture "+path);
    w=int(CGImageGetWidth(photo));h=int(CGImageGetHeight(photo));
    // 明確指定色域，避免不同輸出裝置的預設描述檔改動置換資料。
    auto space=CGColorSpaceCreateWithName(gray?kCGColorSpaceGenericGrayGamma2_2:kCGColorSpaceSRGB);
    dst.resize(size_t(w)*h*(gray?1:4));
    auto c=CGBitmapContextCreate(dst.data(),w,h,8,w*(gray?1:4),space,gray?kCGImageAlphaNone:kCGImageAlphaNoneSkipLast);
    if(c){
        CGContextDrawImage(c,CGRectMake(0,0,w,h),photo);
        CGContextRelease(c);
    }
    CGColorSpaceRelease(space);CGImageRelease(photo);
    if(!c)throw std::runtime_error("Invalid material format "+path);
}
} // namespace grotto
