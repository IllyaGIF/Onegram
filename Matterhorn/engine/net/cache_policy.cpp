#include "net/cache_policy.h"

#include "net/http_date.h"

namespace mh::net {

namespace {

constexpr i64 kMaximumDelta = 0x7fffffff;

bool parseDeltaSeconds(StringView text, i64& result)
{
    if (text.isEmpty())
        return false;
    i64 value = 0;
    for (char c : text) {
        if (c < '0' || c > '9')
            return false;
        if (value < kMaximumDelta)
            value = value * 10 + (c - '0');
    }
    result = value < kMaximumDelta ? value : kMaximumDelta;
    return true;
}

StringView unquoted(StringView value)
{
    if (value.length() >= 2 && value[0] == '"' && value[value.length() - 1] == '"')
        return value.substring(1, value.length() - 2);
    return value;
}

void applyDirective(StringView directive, CacheControl& control)
{
    directive = directive.trimmedAsciiWhitespace();
    if (directive.isEmpty())
        return;
    usize equals = directive.find('=');
    StringView name = (equals == StringView::kNotFound ? directive : directive.substring(0, equals)).trimmedAsciiWhitespace();
    StringView value = equals == StringView::kNotFound ? StringView() : unquoted(directive.substring(equals + 1).trimmedAsciiWhitespace());
    if (name.equalsIgnoringAsciiCase("no-store")) {
        control.noStore = true;
    } else if (name.equalsIgnoringAsciiCase("no-cache")) {
        control.noCache = true;
    } else if (name.equalsIgnoringAsciiCase("must-revalidate")) {
        control.mustRevalidate = true;
    } else if (name.equalsIgnoringAsciiCase("immutable")) {
        control.immutable = true;
    } else if (name.equalsIgnoringAsciiCase("stale-while-revalidate")) {
        if (!parseDeltaSeconds(value, control.staleWhileRevalidate))
            control.staleWhileRevalidate = 0;
    } else if (name.equalsIgnoringAsciiCase("max-age")) {
        i64 seconds;
        if (parseDeltaSeconds(value, seconds)) {
            if (control.maxAge < 0 || seconds < control.maxAge)
                control.maxAge = seconds;
        } else {
            control.maxAge = 0;
        }
    }
}

i64 headerDate(const HeaderList& headers, StringView name, bool& present)
{
    present = headers.contains(name);
    i64 seconds = 0;
    if (!present || !parseHttpDate(headers.get(name), seconds))
        return -1;
    return seconds;
}

}

CacheControl parseCacheControl(const HeaderList& headers)
{
    CacheControl control;
    bool sawCacheControl = false;
    headers.forEachValue("cache-control", [&](StringView value) {
        sawCacheControl = true;
        bool quoted = false;
        usize start = 0;
        for (usize index = 0; index <= value.length(); ++index) {
            if (index < value.length() && value[index] == '"')
                quoted = !quoted;
            if (index == value.length() || (value[index] == ',' && !quoted)) {
                applyDirective(value.substring(start, index - start), control);
                start = index + 1;
            }
        }
    });
    if (!sawCacheControl) {
        headers.forEachValue("pragma", [&](StringView value) {
            if (value.trimmedAsciiWhitespace().equalsIgnoringAsciiCase("no-cache"))
                control.noCache = true;
        });
    }
    return control;
}

bool isHeuristicallyCacheable(u16 status)
{
    switch (status) {
    case 200:
    case 203:
    case 204:
    case 300:
    case 301:
    case 308:
    case 404:
    case 405:
    case 410:
    case 414:
    case 501:
        return true;
    default:
        return false;
    }
}

bool hasValidators(const HeaderList& headers)
{
    return headers.contains("etag") || headers.contains("last-modified");
}

bool isStorableResponse(u16 status, const HeaderList& headers, const CacheControl& control)
{
    if (control.noStore || status < 200 || status == 206 || status == 304)
        return false;
    bool varyAll = false;
    headers.forEachValue("vary", [&](StringView value) {
        usize start = 0;
        while (start <= value.length()) {
            usize comma = value.find(',', start);
            usize end = comma == StringView::kNotFound ? value.length() : comma;
            if (value.substring(start, end - start).trimmedAsciiWhitespace() == StringView("*"))
                varyAll = true;
            if (comma == StringView::kNotFound)
                break;
            start = comma + 1;
        }
    });
    if (varyAll)
        return false;
    bool explicitFreshness = control.maxAge >= 0 || headers.contains("expires");
    if (!explicitFreshness && !isHeuristicallyCacheable(status))
        return false;
    return hasValidators(headers) || freshnessLifetime(status, headers, control) + control.staleWhileRevalidate > 0;
}

i64 freshnessLifetime(u16 status, const HeaderList& headers, const CacheControl& control)
{
    if (control.maxAge >= 0)
        return control.maxAge;
    bool hasDate;
    i64 date = headerDate(headers, "date", hasDate);
    bool hasExpires;
    i64 expires = headerDate(headers, "expires", hasExpires);
    if (hasExpires) {
        if (expires < 0 || date < 0)
            return 0;
        return expires > date ? expires - date : 0;
    }
    if (!isHeuristicallyCacheable(status))
        return 0;
    bool hasLastModified;
    i64 lastModified = headerDate(headers, "last-modified", hasLastModified);
    if (lastModified < 0 || date < 0 || lastModified >= date)
        return 0;
    return (date - lastModified) / 10;
}

i64 currentAge(const HeaderList& headers, i64 requestTime, i64 responseTime, i64 now)
{
    bool hasDate;
    i64 date = headerDate(headers, "date", hasDate);
    i64 ageValue = 0;
    if (headers.contains("age")) {
        i64 parsed;
        if (parseDeltaSeconds(headers.get("age").trimmedAsciiWhitespace(), parsed))
            ageValue = parsed;
    }
    i64 apparentAge = date >= 0 && responseTime > date ? responseTime - date : 0;
    i64 responseDelay = responseTime > requestTime ? responseTime - requestTime : 0;
    i64 correctedAge = ageValue + responseDelay;
    i64 initialAge = apparentAge > correctedAge ? apparentAge : correctedAge;
    i64 resident = now > responseTime ? now - responseTime : 0;
    return initialAge + resident;
}

bool isUnstorableHeader(StringView name)
{
    return name.equalsIgnoringAsciiCase("connection") || name.equalsIgnoringAsciiCase("keep-alive") || name.equalsIgnoringAsciiCase("proxy-connection") || name.equalsIgnoringAsciiCase("transfer-encoding") || name.equalsIgnoringAsciiCase("upgrade") || name.equalsIgnoringAsciiCase("te") || name.equalsIgnoringAsciiCase("trailer") || name.equalsIgnoringAsciiCase("proxy-authenticate") || name.equalsIgnoringAsciiCase("set-cookie") || name.equalsIgnoringAsciiCase("set-cookie2");
}

}
