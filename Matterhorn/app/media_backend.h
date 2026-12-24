#pragma once

#include "base/vector.h"
#include "base/string_view.h"
#include "base/ref.h"
#include "image/image.h"

namespace mh::media {

struct Snapshot {
    double time { 0 };
    double duration { __builtin_nan("") };
    u32 width { 0 };
    u32 height { 0 };
    u32 decodedFrames { 0 };
    u32 droppedFrames { 0 };
    u8 status { 0 };
    bool playing { false };
    bool ended { false };
};

#if defined(__APPLE__) || defined(__ANDROID__)
bool available();
void* create(StringView source, bool video);
void* createFile(StringView path, bool video, bool stillGrowing = false);
void destroy(void* player);
void configure(void* player, bool muted, double volume);
void setPlaybackRate(void* player, double rate);
void play(void* player);
void pause(void* player);
void seek(void* player, double seconds);
Snapshot snapshot(void* player);
Ref<image::Image> frame(void* player);

#if defined(__ANDROID__)
void notifyJvmLoaded();
void markFileComplete(void* player);
void* createMsePlayer(StringView, bool video, const void* owner);
#endif
#else
inline bool available() { return false; }
inline void* create(StringView, bool) { return nullptr; }
inline void* createFile(StringView, bool, bool = false) { return nullptr; }
inline void destroy(void*) {}
inline void configure(void*, bool, double) {}
inline void setPlaybackRate(void*, double) {}
inline void play(void*) {}
inline void pause(void*) {}
inline void seek(void*, double) {}
inline Snapshot snapshot(void*) { return {}; }
inline Ref<image::Image> frame(void*) { return {}; }

#endif

}
