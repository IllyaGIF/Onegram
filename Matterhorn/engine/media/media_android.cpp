#include "media_backend.h"
#include "media/media_source.h"
#include "media/media_types.h"

#if defined(__ANDROID__)

#include "base/compiler.h"
#include "base/memory.h"
#include "base/utility.h"
#include "base/vector.h"
#include "image/image.h"
#include "platform/clock.h"
#include "platform/thread.h"

#if defined(__aarch64__) || defined(__ARM_NEON)
#include <arm_neon.h>
#endif

#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace mh::media {

namespace {

struct AMediaExtractor;
struct AMediaFormat;
struct AMediaCodec;
struct AAudioStreamBuilder;
struct AAudioStream;

struct AMediaCodecBufferInfo {
    i32 offset;
    i32 size;
    i64 presentationTimeUs;
    u32 flags;
};

constexpr i32 kMediaCodecFlagEndOfStream = 4;
constexpr isize kInfoTryAgainLater = -1;
constexpr isize kInfoOutputFormatChanged = -2;
constexpr i32 kColorFormatYUV420Planar = 19;
constexpr i32 kColorFormatYUV420SemiPlanar = 21;
constexpr i32 kColorFormatYUV420Flexible = 0x7F420888;

struct NdkMediaApi {
    bool initialized { false };
    bool available { false };
    bool codecAvailable { false };
    bool aaudioAvailable { false };

    AMediaExtractor* (*extractorNew)() { nullptr };
    int (*extractorDelete)(AMediaExtractor*) { nullptr };
    int (*extractorSetDataSource)(AMediaExtractor*, const char*) { nullptr };
    int (*extractorSetDataSourceFd)(AMediaExtractor*, int, i64, i64) { nullptr };
    size_t (*extractorGetTrackCount)(AMediaExtractor*) { nullptr };
    AMediaFormat* (*extractorGetTrackFormat)(AMediaExtractor*, size_t) { nullptr };
    int (*extractorSelectTrack)(AMediaExtractor*, size_t) { nullptr };
    ssize_t (*extractorReadSampleData)(AMediaExtractor*, u8*, size_t) { nullptr };
    int (*extractorGetSampleTrackIndex)(AMediaExtractor*) { nullptr };
    i64 (*extractorGetSampleTime)(AMediaExtractor*) { nullptr };
    u32 (*extractorGetSampleFlags)(AMediaExtractor*) { nullptr };
    bool (*extractorAdvance)(AMediaExtractor*) { nullptr };
    int (*extractorSeekTo)(AMediaExtractor*, i64, int) { nullptr };

    AMediaFormat* (*formatNew)() { nullptr };
    int (*formatDelete)(AMediaFormat*) { nullptr };
    bool (*formatGetString)(AMediaFormat*, const char*, const char**) { nullptr };
    bool (*formatGetInt32)(AMediaFormat*, const char*, i32*) { nullptr };
    bool (*formatGetInt64)(AMediaFormat*, const char*, i64*) { nullptr };
    void (*formatSetString)(AMediaFormat*, const char*, const char*) { nullptr };
    void (*formatSetInt32)(AMediaFormat*, const char*, i32) { nullptr };
    void (*formatSetBuffer)(AMediaFormat*, const char*, const void*, size_t) { nullptr };

    AMediaCodec* (*codecCreateDecoderByType)(const char*) { nullptr };
    AMediaCodec* (*codecCreateCodecByName)(const char*) { nullptr };
    int (*codecDelete)(AMediaCodec*) { nullptr };
    int (*codecConfigure)(AMediaCodec*, const AMediaFormat*, void*, void*, u32) { nullptr };
    int (*codecStart)(AMediaCodec*) { nullptr };
    int (*codecStop)(AMediaCodec*) { nullptr };
    int (*codecFlush)(AMediaCodec*) { nullptr };
    ssize_t (*codecDequeueInputBuffer)(AMediaCodec*, i64) { nullptr };
    u8* (*codecGetInputBuffer)(AMediaCodec*, size_t, size_t*) { nullptr };
    int (*codecQueueInputBuffer)(AMediaCodec*, size_t, size_t, size_t, u64, u32) { nullptr };
    ssize_t (*codecDequeueOutputBuffer)(AMediaCodec*, AMediaCodecBufferInfo*, i64) { nullptr };
    u8* (*codecGetOutputBuffer)(AMediaCodec*, size_t, size_t*) { nullptr };
    AMediaFormat* (*codecGetOutputFormat)(AMediaCodec*) { nullptr };
    int (*codecReleaseOutputBuffer)(AMediaCodec*, size_t, bool) { nullptr };

    int (*aaudioCreateBuilder)(AAudioStreamBuilder**) { nullptr };
    int (*aaudioBuilderDelete)(AAudioStreamBuilder*) { nullptr };
    void (*aaudioBuilderSetSampleRate)(AAudioStreamBuilder*, i32) { nullptr };
    void (*aaudioBuilderSetChannelCount)(AAudioStreamBuilder*, i32) { nullptr };
    void (*aaudioBuilderSetFormat)(AAudioStreamBuilder*, i32) { nullptr };
    void (*aaudioBuilderSetPerformanceMode)(AAudioStreamBuilder*, i32) { nullptr };
    int (*aaudioBuilderOpenStream)(AAudioStreamBuilder*, AAudioStream**) { nullptr };
    int (*aaudioStreamClose)(AAudioStream*) { nullptr };
    int (*aaudioStreamRequestStart)(AAudioStream*) { nullptr };
    int (*aaudioStreamRequestPause)(AAudioStream*) { nullptr };
    int (*aaudioStreamWrite)(AAudioStream*, const void*, i32, i64) { nullptr };
};

pthread_mutex_t g_apiMutex = PTHREAD_MUTEX_INITIALIZER;
bool g_jvmLoaded = false;
NdkMediaApi g_api {};

template <typename Fn>
bool loadSym(void* lib, const char* name, Fn& out)
{
    out = reinterpret_cast<Fn>(dlsym(lib, name));
    return out != nullptr;
}

const NdkMediaApi& ensureMediaApi()
{
    pthread_mutex_lock(&g_apiMutex);
    if (g_api.initialized) {
        if (g_api.available && __atomic_load_n(&g_jvmLoaded, __ATOMIC_ACQUIRE))
            g_api.codecAvailable = true;
        pthread_mutex_unlock(&g_apiMutex);
        return g_api;
    }
    g_api.initialized = true;

    void* mediaLib = dlopen("libmediandk.so", RTLD_NOW | RTLD_LOCAL);
    if (mediaLib) {
        bool ok = true;
        ok = ok && loadSym(mediaLib, "AMediaExtractor_new", g_api.extractorNew);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_delete", g_api.extractorDelete);
        loadSym(mediaLib, "AMediaExtractor_setDataSource", g_api.extractorSetDataSource);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_setDataSourceFd", g_api.extractorSetDataSourceFd);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_getTrackCount", g_api.extractorGetTrackCount);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_getTrackFormat", g_api.extractorGetTrackFormat);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_selectTrack", g_api.extractorSelectTrack);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_readSampleData", g_api.extractorReadSampleData);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_getSampleTrackIndex", g_api.extractorGetSampleTrackIndex);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_getSampleTime", g_api.extractorGetSampleTime);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_getSampleFlags", g_api.extractorGetSampleFlags);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_advance", g_api.extractorAdvance);
        ok = ok && loadSym(mediaLib, "AMediaExtractor_seekTo", g_api.extractorSeekTo);

        ok = ok && loadSym(mediaLib, "AMediaFormat_new", g_api.formatNew);
        ok = ok && loadSym(mediaLib, "AMediaFormat_delete", g_api.formatDelete);
        ok = ok && loadSym(mediaLib, "AMediaFormat_getString", g_api.formatGetString);
        ok = ok && loadSym(mediaLib, "AMediaFormat_getInt32", g_api.formatGetInt32);
        ok = ok && loadSym(mediaLib, "AMediaFormat_getInt64", g_api.formatGetInt64);
        ok = ok && loadSym(mediaLib, "AMediaFormat_setString", g_api.formatSetString);
        ok = ok && loadSym(mediaLib, "AMediaFormat_setInt32", g_api.formatSetInt32);
        ok = ok && loadSym(mediaLib, "AMediaFormat_setBuffer", g_api.formatSetBuffer);

        ok = ok && loadSym(mediaLib, "AMediaCodec_createDecoderByType", g_api.codecCreateDecoderByType);
        loadSym(mediaLib, "AMediaCodec_createCodecByName", g_api.codecCreateCodecByName);
        ok = ok && loadSym(mediaLib, "AMediaCodec_delete", g_api.codecDelete);
        ok = ok && loadSym(mediaLib, "AMediaCodec_configure", g_api.codecConfigure);
        ok = ok && loadSym(mediaLib, "AMediaCodec_start", g_api.codecStart);
        ok = ok && loadSym(mediaLib, "AMediaCodec_stop", g_api.codecStop);
        ok = ok && loadSym(mediaLib, "AMediaCodec_flush", g_api.codecFlush);
        ok = ok && loadSym(mediaLib, "AMediaCodec_dequeueInputBuffer", g_api.codecDequeueInputBuffer);
        ok = ok && loadSym(mediaLib, "AMediaCodec_getInputBuffer", g_api.codecGetInputBuffer);
        ok = ok && loadSym(mediaLib, "AMediaCodec_queueInputBuffer", g_api.codecQueueInputBuffer);
        ok = ok && loadSym(mediaLib, "AMediaCodec_dequeueOutputBuffer", g_api.codecDequeueOutputBuffer);
        ok = ok && loadSym(mediaLib, "AMediaCodec_getOutputBuffer", g_api.codecGetOutputBuffer);
        ok = ok && loadSym(mediaLib, "AMediaCodec_getOutputFormat", g_api.codecGetOutputFormat);
        ok = ok && loadSym(mediaLib, "AMediaCodec_releaseOutputBuffer", g_api.codecReleaseOutputBuffer);
        g_api.available = ok;
        g_api.codecAvailable = ok && __atomic_load_n(&g_jvmLoaded, __ATOMIC_ACQUIRE);
    }

    void* aaudioLib = dlopen("libaaudio.so", RTLD_NOW | RTLD_LOCAL);
    if (aaudioLib) {
        bool ok = true;
        ok = ok && loadSym(aaudioLib, "AAudio_createStreamBuilder", g_api.aaudioCreateBuilder);
        ok = ok && loadSym(aaudioLib, "AAudioStreamBuilder_delete", g_api.aaudioBuilderDelete);
        ok = ok && loadSym(aaudioLib, "AAudioStreamBuilder_setSampleRate", g_api.aaudioBuilderSetSampleRate);
        ok = ok && loadSym(aaudioLib, "AAudioStreamBuilder_setChannelCount", g_api.aaudioBuilderSetChannelCount);
        ok = ok && loadSym(aaudioLib, "AAudioStreamBuilder_setFormat", g_api.aaudioBuilderSetFormat);
        ok = ok && loadSym(aaudioLib, "AAudioStreamBuilder_setPerformanceMode", g_api.aaudioBuilderSetPerformanceMode);
        ok = ok && loadSym(aaudioLib, "AAudioStreamBuilder_openStream", g_api.aaudioBuilderOpenStream);
        ok = ok && loadSym(aaudioLib, "AAudioStream_close", g_api.aaudioStreamClose);
        ok = ok && loadSym(aaudioLib, "AAudioStream_requestStart", g_api.aaudioStreamRequestStart);
        ok = ok && loadSym(aaudioLib, "AAudioStream_requestPause", g_api.aaudioStreamRequestPause);
        ok = ok && loadSym(aaudioLib, "AAudioStream_write", g_api.aaudioStreamWrite);
        g_api.aaudioAvailable = ok;
    }

    pthread_mutex_unlock(&g_apiMutex);
    return g_api;
}


MH_ALWAYS_INLINE u8 clampByte(i32 v)
{
    return static_cast<u8>(v < 0 ? 0 : (v > 255 ? 255 : v));
}

void convertYuv420ToRgba(
    const u8* buf,
    usize bufSize,
    i32 colorFormat,
    i32 stride,
    i32 sliceHeight,
    i32 cropLeft,
    i32 cropTop,
    i32 dispW,
    i32 dispH,
    u32 step,
    u8* outRgba)
{
    u32 outW = static_cast<u32>(dispW) / step;
    u32 outH = static_cast<u32>(dispH) / step;
    usize yPlaneSize = static_cast<usize>(stride) * static_cast<usize>(sliceHeight);
    if (yPlaneSize >= bufSize)
        return;

    const u8* yBase = buf;
    const u8* uvBase = buf + yPlaneSize;
    usize uvAvail = bufSize - yPlaneSize;
    bool isPlanar = (colorFormat == kColorFormatYUV420Planar);
    i32 uvStride = isPlanar ? (stride / 2) : stride;
    const u8* vPlane = isPlanar ? (uvBase + static_cast<usize>(uvStride) * (sliceHeight / 2)) : nullptr;

    for (u32 oy = 0; oy < outH; ++oy) {
        i32 sy = cropTop + static_cast<i32>(oy * step);
        const u8* yRow = yBase + static_cast<usize>(sy) * stride + cropLeft;
        const u8* uvRow = uvBase + static_cast<usize>(sy >> 1) * uvStride + (isPlanar ? (cropLeft >> 1) : (cropLeft & ~1));
        const u8* vRow = isPlanar ? (vPlane + static_cast<usize>(sy >> 1) * uvStride + (cropLeft >> 1)) : nullptr;
        u8* dst = outRgba + static_cast<usize>(oy) * outW * 4;

        u32 ox = 0;
#if defined(__aarch64__) || defined(__ARM_NEON)
        if (step == 1 && !isPlanar && (cropLeft & 1) == 0 && static_cast<usize>((sy >> 1) * uvStride + dispW) <= uvAvail) {
            const int16x8_t v128 = vdupq_n_s16(128);
            const uint8x8_t vAlpha = vdup_n_u8(255);
            for (; ox + 8 <= outW; ox += 8) {
                uint8x8_t y8 = vld1_u8(yRow + ox);
                uint8x8_t uv8 = vld1_u8(uvRow + ox);
                uint8x8x2_t uzp = vuzp_u8(uv8, uv8);
                uint8x8x2_t uDup = vzip_u8(uzp.val[0], uzp.val[0]);
                uint8x8x2_t vDup = vzip_u8(uzp.val[1], uzp.val[1]);

                int16x8_t y16 = vreinterpretq_s16_u16(vmovl_u8(y8));
                int16x8_t u16 = vsubq_s16(vreinterpretq_s16_u16(vmovl_u8(uDup.val[0])), v128);
                int16x8_t v16 = vsubq_s16(vreinterpretq_s16_u16(vmovl_u8(vDup.val[0])), v128);

                int16x8_t r16 = vaddq_s16(y16, vshrq_n_s16(vmulq_n_s16(v16, 359), 8));
                int16x8_t g16 = vsubq_s16(y16, vshrq_n_s16(vaddq_s16(vmulq_n_s16(u16, 88), vmulq_n_s16(v16, 183)), 8));
                int16x8_t b16 = vaddq_s16(y16, vshrq_n_s16(vmulq_n_s16(u16, 454), 8));

                uint8x8x4_t rgba;
                rgba.val[0] = vqmovun_s16(r16);
                rgba.val[1] = vqmovun_s16(g16);
                rgba.val[2] = vqmovun_s16(b16);
                rgba.val[3] = vAlpha;
                vst4_u8(dst + ox * 4, rgba);
            }
        }
#endif
        for (; ox < outW; ++ox) {
            i32 sx = static_cast<i32>(ox * step);
            i32 Y = yRow[sx];
            i32 U = 128, V = 128;
            if (isPlanar) {
                usize cIdx = static_cast<usize>(sx >> 1);
                if (vRow && static_cast<usize>(vRow - uvBase) + cIdx < uvAvail) {
                    U = uvRow[cIdx];
                    V = vRow[cIdx];
                }
            } else {
                usize cIdx = static_cast<usize>(sx & ~1);
                if (static_cast<usize>(uvRow - uvBase) + cIdx + 1 < uvAvail) {
                    U = uvRow[cIdx];
                    V = uvRow[cIdx + 1];
                }
            }
            i32 dU = U - 128;
            i32 dV = V - 128;
            dst[ox * 4 + 0] = clampByte(Y + ((359 * dV) >> 8));
            dst[ox * 4 + 1] = clampByte(Y - ((88 * dU + 183 * dV) >> 8));
            dst[ox * 4 + 2] = clampByte(Y + ((454 * dU) >> 8));
            dst[ox * 4 + 3] = 255;
        }
    }
}


class AndroidMediaPlayer {
public:
    AndroidMediaPlayer(bool wantVideo)
        : m_wantVideo(wantVideo)
    {
    }

    ~AndroidMediaPlayer()
    {
        stopWorker();
        if (m_fileFd >= 0)
            close(m_fileFd);
    }

    bool initFromFile(StringView path, bool stillGrowing)
    {
        if (path.isEmpty() || path.length() >= sizeof(m_filePath))
            return false;
        memcpy(m_filePath, path.data(), path.length());
        m_filePath[path.length()] = '\0';
        m_fileFd = open(m_filePath, O_RDONLY | O_CLOEXEC);
        if (m_fileFd < 0)
            return false;
        __atomic_store_n(&m_fileGrowing, stillGrowing, __ATOMIC_RELEASE);
        return m_thread.start(&AndroidMediaPlayer::workerEntry, this, 512u * 1024u, "matterhorn.media");
    }

    bool initFromMse(u32 mseSessionId, const void* owner)
    {
        m_mse = findMseSession(mseSessionId, owner);
        if (!m_mse)
            return false;
        m_isMse = true;
        return m_thread.start(&AndroidMediaPlayer::workerEntry, this, 512u * 1024u, "matterhorn.mse");
    }

    void markFileComplete()
    {
        __atomic_store_n(&m_fileGrowing, false, __ATOMIC_RELEASE);
        platform::MutexLocker locker(m_mutex);
        m_wake.broadcast();
    }

    void configure(bool muted, double volume)
    {
        platform::MutexLocker locker(m_mutex);
        m_muted = muted;
        m_volume = static_cast<float>(volume < 0.0 ? 0.0 : (volume > 1.0 ? 1.0 : volume));
    }

    void setPlaybackRate(double rate)
    {
        if (rate <= 0.0625 || rate > 16.0)
            return;
        platform::MutexLocker locker(m_mutex);
        m_playbackRate = rate;
        m_clockAnchorMediaUs = m_currentTimeUs;
        m_clockAnchorRealUs = static_cast<i64>(platform::monotonicMicroseconds());
    }

    void play()
    {
        platform::MutexLocker locker(m_mutex);
        if (m_ended) {
            m_ended = false;
            m_seekTargetUs = 0;
            m_seekPending = true;
            m_currentTimeUs = 0;
        }
        m_playing = true;
        m_clockAnchorMediaUs = m_currentTimeUs;
        m_clockAnchorRealUs = static_cast<i64>(platform::monotonicMicroseconds());
        m_wake.broadcast();
    }

    void pause()
    {
        platform::MutexLocker locker(m_mutex);
        m_playing = false;
        m_wake.broadcast();
    }

    void seek(double seconds)
    {
        platform::MutexLocker locker(m_mutex);
        i64 targetUs = static_cast<i64>(seconds < 0.0 ? 0.0 : seconds * 1000000.0);
        m_seekTargetUs = targetUs;
        m_currentTimeUs = targetUs;
        m_clockAnchorMediaUs = targetUs;
        m_clockAnchorRealUs = static_cast<i64>(platform::monotonicMicroseconds());
        m_ended = false;
        m_seekPending = true;
        m_wake.broadcast();
    }

    Snapshot getSnapshot()
    {
        platform::MutexLocker locker(m_mutex);
        Snapshot s {};
        s.status = (!m_isMse && m_fileFd < 0) ? 2 : m_status;
        s.time = static_cast<double>(m_currentTimeUs) / 1000000.0;
        s.duration = m_durationSec;
        s.width = m_videoWidth;
        s.height = m_videoHeight;
        s.decodedFrames = m_decodedFrames;
        s.droppedFrames = m_droppedFrames;
        s.playing = m_playing && m_status == 1 && !m_ended;
        s.ended = m_ended;
        return s;
    }

    Ref<image::Image> takeLatestFrame()
    {
        platform::MutexLocker locker(m_mutex);
        if (!m_hasNewFrame)
            return {};
        m_hasNewFrame = false;
        return m_latestFrame;
    }

private:
    void stopWorker()
    {
        {
            platform::MutexLocker locker(m_mutex);
            m_stopping = true;
            m_wake.broadcast();
        }
        if (m_thread.isRunning())
            m_thread.join();
    }

    static void workerEntry(void* arg)
    {
        static_cast<AndroidMediaPlayer*>(arg)->runLoop();
    }

    static const char* softwareCodecNameFor(const char* mime)
    {
        if (strcmp(mime, "video/avc") == 0) return "c2.android.avc.decoder";
        if (strcmp(mime, "video/hevc") == 0) return "c2.android.hevc.decoder";
        if (strcmp(mime, "video/x-vnd.on2.vp9") == 0) return "c2.android.vp9.decoder";
        if (strcmp(mime, "video/x-vnd.on2.vp8") == 0) return "c2.android.vp8.decoder";
        if (strcmp(mime, "video/av01") == 0) return "c2.android.av1.decoder";
        if (strcmp(mime, "audio/mp4a-latm") == 0) return "c2.android.aac.decoder";
        if (strcmp(mime, "audio/opus") == 0) return "c2.android.opus.decoder";
        if (strcmp(mime, "audio/vorbis") == 0) return "c2.android.vorbis.decoder";
        if (strcmp(mime, "audio/mpeg") == 0) return "c2.android.mp3.decoder";
        return nullptr;
    }

    AMediaCodec* openMseDecoder(const NdkMediaApi& api, const MseDecoderConfig& trk, bool isAudio)
    {
        if (!api.codecAvailable || trk.codecMime[0] == '\0')
            return nullptr;
        AMediaFormat* fmt = api.formatNew();
        if (!fmt)
            return nullptr;
        api.formatSetString(fmt, "mime", trk.codecMime);
        if (!isAudio) {
            api.formatSetInt32(fmt, "width", static_cast<i32>(trk.width ? trk.width : 640));
            api.formatSetInt32(fmt, "height", static_cast<i32>(trk.height ? trk.height : 360));
        } else {
            api.formatSetInt32(fmt, "sample-rate", static_cast<i32>(trk.sampleRate ? trk.sampleRate : 44100));
            api.formatSetInt32(fmt, "channel-count", static_cast<i32>(trk.channelCount ? trk.channelCount : 2));
        }
        if (!trk.csd0.isEmpty())
            api.formatSetBuffer(fmt, "csd-0", trk.csd0.data(), trk.csd0.size());
        if (!trk.csd1.isEmpty())
            api.formatSetBuffer(fmt, "csd-1", trk.csd1.data(), trk.csd1.size());

        AMediaCodec* codec = api.codecCreateDecoderByType(trk.codecMime);
        if (codec) {
            if (api.codecConfigure(codec, fmt, nullptr, nullptr, 0) != 0 || api.codecStart(codec) != 0) {
                api.codecDelete(codec);
                codec = nullptr;
            }
        }
        if (!codec && api.codecCreateCodecByName) {
            if (const char* swName = softwareCodecNameFor(trk.codecMime)) {
                codec = api.codecCreateCodecByName(swName);
                if (codec && (api.codecConfigure(codec, fmt, nullptr, nullptr, 0) != 0 || api.codecStart(codec) != 0)) {
                    api.codecDelete(codec);
                    codec = nullptr;
                }
            }
        }
        api.formatDelete(fmt);
        return codec;
    }

    AAudioStream* openAudioOutput(const NdkMediaApi& api, i32 sampleRate, i32 channels)
    {
        if (!api.aaudioAvailable || sampleRate <= 0 || channels <= 0)
            return nullptr;
        AAudioStreamBuilder* builder = nullptr;
        if (api.aaudioCreateBuilder(&builder) != 0 || !builder)
            return nullptr;
        api.aaudioBuilderSetSampleRate(builder, sampleRate);
        api.aaudioBuilderSetChannelCount(builder, channels);
        api.aaudioBuilderSetFormat(builder, 1);
        api.aaudioBuilderSetPerformanceMode(builder, 12);
        AAudioStream* stream = nullptr;
        if (api.aaudioBuilderOpenStream(builder, &stream) == 0 && stream) {
            api.aaudioStreamRequestStart(stream);
        } else {
            stream = nullptr;
        }
        api.aaudioBuilderDelete(builder);
        return stream;
    }

    void decodeVideoOutput(const NdkMediaApi& api, AMediaCodec* videoCodec, Vector<u8, Pool::Image>& rgbaScratch, bool forceFirstFrame)
    {
        AMediaCodecBufferInfo info {};
        for (int drain = 0; drain < 4; ++drain) {
            ssize_t outIdx = api.codecDequeueOutputBuffer(videoCodec, &info, 0);
            if (outIdx == kInfoOutputFormatChanged) {
                AMediaFormat* outFmt = api.codecGetOutputFormat(videoCodec);
                if (outFmt) {
                    api.formatGetInt32(outFmt, "width", &m_outWidth);
                    api.formatGetInt32(outFmt, "height", &m_outHeight);
                    if (!api.formatGetInt32(outFmt, "stride", &m_outStride) || m_outStride <= 0)
                        m_outStride = m_outWidth;
                    if (!api.formatGetInt32(outFmt, "slice-height", &m_outSliceHeight) || m_outSliceHeight <= 0)
                        m_outSliceHeight = m_outHeight;
                    api.formatGetInt32(outFmt, "color-format", &m_outColorFmt);
                    i32 cL = 0, cT = 0, cR = 0, cB = 0;
                    if (api.formatGetInt32(outFmt, "crop-left", &cL) && api.formatGetInt32(outFmt, "crop-right", &cR)
                        && api.formatGetInt32(outFmt, "crop-top", &cT) && api.formatGetInt32(outFmt, "crop-bottom", &cB)
                        && cR >= cL && cB >= cT) {
                        m_cropLeft = cL;
                        m_cropTop = cT;
                        m_dispWidth = cR - cL + 1;
                        m_dispHeight = cB - cT + 1;
                    } else {
                        m_cropLeft = 0;
                        m_cropTop = 0;
                        m_dispWidth = m_outWidth;
                        m_dispHeight = m_outHeight;
                    }
                    api.formatDelete(outFmt);
                    platform::MutexLocker locker(m_mutex);
                    if (m_dispWidth > 0) m_videoWidth = static_cast<u32>(m_dispWidth);
                    if (m_dispHeight > 0) m_videoHeight = static_cast<u32>(m_dispHeight);
                }
                continue;
            }
            if (outIdx < 0)
                break;

            if (info.flags & kMediaCodecFlagEndOfStream)
                m_videoOutputEos = true;

            bool shouldRender = (info.size > 0 && m_dispWidth > 0 && m_dispHeight > 0);
            if (shouldRender) {
                i64 clockUs = currentMediaClockUs();
                i64 deltaUs = info.presentationTimeUs - clockUs;

                if (!forceFirstFrame && m_hasDecodedFirstFrame && deltaUs < -65000) {
                    platform::MutexLocker locker(m_mutex);
                    ++m_droppedFrames;
                    api.codecReleaseOutputBuffer(videoCodec, static_cast<size_t>(outIdx), false);
                    continue;
                }
                if (!forceFirstFrame && m_hasDecodedFirstFrame && deltaUs > 8000 && deltaUs < 250000) {
                    usleep(static_cast<useconds_t>(deltaUs > 16000 ? 12000 : deltaUs));
                }

                size_t outBufSize = 0;
                u8* outBuf = api.codecGetOutputBuffer(videoCodec, static_cast<size_t>(outIdx), &outBufSize);
                usize validBytes = (outBufSize >= static_cast<usize>(info.size)) ? outBufSize : static_cast<usize>(info.size);
                if (outBuf && validBytes > 0) {
                    u32 step = (m_dispWidth > 1280 || m_dispHeight > 1280) ? 2u : 1u;
                    u32 outW = static_cast<u32>(m_dispWidth) / step;
                    u32 outH = static_cast<u32>(m_dispHeight) / step;
                    if (outW > 0 && outH > 0) {
                        rgbaScratch.resize(static_cast<usize>(outW) * outH * 4);
                        convertYuv420ToRgba(
                            outBuf,
                            validBytes,
                            m_outColorFmt,
                            m_outStride > 0 ? m_outStride : m_dispWidth,
                            m_outSliceHeight > 0 ? m_outSliceHeight : m_dispHeight,
                            m_cropLeft,
                            m_cropTop,
                            m_dispWidth,
                            m_dispHeight,
                            step,
                            rgbaScratch.data());
                        Ref<image::Image> img = image::Image::createFromRgba(outW, outH, rgbaScratch.data());
                        img->setOriginClean(true);

                        platform::MutexLocker locker(m_mutex);
                        m_latestFrame = move(img);
                        m_hasNewFrame = true;
                        m_hasDecodedFirstFrame = true;
                        ++m_decodedFrames;
                        if (m_status == 0)
                            m_status = 1;
                        if (info.presentationTimeUs > m_currentTimeUs || !m_playing)
                            m_currentTimeUs = info.presentationTimeUs;
                    }
                }
            }
            api.codecReleaseOutputBuffer(videoCodec, static_cast<size_t>(outIdx), false);
            if (forceFirstFrame && m_hasDecodedFirstFrame)
                break;
        }
    }

    void decodeAudioOutput(const NdkMediaApi& api, AMediaCodec* audioCodec, AAudioStream*& aaudioStream, Vector<i16, Pool::Image>& pcmScratch)
    {
        AMediaCodecBufferInfo info {};
        for (int drain = 0; drain < 6; ++drain) {
            ssize_t outIdx = api.codecDequeueOutputBuffer(audioCodec, &info, 0);
            if (outIdx == kInfoOutputFormatChanged) {
                AMediaFormat* fmt = api.codecGetOutputFormat(audioCodec);
                if (fmt) {
                    api.formatGetInt32(fmt, "sample-rate", &m_audioOutRate);
                    api.formatGetInt32(fmt, "channel-count", &m_audioOutChannels);
                    if (!api.formatGetInt32(fmt, "pcm-encoding", &m_audioPcmEncoding))
                        m_audioPcmEncoding = 2;
                    api.formatDelete(fmt);
                    if (aaudioStream) {
                        api.aaudioStreamClose(aaudioStream);
                        aaudioStream = nullptr;
                    }
                    aaudioStream = openAudioOutput(api, m_audioOutRate, m_audioOutChannels);
                }
                continue;
            }
            if (outIdx < 0)
                break;

            if (info.flags & kMediaCodecFlagEndOfStream)
                m_audioOutputEos = true;

            if (info.size > 0 && aaudioStream && m_audioOutChannels > 0) {
                bool muted = false;
                float vol = 1.0f;
                bool playing = false;
                {
                    platform::MutexLocker locker(m_mutex);
                    muted = m_muted;
                    vol = m_volume;
                    playing = m_playing;
                    if (m_status == 0)
                        m_status = 1;
                }
                if (playing) {
                    size_t outSize = 0;
                    u8* outPtr = api.codecGetOutputBuffer(audioCodec, static_cast<size_t>(outIdx), &outSize);
                    if (outPtr && info.size > 0) {
                        const u8* raw = outPtr;
                        float gain = muted ? 0.0f : vol;
                        if (m_audioPcmEncoding == 4) {
                            usize sampleCount = static_cast<usize>(info.size) / sizeof(float);
                            const float* flt = reinterpret_cast<const float*>(raw);
                            pcmScratch.resize(sampleCount);
                            for (usize i = 0; i < sampleCount; ++i) {
                                float v = flt[i] * gain * 32767.0f;
                                if (v > 32767.0f) v = 32767.0f;
                                if (v < -32768.0f) v = -32768.0f;
                                pcmScratch[i] = static_cast<i16>(v);
                            }
                            i32 frames = static_cast<i32>(sampleCount / static_cast<usize>(m_audioOutChannels));
                            api.aaudioStreamWrite(aaudioStream, pcmScratch.data(), frames, 20000000ll);
                        } else {
                            usize sampleCount = static_cast<usize>(info.size) / sizeof(i16);
                            const i16* src16 = reinterpret_cast<const i16*>(raw);
                            pcmScratch.resize(sampleCount);
                            for (usize i = 0; i < sampleCount; ++i)
                                pcmScratch[i] = static_cast<i16>(src16[i] * gain);
                            i32 frames = static_cast<i32>(sampleCount / static_cast<usize>(m_audioOutChannels));
                            api.aaudioStreamWrite(aaudioStream, pcmScratch.data(), frames, 20000000ll);
                        }
                    }
                }
            }
            api.codecReleaseOutputBuffer(audioCodec, static_cast<size_t>(outIdx), false);
        }
    }

    i64 currentMediaClockUs()
    {
        platform::MutexLocker locker(m_mutex);
        if (!m_playing)
            return m_currentTimeUs;
        i64 nowRealUs = static_cast<i64>(platform::monotonicMicroseconds());
        i64 elapsedReal = nowRealUs - m_clockAnchorRealUs;
        if (elapsedReal < 0)
            elapsedReal = 0;
        i64 mediaUs = m_clockAnchorMediaUs + static_cast<i64>(static_cast<double>(elapsedReal) * m_playbackRate);
        m_currentTimeUs = mediaUs;
        return mediaUs;
    }

    void runLoop()
    {
        const NdkMediaApi& api = ensureMediaApi();
        if (!api.available) {
            platform::MutexLocker locker(m_mutex);
            m_status = 2;
            return;
        }

        if (m_isMse)
            runMseLoop(api);
        else
            runExtractorLoop(api);
    }

    void runMseLoop(const NdkMediaApi& api)
    {
        AMediaCodec* videoCodec = nullptr;
        AMediaCodec* audioCodec = nullptr;
        AAudioStream* aaudioStream = nullptr;
        Vector<u8, Pool::Image> rgbaScratch;
        Vector<i16, Pool::Image> pcmScratch;

        struct MseCursor {
            usize next { 0 };
            u32 selection { 0 };
            bool flush { false };
            u64 configuration { 0 };
            u64 revision { 0 };
            bool sentEos { false };
        };
        MseCursor videoCursor, audioCursor;
        bool streamEnded = false;
        for (;;) {
            bool stopping = false;
            bool playing = false;
            bool seekPending = false;
            i64 seekTargetUs = 0;
            {
                platform::MutexLocker locker(m_mutex);
                stopping = m_stopping;
                playing = m_playing;
                seekPending = m_seekPending;
                seekTargetUs = m_seekTargetUs;
                m_seekPending = false;
            }
            if (stopping)
                break;

            bool hasWork = false;
            const i64 position = seekPending ? seekTargetUs : currentMediaClockUs();
            {
                platform::MutexLocker mseLock(m_mse->mutex);
                if (m_mse->closed)
                    break;
                m_mse->playbackUs = position;
                auto* video = m_wantVideo ? m_mse->track(false) : nullptr;
                auto* audio = m_mse->track(true);
                {
                    platform::MutexLocker locker(m_mutex);
                    if (!isnan(m_mse->durationSec))
                        m_durationSec = m_mse->durationSec;
                    if (video) {
                        m_videoWidth = video->width;
                        m_videoHeight = video->height;
                    }
                    if ((audio || video) && m_status == 0)
                        m_status = 1;
                    if (streamEnded && !m_mse->ended)
                        m_ended = false;
                    streamEnded = m_mse->ended;
                    if (m_mse->error) {
                        m_status = m_mse->error == 1 ? 3 : 4;
                        m_playing = false;
                        break;
                    }
                }

                auto feed = [&](MseTrackStream* track, bool isAudio, AMediaCodec*& codec, MseCursor& state, bool enable) {
                    const u32 selection = isAudio ? m_mse->audioSelection : m_mse->videoSelection;
                    if (selection != state.selection || (track && (seekPending || state.revision != track->revision))) {
                        state.selection = selection;
                        state.next = track ? track->seek(position) : 0;
                        state.revision = track ? track->revision : 0;
                        state.flush = true;
                    }
                    const MseDecoderConfig* config = nullptr;
                    if (track)
                        config = state.next < track->samples.size() ? track->samples[state.next].config.get() : track->config.get();
                    const u64 configuration = config ? config->generation : 0;
                    if (configuration != state.configuration) {
                        if (codec) {
                            api.codecStop(codec);
                            api.codecDelete(codec);
                        }
                        codec = config ? openMseDecoder(api, *config, isAudio) : nullptr;
                        state.configuration = configuration;
                        if (config && !codec) {
                            platform::MutexLocker locker(m_mutex);
                            m_status = 2;
                            m_playing = false;
                        }
                        state.flush = false;
                        state.sentEos = false;
                        if (isAudio && aaudioStream) {
                            api.aaudioStreamClose(aaudioStream);
                            aaudioStream = nullptr;
                        }
                        if (isAudio)
                            m_audioOutputEos = false;
                        else
                            m_videoOutputEos = false;
                    }
                    if (!track || !codec)
                        return;
                    if (state.flush || (state.sentEos && !m_mse->ended)) {
                        api.codecFlush(codec);
                        api.codecStart(codec);
                        state.flush = false;
                        state.sentEos = false;
                        if (isAudio)
                            m_audioOutputEos = false;
                        else
                            m_videoOutputEos = false;
                    }
                    if (!enable)
                        return;
                    for (int burst = 0; burst < 4 && !state.sentEos; ++burst) {
                        const bool eos = state.next == track->samples.size();
                        if (eos && !m_mse->ended)
                            break;
                        if (!eos && track->samples[state.next].config->generation != state.configuration)
                            break;
                        const ssize_t index = api.codecDequeueInputBuffer(codec, 0);
                        if (index < 0)
                            break;
                        if (eos) {
                            api.codecQueueInputBuffer(codec, index, 0, 0, 0, kMediaCodecFlagEndOfStream);
                            state.sentEos = true;
                            hasWork = true;
                            break;
                        }
                        size_t capacity = 0;
                        auto* storage = api.codecGetInputBuffer(codec, static_cast<usize>(index), &capacity);
                        const auto& sample = track->samples[state.next];
                        usize written = sample.bytes.size();
                        const bool annexB = !isAudio && (!strcmp(config->codecMime, "video/avc")
                            || !strcmp(config->codecMime, "video/hevc"));
                        bool fits = storage && (annexB
                            ? writeAnnexB(sample, config->nalLengthSize, storage, capacity, written)
                            : written <= capacity);
                        if (fits && !annexB)
                            memcpy(storage, sample.bytes.data(), written);
                        if (!fits) {
                            api.codecQueueInputBuffer(codec, index, 0, 0, 0, kMediaCodecFlagEndOfStream);
                            state.sentEos = true;
                            platform::MutexLocker locker(m_mutex);
                            m_status = 2;
                            m_playing = false;
                            break;
                        }
                        api.codecQueueInputBuffer(codec, index, 0, written, static_cast<u64>(sample.ptsUs), 0);
                        ++state.next;
                        hasWork = true;
                    }
                };
                feed(video, false, videoCodec, videoCursor, playing || !m_hasDecodedFirstFrame);
                feed(audio, true, audioCodec, audioCursor, playing);
            }

            if (videoCodec && (playing || !m_hasDecodedFirstFrame)) {
                decodeVideoOutput(api, videoCodec, rgbaScratch, !m_hasDecodedFirstFrame);
                hasWork = true;
            }
            if (audioCodec && playing) {
                decodeAudioOutput(api, audioCodec, aaudioStream, pcmScratch);
                hasWork = true;
            }

            if (playing) {
                i64 nowUs = currentMediaClockUs();
                platform::MutexLocker mseLock(m_mse->mutex);
                if (m_mse->ended && static_cast<double>(nowUs) / 1000000.0 >= m_mse->durationSec) {
                    platform::MutexLocker locker(m_mutex);
                    m_ended = true;
                    m_playing = false;
                }
            }

            if (!playing && m_hasDecodedFirstFrame) {
                platform::MutexLocker locker(m_mutex);
                if (!m_stopping && !m_playing && !m_seekPending)
                    m_wake.waitFor(m_mutex, 40);
            } else if (!hasWork) {
                usleep(4000);
            } else {
                usleep(2000);
            }
        }

        if (aaudioStream) api.aaudioStreamClose(aaudioStream);
        if (videoCodec) { api.codecStop(videoCodec); api.codecDelete(videoCodec); }
        if (audioCodec) { api.codecStop(audioCodec); api.codecDelete(audioCodec); }
    }

    void runExtractorLoop(const NdkMediaApi& api)
    {
        AMediaExtractor* extractor = nullptr;
        for (int attempt = 0; attempt < 60; ++attempt) {
            {
                platform::MutexLocker locker(m_mutex);
                if (m_stopping)
                    return;
            }
            struct stat st {};
            if (fstat(m_fileFd, &st) == 0 && st.st_size > 256) {
                extractor = api.extractorNew();
                if (extractor && api.extractorSetDataSourceFd(extractor, m_fileFd, 0, st.st_size) == 0
                    && api.extractorGetTrackCount(extractor) > 0) {
                    break;
                }
                if (extractor) {
                    api.extractorDelete(extractor);
                    extractor = nullptr;
                }
            }
            if (!__atomic_load_n(&m_fileGrowing, __ATOMIC_ACQUIRE))
                break;
            usleep(60000);
        }

        if (!extractor) {
            platform::MutexLocker locker(m_mutex);
            m_status = 2;
            return;
        }

        int videoTrack = -1;
        int audioTrack = -1;
        AMediaCodec* videoCodec = nullptr;
        AMediaCodec* audioCodec = nullptr;
        AAudioStream* aaudioStream = nullptr;

        size_t trackCount = api.extractorGetTrackCount(extractor);
        for (size_t i = 0; i < trackCount; ++i) {
            AMediaFormat* fmt = api.extractorGetTrackFormat(extractor, i);
            if (!fmt)
                continue;
            const char* mime = nullptr;
            if (api.formatGetString(fmt, "mime", &mime) && mime) {
                i64 durUs = 0;
                if (api.formatGetInt64(fmt, "durationUs", &durUs) && durUs > 0) {
                    double durS = static_cast<double>(durUs) / 1000000.0;
                    platform::MutexLocker locker(m_mutex);
                    if (isnan(m_durationSec) || durS > m_durationSec)
                        m_durationSec = durS;
                }
                if (api.codecAvailable && m_wantVideo && videoTrack < 0 && strncmp(mime, "video/", 6) == 0) {
                    i32 w = 0, h = 0;
                    api.formatGetInt32(fmt, "width", &w);
                    api.formatGetInt32(fmt, "height", &h);
                    videoCodec = api.codecCreateDecoderByType(mime);
                    if (videoCodec && (api.codecConfigure(videoCodec, fmt, nullptr, nullptr, 0) != 0 || api.codecStart(videoCodec) != 0)) {
                        api.codecDelete(videoCodec);
                        videoCodec = nullptr;
                    }
                    if (!videoCodec && api.codecCreateCodecByName) {
                        if (const char* swName = softwareCodecNameFor(mime)) {
                            videoCodec = api.codecCreateCodecByName(swName);
                            if (videoCodec && (api.codecConfigure(videoCodec, fmt, nullptr, nullptr, 0) != 0 || api.codecStart(videoCodec) != 0)) {
                                api.codecDelete(videoCodec);
                                videoCodec = nullptr;
                            }
                        }
                    }
                    if (videoCodec) {
                        videoTrack = static_cast<int>(i);
                        api.extractorSelectTrack(extractor, i);
                        platform::MutexLocker locker(m_mutex);
                        m_videoWidth = w > 0 ? static_cast<u32>(w) : 0;
                        m_videoHeight = h > 0 ? static_cast<u32>(h) : 0;
                        m_dispWidth = w;
                        m_dispHeight = h;
                    }
                } else if (api.codecAvailable && audioTrack < 0 && strncmp(mime, "audio/", 6) == 0) {
                    audioCodec = api.codecCreateDecoderByType(mime);
                    if (audioCodec && api.codecConfigure(audioCodec, fmt, nullptr, nullptr, 0) == 0 && api.codecStart(audioCodec) == 0) {
                        audioTrack = static_cast<int>(i);
                        api.extractorSelectTrack(extractor, i);
                    } else if (audioCodec) {
                        api.codecDelete(audioCodec);
                        audioCodec = nullptr;
                    }
                }
            }
            api.formatDelete(fmt);
        }

        if (!videoCodec && !audioCodec) {
            api.extractorDelete(extractor);
            platform::MutexLocker locker(m_mutex);
            m_status = 2;
            return;
        }

        {
            platform::MutexLocker locker(m_mutex);
            m_status = 1;
        }

        Vector<u8, Pool::Image> rgbaScratch;
        Vector<i16, Pool::Image> pcmScratch;
        bool inputEos = false;

        for (;;) {
            bool stopping = false;
            bool playing = false;
            bool seekPending = false;
            i64 seekTargetUs = 0;
            {
                platform::MutexLocker locker(m_mutex);
                stopping = m_stopping;
                playing = m_playing;
                seekPending = m_seekPending;
                seekTargetUs = m_seekTargetUs;
                m_seekPending = false;
            }
            if (stopping)
                break;

            if (seekPending) {
                api.extractorSeekTo(extractor, seekTargetUs, 0);
                if (videoCodec) { api.codecFlush(videoCodec); api.codecStart(videoCodec); }
                if (audioCodec) { api.codecFlush(audioCodec); api.codecStart(audioCodec); }
                inputEos = false;
                m_videoOutputEos = false;
                m_audioOutputEos = false;
            }

            if ((playing || !m_hasDecodedFirstFrame) && !inputEos) {
                int sTrack = api.extractorGetSampleTrackIndex(extractor);
                if (sTrack < 0) {
                    if (__atomic_load_n(&m_fileGrowing, __ATOMIC_ACQUIRE)) {
                        struct stat st {};
                        if (fstat(m_fileFd, &st) == 0 && st.st_size > m_lastKnownFileSize) {
                            m_lastKnownFileSize = st.st_size;
                            i64 resumeUs = currentMediaClockUs();
                            AMediaExtractor* fresh = api.extractorNew();
                            if (fresh && api.extractorSetDataSourceFd(fresh, m_fileFd, 0, st.st_size) == 0) {
                                if (videoTrack >= 0) api.extractorSelectTrack(fresh, static_cast<size_t>(videoTrack));
                                if (audioTrack >= 0) api.extractorSelectTrack(fresh, static_cast<size_t>(audioTrack));
                                api.extractorSeekTo(fresh, resumeUs, 2);
                                api.extractorDelete(extractor);
                                extractor = fresh;
                            } else if (fresh) {
                                api.extractorDelete(fresh);
                            }
                        }
                        usleep(10000);
                    } else {
                        inputEos = true;
                        if (videoCodec) {
                            ssize_t idx = api.codecDequeueInputBuffer(videoCodec, 2000);
                            if (idx >= 0) api.codecQueueInputBuffer(videoCodec, static_cast<size_t>(idx), 0, 0, 0, kMediaCodecFlagEndOfStream);
                        }
                        if (audioCodec) {
                            ssize_t idx = api.codecDequeueInputBuffer(audioCodec, 2000);
                            if (idx >= 0) api.codecQueueInputBuffer(audioCodec, static_cast<size_t>(idx), 0, 0, 0, kMediaCodecFlagEndOfStream);
                        }
                    }
                } else {
                    AMediaCodec* targetCodec = (sTrack == videoTrack) ? videoCodec : ((sTrack == audioTrack) ? audioCodec : nullptr);
                    if (targetCodec) {
                        ssize_t inIdx = api.codecDequeueInputBuffer(targetCodec, 1000);
                        if (inIdx >= 0) {
                            size_t cap = 0;
                            u8* inBuf = api.codecGetInputBuffer(targetCodec, static_cast<size_t>(inIdx), &cap);
                            ssize_t n = inBuf ? api.extractorReadSampleData(extractor, inBuf, cap) : -1;
                            if (n < 0)
                                n = 0;
                            i64 pts = api.extractorGetSampleTime(extractor);
                            api.codecQueueInputBuffer(targetCodec, static_cast<size_t>(inIdx), 0, static_cast<size_t>(n), static_cast<u64>(pts < 0 ? 0 : pts), 0);
                            api.extractorAdvance(extractor);
                        }
                    } else {
                        api.extractorAdvance(extractor);
                    }
                }
            }

            if (videoCodec && (playing || !m_hasDecodedFirstFrame))
                decodeVideoOutput(api, videoCodec, rgbaScratch, !m_hasDecodedFirstFrame);
            if (audioCodec && playing)
                decodeAudioOutput(api, audioCodec, aaudioStream, pcmScratch);

            bool allDone = inputEos
                && (!videoCodec || m_videoOutputEos)
                && (!audioCodec || m_audioOutputEos);
            if (allDone && playing) {
                platform::MutexLocker locker(m_mutex);
                m_ended = true;
                m_playing = false;
            }

            if (!playing && m_hasDecodedFirstFrame) {
                platform::MutexLocker locker(m_mutex);
                if (!m_stopping && !m_playing && !m_seekPending)
                    m_wake.waitFor(m_mutex, 40);
            } else {
                usleep(2000);
            }
        }

        if (aaudioStream) api.aaudioStreamClose(aaudioStream);
        if (videoCodec) { api.codecStop(videoCodec); api.codecDelete(videoCodec); }
        if (audioCodec) { api.codecStop(audioCodec); api.codecDelete(audioCodec); }
        api.extractorDelete(extractor);
    }

    bool m_wantVideo { true };
    bool m_isMse { false };
    Ref<MseSession> m_mse;
    char m_filePath[768] {};
    int m_fileFd { -1 };
    bool m_fileGrowing { false };
    off_t m_lastKnownFileSize { 0 };

    platform::Thread m_thread;
    platform::Mutex m_mutex;
    platform::ConditionVariable m_wake;

    bool m_stopping { false };
    bool m_playing { false };
    bool m_ended { false };
    bool m_muted { false };
    float m_volume { 1.0f };
    double m_playbackRate { 1.0 };
    u8 m_status { 0 };

    i64 m_currentTimeUs { 0 };
    i64 m_clockAnchorMediaUs { 0 };
    i64 m_clockAnchorRealUs { 0 };
    double m_durationSec { __builtin_nan("") };
    bool m_seekPending { false };
    i64 m_seekTargetUs { 0 };

    u32 m_videoWidth { 0 };
    u32 m_videoHeight { 0 };
    u32 m_decodedFrames { 0 };
    u32 m_droppedFrames { 0 };
    bool m_hasDecodedFirstFrame { false };
    bool m_hasNewFrame { false };
    Ref<image::Image> m_latestFrame;

    i32 m_outWidth { 0 };
    i32 m_outHeight { 0 };
    i32 m_outStride { 0 };
    i32 m_outSliceHeight { 0 };
    i32 m_outColorFmt { kColorFormatYUV420SemiPlanar };
    i32 m_cropLeft { 0 };
    i32 m_cropTop { 0 };
    i32 m_dispWidth { 0 };
    i32 m_dispHeight { 0 };
    bool m_videoOutputEos { false };

    i32 m_audioOutRate { 44100 };
    i32 m_audioOutChannels { 2 };
    i32 m_audioPcmEncoding { 2 };
    bool m_audioOutputEos { false };
};

}


void notifyJvmLoaded()
{
    __atomic_store_n(&g_jvmLoaded, true, __ATOMIC_RELEASE);
    pthread_mutex_lock(&g_apiMutex);
    if (g_api.initialized && g_api.available)
        g_api.codecAvailable = true;
    pthread_mutex_unlock(&g_apiMutex);
}

bool available()
{
    return ensureMediaApi().available;
}

bool plays(StringView type, StringView codecs)
{
    static const StringView kTypes[] = { "audio/mpeg", "audio/mp3", "audio/aac", "audio/mp4", "audio/webm", "audio/ogg", "audio/wav", "audio/x-wav",
        "video/mp4", "video/webm", "video/3gpp", "video/quicktime", "application/vnd.apple.mpegurl", "application/x-mpegurl" };
    static const StringView kCodecs[] = { "avc1", "avc3", "hev1", "hvc1", "vp8", "vp9", "vp09", "av01", "mp4a", "opus", "vorbis", "flac", "aac", "mp3" };
    return available() && matchesMediaType({ kTypes, sizeof(kTypes) / sizeof(*kTypes) }, { kCodecs, sizeof(kCodecs) / sizeof(*kCodecs) }, type, codecs);
}

void* create(StringView, bool video)
{
    if (!available())
        return nullptr;
    return constructAt<AndroidMediaPlayer>(memory::allocate(Pool::Image, sizeof(AndroidMediaPlayer)), video);
}

void* createMsePlayer(StringView source, bool video, const void* owner)
{
    if (!available() || !owner)
        return nullptr;
    const u32 session = mseSessionOf(source);
    if (!session)
        return nullptr;
    auto* player = constructAt<AndroidMediaPlayer>(memory::allocate(Pool::Image, sizeof(AndroidMediaPlayer)), video);
    if (player->initFromMse(session, owner))
        return player;
    destroyAt(player);
    memory::deallocate(Pool::Image, player, sizeof(AndroidMediaPlayer));
    return nullptr;
}

void* createFile(StringView path, bool video, bool stillGrowing)
{
    if (!available())
        return nullptr;
    auto* player = constructAt<AndroidMediaPlayer>(memory::allocate(Pool::Image, sizeof(AndroidMediaPlayer)), video);
    if (!player->initFromFile(path, stillGrowing)) {
        destroyAt(player);
        memory::deallocate(Pool::Image, player, sizeof(AndroidMediaPlayer));
        return nullptr;
    }
    return player;
}

void markFileComplete(void* player)
{
    if (player)
        static_cast<AndroidMediaPlayer*>(player)->markFileComplete();
}

void destroy(void* player)
{
    if (!player)
        return;
    auto* p = static_cast<AndroidMediaPlayer*>(player);
    destroyAt(p);
    memory::deallocate(Pool::Image, p, sizeof(AndroidMediaPlayer));
}

void configure(void* player, bool muted, double volume)
{
    if (player)
        static_cast<AndroidMediaPlayer*>(player)->configure(muted, volume);
}

void setPlaybackRate(void* player, double rate)
{
    if (player)
        static_cast<AndroidMediaPlayer*>(player)->setPlaybackRate(rate);
}

void play(void* player)
{
    if (player)
        static_cast<AndroidMediaPlayer*>(player)->play();
}

void pause(void* player)
{
    if (player)
        static_cast<AndroidMediaPlayer*>(player)->pause();
}

void seek(void* player, double seconds)
{
    if (player)
        static_cast<AndroidMediaPlayer*>(player)->seek(seconds);
}

Snapshot snapshot(void* player)
{
    if (!player)
        return {};
    auto* p = static_cast<AndroidMediaPlayer*>(player);
    Snapshot s = p->getSnapshot();
    return s;
}

Ref<image::LiveSurface> surface(void*, u32, u32)
{
    return {};
}

Ref<image::Image> frame(void* player, FrameUse)
{
    if (!player)
        return {};
    return static_cast<AndroidMediaPlayer*>(player)->takeLatestFrame();
}


}

#endif
