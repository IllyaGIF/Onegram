#include "media/mpeg_ts.h"

#include <string.h>

namespace mh::media {
namespace {

constexpr u16 pmtPid = 0x1000;
constexpr u16 videoPid = 0x100;
constexpr u16 audioPid = 0x101;

u32 crc(const u8* data, usize length)
{
    u32 value = 0xffffffff;
    for (usize i = 0; i < length; ++i) {
        value ^= static_cast<u32>(data[i]) << 24;
        for (int bit = 0; bit < 8; ++bit)
            value = (value << 1) ^ ((value & 0x80000000) ? 0x04c11db7 : 0);
    }
    return value;
}

void timestamp(u8* output, u8 prefix, u64 value)
{
    value &= (1ULL << 33) - 1;
    output[0] = static_cast<u8>((prefix << 4) | ((value >> 29) & 0x0e) | 1);
    output[1] = static_cast<u8>(value >> 22);
    output[2] = static_cast<u8>((value >> 14) | 1);
    output[3] = static_cast<u8>(value >> 7);
    output[4] = static_cast<u8>((value << 1) | 1);
}

u64 ticks(i64 value)
{
    i64 seconds = value / 1000000;
    i64 remainder = value % 1000000;
    const i64 modulus = 1LL << 33;
    return static_cast<u64>(((seconds % modulus) * 90000 + remainder * 90000 / 1000000) & (modulus - 1));
}

}

MpegTsMuxer::MpegTsMuxer(bool video, bool audio, Sink sink, void* context)
    : m_sink(sink), m_context(context), m_video(video), m_audio(audio)
{
}

MpegTsContinuity MpegTsMuxer::continuity() const
{
    return { m_patCounter, m_pmtCounter, m_videoCounter, m_audioCounter };
}

bool MpegTsMuxer::setContinuity(const MpegTsContinuity& state)
{
    if (m_started || state.pat > 15 || state.pmt > 15 || state.video > 15 || state.audio > 15)
        return false;
    m_patCounter = state.pat;
    m_pmtCounter = state.pmt;
    m_videoCounter = state.video;
    m_audioCounter = state.audio;
    return true;
}

bool MpegTsMuxer::emit(const u8* packet)
{
    if (m_failed || !m_sink || !m_sink(m_context, packet, 188)) {
        m_failed = true;
        return false;
    }
    return true;
}

bool MpegTsMuxer::table(u16 pid, const u8* section, usize size)
{
    u8 packetBytes[188];
    memset(packetBytes, 0xff, sizeof(packetBytes));
    u8& counter = pid == 0 ? m_patCounter : m_pmtCounter;
    packetBytes[0] = 0x47;
    packetBytes[1] = static_cast<u8>(0x40 | (pid >> 8));
    packetBytes[2] = static_cast<u8>(pid);
    packetBytes[3] = static_cast<u8>(0x10 | counter);
    counter = (counter + 1) & 15;
    packetBytes[4] = 0;
    memcpy(packetBytes + 5, section, size);
    u32 checksum = crc(section, size);
    for (int i = 0; i < 4; ++i)
        packetBytes[5 + size + i] = static_cast<u8>(checksum >> (24 - 8 * i));
    return emit(packetBytes);
}

void MpegTsMuxer::writePadding(u8 (&packet)[188])
{
    memset(packet, 0xff, sizeof(packet));
    packet[0] = 0x47;
    packet[1] = 0x1f;
    packet[2] = 0xff;
    packet[3] = 0x10;
}

bool MpegTsMuxer::beginSegment(bool continuesVideo)
{
    if (m_failed || (!m_video && !m_audio))
        return false;
    const u8 pat[] = { 0x00, 0xb0, 0x0d, 0x00, 0x01, 0xc1, 0, 0, 0, 1, 0xf0, 0x00 };
    u8 pmt[32] = { 0x02, 0xb0, 0, 0, 1, 0xc1, 0, 0, 0, 0, 0xf0, 0 };
    const u16 pcrPid = m_video ? videoPid : audioPid;
    pmt[8] = static_cast<u8>(0xe0 | (pcrPid >> 8));
    pmt[9] = static_cast<u8>(pcrPid);
    usize length = 12;
    if (m_video) {
        const u8 entry[] = { 0x1b, 0xe1, 0x00, 0xf0, 0 };
        memcpy(pmt + length, entry, sizeof(entry));
        length += sizeof(entry);
    }
    if (m_audio) {
        const u8 entry[] = { 0x0f, 0xe1, 0x01, 0xf0, 0 };
        memcpy(pmt + length, entry, sizeof(entry));
        length += sizeof(entry);
    }
    pmt[2] = static_cast<u8>(length - 3 + 4);
    m_videoStarted = continuesVideo;
    m_haveClock = false;
    m_haveDts = false;
    m_started = table(0, pat, sizeof(pat)) && table(pmtPid, pmt, length);
    return m_started;
}

bool MpegTsMuxer::packet(u16 pid, bool start, const u8* data, usize length, bool randomAccess, bool pcr, u64 clock)
{
    u8* counter = pid == videoPid ? &m_videoCounter : &m_audioCounter;
    while (length) {
        u8 bytes[188];
        memset(bytes, 0xff, sizeof(bytes));
        bytes[0] = 0x47;
        bytes[1] = static_cast<u8>((start ? 0x40 : 0) | (pid >> 8));
        bytes[2] = static_cast<u8>(pid);
        usize minimum = pcr ? 8 : randomAccess ? 2 : 0;
        usize payload = min(length, static_cast<usize>(184 - minimum));
        usize adaptation = 184 - payload;
        bytes[3] = static_cast<u8>((adaptation ? 0x30 : 0x10) | *counter);
        *counter = (*counter + 1) & 15;
        if (adaptation) {
            bytes[4] = static_cast<u8>(adaptation - 1);
            if (adaptation > 1)
                bytes[5] = static_cast<u8>((randomAccess ? 0x40 : 0) | (pcr ? 0x10 : 0));
            if (pcr) {
                bytes[6] = static_cast<u8>(clock >> 25);
                bytes[7] = static_cast<u8>(clock >> 17);
                bytes[8] = static_cast<u8>(clock >> 9);
                bytes[9] = static_cast<u8>(clock >> 1);
                bytes[10] = static_cast<u8>((clock << 7) | 0x7e);
                bytes[11] = 0;
            }
        }
        memcpy(bytes + 4 + adaptation, data, payload);
        if (!emit(bytes))
            return false;
        data += payload;
        length -= payload;
        start = false;
        randomAccess = false;
        pcr = false;
    }
    return true;
}

bool MpegTsMuxer::clockPacket(i64 time, bool discontinuity)
{
    u8 bytes[188];
    memset(bytes, 0xff, sizeof(bytes));
    const u16 pid = m_video ? videoPid : audioPid;
    const u8 counter = m_video ? m_videoCounter : m_audioCounter;
    const u64 clock = (ticks(time) - 9000) & ((1ULL << 33) - 1);
    bytes[0] = 0x47;
    bytes[1] = static_cast<u8>(pid >> 8);
    bytes[2] = static_cast<u8>(pid);
    bytes[3] = static_cast<u8>(0x20 | ((counter + 15) & 15));
    bytes[4] = 183;
    bytes[5] = static_cast<u8>(0x10 | (discontinuity ? 0x80 : 0));
    bytes[6] = static_cast<u8>(clock >> 25);
    bytes[7] = static_cast<u8>(clock >> 17);
    bytes[8] = static_cast<u8>(clock >> 9);
    bytes[9] = static_cast<u8>(clock >> 1);
    bytes[10] = static_cast<u8>((clock << 7) | 0x7e);
    bytes[11] = 0;
    return emit(bytes);
}

bool MpegTsMuxer::append(const CodedFrame& frame, bool audio)
{
    if (!m_started || m_failed || !frame.config || (audio ? !m_audio : !m_video))
        return false;
    if (m_haveDts && frame.dtsUs < m_lastDts)
        return false;
    if (!audio && !m_videoStarted && !frame.keyframe)
        return false;
    const auto& config = *frame.config;
    Vector<u8, Pool::Image> payload;
    if (audio) {
        if (strcmp(config.codecMime, "audio/mp4a-latm") || config.csd0.size() < 2)
            return false;
        u8 object = config.csd0[0] >> 3;
        u8 frequency = static_cast<u8>(((config.csd0[0] & 7) << 1) | (config.csd0[1] >> 7));
        u8 channels = (config.csd0[1] >> 3) & 15;
        const bool extended = object == 5 || object == 29;
        if (extended) {
            if (config.csd0.size() < 3)
                return false;
            object = (config.csd0[2] >> 2) & 31;
        }
        if (object != 2 || frequency >= 13 || channels == 0 || channels > 7 || (!extended && (config.csd0[1] & 7)) || frame.bytes.size() > 8184)
            return false;
        usize length = frame.bytes.size() + 7;
        u8 adts[] = { 0xff, 0xf1, static_cast<u8>(0x40 | (frequency << 2) | (channels >> 2)),
            static_cast<u8>((channels << 6) | (length >> 11)), static_cast<u8>(length >> 3),
            static_cast<u8>((length << 5) | 0x1f), 0xfc };
        payload.append(adts, sizeof(adts));
        payload.append(frame.bytes.data(), frame.bytes.size());
    } else {
        if (strcmp(config.codecMime, "video/avc") || config.csd0.isEmpty() || config.csd1.isEmpty())
            return false;
        usize written = 0;
        if (!writeAnnexB(frame, config.nalLengthSize, nullptr, static_cast<usize>(-1), written))
            return false;
        const u8 aud[] = { 0, 0, 0, 1, 9, 0xf0 };
        payload.append(aud, sizeof(aud));
        if (frame.keyframe) {
            payload.append(config.csd0.data(), config.csd0.size());
            payload.append(config.csd1.data(), config.csd1.size());
        }
        usize offset = payload.size();
        if (written > static_cast<usize>(-1) - offset)
            return false;
        payload.resize(offset + written);
        if (!writeAnnexB(frame, config.nalLengthSize, payload.data() + offset, written, written))
            return false;
    }
    bool different = frame.ptsUs != frame.dtsUs;
    usize headerLength = different ? 19 : 14;
    usize pesLength = payload.size() + headerLength - 6;
    if (audio && pesLength > 65535)
        return false;
    u8 header[19] = { 0, 0, 1, static_cast<u8>(audio ? 0xc0 : 0xe0), 0, 0, 0x80,
        static_cast<u8>(different ? 0xc0 : 0x80), static_cast<u8>(different ? 10 : 5) };
    if (pesLength <= 65535) {
        header[4] = static_cast<u8>(pesLength >> 8);
        header[5] = static_cast<u8>(pesLength);
    }
    const u64 pts = ticks(frame.ptsUs);
    const u64 dts = ticks(frame.dtsUs);
    timestamp(header + 9, different ? 3 : 2, pts);
    if (different)
        timestamp(header + 14, 1, dts);
    Vector<u8, Pool::Image> pes;
    pes.append(header, headerLength);
    pes.append(payload.data(), payload.size());
    if (!m_haveClock) {
        if (!clockPacket(frame.dtsUs))
            return false;
        m_clock = frame.dtsUs;
        m_haveClock = true;
    }
    if (frame.dtsUs > m_clock && static_cast<u64>(frame.dtsUs) - static_cast<u64>(m_clock) > 10000000) {
        if (!clockPacket(frame.dtsUs, true))
            return false;
        m_clock = frame.dtsUs;
    }
    while (frame.dtsUs > m_clock && static_cast<u64>(frame.dtsUs) - static_cast<u64>(m_clock) >= 100000) {
        m_clock += 100000;
        if (!clockPacket(m_clock))
            return false;
    }
    bool result = packet(audio ? audioPid : videoPid, true, pes.data(), pes.size(), !audio && frame.keyframe,
        false, dts);
    if (result) {
        m_lastDts = frame.dtsUs;
        m_haveDts = true;
    }
    if (result && !audio)
        m_videoStarted = true;
    return result;
}

}
