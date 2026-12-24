#pragma once

#include "media/media_source.h"

namespace mh::media {

bool openHlsHttp(u32 session, const void* owner, char* url, usize capacity);

}
