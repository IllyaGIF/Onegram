#include "media/media_source.h"
#include "audio/web_audio.h"

#include "base/compiler.h"
#include "base/memory.h"
#include "base/string_view.h"
#include "base/vector.h"
#include "media_backend.h"

#include <math.h>
#include <quickjs.h>
#include <string.h>

namespace mh::audio {

namespace {

constexpr double kTwoPi = 6.28318530717958647692;

bool extractBytes(JSContext* ctx, JSValueConst val, const u8*& ptr, usize& len)
{
    if (!JS_IsObject(val)) {
        JS_ThrowTypeError(ctx, "Expected BufferSource");
        return false;
    }
    size_t abLen = 0;
    uint8_t* ab = JS_GetArrayBuffer(ctx, &abLen, val);
    if (ab) {
        ptr = ab;
        len = abLen;
        return true;
    }
    if (JS_HasException(ctx))
        JS_FreeValue(ctx, JS_GetException(ctx));

    size_t off = 0, byteLen = 0, elem = 0;
    JSValue buf = JS_GetTypedArrayBuffer(ctx, val, &off, &byteLen, &elem);
    if (!JS_IsException(buf)) {
        size_t total = 0;
        uint8_t* base = JS_GetArrayBuffer(ctx, &total, buf);
        JS_FreeValue(ctx, buf);
        if (base && off <= total && byteLen <= total - off) {
            ptr = base + off;
            len = byteLen;
            return true;
        }
    }
    if (JS_HasException(ctx))
        JS_FreeValue(ctx, JS_GetException(ctx));
    JS_ThrowTypeError(ctx, "Expected ArrayBuffer or TypedArray");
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

JSValue decodeAudioBuffer(JSContext* ctx, const u8* bytes, usize len)
{
    if (len < 12)
        return JS_ThrowDOMException(ctx, "EncodingError", "Audio buffer too short to decode");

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
            return JS_ThrowDOMException(ctx, "EncodingError", "Invalid WAV format header");
        if (audioFormat != 1 && audioFormat != 3)
            return JS_ThrowDOMException(ctx, "EncodingError", "Unsupported WAV codec format");

        u32 bytesPerSample = bitsPerSample / 8u;
        if (bytesPerSample == 0 || bytesPerSample > 8)
            return JS_ThrowDOMException(ctx, "EncodingError", "Unsupported WAV bit depth");
        u32 frameSize = bytesPerSample * numChannels;
        u32 frameCount = dataBytes / frameSize;

        JSValue out = JS_NewObject(ctx);
        JS_SetPropertyStr(ctx, out, "sampleRate", JS_NewUint32(ctx, sampleRate));
        JS_SetPropertyStr(ctx, out, "length", JS_NewUint32(ctx, frameCount));
        JSValue channelsArr = JS_NewArray(ctx);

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
            JSValue ab = JS_NewArrayBufferCopy(ctx, reinterpret_cast<const u8*>(chSamples.data()), static_cast<size_t>(frameCount) * sizeof(float));
            JS_SetPropertyUint32(ctx, channelsArr, ch, ab);
        }
        JS_SetPropertyStr(ctx, out, "channels", channelsArr);
        return out;
    }

    return JS_ThrowDOMException(ctx, "EncodingError", "Unsupported audio container format");
}

JSValue computeAnalyserFft(JSContext* ctx, int argc, JSValueConst* argv)
{
    if (argc < 6)
        return JS_ThrowTypeError(ctx, "Invalid computeFft args");
    const u8 *timeBytes = nullptr, *prevBytes = nullptr;
    usize timeByteLen = 0, prevByteLen = 0;
    uint32_t fftSize = 2048;
    double smoothing = 0.8, minDb = -100.0, maxDb = -30.0;
    if (!extractBytes(ctx, argv[0], timeBytes, timeByteLen)
        || JS_ToUint32(ctx, &fftSize, argv[1]) < 0
        || JS_ToFloat64(ctx, &smoothing, argv[2]) < 0
        || !extractBytes(ctx, argv[3], prevBytes, prevByteLen)
        || JS_ToFloat64(ctx, &minDb, argv[4]) < 0
        || JS_ToFloat64(ctx, &maxDb, argv[5]) < 0)
        return JS_EXCEPTION;

    if (fftSize < 32 || fftSize > 32768 || (fftSize & (fftSize - 1)) != 0)
        return JS_ThrowDOMException(ctx, "IndexSizeError", "fftSize must be a power of two in [32, 32768]");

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

    JSValue res = JS_NewObject(ctx);
    JS_SetPropertyStr(ctx, res, "floatFreq", JS_NewArrayBufferCopy(ctx, reinterpret_cast<const u8*>(floatDb.data()), static_cast<size_t>(binCount) * sizeof(float)));
    JS_SetPropertyStr(ctx, res, "byteFreq", JS_NewArrayBufferCopy(ctx, byteDb.data(), binCount));
    return res;
}

JSValue applyBiquadNative(JSContext* ctx, int argc, JSValueConst* argv)
{
    if (argc < 6)
        return JS_ThrowTypeError(ctx, "Invalid biquad args");
    uint32_t typeId = 0;
    double sr = 44100.0, freq = 350.0, Q = 1.0, gainDb = 0.0;
    const u8* inBytes = nullptr;
    usize inByteLen = 0;
    if (JS_ToUint32(ctx, &typeId, argv[0]) < 0
        || JS_ToFloat64(ctx, &sr, argv[1]) < 0
        || JS_ToFloat64(ctx, &freq, argv[2]) < 0
        || JS_ToFloat64(ctx, &Q, argv[3]) < 0
        || JS_ToFloat64(ctx, &gainDb, argv[4]) < 0
        || !extractBytes(ctx, argv[5], inBytes, inByteLen))
        return JS_EXCEPTION;

    usize frames = inByteLen / sizeof(float);
    if (frames == 0)
        return JS_NewArrayBufferCopy(ctx, inBytes, 0);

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

    return JS_NewArrayBufferCopy(ctx, reinterpret_cast<const u8*>(dst.data()), frames * sizeof(float));
}

JSValue audioNativeCall(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv, int magic)
{
    switch (magic) {
    case 0: {
        if (argc < 1)
            return JS_ThrowTypeError(ctx, "Missing audio buffer");
        const u8* ptr = nullptr;
        usize len = 0;
        if (!extractBytes(ctx, argv[0], ptr, len))
            return JS_EXCEPTION;
        return decodeAudioBuffer(ctx, ptr, len);
    }
    case 1:
        return computeAnalyserFft(ctx, argc, argv);
    case 2:
        return applyBiquadNative(ctx, argc, argv);
#if defined(__ANDROID__)
    case 4:
        return JS_NewUint32(ctx, media::createMseSession(ctx));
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
        if (argc < 1 || JS_ToUint32(ctx, &id, argv[0]) < 0)
            return JS_EXCEPTION;
        if (magic == 5) {
            media::destroyMseSession(id, ctx);
            return JS_UNDEFINED;
        }
        if (magic == 7) {
            uint32_t error = 0;
            if (argc > 1 && JS_ToUint32(ctx, &error, argv[1]) < 0)
                return JS_EXCEPTION;
            media::endMseSession(id, ctx, error);
            return JS_UNDEFINED;
        }
        if (magic == 8)
            return JS_NewUint32(ctx, media::addMseBuffer(id, ctx, argc > 1 && JS_ToBool(ctx, argv[1]) > 0));
        if (magic == 14)
            return JS_NewFloat64(ctx, media::mseDuration(id, ctx));
        if (magic == 15) {
            double duration = 0;
            if (argc < 2 || JS_ToFloat64(ctx, &duration, argv[1]) < 0)
                return JS_EXCEPTION;
            return JS_NewBool(ctx, media::setMseDuration(id, ctx, duration));
        }
        if (magic == 16) {
            media::reopenMseSession(id, ctx);
            return JS_UNDEFINED;
        }
        if (magic == 18) {
            media::detachMseSession(id, ctx);
            return JS_UNDEFINED;
        }
        if (argc < 2 || JS_ToUint32(ctx, &buffer, argv[1]) < 0)
            return JS_EXCEPTION;
        switch (magic) {
        case 6:
        case 10: {
            if (argc < 3)
                return JS_ThrowTypeError(ctx, "Missing media data");
            usize length = 0;
            const auto* bytes = JS_GetBufferSource(ctx, &length, argv[2], false);
            if (!bytes)
                return JS_EXCEPTION;
            if (magic == 10) {
                if (!media::prepareMseAppend(id, ctx, buffer, length))
                    return JS_ThrowDOMException(ctx, "QuotaExceededError", "Media Source buffer quota exceeded");
                JSValue copy = JS_NewArrayBufferCopy(ctx, bytes, length);
                if (JS_IsException(copy))
                    media::cancelMseAppend(id, ctx, buffer);
                return copy;
            }
            double start = 0, end = 0;
            if (argc < 5 || JS_ToFloat64(ctx, &start, argv[3]) < 0 || JS_ToFloat64(ctx, &end, argv[4]) < 0)
                return JS_EXCEPTION;
            return JS_NewInt32(ctx, static_cast<int>(media::appendMseBuffer(id, ctx, buffer, bytes, length, start, end)));
        }
        case 9:
            media::removeMseBuffer(id, ctx, buffer);
            return JS_UNDEFINED;
        case 11: {
            double start = 0, end = 0;
            if (argc < 4 || JS_ToFloat64(ctx, &start, argv[2]) < 0 || JS_ToFloat64(ctx, &end, argv[3]) < 0)
                return JS_EXCEPTION;
            return JS_NewBool(ctx, media::removeMseFrames(id, ctx, buffer, start, end));
        }
        case 12:
            return JS_NewBool(ctx, media::resetMseBuffer(id, ctx, buffer));
        case 13: {
            double offset = 0;
            if (argc < 3 || (argc > 3 && JS_ToFloat64(ctx, &offset, argv[3]) < 0))
                return JS_EXCEPTION;
            return JS_NewBool(ctx, media::setMseTiming(id, ctx, buffer, JS_ToBool(ctx, argv[2]) > 0, offset, argc > 3));
        }
        case 17: {
            auto ranges = media::mseRanges(id, ctx, buffer);
            JSValue array = JS_NewArray(ctx);
            if (JS_IsException(array))
                return array;
            u32 index = 0;
            for (const auto& range : ranges) {
                JSValue values[] { JS_NewFloat64(ctx, range.start / 1000000.0), JS_NewFloat64(ctx, range.end / 1000000.0) };
                if (JS_SetPropertyUint32(ctx, array, index++, JS_NewArrayFrom(ctx, 2, values)) < 0) {
                    JS_FreeValue(ctx, array);
                    return JS_EXCEPTION;
                }
            }
            return array;
        }
        }
        break;
    }
    case 19:
    case 20: {
        uint32_t id = 0, buffer = 0;
        if (argc < 2 || JS_ToUint32(ctx, &id, argv[0]) < 0 || JS_ToUint32(ctx, &buffer, argv[1]) < 0)
            return JS_EXCEPTION;
        return magic == 19 ? JS_NewFloat64(ctx, media::mseOffset(id, ctx, buffer))
                           : JS_NewBool(ctx, media::mseActive(id, ctx, buffer));
    }
#endif
    }
    return JS_UNDEFINED;
}

const char kWebAudioAndMseJs[] = R"JS(
(function(A, platform) {
    const BaseEventTarget = globalThis.EventTarget;
    const BaseEvent = globalThis.Event;

    function addEventProp(proto, name) {
        const sym = Symbol('on' + name);
        Object.defineProperty(proto, 'on' + name, {
            configurable: true,
            enumerable: true,
            get() { return this[sym] || null; },
            set(fn) {
                if (this[sym]) this.removeEventListener(name, this[sym]);
                if (typeof fn === 'function' || (fn && typeof fn === 'object')) {
                    this[sym] = fn;
                    this.addEventListener(name, fn);
                } else {
                    this[sym] = null;
                }
            }
        });
    }


    class TimeRanges {
        constructor(ranges = []) {
            this._ranges = ranges.slice();
        }
        get length() { return this._ranges.length; }
        start(index) {
            const idx = Number(index) >>> 0;
            if (idx >= this._ranges.length)
                throw new DOMException('TimeRanges.start index out of bounds', 'IndexSizeError');
            return this._ranges[idx][0];
        }
        end(index) {
            const idx = Number(index) >>> 0;
            if (idx >= this._ranges.length)
                throw new DOMException('TimeRanges.end index out of bounds', 'IndexSizeError');
            return this._ranges[idx][1];
        }
    }
    Object.defineProperty(TimeRanges.prototype, Symbol.toStringTag, { value: 'TimeRanges', configurable: true });

    const mseKey = {};
    const sources = new WeakMap();
    const buffers = new WeakMap();
    const lists = new WeakMap();
    const attached = new WeakMap();
    const urls = new Map();
    const nextTask = globalThis.setTimeout;
    const cancelTask = globalThis.clearTimeout;
    let nextUrl = 1;

    function fail(name, message) { throw new DOMException(message, name); }
    function stateOf(map, object) {
        const state = map.get(object);
        if (!state)
            throw new TypeError('Illegal invocation');
        return state;
    }
    function queueEvent(target, name) {
        nextTask(() => platform.dispatchTrusted(target, new BaseEvent(name)), 0);
    }

    class SourceBufferList extends BaseEventTarget {
        constructor(key) {
            super();
            if (key !== mseKey)
                throw new TypeError('Illegal constructor');
            const items = [];
            const list = new Proxy(this, {
                get(target, name, receiver) {
                    if (typeof name === 'string' && /^(0|[1-9]\d*)$/.test(name))
                        return items[Number(name)];
                    return Reflect.get(target, name, receiver);
                },
                has(target, name) {
                    if (typeof name === 'string' && /^(0|[1-9]\d*)$/.test(name))
                        return Number(name) < items.length;
                    return Reflect.has(target, name);
                }
            });
            lists.set(list, items);
            return list;
        }
        get length() { return stateOf(lists, this).length; }
        [Symbol.iterator]() { return stateOf(lists, this)[Symbol.iterator](); }
    }
    addEventProp(SourceBufferList.prototype, 'addsourcebuffer');
    addEventProp(SourceBufferList.prototype, 'removesourcebuffer');
    Object.defineProperty(SourceBufferList.prototype, Symbol.toStringTag, { value: 'SourceBufferList', configurable: true });

    function currentBuffer(object) {
        const buffer = stateOf(buffers, object);
        if (!buffer.id || buffer.timer)
            fail('InvalidStateError', 'The SourceBuffer is removed or updating');
        return buffer;
    }
    function reopen(source) {
        if (source.ready === 'ended' && !source.failed) {
            A.mseReopen(source.id);
            source.ready = 'open';
            queueEvent(source.object, 'sourceopen');
        }
    }
    function stopUpdate(object, buffer) {
        if (!buffer.timer)
            return;
        cancelTask(buffer.timer);
        buffer.timer = 0;
        buffer.operation = '';
        queueEvent(object, 'abort');
        queueEvent(object, 'updateend');
    }
    function update(object, buffer, operation, run) {
        queueEvent(object, 'updatestart');
        buffer.operation = operation;
        buffer.timer = nextTask(() => {
            buffer.timer = 0;
            buffer.operation = '';
            const result = run();
            const source = buffer.source;
            if (result === 1) {
                source.failed = true;
                source.ready = 'ended';
                A.mseEnd(source.id, 2);
                queueEvent(source.object, 'sourceended');
            }
            queueEvent(object, result === 0 ? 'update' : 'error');
            queueEvent(object, 'updateend');
            if (result === 0 && operation === 'append')
                syncActive(source);
        }, 0);
    }

    function syncActive(source) {
        const active = lists.get(source.active);
        const all = lists.get(source.list);
        const next = all.filter(object => A.mseActive(source.id, buffers.get(object).id));
        const removed = active.some(object => !next.includes(object));
        const added = next.some(object => !active.includes(object));
        active.splice(0, active.length, ...next);
        if (removed)
            queueEvent(source.active, 'removesourcebuffer');
        if (added)
            queueEvent(source.active, 'addsourcebuffer');
    }

    class SourceBuffer extends BaseEventTarget {
        constructor(key, source, id, type) {
            super();
            if (key !== mseKey)
                throw new TypeError('Illegal constructor');
            buffers.set(this, { source, id, type, mode: 'segments', start: 0, end: Infinity, timer: 0, operation: '' });
        }
        get mode() { return stateOf(buffers, this).mode; }
        set mode(value) {
            value = String(value);
            if (value !== 'segments' && value !== 'sequence')
                throw new TypeError('Invalid SourceBuffer mode');
            const buffer = currentBuffer(this);
            reopen(buffer.source);
            if (!A.mseTiming(buffer.source.id, buffer.id, value === 'sequence'))
                fail('InvalidStateError', 'A media segment is being parsed');
            buffer.mode = value;
        }
        get updating() { return Boolean(stateOf(buffers, this).timer); }
        get buffered() {
            const buffer = stateOf(buffers, this);
            if (!buffer.id)
                fail('InvalidStateError', 'The SourceBuffer was removed');
            return new TimeRanges(A.mseRanges(buffer.source.id, buffer.id));
        }
        get timestampOffset() {
            const buffer = stateOf(buffers, this);
            return buffer.id ? A.mseOffset(buffer.source.id, buffer.id) : buffer.detachedOffset;
        }
        set timestampOffset(value) {
            value = Number(value);
            if (!Number.isFinite(value))
                throw new TypeError('timestampOffset must be finite');
            const buffer = currentBuffer(this);
            reopen(buffer.source);
            if (!A.mseTiming(buffer.source.id, buffer.id, buffer.mode === 'sequence', value))
                fail('InvalidStateError', 'The timestamp offset cannot be changed');
        }
        get appendWindowStart() { return stateOf(buffers, this).start; }
        set appendWindowStart(value) {
            value = Number(value);
            const buffer = currentBuffer(this);
            if (!(value >= 0 && value < buffer.end))
                throw new TypeError('Invalid appendWindowStart');
            buffer.start = value;
        }
        get appendWindowEnd() { return stateOf(buffers, this).end; }
        set appendWindowEnd(value) {
            value = Number(value);
            const buffer = currentBuffer(this);
            if (!(value > buffer.start))
                throw new TypeError('Invalid appendWindowEnd');
            buffer.end = value;
        }
        changeType(type) {
            type = String(type);
            const buffer = currentBuffer(this);
            if (!MediaSource.isTypeSupported(type) || codecFamily(buffer.type) !== codecFamily(type))
                fail('NotSupportedError', 'Unsupported change of byte stream type');
            reopen(buffer.source);
            A.mseReset(buffer.source.id, buffer.id);
            buffer.type = type;
        }
        appendBuffer(data) {
            const buffer = currentBuffer(this);
            const source = buffer.source;
            if (source.failed || source.element?.error)
                fail('InvalidStateError', 'The media element has an error');
            reopen(source);
            const copy = A.mseCopy(source.id, buffer.id, data);
            update(this, buffer, 'append', () => A.mseAppend(source.id, buffer.id, copy, buffer.start, buffer.end));
        }
        remove(start, end) {
            start = Number(start);
            end = Number(end);
            const buffer = currentBuffer(this);
            const source = buffer.source;
            const duration = A.mseDuration(source.id);
            if (!(start >= 0 && start <= duration && end > start))
                throw new TypeError('Invalid remove range');
            reopen(source);
            update(this, buffer, 'remove', () => A.mseRemove(source.id, buffer.id, start, end) ? 0 : 2);
        }
        abort() {
            const buffer = stateOf(buffers, this);
            if (!buffer.id || buffer.source.ready !== 'open' || buffer.operation === 'remove')
                fail('InvalidStateError', 'The SourceBuffer cannot be aborted');
            stopUpdate(this, buffer);
            A.mseReset(buffer.source.id, buffer.id);
            buffer.start = 0;
            buffer.end = Infinity;
        }
    }
    for (const ev of ['updatestart', 'update', 'updateend', 'error', 'abort'])
        addEventProp(SourceBuffer.prototype, ev);
    Object.defineProperty(SourceBuffer.prototype, Symbol.toStringTag, { value: 'SourceBuffer', configurable: true });

    function codecFamily(type) {
        const input = type.toLowerCase().trim();
        const [mime] = input.split(';');
        const match = input.match(/(?:^|;)\s*codecs\s*=\s*(?:"([^"]+)"|([^;]+))\s*(?:;|$)/);
        if (!match)
            return mime.trim();
        const family = (match[1] || match[2]).split(',').map(codec => codec.trim().split('.')[0]);
        return mime.trim() + ';' + family.sort().join(',');
    }
    function detachBuffer(object, source) {
        const buffer = buffers.get(object);
        stopUpdate(object, buffer);
        buffer.detachedOffset = A.mseOffset(source.id, buffer.id);
        buffer.id = 0;
    }
    function checkOpen(source) {
        if (source.ready !== 'open' || lists.get(source.list).some(buffer => buffers.get(buffer).timer))
            fail('InvalidStateError', 'The MediaSource is closed, ended or updating');
    }
    function ensureSession(source) {
        if (!source.id)
            source.id = A.mseCreate();
        if (!source.id)
            fail('QuotaExceededError', 'Media Source session quota exceeded');
        return source.id;
    }
    function release(source) {
        if (!source.element && !source.urlCount && source.id) {
            A.mseDestroy(source.id);
            source.id = 0;
        }
    }
    function disconnect(element) {
        const source = attached.get(element);
        if (!source)
            return;
        attached.delete(element);
        source.element = null;
        source.ready = 'closed';
        source.failed = false;
        source.live = null;
        const all = lists.get(source.list);
        for (const object of all)
            detachBuffer(object, source);
        if (lists.get(source.active).splice(0).length)
            queueEvent(source.active, 'removesourcebuffer');
        if (all.splice(0).length)
            queueEvent(source.list, 'removesourcebuffer');
        A.mseDetach(source.id);
        queueEvent(source.object, 'sourceclose');
        nextTask(() => release(source), 0);
    }
    function connect(element, url, object) {
        const source = object || urls.get(url);
        if (!source || source.element)
            return false;
        ensureSession(source);
        attached.set(element, source);
        source.element = element;
        source.ready = 'open';
        queueEvent(source.object, 'sourceopen');
        return true;
    }

    class MediaSource extends BaseEventTarget {
        constructor() {
            super();
            sources.set(this, { object: this, id: 0, urlCount: 0, list: new SourceBufferList(mseKey),
                active: new SourceBufferList(mseKey), ready: 'closed', failed: false, element: null, live: null });
        }
        static isTypeSupported(type) {
            if (arguments.length < 1)
                throw new TypeError('A MIME type is required');
            const input = String(type).trim();
            const family = codecFamily(input);
            return /^(?:audio\/mp4(?:;mp4a)?|video\/mp4(?:;(?:avc[13]|hev1|hvc1)(?:,mp4a)?|;mp4a)?)$/.test(family)
                && (!/codecs\s*=/i.test(input) || family.includes(';'));
        }
        get sourceBuffers() { return stateOf(sources, this).list; }
        get activeSourceBuffers() { return stateOf(sources, this).active; }
        get readyState() { return stateOf(sources, this).ready; }
        get duration() {
            const source = stateOf(sources, this);
            return source.ready === 'closed' ? NaN : A.mseDuration(source.id);
        }
        set duration(value) {
            value = Number(value);
            if (!(value >= 0))
                throw new TypeError('Invalid MediaSource duration');
            const source = stateOf(sources, this);
            checkOpen(source);
            if (!A.mseSetDuration(source.id, value))
                fail('InvalidStateError', 'The duration precedes a buffered frame');
        }
        addSourceBuffer(type) {
            type = String(type);
            if (!type)
                throw new TypeError('A MIME type is required');
            if (!MediaSource.isTypeSupported(type))
                fail('NotSupportedError', 'Unsupported MediaSource type');
            const source = stateOf(sources, this);
            if (source.ready !== 'open')
                fail('InvalidStateError', 'The MediaSource is not open');
            const id = A.mseAdd(source.id, /^audio\//i.test(type.trim()));
            if (!id)
                fail('QuotaExceededError', 'SourceBuffer quota exceeded');
            const buffer = new SourceBuffer(mseKey, source, id, type);
            lists.get(source.list).push(buffer);
            queueEvent(source.list, 'addsourcebuffer');
            return buffer;
        }
        removeSourceBuffer(object) {
            const source = stateOf(sources, this);
            const all = lists.get(source.list);
            const index = all.indexOf(object);
            if (index < 0)
                fail('NotFoundError', 'The SourceBuffer does not belong to this MediaSource');
            const buffer = buffers.get(object);
            const id = buffer.id;
            detachBuffer(object, source);
            A.mseRemoveBuffer(source.id, id);
            all.splice(index, 1);
            syncActive(source);
            queueEvent(source.list, 'removesourcebuffer');
        }
        endOfStream(error) {
            if (error !== undefined && error !== 'network' && error !== 'decode')
                throw new TypeError('Invalid endOfStream error');
            const source = stateOf(sources, this);
            checkOpen(source);
            A.mseEnd(source.id, error === 'network' ? 1 : error === 'decode' ? 2 : 0);
            source.ready = 'ended';
            source.failed = error !== undefined;
            queueEvent(this, 'sourceended');
        }
        setLiveSeekableRange(start, end) {
            start = Number(start);
            end = Number(end);
            if (!(start >= 0 && end >= start))
                throw new TypeError('Invalid live seekable range');
            const source = stateOf(sources, this);
            if (source.ready !== 'open')
                fail('InvalidStateError', 'The MediaSource is not open');
            source.live = [start, end];
        }
        clearLiveSeekableRange() {
            const source = stateOf(sources, this);
            if (source.ready !== 'open')
                fail('InvalidStateError', 'The MediaSource is not open');
            source.live = null;
        }
    }
    for (const ev of ['sourceopen', 'sourceended', 'sourceclose'])
        addEventProp(MediaSource.prototype, ev);
    Object.defineProperty(MediaSource.prototype, Symbol.toStringTag, { value: 'MediaSource', configurable: true });

    if (A.mseCreate) {
        const create = URL.createObjectURL.bind(URL);
        const revoke = URL.revokeObjectURL.bind(URL);
        const makeUrl = source => 'blob:' + platform.mediaSourceOrigin() + '/matterhorn-mse-' + ensureSession(source) + '-' + nextUrl++;
        URL.createObjectURL = function createObjectURL(object) {
            const source = sources.get(object);
            if (!source)
                return create(object);
            const url = makeUrl(source);
            ++source.urlCount;
            urls.set(url, source);
            return url;
        };
        URL.revokeObjectURL = function revokeObjectURL(value) {
            const url = String(value);
            const source = urls.get(url);
            if (!source)
                return revoke(url);
            urls.delete(url);
            --source.urlCount;
            release(source);
        };
        const proto = HTMLMediaElement.prototype;
        const objectSources = new WeakMap();
        platform.registerMediaSourceHooks((element, url, object) => {
            const source = object ? objectSources.get(element) : urls.get(url);
            return source && !source.element ? () => connect(element, url, source) : null;
        }, disconnect);
        Object.defineProperties(proto, {
            srcObject: {
                configurable: true, enumerable: true,
                get() { return objectSources.get(this)?.object ?? null; },
                set(object) {
                    const source = sources.get(object);
                    if (!source && object !== null)
                        throw new TypeError('Expected a MediaSource or null');
                    if (source)
                        objectSources.set(this, source);
                    else
                        objectSources.delete(this);
                    platform.setMediaObjectSource(this, source ? makeUrl(source) : null);
                }
            },
            buffered: {
                configurable: true, enumerable: true,
                get() {
                    const source = attached.get(this);
                    if (source)
                        return new TimeRanges(A.mseRanges(source.id, 0));
                    const duration = this.duration;
                    if (Number.isFinite(duration) && duration > 0)
                        return new TimeRanges([[0, duration]]);
                    return new TimeRanges(this.readyState >= 2 ? [[0, Math.max(0.1, this.currentTime || 0)]] : []);
                }
            },
            seekable: {
                configurable: true, enumerable: true,
                get() {
                    const source = attached.get(this);
                    const duration = source ? A.mseDuration(source.id) : this.duration;
                    if (Number.isFinite(duration) && duration > 0)
                        return new TimeRanges([[0, duration]]);
                    if (source) {
                        const ranges = A.mseRanges(source.id, 0);
                        if (source.live) {
                            const start = ranges.length ? Math.min(ranges[0][0], source.live[0]) : source.live[0];
                            const end = ranges.length ? Math.max(ranges[ranges.length - 1][1], source.live[1]) : source.live[1];
                            return new TimeRanges([[start, end]]);
                        }
                        if (ranges.length)
                            return new TimeRanges([[0, ranges[ranges.length - 1][1]]]);
                    }
                    return new TimeRanges([]);
                }
            }
        });
        if (!('played' in proto)) {
            Object.defineProperty(proto, 'played', {
                configurable: true,
                enumerable: true,
                get() {
                    const time = this.currentTime;
                    return new TimeRanges(Number.isFinite(time) && time > 0 ? [[0, time]] : []);
                }
            });
        }
        for (const event of ['loadstart', 'progress', 'suspend', 'abort', 'error', 'emptied', 'stalled',
            'loadedmetadata', 'loadeddata', 'canplay', 'canplaythrough', 'playing', 'waiting', 'seeking',
            'seeked', 'ended', 'durationchange', 'timeupdate', 'play', 'pause', 'ratechange', 'resize', 'volumechange']) {
            if (!('on' + event in proto))
                addEventProp(proto, event);
        }
    }


    class MediaCapabilities {
        async decodingInfo(config) {
            if (!config || typeof config !== 'object')
                throw new TypeError('MediaDecodingConfiguration required');
            const isMse = config.type === 'media-source';
            let supported = true;
            if (config.video) {
                const ct = String(config.video.contentType || '');
                const w = Number(config.video.width || 0);
                const h = Number(config.video.height || 0);
                if (w > 4096 || h > 4096)
                    supported = false;
                else if (isMse)
                    supported = MediaSource.isTypeSupported(ct);
                else if (globalThis.HTMLVideoElement)
                    supported = Boolean(globalThis.HTMLVideoElement.prototype.canPlayType(ct));
            }
            if (supported && config.audio) {
                const ct = String(config.audio.contentType || '');
                if (isMse)
                    supported = MediaSource.isTypeSupported(ct);
                else if (globalThis.HTMLAudioElement)
                    supported = Boolean(globalThis.HTMLAudioElement.prototype.canPlayType(ct));
            }
            return {
                supported,
                smooth: supported,
                powerEfficient: supported,
                keySystemAccess: null,
                configuration: config
            };
        }
        async encodingInfo(config) {
            return { supported: true, smooth: true, powerEfficient: true, configuration: config };
        }
    }
    Object.defineProperty(MediaCapabilities.prototype, Symbol.toStringTag, { value: 'MediaCapabilities', configurable: true });
    if (globalThis.Navigator && !('mediaCapabilities' in globalThis.Navigator.prototype)) {
        const navigatorObject = globalThis.navigator;
        const mediaCapabilities = new MediaCapabilities();
        Object.defineProperty(globalThis.Navigator.prototype, 'mediaCapabilities', {
            get: Object.getOwnPropertyDescriptor({
                get mediaCapabilities() {
                    if (this !== navigatorObject)
                        throw new TypeError('Illegal invocation');
                    return mediaCapabilities;
                }
            }, 'mediaCapabilities').get,
            configurable: true,
            enumerable: true
        });
    }


    if (globalThis.Document && globalThis.Element) {
        let fsElement = null;
        const kSavedStyle = Symbol('fsSavedStyle');
        const docProto = globalThis.Document.prototype;
        const elemProto = globalThis.Element.prototype;

        if (!('fullscreenEnabled' in docProto)) {
            Object.defineProperty(docProto, 'fullscreenEnabled', { get() { return true; }, configurable: true });
            Object.defineProperty(docProto, 'webkitFullscreenEnabled', { get() { return true; }, configurable: true });
            Object.defineProperty(docProto, 'fullscreenElement', { get() { return fsElement; }, configurable: true });
            Object.defineProperty(docProto, 'webkitFullscreenElement', { get() { return fsElement; }, configurable: true });
        }

        const enterFs = function() {
            if (fsElement === this)
                return Promise.resolve();
            if (fsElement && fsElement[kSavedStyle] !== undefined) {
                fsElement.setAttribute('style', fsElement[kSavedStyle]);
                delete fsElement[kSavedStyle];
            }
            this[kSavedStyle] = this.getAttribute('style') || '';
            this.setAttribute('style', (this[kSavedStyle] ? this[kSavedStyle] + ';' : '')
                + 'position:fixed !important;inset:0 !important;width:100vw !important;height:100vh !important;z-index:2147483647 !important;background:#000 !important;');
            fsElement = this;
            queueMicrotask(() => {
                this.dispatchEvent(new BaseEvent('fullscreenchange', { bubbles: true }));
                this.dispatchEvent(new BaseEvent('webkitfullscreenchange', { bubbles: true }));
            });
            return Promise.resolve();
        };
        const exitFs = function() {
            if (fsElement) {
                const prev = fsElement;
                if (prev[kSavedStyle] !== undefined) {
                    if (prev[kSavedStyle]) prev.setAttribute('style', prev[kSavedStyle]);
                    else prev.removeAttribute('style');
                    delete prev[kSavedStyle];
                }
                fsElement = null;
                queueMicrotask(() => {
                    prev.dispatchEvent(new BaseEvent('fullscreenchange', { bubbles: true }));
                    prev.dispatchEvent(new BaseEvent('webkitfullscreenchange', { bubbles: true }));
                });
            }
            return Promise.resolve();
        };

        if (!elemProto.requestFullscreen) elemProto.requestFullscreen = enterFs;
        if (!elemProto.webkitRequestFullscreen) elemProto.webkitRequestFullscreen = enterFs;
        if (!docProto.exitFullscreen) docProto.exitFullscreen = exitFs;
        if (!docProto.webkitExitFullscreen) docProto.webkitExitFullscreen = exitFs;
    }

    if (globalThis.screen && !globalThis.screen.orientation) {
        try {
            const orient = new BaseEventTarget();
            orient.type = 'portrait-primary';
            orient.angle = 0;
            orient.lock = async () => {};
            orient.unlock = () => {};
            addEventProp(orient, 'change');
            Object.defineProperty(globalThis.screen, 'orientation', { value: orient, configurable: true, enumerable: true });
        } catch (_) {}
    }


    const audioBuffers = new WeakMap();
    const getAudioBuffer = WeakMap.prototype.get.bind(audioBuffers);
    const setAudioBuffer = WeakMap.prototype.set.bind(audioBuffers);
    const AudioFloatArray = globalThis.Float32Array;
    const typedArrayProto = Object.getPrototypeOf(AudioFloatArray.prototype);
    const sampleLength = Function.prototype.call.bind(Object.getOwnPropertyDescriptor(typedArrayProto, 'length').get);
    const sampleBuffer = Function.prototype.call.bind(Object.getOwnPropertyDescriptor(typedArrayProto, 'buffer').get);
    const sampleType = Function.prototype.call.bind(Object.getOwnPropertyDescriptor(typedArrayProto, Symbol.toStringTag).get);
    const setSamples = Function.prototype.call.bind(typedArrayProto.set);
    const sampleOffset = Function.prototype.call.bind(Object.getOwnPropertyDescriptor(typedArrayProto, 'byteOffset').get);
    const sampleSpan = (array, offset, length) => new AudioFloatArray(sampleBuffer(array),
        sampleOffset(array) + offset * AudioFloatArray.BYTES_PER_ELEMENT, length);
    const transferSamples = Function.prototype.call.bind(ArrayBuffer.prototype.transfer);

    function audioBufferData(buffer) {
        const data = getAudioBuffer(buffer);
        if (!data)
            throw new TypeError('Expected AudioBuffer');
        return data;
    }

    function selectChannel(data, channel) {
        const index = Number(channel) >>> 0;
        if (index >= data.channels.length)
            throw new DOMException('Channel index out of bounds', 'IndexSizeError');
        return data.channels[index];
    }

    function writableSamples(channel) {
        if (channel.retained) {
            channel.samples = new AudioFloatArray(channel.samples);
            channel.retained = false;
        }
        return channel.samples;
    }

    function acquireSamples(buffer) {
        const data = audioBufferData(buffer);
        for (let index = 0; index < data.channels.length; ++index) {
            if (sampleLength(data.channels[index].samples) !== data.length)
                return null;
        }
        const channels = [];
        for (let index = 0; index < data.channels.length; ++index) {
            const channel = data.channels[index];
            if (channel.exposed) {
                channel.samples = new AudioFloatArray(transferSamples(sampleBuffer(channel.samples)));
                channel.exposed = false;
            }
            channel.retained = true;
            channels[index] = channel.samples;
        }
        return { channels, length: data.length, sampleRate: data.sampleRate };
    }

    function setAudioChannels(buffer, length, sampleRate, samples) {
        const channels = [];
        for (let index = 0; index < samples.length; ++index)
            channels[index] = { samples: samples[index], retained: false, exposed: false };
        setAudioBuffer(buffer, { channels, length, sampleRate });
    }

    class AudioBuffer {
        constructor(options) {
            if (!options || typeof options !== 'object')
                throw new TypeError('AudioBuffer requires an AudioBufferOptions object');
            const lengthValue = options.length;
            if (lengthValue === undefined)
                throw new TypeError('AudioBufferOptions.length is required');
            const length = Number(lengthValue);
            const channelsValue = options.numberOfChannels;
            const numChannels = channelsValue === undefined ? 1 : Number(channelsValue);
            const sampleRateValue = options.sampleRate;
            if (sampleRateValue === undefined)
                throw new TypeError('AudioBufferOptions.sampleRate is required');
            const sampleRate = Number(sampleRateValue);
            if (!Number.isInteger(numChannels) || numChannels < 1 || numChannels > 32)
                throw new DOMException('Invalid numberOfChannels', 'NotSupportedError');
            if (!Number.isInteger(length) || length < 1)
                throw new DOMException('Invalid AudioBuffer length', 'NotSupportedError');
            if (!Number.isFinite(sampleRate) || sampleRate < 3000 || sampleRate > 768000)
                throw new DOMException('Invalid AudioBuffer sampleRate', 'NotSupportedError');

            const samples = [];
            for (let index = 0; index < numChannels; ++index)
                samples[index] = new AudioFloatArray(length);
            setAudioChannels(this, length, sampleRate, samples);
        }

        get sampleRate() { return audioBufferData(this).sampleRate; }
        get length() { return audioBufferData(this).length; }
        get duration() {
            const data = audioBufferData(this);
            return data.length / data.sampleRate;
        }
        get numberOfChannels() { return audioBufferData(this).channels.length; }

        getChannelData(channel) {
            if (!arguments.length)
                throw new TypeError('A channel index is required');
            const selected = selectChannel(audioBufferData(this), channel);
            const samples = writableSamples(selected);
            selected.exposed = true;
            return samples;
        }

        copyFromChannel(destination, channelNumber, bufferOffset = 0) {
            if (arguments.length < 2 || sampleType(destination) !== 'Float32Array')
                throw new TypeError('Expected a Float32Array');
            const source = selectChannel(audioBufferData(this), channelNumber).samples;
            const offset = Number(bufferOffset) >>> 0;
            const length = Math.min(sampleLength(source) - offset, sampleLength(destination));
            if (length > 0)
                setSamples(destination, sampleSpan(source, offset, length));
        }

        copyToChannel(source, channelNumber, bufferOffset = 0) {
            if (arguments.length < 2 || sampleType(source) !== 'Float32Array')
                throw new TypeError('Expected a Float32Array');
            const selected = selectChannel(audioBufferData(this), channelNumber);
            const offset = Number(bufferOffset) >>> 0;
            const length = Math.min(sampleLength(selected.samples) - offset, sampleLength(source));
            if (length > 0)
                setSamples(writableSamples(selected), sampleSpan(source, 0, length), offset);
        }
    }
    Object.defineProperty(AudioBuffer.prototype, Symbol.toStringTag, { value: 'AudioBuffer', configurable: true });

    class AudioParam {
        constructor(defaultValue, minValue = -3.4028235e38, maxValue = 3.4028235e38, automationRate = 'a-rate') {
            this._defaultValue = defaultValue;
            this._value = defaultValue;
            this._minValue = minValue;
            this._maxValue = maxValue;
            this._automationRate = automationRate;
            this._events = [];
        }
        get defaultValue() { return this._defaultValue; }
        get minValue() { return this._minValue; }
        get maxValue() { return this._maxValue; }
        get automationRate() { return this._automationRate; }
        set automationRate(v) { if (v === 'a-rate' || v === 'k-rate') this._automationRate = v; }
        get value() { return this._value; }
        set value(v) {
            const n = Number(v);
            if (!Number.isFinite(n)) throw new TypeError('AudioParam.value must be finite');
            this._value = Math.max(this._minValue, Math.min(this._maxValue, n));
        }

        setValueAtTime(value, startTime) {
            this._events.push({ type: 'set', value: Number(value), time: Number(startTime) });
            this._events.sort((a, b) => a.time - b.time);
            return this;
        }
        linearRampToValueAtTime(value, endTime) {
            this._events.push({ type: 'linear', value: Number(value), time: Number(endTime) });
            this._events.sort((a, b) => a.time - b.time);
            return this;
        }
        exponentialRampToValueAtTime(value, endTime) {
            const v = Number(value);
            if (v === 0) throw new RangeError('exponentialRampToValueAtTime target cannot be 0');
            this._events.push({ type: 'exp', value: v, time: Number(endTime) });
            this._events.sort((a, b) => a.time - b.time);
            return this;
        }
        setTargetAtTime(target, startTime, timeConstant) {
            this._events.push({ type: 'target', value: Number(target), time: Number(startTime), tc: Math.max(1e-6, Number(timeConstant)) });
            this._events.sort((a, b) => a.time - b.time);
            return this;
        }
        setValueCurveAtTime(values, startTime, duration) {
            this._events.push({ type: 'curve', values: Float32Array.from(values), time: Number(startTime), duration: Number(duration) });
            this._events.sort((a, b) => a.time - b.time);
            return this;
        }
        cancelScheduledValues(cancelTime) {
            const t = Number(cancelTime);
            this._events = this._events.filter(e => e.time < t);
            return this;
        }
        cancelAndHoldAtTime(cancelTime) {
            return this.cancelScheduledValues(cancelTime);
        }

        _evalAt(t) {
            if (this._events.length === 0)
                return this._value;
            let cur = this._value;
            let prevTime = 0;
            for (let i = 0; i < this._events.length; ++i) {
                const ev = this._events[i];
                if (ev.type === 'set') {
                    if (t >= ev.time) { cur = ev.value; prevTime = ev.time; }
                    else break;
                } else if (ev.type === 'linear') {
                    if (t <= ev.time) {
                        const span = Math.max(1e-9, ev.time - prevTime);
                        const frac = Math.max(0, Math.min(1, (t - prevTime) / span));
                        return cur + (ev.value - cur) * frac;
                    }
                    cur = ev.value;
                    prevTime = ev.time;
                } else if (ev.type === 'exp') {
                    if (t <= ev.time) {
                        const span = Math.max(1e-9, ev.time - prevTime);
                        const frac = Math.max(0, Math.min(1, (t - prevTime) / span));
                        const safeCur = cur === 0 ? 1e-6 : cur;
                        return safeCur * Math.pow(ev.value / safeCur, frac);
                    }
                    cur = ev.value;
                    prevTime = ev.time;
                } else if (ev.type === 'target') {
                    if (t >= ev.time) {
                        cur = ev.value + (cur - ev.value) * Math.exp(-(t - ev.time) / ev.tc);
                        prevTime = t;
                    }
                } else if (ev.type === 'curve' && ev.values.length > 0) {
                    if (t >= ev.time && t <= ev.time + ev.duration) {
                        const pos = ((t - ev.time) / Math.max(1e-9, ev.duration)) * (ev.values.length - 1);
                        const idx = Math.floor(pos);
                        const rem = pos - idx;
                        const v0 = ev.values[Math.min(idx, ev.values.length - 1)];
                        const v1 = ev.values[Math.min(idx + 1, ev.values.length - 1)];
                        return v0 + (v1 - v0) * rem;
                    } else if (t > ev.time + ev.duration) {
                        cur = ev.values[ev.values.length - 1];
                        prevTime = ev.time + ev.duration;
                    }
                }
            }
            return cur;
        }
    }
    Object.defineProperty(AudioParam.prototype, Symbol.toStringTag, { value: 'AudioParam', configurable: true });

    class PeriodicWave {
        constructor(context, options = {}) {
            this._real = options.real ? Float32Array.from(options.real) : new Float32Array([0, 0]);
            this._imag = options.imag ? Float32Array.from(options.imag) : new Float32Array([0, 1]);
            this._disableNormalization = Boolean(options.disableNormalization);
        }
    }
    Object.defineProperty(PeriodicWave.prototype, Symbol.toStringTag, { value: 'PeriodicWave', configurable: true });

    class AudioNode extends BaseEventTarget {
        constructor(context, numberOfInputs = 1, numberOfOutputs = 1, channelCount = 2) {
            super();
            this._context = context;
            this._inputs = numberOfInputs;
            this._outputs = numberOfOutputs;
            this._channelCount = channelCount;
            this._channelCountMode = 'max';
            this._channelInterpretation = 'speakers';
            this._downstreams = new Set();
            this._upstreams = new Set();
            context._nodes.add(this);
        }
        get context() { return this._context; }
        get numberOfInputs() { return this._inputs; }
        get numberOfOutputs() { return this._outputs; }
        get channelCount() { return this._channelCount; }
        set channelCount(v) { this._channelCount = Math.max(1, Number(v) | 0); }
        get channelCountMode() { return this._channelCountMode; }
        set channelCountMode(v) { this._channelCountMode = String(v); }
        get channelInterpretation() { return this._channelInterpretation; }
        set channelInterpretation(v) { this._channelInterpretation = String(v); }

        connect(destination) {
            if (destination instanceof AudioNode) {
                this._downstreams.add(destination);
                destination._upstreams.add(this);
                return destination;
            }
            if (destination instanceof AudioParam)
                return;
            throw new TypeError('AudioNode.connect expects an AudioNode or AudioParam');
        }

        disconnect(destination) {
            if (!destination) {
                for (const d of this._downstreams) d._upstreams.delete(this);
                this._downstreams.clear();
            } else if (destination instanceof AudioNode) {
                this._downstreams.delete(destination);
                destination._upstreams.delete(this);
            }
        }

        _renderChannels(numChannels, totalFrames, sampleRate, memo) {
            if (memo.has(this))
                return memo.get(this);
            const sum = [];
            for (let c = 0; c < numChannels; ++c)
                sum.push(new Float32Array(totalFrames));
            for (const up of this._upstreams) {
                const upOut = up._renderChannels(numChannels, totalFrames, sampleRate, memo);
                for (let c = 0; c < numChannels; ++c) {
                    const src = upOut[Math.min(c, upOut.length - 1)];
                    const dst = sum[c];
                    for (let i = 0; i < totalFrames; ++i)
                        dst[i] += src[i];
                }
            }
            const processed = this._process(sum, numChannels, totalFrames, sampleRate);
            memo.set(this, processed);
            return processed;
        }

        _process(inputChannels) {
            return inputChannels;
        }
    }
    Object.defineProperty(AudioNode.prototype, Symbol.toStringTag, { value: 'AudioNode', configurable: true });

    class AudioDestinationNode extends AudioNode {
        constructor(context, maxChannels = 2) {
            super(context, 1, 0, maxChannels);
            this._maxChannelCount = maxChannels;
        }
        get maxChannelCount() { return this._maxChannelCount; }
    }
    Object.defineProperty(AudioDestinationNode.prototype, Symbol.toStringTag, { value: 'AudioDestinationNode', configurable: true });

    class AudioScheduledSourceNode extends AudioNode {
        constructor(context, inputs = 0, outputs = 1) {
            super(context, inputs, outputs);
            this._startTime = -1;
            this._stopTime = Infinity;
        }
        start(when = 0) {
            this._startTime = Math.max(0, Number(when) || 0);
        }
        stop(when = 0) {
            this._stopTime = Math.max(0, Number(when) || 0);
            queueMicrotask(() => this.dispatchEvent(new BaseEvent('ended')));
        }
    }
    addEventProp(AudioScheduledSourceNode.prototype, 'ended');
    Object.defineProperty(AudioScheduledSourceNode.prototype, Symbol.toStringTag, { value: 'AudioScheduledSourceNode', configurable: true });

    class OscillatorNode extends AudioScheduledSourceNode {
        constructor(context, options = {}) {
            super(context, 0, 1);
            this._type = options.type || 'sine';
            this.frequency = new AudioParam(options.frequency !== undefined ? Number(options.frequency) : 440, -context.sampleRate / 2, context.sampleRate / 2);
            this.detune = new AudioParam(options.detune !== undefined ? Number(options.detune) : 0, -153600, 153600);
            this._periodicWave = options.periodicWave || null;
            if (this._periodicWave)
                this._type = 'custom';
        }
        get type() { return this._type; }
        set type(v) { this._type = String(v); }
        setPeriodicWave(pw) {
            if (!(pw instanceof PeriodicWave))
                throw new TypeError('Expected PeriodicWave');
            this._periodicWave = pw;
            this._type = 'custom';
        }
        _process(_, numChannels, totalFrames, sampleRate) {
            const ch0 = new Float32Array(totalFrames);
            if (this._startTime >= 0) {
                let phase = 0;
                const invSr = 1 / sampleRate;
                for (let i = 0; i < totalFrames; ++i) {
                    const t = i * invSr;
                    if (t < this._startTime || t >= this._stopTime)
                        continue;
                    const freq = this.frequency._evalAt(t) * Math.pow(2, this.detune._evalAt(t) / 1200);
                    let s = 0;
                    if (this._type === 'sine') {
                        s = Math.sin(phase * 2 * Math.PI);
                    } else if (this._type === 'square') {
                        s = (phase % 1) < 0.5 ? 1 : -1;
                    } else if (this._type === 'sawtooth') {
                        const p = phase % 1;
                        s = 2 * p - 1;
                    } else if (this._type === 'triangle') {
                        const p = phase % 1;
                        s = 1 - 4 * Math.abs(Math.round(p - 0.25) - (p - 0.25));
                    } else if (this._type === 'custom' && this._periodicWave) {
                        const re = this._periodicWave._real;
                        const im = this._periodicWave._imag;
                        const nHarm = Math.min(re.length, im.length);
                        for (let k = 1; k < nHarm; ++k) {
                            const ang = 2 * Math.PI * k * phase;
                            s += re[k] * Math.cos(ang) + im[k] * Math.sin(ang);
                        }
                    }
                    ch0[i] = s;
                    phase += freq * invSr;
                    phase -= Math.floor(phase);
                }
            }
            const out = [ch0];
            for (let c = 1; c < numChannels; ++c)
                out.push(new Float32Array(ch0));
            return out;
        }
    }
    Object.defineProperty(OscillatorNode.prototype, Symbol.toStringTag, { value: 'OscillatorNode', configurable: true });

    class AudioBufferSourceNode extends AudioScheduledSourceNode {
        #buffer = null;
        #bufferAssigned = false;
        #content = null;

        constructor(context, options = {}) {
            super(context, 0, 1);
            this.buffer = options.buffer ?? null;
            this.playbackRate = new AudioParam(options.playbackRate !== undefined ? Number(options.playbackRate) : 1);
            this.detune = new AudioParam(options.detune !== undefined ? Number(options.detune) : 0);
            this.loop = Boolean(options.loop);
            this.loopStart = options.loopStart !== undefined ? Number(options.loopStart) : 0;
            this.loopEnd = options.loopEnd !== undefined ? Number(options.loopEnd) : 0;
            this._offset = 0;
            this._duration = Infinity;
        }
        get buffer() { return this.#buffer; }
        set buffer(value) {
            if (value !== null) {
                audioBufferData(value);
                if (this.#bufferAssigned)
                    throw new DOMException('A buffer has already been assigned', 'InvalidStateError');
                this.#bufferAssigned = true;
            }
            this.#buffer = value;
            if (this._startTime >= 0)
                this.#content = value ? acquireSamples(value) : null;
        }

        start(when = 0, offset = 0, duration) {
            if (this._startTime >= 0)
                throw new DOMException('The source has already started', 'InvalidStateError');
            when = Number(when);
            offset = Number(offset);
            if (duration !== undefined)
                duration = Number(duration);
            if (!Number.isFinite(when) || !Number.isFinite(offset) ||
                (duration !== undefined && !Number.isFinite(duration)))
                throw new TypeError('Audio source times must be finite');
            if (when < 0 || offset < 0 || duration < 0)
                throw new RangeError('Audio source times must be nonnegative');
            super.start(when);
            this._offset = offset;
            this._duration = duration === undefined ? Infinity : duration;
            this.#content = this.#buffer ? acquireSamples(this.#buffer) : null;
        }
        _process(_, numChannels, totalFrames, sampleRate) {
            const out = [];
            for (let c = 0; c < numChannels; ++c)
                out.push(new Float32Array(totalFrames));
            const content = this.#content;
            if (!content)
                return out;

            const bufSr = content.sampleRate;
            const bufLen = content.length;
            let readFrame = this._offset * bufSr;
            const invSr = 1 / sampleRate;

            for (let i = 0; i < totalFrames; ++i) {
                const t = i * invSr;
                if (t < this._startTime || t >= this._stopTime || (t - this._startTime) >= this._duration)
                    continue;
                if (readFrame >= bufLen) {
                    if (!this.loop) break;
                    const lStart = Math.max(0, this.loopStart * bufSr);
                    const lEnd = this.loopEnd > this.loopStart ? Math.min(bufLen, this.loopEnd * bufSr) : bufLen;
                    const span = Math.max(1, lEnd - lStart);
                    readFrame = lStart + ((readFrame - lStart) % span);
                }
                const idx = Math.floor(readFrame);
                const frac = readFrame - idx;
                for (let c = 0; c < numChannels; ++c) {
                    const chData = content.channels[Math.min(c, content.channels.length - 1)];
                    const s0 = chData[idx] || 0;
                    const s1 = chData[Math.min(bufLen - 1, idx + 1)] || 0;
                    out[c][i] = s0 + (s1 - s0) * frac;
                }
                const rate = this.playbackRate._evalAt(t) * Math.pow(2, this.detune._evalAt(t) / 1200);
                readFrame += rate * (bufSr / sampleRate);
            }
            return out;
        }
    }
    Object.defineProperty(AudioBufferSourceNode.prototype, Symbol.toStringTag, { value: 'AudioBufferSourceNode', configurable: true });

    class ConstantSourceNode extends AudioScheduledSourceNode {
        constructor(context, options = {}) {
            super(context, 0, 1);
            this.offset = new AudioParam(options.offset !== undefined ? Number(options.offset) : 1);
        }
        _process(_, numChannels, totalFrames, sampleRate) {
            const ch0 = new Float32Array(totalFrames);
            if (this._startTime >= 0) {
                const invSr = 1 / sampleRate;
                for (let i = 0; i < totalFrames; ++i) {
                    const t = i * invSr;
                    if (t >= this._startTime && t < this._stopTime)
                        ch0[i] = this.offset._evalAt(t);
                }
            }
            const out = [ch0];
            for (let c = 1; c < numChannels; ++c)
                out.push(new Float32Array(ch0));
            return out;
        }
    }
    Object.defineProperty(ConstantSourceNode.prototype, Symbol.toStringTag, { value: 'ConstantSourceNode', configurable: true });

    class GainNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            this.gain = new AudioParam(options.gain !== undefined ? Number(options.gain) : 1);
        }
        _process(inputs, numChannels, totalFrames, sampleRate) {
            const invSr = 1 / sampleRate;
            for (let i = 0; i < totalFrames; ++i) {
                const g = this.gain._evalAt(i * invSr);
                for (let c = 0; c < numChannels; ++c)
                    inputs[c][i] *= g;
            }
            return inputs;
        }
    }
    Object.defineProperty(GainNode.prototype, Symbol.toStringTag, { value: 'GainNode', configurable: true });

    const BIQUAD_TYPES = ['lowpass', 'highpass', 'bandpass', 'lowshelf', 'highshelf', 'peaking', 'notch', 'allpass'];

    class BiquadFilterNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            this._type = options.type || 'lowpass';
            this.frequency = new AudioParam(options.frequency !== undefined ? Number(options.frequency) : 350, 0, context.sampleRate / 2);
            this.detune = new AudioParam(options.detune !== undefined ? Number(options.detune) : 0);
            this.Q = new AudioParam(options.Q !== undefined ? Number(options.Q) : 1);
            this.gain = new AudioParam(options.gain !== undefined ? Number(options.gain) : 0);
        }
        get type() { return this._type; }
        set type(v) { if (BIQUAD_TYPES.includes(v)) this._type = v; }
        getFrequencyResponse(frequencyHz, magResponse, phaseResponse) {
            const n = Math.min(frequencyHz.length, magResponse.length, phaseResponse.length);
            for (let i = 0; i < n; ++i) {
                magResponse[i] = 1.0;
                phaseResponse[i] = 0.0;
            }
        }
        _process(inputs, numChannels, totalFrames, sampleRate) {
            const typeId = Math.max(0, BIQUAD_TYPES.indexOf(this._type));
            const effFreq = this.frequency.value * Math.pow(2, this.detune.value / 1200);
            const out = [];
            for (let c = 0; c < numChannels; ++c) {
                const filteredBuf = A.biquad(typeId, sampleRate, effFreq, this.Q.value, this.gain.value, inputs[c]);
                out.push(new Float32Array(filteredBuf));
            }
            return out;
        }
    }
    Object.defineProperty(BiquadFilterNode.prototype, Symbol.toStringTag, { value: 'BiquadFilterNode', configurable: true });

    class StereoPannerNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1, 2);
            this.pan = new AudioParam(options.pan !== undefined ? Number(options.pan) : 0, -1, 1);
        }
        _process(inputs, numChannels, totalFrames, sampleRate) {
            if (numChannels < 2) return inputs;
            const L = new Float32Array(totalFrames);
            const R = new Float32Array(totalFrames);
            const invSr = 1 / sampleRate;
            for (let i = 0; i < totalFrames; ++i) {
                const p = Math.max(-1, Math.min(1, this.pan._evalAt(i * invSr)));
                const x = (p + 1) * 0.5 * (Math.PI * 0.5);
                const gainL = Math.cos(x);
                const gainR = Math.sin(x);
                L[i] = inputs[0][i] * gainL;
                R[i] = inputs[1][i] * gainR;
            }
            return [L, R, ...inputs.slice(2)];
        }
    }
    Object.defineProperty(StereoPannerNode.prototype, Symbol.toStringTag, { value: 'StereoPannerNode', configurable: true });

    class DelayNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            const maxDelay = options.maxDelayTime !== undefined ? Number(options.maxDelayTime) : 1;
            this._maxDelay = Math.max(0.001, Math.min(180, maxDelay));
            this.delayTime = new AudioParam(options.delayTime !== undefined ? Number(options.delayTime) : 0, 0, this._maxDelay);
        }
        _process(inputs, numChannels, totalFrames, sampleRate) {
            const out = [];
            const invSr = 1 / sampleRate;
            for (let c = 0; c < numChannels; ++c) {
                const src = inputs[c];
                const dst = new Float32Array(totalFrames);
                for (let i = 0; i < totalFrames; ++i) {
                    const delaySamples = Math.round(this.delayTime._evalAt(i * invSr) * sampleRate);
                    const readIdx = i - delaySamples;
                    dst[i] = readIdx >= 0 ? src[readIdx] : 0;
                }
                out.push(dst);
            }
            return out;
        }
    }
    Object.defineProperty(DelayNode.prototype, Symbol.toStringTag, { value: 'DelayNode', configurable: true });

    class DynamicsCompressorNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            this.threshold = new AudioParam(options.threshold !== undefined ? Number(options.threshold) : -24, -100, 0);
            this.knee = new AudioParam(options.knee !== undefined ? Number(options.knee) : 30, 0, 40);
            this.ratio = new AudioParam(options.ratio !== undefined ? Number(options.ratio) : 12, 1, 20);
            this.attack = new AudioParam(options.attack !== undefined ? Number(options.attack) : 0.003, 0, 1);
            this.release = new AudioParam(options.release !== undefined ? Number(options.release) : 0.25, 0, 1);
            this._reduction = 0;
        }
        get reduction() { return this._reduction; }
    }
    Object.defineProperty(DynamicsCompressorNode.prototype, Symbol.toStringTag, { value: 'DynamicsCompressorNode', configurable: true });

    class WaveShaperNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            this.curve = options.curve || null;
            this.oversample = options.oversample || 'none';
        }
        _process(inputs, numChannels, totalFrames) {
            if (!this.curve || this.curve.length < 2)
                return inputs;
            const curve = this.curve;
            const n = curve.length;
            for (let c = 0; c < numChannels; ++c) {
                const buf = inputs[c];
                for (let i = 0; i < totalFrames; ++i) {
                    const pos = ((Math.max(-1, Math.min(1, buf[i])) + 1) * 0.5) * (n - 1);
                    const idx = Math.floor(pos);
                    const frac = pos - idx;
                    const v0 = curve[idx];
                    const v1 = curve[Math.min(n - 1, idx + 1)];
                    buf[i] = v0 + (v1 - v0) * frac;
                }
            }
            return inputs;
        }
    }
    Object.defineProperty(WaveShaperNode.prototype, Symbol.toStringTag, { value: 'WaveShaperNode', configurable: true });

    class ConvolverNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            this.buffer = options.buffer || null;
            this.normalize = options.disableNormalization ? false : true;
        }
    }
    Object.defineProperty(ConvolverNode.prototype, Symbol.toStringTag, { value: 'ConvolverNode', configurable: true });

    class ChannelSplitterNode extends AudioNode {
        constructor(context, options = {}) {
            const outs = options.numberOfOutputs !== undefined ? Number(options.numberOfOutputs) : 6;
            super(context, 1, outs);
        }
    }
    class ChannelMergerNode extends AudioNode {
        constructor(context, options = {}) {
            const ins = options.numberOfInputs !== undefined ? Number(options.numberOfInputs) : 6;
            super(context, ins, 1);
        }
    }
    class PannerNode extends AudioNode {
        constructor(context) {
            super(context, 1, 1);
            this.panningModel = 'equalpower';
            this.distanceModel = 'inverse';
            this.positionX = new AudioParam(0);
            this.positionY = new AudioParam(0);
            this.positionZ = new AudioParam(0);
            this.orientationX = new AudioParam(1);
            this.orientationY = new AudioParam(0);
            this.orientationZ = new AudioParam(0);
            this.refDistance = 1;
            this.maxDistance = 10000;
            this.rolloffFactor = 1;
            this.coneInnerAngle = 360;
            this.coneOuterAngle = 360;
            this.coneOuterGain = 0;
        }
        setPosition(x, y, z) { this.positionX.value = x; this.positionY.value = y; this.positionZ.value = z; }
        setOrientation(x, y, z) { this.orientationX.value = x; this.orientationY.value = y; this.orientationZ.value = z; }
    }

    class AnalyserNode extends AudioNode {
        constructor(context, options = {}) {
            super(context, 1, 1);
            this._fftSize = options.fftSize !== undefined ? Number(options.fftSize) : 2048;
            this._minDecibels = options.minDecibels !== undefined ? Number(options.minDecibels) : -100;
            this._maxDecibels = options.maxDecibels !== undefined ? Number(options.maxDecibels) : -30;
            this._smoothingTimeConstant = options.smoothingTimeConstant !== undefined ? Number(options.smoothingTimeConstant) : 0.8;
            this._lastTimeDomain = null;
            this._prevFreqFloats = new Float32Array(0);
        }
        get fftSize() { return this._fftSize; }
        set fftSize(v) {
            const n = Number(v);
            if (!Number.isInteger(n) || n < 32 || n > 32768 || (n & (n - 1)) !== 0)
                throw new DOMException('fftSize must be a power of 2 between 32 and 32768', 'IndexSizeError');
            this._fftSize = n;
            this._prevFreqFloats = new Float32Array(0);
        }
        get frequencyBinCount() { return this._fftSize >> 1; }
        get minDecibels() { return this._minDecibels; }
        set minDecibels(v) { this._minDecibels = Number(v); }
        get maxDecibels() { return this._maxDecibels; }
        set maxDecibels(v) { this._maxDecibels = Number(v); }
        get smoothingTimeConstant() { return this._smoothingTimeConstant; }
        set smoothingTimeConstant(v) {
            const n = Number(v);
            if (n < 0 || n > 1) throw new DOMException('smoothingTimeConstant out of [0, 1]', 'IndexSizeError');
            this._smoothingTimeConstant = n;
        }

        _process(inputs) {
            if (inputs.length > 0)
                this._lastTimeDomain = new Float32Array(inputs[0]);
            return inputs;
        }

        _ensureSnapshot() {
            if (this._lastTimeDomain && this._lastTimeDomain.length >= this._fftSize)
                return this._lastTimeDomain;
            const memo = new Map();
            const rendered = this._renderChannels(1, this._fftSize, this._context.sampleRate, memo);
            this._lastTimeDomain = rendered[0];
            return this._lastTimeDomain;
        }

        getFloatTimeDomainData(array) {
            const snap = this._ensureSnapshot();
            const n = Math.min(array.length, snap.length);
            array.set(snap.subarray(0, n));
        }

        getByteTimeDomainData(array) {
            const snap = this._ensureSnapshot();
            const n = Math.min(array.length, snap.length);
            for (let i = 0; i < n; ++i) {
                const v = Math.round(128 * (1 + snap[i]));
                array[i] = Math.max(0, Math.min(255, v));
            }
            for (let i = n; i < array.length; ++i)
                array[i] = 128;
        }

        getFloatFrequencyData(array) {
            const snap = this._ensureSnapshot();
            const res = A.fft(snap, this._fftSize, this._smoothingTimeConstant, this._prevFreqFloats, this._minDecibels, this._maxDecibels);
            const floats = new Float32Array(res.floatFreq);
            this._prevFreqFloats = floats;
            array.set(floats.subarray(0, Math.min(array.length, floats.length)));
        }

        getByteFrequencyData(array) {
            const snap = this._ensureSnapshot();
            const res = A.fft(snap, this._fftSize, this._smoothingTimeConstant, this._prevFreqFloats, this._minDecibels, this._maxDecibels);
            this._prevFreqFloats = new Float32Array(res.floatFreq);
            const bytes = new Uint8Array(res.byteFreq);
            array.set(bytes.subarray(0, Math.min(array.length, bytes.length)));
        }
    }
    Object.defineProperty(AnalyserNode.prototype, Symbol.toStringTag, { value: 'AnalyserNode', configurable: true });

    class MediaElementAudioSourceNode extends AudioNode {
        constructor(context, options) {
            super(context, 0, 1);
            this.mediaElement = options.mediaElement;
        }
    }
    class MediaStreamAudioSourceNode extends AudioNode {
        constructor(context, options) {
            super(context, 0, 1);
            this.mediaStream = options.mediaStream;
        }
    }
    class MediaStreamAudioDestinationNode extends AudioNode {
        constructor(context) {
            super(context, 1, 0);
            this.stream = typeof MediaStream === 'function' ? new MediaStream() : { id: 'audio-dest' };
        }
    }

    class AudioListener {
        constructor() {
            this.positionX = new AudioParam(0);
            this.positionY = new AudioParam(0);
            this.positionZ = new AudioParam(0);
            this.forwardX = new AudioParam(0);
            this.forwardY = new AudioParam(0);
            this.forwardZ = new AudioParam(-1);
            this.upX = new AudioParam(0);
            this.upY = new AudioParam(1);
            this.upZ = new AudioParam(0);
        }
        setPosition(x, y, z) { this.positionX.value = x; this.positionY.value = y; this.positionZ.value = z; }
        setOrientation(fx, fy, fz, ux, uy, uz) {
            this.forwardX.value = fx; this.forwardY.value = fy; this.forwardZ.value = fz;
            this.upX.value = ux; this.upY.value = uy; this.upZ.value = uz;
        }
    }

    class OfflineAudioCompletionEvent extends BaseEvent {
        constructor(type, init) {
            super(type, init);
            this._renderedBuffer = init.renderedBuffer;
        }
        get renderedBuffer() { return this._renderedBuffer; }
    }

    class BaseAudioContext extends BaseEventTarget {
        constructor(sampleRate = 48000, channels = 2) {
            super();
            this._sampleRate = sampleRate;
            this._state = 'running';
            this._nodes = new Set();
            this._listener = new AudioListener();
            this._destination = new AudioDestinationNode(this, channels);
            this._startEpoch = performance.now();
            this._audioWorklet = { addModule: async () => {} };
        }

        get sampleRate() { return this._sampleRate; }
        get destination() { return this._destination; }
        get listener() { return this._listener; }
        get state() { return this._state; }
        get audioWorklet() { return this._audioWorklet; }
        get currentTime() {
            return this._state === 'running' ? Math.max(0, (performance.now() - this._startEpoch) / 1000) : 0;
        }

        createBuffer(numberOfChannels, length, sampleRate) {
            return new AudioBuffer({ numberOfChannels, length, sampleRate });
        }

        decodeAudioData(audioData, successCallback, errorCallback) {
            const p = Promise.resolve().then(() => {
                const decoded = A.decodeAudio(audioData);
                const buf = new AudioBuffer({
                    numberOfChannels: decoded.channels.length,
                    length: decoded.length,
                    sampleRate: decoded.sampleRate
                });
                for (let c = 0; c < decoded.channels.length; ++c)
                    buf.getChannelData(c).set(new Float32Array(decoded.channels[c]));
                if (typeof successCallback === 'function')
                    successCallback(buf);
                return buf;
            }, err => {
                if (typeof errorCallback === 'function')
                    errorCallback(err);
                throw err;
            });
            return p;
        }

        createOscillator() { return new OscillatorNode(this); }
        createGain() { return new GainNode(this); }
        createBiquadFilter() { return new BiquadFilterNode(this); }
        createAnalyser() { return new AnalyserNode(this); }
        createBufferSource() { return new AudioBufferSourceNode(this); }
        createConstantSource() { return new ConstantSourceNode(this); }
        createStereoPanner() { return new StereoPannerNode(this); }
        createPanner() { return new PannerNode(this); }
        createDelay(maxDelayTime = 1) { return new DelayNode(this, { maxDelayTime }); }
        createDynamicsCompressor() { return new DynamicsCompressorNode(this); }
        createWaveShaper() { return new WaveShaperNode(this); }
        createConvolver() { return new ConvolverNode(this); }
        createChannelSplitter(numberOfOutputs = 6) { return new ChannelSplitterNode(this, { numberOfOutputs }); }
        createChannelMerger(numberOfInputs = 6) { return new ChannelMergerNode(this, { numberOfInputs }); }
        createPeriodicWave(real, imag, constraints) { return new PeriodicWave(this, Object.assign({ real, imag }, constraints)); }
        createScriptProcessor(bufferSize = 4096, numberOfInputChannels = 2, numberOfOutputChannels = 2) {
            const node = new AudioNode(this, numberOfInputChannels ? 1 : 0, numberOfOutputChannels ? 1 : 0);
            node.bufferSize = bufferSize;
            addEventProp(node, 'audioprocess');
            return node;
        }
    }
    addEventProp(BaseAudioContext.prototype, 'statechange');
    Object.defineProperty(BaseAudioContext.prototype, Symbol.toStringTag, { value: 'BaseAudioContext', configurable: true });

    class OfflineAudioContext extends BaseAudioContext {
        constructor(arg0, arg1, arg2) {
            let numberOfChannels = 1, length = 0, sampleRate = 48000;
            if (arg0 && typeof arg0 === 'object') {
                numberOfChannels = arg0.numberOfChannels !== undefined ? Number(arg0.numberOfChannels) : 1;
                length = Number(arg0.length);
                sampleRate = Number(arg0.sampleRate);
            } else {
                numberOfChannels = Number(arg0);
                length = Number(arg1);
                sampleRate = Number(arg2);
            }
            if (!Number.isInteger(numberOfChannels) || numberOfChannels < 1 || numberOfChannels > 32 ||
                !Number.isInteger(length) || length < 1 || !Number.isFinite(sampleRate) || sampleRate < 3000 || sampleRate > 768000) {
                throw new DOMException('Invalid OfflineAudioContext parameters', 'NotSupportedError');
            }
            super(sampleRate, numberOfChannels);
            this._state = 'suspended';
            this._length = length;
            this._channels = numberOfChannels;
        }

        get length() { return this._length; }
        get currentTime() { return this._state === 'closed' ? this._length / this._sampleRate : 0; }

        async startRendering() {
            if (this._state !== 'suspended')
                throw new DOMException('OfflineAudioContext.startRendering already called', 'InvalidStateError');
            this._state = 'running';
            this.dispatchEvent(new BaseEvent('statechange'));

            const memo = new Map();
            const rendered = this._destination._renderChannels(this._channels, this._length, this._sampleRate, memo);

            const outBuffer = Object.create(AudioBuffer.prototype);
            setAudioChannels(outBuffer, this._length, this._sampleRate, rendered);

            this._state = 'closed';
            this.dispatchEvent(new BaseEvent('statechange'));
            this.dispatchEvent(new OfflineAudioCompletionEvent('complete', { renderedBuffer: outBuffer }));
            return outBuffer;
        }
    }
    addEventProp(OfflineAudioContext.prototype, 'complete');
    Object.defineProperty(OfflineAudioContext.prototype, Symbol.toStringTag, { value: 'OfflineAudioContext', configurable: true });

    const exports = {
        TimeRanges,
        ...(A.mseCreate ? { MediaSource, SourceBuffer, SourceBufferList } : {}),
        MediaCapabilities,
        BaseAudioContext,
        OfflineAudioContext,
        webkitOfflineAudioContext: OfflineAudioContext,
        OfflineAudioCompletionEvent,
        AudioBuffer,
        AudioParam,
        AudioNode,
        AudioScheduledSourceNode,
        AudioDestinationNode,
        AudioListener,
        PeriodicWave,
        OscillatorNode,
        AudioBufferSourceNode,
        ConstantSourceNode,
        GainNode,
        BiquadFilterNode,
        StereoPannerNode,
        PannerNode,
        DelayNode,
        DynamicsCompressorNode,
        WaveShaperNode,
        ConvolverNode,
        ChannelSplitterNode,
        ChannelMergerNode,
        AnalyserNode
    };

    for (const [k, v] of Object.entries(exports))
        Object.defineProperty(globalThis, k, { value: v, writable: true, configurable: true });
})
)JS";

}

bool installWebAudioAndMse(JSContext* context, JSValueConst platform)
{
    if (!context)
        return false;

    JSValue nativeObj = JS_NewObject(context);
    JS_SetPropertyStr(context, nativeObj, "decodeAudio", JS_NewCFunctionMagic(context, &audioNativeCall, "decodeAudio", 1, JS_CFUNC_generic_magic, 0));
    JS_SetPropertyStr(context, nativeObj, "fft", JS_NewCFunctionMagic(context, &audioNativeCall, "fft", 6, JS_CFUNC_generic_magic, 1));
    JS_SetPropertyStr(context, nativeObj, "biquad", JS_NewCFunctionMagic(context, &audioNativeCall, "biquad", 6, JS_CFUNC_generic_magic, 2));
#if defined(__ANDROID__)
    const char* operations[] { "mseCreate", "mseDestroy", "mseAppend", "mseEnd", "mseAdd", "mseRemoveBuffer",
        "mseCopy", "mseRemove", "mseReset", "mseTiming", "mseDuration", "mseSetDuration", "mseReopen", "mseRanges",
        "mseDetach", "mseOffset", "mseActive" };
    for (int index = 0; index < static_cast<int>(sizeof(operations) / sizeof(operations[0])); ++index)
        JS_SetPropertyStr(context, nativeObj, operations[index],
            JS_NewCFunctionMagic(context, &audioNativeCall, operations[index], 0, JS_CFUNC_generic_magic, index + 4));
#endif

    JSValue initFn = JS_Eval(context, kWebAudioAndMseJs, sizeof(kWebAudioAndMseJs) - 1, "<webaudio-mse>", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    if (JS_IsException(initFn)) {
        JS_FreeValue(context, nativeObj);
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }

    JSValueConst arguments[] { nativeObj, platform };
    JSValue res = JS_Call(context, initFn, JS_UNDEFINED, 2, arguments);
    JS_FreeValue(context, initFn);
    JS_FreeValue(context, nativeObj);
    if (JS_IsException(res)) {
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }
    JS_FreeValue(context, res);
    return true;
}

}
