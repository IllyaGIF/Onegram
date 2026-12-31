#pragma once

#include "base/ref.h"
#include "base/string_view.h"
#include "base/vector.h"
#include "platform/thread.h"

namespace mh::media {

struct MseDecoderConfig {
    AtomicRefCount refCount { 1 };
    u64 generation { 0 };
    char codecMime[48] {};
    u32 width { 0 };
    u32 height { 0 };
    u32 sampleRate { 0 };
    u32 channelCount { 0 };
    u8 nalLengthSize { 4 };
    Vector<u8, Pool::Image> csd0;
    Vector<u8, Pool::Image> csd1;
    Vector<u8, Pool::Image> codecPrivate;

    static void destroy(MseDecoderConfig*);
};

struct CodedFrame {
    Ref<MseDecoderConfig> config;
    u64 identity { 0 };
    Vector<u8, Pool::Image> bytes;
    i64 dtsUs { 0 };
    i64 ptsUs { 0 };
    i64 endUs { 0 };
    bool keyframe { false };
};

struct BufferedRange {
    i64 start;
    i64 end;
};

using BufferedRanges = Vector<BufferedRange, Pool::Image>;
using CodedFrames = Vector<CodedFrame, Pool::Image>;

enum class MseResult : u8 { Ok, Invalid, Quota, Pending };

struct MseTrackStream {
    CodedFrames samples;
    usize queuedBytes { 0 };
    u64 revision { 0 };
    Ref<MseDecoderConfig> config;
    u32 trackId { 0 };
    i64 editUs { 0 };
    bool configured { false };
    bool needKeyframe { true };
    bool hasLastDecode { false };
    i64 lastDecode { 0 };
    i64 lastPresentation { 0 };
    i64 lastDuration { 0 };
    i64 highestEnd { 0 };
    i64 presentationLead { 0 };
    char codecMime[48] {};
    u32 width { 0 };
    u32 height { 0 };
    u32 sampleRate { 44100 };
    u32 channelCount { 2 };
    u32 timescale { 0 };
    u8 nalLengthSize { 4 };
    u32 defaultSampleDuration { 0 };
    u32 defaultSampleSize { 0 };
    u32 defaultSampleFlags { 0 };
    Vector<u8, Pool::Image> csd0;
    Vector<u8, Pool::Image> csd1;
    Vector<u8, Pool::Image> codecPrivate;

    void reset();
    void append(CodedFrame&&);
    void remove(i64 start, i64 end, bool resetParser = true);
    BufferedRanges ranges() const;
    usize seek(i64 target) const;
};

struct MseSourceBuffer {
    u32 id { 0 };
    MseTrackStream video;
    MseTrackStream audio;
    Vector<u8, Pool::Image> pending;
    u64 parsedBytes { 0 };
    u64 fileOrigin { 0 };
    usize reserved { 0 };
    i64 offset { 0 };
    double offsetSeconds { 0 };
    i64 groupEnd { 0 };
    i64 groupStart { 0 };
    bool hasGroupStart { false };
    bool sequence { false };
    bool audioOnly { false };

    void reset();
    BufferedRanges ranges(bool ended) const;
};

struct MseSession {
    AtomicRefCount refCount { 1 };
    platform::Mutex mutex;
    Vector<MseSourceBuffer, Pool::Image> buffers;
    u32 id { 0 };
    u32 nextBuffer { 1 };
    u64 nextFrameIdentity { 1 };
    u32 audioSelection { 0 };
    u32 videoSelection { 0 };
    u64 configuration { 0 };
    const void* owner { nullptr };
    u64 hlsEpoch { 0 };
    void* hlsServer { nullptr };
    void (*closeHlsServer)(void*) { nullptr };
    double durationSec { __builtin_nan("") };
    bool ended { false };
    u8 error { 0 };
    bool closed { false };
    i64 playbackUs { 0 };

    MseTrackStream* track(bool audio);
    void refreshSelection();
    static void destroy(MseSession*);
};

u32 mseSessionOf(StringView url);
Ref<MseSession> findMseSession(u32, const void* owner);
u32 createMseSession(const void* owner);
void destroyMseSession(u32, const void* owner);
void destroyMseSessions(const void* owner);
void relieveMseMemory();
u32 addMseBuffer(u32, const void*, bool audioOnly);
void removeMseBuffer(u32, const void*, u32 buffer);
void cancelMseAppend(u32, const void*, u32 buffer);
bool prepareMseAppend(u32, const void*, u32 buffer, usize bytes);
MseResult appendMseBuffer(u32, const void*, u32 buffer, const u8*, usize, double windowStart, double windowEnd);
bool resetMseBuffer(u32, const void*, u32 buffer);
bool setMseTiming(u32, const void*, u32 buffer, bool sequence, double offset, bool setOffset);
bool removeMseFrames(u32, const void*, u32 buffer, double start, double end);
BufferedRanges mseRanges(u32, const void*, u32 buffer);
bool mseActive(u32, const void*, u32 buffer);
double mseOffset(u32, const void*, u32 buffer);
double mseDuration(u32, const void*);
bool setMseDuration(u32, const void*, double);
void endMseSession(u32, const void*, u32 error = 0);
void reopenMseSession(u32, const void*);
void detachMseSession(u32, const void*);
bool writeAnnexB(const CodedFrame&, u8 nalLengthSize, u8* output, usize capacity, usize& written);

}
