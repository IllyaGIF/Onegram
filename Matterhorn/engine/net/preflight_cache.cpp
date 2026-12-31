#include "net/preflight_cache.h"

namespace mh::net {

namespace {

constexpr usize kMaximumEntries = 128;
constexpr u64 kDefaultAge = 5;
constexpr u64 kMaximumAge = 7200;

StringView viewOf(const Vector<char, Pool::Network>& text)
{
    return StringView(text.data(), text.size());
}

template <typename Visitor> void forEachToken(StringView list, const Visitor& visit)
{
    for (usize begin = 0; begin < list.length();) {
        const usize comma = list.find(',', begin);
        const usize end = comma == StringView::kNotFound ? list.length() : comma;
        const StringView token = list.substring(begin, end - begin).trimmedAsciiWhitespace();
        if (!token.isEmpty())
            visit(token);
        begin = end + 1;
    }
}

u64 maximumAge(StringView value)
{
    value = value.trimmedAsciiWhitespace();
    if (value.isEmpty())
        return kDefaultAge;
    u64 age = 0;
    for (char digit : value) {
        if (digit < '0' || digit > '9')
            return value[0] == '-' ? 0 : kDefaultAge;
        age = age * 10 + static_cast<u64>(digit - '0');
        if (age > kMaximumAge)
            return kMaximumAge;
    }
    return age;
}

}

bool PreflightCache::permits(const Entry& entry, Kind kind, StringView name, u64 now)
{
    for (const Permission& permission : entry.permissions) {
        if (permission.kind != kind || permission.expires <= now)
            continue;
        const StringView allowed = viewOf(permission.name);
        if (kind == Kind::Method ? allowed == name : allowed.equalsIgnoringAsciiCase(name))
            return true;
        if (allowed == "*" && (kind == Kind::Method || !name.equalsIgnoringAsciiCase("authorization")))
            return true;
    }
    return false;
}

void PreflightCache::permit(Entry& entry, Kind kind, StringView name, u64 expires)
{
    for (Permission& permission : entry.permissions) {
        if (permission.kind == kind && viewOf(permission.name).equalsIgnoringAsciiCase(name)) {
            permission.expires = expires;
            return;
        }
    }
    Permission permission;
    permission.name.append(name.data(), name.length());
    permission.expires = expires;
    permission.kind = kind;
    entry.permissions.push(move(permission));
}

void PreflightCache::permitList(Entry& entry, Kind kind, StringView list, bool wildcard, u64 expires)
{
    forEachToken(list, [&](StringView token) {
        if (token != "*" || wildcard)
            permit(entry, kind, token, expires);
    });
}

bool PreflightCache::allows(StringView key, StringView method, StringView headers, u64 now) const
{
    for (const Entry& entry : m_entries) {
        if (viewOf(entry.key) != key)
            continue;
        bool allowed = permits(entry, Kind::Method, method, now);
        forEachToken(headers, [&](StringView name) { allowed = allowed && permits(entry, Kind::Header, name, now); });
        return allowed;
    }
    return false;
}

void PreflightCache::store(StringView key, StringView method, const HeaderList& response, StringView headers, bool wildcard, u64 now)
{
    const u64 age = maximumAge(response.get("access-control-max-age"));
    forget(key);
    if (!age)
        return;
    if (m_entries.size() == kMaximumEntries)
        m_entries.remove(0);
    Entry entry;
    entry.key.append(key.data(), key.length());
    const u64 expires = now + age * 1000;
    permit(entry, Kind::Method, method, expires);
    permitList(entry, Kind::Header, headers, false, expires);
    response.forEachValue("access-control-allow-methods", [&](StringView value) { permitList(entry, Kind::Method, value, wildcard, expires); });
    response.forEachValue("access-control-allow-headers", [&](StringView value) { permitList(entry, Kind::Header, value, wildcard, expires); });
    m_entries.push(move(entry));
}

void PreflightCache::forget(StringView key)
{
    for (usize index = 0; index < m_entries.size(); ++index) {
        if (viewOf(m_entries[index].key) == key) {
            m_entries.remove(index);
            return;
        }
    }
}

}
