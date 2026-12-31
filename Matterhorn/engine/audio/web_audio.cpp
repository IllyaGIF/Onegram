#include "media/media_source.h"
#include "audio/web_audio.h"

#include "base/compiler.h"
#include "base/memory.h"
#include "base/string_view.h"
#include "base/vector.h"
#include "media_backend.h"

#include <math.h>
#include "js/js.h"
#include <string.h>

namespace mh::audio {

namespace {

constexpr double kTwoPi = 6.28318530717958647692;

bool extractBytes(js::Context* ctx, js::Value val, const u8*& ptr, usize& len)
{
    if (!js::isObject(val)) {
        js::throwTypeError(ctx, "Expected BufferSource");
        return false;
    }
    size_t abLen = 0;
    uint8_t* ab = js::arrayBufferBytes(ctx, &abLen, val);
    if (ab) {
        ptr = ab;
        len = abLen;
        return true;
    }
    if (js::hasException(ctx))
        js::takeException(ctx);

    size_t off = 0, byteLen = 0, elem = 0;
    js::Value buf = js::typedArrayBuffer(ctx, val, &off, &byteLen, &elem);
    if (!js::isException(buf)) {
        size_t total = 0;
        uint8_t* base = js::arrayBufferBytes(ctx, &total, buf);
        if (base && off <= total && byteLen <= total - off) {
            ptr = base + off;
            len = byteLen;
            return true;
        }
    }
    if (js::hasException(ctx))
        js::takeException(ctx);
    js::throwTypeError(ctx, "Expected ArrayBuffer or TypedArray");
    return false;
}

u16 readLe16(const u8* p)
{
    return static_cast<u16>(p[0] | (static_cast<u16>(p[1]) << 8));
}

u32 readLe32(const u8* p)
{
    return static_cast<u32>(p[0])
        | (static_cast<u32>(p[1]) << 8)
        | (static_cast<u32>(p[2]) << 16)
        | (static_cast<u32>(p[3]) << 24);
}

js::Value decodeAudioBuffer(js::Context* ctx, const u8* bytes, usize len)
{
    if (len < 12)
        return js::throwDOMException(ctx, "EncodingError", "Audio buffer too short to decode");

    Vector<u8, Pool::Script> owned;
    owned.append(bytes, len);
    bytes = owned.data();

    if (len >= 44 && memcmp(bytes, "RIFF", 4) == 0 && memcmp(bytes + 8, "WAVE", 4) == 0) {
        u16 audioFormat = 0;
        u16 numChannels = 0;
        u32 sampleRate = 0;
        u16 bitsPerSample = 0;
        const u8* dataPtr = nullptr;
        u32 dataBytes = 0;

        usize pos = 12;
        while (pos + 8 <= len) {
            const u8* chunkHdr = bytes + pos;
            u32 chunkSize = readLe32(chunkHdr + 4);
            pos += 8;
            if (chunkSize > len - pos)
                chunkSize = static_cast<u32>(len - pos);

            if (memcmp(chunkHdr, "fmt ", 4) == 0 && chunkSize >= 16) {
                audioFormat = readLe16(bytes + pos);
                numChannels = readLe16(bytes + pos + 2);
                sampleRate = readLe32(bytes + pos + 4);
                bitsPerSample = readLe16(bytes + pos + 14);
                if (audioFormat == 0xFFFE && chunkSize >= 40)
                    audioFormat = readLe16(bytes + pos + 24);
            } else if (memcmp(chunkHdr, "data", 4) == 0) {
                dataPtr = bytes + pos;
                dataBytes = chunkSize;
                break;
            }
            pos += chunkSize + (chunkSize & 1u);
        }

        if (!dataPtr || numChannels == 0 || numChannels > 32 || sampleRate < 3000 || sampleRate > 768000)
            return js::throwDOMException(ctx, "EncodingError", "Invalid WAV format header");
        if (audioFormat != 1 && audioFormat != 3)
            return js::throwDOMException(ctx, "EncodingError", "Unsupported WAV codec format");

        u32 bytesPerSample = bitsPerSample / 8u;
        if (bytesPerSample == 0 || bytesPerSample > 8)
            return js::throwDOMException(ctx, "EncodingError", "Unsupported WAV bit depth");
        u32 frameSize = bytesPerSample * numChannels;
        u32 frameCount = dataBytes / frameSize;

        js::Value out = js::newObject(ctx);
        js::setProperty(ctx, out, "sampleRate", js::newUint32(ctx, sampleRate));
        js::setProperty(ctx, out, "length", js::newUint32(ctx, frameCount));
        js::Value channelsArr = js::newArray(ctx);

        Vector<float, Pool::Script> chSamples;
        chSamples.resize(frameCount ? frameCount : 1);

        for (u16 ch = 0; ch < numChannels; ++ch) {
            for (u32 f = 0; f < frameCount; ++f) {
                const u8* s = dataPtr + static_cast<usize>(f) * frameSize + static_cast<usize>(ch) * bytesPerSample;
                float val = 0.0f;
                if (audioFormat == 1) {
                    if (bitsPerSample == 8) {
                        val = (static_cast<int>(s[0]) - 128) / 128.0f;
                    } else if (bitsPerSample == 16) {
                        i16 v16 = static_cast<i16>(readLe16(s));
                        val = v16 / 32768.0f;
                    } else if (bitsPerSample == 24) {
                        i32 v24 = static_cast<i32>(s[0] | (static_cast<u32>(s[1]) << 8) | (static_cast<u32>(s[2]) << 16));
                        if (v24 & 0x800000)
                            v24 |= ~0xFFFFFF;
                        val = v24 / 8388608.0f;
                    } else if (bitsPerSample == 32) {
                        i32 v32 = static_cast<i32>(readLe32(s));
                        val = static_cast<float>(v32 / 2147483648.0);
                    }
                } else if (audioFormat == 3) {
                    if (bitsPerSample == 32) {
                        memcpy(&val, s, 4);
                    } else if (bitsPerSample == 64) {
                        double d = 0.0;
                        memcpy(&d, s, 8);
                        val = static_cast<float>(d);
                    }
                }
                chSamples[f] = val;
            }
            js::Value ab = js::newArrayBufferCopy(ctx, reinterpret_cast<const u8*>(chSamples.data()), static_cast<size_t>(frameCount) * sizeof(float));
            js::setElement(ctx, channelsArr, ch, ab);
        }
        js::setProperty(ctx, out, "channels", channelsArr);
        return out;
    }

    return js::throwDOMException(ctx, "EncodingError", "Unsupported audio container format");
}

js::Value computeAnalyserFft(js::Context* ctx, int argc, js::Value* argv)
{
    if (argc < 6)
        return js::throwTypeError(ctx, "Invalid computeFft args");
    const u8 *timeBytes = nullptr, *prevBytes = nullptr;
    usize timeByteLen = 0, prevByteLen = 0;
    uint32_t fftSize = 2048;
    double smoothing = 0.8, minDb = -100.0, maxDb = -30.0;
    if (js::toUint32(ctx, &fftSize, argv[1]) < 0
        || js::toFloat64(ctx, &smoothing, argv[2]) < 0
        || js::toFloat64(ctx, &minDb, argv[4]) < 0
        || js::toFloat64(ctx, &maxDb, argv[5]) < 0
        || !extractBytes(ctx, argv[0], timeBytes, timeByteLen)
        || !extractBytes(ctx, argv[3], prevBytes, prevByteLen))
        return js::kException;

    if (fftSize < 32 || fftSize > 32768 || (fftSize & (fftSize - 1)) != 0)
        return js::throwDOMException(ctx, "IndexSizeError", "fftSize must be a power of two in [32, 32768]");

    usize availableFloats = timeByteLen / sizeof(float);
    const float* timeFloats = reinterpret_cast<const float*>(timeBytes);

    Vector<double, Pool::Script> re;
    Vector<double, Pool::Script> im;
    re.resize(fftSize);
    im.resize(fftSize);

    const double alpha = 0.16;
    const double a0 = (1.0 - alpha) * 0.5;
    const double a1 = 0.5;
    const double a2 = alpha * 0.5;

    for (u32 n = 0; n < fftSize; ++n) {
        double sample = (n < availableFloats) ? static_cast<double>(timeFloats[n]) : 0.0;
        double phase = kTwoPi * static_cast<double>(n) / static_cast<double>(fftSize);
        double w = a0 - a1 * cos(phase) + a2 * cos(2.0 * phase);
        re[n] = sample * w;
        im[n] = 0.0;
    }

    for (u32 i = 1, j = 0; i < fftSize; ++i) {
        u32 bit = fftSize >> 1;
        for (; j & bit; bit >>= 1)
            j ^= bit;
        j ^= bit;
        if (i < j) {
            double tr = re[i]; re[i] = re[j]; re[j] = tr;
            double ti = im[i]; im[i] = im[j]; im[j] = ti;
        }
    }

    for (u32 len = 2; len <= fftSize; len <<= 1) {
        double ang = -kTwoPi / static_cast<double>(len);
        double wlenRe = cos(ang);
        double wlenIm = sin(ang);
        u32 half = len >> 1;
        for (u32 i = 0; i < fftSize; i += len) {
            double wRe = 1.0, wIm = 0.0;
            for (u32 j = 0; j < half; ++j) {
                double uRe = re[i + j], uIm = im[i + j];
                double vRe = re[i + j + half] * wRe - im[i + j + half] * wIm;
                double vIm = re[i + j + half] * wIm + im[i + j + half] * wRe;
                re[i + j] = uRe + vRe;
                im[i + j] = uIm + vIm;
                re[i + j + half] = uRe - vRe;
                im[i + j + half] = uIm - vIm;
                double nextWRe = wRe * wlenRe - wIm * wlenIm;
                wIm = wRe * wlenIm + wIm * wlenRe;
                wRe = nextWRe;
            }
        }
    }

    u32 binCount = fftSize >> 1;
    usize prevCount = prevByteLen / sizeof(float);
    const float* prevFloats = reinterpret_cast<const float*>(prevBytes);

    Vector<float, Pool::Script> floatDb;
    Vector<u8, Pool::Script> byteDb;
    floatDb.resize(binCount);
    byteDb.resize(binCount);

    double invN = 1.0 / static_cast<double>(fftSize);
    double dbRange = (maxDb > minDb) ? (maxDb - minDb) : 1.0;

    for (u32 k = 0; k < binCount; ++k) {
        double mag = sqrt(re[k] * re[k] + im[k] * im[k]) * invN;
        if (prevCount == binCount && smoothing > 0.0) {
            double prevLin = pow(10.0, static_cast<double>(prevFloats[k]) / 20.0);
            if (!isnan(prevLin) && !isinf(prevLin))
                mag = smoothing * prevLin + (1.0 - smoothing) * mag;
        }
        double db = (mag > 1e-20) ? (20.0 * log10(mag)) : -160.0;
        floatDb[k] = static_cast<float>(db);

        double scaled = 255.0 * (db - minDb) / dbRange;
        if (scaled < 0.0) scaled = 0.0;
        if (scaled > 255.0) scaled = 255.0;
        byteDb[k] = static_cast<u8>(scaled);
    }

    js::Value res = js::newObject(ctx);
    js::setProperty(ctx, res, "floatFreq", js::newArrayBufferCopy(ctx, reinterpret_cast<const u8*>(floatDb.data()), static_cast<size_t>(binCount) * sizeof(float)));
    js::setProperty(ctx, res, "byteFreq", js::newArrayBufferCopy(ctx, byteDb.data(), binCount));
    return res;
}

js::Value applyBiquadNative(js::Context* ctx, int argc, js::Value* argv)
{
    if (argc < 6)
        return js::throwTypeError(ctx, "Invalid biquad args");
    uint32_t typeId = 0;
    double sr = 44100.0, freq = 350.0, Q = 1.0, gainDb = 0.0;
    const u8* inBytes = nullptr;
    usize inByteLen = 0;
    if (js::toUint32(ctx, &typeId, argv[0]) < 0
        || js::toFloat64(ctx, &sr, argv[1]) < 0
        || js::toFloat64(ctx, &freq, argv[2]) < 0
        || js::toFloat64(ctx, &Q, argv[3]) < 0
        || js::toFloat64(ctx, &gainDb, argv[4]) < 0
        || !extractBytes(ctx, argv[5], inBytes, inByteLen))
        return js::kException;

    usize frames = inByteLen / sizeof(float);
    if (frames == 0)
        return js::newArrayBufferCopy(ctx, inBytes, 0);

    double nyquist = sr * 0.5;
    if (freq < 1.0) freq = 1.0;
    if (freq > nyquist * 0.999) freq = nyquist * 0.999;

    double w0 = kTwoPi * freq / sr;
    double cosW0 = cos(w0);
    double sinW0 = sin(w0);
    double A = pow(10.0, gainDb / 40.0);
    double safeQ = (Q > 0.0001) ? Q : 0.0001;
    double alpha = sinW0 / (2.0 * safeQ);

    double b0 = 1.0, b1 = 0.0, b2 = 0.0, a0 = 1.0, a1 = 0.0, a2 = 0.0;
    switch (typeId) {
    case 0:
    {
        double qLin = pow(10.0, Q / 20.0);
        double al = sinW0 / (2.0 * (qLin > 1e-4 ? qLin : 1e-4));
        b0 = (1.0 - cosW0) * 0.5;
        b1 = 1.0 - cosW0;
        b2 = (1.0 - cosW0) * 0.5;
        a0 = 1.0 + al;
        a1 = -2.0 * cosW0;
        a2 = 1.0 - al;
        break;
    }
    case 1:
    {
        double qLin = pow(10.0, Q / 20.0);
        double al = sinW0 / (2.0 * (qLin > 1e-4 ? qLin : 1e-4));
        b0 = (1.0 + cosW0) * 0.5;
        b1 = -(1.0 + cosW0);
        b2 = (1.0 + cosW0) * 0.5;
        a0 = 1.0 + al;
        a1 = -2.0 * cosW0;
        a2 = 1.0 - al;
        break;
    }
    case 2:
        b0 = alpha; b1 = 0.0; b2 = -alpha;
        a0 = 1.0 + alpha; a1 = -2.0 * cosW0; a2 = 1.0 - alpha;
        break;
    case 3:
    {
        double twoSqrtAAlpha = 2.0 * sqrt(A) * (sinW0 * 0.5 * sqrt(2.0));
        b0 = A * ((A + 1.0) - (A - 1.0) * cosW0 + twoSqrtAAlpha);
        b1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * cosW0);
        b2 = A * ((A + 1.0) - (A - 1.0) * cosW0 - twoSqrtAAlpha);
        a0 = (A + 1.0) + (A - 1.0) * cosW0 + twoSqrtAAlpha;
        a1 = -2.0 * ((A - 1.0) + (A + 1.0) * cosW0);
        a2 = (A + 1.0) + (A - 1.0) * cosW0 - twoSqrtAAlpha;
        break;
    }
    case 4:
    {
        double twoSqrtAAlpha = 2.0 * sqrt(A) * (sinW0 * 0.5 * sqrt(2.0));
        b0 = A * ((A + 1.0) + (A - 1.0) * cosW0 + twoSqrtAAlpha);
        b1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * cosW0);
        b2 = A * ((A + 1.0) + (A - 1.0) * cosW0 - twoSqrtAAlpha);
        a0 = (A + 1.0) - (A - 1.0) * cosW0 + twoSqrtAAlpha;
        a1 = 2.0 * ((A - 1.0) - (A + 1.0) * cosW0);
        a2 = (A + 1.0) - (A - 1.0) * cosW0 - twoSqrtAAlpha;
        break;
    }
    case 5:
        b0 = 1.0 + alpha * A; b1 = -2.0 * cosW0; b2 = 1.0 - alpha * A;
        a0 = 1.0 + alpha / A; a1 = -2.0 * cosW0; a2 = 1.0 - alpha / A;
        break;
    case 6:
        b0 = 1.0; b1 = -2.0 * cosW0; b2 = 1.0;
        a0 = 1.0 + alpha; a1 = -2.0 * cosW0; a2 = 1.0 - alpha;
        break;
    case 7:
        b0 = 1.0 - alpha; b1 = -2.0 * cosW0; b2 = 1.0 + alpha;
        a0 = 1.0 + alpha; a1 = -2.0 * cosW0; a2 = 1.0 - alpha;
        break;
    }

    double cB0 = b0 / a0, cB1 = b1 / a0, cB2 = b2 / a0, cA1 = a1 / a0, cA2 = a2 / a0;
    const float* src = reinterpret_cast<const float*>(inBytes);
    Vector<float, Pool::Script> dst;
    dst.resize(frames);

    double x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    for (usize i = 0; i < frames; ++i) {
        double x0 = static_cast<double>(src[i]);
        double y0 = cB0 * x0 + cB1 * x1 + cB2 * x2 - cA1 * y1 - cA2 * y2;
        x2 = x1; x1 = x0;
        y2 = y1; y1 = y0;
        dst[i] = static_cast<float>(y0);
    }

    return js::newArrayBufferCopy(ctx, reinterpret_cast<const u8*>(dst.data()), frames * sizeof(float));
}

js::Value audioNativeCall(js::Context* ctx, js::Value, int argc, js::Value* argv, int magic)
{
    switch (magic) {
    case 0: {
        if (argc < 1)
            return js::throwTypeError(ctx, "Missing audio buffer");
        const u8* ptr = nullptr;
        usize len = 0;
        if (!extractBytes(ctx, argv[0], ptr, len))
            return js::kException;
        return decodeAudioBuffer(ctx, ptr, len);
    }
    case 1:
        return computeAnalyserFft(ctx, argc, argv);
    case 2:
        return applyBiquadNative(ctx, argc, argv);
#if defined(__APPLE__) || defined(__ANDROID__)
    case 4:
        return js::newUint32(ctx, media::createMseSession(ctx));
    case 5:
    case 6:
    case 7:
    case 8:
    case 9:
    case 10:
    case 11:
    case 12:
    case 13:
    case 14:
    case 15:
    case 16:
    case 17:
    case 18: {
        uint32_t id = 0, buffer = 0;
        if (argc < 1 || js::toUint32(ctx, &id, argv[0]) < 0)
            return js::kException;
        if (magic == 5) {
            media::destroyMseSession(id, ctx);
            return js::kUndefined;
        }
        if (magic == 7) {
            uint32_t error = 0;
            if (argc > 1 && js::toUint32(ctx, &error, argv[1]) < 0)
                return js::kException;
            media::endMseSession(id, ctx, error);
            return js::kUndefined;
        }
        if (magic == 8)
            return js::newUint32(ctx, media::addMseBuffer(id, ctx, argc > 1 && js::toBool(ctx, argv[1]) > 0));
        if (magic == 14)
            return js::newFloat64(ctx, media::mseDuration(id, ctx));
        if (magic == 15) {
            double duration = 0;
            if (argc < 2 || js::toFloat64(ctx, &duration, argv[1]) < 0)
                return js::kException;
            return js::newBool(ctx, media::setMseDuration(id, ctx, duration));
        }
        if (magic == 16) {
            media::reopenMseSession(id, ctx);
            return js::kUndefined;
        }
        if (magic == 18) {
            media::detachMseSession(id, ctx);
            return js::kUndefined;
        }
        if (argc < 2 || js::toUint32(ctx, &buffer, argv[1]) < 0)
            return js::kException;
        switch (magic) {
        case 6:
        case 10: {
            if (argc < 3)
                return js::throwTypeError(ctx, "Missing media data");
            usize length = 0;
            const auto* bytes = js::bufferSource(ctx, &length, argv[2], false);
            if (!bytes)
                return js::kException;
            if (magic == 10) {
                if (!media::prepareMseAppend(id, ctx, buffer, length))
                    return js::throwDOMException(ctx, "QuotaExceededError", "Media Source buffer quota exceeded");
                js::Value copy = js::newArrayBufferCopy(ctx, bytes, length);
                if (js::isException(copy))
                    media::cancelMseAppend(id, ctx, buffer);
                return copy;
            }
            double start = 0, end = 0;
            if (argc < 5 || js::toFloat64(ctx, &start, argv[3]) < 0 || js::toFloat64(ctx, &end, argv[4]) < 0)
                return js::kException;
            return js::newInt32(ctx, static_cast<int>(media::appendMseBuffer(id, ctx, buffer, bytes, length, start, end)));
        }
        case 9:
            media::removeMseBuffer(id, ctx, buffer);
            return js::kUndefined;
        case 11: {
            double start = 0, end = 0;
            if (argc < 4 || js::toFloat64(ctx, &start, argv[2]) < 0 || js::toFloat64(ctx, &end, argv[3]) < 0)
                return js::kException;
            return js::newBool(ctx, media::removeMseFrames(id, ctx, buffer, start, end));
        }
        case 12:
            return js::newBool(ctx, media::resetMseBuffer(id, ctx, buffer));
        case 13: {
            double offset = 0;
            if (argc < 3 || (argc > 3 && js::toFloat64(ctx, &offset, argv[3]) < 0))
                return js::kException;
            return js::newBool(ctx, media::setMseTiming(id, ctx, buffer, js::toBool(ctx, argv[2]) > 0, offset, argc > 3));
        }
        case 17: {
            auto ranges = media::mseRanges(id, ctx, buffer);
            js::Value array = js::newArray(ctx);
            if (js::isException(array))
                return array;
            u32 index = 0;
            for (const auto& range : ranges) {
                js::Value values[] { js::newFloat64(ctx, range.start / 1000000.0), js::newFloat64(ctx, range.end / 1000000.0) };
                if (js::setElement(ctx, array, index++, js::newArrayFrom(ctx, 2, values)) < 0)
                    return js::kException;
            }
            return array;
        }
        }
        break;
    }
    case 19:
    case 20: {
        uint32_t id = 0, buffer = 0;
        if (argc < 2 || js::toUint32(ctx, &id, argv[0]) < 0 || js::toUint32(ctx, &buffer, argv[1]) < 0)
            return js::kException;
        return magic == 19 ? js::newFloat64(ctx, media::mseOffset(id, ctx, buffer))
                           : js::newBool(ctx, media::mseActive(id, ctx, buffer));
    }
#endif
    }
    return js::kUndefined;
}

const char kWebAudioAndMseJs[] =
#include "audio/web_audio_prelude.inc"
    ;

}

bool installWebAudioAndMse(js::Context* context, js::Value platform)
{
    if (!context)
        return false;

    js::Value nativeObj = js::newObject(context);
    js::setProperty(context, nativeObj, "decodeAudio", js::newFunctionMagic(context, &audioNativeCall, "decodeAudio", 1, 0));
    js::setProperty(context, nativeObj, "fft", js::newFunctionMagic(context, &audioNativeCall, "fft", 6, 1));
    js::setProperty(context, nativeObj, "biquad", js::newFunctionMagic(context, &audioNativeCall, "biquad", 6, 2));
#if defined(__APPLE__) || defined(__ANDROID__)
    const char* operations[] { "mseCreate", "mseDestroy", "mseAppend", "mseEnd", "mseAdd", "mseRemoveBuffer",
        "mseCopy", "mseRemove", "mseReset", "mseTiming", "mseDuration", "mseSetDuration", "mseReopen", "mseRanges",
        "mseDetach", "mseOffset", "mseActive" };
    for (int index = 0; index < static_cast<int>(sizeof(operations) / sizeof(operations[0])); ++index)
        js::setProperty(context, nativeObj, operations[index],
            js::newFunctionMagic(context, &audioNativeCall, operations[index], 0, index + 4));
#endif
#if defined(__APPLE__)
    js::setProperty(context, nativeObj, "mseRepackages", js::newBool(context, true));
#endif

    js::Value initFn = js::evaluate(context, kWebAudioAndMseJs, sizeof(kWebAudioAndMseJs) - 1, "<webaudio-mse>", true);
    if (js::isException(initFn)) {
        js::takeException(context);
        return false;
    }

    js::Value arguments[] { nativeObj, platform };
    js::Value res = js::call(context, initFn, js::kUndefined, 2, arguments);
    if (js::isException(res)) {
        js::takeException(context);
        return false;
    }
    return true;
}

}
