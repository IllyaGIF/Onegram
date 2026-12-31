#include "net/cookie_jar.h"

#include "base/memory.h"
#include "net/http_date.h"
#include "net/idna.h"
#include "net/public_suffix.h"
#include "platform/file.h"

#include <string.h>

namespace mh::net {

namespace {

constexpr u32 kFileMagic = 0x3243484du;
constexpr u32 kUnpartitionedFileMagic = 0x3143484du;
constexpr u8 kUnknownPartition = 8;
constexpr StringView kNamePrefixes[] = { "__Secure-", "__Host-", "__Http-", "__Host-Http-" };
constexpr usize kMaximumFileSize = 4 * 1024 * 1024;

StringView trimWhitespace(StringView text)
{
    usize start = 0;
    usize end = text.length();
    while (start < end && (text[start] == ' ' || text[start] == '\t'))
        ++start;
    while (end > start && (text[end - 1] == ' ' || text[end - 1] == '\t'))
        --end;
    return text.substring(start, end - start);
}

bool hasForbiddenControl(StringView text)
{
    for (char c : text) {
        u8 b = static_cast<u8>(c);
        if ((b <= 0x08) || (b >= 0x0a && b <= 0x1f) || b == 0x7f)
            return true;
    }
    return false;
}

bool startsWithIgnoringCase(StringView text, StringView prefix)
{
    return text.length() >= prefix.length() && text.substring(0, prefix.length()).equalsIgnoringAsciiCase(prefix);
}

StringView defaultPath(const Url& url)
{
    StringView path = url.pathname();
    if (path.isEmpty() || path[0] != '/')
        return "/";
    usize last = 0;
    for (usize index = 0; index < path.length(); ++index) {
        if (path[index] == '/')
            last = index;
    }
    return last == 0 ? StringView("/") : path.substring(0, last);
}

bool isIpHost(const Url& url)
{
    return url.hostKind() == HostKind::Ipv4 || url.hostKind() == HostKind::Ipv6;
}

bool cookieableHost(const Url& url)
{
    HostKind kind = url.hostKind();
    return (kind == HostKind::Domain || kind == HostKind::Ipv4 || kind == HostKind::Ipv6) && (url.scheme() == StringView("http") || url.scheme() == StringView("https") || url.scheme() == StringView("ws") || url.scheme() == StringView("wss"));
}

bool parseMaxAge(StringView value, i64 now, i64& expiry)
{
    if (value.isEmpty())
        return false;
    usize start = 0;
    bool negative = false;
    if (value[0] == '-') {
        negative = true;
        start = 1;
    }
    if (start >= value.length())
        return false;
    i64 seconds = 0;
    for (usize index = start; index < value.length(); ++index) {
        if (!isAsciiDigit(value[index]))
            return false;
        if (seconds < CookieJar::kMaximumLifetime * 2)
            seconds = seconds * 10 + (value[index] - '0');
    }
    if (negative || seconds <= 0)
        expiry = 0;
    else
        expiry = now + (seconds < CookieJar::kMaximumLifetime ? seconds : CookieJar::kMaximumLifetime);
    return true;
}

template <typename T> void appendValue(Vector<u8>& buffer, T value)
{
    buffer.append(reinterpret_cast<const u8*>(&value), sizeof(value));
}

template <typename T> bool readValue(const Vector<u8>& buffer, usize& offset, T& value)
{
    if (buffer.size() - offset < sizeof(value))
        return false;
    memcpy(&value, buffer.data() + offset, sizeof(value));
    offset += sizeof(value);
    return true;
}

}

bool domainMatches(StringView host, StringView domain)
{
    if (host == domain)
        return true;
    return host.length() > domain.length() && host.endsWith(domain) && host[host.length() - domain.length() - 1] == '.';
}

bool pathMatches(StringView requestPath, StringView cookiePath)
{
    if (requestPath == cookiePath)
        return true;
    if (!requestPath.startsWith(cookiePath))
        return false;
    return cookiePath[cookiePath.length() - 1] == '/' || requestPath[cookiePath.length()] == '/';
}

bool isPotentiallyTrustworthy(const Url& url)
{
    if (url.scheme() == StringView("https") || url.scheme() == StringView("wss"))
        return true;
    StringView host = url.hostname();
    if (url.hostKind() == HostKind::Domain)
        return host == StringView("localhost") || host.endsWith(".localhost");
    if (url.hostKind() == HostKind::Ipv4)
        return host.startsWith("127.");
    if (url.hostKind() == HostKind::Ipv6)
        return host == StringView("[::1]");
    return false;
}

void upgradeInsecureUrl(Url& url)
{
    if (url.scheme() == "http" && !isPotentiallyTrustworthy(url))
        url.set(UrlPart::Protocol, "https");
}

CookieContext cookieContextFor(const Url& url, const Url& topLevel, bool crossSite)
{
    CookieContext context;
    const Url& top = topLevel.isValid() ? topLevel : url;
    const StringView host = url.hostname();
    const StringView topHost = top.hostname();
    const StringView site = registrableDomain(host);
    const StringView topSite = registrableDomain(topHost);
    const bool secure = top.scheme() == "https" || top.scheme() == "wss";
    const bool sameScheme = secure == (url.scheme() == "https" || url.scheme() == "wss");
    context.sameSite = !crossSite && sameScheme && (site.isEmpty() || topSite.isEmpty() ? host == topHost : site == topSite);
    const StringView scheme = secure ? StringView("https://") : StringView("http://");
    const StringView partition = topSite.isEmpty() ? topHost : topSite;
    context.partition.append(scheme.data(), scheme.length());
    context.partition.append(partition.data(), partition.length());
    return context;
}

CookieJar::~CookieJar()
{
    clear();
}

bool CookieJar::allocateStrings(Cookie& cookie, StringView name, StringView value, StringView domain, StringView path, StringView partition)
{
    if (name.length() > 0xffff || value.length() > 0xffff || domain.length() > 0xffff || path.length() > 0xffff || partition.length() > 0xffff)
        return false;
    cookie.nameLength = static_cast<u16>(name.length());
    cookie.valueLength = static_cast<u16>(value.length());
    cookie.domainLength = static_cast<u16>(domain.length());
    cookie.pathLength = static_cast<u16>(path.length());
    cookie.partitionLength = static_cast<u16>(partition.length());
    usize size = cookie.storageSize();
    cookie.storage = static_cast<char*>(memory::tryAllocate(Pool::Network, size ? size : 1));
    if (!cookie.storage)
        return false;
    char* cursor = cookie.storage;
    const StringView parts[] = { name, value, domain, path, partition };
    for (StringView part : parts) {
        if (!part.isEmpty())
            memcpy(cursor, part.data(), part.length());
        cursor += part.length();
    }
    return true;
}

void CookieJar::releaseStrings(Cookie& cookie)
{
    if (!cookie.storage)
        return;
    usize size = cookie.storageSize();
    memory::deallocate(Pool::Network, cookie.storage, size ? size : 1);
    cookie.storage = nullptr;
}

void CookieJar::setChangeHandler(ChangeHandler handler, void* context)
{
    m_changeHandler = handler;
    m_changeContext = context;
}

void CookieJar::reportChange()
{
    if (m_changeHandler)
        m_changeHandler(m_changeContext);
}

void CookieJar::removeAt(usize index)
{
    releaseStrings(m_cookies[index]);
    m_cookies.removeUnordered(index);
}

void CookieJar::clear()
{
    for (Cookie& cookie : m_cookies)
        releaseStrings(cookie);
    m_cookies.clear();
}

void CookieJar::removeExpired(i64 now)
{
    for (usize index = m_cookies.size(); index > 0; --index) {
        const Cookie& cookie = m_cookies[index - 1];
        if (cookie.persistent && cookie.expiry <= now)
            removeAt(index - 1);
    }
}

void CookieJar::enforceLimits(StringView registrable, i64 now)
{
    auto evict = [&](bool limitToDomain, usize maximum) {
        while (true) {
            usize count = 0;
            usize victim = m_cookies.size();
            bool victimExpired = false;
            for (usize index = 0; index < m_cookies.size(); ++index) {
                const Cookie& cookie = m_cookies[index];
                if (limitToDomain && !domainMatches(cookie.domain(), registrable))
                    continue;
                ++count;
                bool expired = cookie.persistent && cookie.expiry <= now;
                if (victim == m_cookies.size() || (expired && !victimExpired) || (expired == victimExpired && cookie.lastAccess < m_cookies[victim].lastAccess)) {
                    victim = index;
                    victimExpired = expired;
                }
            }
            if (count <= maximum || victim == m_cookies.size())
                return;
            removeAt(victim);
        }
    };
    if (!registrable.isEmpty())
        evict(true, kMaximumPerDomain);
    evict(false, kMaximumTotal);
}

void CookieJar::setFromHeader(const Url& url, StringView header, const CookieContext& context, i64 now)
{
    if (!cookieableHost(url) || hasForbiddenControl(header))
        return;
    usize semicolon = header.find(';');
    StringView nameValue = semicolon == StringView::kNotFound ? header : header.substring(0, semicolon);
    StringView name;
    StringView value;
    usize equals = nameValue.find('=');
    if (equals == StringView::kNotFound) {
        value = trimWhitespace(nameValue);
    } else {
        name = trimWhitespace(nameValue.substring(0, equals));
        value = trimWhitespace(nameValue.substring(equals + 1));
    }
    if ((name.isEmpty() && value.isEmpty()) || name.length() + value.length() > kMaximumNameValue)
        return;
    if (name.isEmpty()) {
        for (StringView prefix : kNamePrefixes) {
            if (startsWithIgnoringCase(value, prefix))
                return;
        }
    }

    bool hasMaxAge = false;
    bool hasExpires = false;
    i64 maxAgeExpiry = 0;
    i64 expiresAt = 0;
    bool hasDomain = false;
    StringView domainAttribute;
    StringView pathAttribute;
    bool secure = false;
    bool httpOnly = false;
    bool partitioned = false;
    SameSite sameSite = SameSite::Unspecified;

    usize cursor = semicolon == StringView::kNotFound ? header.length() : semicolon + 1;
    while (cursor < header.length()) {
        usize next = header.find(';', cursor);
        usize end = next == StringView::kNotFound ? header.length() : next;
        StringView attribute = header.substring(cursor, end - cursor);
        cursor = end + 1;
        usize attributeEquals = attribute.find('=');
        StringView key = trimWhitespace(attributeEquals == StringView::kNotFound ? attribute : attribute.substring(0, attributeEquals));
        StringView attributeValue = attributeEquals == StringView::kNotFound ? StringView() : trimWhitespace(attribute.substring(attributeEquals + 1));
        if (attributeValue.length() > kMaximumAttributeValue)
            continue;
        if (key.equalsIgnoringAsciiCase("expires")) {
            i64 parsed;
            if (parseHttpDate(attributeValue, parsed)) {
                hasExpires = true;
                expiresAt = parsed;
            }
        } else if (key.equalsIgnoringAsciiCase("max-age")) {
            if (parseMaxAge(attributeValue, now, maxAgeExpiry))
                hasMaxAge = true;
        } else if (key.equalsIgnoringAsciiCase("domain")) {
            if (attributeValue.isEmpty())
                continue;
            if (attributeValue[0] == '.')
                attributeValue = attributeValue.substring(1);
            hasDomain = true;
            domainAttribute = attributeValue;
        } else if (key.equalsIgnoringAsciiCase("path")) {
            pathAttribute = !attributeValue.isEmpty() && attributeValue[0] == '/' ? attributeValue : StringView();
        } else if (key.equalsIgnoringAsciiCase("secure")) {
            secure = true;
        } else if (key.equalsIgnoringAsciiCase("httponly")) {
            httpOnly = true;
        } else if (key.equalsIgnoringAsciiCase("samesite")) {
            if (attributeValue.equalsIgnoringAsciiCase("none"))
                sameSite = SameSite::None;
            else if (attributeValue.equalsIgnoringAsciiCase("lax"))
                sameSite = SameSite::Lax;
            else if (attributeValue.equalsIgnoringAsciiCase("strict"))
                sameSite = SameSite::Strict;
            else
                sameSite = SameSite::Unspecified;
        } else if (key.equalsIgnoringAsciiCase("partitioned")) {
            partitioned = true;
        }
    }

    bool persistent = hasMaxAge || hasExpires;
    i64 expiry = hasMaxAge ? maxAgeExpiry : expiresAt;
    if (persistent && expiry > now + kMaximumLifetime)
        expiry = now + kMaximumLifetime;

    StringView host = url.hostname();
    Vector<char> canonicalDomain;
    bool hostOnly = true;
    StringView domain = host;
    if (hasDomain) {
        if (!domainToAscii(domainAttribute, canonicalDomain))
            return;
        StringView canonical(canonicalDomain.data(), canonicalDomain.size());
        if (isIpHost(url)) {
            if (canonical != host)
                return;
        } else if (isPublicSuffix(canonical)) {
            if (canonical != host)
                return;
        } else {
            if (!domainMatches(host, canonical))
                return;
            hostOnly = false;
            domain = canonical;
        }
    }

    StringView path = pathAttribute.isEmpty() ? defaultPath(url) : pathAttribute;
    bool secureOrigin = isPotentiallyTrustworthy(url);
    if (secure && !secureOrigin)
        return;
    if (httpOnly && context.fromScript)
        return;
    if (sameSite == SameSite::None && !secure)
        return;
    if (sameSite != SameSite::None && !context.sameSite && !context.topLevelNavigation)
        return;
    if (startsWithIgnoringCase(name, "__Secure-") && !(secure && secureOrigin))
        return;
    if (startsWithIgnoringCase(name, "__Host-") && !(secure && secureOrigin && !hasDomain && pathAttribute == StringView("/")))
        return;
    if ((startsWithIgnoringCase(name, "__Http-") || startsWithIgnoringCase(name, "__Host-Http-")) && !(secure && secureOrigin && httpOnly))
        return;
    if (partitioned && !(secure && secureOrigin))
        return;
    const StringView partition = partitioned ? StringView(context.partition.data(), context.partition.size()) : StringView();

    if (!secure && !secureOrigin) {
        for (const Cookie& existing : m_cookies) {
            if (existing.secure && existing.name() == name && (domainMatches(existing.domain(), domain) || domainMatches(domain, existing.domain())) && pathMatches(path, existing.path()))
                return;
        }
    }

    i64 creation = now;
    bool wasSaved = false;
    bool staysSaved = false;
    for (usize index = 0; index < m_cookies.size(); ++index) {
        const Cookie& existing = m_cookies[index];
        if (existing.name() == name && existing.domain() == domain && existing.hostOnly == hostOnly && existing.path() == path && existing.partition() == partition) {
            if (existing.httpOnly && context.fromScript)
                return;
            creation = existing.creation;
            wasSaved = existing.persistent;
            staysSaved = wasSaved && persistent && existing.value() == value && existing.secure == secure && existing.httpOnly == httpOnly
                && existing.sameSite == sameSite && expiry >= existing.expiry && expiry - existing.expiry < kUnsavedExtension;
            removeAt(index);
            break;
        }
    }
    if (persistent && expiry <= now) {
        if (wasSaved)
            reportChange();
        return;
    }

    Cookie cookie {};
    if (!allocateStrings(cookie, name, value, domain, path, partition))
        return;
    cookie.expiry = persistent ? expiry : 0;
    cookie.creation = creation;
    cookie.lastAccess = now;
    cookie.persistent = persistent;
    cookie.hostOnly = hostOnly;
    cookie.secure = secure;
    cookie.httpOnly = httpOnly;
    cookie.sameSite = sameSite;
    m_cookies.push(cookie);
    StringView registrable = registrableDomain(m_cookies.last().domain());
    enforceLimits(registrable.isEmpty() ? m_cookies.last().domain() : registrable, now);
    if ((persistent || wasSaved) && !staysSaved)
        reportChange();
}

void CookieJar::buildCookieHeader(const Url& url, const CookieContext& context, i64 now, Vector<char, Pool::Network>& output)
{
    output.clear();
    if (!cookieableHost(url))
        return;
    StringView host = url.hostname();
    StringView path = url.pathname().isEmpty() ? StringView("/") : url.pathname();
    bool secureOrigin = isPotentiallyTrustworthy(url);
    bool ipHost = isIpHost(url);
    Vector<u32, Pool::Network> selected;
    for (usize index = 0; index < m_cookies.size(); ++index) {
        const Cookie& cookie = m_cookies[index];
        if (cookie.persistent && cookie.expiry <= now)
            continue;
        if (cookie.hostOnly ? host != cookie.domain() : (ipHost || !domainMatches(host, cookie.domain())))
            continue;
        if (!pathMatches(path, cookie.path()) || (cookie.partitionLength && cookie.partition() != StringView(context.partition.data(), context.partition.size())))
            continue;
        if ((cookie.secure && !secureOrigin) || (cookie.httpOnly && context.fromScript))
            continue;
        if (!context.sameSite) {
            SameSite effective = cookie.sameSite == SameSite::Unspecified ? SameSite::Lax : cookie.sameSite;
            if (effective == SameSite::Strict)
                continue;
            if (effective == SameSite::Lax && !(context.topLevelNavigation && context.safeMethod))
                continue;
        }
        selected.push(static_cast<u32>(index));
    }
    for (usize index = 1; index < selected.size(); ++index) {
        u32 current = selected[index];
        usize position = index;
        while (position > 0) {
            const Cookie& previous = m_cookies[selected[position - 1]];
            const Cookie& candidate = m_cookies[current];
            bool before = candidate.pathLength > previous.pathLength || (candidate.pathLength == previous.pathLength && candidate.creation < previous.creation);
            if (!before)
                break;
            selected[position] = selected[position - 1];
            --position;
        }
        selected[position] = current;
    }
    for (usize index = 0; index < selected.size(); ++index) {
        Cookie& cookie = m_cookies[selected[index]];
        if (index)
            output.append("; ", 2);
        if (cookie.nameLength) {
            output.append(cookie.name().data(), cookie.nameLength);
            output.push('=');
        }
        if (cookie.valueLength)
            output.append(cookie.value().data(), cookie.valueLength);
        cookie.lastAccess = now;
    }
}

bool CookieJar::save(const char* path, i64 now) const
{
    Vector<u8> buffer;
    appendValue(buffer, kFileMagic);
    u32 count = 0;
    for (const Cookie& cookie : m_cookies) {
        if (cookie.persistent && cookie.expiry > now)
            ++count;
    }
    appendValue(buffer, count);
    for (const Cookie& cookie : m_cookies) {
        if (!cookie.persistent || cookie.expiry <= now)
            continue;
        appendValue(buffer, cookie.nameLength);
        appendValue(buffer, cookie.valueLength);
        appendValue(buffer, cookie.domainLength);
        appendValue(buffer, cookie.pathLength);
        appendValue(buffer, cookie.partitionLength);
        appendValue(buffer, cookie.expiry);
        appendValue(buffer, cookie.creation);
        appendValue(buffer, cookie.lastAccess);
        u8 flags = static_cast<u8>((cookie.hostOnly ? 1 : 0) | (cookie.secure ? 2 : 0) | (cookie.httpOnly ? 4 : 0));
        appendValue(buffer, flags);
        appendValue(buffer, static_cast<u8>(cookie.sameSite));
        if (cookie.storageSize())
            buffer.append(reinterpret_cast<const u8*>(cookie.storage), cookie.storageSize());
    }
    return platform::writeFileAtomically(path, buffer.data(), buffer.size());
}

bool CookieJar::load(const char* path, i64 now)
{
    Vector<u8> buffer;
    platform::FileResult result = platform::readFile(path, buffer, kMaximumFileSize);
    if (result == platform::FileResult::NotFound)
        return true;
    if (result != platform::FileResult::Ok)
        return false;
    usize offset = 0;
    u32 magic;
    u32 count;
    if (!readValue(buffer, offset, magic) || (magic != kFileMagic && magic != kUnpartitionedFileMagic) || !readValue(buffer, offset, count))
        return false;
    clear();
    for (u32 index = 0; index < count; ++index) {
        u16 lengths[5] {};
        i64 expiry;
        i64 creation;
        i64 lastAccess;
        u8 flags;
        u8 sameSite;
        if (!readValue(buffer, offset, lengths[0]) || !readValue(buffer, offset, lengths[1]) || !readValue(buffer, offset, lengths[2]) || !readValue(buffer, offset, lengths[3]) || (magic == kFileMagic && !readValue(buffer, offset, lengths[4])) || !readValue(buffer, offset, expiry) || !readValue(buffer, offset, creation) || !readValue(buffer, offset, lastAccess) || !readValue(buffer, offset, flags) || !readValue(buffer, offset, sameSite))
            return false;
        usize total = static_cast<usize>(lengths[0]) + lengths[1] + lengths[2] + lengths[3] + lengths[4];
        if (buffer.size() - offset < total || sameSite > static_cast<u8>(SameSite::Strict))
            return false;
        const char* strings = reinterpret_cast<const char*>(buffer.data() + offset);
        offset += total;
        if (expiry <= now || m_cookies.size() >= kMaximumTotal || flags & kUnknownPartition)
            continue;
        Cookie cookie {};
        StringView name(strings, lengths[0]);
        StringView value(strings + lengths[0], lengths[1]);
        StringView domain(strings + lengths[0] + lengths[1], lengths[2]);
        StringView cookiePath(strings + lengths[0] + lengths[1] + lengths[2], lengths[3]);
        StringView partition(strings + lengths[0] + lengths[1] + lengths[2] + lengths[3], lengths[4]);
        if (domain.isEmpty() || cookiePath.isEmpty() || !allocateStrings(cookie, name, value, domain, cookiePath, partition))
            continue;
        cookie.expiry = expiry;
        cookie.creation = creation;
        cookie.lastAccess = lastAccess;
        cookie.persistent = true;
        cookie.hostOnly = flags & 1;
        cookie.secure = flags & 2;
        cookie.httpOnly = flags & 4;
        cookie.sameSite = static_cast<SameSite>(sameSite);
        m_cookies.push(cookie);
    }
    return true;
}

}
