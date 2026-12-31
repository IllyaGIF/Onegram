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
    double maximumRate { 0 };
    u8 status { 0 };
    bool playing { false };
    bool ended { false };
    bool seeking { false };
};

struct Track {
    u32 id { 0 };
    bool audio { false };
    bool enabled { false };
    char language[16] {};
};

constexpr u32 kMaximumTracks = 32;

enum class FrameUse : u8 { Preview, Pixels, FirstPixels };

#if defined(__APPLE__) || defined(__ANDROID__)
bool available();
bool plays(StringView type, StringView codecs);
void* create(StringView source, bool video);
void* createFile(StringView path, bool video, bool stillGrowing = false);
void destroy(void* player);
void configure(void* player, bool muted, double volume);
void setPlaybackRate(void* player, double rate);
void play(void* player);
void pause(void* player);
void seek(void* player, double seconds);
Snapshot snapshot(void* player);
Ref<image::Image> frame(void* player, FrameUse use);
Ref<image::LiveSurface> surface(void* player, u32 width, u32 height);
void* createMsePlayer(StringView source, bool video, const void* owner);
#if defined(__ANDROID__)
void notifyJvmLoaded();
void markFileComplete(void* player);
inline u32 tracks(void*, Track*, u32) { return 0; }
inline void setResting(void* player, bool resting)
{
    if (resting)
        pause(player);
}
inline void chooseTrack(void*, u32, bool) {}
#else
void setResting(void* player, bool resting);
u32 tracks(void* player, Track* out, u32 capacity);
void chooseTrack(void* player, u32 index, bool enabled);
#endif
#else
class Player {
public:
    virtual ~Player() = default;
    virtual void configure(bool muted, double volume) = 0;
    virtual void setPlaybackRate(double rate) = 0;
    virtual void play() = 0;
    virtual void pause() = 0;
    virtual void setResting(bool resting) = 0;
    virtual void seek(double seconds) = 0;
    virtual Snapshot snapshot() = 0;
    virtual Ref<image::Image> frame(FrameUse use) = 0;
    virtual u32 tracks(Track* out, u32 capacity) = 0;
    virtual void chooseTrack(u32 index, bool enabled) = 0;
};

inline Player* (*playerFactory)(StringView source, bool video, bool file) = nullptr;

inline bool available() { return playerFactory; }
inline bool plays(StringView type, StringView) { return playerFactory && (type == StringView("video/mp4") || type == StringView("audio/mp4")); }
inline void* create(StringView source, bool video) { return playerFactory ? playerFactory(source, video, false) : nullptr; }
inline void* createFile(StringView path, bool video, bool = false) { return playerFactory ? playerFactory(path, video, true) : nullptr; }
inline void destroy(void* player) { delete static_cast<Player*>(player); }
inline void configure(void* player, bool muted, double volume) { static_cast<Player*>(player)->configure(muted, volume); }
inline void setPlaybackRate(void* player, double rate) { static_cast<Player*>(player)->setPlaybackRate(rate); }
inline void play(void* player) { static_cast<Player*>(player)->play(); }
inline void pause(void* player) { static_cast<Player*>(player)->pause(); }
inline void setResting(void* player, bool resting) { static_cast<Player*>(player)->setResting(resting); }
inline void seek(void* player, double seconds) { static_cast<Player*>(player)->seek(seconds); }
inline Snapshot snapshot(void* player) { return static_cast<Player*>(player)->snapshot(); }
inline Ref<image::Image> frame(void* player, FrameUse use) { return static_cast<Player*>(player)->frame(use); }
inline Ref<image::LiveSurface> surface(void*, u32, u32) { return {}; }
inline void* createMsePlayer(StringView, bool, const void*) { return nullptr; }
inline u32 tracks(void* player, Track* out, u32 capacity) { return static_cast<Player*>(player)->tracks(out, capacity); }
inline void chooseTrack(void* player, u32 index, bool enabled) { static_cast<Player*>(player)->chooseTrack(index, enabled); }

#endif

}
