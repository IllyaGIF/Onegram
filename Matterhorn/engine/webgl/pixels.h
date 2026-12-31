#pragma once

#include "base/vector.h"
#include "webgl/gl.h"

namespace mh::webgl {

struct PixelRules {
    bool flipY { false };
    bool premultiplyAlpha { false };
    u32 alignment { 4 };
};

enum class SourceAlpha : u8 { Straight, Premultiplied, Opaque };

struct PixelSource {
    const u8* bytes;
    u32 width;
    u32 height;
    SourceAlpha alpha;
    bool blueFirst;
};

u32 bytesPerPixel(GLenum format, GLenum type);
u32 componentBytes(GLenum type);
bool imageByteLength(u32 width, u32 height, GLenum format, GLenum type, u32 alignment, usize& stride, usize& length);
void adjustPixels(const u8* source, u32 width, u32 height, GLenum format, GLenum type, const PixelRules& rules, u8* output);
void convertPixels(const PixelSource& source, GLenum format, GLenum type, const PixelRules& rules, u8* output);
void premultiplyFrame(u8* pixels, usize count, bool opaque, bool premultiplied);
void straightenFrame(u8* pixels, usize count, bool opaque, bool premultiplied);

}
