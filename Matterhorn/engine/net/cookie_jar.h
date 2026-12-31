#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/url.h"

namespace mh::net {

enum class SameSite : u8 {
    Unspecified,
    None,
    Lax,
    Strict,
};

struct CookieContext {
    bool sameSite { true };
    bool topLevelNavigation { false };
    bool safeMethod { true };
    bool fromScript { false };
    Vector<char, Pool::Network> partition;
};

CookieContext cookieContextFor(const Url& url, const Url& topLevel, bool crossSite);

class CookieJar {
public:
    CookieJar() = default;
    ~CookieJar();

    CookieJar(const CookieJar&) = delete;
    CookieJar& operator=(const CookieJar&) = delete;

    void setFromHeader(const Url& url, StringView header, const CookieContext& context, i64 now);
    void buildCookieHeader(const Url& url, const CookieContext& context, i64 now, Vector<char, Pool::Network>& output);

    using ChangeHandler = void (*)(void* context);

    void setChangeHandler(ChangeHandler handler, void* context);
    bool save(const char* path, i64 now) const;
    bool load(const char* path, i64 now);
    void clear();
    void removeExpired(i64 now);

    usize count() const { return m_cookies.size(); }

    static constexpr usize kMaximumPerDomain = 60;
    static constexpr usize kMaximumTotal = 1000;
    static constexpr usize kMaximumNameValue = 4096;
    static constexpr usize kMaximumAttributeValue = 1024;
    static constexpr i64 kMaximumLifetime = 400ll * 24 * 3600;
    static constexpr i64 kUnsavedExtension = 24 * 3600;

private:
    struct Cookie {
        char* storage;
        u16 nameLength;
        u16 valueLength;
        u16 domainLength;
        u16 pathLength;
        u16 partitionLength;
        i64 expiry;
        i64 creation;
        i64 lastAccess;
        bool persistent;
        bool hostOnly;
        bool secure;
        bool httpOnly;
        SameSite sameSite;

        StringView name() const { return StringView(storage, nameLength); }
        StringView value() const { return StringView(storage + nameLength, valueLength); }
        StringView domain() const { return StringView(storage + nameLength + valueLength, domainLength); }
        StringView path() const { return StringView(storage + nameLength + valueLength + domainLength, pathLength); }
        StringView partition() const { return StringView(storage + nameLength + valueLength + domainLength + pathLength, partitionLength); }
        usize storageSize() const { return static_cast<usize>(nameLength) + valueLength + domainLength + pathLength + partitionLength; }
    };

    static bool allocateStrings(Cookie& cookie, StringView name, StringView value, StringView domain, StringView path, StringView partition);
    static void releaseStrings(Cookie& cookie);
    void removeAt(usize index);
    void enforceLimits(StringView registrable, i64 now);

    void reportChange();

    Vector<Cookie, Pool::Network> m_cookies;
    ChangeHandler m_changeHandler { nullptr };
    void* m_changeContext { nullptr };
};

bool domainMatches(StringView host, StringView domain);
bool pathMatches(StringView requestPath, StringView cookiePath);
bool isPotentiallyTrustworthy(const Url& url);
void upgradeInsecureUrl(Url& url);

}
