#pragma once
#import <CoreText/CoreText.h>

// 以向量路徑製作三個錶面。指針獨立在片段著色器依行車資料轉動。
static std::vector<uint8_t> dials(int size){
    std::vector<uint8_t> buf(size*size*3*4);
    auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    auto g=CGBitmapContextCreate(buf.data(),size*3,size,8,size*3*4,space,kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(g,.018,.021,.024,1);
    CGContextFillRect(g,CGRectMake(0,0,3*size,size));
    auto label=[&](NSString *text,CGFloat x,CGFloat y,CGFloat points){
        CTFontRef font=CTFontCreateWithName(CFSTR("HelveticaNeue-Medium"),points,nullptr);
        NSAttributedString* msg=[[NSAttributedString alloc]initWithString:text attributes:@{
            (__bridge NSString*)kCTFontAttributeName:(__bridge id)font,
            (__bridge NSString*)kCTForegroundColorFromContextAttributeName:@YES
        }];
        auto line=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)msg);
        CGRect bounds=CTLineGetBoundsWithOptions(line,kCTLineBoundsUseGlyphPathBounds);
        CGContextSetTextPosition(g,x-CGRectGetMidX(bounds),y-CGRectGetMidY(bounds));
        CTLineDraw(line,g);
        CFRelease(line);CFRelease(font);
    };
    for(int i=0;i<3;i++){
        CGContextSaveGState(g);
        CGContextTranslateCTM(g,size*(i+.5),size*.5);
        CGFloat scale=size/1000.;
        CGContextScaleCTM(g,scale,scale);
        CGContextSetRGBStrokeColor(g,.65,.668,.67,1);
        CGContextSetLineWidth(g,3);
        CGContextStrokeEllipseInRect(g,CGRectMake(-454,-454,908,908));
        int ticks=i==0?40:i==1?100:20;
        for(int j=0;j<=ticks;j++){
            float a=(j/float(ticks)-.5f)*(i==2?2.65f:4.643f);
            bool major=j%(i==1?10:5)==0;
            bool minor=j%5==0;
            float r=major?372:minor?402:421;
            float x=sinf(a),y=cosf(a);
            CGContextSetLineWidth(g,major?9:minor?6:3);
            bool warn=(i==0&&j>=33)||(i==2&&j<4);
            CGContextSetRGBStrokeColor(g,1,warn?.26:.94,warn?.13:.86,1);
            CGContextMoveToPoint(g,x*r,y*r);
            CGContextAddLineToPoint(g,x*453,y*453);
            CGContextStrokePath(g);
            if(major){
                CGContextSetRGBFillColor(g,.95,warn?.35:.94,warn?.2:.91,1);
                NSString* number=[NSString stringWithFormat:@"%d",i==0?j/5:j*2];
                if(i==2)number=j==0?@"E":j==20?@"F":j==10?@"½":@"";
                label(number,319*x,319*y,i==1?71:82);
            }
        }
        CGContextSetRGBFillColor(g,.72,.7,.67,1);
        label(i==0?@"× 1000":i==1?@"km/h":@"FUEL",0,166,46);
        CGContextRestoreGState(g);
    }
    CGContextRelease(g);CGColorSpaceRelease(space);
    return buf;
}
