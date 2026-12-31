#pragma once

#include "media/media_source.h"

namespace mh::media {

struct MpegTsContinuity {
    u8 pat { 0 };
    u8 pmt { 0 };
    u8 video { 0 };
    u8 audio { 0 };
};

class MpegTsMuxer {
public:
    using Sink = bool (*)(void*, const u8*, usize);
    MpegTsMuxer(bool video, bool audio, Sink, void*);
    MpegTsContinuity continuity() const;
    bool setContinuity(const MpegTsContinuity&);
    bool beginSegment(bool continuesVideo = false);
    static void writePadding(u8 (&packet)[188]);
    bool append(const CodedFrame&, bool audio);

private:
    bool packet(u16 pid, bool start, const u8* data, usize length, bool randomAccess, bool pcr, u64 clock);
    bool table(u16 pid, const u8*, usize);
    bool clockPacket(i64, bool discontinuity = false);
    bool emit(const u8*);
    Sink m_sink;
    void* m_context;
    bool m_video;
    bool m_audio;
    bool m_started { false };
    bool m_failed { false };
    bool m_videoStarted { false };
    bool m_haveClock { false };
    bool m_haveDts { false };
    i64 m_clock { 0 };
    i64 m_lastDts { 0 };
    u8 m_patCounter { 0 };
    u8 m_pmtCounter { 0 };
    u8 m_videoCounter { 0 };
    u8 m_audioCounter { 0 };
};

}
