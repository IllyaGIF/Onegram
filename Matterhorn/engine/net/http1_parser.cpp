#include "net/http1_parser.h"

#include "net/http_headers.h"

#include <string.h>

namespace mh::net {

namespace {

StringView trimOptionalWhitespace(StringView value)
{
    usize start = 0;
    usize end = value.length();
    while (start < end && (value[start] == ' ' || value[start] == '\t'))
        ++start;
    while (end > start && (value[end - 1] == ' ' || value[end - 1] == '\t'))
        --end;
    return value.substring(start, end - start);
}

bool containsTokenIgnoringCase(StringView list, StringView token)
{
    usize start = 0;
    while (start <= list.length()) {
        usize comma = list.find(',', start);
        usize end = comma == StringView::kNotFound ? list.length() : comma;
        if (trimOptionalWhitespace(list.substring(start, end - start)).equalsIgnoringAsciiCase(token))
            return true;
        if (comma == StringView::kNotFound)
            break;
        start = comma + 1;
    }
    return false;
}

StringView lastListElement(StringView list)
{
    usize comma = StringView::kNotFound;
    for (usize index = 0; index < list.length(); ++index) {
        if (list[index] == ',')
            comma = index;
    }
    return trimOptionalWhitespace(comma == StringView::kNotFound ? list : list.substring(comma + 1));
}

}

Http1ResponseParser::Http1ResponseParser(HttpResponseSink& sink)
    : m_sink(sink)
{
}

void Http1ResponseParser::reset(bool requestWasHead)
{
    m_line.clear();
    m_state = State::StatusLine;
    m_remaining = 0;
    m_contentLength = 0;
    m_headerBytes = 0;
    m_status = 0;
    m_minorVersion = 1;
    m_hasContentLength = false;
    m_conflictingLength = false;
    m_lengthText.clear();
    m_chunked = false;
    m_hasTransferEncoding = false;
    m_connectionClose = false;
    m_connectionKeepAlive = false;
    m_keepAlive = false;
    m_requestWasHead = requestWasHead;
    m_aborted = false;
}

Http1ResponseParser::Result Http1ResponseParser::fail()
{
    m_state = State::Failed;
    m_keepAlive = false;
    return Result::Failed;
}

bool Http1ResponseParser::takeLine(const u8* data, usize length, usize& offset, StringView& line)
{
    const u8* start = data + offset;
    usize available = length - offset;
    const void* newline = memchr(start, '\n', available);
    if (!newline) {
        if (m_line.size() + available > kMaximumLine)
            return false;
        m_line.append(reinterpret_cast<const char*>(start), available);
        offset = length;
        line = StringView();
        return true;
    }
    usize lineLength = static_cast<usize>(static_cast<const u8*>(newline) - start);
    offset += lineLength + 1;
    if (m_line.isEmpty()) {
        line = StringView(reinterpret_cast<const char*>(start), lineLength);
    } else {
        if (m_line.size() + lineLength > kMaximumLine)
            return false;
        m_line.append(reinterpret_cast<const char*>(start), lineLength);
        line = StringView(m_line.data(), m_line.size());
    }
    if (!line.isEmpty() && line[line.length() - 1] == '\r')
        line = line.substring(0, line.length() - 1);
    return true;
}

bool Http1ResponseParser::handleStatusLine(StringView line)
{
    constexpr usize kMaximumLeadingBytes = 4;
    for (usize skipped = 1; skipped <= kMaximumLeadingBytes && skipped < line.length() && !line.startsWith("HTTP/"); ++skipped) {
        if (line.substring(skipped).startsWith("HTTP/")) {
            line = line.substring(skipped);
            break;
        }
    }
    if (line.length() < 12 || !line.startsWith("HTTP/1.") || !isAsciiDigit(line[7]) || line[8] != ' ')
        return false;
    m_minorVersion = static_cast<u8>(line[7] - '0');
    if (!isAsciiDigit(line[9]) || !isAsciiDigit(line[10]) || !isAsciiDigit(line[11]))
        return false;
    if (line.length() > 12 && line[12] != ' ')
        return false;
    m_status = static_cast<u16>((line[9] - '0') * 100 + (line[10] - '0') * 10 + (line[11] - '0'));
    if (m_status < 100)
        return false;
    StringView reason = line.length() > 13 ? line.substring(13) : StringView();
    if (m_status >= 200 || m_status == 101)
        m_sink.onResponseStart(m_status, reason);
    return true;
}

bool Http1ResponseParser::handleHeaderLine(StringView line)
{
    m_headerBytes += line.length() + 2;
    if (m_headerBytes > kMaximumHeaderBytes)
        return false;
    usize colon = line.find(':');
    if (line[0] == ' ' || line[0] == '\t' || colon == StringView::kNotFound)
        return true;
    StringView name = line.substring(0, colon);
    if (!isHttpToken(name))
        return true;
    StringView value = trimOptionalWhitespace(line.substring(colon + 1));
    for (char c : value) {
        if (c == '\0' || c == '\r' || c == '\n')
            return false;
    }
    bool interim = m_status < 200 && m_status != 101;
    if (interim)
        return true;

    if (name.equalsIgnoringAsciiCase("content-length")) {
        usize start = 0;
        while (start <= value.length()) {
            usize comma = value.find(',', start);
            usize end = comma == StringView::kNotFound ? value.length() : comma;
            const StringView text = trimOptionalWhitespace(value.substring(start, end - start));
            if (!m_hasContentLength)
                m_lengthText.append(text.data(), text.length());
            else if (text != StringView(m_lengthText.data(), m_lengthText.size()))
                m_conflictingLength = true;
            m_hasContentLength = true;
            if (comma == StringView::kNotFound)
                break;
            start = comma + 1;
        }
    } else if (name.equalsIgnoringAsciiCase("transfer-encoding")) {
        m_hasTransferEncoding = true;
        m_chunked = lastListElement(value).equalsIgnoringAsciiCase("chunked");
    } else if (name.equalsIgnoringAsciiCase("connection")) {
        if (containsTokenIgnoringCase(value, "close"))
            m_connectionClose = true;
        if (containsTokenIgnoringCase(value, "keep-alive"))
            m_connectionKeepAlive = true;
    }
    m_sink.onResponseHeader(name, value);
    return true;
}

bool Http1ResponseParser::beginBody()
{
    if (m_status < 200 && m_status != 101) {
        u16 previous = m_status;
        bool head = m_requestWasHead;
        reset(head);
        return previous != 0;
    }

    if (m_conflictingLength && !m_hasTransferEncoding)
        return false;
    const bool declaresLength = m_hasContentLength;
    m_hasContentLength = declaresLength && parseDecimal(StringView(m_lengthText.data(), m_lengthText.size()), m_contentLength);

    m_keepAlive = m_minorVersion >= 1 ? !m_connectionClose : (m_connectionKeepAlive && !m_connectionClose);
    m_sink.onResponseHeadersComplete();

    if (m_requestWasHead || m_status == 204 || m_status == 304 || m_status == 101) {
        m_state = State::Complete;
        return true;
    }
    if (m_hasTransferEncoding) {
        if (declaresLength)
            m_keepAlive = false;
        if (m_chunked) {
            m_state = State::ChunkSize;
        } else {
            m_state = State::BodyUntilClose;
            m_keepAlive = false;
        }
        return true;
    }
    if (m_hasContentLength) {
        m_remaining = m_contentLength;
        m_state = m_remaining ? State::Body : State::Complete;
        return true;
    }
    m_state = State::BodyUntilClose;
    m_keepAlive = false;
    return true;
}

bool Http1ResponseParser::handleChunkSize(StringView line)
{
    usize end = line.find(';');
    StringView size = trimOptionalWhitespace(end == StringView::kNotFound ? line : line.substring(0, end));
    if (size.isEmpty())
        return false;
    u64 value = 0;
    for (char c : size) {
        u32 digit;
        if (isAsciiDigit(c))
            digit = static_cast<u32>(c - '0');
        else if ((c | 0x20) >= 'a' && (c | 0x20) <= 'f')
            digit = static_cast<u32>((c | 0x20) - 'a' + 10);
        else
            return false;
        if (value > (0xffffffffffffffffull >> 4))
            return false;
        value = (value << 4) | digit;
    }
    m_remaining = value;
    m_state = value ? State::ChunkData : State::Trailer;
    return true;
}

Http1ResponseParser::Result Http1ResponseParser::feed(const u8* data, usize length, usize& consumed)
{
    usize offset = 0;
    while (offset < length) {
        switch (m_state) {
        case State::StatusLine:
        case State::HeaderLine:
        case State::ChunkSize:
        case State::ChunkDataEnd:
        case State::Trailer: {
            StringView line;
            usize before = offset;
            if (!takeLine(data, length, offset, line)) {
                consumed = offset;
                return fail();
            }
            bool lineComplete = offset > before && data[offset - 1] == '\n';
            if (!lineComplete)
                break;
            bool ok = true;
            if (m_state == State::StatusLine) {
                if (line.isEmpty() && m_status == 0) {
                    m_line.clear();
                    break;
                }
                ok = handleStatusLine(line);
                m_state = State::HeaderLine;
            } else if (m_state == State::HeaderLine) {
                ok = line.isEmpty() ? beginBody() : handleHeaderLine(line);
            } else if (m_state == State::ChunkSize) {
                ok = handleChunkSize(line);
            } else if (m_state == State::ChunkDataEnd) {
                ok = line.isEmpty();
                m_state = State::ChunkSize;
            } else {
                if (line.isEmpty())
                    m_state = State::Complete;
                else
                    m_headerBytes += line.length();
                ok = m_headerBytes <= kMaximumHeaderBytes;
            }
            m_line.clear();
            if (!ok || m_aborted) {
                consumed = offset;
                return fail();
            }
            break;
        }

        case State::Body:
        case State::ChunkData: {
            usize available = length - offset;
            usize take = m_remaining < available ? static_cast<usize>(m_remaining) : available;
            m_sink.onResponseData(data + offset, take);
            offset += take;
            if (m_aborted) {
                consumed = offset;
                return fail();
            }
            m_remaining -= take;
            if (!m_remaining)
                m_state = m_state == State::Body ? State::Complete : State::ChunkDataEnd;
            break;
        }

        case State::BodyUntilClose:
            m_sink.onResponseData(data + offset, length - offset);
            offset = length;
            if (m_aborted) {
                consumed = offset;
                return fail();
            }
            break;

        case State::Complete:
            consumed = offset;
            return Result::Complete;

        case State::Failed:
            consumed = offset;
            return Result::Failed;
        }
    }
    consumed = offset;
    if (m_state == State::Complete)
        return Result::Complete;
    return m_state == State::Failed ? Result::Failed : Result::NeedMore;
}

Http1ResponseParser::Result Http1ResponseParser::finishAtEof(bool acceptsUnfinishedHeaders)
{
    if (m_aborted)
        return fail();
    if (m_state == State::HeaderLine && acceptsUnfinishedHeaders && m_status >= 200) {
        if ((!m_line.isEmpty() && !handleHeaderLine(StringView(m_line.data(), m_line.size()))) || !beginBody() || m_aborted)
            return fail();
        m_line.clear();
        if (!m_hasContentLength && !m_chunked)
            m_state = State::Complete;
    }
    if (m_state == State::BodyUntilClose || m_state == State::Complete) {
        m_state = State::Complete;
        m_keepAlive = false;
        return Result::Complete;
    }
    return fail();
}

}
