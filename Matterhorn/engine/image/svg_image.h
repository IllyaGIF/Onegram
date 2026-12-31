#pragma once

#include "image/image.h"

namespace mh::image {

struct SvgSize {
    float width { 0 };
    float height { 0 };
    bool fixed { false };
    bool specified { false };
    bool proportional { false };
};

bool isSvg(const u8* data, usize length);
bool readSvgSize(const u8* data, usize length, SvgSize& size);
bool readSvgInfo(const u8* data, usize length, ImageInfo& info);

}
