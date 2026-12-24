#pragma once

#include "media/media_source.h"
#include "media/mpeg_ts.h"

namespace mh::media {

struct HlsCacheBudget {
    AtomicRefCount refCount { 1 };
    platform::Mutex mutex;
    usize used { 0 };
    static void destroy(HlsCacheBudget*);
};

class HlsSegmentData {
public:
    AtomicRefCount refCount { 1 };
    u64 sequence() const { return m_sequence; }
    const Vector<u8, Pool::Image>& data() const { return m_bytes; }
    static void destroy(HlsSegmentData*);

private:
    friend class HlsPlaylist;
    Ref<HlsCacheBudget> m_budget;
    u64 m_sequence { 0 };
    Vector<u8, Pool::Image> m_bytes;
};

class HlsSnapshot {
public:
    AtomicRefCount refCount { 1 };
    u64 identity() const { return m_identity; }
    const Vector<u8, Pool::Image>& playlist() const { return m_playlist; }
    const Vector<Ref<HlsSegmentData>, Pool::Image>& segments() const { return m_segments; }
    Ref<HlsSegmentData> segment(u64 sequence) const;
    static void destroy(HlsSnapshot*);

private:
    friend class HlsPlaylist;
    u64 m_identity { 0 };
    Vector<u8, Pool::Image> m_playlist;
    Vector<Ref<HlsSegmentData>, Pool::Image> m_segments;
};

class HlsPlaylist {
public:
    explicit HlsPlaylist(Ref<MseSession>, i64 targetDurationUs = 2000000);
    bool update();
    bool playlist(Vector<u8, Pool::Image>&);
    bool playlist(Vector<u8, Pool::Image>&, u64& identity);
    bool segment(u64 sequence, Vector<u8, Pool::Image>&);
    bool address(u64 identity, char* output, usize capacity);
    Ref<HlsSnapshot> snapshot();

private:
    struct Segment {
        u64 sequence { 0 };
        usize videoBegin { 0 };
        usize videoEnd { 0 };
        usize audioBegin { 0 };
        usize audioEnd { 0 };
        i64 duration { 0 };
        i64 startDts { 0 };
        bool discontinuity { false };
        bool video { false };
        bool audio { false };
        MpegTsContinuity continuity;
        Ref<HlsSegmentData> data;
        Vector<u64, Pool::Image> frameIdentities;
    };
    bool updateLocked();
    void formatLocked(Vector<u8, Pool::Image>&);
    bool write(const Segment&, MseTrackStream*, MseTrackStream*, MpegTsMuxer&);
    Ref<MseSession> m_session;
    platform::Mutex m_mutex;
    Vector<Segment, Pool::Image> m_segments;
    Vector<Segment, Pool::Image> m_retired;
    Vector<u64, Pool::Image> m_publishedFrames;
    Ref<HlsCacheBudget> m_budget;
    MpegTsContinuity m_continuity;
    usize m_videoIndex { 0 };
    usize m_audioIndex { 0 };
    u64 m_nextSequence { 0 };
    u64 m_mediaSequence { 0 };
    u64 m_identity { 0 };
    u64 m_discontinuitySequence { 0 };
    u64 m_videoRevision { 0 };
    u64 m_audioRevision { 0 };
    u32 m_videoId { 0 };
    u32 m_audioId { 0 };
    char m_addressToken[33] {};
    bool m_addressReady { false };
    i64 m_target { 0 };
    i64 m_targetDuration { 1 };
    bool m_initialized { false };
    bool m_discontinuity { false };
    bool m_ended { false };
    bool m_published { false };
    bool m_hasPreviousTracks { false };
    bool m_previousVideo { false };
    bool m_previousAudio { false };
};

}
