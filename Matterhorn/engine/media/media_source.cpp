#include "media/media_source.h"

#include "platform/clock.h"

#include <math.h>
#include <pthread.h>
#include <string.h>
#ifdef __APPLE__
#include <sys/sysctl.h>
#else
#include <unistd.h>
#endif

namespace mh::media {

namespace {

u16 readBe16(const u8* p)
{
    return static_cast<u16>((static_cast<u16>(p[0]) << 8) | p[1]);
}

u32 readBe32(const u8* p)
{
    return (static_cast<u32>(p[0]) << 24)
        | (static_cast<u32>(p[1]) << 16)
        | (static_cast<u32>(p[2]) << 8)
        | static_cast<u32>(p[3]);
}

u64 readBe64(const u8* p)
{
    return (static_cast<u64>(readBe32(p)) << 32) | readBe32(p + 4);
}




void parseEsdsBox(const u8* body, usize len, MseTrackStream& track)
{

    if (len < 6)
        return;
    for (usize i = 4; i + 2 < len; ++i) {
        if (body[i] == 0x05) {
            usize p = i + 1;
            u32 descLen = 0;
            for (int k = 0; k < 4 && p < len; ++k) {
                u8 b = body[p++];
                descLen = (descLen << 7) | (b & 0x7Fu);
                if ((b & 0x80u) == 0)
                    break;
            }
            if (descLen >= 2 && descLen <= 64 && p + descLen <= len) {
                track.csd0.clear();
                track.csd0.append(body + p, descLen);

                static constexpr u32 kAacSampleRates[16] = {
                    96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050,
                    16000, 12000, 11025, 8000, 7350, 0, 0, 0
                };
                u16 first16 = readBe16(body + p);
                u8 objType = static_cast<u8>((first16 >> 11) & 0x1Fu);
                if (objType != 31) {
                    u8 freqIdx = static_cast<u8>((first16 >> 7) & 0x0Fu);
                    u8 chanCfg = static_cast<u8>((first16 >> 3) & 0x0Fu);
                    if (freqIdx < 13 && kAacSampleRates[freqIdx] > 0)
                        track.sampleRate = kAacSampleRates[freqIdx];
                    if (chanCfg >= 1 && chanCfg <= 8)
                        track.channelCount = chanCfg;
                }
                return;
            }
        }
    }
}

void parseStsdBox(const u8* body, usize len, bool isAudio, MseTrackStream& track)
{
    if (len < 16)
        return;
    u32 count = readBe32(body + 4);
    if (count == 0)
        return;
    usize pos = 8;
    if (pos + 8 > len)
        return;
    u32 entrySize = readBe32(body + pos);
    const u8* fourcc = body + pos + 4;
    if (entrySize < 16 || entrySize > len - pos)
        return;

    const u8* entryBody = body + pos + 8;
    usize entryBodyLen = entrySize - 8;

    if (!isAudio) {
        if (entryBodyLen < 78)
            return;
        u16 w = readBe16(entryBody + 24);
        u16 h = readBe16(entryBody + 26);
        if (w > 0) track.width = w;
        if (h > 0) track.height = h;

        if (memcmp(fourcc, "avc1", 4) == 0 || memcmp(fourcc, "avc3", 4) == 0)
            strcpy(track.codecMime, "video/avc");
        else if (memcmp(fourcc, "hev1", 4) == 0 || memcmp(fourcc, "hvc1", 4) == 0)
            strcpy(track.codecMime, "video/hevc");
        else if (memcmp(fourcc, "vp09", 4) == 0)
            strcpy(track.codecMime, "video/x-vnd.on2.vp9");
        else if (memcmp(fourcc, "vp08", 4) == 0)
            strcpy(track.codecMime, "video/x-vnd.on2.vp8");
        else if (memcmp(fourcc, "av01", 4) == 0)
            strcpy(track.codecMime, "video/av01");

        usize childPos = 78;
        while (childPos + 8 <= entryBodyLen) {
            u32 cSize = readBe32(entryBody + childPos);
            const u8* cType = entryBody + childPos + 4;
            if (cSize < 8 || cSize > entryBodyLen - childPos)
                break;
            const u8* cBody = entryBody + childPos + 8;
            usize cBodyLen = cSize - 8;

            if (memcmp(cType, "avcC", 4) == 0 && cBodyLen >= 7) {
                track.codecPrivate.append(cBody, cBodyLen);
                track.nalLengthSize = static_cast<u8>((cBody[4] & 0x03u) + 1u);
                u8 numSps = static_cast<u8>(cBody[5] & 0x1Fu);
                usize q = 6;
                track.csd0.clear();
                static constexpr u8 kStartCode[4] = { 0, 0, 0, 1 };
                for (u8 s = 0; s < numSps && q + 2 <= cBodyLen; ++s) {
                    u16 sLen = readBe16(cBody + q);
                    q += 2;
                    if (q + sLen > cBodyLen) break;
                    track.csd0.append(kStartCode, 4);
                    track.csd0.append(cBody + q, sLen);
                    q += sLen;
                }
                track.csd1.clear();
                if (q < cBodyLen) {
                    u8 numPps = cBody[q++];
                    for (u8 p = 0; p < numPps && q + 2 <= cBodyLen; ++p) {
                        u16 pLen = readBe16(cBody + q);
                        q += 2;
                        if (q + pLen > cBodyLen) break;
                        track.csd1.append(kStartCode, 4);
                        track.csd1.append(cBody + q, pLen);
                        q += pLen;
                    }
                }
            } else if (memcmp(cType, "hvcC", 4) == 0 && cBodyLen >= 23) {
                track.codecPrivate.append(cBody, cBodyLen);
                track.nalLengthSize = static_cast<u8>((cBody[21] & 0x03u) + 1u);
                u8 numArrays = cBody[22];
                usize q = 23;
                track.csd0.clear();
                static constexpr u8 kStartCode[4] = { 0, 0, 0, 1 };
                for (u8 a = 0; a < numArrays && q + 3 <= cBodyLen; ++a) {
                    q += 1;
                    u16 numNalus = readBe16(cBody + q);
                    q += 2;
                    for (u16 n = 0; n < numNalus && q + 2 <= cBodyLen; ++n) {
                        u16 nLen = readBe16(cBody + q);
                        q += 2;
                        if (q + nLen > cBodyLen) break;
                        track.csd0.append(kStartCode, 4);
                        track.csd0.append(cBody + q, nLen);
                        q += nLen;
                    }
                }
            }
            childPos += cSize;
        }
        if (track.codecMime[0] != '\0') {
            track.configured = true;
        }
    } else {
        if (entryBodyLen < 28)
            return;
        u16 ch = readBe16(entryBody + 16);
        u32 sr = readBe32(entryBody + 24) >> 16;
        if (ch > 0) track.channelCount = ch;
        if (sr > 0) track.sampleRate = sr;

        if (memcmp(fourcc, "mp4a", 4) == 0)
            strcpy(track.codecMime, "audio/mp4a-latm");
        else if (memcmp(fourcc, "Opus", 4) == 0 || memcmp(fourcc, "opus", 4) == 0)
            strcpy(track.codecMime, "audio/opus");

        usize childPos = 28;
        while (childPos + 8 <= entryBodyLen) {
            u32 cSize = readBe32(entryBody + childPos);
            const u8* cType = entryBody + childPos + 4;
            if (cSize < 8 || cSize > entryBodyLen - childPos)
                break;
            if (memcmp(cType, "esds", 4) == 0)
                parseEsdsBox(entryBody + childPos + 8, cSize - 8, track);
            childPos += cSize;
        }
        if (track.codecMime[0] != '\0') {
            track.configured = true;
        }
    }
}

bool timestampMicroseconds(i64 ticks, u32 timescale, i64 offset, i64& result)
{
    constexpr i64 units = 1000000;
    const i64 scale = timescale;
    const i64 whole = ticks / scale;
    constexpr i64 maximum = 0x7fffffffffffffffll;
    constexpr i64 minimum = -maximum - 1;
    if (whole < minimum / units || whole > maximum / units)
        return false;
    const i64 fraction = (ticks % scale) * units / scale;
    result = whole * units;
    return !__builtin_add_overflow(result, fraction, &result)
        && !__builtin_add_overflow(result, offset, &result);
}

constexpr usize maxPending = 24u << 20;
constexpr u64 minimumQuota = 16u << 20;
constexpr u64 maximumQuota = 48u << 20;

usize deviceQuota()
{
    u64 memory = 0;
#ifdef __APPLE__
    int name[] = { CTL_HW, HW_MEMSIZE };
    size_t size = sizeof(memory);
    sysctl(name, 2, &memory, &size, nullptr, 0);
#else
    memory = static_cast<u64>(sysconf(_SC_PHYS_PAGES)) * static_cast<u64>(sysconf(_SC_PAGESIZE));
#endif
    const u64 share = memory / 20;
    return static_cast<usize>(share < minimumQuota ? minimumQuota : share > maximumQuota ? maximumQuota : share);
}

const usize quota = deviceQuota();
const usize parsingLimit = quota + quota / 4;
constexpr u64 shortageTime = 60000;
constexpr i64 playedTime = 30 * 1000000;
constexpr i64 shortagePlayedTime = 3 * 1000000;
constexpr i64 upcomingTime = 500000;
constexpr i64 approachTime = 10 * 1000000;
u64 shortageEnd = 0;
constexpr usize maxSessions = 32;
constexpr i64 infinity = 0x7fffffffffffffffll;
pthread_mutex_t registryMutex = PTHREAD_MUTEX_INITIALIZER;
MseSession* sessions[maxSessions] {};
u32 nextSession = 1;

struct Box {
    const u8* data;
    usize size;
    usize header;
    bool is(const char* type) const { return memcmp(data + 4, type, 4) == 0; }
    const u8* body() const { return data + header; }
    usize length() const { return size - header; }
};

enum class BoxStatus { Complete, Pending, Invalid };

BoxStatus readBox(const u8* bytes, usize length, Box& box)
{
    if (length < 8)
        return BoxStatus::Pending;
    u64 size = readBe32(bytes);
    usize header = 8;
    if (size == 1) {
        if (length < 16)
            return BoxStatus::Pending;
        size = readBe64(bytes + 8);
        header = 16;
    }
    if (size < header || size > maxPending)
        return BoxStatus::Invalid;
    if (size > length)
        return BoxStatus::Pending;
    box = { bytes, static_cast<usize>(size), header };
    return BoxStatus::Complete;
}

bool child(const Box& parent, const char* type, Box& result)
{
    for (usize pos = 0; pos < parent.length();) {
        Box box {};
        if (readBox(parent.body() + pos, parent.length() - pos, box) != BoxStatus::Complete)
            return false;
        if (box.is(type)) {
            result = box;
            return true;
        }
        pos += box.size;
    }
    return false;
}

bool toTime(double seconds, i64& result)
{
    const double value = seconds * 1000000.0;
    if (!(value > -0x1p63 && value < 0x1p63))
        return false;
    result = static_cast<i64>(round(value));
    return true;
}

double seconds(i64 ticks) { return static_cast<double>(ticks) / 1000000.0; }

MseSourceBuffer* getBuffer(MseSession& session, u32 id)
{
    if (!session.closed) {
        for (auto& buffer : session.buffers) {
            if (buffer.id == id)
                return &buffer;
        }
    }
    return nullptr;
}

usize usage(const MseSession& session)
{
    usize bytes = 0;
    for (const auto& buffer : session.buffers)
        bytes += buffer.pending.size() + buffer.reserved + buffer.audio.queuedBytes + buffer.video.queuedBytes;
    return bytes;
}

void updateConfiguration(MseTrackStream& track, MseTrackStream&& config, u64 generation)
{
    config.samples = move(track.samples);
    config.queuedBytes = track.queuedBytes;
    config.highestEnd = track.highestEnd;
    config.presentationLead = track.presentationLead;
    config.revision = track.revision;
    if (config.configured) {
        auto decoder = Ref<MseDecoderConfig>::adopt(constructAt<MseDecoderConfig>(
            memory::allocate(Pool::Image, sizeof(MseDecoderConfig))));
        decoder->generation = generation;
        memcpy(decoder->codecMime, config.codecMime, sizeof(config.codecMime));
        decoder->width = config.width;
        decoder->height = config.height;
        decoder->sampleRate = config.sampleRate;
        decoder->channelCount = config.channelCount;
        decoder->nalLengthSize = config.nalLengthSize;
        decoder->csd0 = move(config.csd0);
        decoder->csd1 = move(config.csd1);
        decoder->codecPrivate = move(config.codecPrivate);
        config.config = move(decoder);
    }
    track = move(config);
}

bool readEditOffset(const Box& track, const Box& movie, u32 scale, i64& offset)
{
    Box edts {}, elst {}, mvhd {};
    if (!child(track, "edts", edts) || !child(edts, "elst", elst))
        return true;
    if (elst.length() < 8 || elst.body()[0] > 1)
        return false;
    const bool wide = elst.body()[0] == 1;
    const usize width = wide ? 20 : 12;
    const u32 count = readBe32(elst.body() + 4);
    if (!count || count > 2 || elst.length() < 8 + count * width)
        return false;
    i64 empty = 0;
    for (u32 index = 0; index < count; ++index) {
        const u8* entry = elst.body() + 8 + index * width;
        const i64 media = wide ? static_cast<i64>(readBe64(entry + 8)) : static_cast<i32>(readBe32(entry + 4));
        if (readBe32(entry + width - 4) != 0x10000)
            return false;
        if (media >= 0 && index + 1 == count)
            return timestampMicroseconds(-media, scale, empty, offset);
        if (media != -1 || index || count != 2 || !child(movie, "mvhd", mvhd) || mvhd.length() < 20)
            return false;
        const usize position = mvhd.body()[0] == 1 ? 20 : 12;
        if (mvhd.length() < position + 4)
            return false;
        const u32 movieScale = readBe32(mvhd.body() + position);
        const u64 duration = wide ? readBe64(entry) : readBe32(entry);
        if (!movieScale || duration > static_cast<u64>(infinity)
            || !timestampMicroseconds(static_cast<i64>(duration), movieScale, 0, empty))
            return false;
    }
    return false;
}

bool initSegment(MseSession& session, MseSourceBuffer& buffer, const Box& movie)
{
    Box mvex {};
    if (!child(movie, "mvex", mvex))
        return false;
    MseTrackStream video;
    MseTrackStream audio;
    for (usize pos = 0; pos < movie.length();) {
        Box box {};
        if (readBox(movie.body() + pos, movie.length() - pos, box) != BoxStatus::Complete)
            return false;
        pos += box.size;
        if (!box.is("trak"))
            continue;
        Box tkhd {}, media {}, handler {}, mdhd {}, minf {}, stbl {}, stsd {};
        if (!child(box, "tkhd", tkhd) || !child(box, "mdia", media) || !child(media, "hdlr", handler)
            || handler.length() < 12)
            return false;
        const bool isAudio = !memcmp(handler.body() + 8, "soun", 4);
        if (!isAudio && memcmp(handler.body() + 8, "vide", 4))
            return false;
        if ((!isAudio && buffer.audioOnly) || !child(media, "mdhd", mdhd) || !child(media, "minf", minf)
            || !child(minf, "stbl", stbl) || !child(stbl, "stsd", stsd) || tkhd.length() < 20 || mdhd.length() < 20)
            return false;
        const usize idOffset = tkhd.body()[0] == 1 ? 20 : 12;
        const usize scaleOffset = mdhd.body()[0] == 1 ? 20 : 12;
        if (tkhd.body()[0] > 1 || mdhd.body()[0] > 1 || tkhd.length() < idOffset + 4 || mdhd.length() < scaleOffset + 4)
            return false;
        auto& track = isAudio ? audio : video;
        if (track.trackId)
            return false;
        track.trackId = readBe32(tkhd.body() + idOffset);
        track.timescale = readBe32(mdhd.body() + scaleOffset);
        if (!track.trackId || !track.timescale)
            return false;
        parseStsdBox(stsd.body(), stsd.length(), isAudio, track);
        if (!track.configured || ((isAudio || !strcmp(track.codecMime, "video/avc")
            || !strcmp(track.codecMime, "video/hevc")) && track.csd0.isEmpty()))
            return false;
        if (!readEditOffset(box, movie, track.timescale, track.editUs))
            return false;
    }
    if ((!audio.configured && !video.configured) || (audio.trackId && audio.trackId == video.trackId))
        return false;
    if ((buffer.audio.configured || buffer.video.configured)
        && (buffer.audio.configured != audio.configured || buffer.video.configured != video.configured))
        return false;
    for (usize pos = 0; pos < mvex.length();) {
        Box box {};
        if (readBox(mvex.body() + pos, mvex.length() - pos, box) != BoxStatus::Complete)
            return false;
        pos += box.size;
        if (!box.is("trex"))
            continue;
        if (box.length() < 24)
            return false;
        const u32 id = readBe32(box.body() + 4);
        auto* track = id == audio.trackId ? &audio : id == video.trackId ? &video : nullptr;
        if (track) {
            track->defaultSampleDuration = readBe32(box.body() + 12);
            track->defaultSampleSize = readBe32(box.body() + 16);
            track->defaultSampleFlags = readBe32(box.body() + 20);
        }
    }
    auto sameCodec = [](const MseTrackStream& previous, const MseTrackStream& next) {
        return !previous.configured || !strcmp(previous.codecMime, next.codecMime);
    };
    if (!sameCodec(buffer.audio, audio) || !sameCodec(buffer.video, video))
        return false;
    updateConfiguration(buffer.audio, move(audio), ++session.configuration);
    updateConfiguration(buffer.video, move(video), ++session.configuration);
    session.refreshSelection();
    if (isnan(session.durationSec)) {
        Box mvhd {};
        session.durationSec = __builtin_inf();
        if (child(movie, "mvhd", mvhd) && mvhd.length() >= 20) {
            const bool wide = mvhd.body()[0] == 1;
            if (mvhd.length() >= (wide ? 32u : 20u)) {
                const u32 scale = readBe32(mvhd.body() + (wide ? 20 : 12));
                const u64 duration = wide ? readBe64(mvhd.body() + 24) : readBe32(mvhd.body() + 16);
                if (scale && duration && duration != (wide ? ~0ull : 0xffffffffull))
                    session.durationSec = static_cast<double>(duration) / scale;
            }
        }
    }
    return true;
}

}

namespace {

struct ByteRange { usize start; usize end; };

MseResult parseFragment(const u8* chunk, usize chunkLen, usize moofOffset, const Box& moof,
    const MseSourceBuffer& buffer, const Vector<ByteRange>& payloads, usize& budget,
    CodedFrames& video, CodedFrames& audio)
{
    const u8* moofBody = moof.body();
    const usize moofBodyLen = moof.length();
    const usize fallbackMdatPayload = payloads[0].start;
    u64 moofBase = 0;
    if (__builtin_add_overflow(buffer.parsedBytes, static_cast<u64>(moofOffset), &moofBase))
        return MseResult::Invalid;
    bool hasTracks = false;
    usize p = 0;
    while (p < moofBodyLen) {
        if (moofBodyLen - p < 8)
            return MseResult::Invalid;
        u32 bSize = readBe32(moofBody + p);
        const u8* bType = moofBody + p + 4;
        if (bSize < 8 || bSize > moofBodyLen - p)
            return MseResult::Invalid;

        if (memcmp(bType, "traf", 4) == 0) {
            const u8* traf = moofBody + p + 8;
            usize trafLen = bSize - 8;
            Box header {};
            Box trafBox { moofBody + p, bSize, 8 };
            if (!child(trafBox, "tfhd", header) || header.length() < 8)
                return MseResult::Invalid;
            const u32 trackId = readBe32(header.body() + 4);
            const bool isAudio = trackId == buffer.audio.trackId;
            const auto& track = isAudio ? buffer.audio : buffer.video;
            if (!track.configured || track.trackId != trackId || !child(trafBox, "tfdt", header))
                return MseResult::Invalid;
            auto& frames = isAudio ? audio : video;
            auto defDur = track.defaultSampleDuration;
            auto defSize = track.defaultSampleSize;
            auto defFlags = track.defaultSampleFlags;
            u64 baseDataOffset = moofBase;
            u64 decodeTime = 0;
            usize tp = 0;
            usize runningDataPos = fallbackMdatPayload;
            hasTracks = true;

            while (tp < trafLen) {
                if (trafLen - tp < 8)
                    return MseResult::Invalid;
                u32 tSize = readBe32(traf + tp);
                const u8* tType = traf + tp + 4;
                if (tSize < 8 || tSize > trafLen - tp)
                    return MseResult::Invalid;
                const u8* tb = traf + tp + 8;
                usize tbLen = tSize - 8;

                if (memcmp(tType, "tfhd", 4) == 0) {
                    if (tbLen < 8)
                        return MseResult::Invalid;
                    u32 flags = (static_cast<u32>(tb[1]) << 16) | (static_cast<u32>(tb[2]) << 8) | tb[3];
                    const usize words = ((flags & 0x000001u) ? 2 : 0) + ((flags & 0x000002u) != 0)
                        + ((flags & 0x000008u) != 0) + ((flags & 0x000010u) != 0) + ((flags & 0x000020u) != 0);
                    if (tbLen < 8 + words * 4)
                        return MseResult::Invalid;
                    usize q = 8;
                    if (flags & 0x000001u) {
                        if (__builtin_add_overflow(buffer.fileOrigin, readBe64(tb + q), &baseDataOffset))
                            return MseResult::Invalid;
                        q += 8;
                    } else {
                        baseDataOffset = moofBase;
                    }
                    if (flags & 0x000002u) q += 4;
                    if ((flags & 0x000008u) && q + 4 <= tbLen) { defDur = readBe32(tb + q); q += 4; }
                    if ((flags & 0x000010u) && q + 4 <= tbLen) { defSize = readBe32(tb + q); q += 4; }
                    if ((flags & 0x000020u) && q + 4 <= tbLen) { defFlags = readBe32(tb + q); q += 4; }
                } else if (memcmp(tType, "tfdt", 4) == 0) {
                    if (tbLen < 8 || tb[0] > 1 || (tb[0] == 1 && tbLen < 12))
                        return MseResult::Invalid;
                    decodeTime = tb[0] == 1 ? readBe64(tb + 4) : readBe32(tb + 4);
                } else if (memcmp(tType, "trun", 4) == 0) {
                    if (tbLen < 8 || tb[0] > 1)
                        return MseResult::Invalid;
                    u8 ver = tb[0];
                    u32 flags = (static_cast<u32>(tb[1]) << 16) | (static_cast<u32>(tb[2]) << 8) | tb[3];
                    u32 sampleCount = readBe32(tb + 4);
                    usize q = 8;
                    if (flags & 0x001u) {
                        if (q + 4 > tbLen)
                            return MseResult::Invalid;
                        const i32 relative = static_cast<i32>(readBe32(tb + q));
                        q += 4;
                        i64 absolute = 0;
                        if (baseDataOffset > 0x7fffffffffffffffull
                            || __builtin_add_overflow(static_cast<i64>(baseDataOffset), static_cast<i64>(relative), &absolute)
                            || absolute < 0 || static_cast<u64>(absolute) < buffer.parsedBytes)
                            return MseResult::Invalid;
                        const u64 local = static_cast<u64>(absolute) - buffer.parsedBytes;
                        if (local < fallbackMdatPayload || local > maxPending)
                            return MseResult::Invalid;
                        runningDataPos = static_cast<usize>(local);
                    }
                    u32 firstSampleFlags = defFlags;
                    bool hasFirstFlags = (flags & 0x004u) != 0;
                    if (hasFirstFlags) {
                        if (q + 4 > tbLen)
                            return MseResult::Invalid;
                        firstSampleFlags = readBe32(tb + q);
                        q += 4;
                    }

                    u32 ts = track.timescale ? track.timescale : 1000u;

                    const usize fields = ((flags & 0x100u) != 0) + ((flags & 0x200u) != 0)
                        + ((flags & 0x400u) != 0) + ((flags & 0x800u) != 0);
                    if (sampleCount > 65536 || static_cast<usize>(sampleCount) * fields * 4 > tbLen - q)
                        return MseResult::Invalid;
                    if (!fields && !defSize) {
                        if (__builtin_add_overflow(decodeTime, static_cast<u64>(sampleCount) * defDur, &decodeTime))
                            return MseResult::Invalid;
                        tp += tSize;
                        continue;
                    }
                    for (u32 s = 0; s < sampleCount; ++s) {
                        u32 sDur = defDur;
                        u32 sSize = defSize;
                        u32 sFlags = (s == 0 && hasFirstFlags) ? firstSampleFlags : defFlags;
                        i64 sCto = 0;

                        if ((flags & 0x100u) && q + 4 <= tbLen) { sDur = readBe32(tb + q); q += 4; }
                        if ((flags & 0x200u) && q + 4 <= tbLen) { sSize = readBe32(tb + q); q += 4; }
                        if ((flags & 0x400u) && q + 4 <= tbLen) { sFlags = readBe32(tb + q); q += 4; }
                        if ((flags & 0x800u) && q + 4 <= tbLen) {
                            u32 rawCto = readBe32(tb + q);
                            sCto = (ver == 0) ? static_cast<i64>(rawCto) : static_cast<i64>(static_cast<i32>(rawCto));
                            q += 4;
                        }

                        if (sSize && sDur) {
                            if (runningDataPos > chunkLen)
                                return MseResult::Pending;
                            const ByteRange* payload = nullptr;
                            for (const auto& range : payloads) {
                                if (runningDataPos >= range.start && runningDataPos < range.end) {
                                    payload = &range;
                                    break;
                                }
                            }
                            if (!payload)
                                return runningDataPos == chunkLen ? MseResult::Pending : MseResult::Invalid;
                            if (sSize > payload->end - runningDataPos)
                                return MseResult::Invalid;
                            i64 ptsTicks = 0;
                            i64 endTicks = 0;
                            CodedFrame frame;
                            if (decodeTime > static_cast<u64>(infinity)
                                || __builtin_add_overflow(static_cast<i64>(decodeTime), sCto, &ptsTicks)
                                || __builtin_add_overflow(ptsTicks, static_cast<i64>(sDur), &endTicks)
                                || !timestampMicroseconds(static_cast<i64>(decodeTime), ts, track.editUs, frame.dtsUs)
                                || !timestampMicroseconds(ptsTicks, ts, track.editUs, frame.ptsUs)
                                || !timestampMicroseconds(endTicks, ts, track.editUs, frame.endUs))
                                return MseResult::Invalid;
                            if (frame.endUs <= frame.ptsUs)
                                return MseResult::Invalid;
                            frame.keyframe = isAudio || !(sFlags & 0x10000u);
                            const usize charge = sizeof(CodedFrame) + sSize;
                            if (charge > budget)
                                return MseResult::Quota;
                            budget -= charge;
                            frame.bytes.append(chunk + runningDataPos, sSize);
                            frame.config = track.config;
                            if (!isAudio && (!strcmp(track.codecMime, "video/avc") || !strcmp(track.codecMime, "video/hevc"))) {
                                usize written = 0;
                                if (!writeAnnexB(frame, track.nalLengthSize, nullptr, quota, written))
                                    return MseResult::Invalid;
                            }
                            frames.push(move(frame));
                        } else if (sSize) {
                            return MseResult::Invalid;
                        }
                        runningDataPos += sSize;
                        if (__builtin_add_overflow(decodeTime, static_cast<u64>(sDur), &decodeTime))
                            return MseResult::Invalid;
                    }
                }
                tp += tSize;
            }
        }
        p += bSize;
    }
    return hasTracks ? MseResult::Ok : MseResult::Invalid;
}

void intersect(BufferedRanges& result, const BufferedRanges& other)
{
    BufferedRanges intersection;
    usize a = 0, b = 0;
    while (a < result.size() && b < other.size()) {
        const i64 start = max(result[a].start, other[b].start);
        const i64 end = min(result[a].end, other[b].end);
        if (start < end)
            intersection.push({ start, end });
        if (result[a].end < other[b].end)
            ++a;
        else
            ++b;
    }
    result = move(intersection);
}

bool shift(CodedFrame& frame, i64 offset)
{
    return !__builtin_add_overflow(frame.dtsUs, offset, &frame.dtsUs)
        && !__builtin_add_overflow(frame.ptsUs, offset, &frame.ptsUs)
        && !__builtin_add_overflow(frame.endUs, offset, &frame.endUs);
}

MseResult processFrames(MseSession& session, MseSourceBuffer& buffer, CodedFrames& video, CodedFrames& audio, i64 start, i64 end)
{
    usize v = 0, a = 0;
    while (v < video.size() || a < audio.size()) {
        const bool isAudio = v == video.size() || (a < audio.size() && audio[a].dtsUs <= video[v].dtsUs);
        auto& frame = isAudio ? audio[a++] : video[v++];
        auto& track = isAudio ? buffer.audio : buffer.video;
        const i64 rawDts = frame.dtsUs;
        const i64 rawPts = frame.ptsUs;
        const i64 rawEnd = frame.endUs;
        if (buffer.hasGroupStart) {
            if (__builtin_sub_overflow(buffer.groupStart, rawPts, &buffer.offset))
                return MseResult::Invalid;
            buffer.offsetSeconds = seconds(buffer.offset);
            buffer.groupEnd = buffer.groupStart;
            buffer.hasGroupStart = false;
        }
        if (!shift(frame, buffer.offset))
            return MseResult::Invalid;
        i64 delta = 0;
        if (track.hasLastDecode && (__builtin_sub_overflow(frame.dtsUs, track.lastDecode, &delta)
                || delta < 0 || delta - track.lastDuration > track.lastDuration)) {
            buffer.audio.reset();
            buffer.video.reset();
            if (buffer.sequence) {
                if (__builtin_sub_overflow(buffer.groupEnd, rawPts, &buffer.offset))
                    return MseResult::Invalid;
                buffer.offsetSeconds = seconds(buffer.offset);
                frame.dtsUs = rawDts;
                frame.ptsUs = rawPts;
                frame.endUs = rawEnd;
                if (!shift(frame, buffer.offset))
                    return MseResult::Invalid;
            } else {
                buffer.groupEnd = frame.ptsUs;
            }
        }
        if (frame.ptsUs < start || frame.endUs > end) {
            track.needKeyframe = true;
            continue;
        }
        if (track.needKeyframe && !frame.keyframe)
            continue;
        track.needKeyframe = false;
        track.lastDecode = frame.dtsUs;
        track.lastPresentation = frame.ptsUs;
        track.lastDuration = frame.endUs - frame.ptsUs;
        track.hasLastDecode = true;
        buffer.groupEnd = max(buffer.groupEnd, frame.endUs);
        if (!session.nextFrameIdentity)
            return MseResult::Invalid;
        frame.identity = session.nextFrameIdentity++;
        track.append(move(frame));
    }
    return MseResult::Ok;
}

MseResult demux(MseSession& session, MseSourceBuffer& buffer, i64 start, i64 end)
{
    const auto* bytes = buffer.pending.data();
    const usize size = buffer.pending.size();
    usize pos = 0;
    while (pos < size) {
        Box box {};
        const auto status = readBox(bytes + pos, size - pos, box);
        if (status == BoxStatus::Pending)
            break;
        if (status == BoxStatus::Invalid)
            return MseResult::Invalid;
        if (box.is("ftyp") && __builtin_add_overflow(buffer.parsedBytes, static_cast<u64>(pos), &buffer.fileOrigin))
            return MseResult::Invalid;
        if (box.is("moov") && !initSegment(session, buffer, box))
            return MseResult::Invalid;
        if (!box.is("moof")) {
            if (box.is("mdat"))
                return MseResult::Invalid;
            pos += box.size;
            continue;
        }
        if (!buffer.audio.configured && !buffer.video.configured)
            return MseResult::Invalid;
        Vector<ByteRange> payloads;
        usize scan = pos + box.size;
        bool nextSegment = false;
        while (scan < size) {
            Box next {};
            const auto nextStatus = readBox(bytes + scan, size - scan, next);
            if (nextStatus == BoxStatus::Pending)
                break;
            if (nextStatus == BoxStatus::Invalid)
                return MseResult::Invalid;
            if (next.is("moof") || next.is("moov") || next.is("styp") || next.is("ftyp")) {
                nextSegment = true;
                break;
            }
            if (next.is("mdat"))
                payloads.push({ scan + next.header, scan + next.size });
            scan += next.size;
        }
        if (payloads.isEmpty()) {
            if (nextSegment)
                return MseResult::Invalid;
            break;
        }
        CodedFrames video;
        CodedFrames audio;
        const usize stored = usage(session) - size;
        usize budget = stored + (size - scan) < parsingLimit ? parsingLimit - stored - (size - scan) : 0;
        const auto result = parseFragment(bytes, scan, pos, box, buffer, payloads, budget, video, audio);
        if (result == MseResult::Pending && !nextSegment)
            break;
        if (result != MseResult::Ok)
            return result == MseResult::Pending ? MseResult::Invalid : result;
        if (processFrames(session, buffer, video, audio, start, end) != MseResult::Ok)
            return MseResult::Invalid;
        if (session.durationSec < seconds(buffer.groupEnd))
            session.durationSec = seconds(buffer.groupEnd);
        pos = scan;
    }
    if (pos) {
        if (__builtin_add_overflow(buffer.parsedBytes, static_cast<u64>(pos), &buffer.parsedBytes))
            return MseResult::Invalid;
        const usize remaining = size - pos;
        if (remaining)
            memmove(buffer.pending.data(), buffer.pending.data() + pos, remaining);
        buffer.pending.resize(remaining);
    }
    return MseResult::Ok;
}

}
void MseTrackStream::reset()
{
    hasLastDecode = false;
    needKeyframe = true;
}

void MseTrackStream::remove(i64 start, i64 end, bool resetParser)
{
    usize next = 0;
    i64 newEnd = 0;
    bool removingDependencies = false;
    bool changed = false;
    for (usize index = 0; index < samples.size(); ++index) {
        auto& frame = samples[index];
        if (frame.keyframe)
            removingDependencies = false;
        if ((frame.ptsUs >= start && frame.ptsUs < end) || removingDependencies) {
            queuedBytes -= frame.bytes.size() + sizeof(CodedFrame);
            removingDependencies = true;
            if (resetParser && hasLastDecode && lastPresentation == frame.ptsUs && lastDecode == frame.dtsUs)
                reset();
            changed = true;
        } else {
            newEnd = max(newEnd, frame.endUs);
            if (next != index)
                samples[next] = move(frame);
            ++next;
        }
    }
    if (changed) {
        samples.resize(next);
        highestEnd = newEnd;
        ++revision;
    }
}

void MseTrackStream::append(CodedFrame&& frame)
{
    const i64 start = frame.ptsUs;
    const i64 end = frame.endUs;
    if (start < highestEnd) {
        i64 removalStart = start;
        bool overlap = false;
        for (usize index = samples.size(); index;) {
            const auto& existing = samples[--index];
            i64 latest = 0;
            if (!__builtin_add_overflow(existing.dtsUs, presentationLead, &latest) && latest <= start)
                break;
            if (existing.ptsUs < end && existing.endUs > start) {
                overlap = true;
                removalStart = min(removalStart, existing.ptsUs);
            }
        }
        if (overlap)
            remove(removalStart, end, false);
    }
    highestEnd = max(highestEnd, end);
    i64 lead = 0;
    presentationLead = __builtin_sub_overflow(end, frame.dtsUs, &lead) ? infinity : max(presentationLead, lead);
    usize insert = samples.size();
    while (insert && samples[insert - 1].dtsUs > frame.dtsUs)
        --insert;
    if (insert != samples.size())
        ++revision;
    queuedBytes += frame.bytes.size() + sizeof(CodedFrame);
    samples.insert(insert, move(frame));
}

BufferedRanges MseTrackStream::ranges() const
{
    BufferedRanges ranges;
    for (const auto& frame : samples) {
        BufferedRange range { frame.ptsUs, frame.endUs };
        if (!ranges.isEmpty() && range.start >= ranges.last().start && range.start <= ranges.last().end) {
            ranges.last().end = max(ranges.last().end, range.end);
            continue;
        }
        usize index = ranges.size();
        while (index && ranges[index - 1].start > range.start)
            --index;
        if (index && ranges[index - 1].end >= range.start) {
            --index;
            range.start = ranges[index].start;
        }
        usize next = index;
        while (next < ranges.size() && ranges[next].start <= range.end) {
            range.end = max(range.end, ranges[next].end);
            ++next;
        }
        if (next == index)
            ranges.insert(index, range);
        else {
            ranges[index] = range;
            while (next - index > 1) {
                ranges.remove(index + 1);
                --next;
            }
        }
    }
    return ranges;
}

usize MseTrackStream::seek(i64 target) const
{
    usize result = 0;
    i64 best = -infinity;
    for (usize index = 0; index < samples.size(); ++index) {
        const auto& frame = samples[index];
        if (frame.keyframe && frame.ptsUs <= target && frame.ptsUs >= best) {
            best = frame.ptsUs;
            result = index;
        }
    }
    return result;
}

void MseSourceBuffer::reset()
{
    pending = {};
    reserved = 0;
    parsedBytes = 0;
    fileOrigin = 0;
    video.reset();
    audio.reset();
    if (sequence) {
        groupStart = groupEnd;
        hasGroupStart = true;
    }
}

BufferedRanges MseSourceBuffer::ranges(bool ended) const
{
    auto a = audio.ranges();
    auto v = video.ranges();
    if (!audio.configured)
        return v;
    if (!video.configured)
        return a;
    if (ended && !a.isEmpty() && !v.isEmpty()) {
        const i64 end = max(a.last().end, v.last().end);
        a.last().end = end;
        v.last().end = end;
    }
    intersect(a, v);
    return a;
}

MseTrackStream* MseSession::track(bool audio)
{
    auto* buffer = getBuffer(*this, audio ? audioSelection : videoSelection);
    return buffer ? (audio ? &buffer->audio : &buffer->video) : nullptr;
}

void MseSession::refreshSelection()
{
    if (!track(true)) {
        audioSelection = 0;
        for (const auto& buffer : buffers) {
            if (buffer.audio.configured) {
                audioSelection = buffer.id;
                break;
            }
        }
    }
    if (!track(false)) {
        videoSelection = 0;
        for (const auto& buffer : buffers) {
            if (buffer.video.configured) {
                videoSelection = buffer.id;
                break;
            }
        }
    }
}

void MseDecoderConfig::destroy(MseDecoderConfig* config)
{
    destroyAt(config);
    memory::deallocate(Pool::Image, config, sizeof(MseDecoderConfig));
}

void MseSession::destroy(MseSession* session)
{
    destroyAt(session);
    memory::deallocate(Pool::Image, session, sizeof(MseSession));
}

u32 mseSessionOf(StringView url)
{
    constexpr StringView marker = "/matterhorn-mse-";
    const auto offset = url.find(marker);
    if (!url.startsWith("blob:") || offset == StringView::kNotFound)
        return 0;
    usize cursor = offset + marker.length();
    u32 session = 0;
    while (cursor < url.length() && isAsciiDigit(url[cursor])) {
        const auto digit = static_cast<u32>(url[cursor++] - '0');
        if (session > (0xffffffffu - digit) / 10u)
            return 0;
        session = session * 10 + digit;
    }
    return cursor == url.length() || url[cursor] == '-' ? session : 0;
}

Ref<MseSession> findMseSession(u32 id, const void* owner)
{
    if (!id || !owner)
        return {};
    pthread_mutex_lock(&registryMutex);
    Ref<MseSession> found;
    for (auto* session : sessions) {
        if (session && session->id == id && session->owner == owner) {
            found = Ref<MseSession>::retain(session);
            break;
        }
    }
    pthread_mutex_unlock(&registryMutex);
    return found;
}

u32 createMseSession(const void* owner)
{
    if (!owner)
        return 0;
    pthread_mutex_lock(&registryMutex);
    u32 id = 0;
    for (auto& session : sessions) {
        if (!session && nextSession) {
            void* storage = memory::tryAllocate(Pool::Image, sizeof(MseSession));
            if (!storage)
                break;
            session = constructAt<MseSession>(storage);
            session->owner = owner;
            id = session->id = nextSession++;
            break;
        }
    }
    pthread_mutex_unlock(&registryMutex);
    return id;
}

void destroyMseSession(u32 id, const void* owner)
{
    Ref<MseSession> removed;
    pthread_mutex_lock(&registryMutex);
    for (auto& session : sessions) {
        if (session && session->id == id && session->owner == owner) {
            removed = Ref<MseSession>::adopt(session);
            session = nullptr;
            break;
        }
    }
    pthread_mutex_unlock(&registryMutex);
    if (removed) {
        void* server = nullptr;
        void (*closeServer)(void*) = nullptr;
        {
            platform::MutexLocker lock(removed->mutex);
            removed->closed = true;
            removed->buffers = {};
            server = removed->hlsServer;
            closeServer = removed->closeHlsServer;
            removed->hlsServer = nullptr;
            removed->closeHlsServer = nullptr;
        }
        if (server && closeServer)
            closeServer(server);
    }
}

static bool memoryIsShort()
{
    return platform::monotonicMilliseconds() < __atomic_load_n(&shortageEnd, __ATOMIC_RELAXED);
}

static void removePlayed(MseSession& session, i64 keep)
{
    if (session.playbackUs <= keep)
        return;
    const i64 target = session.playbackUs - keep;
    for (auto& item : session.buffers) {
        MseTrackStream* tracks[] { &item.video, &item.audio };
        for (auto* track : tracks) {
            if (!track->samples.isEmpty())
                track->remove(0, track->samples[track->seek(target)].ptsUs);
        }
    }
}

static bool isNearby(const BufferedRange& range, i64 time)
{
    return range.start - upcomingTime <= time && range.end + approachTime >= time;
}

static void removeDistant(MseSession& session, usize limit)
{
    for (auto& item : session.buffers) {
        MseTrackStream* tracks[] { &item.video, &item.audio };
        for (auto* track : tracks) {
            const auto ranges = track->ranges();
            bool reached = false;
            for (const auto& range : ranges)
                reached = reached || isNearby(range, session.playbackUs);
            for (usize index = ranges.size(); index && usage(session) > limit; --index) {
                const auto& range = ranges[index - 1];
                const bool growing = reached && track->hasLastDecode && isNearby(range, track->lastPresentation);
                if (!growing && !isNearby(range, session.playbackUs))
                    track->remove(range.start, range.end);
            }
        }
    }
}

void relieveMseMemory()
{
    __atomic_store_n(&shortageEnd, platform::monotonicMilliseconds() + shortageTime, __ATOMIC_RELAXED);
    Ref<MseSession> found[maxSessions];
    pthread_mutex_lock(&registryMutex);
    for (usize index = 0; index < maxSessions; ++index) {
        if (sessions[index])
            found[index] = Ref<MseSession>::retain(sessions[index]);
    }
    pthread_mutex_unlock(&registryMutex);
    for (auto& session : found) {
        if (!session)
            continue;
        platform::MutexLocker lock(session->mutex);
        removePlayed(*session, shortagePlayedTime);
        removeDistant(*session, quota / 2);
    }
}

void destroyMseSessions(const void* owner)
{
    u32 ids[maxSessions] {};
    usize count = 0;
    pthread_mutex_lock(&registryMutex);
    for (auto* session : sessions) {
        if (session && session->owner == owner)
            ids[count++] = session->id;
    }
    pthread_mutex_unlock(&registryMutex);
    for (usize index = 0; index < count; ++index)
        destroyMseSession(ids[index], owner);
}

u32 addMseBuffer(u32 id, const void* owner, bool audioOnly)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return 0;
    platform::MutexLocker lock(session->mutex);
    if (session->closed || session->ended || session->buffers.size() >= 16 || !session->nextBuffer)
        return 0;
    auto& buffer = session->buffers.emplace();
    buffer.id = session->nextBuffer++;
    buffer.audioOnly = audioOnly;
    return buffer.id;
}

void removeMseBuffer(u32 id, const void* owner, u32 buffer)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return;
    platform::MutexLocker lock(session->mutex);
    for (usize index = 0; index < session->buffers.size(); ++index) {
        if (session->buffers[index].id == buffer) {
            session->buffers.remove(index);
            session->refreshSelection();
            return;
        }
    }
}

bool prepareMseAppend(u32 id, const void* owner, u32 buffer, usize bytes)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return false;
    platform::MutexLocker lock(session->mutex);
    auto* source = getBuffer(*session, buffer);
    if (!source || source->reserved || bytes > maxPending - source->pending.size())
        return false;
    usize used = usage(*session);
    const bool isShort = memoryIsShort();
    const usize allowed = isShort ? quota / 2 : quota;
    if (bytes > allowed)
        return false;
    if (used > allowed - bytes) {
        removePlayed(*session, isShort ? shortagePlayedTime : playedTime);
        removeDistant(*session, allowed - bytes);
        used = usage(*session);
        if (used > allowed - bytes)
            return false;
    }
    source->reserved = bytes;
    return true;
}

void cancelMseAppend(u32 id, const void* owner, u32 buffer)
{
    auto session = findMseSession(id, owner);
    if (session) {
        platform::MutexLocker lock(session->mutex);
        if (auto* source = getBuffer(*session, buffer))
            source->reserved = 0;
    }
}

MseResult appendMseBuffer(u32 id, const void* owner, u32 buffer, const u8* bytes, usize length, double start, double end)
{
    auto session = findMseSession(id, owner);
    i64 startUs = 0, endUs = infinity;
    const double maxTime = 0x1p63 / 1000000.0;
    if (!session || (!bytes && length) || !(start >= 0 && end > start)
        || (start < maxTime && !toTime(start, startUs)) || (end < maxTime && !toTime(end, endUs)))
        return MseResult::Invalid;
    if (start >= maxTime)
        startUs = infinity;
    platform::MutexLocker lock(session->mutex);
    auto* source = getBuffer(*session, buffer);
    if (!source || session->ended)
        return MseResult::Invalid;
    source->reserved = 0;
    const usize used = usage(*session);
    if (length > maxPending - source->pending.size() || used > parsingLimit || length > parsingLimit - used)
        return MseResult::Quota;
    source->pending.append(bytes, length);
    const auto result = demux(*session, *source, startUs, endUs);
    if (result != MseResult::Ok)
        source->reset();
    return result;
}

bool resetMseBuffer(u32 id, const void* owner, u32 buffer)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return false;
    platform::MutexLocker lock(session->mutex);
    auto* source = getBuffer(*session, buffer);
    if (!source)
        return false;
    source->reset();
    return true;
}

bool setMseTiming(u32 id, const void* owner, u32 buffer, bool sequence, double offset, bool setOffset)
{
    auto session = findMseSession(id, owner);
    i64 value = 0;
    if (!session || (setOffset && !toTime(offset, value)))
        return false;
    platform::MutexLocker lock(session->mutex);
    auto* source = getBuffer(*session, buffer);
    if (!source)
        return false;
    for (usize index = 0; index < source->pending.size();) {
        Box box {};
        const auto status = readBox(source->pending.data() + index, source->pending.size() - index, box);
        if (source->pending.size() - index >= 8 && !memcmp(source->pending.data() + index + 4, "moof", 4))
            return false;
        if (status != BoxStatus::Complete)
            break;
        index += box.size;
    }
    if (sequence && (!source->sequence || setOffset)) {
        source->hasGroupStart = true;
        source->groupStart = setOffset ? value : source->groupEnd;
    } else if (!sequence) {
        source->hasGroupStart = false;
    }
    source->sequence = sequence;
    if (setOffset) {
        source->offset = value;
        source->offsetSeconds = offset;
    }
    return true;
}

bool removeMseFrames(u32 id, const void* owner, u32 buffer, double start, double end)
{
    auto session = findMseSession(id, owner);
    i64 startUs = 0, endUs = infinity;
    if (!session || !(start >= 0 && end > start))
        return false;
    if (!toTime(start, startUs))
        return true;
    toTime(end, endUs);
    platform::MutexLocker lock(session->mutex);
    auto* source = getBuffer(*session, buffer);
    if (!source)
        return false;
    source->video.remove(startUs, endUs);
    source->audio.remove(startUs, endUs);
    return true;
}

BufferedRanges mseRanges(u32 id, const void* owner, u32 buffer)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return {};
    platform::MutexLocker lock(session->mutex);
    if (buffer) {
        const auto* source = getBuffer(*session, buffer);
        return source ? source->ranges(session->ended) : BufferedRanges();
    }
    i64 end = 0;
    Vector<BufferedRanges, Pool::Image> ranges;
    for (const auto& source : session->buffers) {
        if (source.id != session->audioSelection && source.id != session->videoSelection)
            continue;
        auto sourceRanges = source.ranges(session->ended);
        if (sourceRanges.isEmpty())
            return {};
        end = max(end, sourceRanges.last().end);
        ranges.push(move(sourceRanges));
    }
    if (ranges.isEmpty())
        return {};
    auto result = move(ranges[0]);
    if (session->ended)
        result.last().end = end;
    for (usize index = 1; index < ranges.size(); ++index) {
        if (session->ended)
            ranges[index].last().end = end;
        intersect(result, ranges[index]);
    }
    return result;
}

bool mseActive(u32 id, const void* owner, u32 buffer)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return false;
    platform::MutexLocker lock(session->mutex);
    return !session->closed && buffer && (session->audioSelection == buffer || session->videoSelection == buffer);
}

double mseOffset(u32 id, const void* owner, u32 buffer)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return 0;
    platform::MutexLocker lock(session->mutex);
    const auto* source = getBuffer(*session, buffer);
    return source ? source->offsetSeconds : 0;
}

double mseDuration(u32 id, const void* owner)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return __builtin_nan("");
    platform::MutexLocker lock(session->mutex);
    return session->durationSec;
}

bool setMseDuration(u32 id, const void* owner, double duration)
{
    auto session = findMseSession(id, owner);
    if (!session || !(duration >= 0))
        return false;
    platform::MutexLocker lock(session->mutex);
    double maxEnd = 0;
    for (const auto& buffer : session->buffers) {
        const MseTrackStream* tracks[] { &buffer.video, &buffer.audio };
        for (const auto* track : tracks) {
            for (const auto& frame : track->samples) {
                if (seconds(frame.ptsUs) > duration)
                    return false;
                maxEnd = max(maxEnd, seconds(frame.endUs));
            }
        }
    }
    session->durationSec = max(duration, maxEnd);
    return true;
}

void endMseSession(u32 id, const void* owner, u32 error)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return;
    platform::MutexLocker lock(session->mutex);
    session->ended = true;
    session->error = static_cast<u8>(error);
    if (!error) {
        i64 end = 0;
        for (const auto& buffer : session->buffers) {
            const MseTrackStream* tracks[] { &buffer.video, &buffer.audio };
            for (const auto* track : tracks) {
                for (const auto& frame : track->samples)
                    end = max(end, frame.endUs);
            }
        }
        session->durationSec = seconds(end);
    }
}

void reopenMseSession(u32 id, const void* owner)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return;
    platform::MutexLocker lock(session->mutex);
    session->ended = false;
    session->error = 0;
}

void detachMseSession(u32 id, const void* owner)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return;
    void* server = nullptr;
    void (*closeServer)(void*) = nullptr;
    {
        platform::MutexLocker lock(session->mutex);
        ++session->hlsEpoch;
        session->buffers = {};
        session->audioSelection = session->videoSelection = 0;
        session->durationSec = __builtin_nan("");
        session->ended = false;
        session->error = 0;
        server = session->hlsServer;
        closeServer = session->closeHlsServer;
        session->hlsServer = nullptr;
        session->closeHlsServer = nullptr;
    }
    if (server && closeServer)
        closeServer(server);
}

bool writeAnnexB(const CodedFrame& frame, u8 width, u8* output, usize capacity, usize& written)
{
    written = 0;
    if (!width || width > 4)
        return false;
    for (usize position = 0; position < frame.bytes.size();) {
        if (frame.bytes.size() - position < width)
            return false;
        u32 size = 0;
        for (u8 index = 0; index < width; ++index)
            size = (size << 8) | frame.bytes[position++];
        if (!size || size > frame.bytes.size() - position || capacity - written < 4 || size > capacity - written - 4)
            return false;
        static constexpr u8 prefix[4] { 0, 0, 0, 1 };
        if (output) {
            memcpy(output + written, prefix, sizeof(prefix));
            memcpy(output + written + sizeof(prefix), frame.bytes.data() + position, size);
        }
        written += 4 + size;
        position += size;
    }
    return true;
}

}
