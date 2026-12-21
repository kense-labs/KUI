// Only platform operations live here. No borrowed K buffer survives a call.
#include <stdint.h>
#include <stdbool.h>
#include <math.h>
typedef struct { const uint8_t *data; int64_t len; } Bytes;
typedef struct { const int64_t *data; int64_t len; } Units;
typedef struct { float *data; int64_t len; } Edges;
typedef struct { uint8_t *data; int64_t len; } Pixels;

#ifdef __APPLE__
#include <CoreText/CoreText.h>
#include <CoreFoundation/CFStringTokenizer.h>

// Return candidates in the same UTF-16 coordinates as Core Text. K limits
// the hints to dictionary-script grapheme boundaries before using them.
bool kg_dictionary_breaks(Bytes text, Pixels flags) {
    if (!text.data || !flags.data || text.len <= 0) return false;
    CFStringRef string=CFStringCreateWithBytes(NULL,text.data,text.len,kCFStringEncodingUTF8,false);
    if (!string) return false;
    CFIndex length=CFStringGetLength(string);
    CFStringTokenizerRef it=NULL;
    if (flags.len==length+1)
        it=CFStringTokenizerCreate(NULL,string,CFRangeMake(0,length),kCFStringTokenizerUnitLineBreak,NULL);
    if (!it) { CFRelease(string); return false; }
    bool ok=true;
    while (CFStringTokenizerAdvanceToNextToken(it)!=0) {
        CFRange part=CFStringTokenizerGetCurrentTokenRange(it);
        if (part.location<0 || part.length<=0 || part.location>length-part.length) {
            ok=false;
            break;
        }
        flags.data[part.location+part.length]=1;
    }
    CFRelease(it);
    CFRelease(string);
    return ok;
}

uint64_t kg_font_create(Bytes bytes, float size) {
    if (!isfinite(size) || size<=0) return 0;
    if (!bytes.len) return (uintptr_t)CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, size, NULL);
    CFDataRef data=CFDataCreate(NULL,bytes.data,bytes.len);
    if (!data) return 0;
    CGDataProviderRef provider=CGDataProviderCreateWithCFData(data);
    CFRelease(data);
    if (!provider) return 0;
    CGFontRef font=CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    if (!font) return 0;
    CTFontRef result=CTFontCreateWithGraphicsFont(font,size,NULL,NULL);
    CGFontRelease(font);
    return (uintptr_t)result;
}
uint64_t kg_font_resize(uint64_t ref, float size) {
    if (!ref || !isfinite(size) || size<=0) return 0;
    return (uintptr_t)CTFontCreateCopyWithAttributes((CTFontRef)(uintptr_t)ref,size,NULL,NULL);
}
void kg_text_release(uint64_t ref) {
    if (ref) CFRelease((CFTypeRef)(uintptr_t)ref);
}

// K resolves the paragraph base before splitting rows. Core Text resolves
// directional runs and font fallback within the requested slice.
static CTLineRef make_line(CTFontRef font, CFStringRef text, bool rtl) {
    CTWritingDirection direction=rtl?kCTWritingDirectionRightToLeft:kCTWritingDirectionLeftToRight;
    CTParagraphStyleSetting setting={kCTParagraphStyleSpecifierBaseWritingDirection,sizeof(direction),&direction};
    CTParagraphStyleRef style=CTParagraphStyleCreate(&setting,1);
    if (!style) return NULL;
    const void *keys[]={kCTFontAttributeName,kCTParagraphStyleAttributeName,kCTForegroundColorFromContextAttributeName};
    const void *values[]={font,style,kCFBooleanTrue};
    CFDictionaryRef attrs=CFDictionaryCreate(NULL,keys,values,3,&kCFTypeDictionaryKeyCallBacks,
                                             &kCFTypeDictionaryValueCallBacks);
    CFRelease(style);
    if (!attrs) return NULL;
    CFAttributedStringRef string=CFAttributedStringCreate(NULL,text,attrs);
    CFRelease(attrs);
    if (!string) return NULL;
    CTLineRef line=CTLineCreateWithAttributedString(string);
    CFRelease(string);
    return line;
}

// Core Text puts RTL trailing whitespace at negative x. Normalize the
// typographic origin for both glyph rasterization and interior caret stops.
static CGFloat line_shift(CTLineRef line) {
    CGFloat trailing=CTLineGetTrailingWhitespaceWidth(line);
    if (trailing<=0) return 0;
    CFArrayRef runs=CTLineGetGlyphRuns(line);
    if (!CFArrayGetCount(runs)) return 0;
    CTRunRef first=CFArrayGetValueAtIndex(runs,0);
    if (!(CTRunGetStatus(first)&kCTRunStatusRightToLeft) || !CTRunGetGlyphCount(first)) return 0;
    CGPoint start;
    CTRunGetPositions(first,CFRangeMake(0,1),&start);
    return start.x<0 ? trailing : 0;
}

uint64_t kg_shape(uint64_t font, Bytes text, Units offsets, Edges edges, bool base_rtl) {
    if (!font || offsets.len<2 || offsets.len!=edges.len/2+1 || offsets.data[0]!=0) return 0;
    CFStringRef string=CFStringCreateWithBytes(NULL,text.data,text.len,kCFStringEncodingUTF8,false);
    if (!string) return 0;
    CFIndex length=CFStringGetLength(string);
    CTLineRef line=make_line((CTFontRef)(uintptr_t)font,string,base_rtl);
    CFRelease(string);
    if (!line) return 0;
    if (offsets.data[offsets.len-1]!=length) goto fail;
    for (int64_t i=1;i<offsets.len;i++) {
        if (offsets.data[i]<=offsets.data[i-1]) goto fail;
    }
    // At a directional boundary a single logical index has two positions.
    // Use the owning run's physical edge for each side of that boundary.
    CFArrayRef runs=CTLineGetGlyphRuns(line);
    double x=0, shift=line_shift(line);
    for (CFIndex j=0;j<CFArrayGetCount(runs);j++) {
        CTRunRef run=CFArrayGetValueAtIndex(runs,j);
        CFRange range=CTRunGetStringRange(run);
        CFIndex end=range.location+range.length;
        bool rtl=(CTRunGetStatus(run)&kCTRunStatusRightToLeft)!=0;
        double right=x+CTRunGetTypographicBounds(run,CFRangeMake(0,0),NULL,NULL,NULL);
        int64_t lo=0,hi=offsets.len;
        while (lo<hi) {
            int64_t mid=lo+(hi-lo)/2;
            if (offsets.data[mid]<range.location) lo=mid+1; else hi=mid;
        }
        for (int64_t i=lo;i<offsets.len && offsets.data[i]<=end;i++) {
            CFIndex at=offsets.data[i];
            if (at==range.location && i+1<offsets.len)
                edges.data[2*i]=(float)(rtl?right:x);
            else if (at==end && i>0)
                edges.data[2*i-1]=(float)(rtl?x:right);
            else if (i>0 && i+1<offsets.len) {
                double caret=CTLineGetOffsetForStringIndex(line,at,NULL)+shift;
                edges.data[2*i-1]=edges.data[2*i]=(float)fmax(x,fmin(right,caret));
            }
        }
        x=right;
    }
    return (uintptr_t)line;
fail:
    CFRelease(line);
    return 0;
}

float kg_line_baseline(uint64_t ref, int64_t height) {
    if (!ref || height<=0 || height>4096) return -1;
    CGFloat ascent,descent;
    CTLineGetTypographicBounds((CTLineRef)(uintptr_t)ref,&ascent,&descent,NULL);
    return height-round((height-ascent+descent)*0.5);
}

bool kg_draw_line(uint64_t ref, Pixels pixels, int64_t width, int64_t height, int64_t x, uint32_t color) {
    if (!ref || width<=0 || width>16384 || height<=0 || height>4096 || pixels.len!=width*height*4) return false;
    CTLineRef line=(CTLineRef)(uintptr_t)ref;
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!space) return false;
    CGContextRef ctx=CGBitmapContextCreate(pixels.data,width,height,8,width*4,space,
                                            kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!ctx) return false;
    CGContextClearRect(ctx,CGRectMake(0,0,width,height));
    CGContextSetRGBFillColor(ctx,((color>>16)&255)/255.,((color>>8)&255)/255.,(color&255)/255.,1.);
    CGContextSetTextPosition(ctx,line_shift(line)-x,height-kg_line_baseline(ref,height));
    CTLineDraw(line,ctx);
    CGContextRelease(ctx);
    return true;
}
#else
bool kg_dictionary_breaks(Bytes text,Pixels flags) {return false;}
uint64_t kg_font_resize(uint64_t ref,float size) {return 0;}
float kg_line_baseline(uint64_t ref,int64_t height) {return -1;}
uint64_t kg_font_create(Bytes bytes,float size) {return 0;}
void kg_text_release(uint64_t ref) {}
uint64_t kg_shape(uint64_t font,Bytes text,Units offsets,Edges edges,bool base_rtl) {return 0;}
bool kg_draw_line(uint64_t ref,Pixels pixels,int64_t width,int64_t height,int64_t x,uint32_t color) {return false;}
#endif
