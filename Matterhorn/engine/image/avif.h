#pragma once

#include "image/image.h"

namespace mh::image {

bool isAvif(const u8* data, usize length);
bool readAvifInfo(const u8* data, usize length, ImageInfo& info);
bool decodeAvif(const u8* data, usize length, u32 level, AlphaMode alpha, Bitmap& bitmap);

}
