#pragma once

#include "base/vector.h"
#include "image/image.h"

struct NSVGimage;

namespace mh::image {

bool isSvg(const u8* data, usize length);
bool readSvgInfo(const u8* data, usize length, ImageInfo& info);
Vector<char> svgMarkup(const u8* data, usize length, float width, float height);
bool hasSvgRasterBounds(const NSVGimage& scene);
bool decodeSvg(const u8* data, usize length, const ImageInfo& info, u32 level, Bitmap& bitmap);

}
