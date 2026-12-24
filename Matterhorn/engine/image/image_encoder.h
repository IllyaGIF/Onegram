#pragma once

#include "base/vector.h"

namespace mh::image {

bool encodeCanvasJpeg(const u8* rgba, u32 width, u32 height, int quality, Vector<u8, Pool::Image>& output);

}
