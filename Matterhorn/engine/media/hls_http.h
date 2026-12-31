#pragma once

#include "media/media_source.h"

namespace mh::media {

struct HlsAddress {
    char url[128] {};
    i64 origin { 0 };
};

bool openHlsHttp(u32 session, const void* owner, i64 target, HlsAddress& address);
void closeHlsStream(u32 session, const void* owner);
void* openHlsPlaylist(Vector<u8, Pool::Image>&& playlist, HlsAddress& address);
void closeHlsPlaylist(void* server);

}
