#include "net/hsts.h"

#include "base/memory.h"
#include "platform/file.h"

#include <stdio.h>
#include <string.h>

namespace mh::net {

namespace {

constexpr u32 kFileMagic = 0x3153484du;
constexpr i64 kMaximumAge = 400ll * 24 * 3600;

StringView trimmed(StringView text)
{
    usize start = 0;
    usize end = text.length();
    while (start < end && (text[start] == ' ' || text[start] == '\t'))
        ++start;
    while (end > start && (text[end - 1] == ' ' || text[end - 1] == '\t'))
        --end;
    return text.substring(start, end - start);
}

StringView unquoted(StringView text)
{
    if (text.length() >= 2 && text[0] == '"' && text[text.length() - 1] == '"')
        return text.substring(1, text.length() - 2);
    return text;
}

}

HstsStore::~HstsStore()
{
    clear();
}

void HstsStore::clear()
{
    for (Entry& entry : m_entries)
        memory::deallocate(Pool::Network, entry.host, entry.hostLength);
    m_entries.clear();
}

void HstsStore::removeAt(usize index)
{
    memory::deallocate(Pool::Network, m_entries[index].host, m_entries[index].hostLength);
    m_entries.removeUnordered(index);
}

void HstsStore::insert(StringView host, bool includeSubdomains, i64 expiry)
{
    if (host.isEmpty() || host.length() > 0xffff)
        return;
    for (usize index = 0; index < m_entries.size(); ++index) {
        if (m_entries[index].name() == host) {
            m_entries[index].includeSubdomains = includeSubdomains;
            m_entries[index].expiry = expiry;
            return;
        }
    }
    if (m_entries.size() >= kMaximumEntries) {
        usize oldest = 0;
        for (usize index = 1; index < m_entries.size(); ++index) {
            if (m_entries[index].expiry < m_entries[oldest].expiry)
                oldest = index;
        }
        removeAt(oldest);
    }
    char* copy = static_cast<char*>(memory::tryAllocate(Pool::Network, host.length()));
    if (!copy)
        return;
    memcpy(copy, host.data(), host.length());
    m_entries.push(Entry { copy, static_cast<u16>(host.length()), includeSubdomains, expiry });
}

void HstsStore::processHeader(const Url& url, StringView value, i64 now)
{
    if (url.scheme() != StringView("https") || url.hostKind() != HostKind::Domain)
        return;
    bool hasMaxAge = false;
    bool includeSubdomains = false;
    i64 maxAge = 0;
    usize start = 0;
    while (start <= value.length()) {
        usize semicolon = value.find(';', start);
        usize end = semicolon == StringView::kNotFound ? value.length() : semicolon;
        StringView directive = trimmed(value.substring(start, end - start));
        usize equals = directive.find('=');
        StringView name = trimmed(equals == StringView::kNotFound ? directive : directive.substring(0, equals));
        StringView argument = equals == StringView::kNotFound ? StringView() : unquoted(trimmed(directive.substring(equals + 1)));
        if (name.equalsIgnoringAsciiCase("max-age")) {
            if (hasMaxAge || argument.isEmpty())
                return;
            maxAge = 0;
            for (char c : argument) {
                if (!isAsciiDigit(c))
                    return;
                if (maxAge < kMaximumAge)
                    maxAge = maxAge * 10 + (c - '0');
            }
            hasMaxAge = true;
        } else if (name.equalsIgnoringAsciiCase("includesubdomains")) {
            if (includeSubdomains)
                return;
            includeSubdomains = true;
        }
        if (semicolon == StringView::kNotFound)
            break;
        start = semicolon + 1;
    }
    if (!hasMaxAge)
        return;
    StringView host = url.hostname();
    if (maxAge == 0) {
        for (usize index = 0; index < m_entries.size(); ++index) {
            if (m_entries[index].name() == host) {
                removeAt(index);
                break;
            }
        }
        return;
    }
    insert(host, includeSubdomains, now + (maxAge < kMaximumAge ? maxAge : kMaximumAge));
}

bool HstsStore::shouldUpgrade(StringView host, i64 now) const
{
    for (const Entry& entry : m_entries) {
        if (entry.expiry <= now)
            continue;
        StringView name = entry.name();
        if (host == name)
            return true;
        if (entry.includeSubdomains && host.length() > name.length() && host.endsWith(name) && host[host.length() - name.length() - 1] == '.')
            return true;
    }
    return false;
}

bool HstsStore::upgrade(const Url& url, i64 now, Url& upgraded) const
{
    if (url.scheme() != StringView("http") || url.hostKind() != HostKind::Domain || !shouldUpgrade(url.hostname(), now))
        return false;
    Vector<char> text;
    auto add = [&](StringView part) {
        if (!part.isEmpty())
            text.append(part.data(), part.length());
    };
    add("https://");
    if (!url.username().isEmpty() || !url.password().isEmpty()) {
        add(url.username());
        if (!url.password().isEmpty()) {
            add(":");
            add(url.password());
        }
        add("@");
    }
    add(url.hostname());
    if (url.hasPort()) {
        char port[8];
        int length = snprintf(port, sizeof(port), ":%d", url.port());
        add(StringView(port, static_cast<usize>(length)));
    }
    add(url.pathname());
    add(url.search());
    add(url.hash());
    return Url::parse(StringView(text.data(), text.size()), nullptr, upgraded);
}

bool HstsStore::save(const char* path, i64 now) const
{
    Vector<u8> buffer;
    u32 count = 0;
    for (const Entry& entry : m_entries) {
        if (entry.expiry > now)
            ++count;
    }
    buffer.append(reinterpret_cast<const u8*>(&kFileMagic), 4);
    buffer.append(reinterpret_cast<const u8*>(&count), 4);
    for (const Entry& entry : m_entries) {
        if (entry.expiry <= now)
            continue;
        u8 include = entry.includeSubdomains ? 1 : 0;
        buffer.append(reinterpret_cast<const u8*>(&entry.hostLength), 2);
        buffer.append(&include, 1);
        buffer.append(reinterpret_cast<const u8*>(&entry.expiry), 8);
        buffer.append(reinterpret_cast<const u8*>(entry.host), entry.hostLength);
    }
    return platform::writeFileAtomically(path, buffer.data(), buffer.size());
}

bool HstsStore::load(const char* path, i64 now)
{
    Vector<u8> buffer;
    platform::FileResult result = platform::readFile(path, buffer, 1024 * 1024);
    if (result == platform::FileResult::NotFound)
        return true;
    if (result != platform::FileResult::Ok || buffer.size() < 8)
        return false;
    u32 magic;
    u32 count;
    memcpy(&magic, buffer.data(), 4);
    memcpy(&count, buffer.data() + 4, 4);
    if (magic != kFileMagic)
        return false;
    clear();
    usize offset = 8;
    for (u32 index = 0; index < count; ++index) {
        if (buffer.size() - offset < 11)
            return false;
        u16 length;
        u8 include;
        i64 expiry;
        memcpy(&length, buffer.data() + offset, 2);
        memcpy(&include, buffer.data() + offset + 2, 1);
        memcpy(&expiry, buffer.data() + offset + 3, 8);
        offset += 11;
        if (buffer.size() - offset < length)
            return false;
        if (expiry > now)
            insert(StringView(reinterpret_cast<const char*>(buffer.data() + offset), length), include != 0, expiry);
        offset += length;
    }
    return true;
}

}
