#pragma once

#include "base/compiler.h"
#include "base/vector.h"

#include <string.h>

namespace mh {

inline constexpr u32 kReplacementCharacter = 0xFFFD;

usize asciiPrefixLength(const u8* data, usize length);
bool isValidUtf8(const u8* data, usize length);
usize encodeUtf8(u32 codePoint, u8* output);

class Utf8Decoder {
public:
    template <typename Sink> void decode(const u8* data, usize length, Sink& sink)
    {
        const u8* cursor = data;
        const u8* end = data + length;
        while (cursor < end) {
            if (m_bytesNeeded == 0) {
                usize ascii = asciiPrefixLength(cursor, static_cast<usize>(end - cursor));
                if (ascii) {
                    sink.appendAscii(reinterpret_cast<const char*>(cursor), ascii);
                    cursor += ascii;
                    continue;
                }
                u8 byte = *cursor++;
                if (byte >= 0xC2 && byte <= 0xDF) {
                    m_bytesNeeded = 1;
                    m_codePoint = byte & 0x1F;
                } else if (byte >= 0xE0 && byte <= 0xEF) {
                    if (byte == 0xE0)
                        m_lowerBoundary = 0xA0;
                    else if (byte == 0xED)
                        m_upperBoundary = 0x9F;
                    m_bytesNeeded = 2;
                    m_codePoint = byte & 0x0F;
                } else if (byte >= 0xF0 && byte <= 0xF4) {
                    if (byte == 0xF0)
                        m_lowerBoundary = 0x90;
                    else if (byte == 0xF4)
                        m_upperBoundary = 0x8F;
                    m_bytesNeeded = 3;
                    m_codePoint = byte & 0x07;
                } else {
                    sink.appendCodePoint(kReplacementCharacter);
                }
                continue;
            }

            u8 byte = *cursor;
            if (byte < m_lowerBoundary || byte > m_upperBoundary) {
                resetSequence();
                sink.appendCodePoint(kReplacementCharacter);
                continue;
            }
            ++cursor;
            m_lowerBoundary = 0x80;
            m_upperBoundary = 0xBF;
            m_codePoint = (m_codePoint << 6) | (byte & 0x3F);
            if (++m_bytesSeen == m_bytesNeeded) {
                u32 completed = m_codePoint;
                resetSequence();
                sink.appendCodePoint(completed);
            }
        }
    }

    template <typename Sink> void finish(Sink& sink)
    {
        if (m_bytesNeeded) {
            resetSequence();
            sink.appendCodePoint(kReplacementCharacter);
        }
    }

    bool isMidSequence() const { return m_bytesNeeded != 0; }

private:
    MH_ALWAYS_INLINE void resetSequence()
    {
        m_codePoint = 0;
        m_bytesSeen = 0;
        m_bytesNeeded = 0;
        m_lowerBoundary = 0x80;
        m_upperBoundary = 0xBF;
    }

    u32 m_codePoint { 0 };
    u8 m_bytesSeen { 0 };
    u8 m_bytesNeeded { 0 };
    u8 m_lowerBoundary { 0x80 };
    u8 m_upperBoundary { 0xBF };
};

template <Pool P> class Utf16Sink {
public:
    explicit Utf16Sink(Vector<u16, P>& output)
        : m_output(output)
    {
    }

    void appendAscii(const char* data, usize length)
    {
        u16* destination = m_output.appendUninitialized(length);
        for (usize index = 0; index < length; ++index)
            destination[index] = static_cast<u8>(data[index]);
    }

    void appendCodePoint(u32 codePoint)
    {
        if (codePoint < 0x10000) {
            m_output.push(static_cast<u16>(codePoint));
            return;
        }
        codePoint -= 0x10000;
        m_output.push(static_cast<u16>(0xD800 | (codePoint >> 10)));
        m_output.push(static_cast<u16>(0xDC00 | (codePoint & 0x3FF)));
    }

private:
    Vector<u16, P>& m_output;
};

template <Pool P> class Utf8Sink {
public:
    explicit Utf8Sink(Vector<u8, P>& output)
        : m_output(output)
    {
    }

    void appendAscii(const char* data, usize length) { m_output.append(reinterpret_cast<const u8*>(data), length); }

    void appendCodePoint(u32 codePoint)
    {
        u8 encoded[4];
        m_output.append(encoded, encodeUtf8(codePoint, encoded));
    }

private:
    Vector<u8, P>& m_output;
};

template <Pool P> void decodeUtf8ToUtf16(const u8* data, usize length, Vector<u16, P>& output)
{
    Utf8Decoder decoder;
    Utf16Sink<P> sink(output);
    decoder.decode(data, length, sink);
    decoder.finish(sink);
}

template <Pool P> void sanitizeUtf8(const u8* data, usize length, Vector<u8, P>& output)
{
    Utf8Decoder decoder;
    Utf8Sink<P> sink(output);
    decoder.decode(data, length, sink);
    decoder.finish(sink);
}

}
