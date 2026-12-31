#pragma once

#include "media/media_source.h"
#include "media/mpeg_ts.h"

namespace mh::media {

class HlsStream {
public:
    enum class Read : u8 { Frames, Waiting, Finished, Failed };

    class Segment {
    public:
        Segment(u64 index, bool video, bool audio);
        Segment(const Segment&) = delete;
        Segment& operator=(const Segment&) = delete;

    private:
        friend class HlsStream;
        struct Track {
            bool sent { false };
            i64 lastDts { 0 };
            i64 expected { 0 };
        };
        static bool collect(void* output, const u8* bytes, usize length);
        u64 m_index;
        Track m_video;
        Track m_audio;
        Vector<u8, Pool::Image>* m_output { nullptr };
        MpegTsMuxer m_muxer;
        bool m_begun { false };
    };

    AtomicRefCount refCount { 1 };
    static Ref<HlsStream> create(Ref<MseSession>, i64 target);
    static void destroy(HlsStream*);
    explicit HlsStream(Ref<MseSession>&&);

    bool hasVideo() const { return m_video; }
    bool hasAudio() const { return m_audio; }
    i64 origin() const { return m_origin; }
    bool contains(u64 index) const { return index < m_segmentCount; }
    void playlist(Vector<u8, Pool::Image>&) const;
    Read read(Segment&, Vector<u8, Pool::Image>& output);
    static void appendPadding(Vector<u8, Pool::Image>& output);

private:
    enum class Next : u8 { Frame, Waiting, Finished };
    bool locate(i64 target);
    i64 boundary(u64 index) const;
    Next next(MseTrackStream&, const Segment::Track&, u64 index, i64 first, bool video, usize& position);

    Ref<MseSession> m_session;
    platform::Mutex m_mutex;
    Ref<MseDecoderConfig> m_videoConfig;
    MpegTsContinuity m_continuity;
    u64 m_continuousIndex { 0 };
    u64 m_segmentCount { 0 };
    i64 m_origin { 0 };
    i64 m_firstVideo { 0 };
    i64 m_firstAudio { 0 };
    i64 m_length { 0 };
    bool m_video { false };
    bool m_audio { false };
};

}
