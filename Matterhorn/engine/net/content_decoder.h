#pragma once

#include "base/string_view.h"

struct BrotliDecoderStateStruct;

namespace mh::net {

enum class ContentEncoding : u8 {
    Identity,
    Gzip,
    Deflate,
    Brotli,
    Unsupported,
};

ContentEncoding parseContentEncoding(StringView value);

enum class DecodeStatus : u8 {
    Ok,
    Corrupt,
    OutOfMemory,
};

class DecodedSink {
public:
    virtual void onDecodedData(const u8* data, usize length) = 0;
    virtual bool shouldPauseDecoded() const { return false; }

protected:
    ~DecodedSink() = default;
};

class ContentDecoder {
public:
    ContentDecoder() = default;
    ~ContentDecoder();

    ContentDecoder(const ContentDecoder&) = delete;
    ContentDecoder& operator=(const ContentDecoder&) = delete;

    DecodeStatus begin(ContentEncoding encoding);
    DecodeStatus decode(const u8* data, usize length, DecodedSink& sink);
    DecodeStatus finish(DecodedSink& sink);
    DecodeStatus resume(DecodedSink& sink);
    bool isPaused() const { return m_paused; }
    void release();

    bool isActive() const { return m_stream || m_brotli; }
    ContentEncoding encoding() const { return m_encoding; }

private:
    struct Stream;

    DecodeStatus initializeInflate(int windowBits);
    DecodeStatus inflateInput(const u8* data, usize length, DecodedSink& sink);
    DecodeStatus brotliInput(const u8* data, usize length, DecodedSink& sink);
    void releaseNow();
    DecodeStatus settle(DecodeStatus status);
    DecodeStatus pauseInput(const u8* data, usize length);

    Stream* m_stream { nullptr };
    BrotliDecoderStateStruct* m_brotli { nullptr };
    u8* m_output { nullptr };
    u8* m_pending { nullptr };
    usize m_pendingLength { 0 };
    ContentEncoding m_encoding { ContentEncoding::Identity };
    u8 m_header[2] {};
    u8 m_headerLength { 0 };
    bool m_formatKnown { false };
    bool m_ended { false };
    bool m_receivedInput { false };
    bool m_busy { false };
    bool m_releaseRequested { false };
    bool m_paused { false };
};

}
