#include "net/fetch_metadata.h"

#include "net/cookie_jar.h"
#include "net/http_transaction.h"
#include "net/public_suffix.h"

namespace mh::net {

namespace {

constexpr usize kMaximumReferrerLength = 4096;

bool isHttpScheme(const Url& url)
{
    return url.scheme() == StringView("https") || url.scheme() == StringView("http");
}

void appendView(Vector<char, Pool::Network>& out, StringView text)
{
    if (!text.isEmpty())
        out.append(text.data(), text.length());
}

void appendOrigin(const Url& url, Vector<char, Pool::Network>& out)
{
    appendView(out, url.scheme());
    appendView(out, "://");
    appendView(out, url.host());
    out.push('/');
}

void appendStripped(const Url& url, Vector<char, Pool::Network>& out)
{
    appendView(out, url.scheme());
    appendView(out, "://");
    appendView(out, url.host());
    StringView rest = url.pathAndQuery();
    appendView(out, rest.isEmpty() ? StringView("/") : rest);
}

}

bool isSameOrigin(const Url& a, const Url& b)
{
    return a.scheme() == b.scheme() && a.hostname() == b.hostname() && a.effectivePort() == b.effectivePort();
}

bool isSameSite(const Url& a, const Url& b)
{
    if (a.scheme() != b.scheme())
        return false;
    StringView hostA = a.hostname();
    StringView hostB = b.hostname();
    StringView siteA = registrableDomain(hostA);
    StringView siteB = registrableDomain(hostB);
    if (siteA.isEmpty() || siteB.isEmpty())
        return hostA == hostB;
    return siteA == siteB;
}

FetchSite classifySite(const Url& initiator, const Url& target)
{
    if (isSameOrigin(initiator, target))
        return FetchSite::SameOrigin;
    return isSameSite(initiator, target) ? FetchSite::SameSite : FetchSite::CrossSite;
}

bool computeReferrer(const Url& referrer, const Url& target, ReferrerPolicy policy, Vector<char, Pool::Network>& out)
{
    out.clear();
    if (!referrer.isValid() || !isHttpScheme(referrer) || policy == ReferrerPolicy::NoReferrer)
        return false;
    bool sameOrigin = isSameOrigin(referrer, target);
    bool downgrade = isPotentiallyTrustworthy(referrer) && !isPotentiallyTrustworthy(target);
    bool full = false;
    switch (policy) {
    case ReferrerPolicy::NoReferrer:
        return false;
    case ReferrerPolicy::NoReferrerWhenDowngrade:
        if (downgrade)
            return false;
        full = true;
        break;
    case ReferrerPolicy::SameOrigin:
        if (!sameOrigin)
            return false;
        full = true;
        break;
    case ReferrerPolicy::Origin:
        break;
    case ReferrerPolicy::StrictOrigin:
        if (downgrade)
            return false;
        break;
    case ReferrerPolicy::OriginWhenCrossOrigin:
        full = sameOrigin;
        break;
    case ReferrerPolicy::StrictOriginWhenCrossOrigin:
        if (sameOrigin) {
            full = true;
            break;
        }
        if (downgrade)
            return false;
        break;
    case ReferrerPolicy::UnsafeUrl:
        full = true;
        break;
    }
    if (full) {
        appendStripped(referrer, out);
        if (out.size() <= kMaximumReferrerLength)
            return true;
        out.clear();
    }
    appendOrigin(referrer, out);
    return true;
}

bool hidesOrigin(const Url& origin, const Url& target, ReferrerPolicy policy)
{
    switch (policy) {
    case ReferrerPolicy::NoReferrer:
        return true;
    case ReferrerPolicy::NoReferrerWhenDowngrade:
    case ReferrerPolicy::StrictOrigin:
    case ReferrerPolicy::StrictOriginWhenCrossOrigin:
        return origin.scheme() == "https" && target.scheme() != "https";
    case ReferrerPolicy::SameOrigin:
        return !isSameOrigin(origin, target);
    case ReferrerPolicy::Origin:
    case ReferrerPolicy::OriginWhenCrossOrigin:
    case ReferrerPolicy::UnsafeUrl:
        return false;
    }
    return false;
}

ReferrerPolicy parseReferrerPolicy(StringView value, ReferrerPolicy fallback)
{
    ReferrerPolicy result = fallback;
    usize start = 0;
    while (start <= value.length()) {
        usize comma = value.find(',', start);
        usize end = comma == StringView::kNotFound ? value.length() : comma;
        StringView token = value.substring(start, end - start).trimmedAsciiWhitespace();
        if (token.equalsIgnoringAsciiCase("no-referrer"))
            result = ReferrerPolicy::NoReferrer;
        else if (token.equalsIgnoringAsciiCase("no-referrer-when-downgrade"))
            result = ReferrerPolicy::NoReferrerWhenDowngrade;
        else if (token.equalsIgnoringAsciiCase("same-origin"))
            result = ReferrerPolicy::SameOrigin;
        else if (token.equalsIgnoringAsciiCase("origin"))
            result = ReferrerPolicy::Origin;
        else if (token.equalsIgnoringAsciiCase("strict-origin"))
            result = ReferrerPolicy::StrictOrigin;
        else if (token.equalsIgnoringAsciiCase("origin-when-cross-origin"))
            result = ReferrerPolicy::OriginWhenCrossOrigin;
        else if (token.equalsIgnoringAsciiCase("strict-origin-when-cross-origin"))
            result = ReferrerPolicy::StrictOriginWhenCrossOrigin;
        else if (token.equalsIgnoringAsciiCase("unsafe-url"))
            result = ReferrerPolicy::UnsafeUrl;
        if (comma == StringView::kNotFound)
            break;
        start = comma + 1;
    }
    return result;
}

StringView destinationName(RequestDestination destination)
{
    switch (destination) {
    case RequestDestination::Empty:
        return "empty";
    case RequestDestination::Document:
        return "document";
    case RequestDestination::Iframe:
        return "iframe";
    case RequestDestination::Image:
        return "image";
    case RequestDestination::Script:
        return "script";
    case RequestDestination::Style:
        return "style";
    case RequestDestination::Font:
        return "font";
    case RequestDestination::Media:
        return "video";
    case RequestDestination::Track:
        return "track";
    case RequestDestination::Manifest:
        return "manifest";
    case RequestDestination::Worker:
        return "worker";
    }
    return "empty";
}

StringView modeName(RequestMode mode)
{
    switch (mode) {
    case RequestMode::NoCors:
        return "no-cors";
    case RequestMode::Cors:
        return "cors";
    case RequestMode::SameOrigin:
        return "same-origin";
    case RequestMode::Navigate:
        return "navigate";
    }
    return "no-cors";
}

StringView siteName(FetchSite site)
{
    switch (site) {
    case FetchSite::None:
        return "none";
    case FetchSite::SameOrigin:
        return "same-origin";
    case FetchSite::SameSite:
        return "same-site";
    case FetchSite::CrossSite:
        return "cross-site";
    }
    return "cross-site";
}

StringView acceptFor(RequestDestination destination)
{
    switch (destination) {
    case RequestDestination::Document:
    case RequestDestination::Iframe:
        return defaultAcceptHeader();
    case RequestDestination::Image:
        return "image/png,image/svg+xml,image/*;q=0.8,*/*;q=0.5";
    case RequestDestination::Style:
        return "text/css,*/*;q=0.1";
    case RequestDestination::Empty:
    case RequestDestination::Script:
    case RequestDestination::Font:
    case RequestDestination::Media:
    case RequestDestination::Manifest:
    case RequestDestination::Worker:
    case RequestDestination::Track:
        return "*/*";
    }
    return "*/*";
}

}
