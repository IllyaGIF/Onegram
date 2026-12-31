#include "media/hls.h"

#include <stdio.h>
#include <string.h>

namespace mh::media {
namespace {

constexpr i64 kSegmentDuration = 2000000;
constexpr i64 kMaximumLength = 6 * 3600 * 1000000ll;
constexpr i64 kMaximumGap = 500000;
constexpr i64 kUnbounded = 0x7fffffffffffffffll;
constexpr usize kBatchSize = 48 * 1024;

usize firstFrom(const CodedFrames& samples, i64 dts)
{
    usize left = 0, right = samples.size();
    while (left < right) {
        const usize middle = left + (right - left) / 2;
        if (samples[middle].dtsUs < dts)
            left = middle + 1;
        else
            right = middle;
    }
    return left;
}

bool covers(const MseTrackStream& track, i64 from, i64 to)
{
    for (const auto& range : track.ranges()) {
        if (range.start - kMaximumGap <= from && range.end > from && range.end > to)
            return true;
    }
    return false;
}

void appendText(Vector<u8, Pool::Image>& output, const char* text)
{
    output.append(reinterpret_cast<const u8*>(text), strlen(text));
}

}

HlsStream::Segment::Segment(u64 index, bool video, bool audio)
    : m_index(index)
    , m_muxer(video, audio, collect, this)
{
}

bool HlsStream::Segment::collect(void* segment, const u8* bytes, usize length)
{
    static_cast<Segment*>(segment)->m_output->append(bytes, length);
    return true;
}

Ref<HlsStream> HlsStream::create(Ref<MseSession> session, i64 target)
{
    if (!session)
        return {};
    void* storage = memory::tryAllocate(Pool::Image, sizeof(HlsStream));
    if (!storage)
        return {};
    auto stream = Ref<HlsStream>::adopt(constructAt<HlsStream>(storage, move(session)));
    platform::MutexLocker lock(stream->m_session->mutex);
    return stream->locate(target) ? stream : Ref<HlsStream>();
}

void HlsStream::destroy(HlsStream* stream)
{
    destroyAt(stream);
    memory::deallocate(Pool::Image, stream, sizeof(HlsStream));
}

HlsStream::HlsStream(Ref<MseSession>&& session)
    : m_session(move(session))
{
}

bool HlsStream::locate(i64 target)
{
    auto& session = *m_session;
    if (session.closed || session.buffers.isEmpty())
        return false;
    for (const auto& buffer : session.buffers) {
        if (!buffer.audio.configured && !buffer.video.configured)
            return false;
    }
    const auto* video = session.track(false);
    const auto* audio = session.track(true);
    m_video = video && !(session.ended && video->samples.isEmpty());
    m_audio = audio && !(session.ended && audio->samples.isEmpty());
    if (!m_video && !m_audio)
        return false;
    i64 start = target;
    if (m_video) {
        if (video->samples.isEmpty())
            return false;
        const auto& frame = video->samples[video->seek(target)];
        if (!frame.keyframe || !covers(*video, frame.ptsUs, frame.ptsUs) || (!session.ended && !covers(*video, target, target)))
            return false;
        m_firstVideo = frame.dtsUs;
        start = frame.ptsUs;
    }
    m_origin = start;
    if (m_audio) {
        if (audio->samples.isEmpty() || (!session.ended && !covers(*audio, max(start, target), target)))
            return false;
        usize index = firstFrom(audio->samples, start);
        if (index && audio->samples[index - 1].endUs > start)
            --index;
        if (index == audio->samples.size())
            --index;
        m_firstAudio = audio->samples[index].dtsUs;
        m_origin = m_video ? min(start, audio->samples[index].ptsUs) : audio->samples[index].ptsUs;
    }
    const double seconds = session.durationSec - static_cast<double>(m_origin) / 1000000;
    m_length = seconds < static_cast<double>(kMaximumLength) / 1000000 ? static_cast<i64>(seconds * 1000000) : kMaximumLength;
    if (m_length <= 0)
        return false;
    m_segmentCount = static_cast<u64>((m_length + kSegmentDuration - 1) / kSegmentDuration);
    return true;
}

i64 HlsStream::boundary(u64 index) const
{
    return m_origin + static_cast<i64>(index) * kSegmentDuration;
}

void HlsStream::playlist(Vector<u8, Pool::Image>& output) const
{
    output.clear();
    char line[160];
    snprintf(line, sizeof(line), "#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:%lld\n#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:VOD\n",
        static_cast<long long>(kSegmentDuration / 1000000));
    appendText(output, line);
    for (u64 index = 0; index < m_segmentCount; ++index) {
        const i64 duration = min(kSegmentDuration, m_length - static_cast<i64>(index) * kSegmentDuration);
        snprintf(line, sizeof(line), "#EXTINF:%lld.%06lld,\n%llu.ts\n", static_cast<long long>(duration / 1000000),
            static_cast<long long>(duration % 1000000), static_cast<unsigned long long>(index));
        appendText(output, line);
    }
    appendText(output, "#EXT-X-ENDLIST\n");
}

HlsStream::Next HlsStream::next(MseTrackStream& track, const Segment::Track& state, u64 index, i64 first, bool video, usize& position)
{
    const i64 lower = index ? max(boundary(index), first) : first;
    const i64 upper = index + 1 < m_segmentCount ? boundary(index + 1) : kUnbounded;
    const i64 expected = state.sent ? state.expected : lower;
    position = firstFrom(track.samples, state.sent ? state.lastDts + 1 : lower);
    if (video && m_videoConfig) {
        while (position < track.samples.size() && track.samples[position].config.get() != m_videoConfig.get() && !track.samples[position].keyframe)
            ++position;
    }
    if (position == track.samples.size())
        return m_session->ended || expected >= upper ? Next::Finished : Next::Waiting;
    const i64 dts = track.samples[position].dtsUs;
    if (!m_session->ended && dts > expected && dts - expected > kMaximumGap)
        return expected >= upper ? Next::Finished : Next::Waiting;
    return dts >= upper ? Next::Finished : Next::Frame;
}

HlsStream::Read HlsStream::read(Segment& segment, Vector<u8, Pool::Image>& output)
{
    platform::MutexLocker lock(m_mutex);
    platform::MutexLocker sourceLock(m_session->mutex);
    if (m_session->closed)
        return Read::Failed;
    segment.m_output = &output;
    if (!segment.m_begun) {
        if (segment.m_index == m_continuousIndex)
            segment.m_muxer.setContinuity(m_continuity);
        if (!segment.m_muxer.beginSegment(segment.m_index))
            return Read::Failed;
        segment.m_begun = true;
    }
    auto* video = m_video ? m_session->track(false) : nullptr;
    auto* audio = m_audio ? m_session->track(true) : nullptr;
    if ((m_video && !video) || (m_audio && !audio))
        return Read::Waiting;
    while (output.size() < kBatchSize) {
        usize videoPosition = 0, audioPosition = 0;
        const Next videoNext = video ? next(*video, segment.m_video, segment.m_index, m_firstVideo, true, videoPosition) : Next::Finished;
        const Next audioNext = audio ? next(*audio, segment.m_audio, segment.m_index, m_firstAudio, false, audioPosition) : Next::Finished;
        if (videoNext == Next::Waiting || audioNext == Next::Waiting)
            return Read::Waiting;
        if (videoNext == Next::Finished && audioNext == Next::Finished) {
            m_continuity = segment.m_muxer.continuity();
            m_continuousIndex = segment.m_index + 1;
            return Read::Finished;
        }
        const bool takesAudio = audioNext == Next::Frame
            && (videoNext != Next::Frame || audio->samples[audioPosition].dtsUs < video->samples[videoPosition].dtsUs);
        const CodedFrame& frame = takesAudio ? audio->samples[audioPosition] : video->samples[videoPosition];
        if (!segment.m_muxer.append(frame, takesAudio))
            return Read::Failed;
        auto& state = takesAudio ? segment.m_audio : segment.m_video;
        state.sent = true;
        state.lastDts = frame.dtsUs;
        state.expected = frame.dtsUs + (frame.endUs - frame.ptsUs);
        if (!takesAudio)
            m_videoConfig = frame.config;
    }
    return Read::Frames;
}

void HlsStream::appendPadding(Vector<u8, Pool::Image>& output)
{
    u8 packet[188];
    MpegTsMuxer::writePadding(packet);
    output.append(packet, sizeof(packet));
}

}
