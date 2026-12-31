#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/url.h"

namespace mh::media {

struct ScreenSize {
    u32 width { 0 };
    u32 height { 0 };
};

bool fitHlsVariants(StringView playlist, const net::Url& base, ScreenSize screen, Vector<u8, Pool::Image>& output);

}
