#include "media/hls.h"
#include "platform/entropy.h"

#include <stdlib.h>
#include <stdio.h>
#include <string.h>

namespace mh::media {
namespace {

constexpr usize maxSegments = 128;
constexpr usize maxSegmentBytes = 16 * 1024 * 1024;
constexpr usize maxCachedBytes = 24 * 1024 * 1024;

bool collectPacket(void* context, const u8* bytes, usize count)
{
    auto& output = *static_cast<Vector<u8, Pool::Image>*>(context);
    if (count > maxSegmentBytes - output.size())
        return false;
    output.append(bytes, count);
    return true;
}

bool published(const Vector<u64, Pool::Image>& identities, u64 identity)
{
    usize left = 0;
    usize right = identities.size();
    while (left < right) {
        const usize middle = left + (right - left) / 2;
        if (identities[middle] < identity)
            left = middle + 1;
        else
            right = middle;
    }
    return left < identities.size() && identities[left] == identity;
}

void remember(Vector<u64, Pool::Image>& identities, u64 identity)
{
    usize left = 0;
    usize right = identities.size();
    while (left < right) {
        const usize middle = left + (right - left) / 2;
        if (identities[middle] < identity)
            left = middle + 1;
        else
            right = middle;
    }
    if (left == identities.size() || identities[left] != identity)
        identities.insert(left, identity);
}

void forget(Vector<u64, Pool::Image>& identities, u64 identity)
{
    usize left = 0;
    usize right = identities.size();
    while (left < right) {
        const usize middle = left + (right - left) / 2;
        if (identities[middle] < identity)
            left = middle + 1;
        else
            right = middle;
    }
    if (left < identities.size() && identities[left] == identity)
        identities.remove(left);
}

int compareIdentity(const void* left, const void* right)
{
    const u64 a = *static_cast<const u64*>(left);
    const u64 b = *static_cast<const u64*>(right);
    return (a > b) - (a < b);
}

void prune(Vector<u64, Pool::Image>& identities, const MseSession& session)
{
    Vector<u64, Pool::Image> live;
    for (const auto& buffer : session.buffers) {
        for (const auto& frame : buffer.video.samples)
            live.push(frame.identity);
        for (const auto& frame : buffer.audio.samples)
            live.push(frame.identity);
    }
    if (!live.isEmpty())
        qsort(live.data(), live.size(), sizeof(u64), compareIdentity);
    usize keep = 0;
    for (usize index = 0; index < identities.size(); ++index) {
        if (published(live, identities[index]))
            identities[keep++] = identities[index];
    }
    identities.resize(keep);
}

bool discontinuous(const CodedFrame& previous, const CodedFrame& next)
{
    i64 duration = 0;
    if (__builtin_sub_overflow(previous.endUs, previous.ptsUs, &duration) || duration <= 0 || next.dtsUs <= previous.dtsUs)
        return false;
    return (static_cast<u64>(next.dtsUs) - static_cast<u64>(previous.dtsUs)) / 2 > static_cast<u64>(duration);
}

bool appendText(Vector<u8, Pool::Image>& output, const char* text)
{
    output.append(reinterpret_cast<const u8*>(text), strlen(text));
    return true;
}

}

void HlsCacheBudget::destroy(HlsCacheBudget* budget)
{
    destroyAt(budget);
    memory::deallocate(Pool::Image, budget, sizeof(HlsCacheBudget));
}

void HlsSegmentData::destroy(HlsSegmentData* data)
{
    if (data->m_budget) {
        platform::MutexLocker lock(data->m_budget->mutex);
        data->m_budget->used -= data->m_bytes.size();
    }
    destroyAt(data);
    memory::deallocate(Pool::Image, data, sizeof(HlsSegmentData));
}

Ref<HlsSegmentData> HlsSnapshot::segment(u64 sequence) const
{
    for (const auto& item : m_segments) {
        if (item->sequence() == sequence)
            return item;
    }
    return {};
}

void HlsSnapshot::destroy(HlsSnapshot* snapshot)
{
    destroyAt(snapshot);
    memory::deallocate(Pool::Image, snapshot, sizeof(HlsSnapshot));
}

HlsPlaylist::HlsPlaylist(Ref<MseSession> session, i64 targetDurationUs)
    : m_session(move(session)), m_target(targetDurationUs > 0 ? targetDurationUs : 2000000)
{
    void* budgetStorage = memory::tryAllocate(Pool::Image, sizeof(HlsCacheBudget));
    if (budgetStorage)
        m_budget = Ref<HlsCacheBudget>::adopt(constructAt<HlsCacheBudget>(budgetStorage));
    u8 random[16];
    if (platform::fillRandom(random, sizeof(random))) {
        static constexpr char digits[] = "0123456789abcdef";
        for (usize index = 0; index < sizeof(random); ++index) {
            m_addressToken[index * 2] = digits[random[index] >> 4];
            m_addressToken[index * 2 + 1] = digits[random[index] & 15];
        }
        m_addressReady = true;
    }
}

bool HlsPlaylist::write(const Segment& segment, MseTrackStream* video, MseTrackStream* audio, MpegTsMuxer& mux)
{
    if (!mux.setContinuity(segment.continuity) || !mux.beginSegment())
        return false;
    usize vi = segment.videoBegin;
    usize ai = segment.audioBegin;
    while (vi < segment.videoEnd || ai < segment.audioEnd) {
        while (vi < segment.videoEnd && published(m_publishedFrames, video->samples[vi].identity))
            ++vi;
        while (ai < segment.audioEnd && published(m_publishedFrames, audio->samples[ai].identity))
            ++ai;
        if (vi == segment.videoEnd && ai == segment.audioEnd)
            break;
        const bool takeAudio = ai < segment.audioEnd && (vi == segment.videoEnd
            || audio->samples[ai].dtsUs < video->samples[vi].dtsUs);
        if (takeAudio) {
            if (!mux.append(audio->samples[ai++], true))
                return false;
        } else if (!mux.append(video->samples[vi++], false)) {
            return false;
        }
    }
    return true;
}

bool HlsPlaylist::update()
{
    platform::MutexLocker lock(m_mutex);
    if (!m_session)
        return false;
    platform::MutexLocker sourceLock(m_session->mutex);
    return updateLocked();
}

bool HlsPlaylist::updateLocked()
{
    if (m_session->closed || !m_budget)
        return false;
    auto* video = m_session->track(false);
    auto* audio = m_session->track(true);
    if (!m_session->ended) {
        for (const auto& buffer : m_session->buffers) {
            if (!buffer.audio.configured && !buffer.video.configured)
                return true;
        }
    }
    const u32 videoId = m_session->videoSelection;
    const u32 audioId = m_session->audioSelection;
    const u64 videoRevision = video ? video->revision : 0;
    const u64 audioRevision = audio ? audio->revision : 0;
    if (m_initialized && (videoId != m_videoId || audioId != m_audioId
        || videoRevision != m_videoRevision || audioRevision != m_audioRevision)) {
        prune(m_publishedFrames, *m_session);
        if (m_published) {
            ++m_identity;
            m_published = false;
        }
        m_mediaSequence = 0;
        m_discontinuitySequence = 0;
        bool gap = false;
        for (usize index = 0; index < m_segments.size();) {
            bool affected = videoId != m_videoId || audioId != m_audioId;
            for (u64 frame : m_segments[index].frameIdentities)
                affected = affected || !published(m_publishedFrames, frame);
            if (affected) {
                for (u64 frame : m_segments[index].frameIdentities)
                    forget(m_publishedFrames, frame);
                m_retired.push(move(m_segments[index]));
                m_segments.remove(index);
                gap = true;
            } else {
                if (gap)
                    m_segments[index].discontinuity = true;
                gap = false;
                ++index;
            }
        }
        m_videoIndex = 0;
        m_audioIndex = 0;
        m_discontinuity = m_nextSequence != 0;
        m_ended = false;
    }
    m_initialized = true;
    m_videoId = videoId;
    m_audioId = audioId;
    m_videoRevision = videoRevision;
    m_audioRevision = audioRevision;
    if ((!video || video->samples.isEmpty()) && (!audio || audio->samples.isEmpty())) {
        m_ended = m_session->ended;
        return true;
    }
    while (true) {
        while (video && m_videoIndex < video->samples.size() && published(m_publishedFrames, video->samples[m_videoIndex].identity))
            ++m_videoIndex;
        while (audio && m_audioIndex < audio->samples.size() && published(m_publishedFrames, audio->samples[m_audioIndex].identity))
            ++m_audioIndex;
        const bool videoReady = video && m_videoIndex < video->samples.size();
        const bool audioReady = audio && m_audioIndex < audio->samples.size();
        if (!videoReady && !audioReady)
            break;
        if (!m_session->ended && ((video && !videoReady) || (audio && !audioReady)))
            break;
        auto* activeVideo = videoReady ? video : nullptr;
        auto* activeAudio = audioReady ? audio : nullptr;
        if (activeVideo && !activeVideo->samples[m_videoIndex].keyframe)
            return false;
        i64 start = activeVideo ? activeVideo->samples[m_videoIndex].dtsUs : activeAudio->samples[m_audioIndex].dtsUs;
        if (activeVideo && activeAudio && m_audioIndex && m_audioIndex < activeAudio->samples.size()
            && activeAudio->samples[m_audioIndex].dtsUs <= start
            && discontinuous(activeAudio->samples[m_audioIndex - 1], activeAudio->samples[m_audioIndex]))
            m_discontinuity = true;
        usize vEnd = activeVideo ? m_videoIndex + 1 : m_videoIndex;
        usize aEnd = m_audioIndex;
        bool boundary = false;
        bool nextDiscontinuity = false;
        i64 boundaryTime = 0;
        if (activeVideo) {
            for (; vEnd < activeVideo->samples.size(); ++vEnd) {
                const auto& frame = activeVideo->samples[vEnd];
                if (published(m_publishedFrames, frame.identity))
                    continue;
                const bool gap = discontinuous(activeVideo->samples[vEnd - 1], frame);
                if (frame.keyframe && (gap || (frame.dtsUs >= start && static_cast<u64>(frame.dtsUs) - static_cast<u64>(start) >= static_cast<u64>(m_target)))) {
                    nextDiscontinuity = gap;
                    boundaryTime = frame.dtsUs;
                    boundary = true;
                    break;
                }
            }
        } else {
            for (aEnd = m_audioIndex + 1; aEnd < activeAudio->samples.size(); ++aEnd) {
                const auto& frame = activeAudio->samples[aEnd];
                if (published(m_publishedFrames, frame.identity))
                    continue;
                const bool gap = discontinuous(activeAudio->samples[aEnd - 1], frame);
                if (gap || (frame.dtsUs >= start && static_cast<u64>(frame.dtsUs) - static_cast<u64>(start) >= static_cast<u64>(m_target))) {
                    nextDiscontinuity = gap;
                    boundaryTime = frame.dtsUs;
                    boundary = true;
                    break;
                }
            }
        }
        if (!boundary && !m_session->ended)
            break;
        if (activeAudio && activeVideo) {
            if (boundary) {
                while (aEnd < activeAudio->samples.size() && activeAudio->samples[aEnd].dtsUs < boundaryTime) {
                    if (aEnd > m_audioIndex && discontinuous(activeAudio->samples[aEnd - 1], activeAudio->samples[aEnd])) {
                        nextDiscontinuity = true;
                        break;
                    }
                    ++aEnd;
                }
                if (aEnd > m_audioIndex && aEnd < activeAudio->samples.size()
                    && activeAudio->samples[aEnd].dtsUs <= boundaryTime
                    && discontinuous(activeAudio->samples[aEnd - 1], activeAudio->samples[aEnd]))
                    nextDiscontinuity = true;
                if (aEnd == activeAudio->samples.size()) {
                    if (!m_session->ended)
                        break;
                    nextDiscontinuity = true;
                }
            } else {
                const auto& lastVideo = activeVideo->samples.last();
                i64 duration = 0;
                i64 end = 0;
                if (__builtin_sub_overflow(lastVideo.endUs, lastVideo.ptsUs, &duration)
                    || __builtin_add_overflow(lastVideo.dtsUs, duration, &end))
                    return false;
                while (aEnd < activeAudio->samples.size() && activeAudio->samples[aEnd].dtsUs < end)
                    ++aEnd;
            }
        }
        if (!boundary) {
            if (activeVideo)
                vEnd = activeVideo->samples.size();
            if (activeAudio && !activeVideo)
                aEnd = activeAudio->samples.size();
        }
        Segment segment;
        segment.sequence = m_nextSequence;
        segment.startDts = start;
        segment.videoBegin = m_videoIndex;
        segment.videoEnd = vEnd;
        segment.audioBegin = m_audioIndex;
        segment.audioEnd = aEnd;
        segment.video = activeVideo;
        segment.audio = activeAudio;
        segment.discontinuity = m_discontinuity || (m_hasPreviousTracks
            && (m_previousVideo != segment.video || m_previousAudio != segment.audio));
        segment.continuity = m_continuity;
        i64 last = -__INT64_MAX__;
        if (activeVideo) {
            for (usize i = m_videoIndex; i < vEnd; ++i) {
                if (!published(m_publishedFrames, activeVideo->samples[i].identity))
                    last = max(last, activeVideo->samples[i].endUs);
            }
        }
        if (activeAudio) {
            for (usize i = m_audioIndex; i < aEnd; ++i) {
                if (!published(m_publishedFrames, activeAudio->samples[i].identity))
                    last = max(last, activeAudio->samples[i].endUs);
            }
        }
        const i64 presentationStart = activeVideo ? activeVideo->samples[m_videoIndex].ptsUs : activeAudio->samples[m_audioIndex].ptsUs;
        const i64 presentationEnd = boundary && !nextDiscontinuity
            ? (activeVideo ? activeVideo->samples[vEnd].ptsUs : activeAudio->samples[aEnd].ptsUs) : last;
        if (presentationEnd <= presentationStart || __builtin_sub_overflow(presentationEnd, presentationStart, &segment.duration))
            return false;
        void* storage = memory::tryAllocate(Pool::Image, sizeof(HlsSegmentData));
        if (!storage)
            return false;
        segment.data = Ref<HlsSegmentData>::adopt(constructAt<HlsSegmentData>(storage));
        segment.data->m_sequence = segment.sequence;
        MpegTsMuxer mux(activeVideo, activeAudio, collectPacket, &segment.data->m_bytes);
        if (!write(segment, activeVideo, activeAudio, mux))
            return false;
        const usize size = segment.data->m_bytes.size();
        auto hasRoom = [&]() {
            platform::MutexLocker lock(m_budget->mutex);
            return size <= maxCachedBytes - m_budget->used;
        };
        while (!hasRoom() && !m_retired.isEmpty())
            m_retired.remove(0);
        while (!hasRoom() && !m_segments.isEmpty()) {
            if (m_segments[0].discontinuity)
                ++m_discontinuitySequence;
            m_segments.remove(0);
            ++m_mediaSequence;
        }
        {
            platform::MutexLocker lock(m_budget->mutex);
            if (size > maxCachedBytes - m_budget->used)
                return false;
            m_budget->used += size;
            segment.data->m_budget = m_budget;
        }
        if (activeVideo) {
            for (usize index = m_videoIndex; index < vEnd; ++index) {
                const u64 identity = activeVideo->samples[index].identity;
                if (!published(m_publishedFrames, identity)) {
                    segment.frameIdentities.push(identity);
                    remember(m_publishedFrames, identity);
                }
            }
        }
        if (activeAudio) {
            for (usize index = m_audioIndex; index < aEnd; ++index) {
                const u64 identity = activeAudio->samples[index].identity;
                if (!published(m_publishedFrames, identity)) {
                    segment.frameIdentities.push(identity);
                    remember(m_publishedFrames, identity);
                }
            }
        }
        m_continuity = mux.continuity();
        usize position = 0;
        while (position < m_segments.size() && m_segments[position].startDts <= segment.startDts)
            ++position;
        if (position < m_segments.size())
            m_segments[position].discontinuity = true;
        m_segments.insert(position, move(segment));
        m_discontinuity = nextDiscontinuity;
        m_hasPreviousTracks = true;
        m_previousVideo = segment.video;
        m_previousAudio = segment.audio;
        ++m_nextSequence;
        m_videoIndex = vEnd;
        m_audioIndex = aEnd;
        i64 seconds = m_segments[position].duration / 1000000 + (m_segments[position].duration % 1000000 != 0);
        if (seconds > m_targetDuration) {
            if (m_published) {
                ++m_identity;
                m_published = false;
                m_mediaSequence = 0;
                m_discontinuitySequence = 0;
            }
            m_targetDuration = seconds;
        }
        while (m_retired.size() + m_segments.size() > maxSegments) {
            if (!m_retired.isEmpty()) {
                m_retired.remove(0);
            } else {
                if (m_segments[0].discontinuity)
                    ++m_discontinuitySequence;
                m_segments.remove(0);
                ++m_mediaSequence;
            }
        }
        if (!boundary && !m_session->ended)
            break;
    }
    m_ended = m_session->ended && (!video || m_videoIndex == video->samples.size())
        && (!audio || m_audioIndex == audio->samples.size());
    return true;
}

bool HlsPlaylist::playlist(Vector<u8, Pool::Image>& output)
{
    u64 identity = 0;
    if (!playlist(output, identity) || identity) {
        output.clear();
        return false;
    }
    return true;
}

bool HlsPlaylist::playlist(Vector<u8, Pool::Image>& output, u64& identity)
{
    platform::MutexLocker lock(m_mutex);
    if (!m_session)
        return false;
    platform::MutexLocker sourceLock(m_session->mutex);
    if (!updateLocked())
        return false;
    formatLocked(output);
    identity = m_identity;
    m_published = true;
    return true;
}

void HlsPlaylist::formatLocked(Vector<u8, Pool::Image>& output)
{
    output.clear();
    char line[160];
    appendText(output, "#EXTM3U\n#EXT-X-VERSION:3\n");
    snprintf(line, sizeof(line), "#EXT-X-TARGETDURATION:%lld\n#EXT-X-MEDIA-SEQUENCE:%llu\n",
        static_cast<long long>(m_targetDuration), static_cast<unsigned long long>(m_mediaSequence));
    appendText(output, line);
    if (m_discontinuitySequence) {
        snprintf(line, sizeof(line), "#EXT-X-DISCONTINUITY-SEQUENCE:%llu\n", static_cast<unsigned long long>(m_discontinuitySequence));
        appendText(output, line);
    }
    for (const auto& segment : m_segments) {
        if (segment.discontinuity)
            appendText(output, "#EXT-X-DISCONTINUITY\n");
        snprintf(line, sizeof(line), "#EXTINF:%lld.%06lld,\n%llu.ts\n",
            static_cast<long long>(segment.duration / 1000000), static_cast<long long>(segment.duration % 1000000),
            static_cast<unsigned long long>(segment.sequence));
        appendText(output, line);
    }
    if (m_ended)
        appendText(output, "#EXT-X-ENDLIST\n");
}

Ref<HlsSnapshot> HlsPlaylist::snapshot()
{
    platform::MutexLocker lock(m_mutex);
    if (!m_session)
        return {};
    platform::MutexLocker sourceLock(m_session->mutex);
    if (!updateLocked())
        return {};
    void* storage = memory::tryAllocate(Pool::Image, sizeof(HlsSnapshot));
    if (!storage)
        return {};
    auto result = Ref<HlsSnapshot>::adopt(constructAt<HlsSnapshot>(storage));
    result->m_identity = m_identity;
    formatLocked(result->m_playlist);
    for (const auto& entry : m_segments)
        result->m_segments.push(entry.data);
    m_published = true;
    return result;
}

bool HlsPlaylist::address(u64 identity, char* output, usize capacity)
{
    platform::MutexLocker lock(m_mutex);
    if (!m_addressReady || identity > m_identity || !output || !capacity)
        return false;
    int written = snprintf(output, capacity, "/%s/%llu/index.m3u8", m_addressToken,
        static_cast<unsigned long long>(identity));
    if (written < 0 || static_cast<usize>(written) >= capacity) {
        output[0] = 0;
        return false;
    }
    return true;
}

bool HlsPlaylist::segment(u64 sequence, Vector<u8, Pool::Image>& output)
{
    platform::MutexLocker lock(m_mutex);
    if (!m_session)
        return false;
    platform::MutexLocker sourceLock(m_session->mutex);
    if (!updateLocked())
        return false;
    for (const auto& entry : m_retired) {
        if (entry.sequence == sequence) {
            output.clear();
            output.append(entry.data->m_bytes.data(), entry.data->m_bytes.size());
            return true;
        }
    }
    for (const auto& entry : m_segments) {
        if (entry.sequence == sequence) {
            output.clear();
            output.append(entry.data->m_bytes.data(), entry.data->m_bytes.size());
            return true;
        }
    }
    return false;
}

}
