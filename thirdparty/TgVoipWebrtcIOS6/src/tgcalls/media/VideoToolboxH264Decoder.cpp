#include "media/VideoToolboxH264Decoder.h"

#if !defined(ONEGRAM_ARMV6)

#include "media/H264.h"
#include "Ios6DiagnosticLog.h"

#if defined(ONEGRAM_OPENH264)
#include <wels/codec_api.h>
#endif

#include <stdlib.h>
#include <string.h>

namespace tgcalls {

namespace {

void WriteLength(uint8_t *target, size_t length) {
    target[0] = (uint8_t)(length >> 24);
    target[1] = (uint8_t)(length >> 16);
    target[2] = (uint8_t)(length >> 8);
    target[3] = (uint8_t)length;
}

CMVideoFormatDescriptionRef CreateAvcFormat(const std::vector<uint8_t> &sps, const std::vector<uint8_t> &pps) {
    int width = 0, height = 0;
    if (sps.size() < 4 || sps.size() > 65535 || pps.empty() || pps.size() > 65535 ||
        !h264::ParseSpsResolution(sps.data(), sps.size(), &width, &height) || width <= 0 || height <= 0) return 0;
    const uint8_t header[] = {1, sps[1], sps[2], sps[3], 0xff, 0xe1};
    std::vector<uint8_t> config(header, header + sizeof(header));
    config.push_back((uint8_t)(sps.size() >> 8));
    config.push_back((uint8_t)sps.size());
    config.insert(config.end(), sps.begin(), sps.end());
    config.push_back(1);
    config.push_back((uint8_t)(pps.size() >> 8));
    config.push_back((uint8_t)pps.size());
    config.insert(config.end(), pps.begin(), pps.end());
    CFDataRef bytes = CFDataCreate(kCFAllocatorDefault, config.data(), config.size());
    if (!bytes) return 0;
    const void *atomKey = CFSTR("avcC");
    const void *atomValue = bytes;
    CFDictionaryRef atoms = CFDictionaryCreate(NULL, &atomKey, &atomValue, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(bytes);
    if (!atoms) return 0;
    const void *key = kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms;
    const void *value = atoms;
    CFDictionaryRef extensions = CFDictionaryCreate(NULL, &key, &value, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(atoms);
    if (!extensions) return 0;
    CMVideoFormatDescriptionRef format = 0;
    OSStatus status = CMVideoFormatDescriptionCreate(NULL, kCMVideoCodecType_H264, width, height, extensions, &format);
    CFRelease(extensions);
    return status == noErr ? format : 0;
}

CFDictionaryRef CreatePixelBufferAttributes() {
    const int32_t format = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    CFNumberRef formatNumber = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &format);
    CFDictionaryRef surface = CFDictionaryCreate(kCFAllocatorDefault, 0, 0, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    const void *keys[] = { kCVPixelBufferPixelFormatTypeKey, kCVPixelBufferIOSurfacePropertiesKey, kCVPixelBufferOpenGLESCompatibilityKey };
    const void *values[] = { formatNumber, surface, kCFBooleanTrue };
    CFDictionaryRef attributes = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(formatNumber);
    CFRelease(surface);
    return attributes;
}

}

bool VideoToolboxH264Decoder::isAvailable() {
#if defined(ONEGRAM_OPENH264)
    return true;
#else
    return VideoToolboxApi::shared().decoderAvailable;
#endif
}

VideoToolboxH264Decoder::VideoToolboxH264Decoder() :
_api(VideoToolboxApi::shared()),
_format(0),
_session(0),
#if defined(ONEGRAM_OPENH264)
_software(0),
_useSoftware(!_api.decoderAvailable),
_firstOutput(true),
#endif
_currentSink(0),
_currentRotation(0),
_currentTimestamp(0),
_produced(false) {
}

VideoToolboxH264Decoder::~VideoToolboxH264Decoder() {
#if defined(ONEGRAM_OPENH264)
    if (_software) {
        _software->Uninitialize();
        WelsDestroyDecoder(_software);
    }
#endif
    destroySession();
    if (_format != 0) {
        CFRelease(_format);
        _format = 0;
    }
}

void VideoToolboxH264Decoder::destroySession() {
    if (_session != 0) {
        _api.decompressionSessionWaitForAsynchronousFrames(_session);
        _api.decompressionSessionInvalidate(_session);
        CFRelease(_session);
        _session = 0;
    }
}

bool VideoToolboxH264Decoder::updateFormat(const std::vector<uint8_t> &sps, const std::vector<uint8_t> &pps) {
    if (_format != 0 && sps == _sps && pps == _pps) {
        return true;
    }
    const uint8_t *sets[2] = { &sps[0], &pps[0] };
    const size_t sizes[2] = { sps.size(), pps.size() };
    CMFormatDescriptionRef format = 0;
    if (_api.formatDescriptionCreateFromH264ParameterSets) {
        if (_api.formatDescriptionCreateFromH264ParameterSets(kCFAllocatorDefault, 2, sets, sizes, 4, &format) != noErr) return false;
    } else {
        format = CreateAvcFormat(sps, pps);
    }
    if (!format) return false;
    destroySession();
    if (_format != 0) {
        CFRelease(_format);
    }
    _format = (CMVideoFormatDescriptionRef)format;
    _sps = sps;
    _pps = pps;
    return true;
}

bool VideoToolboxH264Decoder::createSession() {
    if (_session != 0) {
        return true;
    }
    if (_format == 0) {
        return false;
    }
    CFDictionaryRef attributes = CreatePixelBufferAttributes();
    OGVTDecompressionOutputCallbackRecord callback;
    callback.decompressionOutputCallback = &VideoToolboxH264Decoder::outputCallback;
    callback.decompressionOutputRefCon = this;
    const OSStatus status = _api.decompressionSessionCreate(kCFAllocatorDefault, _format, 0, attributes, &callback, &_session);
    CFRelease(attributes);
    if (status != noErr) {
        syslog(LOG_ERR, "IOS6MEDIA vt.decoder.create.failed status=%d", (int)status);
        _session = 0;
        return false;
    }
    if (_api.decoderRealTime != 0) {
        _api.sessionSetProperty(_session, _api.decoderRealTime, kCFBooleanTrue);
    }
    return true;
}

void VideoToolboxH264Decoder::outputCallback(void *decompressionOutputRefCon, void *, OSStatus status, OGVTDecodeInfoFlags, CVImageBufferRef imageBuffer, CMTime, CMTime) {
    VideoToolboxH264Decoder *decoder = static_cast<VideoToolboxH264Decoder *>(decompressionOutputRefCon);
    if (decoder == 0 || status != noErr || imageBuffer == 0 || decoder->_currentSink == 0) {
        return;
    }
    VideoFrame frame;
    frame.buffer.reset(new NativeVideoBuffer(imageBuffer));
    frame.rotation = decoder->_currentRotation;
    frame.timestampMicros = decoder->_currentTimestamp;
    decoder->_produced = true;
    decoder->_currentSink->onVideoFrame(frame);
}

#if defined(ONEGRAM_OPENH264)
VideoDecoder::Result VideoToolboxH264Decoder::decodeSoftware(const EncodedVideoFrame &frame, VideoFrameSink &sink, bool idr, bool hasParameters) {
    if (_sps.empty() || _pps.empty() || frame.data.empty() || frame.data.size() > 8 * 1024 * 1024) return Failed;
    if (!_software) {
        if (!idr) return Failed;
        ISVCDecoder *decoder = 0;
        if (WelsCreateDecoder(&decoder) != 0 || !decoder) {
            syslog(LOG_ERR, "IOS6MEDIA h264.software.create.failed");
            return Failed;
        }
        SDecodingParam parameters;
        memset(&parameters, 0, sizeof(parameters));
        parameters.uiTargetDqLayer = 255;
        parameters.sVideoProperty.size = sizeof(parameters.sVideoProperty);
        parameters.sVideoProperty.eVideoBsType = VIDEO_BITSTREAM_AVC;
        parameters.eEcActiveIdc = ERROR_CON_DISABLE;
        const long status = decoder->Initialize(&parameters);
        if (status != 0) {
            WelsDestroyDecoder(decoder);
            syslog(LOG_ERR, "IOS6MEDIA h264.software.init.failed status=%ld", status);
            return Failed;
        }
        _software = decoder;
        syslog(LOG_NOTICE, "IOS6MEDIA h264.software.ready");
    }
    const std::vector<uint8_t> *input = &frame.data;
    if (idr && !hasParameters) {
        _sample.clear();
        h264::AppendAnnexB(_sample, &_sps[0], _sps.size());
        h264::AppendAnnexB(_sample, &_pps[0], _pps.size());
        _sample.insert(_sample.end(), frame.data.begin(), frame.data.end());
        input = &_sample;
    }
    SBufferInfo info;
    memset(&info, 0, sizeof(info));
    unsigned char *planes[3] = {0, 0, 0};
    info.uiInBsTimeStamp = frame.receiveMicros;
    const DECODING_STATE status = _software->DecodeFrameNoDelay(&(*input)[0], (int)input->size(), planes, &info);
    if (info.iBufferStatus != 1) {
        if (status == dsErrorFree || status == dsFramePending) return Skipped;
        if (idr) syslog(LOG_ERR, "IOS6MEDIA h264.software.decode.failed status=%d", (int)status);
        return Failed;
    }
    const SSysMEMBuffer &image = info.UsrData.sSystemBuffer;
    const int width = image.iWidth;
    const int height = image.iHeight;
    if (image.iFormat != videoFormatI420 || width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        !planes[0] || !planes[1] || !planes[2] || image.iStride[0] < width || image.iStride[1] < (width + 1) / 2) return Failed;
    std::shared_ptr<I420Buffer> buffer = I420Buffer::create(width, height);
    if (!buffer) return Failed;
    uint8_t *destination[3] = {buffer->dataY(), buffer->dataU(), buffer->dataV()};
    for (int plane = 0; plane < 3; ++plane) {
        const int rows = plane ? (height + 1) / 2 : height;
        const int columns = plane ? (width + 1) / 2 : width;
        const int stride = plane ? buffer->strideUV() : buffer->strideY();
        for (int row = 0; row < rows; ++row) {
            memcpy(destination[plane] + row * stride, planes[plane] + row * image.iStride[plane ? 1 : 0], columns);
        }
    }
    VideoFrame output;
    output.buffer = buffer;
    output.timestampMicros = info.uiOutYuvTimeStamp ? (int64_t)info.uiOutYuvTimeStamp : frame.receiveMicros;
    output.rotation = frame.rotation < 0 ? 0 : frame.rotation;
    sink.onVideoFrame(output);
    if (_firstOutput) {
        _firstOutput = false;
        syslog(LOG_NOTICE, "IOS6MEDIA h264.software.first %dx%d", width, height);
    }
    return Decoded;
}
#endif

VideoDecoder::Result VideoToolboxH264Decoder::decode(const EncodedVideoFrame &frame, VideoFrameSink &sink) {
    std::vector<h264::NalUnit> units;
    h264::SplitAnnexB(frame.data.empty() ? 0 : &frame.data[0], frame.data.size(), units);
    std::vector<uint8_t> sps;
    std::vector<uint8_t> pps;
#if defined(ONEGRAM_OPENH264)
    bool idr = false;
#endif
    size_t sampleSize = 0;
    for (size_t i = 0; i < units.size(); ++i) {
        const uint8_t type = h264::NalTypeOf(units[i].data[0]);
#if defined(ONEGRAM_OPENH264)
        if (type == h264::NalIdr) idr = true;
#endif
        if ((type == h264::NalSps || type == h264::NalPps) && units[i].size > 65535) return Failed;
        if (type == h264::NalSps) {
            sps.assign(units[i].data, units[i].data + units[i].size);
        } else if (type == h264::NalPps) {
            pps.assign(units[i].data, units[i].data + units[i].size);
        } else if (type != h264::NalAud) {
            sampleSize += 4 + units[i].size;
        }
    }
#if defined(ONEGRAM_OPENH264)
    const bool hasParameters = !sps.empty() && !pps.empty();
#endif
    if (!sps.empty() || !pps.empty()) {
        if (sps.empty()) sps = _sps;
        if (pps.empty()) pps = _pps;
        if (sps.empty() || pps.empty()) {
            _sps.swap(sps);
            _pps.swap(pps);
            return Skipped;
        }
#if defined(ONEGRAM_OPENH264)
        if (_useSoftware || !updateFormat(sps, pps)) {
            _useSoftware = true;
            destroySession();
            _sps.swap(sps);
            _pps.swap(pps);
        }
#else
        if (!updateFormat(sps, pps)) return Failed;
#endif
    }
    if (sampleSize == 0) {
        return Skipped;
    }
#if defined(ONEGRAM_OPENH264)
    if (_useSoftware || !_format || !createSession()) {
        _useSoftware = true;
        return decodeSoftware(frame, sink, idr, hasParameters);
    }
#else
    if (!_format || !createSession()) return Failed;
#endif
    uint8_t *memory = static_cast<uint8_t *>(malloc(sampleSize));
    if (memory == 0) {
        return Failed;
    }
    size_t offset = 0;
    for (size_t i = 0; i < units.size(); ++i) {
        const uint8_t type = h264::NalTypeOf(units[i].data[0]);
        if (type == h264::NalSps || type == h264::NalPps || type == h264::NalAud) {
            continue;
        }
        WriteLength(memory + offset, units[i].size);
        memcpy(memory + offset + 4, units[i].data, units[i].size);
        offset += 4 + units[i].size;
    }
    CMBlockBufferRef block = 0;
    if (CMBlockBufferCreateWithMemoryBlock(kCFAllocatorDefault, memory, sampleSize, kCFAllocatorMalloc, 0, 0, sampleSize, 0, &block) != kCMBlockBufferNoErr) {
        free(memory);
        return Failed;
    }
    CMSampleTimingInfo timing;
    timing.duration = kCMTimeInvalid;
    timing.presentationTimeStamp = CMTimeMake((int64_t)frame.rtpTimestamp, 90000);
    timing.decodeTimeStamp = kCMTimeInvalid;
    CMSampleBufferRef sample = 0;
    const OSStatus sampleStatus = CMSampleBufferCreate(kCFAllocatorDefault, block, true, 0, 0, _format, 1, 1, &timing, 1, &sampleSize, &sample);
    CFRelease(block);
    if (sampleStatus != noErr || sample == 0) {
        return Failed;
    }
    _currentSink = &sink;
    _currentRotation = frame.rotation < 0 ? 0 : frame.rotation;
    _currentTimestamp = frame.receiveMicros;
    _produced = false;
    OGVTDecodeInfoFlags flags = 0;
    OSStatus status = _api.decompressionSessionDecodeFrame(_session, sample, 0, 0, &flags);
    if (status == OGVTInvalidSessionErr || status == OGVTVideoDecoderMalfunctionErr) {
        destroySession();
        if (createSession()) {
            status = _api.decompressionSessionDecodeFrame(_session, sample, 0, 0, &flags);
        }
    }
    if (status == noErr && _session != 0) {
        _api.decompressionSessionWaitForAsynchronousFrames(_session);
    }
    CFRelease(sample);
    _currentSink = 0;
    if (status != noErr) {
        syslog(LOG_ERR, "IOS6MEDIA vt.decoder.decode.failed status=%d key=%d", (int)status, frame.keyframe ? 1 : 0);
#if defined(ONEGRAM_OPENH264)
        if (!_session || status == OGVTVideoDecoderNotAvailableNowErr || status == OGVTVideoDecoderMalfunctionErr) {
            destroySession();
            _useSoftware = true;
            return decodeSoftware(frame, sink, idr, hasParameters);
        }
#endif
        if (status == OGVTInvalidSessionErr) destroySession();
        return Failed;
    }
    return _produced ? Decoded : Skipped;
}

}

#endif
