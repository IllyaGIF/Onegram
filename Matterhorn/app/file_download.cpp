#include "file_download.h"

#include "platform/clock.h"

#include <unistd.h>

namespace mh::app {

namespace {

constexpr u64 kReportInterval = 250;

int hexDigit(char character)
{
    if (character >= '0' && character <= '9')
        return character - '0';
    const char lower = static_cast<char>(character | 0x20);
    return lower >= 'a' && lower <= 'f' ? lower - 'a' + 10 : -1;
}

void appendDecoded(StringView text, Vector<char>& result)
{
    for (usize index = 0; index < text.length(); ++index) {
        if (text[index] == '%' && index + 2 < text.length()) {
            const int high = hexDigit(text[index + 1]);
            const int low = hexDigit(text[index + 2]);
            if (high >= 0 && low >= 0) {
                result.push(static_cast<char>(high * 16 + low));
                index += 2;
                continue;
            }
        }
        result.push(text[index]);
    }
}

usize skipSpaces(StringView text, usize position)
{
    while (position < text.length() && (text[position] == ' ' || text[position] == '\t'))
        ++position;
    return position;
}

usize readParameter(StringView text, usize position, Vector<char>& value)
{
    value.clear();
    position = skipSpaces(text, position);
    if (position < text.length() && text[position] == '"') {
        for (++position; position < text.length() && text[position] != '"'; ++position) {
            if (text[position] == '\\' && position + 1 < text.length())
                ++position;
            value.push(text[position]);
        }
    }
    const bool quoted = !value.isEmpty();
    for (; position < text.length() && text[position] != ';'; ++position) {
        if (!quoted && text[position] != '"')
            value.push(text[position]);
    }
    return position;
}

u64 parseLength(StringView text)
{
    u64 value = 0;
    for (usize index = 0; index < text.length(); ++index) {
        const char digit = text[index];
        if (digit < '0' || digit > '9' || value > (~0ull - 9) / 10)
            return 0;
        value = value * 10 + static_cast<u64>(digit - '0');
    }
    return value;
}

}

void downloadName(StringView disposition, StringView suggestedName, const net::Url& url, Vector<char>& name)
{
    name.clear();
    Vector<char> value;
    usize position = 0;
    while (position < disposition.length() && disposition[position] != ';')
        ++position;
    while (position < disposition.length()) {
        const usize start = skipSpaces(disposition, position + 1);
        usize end = start;
        while (end < disposition.length() && disposition[end] != '=' && disposition[end] != ';')
            ++end;
        const StringView key = disposition.substring(start, end - start).trimmedAsciiWhitespace();
        if (end >= disposition.length() || disposition[end] == ';') {
            position = end;
            continue;
        }
        position = readParameter(disposition, end + 1, value);
        const StringView text = StringView(value.data(), value.size()).trimmedAsciiWhitespace();
        if (key.equalsIgnoringAsciiCase("filename*")) {
            const usize charsetEnd = text.find("'");
            const usize languageEnd = charsetEnd == StringView::kNotFound ? charsetEnd : text.substring(charsetEnd + 1).find("'");
            if (languageEnd != StringView::kNotFound && text.substring(0, charsetEnd).equalsIgnoringAsciiCase("utf-8")) {
                name.clear();
                appendDecoded(text.substring(charsetEnd + languageEnd + 2), name);
                if (!name.isEmpty())
                    return;
            }
        } else if (key.equalsIgnoringAsciiCase("filename") && name.isEmpty()) {
            appendDecoded(text, name);
        }
    }
    if (name.isEmpty())
        name.append(suggestedName.data(), suggestedName.length());
    if (!name.isEmpty())
        return;
    const StringView path = url.pathname();
    usize start = path.length();
    while (start && path[start - 1] != '/')
        --start;
    appendDecoded(path.substring(start), name);
    if (name.isEmpty()) {
        const StringView host = url.hostname();
        name.append(host.data(), host.length());
    }
}

FileDownload::FileDownload(net::NetworkContext& network, DownloadListener& listener, u32 id)
    : m_listener(listener)
    , m_loader(network, *this)
    , m_id(id)
{
}

FileDownload::~FileDownload()
{
    cancel();
}

void FileDownload::start(const page::DownloadRequest& download, StringView userAgent, const char* path)
{
    const page::NavigationRequest& request = download.request;
    const StringView target = StringView::fromCString(path);
    m_path.append(target.data(), target.length());
    m_path.push('\0');
    m_suggestedName.append(download.name.data(), download.name.size());
    downloadName(StringView(download.disposition.data(), download.disposition.size()), StringView(m_suggestedName.data(), m_suggestedName.size()), request.url, m_name);
    if (download.size > 0)
        m_total = static_cast<u64>(download.size);
    m_file = fopen(m_path.data(), "wb");
    net::LoadOptions options;
    net::HeaderList headers;
    options.destination = net::RequestDestination::Document;
    options.mode = net::RequestMode::Navigate;
    options.cacheMode = net::CacheMode::NoStore;
    options.topLevelNavigation = true;
    options.userActivated = true;
    options.siteForCookies = &request.url;
    options.initiator = request.initiator.isValid() ? &request.initiator : nullptr;
    options.referrer = request.referrer.isValid() ? &request.referrer : nullptr;
    options.referrerPolicy = request.referrerPolicy;
    options.userAgent = userAgent;
    options.blobEntry = request.blob;
    if (request.post) {
        headers.add("Content-Type", StringView(request.contentType.data(), request.contentType.size()));
        options.method = net::HttpMethod::Post;
        options.headers = &headers;
        options.body = request.body.data();
        options.bodyLength = request.body.size();
    }
    if (!m_file || !m_loader.start(request.url, options))
        finish(true);
}

void FileDownload::cancel()
{
    m_loader.cancel();
    if (m_file) {
        fclose(m_file);
        m_file = nullptr;
        unlink(m_path.data());
    }
    m_finished = true;
}

DownloadState FileDownload::state() const
{
    DownloadState state;
    state.id = m_id;
    state.received = m_received;
    state.total = m_total;
    state.finished = m_finished;
    state.failed = m_failed;
    state.name.append(m_name.data(), m_name.size());
    return state;
}

void FileDownload::onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers)
{
    if (status >= 400) {
        m_loader.cancel();
        finish(true);
        return;
    }
    downloadName(headers.get("content-disposition"), StringView(m_suggestedName.data(), m_suggestedName.size()), url, m_name);
    if (headers.contains("content-encoding"))
        m_total = 0;
    else if (headers.contains("content-length"))
        m_total = parseLength(headers.get("content-length").trimmedAsciiWhitespace());
    m_listener.downloadChanged(*this);
}

void FileDownload::onResourceData(const u8* data, usize length)
{
    if (!m_file)
        return;
    if (fwrite(data, 1, length, m_file) != length) {
        m_loader.cancel();
        finish(true);
        return;
    }
    m_received += length;
    const u64 now = platform::monotonicMilliseconds();
    if (now - m_reported < kReportInterval)
        return;
    m_reported = now;
    m_listener.downloadChanged(*this);
}

void FileDownload::onResourceFinished(net::NetError error)
{
    if (!m_finished)
        finish(error != net::NetError::None);
}

void FileDownload::finish(bool failed)
{
    if (m_file) {
        failed = fclose(m_file) != 0 || failed;
        m_file = nullptr;
    }
    if (failed)
        unlink(m_path.data());
    m_failed = failed;
    m_finished = true;
    m_listener.downloadChanged(*this);
}

}
