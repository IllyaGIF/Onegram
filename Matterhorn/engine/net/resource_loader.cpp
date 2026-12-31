#include "net/resource_loader.h"

#include "base/memory.h"
#include "net/cache_policy.h"
#include "net/data_url.h"
#include "net/hsts.h"
#include "net/mime_type.h"
#include "net/public_suffix.h"
#include "platform/clock.h"
#include "platform/trace.h"

#include <stdio.h>

namespace mh::net {

namespace {

void appendView(Vector<char, Pool::Network>& out, StringView text)
{
    if (!text.isEmpty())
        out.append(text.data(), text.length());
}

bool isSecureScheme(const Url& url)
{
    return url.scheme() == StringView("https");
}

StringView onlyValue(const HeaderList& headers, StringView name, bool first)
{
    StringView result;
    usize count = 0;
    headers.forEachValue(name, [&](StringView value) {
        if (!count++)
            result = value;
    });
    const usize comma = result.find(',');
    if (!first && (count > 1 || comma != StringView::kNotFound))
        return StringView();
    if (comma != StringView::kNotFound)
        result = result.substring(0, comma);
    while (!result.isEmpty() && (result[0] == ' ' || result[0] == '\t'))
        result = result.substring(1);
    while (!result.isEmpty() && (result[result.length() - 1] == ' ' || result[result.length() - 1] == '\t'))
        result = result.substring(0, result.length() - 1);
    return result;
}

bool isSameSiteHost(const Url& a, const Url& b)
{
    if (a.hostname() == b.hostname())
        return true;
    const StringView site = registrableDomain(a.hostname());
    return !site.isEmpty() && site == registrableDomain(b.hostname());
}

bool keepsStoredValueOn304(StringView name)
{
    return name.equalsIgnoringAsciiCase("content-length") || name.equalsIgnoringAsciiCase("content-encoding") || name.equalsIgnoringAsciiCase("content-range") || name.equalsIgnoringAsciiCase("transfer-encoding");
}

template <typename Visitor> void forEachListToken(const HeaderList& headers, StringView name, Visitor&& visitor)
{
    headers.forEachValue(name, [&](StringView value) {
        usize start = 0;
        while (start <= value.length()) {
            usize comma = value.find(',', start);
            usize end = comma == StringView::kNotFound ? value.length() : comma;
            StringView token = value.substring(start, end - start).trimmedAsciiWhitespace();
            if (!token.isEmpty())
                visitor(token);
            if (comma == StringView::kNotFound)
                break;
            start = comma + 1;
        }
    });
}

}

ResourceLoader::ResourceLoader(NetworkContext& context, ResourceClient& client)
    : m_context(context)
    , m_client(&client)
    , m_transaction(context, *this)
{
}

ResourceLoader::~ResourceLoader()
{
    platform::trace::endRequest(m_traceRequest, "destroyed");
    cancelTimers();
    closeCacheReader();
    discardCacheWriter();
    releaseCacheBuffer();
}

void ResourceLoader::setUserAgent(StringView userAgent)
{
    m_userAgent.clear();
    m_userAgent.append(userAgent.data(), userAgent.length());
}

struct DetachedLoads::Entry final : ResourceClient {
    Entry(DetachedLoads& owner, NetworkContext& context, ResourceLoader* loader, bool refreshes)
        : owner(owner)
        , context(context)
        , loader(loader)
        , refreshes(refreshes)
    {
    }

    void onResourceRedirect(const Url&, u16) override { }
    void onResourceResponse(const Url&, u16, const HeaderList&) override { }
    void onResourceData(const u8*, usize) override { }
    void onResourceFinished(NetError) override { timer = context.loop.schedule(0, &retire, this); }

    static void retire(void* opaque)
    {
        auto* entry = static_cast<Entry*>(opaque);
        for (Entry** link = &entry->owner.m_first; *link; link = &(*link)->next) {
            if (*link == entry) {
                *link = entry->next;
                break;
            }
        }
        destroy(entry);
    }

    static void destroy(Entry* entry)
    {
        entry->context.loop.cancel(entry->timer);
        destroyAt(entry->loader);
        memory::deallocate(Pool::Network, entry->loader, sizeof(ResourceLoader));
        destroyAt(entry);
        memory::deallocate(Pool::Network, entry, sizeof(Entry));
    }

    DetachedLoads& owner;
    NetworkContext& context;
    ResourceLoader* loader;
    TimerId timer;
    Entry* next { nullptr };
    bool refreshes;
};

DetachedLoads::~DetachedLoads()
{
    while (Entry* entry = m_first) {
        m_first = entry->next;
        Entry::destroy(entry);
    }
}

void DetachedLoads::refresh(NetworkContext& context, const Url& url, const LoadOptions& options)
{
    u32 count = 0;
    for (Entry* entry = m_first; entry; entry = entry->next) {
        if (entry->refreshes && (++count >= kMaximumRefreshes || entry->loader->url().href() == url.href()))
            return;
    }
    auto* entry = constructAt<Entry>(memory::allocate(Pool::Network, sizeof(Entry)), *this, context, nullptr, true);
    entry->loader = constructAt<ResourceLoader>(memory::allocate(Pool::Network, sizeof(ResourceLoader)), context, *entry);
    if (!entry->loader->start(url, options)) {
        Entry::destroy(entry);
        return;
    }
    entry->next = m_first;
    m_first = entry;
}

void DetachedLoads::adopt(NetworkContext& context, ResourceLoader* loader)
{
    auto* entry = constructAt<Entry>(memory::allocate(Pool::Network, sizeof(Entry)), *this, context, loader, false);
    entry->next = m_first;
    m_first = entry;
    loader->setClient(*entry);
    loader->detachFromGroup();
    loader->setReadPaused(false);
}

void prepareConnection(NetworkContext& context, const Url& url, const Url& initiator, const Url& site, bool upgradeInsecure, ConnectionHint hint)
{
    Url target = url.clone();
    Url upgraded;
    if (context.hsts && context.hsts->upgrade(target, platform::wallClockSeconds(), upgraded))
        target = move(upgraded);
    if (upgradeInsecure)
        upgradeInsecureUrl(target);
    const bool secureContext = initiator.scheme() == "https" || site.scheme() == "https";
    if (secureContext && target.scheme() == "http" && !isPotentiallyTrustworthy(target))
        return;
    if (context.filter && !context.filter->allowsRequest(target, site, RequestDestination::Empty))
        return;
    if (context.transport)
        context.transport->prepareConnection(target, hint);
}

void ResourceLoader::cancelTimers()
{
    m_context.loop.cancel(m_redirectTimer);
    m_context.loop.cancel(m_dataTimer);
    m_context.loop.cancel(m_retryTimer);
    m_context.loop.cancel(m_cacheTimer);
    m_context.loop.cancel(m_decodeTimer);
    m_heldTasks.clear();
    m_decodeTimer = TimerId();
    m_redirectTimer = TimerId();
    m_dataTimer = TimerId();
    m_retryTimer = TimerId();
    m_cacheTimer = TimerId();
}

static u8 urgencyFor(RequestDestination destination)
{
    switch (destination) {
    case RequestDestination::Document:
    case RequestDestination::Style:
        return 0;
    case RequestDestination::Script:
        return 1;
    case RequestDestination::Font:
        return 2;
    case RequestDestination::Image:
        return 5;
    default:
        return kDefaultUrgency;
    }
}

bool ResourceLoader::start(const Url& url, const LoadOptions& options)
{
    MH_CHECK(!m_active);
    m_url = url.clone();
    m_timing = ResourceTiming {};
    m_timing.start = platform::monotonicMicroseconds();
    m_timing.fetchStart = m_timing.start;
    m_timingUrl = url.clone();
    m_timingAllowed = true;
    m_traceRequest = platform::trace::beginRequest(options.traceNavigation, url.hostname(), url.pathname(), options.topLevelNavigation ? "document" : destinationName(options.destination).data());
    m_method = options.method;
    m_methodName.clear();
    appendView(m_methodName, options.methodName);
    m_forcesPreflight = options.forcesPreflight;
    m_streamedBody = options.streamedBody;
    m_authenticated = false;
    m_cacheMode = options.cacheMode;
    if (options.headers && m_cacheMode == CacheMode::Default) {
        static constexpr StringView conditions[] = { "if-none-match", "if-modified-since", "if-unmodified-since", "if-match", "if-range" };
        for (StringView condition : conditions) {
            if (options.headers->contains(condition))
                m_cacheMode = CacheMode::NoStore;
        }
    }
    m_topLevelNavigation = options.topLevelNavigation;
    m_userActivated = options.userActivated;
    m_destination = options.destination;
    m_mode = options.mode;
    m_credentials = options.credentials;
    m_redirectMode = options.redirect;
    m_responseType = ResponseType::Basic;
    m_statusText.clear();
    m_corsTainted = false;
    m_opaqueOrigin = false;
    m_preflighting = false;
    m_preflightApproved = false;
    m_suppressBody = false;
    m_readPaused = false;
    m_delivery = options.delivery;
    m_streamingResponse = options.streamingResponse;
    m_crossSiteCookies = options.crossSiteCookies;
    m_upgradeInsecure = options.upgradeInsecure;
    m_finishPending = false;
    m_reconnects = options.reconnects;
    m_prefetch = options.prefetch;
    joinGroup(options.group);
    setUserAgent(options.userAgent.isEmpty() ? groupUserAgent() : options.userAgent);
    if (m_topLevelNavigation) {
        m_mode = RequestMode::Navigate;
        if (m_destination == RequestDestination::Empty)
            m_destination = RequestDestination::Document;
    }
    m_referrerPolicy = options.referrerPolicy;
    m_siteForCookies = options.siteForCookies ? options.siteForCookies->clone() : Url();
    m_initiator = options.initiator ? options.initiator->clone() : Url();
    m_referrer = options.referrer ? options.referrer->clone() : Url();
    m_site = m_initiator.isValid() ? classifySite(m_initiator, m_url) : FetchSite::None;
    m_lastEventId.clear();
    if (!options.lastEventId.isEmpty())
        m_lastEventId.append(options.lastEventId.data(), options.lastEventId.length());
    m_extraHeaders.clear();
    if (options.headers) {
        for (usize index = 0; index < options.headers->size(); ++index)
            m_extraHeaders.add(options.headers->name(index), options.headers->value(index));
    }
    m_body.clear();
    m_hasBody = options.body != nullptr || methodExpectsBody(options.method);
    if (options.body && options.bodyLength)
        m_body.append(options.body, options.bodyLength);
    m_redirects = 0;
    m_bodyError = NetError::None;
    m_brotliDisabled = false;
    m_retryingWithoutBrotli = false;
    m_authenticating = false;
    m_restartWithoutCache = false;
    m_bypassCache = false;
    m_responsePending = false;
    m_fromCache = false;
    if (m_url.scheme() == "blob") {
        auto blob = options.blobEntry && options.blobEntry->key() == m_url.withoutFragment() ? options.blobEntry : m_context.blobUrls.find(m_url);
        if (!blob) {
            m_bodyError = NetError::InvalidUrl;
        } else if ((m_mode != RequestMode::Navigate && !isSameOrigin(m_initiator, blob->origin()))
            || m_method != HttpMethod::Get) {
            m_bodyError = NetError::AccessDenied;
        }
        m_active = true;
        if (m_bodyError != NetError::None) {
            m_retryTimer = scheduleIO(&reportPolicyFailure);
            return true;
        }
        m_blobOffset = 0;
        m_blobEnd = blob->size();
        m_status = 200;
        if (m_extraHeaders.contains("range")) {
            ByteRange range;
            if (!m_blobEnd || !parseSingleByteRange(m_extraHeaders.get("range"), true, range)
                || (range.hasFirst && range.first >= m_blobEnd) || (!range.hasFirst && !range.last)) {
                m_bodyError = NetError::ProtocolError;
                m_retryTimer = scheduleIO(&reportPolicyFailure);
                return true;
            }
            m_status = 206;
            if (range.hasFirst) {
                m_blobOffset = static_cast<usize>(range.first);
                if (range.hasLast && range.last < m_blobEnd)
                    m_blobEnd = static_cast<usize>(range.last) + 1;
            } else if (range.last < m_blobEnd) {
                m_blobOffset = m_blobEnd - static_cast<usize>(range.last);
            }
        }
        m_blob = move(blob);
        m_dataTimer = scheduleIO(&deliverBlobHeaders);
        return true;
    }
    if (m_url.scheme() == StringView("data")) {
        m_active = true;
        m_dataTimer = scheduleIO(&deliverDataUrl);
        return true;
    }
    m_active = startHop();
    if (!m_active) {
        platform::trace::endRequest(m_traceRequest, "start_failed");
        m_traceRequest = 0;
    }
    return m_active;
}

void ResourceLoader::deliverDataUrl(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    self->m_dataTimer = TimerId();
    if (self->holdTask(self->m_dataTimer, &deliverDataUrl))
        return;
    DataUrlResult result;
    if (!processDataUrl(self->m_url, result)) {
        self->complete(NetError::InvalidUrl);
        return;
    }
    self->m_headers.clear();
    self->m_headers.add("Content-Type", StringView(result.mimeType.data(), result.mimeType.size()));
    self->m_status = 200;
    self->m_statusText.append("OK", 2);
    platform::trace::requestStage(self->m_traceRequest, "body.data_url");
    platform::trace::requestProgress(self->m_traceRequest, result.body.size());
    self->m_client->onResourceResponse(self->m_url, 200, self->m_headers);
    if (self->m_active && self->m_method != HttpMethod::Head && !result.body.isEmpty())
        self->m_client->onResourceData(result.body.data(), result.body.size());
    self->complete(NetError::None);
}

void ResourceLoader::deliverBlobHeaders(void* opaque)
{
    auto& loader = *static_cast<ResourceLoader*>(opaque);
    loader.m_dataTimer = TimerId();
    if (loader.holdTask(loader.m_dataTimer, &deliverBlobHeaders))
        return;
    loader.m_headers.clear();
    loader.m_headers.add("Content-Type", loader.m_blob->type());
    char length[24];
    int count = snprintf(length, sizeof(length), "%lu", static_cast<unsigned long>(loader.m_blobEnd - loader.m_blobOffset));
    if (count > 0)
        loader.m_headers.add("Content-Length", StringView(length, static_cast<usize>(count)));
    if (loader.m_status == 206) {
        loader.m_statusText.append("Partial Content", 15);
        char range[96];
        count = snprintf(range, sizeof(range), "bytes %lu-%lu/%lu", static_cast<unsigned long>(loader.m_blobOffset),
            static_cast<unsigned long>(loader.m_blobEnd - 1), static_cast<unsigned long>(loader.m_blob->size()));
        if (count > 0)
            loader.m_headers.add("Content-Range", StringView(range, static_cast<usize>(count)));
    } else {
        loader.m_statusText.append("OK", 2);
    }
    platform::trace::requestStage(loader.m_traceRequest, "body.blob_url");
    loader.m_client->onResourceResponse(loader.m_url, loader.m_status, loader.m_headers);
    if (loader.m_active && loader.m_blob && !loader.m_readPaused)
        loader.resumeSource();
}

void ResourceLoader::deliverBlobBody(void* opaque)
{
    auto& loader = *static_cast<ResourceLoader*>(opaque);
    loader.m_dataTimer = TimerId();
    if (loader.holdTask(loader.m_dataTimer, &deliverBlobBody))
        return;
    if (!loader.m_active || loader.m_readPaused)
        return;
    Ref<BlobUrlEntry> blob = loader.m_blob;
    usize remaining = loader.m_blobEnd - loader.m_blobOffset;
    if (remaining) {
        usize length = remaining < kCacheReadChunk ? remaining : kCacheReadChunk;
        const u8* data = blob->data() + loader.m_blobOffset;
        loader.m_blobOffset += length;
        platform::trace::requestProgress(loader.m_traceRequest, length);
        loader.m_client->onResourceData(data, length);
    }
    if (!loader.m_active || loader.m_blob.get() != blob.get())
        return;
    if (loader.m_blobOffset == loader.m_blobEnd)
        loader.complete(NetError::None);
    else if (!loader.m_readPaused)
        loader.resumeSource();
}

CookieContext ResourceLoader::cookieContext() const
{
    CookieContext context = cookieContextFor(m_url, m_siteForCookies, m_crossSiteCookies);
    context.topLevelNavigation = m_topLevelNavigation;
    context.safeMethod = isSafeMethod(m_method);
    return context;
}

bool ResourceLoader::cacheUsable() const
{
    if (!m_context.cache || !m_context.cache->isOpen() || m_cacheMode == CacheMode::NoStore)
        return false;
    return m_url.scheme() == StringView("https") || m_url.scheme() == StringView("http");
}

void ResourceLoader::buildCacheKey()
{
    const Url& site = m_siteForCookies.isValid() && !m_topLevelNavigation ? m_siteForCookies : m_url;
    StringView host = site.hostname();
    StringView registrable = registrableDomain(host);
    m_cacheKey.clear();
    appendView(m_cacheKey, "s=");
    appendView(m_cacheKey, site.scheme());
    appendView(m_cacheKey, "://");
    appendView(m_cacheKey, registrable.isEmpty() ? host : registrable);
    m_cacheKey.push(' ');
    appendView(m_cacheKey, m_url.withoutFragment());
}

StringView ResourceLoader::requestHeaderValue(StringView name) const
{
    if (name.equalsIgnoringAsciiCase("user-agent"))
        return m_userAgent.isEmpty() ? m_context.userAgent : StringView(m_userAgent.data(), m_userAgent.size());
    if (name.equalsIgnoringAsciiCase("accept") && !m_requestHeaders.contains(name))
        return acceptFor(m_destination);
    if (name.equalsIgnoringAsciiCase("accept-language") && !m_requestHeaders.contains(name))
        return m_context.acceptLanguage;
    if (name.equalsIgnoringAsciiCase("accept-encoding"))
        return m_requestHeaders.contains("range") ? StringView("identity") : acceptEncodingHeader(isSecureScheme(m_url), !m_brotliDisabled);
    if (name.equalsIgnoringAsciiCase("if-none-match") || name.equalsIgnoringAsciiCase("if-modified-since"))
        return StringView();
    return m_requestHeaders.get(name).trimmedAsciiWhitespace();
}

void ResourceLoader::collectVary(HeaderList& vary) const
{
    vary.clear();
    forEachListToken(m_headers, "vary", [&](StringView token) {
        char lowered[128];
        if (token.length() > sizeof(lowered))
            return;
        for (usize index = 0; index < token.length(); ++index) {
            char c = token[index];
            lowered[index] = c >= 'A' && c <= 'Z' ? static_cast<char>(c + 32) : c;
        }
        StringView name(lowered, token.length());
        if (!vary.contains(name))
            vary.add(name, requestHeaderValue(name));
    });
}

bool ResourceLoader::varyMatches(const CacheMetadata& metadata) const
{
    for (usize index = 0; index < metadata.vary.size(); ++index) {
        if (requestHeaderValue(metadata.vary.name(index)) != metadata.vary.value(index))
            return false;
    }
    return true;
}

bool ResourceLoader::isFresh(const CacheMetadata& metadata) const
{
    CacheControl control = parseCacheControl(metadata.headers);
    if (control.noCache)
        return false;
    i64 lifetime = freshnessLifetime(metadata.status, metadata.headers, control);
    i64 age = currentAge(metadata.headers, metadata.requestTime, metadata.responseTime, platform::wallClockSeconds());
    return lifetime > age;
}

bool ResourceLoader::isServedStale(const CacheMetadata& metadata) const
{
    const CacheControl control = parseCacheControl(metadata.headers);
    if (m_method != HttpMethod::Get || m_mode == RequestMode::Navigate || !control.staleWhileRevalidate || control.noCache || control.mustRevalidate)
        return false;
    const i64 lifetime = freshnessLifetime(metadata.status, metadata.headers, control);
    const i64 age = currentAge(metadata.headers, metadata.requestTime, metadata.responseTime, platform::wallClockSeconds());
    return lifetime + control.staleWhileRevalidate > age;
}

void ResourceLoader::refreshInBackground()
{
    LoadOptions options;
    options.cacheMode = CacheMode::NoCache;
    options.destination = m_destination;
    options.mode = m_mode;
    options.credentials = m_credentials;
    options.redirect = m_redirectMode;
    options.referrerPolicy = m_referrerPolicy;
    options.crossSiteCookies = m_crossSiteCookies;
    options.upgradeInsecure = m_upgradeInsecure;
    options.siteForCookies = m_siteForCookies.isValid() ? &m_siteForCookies : nullptr;
    options.initiator = m_initiator.isValid() ? &m_initiator : nullptr;
    options.referrer = m_referrer.isValid() ? &m_referrer : nullptr;
    options.headers = &m_extraHeaders;
    options.userAgent = StringView(m_userAgent.data(), m_userAgent.size());
    m_context.detached.refresh(m_context, m_url, options);
}

bool ResourceLoader::responseBlocked() const
{
    if (m_mode == RequestMode::NoCors && m_initiator.isValid() && !isSameOrigin(m_initiator, m_url)) {
        const StringView policy = onlyValue(m_headers, "cross-origin-resource-policy", false);
        if (policy == "same-origin")
            return true;
        if (policy == "same-site" && (!isSameSiteHost(m_initiator, m_url) || (isSecureScheme(m_url) && !isSecureScheme(m_initiator))))
            return true;
    }
    if (isRedirectStatus() || (m_destination != RequestDestination::Script && m_destination != RequestDestination::Style && m_destination != RequestDestination::Worker))
        return false;
    if (!onlyValue(m_headers, "x-content-type-options", true).equalsIgnoringAsciiCase("nosniff"))
        return false;
    MimeType type;
    if (!MimeType::extract(m_headers, type))
        return true;
    return m_destination == RequestDestination::Style ? type.essence() != StringView("text/css") : !isJavaScriptMimeType(type.essence());
}

void ResourceLoader::addContextHeaders(HeaderList& headers)
{
    if (m_referrer.isValid()) {
        Url sent;
        if (computeReferrer(m_referrer, m_url, m_referrerPolicy, m_referrerValue)) {
            const StringView value(m_referrerValue.data(), m_referrerValue.size());
            headers.add("Referer", value);
            Url::parse(value, nullptr, sent);
        }
        m_referrer = move(sent);
    }
    if (m_mode == RequestMode::Navigate)
        headers.add("Upgrade-Insecure-Requests", "1");
    if (isPotentiallyTrustworthy(m_url)) {
        headers.add("Sec-Fetch-Site", siteName(m_site));
        headers.add("Sec-Fetch-Mode", modeName(m_mode));
        if (m_mode == RequestMode::Navigate && m_userActivated)
            headers.add("Sec-Fetch-User", "?1");
        headers.add("Sec-Fetch-Dest", destinationName(m_destination));
        if (m_prefetch)
            headers.add("Sec-Purpose", "prefetch");
    }
}

void ResourceLoader::buildRequestHeaders()
{
    m_requestHeaders.clear();
    for (usize index = 0; index < m_extraHeaders.size(); ++index)
        m_requestHeaders.add(m_extraHeaders.name(index), m_extraHeaders.value(index));
    if (!m_lastEventId.isEmpty())
        m_requestHeaders.add("Last-Event-ID", StringView(m_lastEventId.data(), m_lastEventId.size()));
    addContextHeaders(m_requestHeaders);
    if (m_cacheMode == CacheMode::NoCache && !m_extraHeaders.contains("cache-control")) {
        m_requestHeaders.add("Cache-Control", "max-age=0");
    } else if (m_cacheMode == CacheMode::NoStore || m_cacheMode == CacheMode::Reload) {
        if (!m_extraHeaders.contains("pragma"))
            m_requestHeaders.add("Pragma", "no-cache");
        if (!m_extraHeaders.contains("cache-control"))
            m_requestHeaders.add("Cache-Control", "no-cache");
    }
    addAuthorization();
    if (m_context.cookies && usesCredentials()) {
        m_context.cookies->buildCookieHeader(m_url, cookieContext(), platform::wallClockSeconds(), m_cookieHeader);
        if (!m_cookieHeader.isEmpty())
            m_requestHeaders.add("Cookie", StringView(m_cookieHeader.data(), m_cookieHeader.size()));
    }
    if (m_initiator.isValid() && (m_corsTainted || (m_method != HttpMethod::Get && m_method != HttpMethod::Head))) {
        m_origin.clear();
        if (m_opaqueOrigin || (m_mode != RequestMode::Cors && hidesOrigin(m_initiator, m_url, m_referrerPolicy)))
            m_origin.append("null", 4);
        else
            serializeOrigin(m_initiator, m_origin);
        m_requestHeaders.add("Origin", StringView(m_origin.data(), m_origin.size()));
    }
}

bool ResourceLoader::usesCredentials() const
{
    return m_credentials == CredentialsMode::Include || (m_credentials == CredentialsMode::SameOrigin && !m_corsTainted && m_initiator.isValid() && isSameOrigin(m_initiator, m_url));
}

bool ResourceLoader::needsPreflight() const
{
    if (!m_corsTainted || m_mode != RequestMode::Cors || m_preflightApproved)
        return false;
    if (m_forcesPreflight || !isCorsSafelistedMethod(m_method))
        return true;
    usize safeBytes = 0;
    for (usize index = 0; index < m_extraHeaders.size(); ++index) {
        StringView value = m_extraHeaders.value(index);
        if (!isCorsSafelistedHeader(m_extraHeaders.name(index), value))
            return true;
        safeBytes += value.length();
        if (safeBytes > 1024)
            return true;
    }
    return false;
}

void ResourceLoader::buildPreflightKey(Vector<char, Pool::Network>& key) const
{
    key.append(m_origin.data(), m_origin.size());
    key.push(m_credentials == CredentialsMode::Include ? '+' : ' ');
    const StringView address = m_url.withoutFragment();
    key.append(address.data(), address.length());
}

void ResourceLoader::addAuthorization()
{
    if (!usesCredentials() || m_extraHeaders.contains("authorization"))
        return;
    const StringView known = m_context.authentication.find(m_url);
    if (!known.isEmpty())
        m_requestHeaders.add("Authorization", known);
}

bool ResourceLoader::answerAuthentication()
{
    if (m_status != 401 || m_fromCache || m_authenticated || m_corsTainted || !usesCredentials() || m_extraHeaders.contains("authorization")
        || (m_url.username().isEmpty() && m_url.password().isEmpty()))
        return false;
    bool basic = false;
    m_headers.forEachValue("www-authenticate", [&](StringView value) { basic = basic || requestsBasicAuthentication(value); });
    if (!basic)
        return false;
    Vector<char, Pool::Network> authorization;
    appendBasicAuthorization(m_url, authorization);
    const StringView value(authorization.data(), authorization.size());
    if (m_context.authentication.find(m_url) == value)
        return false;
    m_context.authentication.store(m_url, value);
    m_authenticated = true;
    return true;
}

void ResourceLoader::buildPreflightHeaders()
{
    m_preflightHeaders.clear();
    m_preflightHeaders.add("Origin", StringView(m_origin.data(), m_origin.size()));
    m_preflightHeaders.add("Access-Control-Request-Method", methodText());
    addContextHeaders(m_preflightHeaders);
    HeaderList names;
    usize safeBytes = 0;
    for (usize index = 0; index < m_extraHeaders.size(); ++index) {
        if (isCorsSafelistedHeader(m_extraHeaders.name(index), m_extraHeaders.value(index)))
            safeBytes += m_extraHeaders.value(index).length();
    }
    for (usize index = 0; index < m_extraHeaders.size(); ++index) {
        StringView name = m_extraHeaders.name(index);
        if (safeBytes <= 1024 && isCorsSafelistedHeader(name, m_extraHeaders.value(index)))
            continue;
        Vector<char, Pool::Network> lowered;
        for (char c : name)
            lowered.push(asciiToLower(c));
        StringView key(lowered.data(), lowered.size());
        if (!names.contains(key))
            names.add(key, StringView());
    }
    Vector<StringView, Pool::Network> sorted;
    for (usize index = 0; index < names.size(); ++index) {
        StringView name = names.name(index);
        usize position = 0;
        while (position < sorted.size()) {
            StringView other = sorted[position];
            usize length = name.length() < other.length() ? name.length() : other.length();
            int order = length ? memcmp(name.data(), other.data(), length) : 0;
            if (order < 0 || (order == 0 && name.length() < other.length()))
                break;
            ++position;
        }
        sorted.insert(position, name);
    }
    Vector<char, Pool::Network> list;
    for (StringView name : sorted) {
        if (!list.isEmpty())
            list.push(',');
        list.append(name.data(), name.length());
    }
    if (!list.isEmpty())
        m_preflightHeaders.add("Access-Control-Request-Headers", StringView(list.data(), list.size()));
}

bool ResourceLoader::preflightAllowed() const
{
    if (m_status < 200 || m_status >= 300 || !corsResponseAllowed(m_headers, StringView(m_origin.data(), m_origin.size()), m_credentials == CredentialsMode::Include))
        return false;
    bool valid = true;
    static constexpr StringView lists[] = { "access-control-allow-methods", "access-control-allow-headers" };
    for (StringView name : lists)
        m_headers.forEachValue(name, [&](StringView value) { valid = valid && isTokenList(value); });
    if (!valid)
        return false;
    bool methods = isCorsSafelistedMethod(m_method);
    m_headers.forEachValue("access-control-allow-methods", [&](StringView value) {
        methods = methods || headerTokenContains(value, methodText(), false) || (m_credentials != CredentialsMode::Include && headerTokenContains(value, "*"));
    });
    if (!methods)
        return false;
    bool allowed = true;
    StringView requested = m_preflightHeaders.get("access-control-request-headers");
    usize begin = 0;
    while (begin < requested.length()) {
        usize comma = requested.find(',', begin);
        usize end = comma == StringView::kNotFound ? requested.length() : comma;
        StringView name = requested.substring(begin, end - begin);
        bool found = false;
        m_headers.forEachValue("access-control-allow-headers", [&](StringView value) {
            found = found || headerTokenContains(value, name) || (name != StringView("authorization") && m_credentials != CredentialsMode::Include && headerTokenContains(value, "*"));
        });
        allowed = allowed && found;
        begin = end + 1;
    }
    return allowed;
}

void ResourceLoader::rewriteForRedirect()
{
    if (m_crossOriginRedirect) {
        HeaderList authorized;
        for (usize index = 0; index < m_extraHeaders.size(); ++index) {
            StringView name = m_extraHeaders.name(index);
            if (name.equalsIgnoringAsciiCase("authorization") || name.equalsIgnoringAsciiCase("proxy-authorization") || name.equalsIgnoringAsciiCase("cookie"))
                continue;
            authorized.add(name, m_extraHeaders.value(index));
        }
        m_extraHeaders = move(authorized);
    }
    bool toGet = ((m_status == 301 || m_status == 302) && m_method == HttpMethod::Post) || (m_status == 303 && m_method != HttpMethod::Get && m_method != HttpMethod::Head);
    if (toGet) {
        m_method = HttpMethod::Get;
        m_body.clear();
        m_hasBody = false;
        HeaderList kept;
        for (usize index = 0; index < m_extraHeaders.size(); ++index) {
            StringView name = m_extraHeaders.name(index);
            if (name.equalsIgnoringAsciiCase("content-type") || name.equalsIgnoringAsciiCase("content-encoding") || name.equalsIgnoringAsciiCase("content-language") || name.equalsIgnoringAsciiCase("content-location"))
                continue;
            kept.add(name, m_extraHeaders.value(index));
        }
        m_extraHeaders = move(kept);
    }
    if (m_headers.contains("referrer-policy"))
        m_referrerPolicy = parseReferrerPolicy(m_headers.get("referrer-policy"), m_referrerPolicy);
    if (m_initiator.isValid() && m_site != FetchSite::CrossSite) {
        FetchSite hop = classifySite(m_initiator, m_url);
        if (hop == FetchSite::CrossSite || (hop == FetchSite::SameSite && m_site == FetchSite::SameOrigin))
            m_site = hop;
    }
}

bool ResourceLoader::startHop()
{
    if (m_context.hsts) {
        Url upgraded;
        if (m_context.hsts->upgrade(m_url, platform::wallClockSeconds(), upgraded))
            m_url = move(upgraded);
    }
    if (m_upgradeInsecure)
        upgradeInsecureUrl(m_url);
    const bool secureContext = m_initiator.scheme() == "https" || m_siteForCookies.scheme() == "https";
    if (secureContext && m_mode != RequestMode::Navigate && m_url.scheme() == "http" && !isPotentiallyTrustworthy(m_url)) {
        if ((m_destination == RequestDestination::Image || m_destination == RequestDestination::Media) && m_url.hostKind() == HostKind::Domain) {
            m_url.set(UrlPart::Protocol, "https");
        } else {
            m_bodyError = NetError::AccessDenied;
            m_retryTimer = scheduleIO(&reportPolicyFailure);
            return true;
        }
    }
    if (m_context.filter && !m_context.filter->allowsRequest(m_url, m_siteForCookies, m_destination)) {
        m_bodyError = NetError::AccessDenied;
        m_retryTimer = scheduleIO(&reportPolicyFailure);
        return true;
    }
    bool crossOrigin = m_initiator.isValid() && !isSameOrigin(m_initiator, m_url);
    if (crossOrigin && (m_mode == RequestMode::SameOrigin || (m_mode == RequestMode::NoCors && m_redirectMode != RedirectMode::Follow))) {
        m_bodyError = NetError::AccessDenied;
        m_retryTimer = scheduleIO(&reportPolicyFailure);
        return true;
    }
    if (m_mode == RequestMode::Cors && crossOrigin)
        m_corsTainted = true;
    if (crossOrigin && m_mode == RequestMode::NoCors)
        m_responseType = ResponseType::Opaque;
    else if (m_corsTainted)
        m_responseType = ResponseType::Cors;
    closeCacheReader();
    discardCacheWriter();
    m_fromCache = false;
    m_revalidating = false;
    m_revalidated = false;
    m_serveAfterRevalidation = false;
    m_restartWithoutCache = false;
    m_deliveredBody = false;
    buildRequestHeaders();
    bool bypass = m_bypassCache;
    m_bypassCache = false;
    bool cacheable = m_method == HttpMethod::Get || m_method == HttpMethod::Head;
    if (cacheUsable()) {
        buildCacheKey();
        if (cacheable && !bypass && lookupCache())
            return true;
    } else if (m_cacheMode == CacheMode::OnlyIfCached) {
        m_cacheTimer = scheduleIO(&reportCacheMiss);
        return true;
    }
    return startNetwork();
}

void ResourceLoader::groupHeld()
{
    m_transaction.setHeld(true);
}

void ResourceLoader::groupReleased()
{
    m_transaction.setHeld(false);
    Vector<HeldTask, Pool::Network> tasks = move(m_heldTasks);
    m_heldTasks.clear();
    for (const HeldTask& held : tasks)
        *held.timer = scheduleIO(held.task);
}

void ResourceLoader::dropConnection()
{
    if (!m_reconnects || !m_transaction.isActive())
        return;
    cancelTimers();
    m_transaction.drop();
    m_heldTasks.push({ &m_retryTimer, &reportDropped });
}

void ResourceLoader::reportDropped(void* opaque)
{
    auto* self = static_cast<ResourceLoader*>(opaque);
    self->m_retryTimer = TimerId();
    if (!self->holdTask(self->m_retryTimer, &reportDropped))
        self->onTransactionComplete(NetError::ConnectionClosed);
}

bool ResourceLoader::holdTask(TimerId& timer, Task task)
{
    if (!isHeld())
        return false;
    for (HeldTask& held : m_heldTasks) {
        if (held.timer == &timer) {
            held.task = task;
            return true;
        }
    }
    m_heldTasks.push({ &timer, task });
    return true;
}

void ResourceLoader::detachFromGroup()
{
    leaveGroup();
    groupReleased();
}

TimerId ResourceLoader::scheduleIO(Task task)
{
    return m_context.loop.scheduleIO(task, this, m_delivery);
}

bool ResourceLoader::lookupCache()
{
    if (m_cacheMode == CacheMode::Reload)
        return false;
    CacheReader* reader = m_context.cache->openEntry(StringView(m_cacheKey.data(), m_cacheKey.size()));
    if (reader && !varyMatches(reader->metadata())) {
        m_context.cache->closeEntry(reader);
        reader = nullptr;
    }
    if (!reader) {
        if (m_cacheMode != CacheMode::OnlyIfCached)
            return false;
        m_cacheTimer = scheduleIO(&reportCacheMiss);
        return true;
    }
    m_cacheReader = reader;
    const CacheMetadata& metadata = reader->metadata();
    bool serve = m_cacheMode == CacheMode::ForceCache || m_cacheMode == CacheMode::OnlyIfCached || (m_cacheMode == CacheMode::Default && isFresh(metadata));
    if (!serve && m_cacheMode == CacheMode::Default && isServedStale(metadata)) {
        refreshInBackground();
        serve = true;
    }
    if (serve) {
        beginCacheDelivery();
        return true;
    }
    if (!hasValidators(metadata.headers)) {
        closeCacheReader();
        return false;
    }
    if (metadata.headers.contains("etag"))
        m_requestHeaders.add("If-None-Match", metadata.headers.get("etag"));
    if (metadata.headers.contains("last-modified"))
        m_requestHeaders.add("If-Modified-Since", metadata.headers.get("last-modified"));
    m_revalidating = true;
    return false;
}

void ResourceLoader::reportCacheMiss(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    self->m_cacheTimer = TimerId();
    if (self->holdTask(self->m_cacheTimer, &reportCacheMiss))
        return;
    self->complete(NetError::CacheMiss);
}

bool ResourceLoader::startNetwork()
{
    m_requestTime = platform::wallClockSeconds();
    HttpRequestOptions options;
    options.traceRequest = m_traceRequest;
    options.delivery = m_delivery;
    options.methodName = methodText();
    options.headers = &m_requestHeaders;
    options.accept = acceptFor(m_destination);
    options.userAgent = StringView(m_userAgent.data(), m_userAgent.size());
    options.allowBrotli = !m_brotliDisabled;
    options.urgency = urgencyFor(m_destination);
    options.hasBody = m_hasBody;
    options.body = m_body.isEmpty() ? nullptr : m_body.data();
    options.bodyLength = m_body.size();
    bool preflight = needsPreflight();
    if (preflight) {
        buildPreflightHeaders();
        Vector<char, Pool::Network> key;
        buildPreflightKey(key);
        preflight = !m_context.preflights.allows(StringView(key.data(), key.size()), methodText(),
            m_preflightHeaders.get("access-control-request-headers"), platform::monotonicMilliseconds());
    }
    if (preflight) {
        m_preflighting = true;
        options.headers = &m_preflightHeaders;
        options.body = nullptr;
        options.bodyLength = 0;
        options.hasBody = false;
    }
    if (m_transaction.start(m_url, m_preflighting ? HttpMethod::Options : m_method, options)) {
        m_transaction.setHeld(isHeld());
        return true;
    }
    closeCacheReader();
    return false;
}

void ResourceLoader::beginCacheDelivery()
{
    platform::trace::requestStage(m_traceRequest, "cache.read");
    m_fromCache = true;
    m_cacheTimer = scheduleIO(&deliverCachedHeaders);
}

void ResourceLoader::deliverCachedHeaders(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    self->m_cacheTimer = TimerId();
    if (self->holdTask(self->m_cacheTimer, &deliverCachedHeaders))
        return;
    if (!self->m_cacheReader)
        return;
    const CacheMetadata& metadata = self->m_cacheReader->metadata();
    self->onResponseStart(metadata.status, StringView(metadata.statusText.data(), metadata.statusText.size()));
    for (usize index = 0; index < metadata.headers.size(); ++index)
        self->onResponseHeader(metadata.headers.name(index), metadata.headers.value(index));
    self->onResponseHeadersComplete();
    if (!self->m_active || !self->m_fromCache || !self->m_cacheReader)
        return;
    if (self->m_bodyError != NetError::None || self->m_redirecting || self->m_method == HttpMethod::Head || self->m_status == 204 || self->m_status == 304 || !self->m_cacheReader->remaining()) {
        self->bodyFinished(NetError::None);
        return;
    }
    if (!self->m_readPaused)
        self->m_cacheTimer = self->scheduleIO(&deliverCachedBody);
}

void ResourceLoader::deliverCachedBody(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    platform::trace::Scope timing("cache.read", platform::trace::requestNavigation(self->m_traceRequest));
    self->m_cacheTimer = TimerId();
    if (self->holdTask(self->m_cacheTimer, &deliverCachedBody))
        return;
    if (!self->m_cacheReader || !self->m_active)
        return;
    if (!self->m_cacheBuffer) {
        self->m_cacheBuffer = static_cast<u8*>(memory::tryAllocate(Pool::Network, kCacheReadChunk));
        if (!self->m_cacheBuffer) {
            self->m_bodyError = NetError::OutOfMemory;
            self->bodyFinished(NetError::None);
            return;
        }
    }
    isize count = self->m_cacheReader->read(self->m_cacheBuffer, kCacheReadChunk);
    if (count < 0) {
        self->m_context.cache->removeEntry(StringView(self->m_cacheKey.data(), self->m_cacheKey.size()));
        self->m_bodyError = NetError::CacheReadFailed;
        self->releaseCacheBuffer();
        self->bodyFinished(NetError::None);
        return;
    }
    if (count > 0) {
        self->m_inCacheDelivery = true;
        self->onResponseData(self->m_cacheBuffer, static_cast<usize>(count));
        self->m_inCacheDelivery = false;
    }
    if (!self->m_active || !self->m_fromCache || !self->m_cacheReader) {
        self->releaseCacheBuffer();
        return;
    }
    if (count == 0 || !self->m_cacheReader->remaining()) {
        self->releaseCacheBuffer();
        self->bodyFinished(NetError::None);
        return;
    }
    if (!self->m_readPaused)
        self->m_cacheTimer = self->scheduleIO(&deliverCachedBody);
}

void ResourceLoader::releaseCacheBuffer()
{
    if (!m_cacheBuffer || m_inCacheDelivery)
        return;
    memory::deallocate(Pool::Network, m_cacheBuffer, kCacheReadChunk);
    m_cacheBuffer = nullptr;
}

void ResourceLoader::closeCacheReader()
{
    if (!m_cacheReader)
        return;
    m_context.cache->closeEntry(m_cacheReader);
    m_cacheReader = nullptr;
}

void ResourceLoader::discardCacheWriter()
{
    if (!m_cacheWriter)
        return;
    m_context.cache->discardEntry(m_cacheWriter);
    m_cacheWriter = nullptr;
}

void ResourceLoader::setReadPaused(bool paused)
{
    if (!m_active || m_readPaused == paused)
        return;
    m_readPaused = paused;
    if (paused) {
        if (m_blob) {
            m_context.loop.cancel(m_dataTimer);
            m_dataTimer = TimerId();
        } else if (m_fromCache) {
            m_context.loop.cancel(m_cacheTimer);
            m_cacheTimer = TimerId();
        } else {
            m_transaction.setReadPaused(true);
        }
        return;
    }
    if (m_decoder.isPaused()) {
        if (!m_decodeTimer.isValid())
            m_decodeTimer = scheduleIO(&resumeDecoded);
    } else {
        resumeSource();
    }
}

void ResourceLoader::resumeSource()
{
    if (m_blob) {
        if (!m_dataTimer.isValid())
            m_dataTimer = scheduleIO(&deliverBlobBody);
    } else if (m_fromCache) {
        if (m_cacheReader && !m_cacheTimer.isValid() && !m_inCacheDelivery)
            m_cacheTimer = scheduleIO(&deliverCachedBody);
    } else {
        m_transaction.setReadPaused(false);
    }
}

void ResourceLoader::resumeDecoded(void* opaque)
{
    auto* self = static_cast<ResourceLoader*>(opaque);
    self->m_decodeTimer = TimerId();
    if (self->holdTask(self->m_decodeTimer, &resumeDecoded))
        return;
    if (!self->m_active || self->m_readPaused)
        return;
    self->handleDecodeStatus(self->m_decoder.resume(*self));
    if (!self->m_active || self->m_readPaused || self->m_decoder.isPaused())
        return;
    if (self->m_finishPending) {
        self->m_finishPending = false;
        self->bodyFinished(NetError::None);
    } else {
        self->resumeSource();
    }
}

void ResourceLoader::cancel()
{
    platform::trace::endRequest(m_traceRequest, "aborted");
    m_traceRequest = 0;
    if (!m_active)
        return;
    cancelTimers();
    m_retryingWithoutBrotli = false;
    m_authenticating = false;
    m_restartWithoutCache = false;
    m_serveAfterRevalidation = false;
    if (m_transaction.isActive()) {
        if (m_bodyError == NetError::None)
            m_bodyError = NetError::Aborted;
        m_transaction.cancel();
        return;
    }
    closeCacheReader();
    discardCacheWriter();
    m_decoder.release();
    complete(NetError::Aborted);
}

bool ResourceLoader::isRedirectStatus() const
{
    return m_status == 301 || m_status == 302 || m_status == 303 || m_status == 307 || m_status == 308;
}

void ResourceLoader::onResponseStart(u16 status, StringView reason)
{
    platform::trace::event("resource.response", platform::trace::requestNavigation(m_traceRequest), "req=%u status=%u", m_traceRequest, status);
    m_status = status;
    m_statusText.clear();
    m_statusText.append(reason.data(), reason.length());
    if (!m_preflighting) {
        m_timing.responseStart = platform::monotonicMicroseconds();
        m_timing.requestStart = m_fromCache ? m_timing.fetchStart : m_transaction.requestStart();
        m_timing.encodedSize = 0;
        m_timing.decodedSize = 0;
    }
    m_headers.clear();
    m_redirecting = false;
    m_responsePending = false;
    m_bodyError = NetError::None;
}

void ResourceLoader::onResponseHeader(StringView name, StringView value)
{
    m_headers.add(name, value);
}

void ResourceLoader::revalidated()
{
    const CacheMetadata& stored = m_cacheReader->metadata();
    CacheMetadata merged;
    merged.statusText.append(stored.statusText.data(), stored.statusText.size());
    merged.status = stored.status;
    merged.requestTime = m_requestTime;
    merged.responseTime = platform::wallClockSeconds();
    for (usize index = 0; index < stored.headers.size(); ++index) {
        StringView name = stored.headers.name(index);
        if (keepsStoredValueOn304(name) || !m_headers.contains(name))
            merged.headers.add(name, stored.headers.value(index));
    }
    for (usize index = 0; index < m_headers.size(); ++index) {
        StringView name = m_headers.name(index);
        if (!keepsStoredValueOn304(name) && !isUnstorableHeader(name))
            merged.headers.add(name, m_headers.value(index));
    }
    for (usize index = 0; index < stored.vary.size(); ++index)
        merged.vary.add(stored.vary.name(index), stored.vary.value(index));
    closeCacheReader();
    m_revalidating = false;
    m_revalidated = true;
    StringView key(m_cacheKey.data(), m_cacheKey.size());
    if (m_context.cache->updateMetadata(key, merged))
        m_serveAfterRevalidation = true;
    else
        m_restartWithoutCache = true;
}

void ResourceLoader::maybeStore()
{
    platform::trace::Scope timing("cache.prepare", platform::trace::requestNavigation(m_traceRequest));
    if (!cacheUsable())
        return;
    StringView key(m_cacheKey.data(), m_cacheKey.size());
    if (!isSafeMethod(m_method)) {
        if (m_status < 400)
            m_context.cache->removeEntry(key);
        return;
    }
    if (m_method != HttpMethod::Get)
        return;
    CacheControl control = parseCacheControl(m_headers);
    if (control.noStore) {
        m_context.cache->removeEntry(key);
        return;
    }
    if (!isStorableResponse(m_status, m_headers, control))
        return;
    CacheMetadata metadata;
    metadata.status = m_status;
    metadata.statusText.append(m_statusText.data(), m_statusText.size());
    metadata.requestTime = m_requestTime;
    metadata.responseTime = platform::wallClockSeconds();
    for (usize index = 0; index < m_headers.size(); ++index) {
        if (!isUnstorableHeader(m_headers.name(index)))
            metadata.headers.add(m_headers.name(index), m_headers.value(index));
    }
    collectVary(metadata.vary);
    m_cacheWriter = m_context.cache->createEntry(key, metadata);
}

void ResourceLoader::onResponseHeadersComplete()
{
    platform::trace::requestStage(m_traceRequest, m_fromCache ? "cache.body" : "http.body");
    StringView traceEncoding = m_headers.get("content-encoding");
    StringView traceLength = m_headers.get("content-length");
    if (traceEncoding.isEmpty())
        traceEncoding = "identity";
    if (traceLength.isEmpty())
        traceLength = "unknown";
    platform::trace::event("resource.headers", platform::trace::requestNavigation(m_traceRequest), "req=%u status=%u cached=%u length=%.*s encoding=%.*s", m_traceRequest, m_status, m_fromCache ? 1u : 0u, static_cast<int>(traceLength.length()), traceLength.data(), static_cast<int>(traceEncoding.length()), traceEncoding.data());
    if (m_preflighting)
        return;
    if (m_corsTainted && !(m_revalidating && m_status == 304) && !corsResponseAllowed(m_headers, StringView(m_origin.data(), m_origin.size()), m_credentials == CredentialsMode::Include)) {
        Vector<char, Pool::Network> key;
        buildPreflightKey(key);
        m_context.preflights.forget(StringView(key.data(), key.size()));
        m_bodyError = NetError::AccessDenied;
        if (!m_fromCache)
            m_transaction.cancel();
        return;
    }
    if (!m_fromCache) {
        if (m_context.hsts && isSecureScheme(m_url) && m_headers.contains("strict-transport-security"))
            m_context.hsts->processHeader(m_url, m_headers.get("strict-transport-security"), platform::wallClockSeconds());
        if (m_context.cookies && usesCredentials()) {
            CookieContext context = cookieContext();
            i64 now = platform::wallClockSeconds();
            m_headers.forEachValue("set-cookie", [&](StringView value) { m_context.cookies->setFromHeader(m_url, value, context, now); });
        }
        if (m_revalidating) {
            if (m_status == 304) {
                revalidated();
                return;
            }
            closeCacheReader();
            m_revalidating = false;
        }
        maybeStore();
    }
    if (responseBlocked()) {
        m_bodyError = NetError::AccessDenied;
        if (!m_fromCache)
            m_transaction.cancel();
        return;
    }
    bool allowed = m_initiator.isValid() && isSameOrigin(m_initiator, m_url);
    if (!allowed && m_initiator.isValid()) {
        Vector<char, Pool::Network> origin;
        serializeOrigin(m_initiator, origin);
        StringView serialized(origin.data(), origin.size());
        forEachListToken(m_headers, "timing-allow-origin", [&](StringView token) {
            if (token == "*" || token == serialized)
                allowed = true;
        });
    }
    m_timingAllowed = m_timingAllowed && allowed;
    if (answerAuthentication()) {
        m_authenticating = true;
        return;
    }
    m_timing.serverTiming.clear();
    if (!isRedirectStatus()) {
        m_headers.forEachValue("server-timing", [&](StringView value) {
            if (!m_timing.serverTiming.isEmpty())
                m_timing.serverTiming.append(", ", 2);
            m_timing.serverTiming.append(value.data(), value.length());
        });
    }
    if (isRedirectStatus()) {
        if (m_redirectMode == RedirectMode::Error || (m_redirectMode == RedirectMode::Follow && m_streamedBody && m_status != 303)) {
            m_bodyError = NetError::InvalidRedirect;
            if (!m_fromCache)
                m_transaction.cancel();
            return;
        }
        if (m_redirectMode == RedirectMode::Manual) {
            m_responseType = ResponseType::OpaqueRedirect;
            m_suppressBody = true;
            HeaderList empty;
            m_client->onResourceResponse(m_url, 0, empty);
            return;
        }
        StringView location = m_headers.get("location");
        if (!location.isEmpty()) {
            Url target;
            if (!Url::parse(location, &m_url, target) || (target.scheme() != StringView("http") && target.scheme() != StringView("https"))
                || (m_mode == RequestMode::Cors && (!target.username().isEmpty() || !target.password().isEmpty()) && (m_corsTainted || !isSameOrigin(m_initiator, target)))) {
                m_bodyError = NetError::InvalidRedirect;
                if (!m_fromCache)
                    m_transaction.cancel();
                return;
            }
            if (target.hash().isEmpty() && !m_url.hash().isEmpty()) {
                Vector<char> withFragment;
                withFragment.append(target.href().data(), target.href().length());
                withFragment.append(m_url.hash().data(), m_url.hash().length());
                Url::parse(StringView(withFragment.data(), withFragment.size()), nullptr, target);
            }
            m_pendingRedirect = move(target);
            m_redirecting = true;
            return;
        }
    }
    bool hasBody = m_method != HttpMethod::Head && m_status != 204 && m_status != 304;
    ContentEncoding encoding = hasBody ? parseContentEncoding(m_headers.get("content-encoding")) : ContentEncoding::Identity;
    if (m_streamingResponse)
        m_client->onResourceResponse(m_url, m_status, m_headers);
    DecodeStatus status = m_decoder.begin(encoding);
    if (status != DecodeStatus::Ok) {
        handleDecodeStatus(status);
        return;
    }
    if (encoding == ContentEncoding::Brotli && !m_streamingResponse) {
        m_responsePending = true;
        return;
    }
    if (!m_streamingResponse)
        m_client->onResourceResponse(m_url, m_status, m_headers);
}

void ResourceLoader::deliverResponse()
{
    platform::trace::requestStage(m_traceRequest, "body");
    m_responsePending = false;
    m_client->onResourceResponse(m_url, m_status, m_headers);
}

void ResourceLoader::handleDecodeStatus(DecodeStatus status)
{
    if (status == DecodeStatus::Ok || m_bodyError != NetError::None)
        return;
    if (status == DecodeStatus::OutOfMemory && !m_brotliDisabled && m_decoder.encoding() == ContentEncoding::Brotli && m_responsePending) {
        m_retryingWithoutBrotli = true;
        m_bypassCache = m_fromCache;
    }
    m_bodyError = status == DecodeStatus::OutOfMemory ? NetError::OutOfMemory : NetError::ContentDecodingFailed;
    m_decoder.release();
    if (m_fromCache) {
        m_context.loop.cancel(m_cacheTimer);
        m_cacheTimer = TimerId();
        bodyFinished(NetError::None);
    } else if (m_transaction.isActive()) {
        m_transaction.cancel();
    } else {
        bodyFinished(NetError::None);
    }
}

void ResourceLoader::onResponseData(const u8* data, usize length)
{
    platform::trace::Scope timing("net.decode", platform::trace::requestNavigation(m_traceRequest));
    if (m_preflighting || m_suppressBody || m_authenticating)
        return;
    if (m_bodyError != NetError::None || !m_active)
        return;
    if (m_cacheWriter) {
        platform::trace::Scope cache("cache.write", platform::trace::requestNavigation(m_traceRequest));
        if (!m_cacheWriter->append(data, length))
            discardCacheWriter();
    }
    if (m_redirecting)
        return;
    m_deliveredBody = true;
    m_timing.encodedSize += length;
    handleDecodeStatus(m_decoder.decode(data, length, *this));
}

void ResourceLoader::onDecodedData(const u8* data, usize length)
{
    platform::trace::requestProgress(m_traceRequest, length);
    m_timing.decodedSize += length;
    if (m_responsePending)
        deliverResponse();
    if (m_active && m_bodyError == NetError::None)
        m_client->onResourceData(data, length);
}

void ResourceLoader::onTransactionComplete(NetError error)
{
    if (m_preflighting) {
        m_preflighting = false;
        if (error != NetError::None || m_bodyError != NetError::None) {
            bodyFinished(error);
            return;
        }
        if (!preflightAllowed()) {
            complete(NetError::AccessDenied);
            return;
        }
        Vector<char, Pool::Network> key;
        buildPreflightKey(key);
        m_context.preflights.store(StringView(key.data(), key.size()), methodText(), m_headers,
            m_preflightHeaders.get("access-control-request-headers"), m_credentials != CredentialsMode::Include, platform::monotonicMilliseconds());
        m_preflightApproved = true;
        m_retryTimer = scheduleIO(&restartHop);
        return;
    }
    if (m_serveAfterRevalidation && m_bodyError == NetError::None) {
        m_serveAfterRevalidation = false;
        m_cacheReader = m_context.cache->openEntry(StringView(m_cacheKey.data(), m_cacheKey.size()));
        if (m_cacheReader) {
            beginCacheDelivery();
            return;
        }
        m_restartWithoutCache = true;
    }
    if (m_restartWithoutCache && m_bodyError == NetError::None) {
        m_restartWithoutCache = false;
        m_bypassCache = true;
        m_retryTimer = scheduleIO(&restartHop);
        return;
    }
    bodyFinished(error);
}

void ResourceLoader::bodyFinished(NetError error)
{
    if (error == NetError::None && m_bodyError == NetError::None && m_decoder.isPaused()) {
        m_finishPending = true;
        return;
    }
    m_finishPending = false;
    if (m_authenticating && error == NetError::None) {
        m_authenticating = false;
        m_retryTimer = scheduleIO(&restartHop);
        return;
    }
    if (m_retryingWithoutBrotli) {
        m_retryingWithoutBrotli = false;
    m_authenticating = false;
        m_brotliDisabled = true;
        m_bodyError = NetError::None;
        closeCacheReader();
        discardCacheWriter();
        m_retryTimer = scheduleIO(&restartHop);
        return;
    }
    closeCacheReader();
    if (m_bodyError != NetError::None) {
        discardCacheWriter();
        m_decoder.release();
        complete(m_bodyError);
        return;
    }
    if (m_redirecting && (error == NetError::None || error == NetError::ConnectionClosed)) {
        if (m_cacheWriter && error == NetError::None) {
            platform::trace::Scope timing("cache.commit", platform::trace::requestNavigation(m_traceRequest));
            m_context.cache->commitEntry(m_cacheWriter);
        }
        else
            discardCacheWriter();
        m_cacheWriter = nullptr;
        if (m_redirects >= kMaximumRedirects) {
            complete(NetError::TooManyRedirects);
            return;
        }
        m_redirectTimer = scheduleIO(&followRedirect);
        return;
    }
    if (error == NetError::None && m_decoder.isActive()) {
        DecodeStatus status = m_decoder.finish(*this);
        if (status != DecodeStatus::Ok) {
            discardCacheWriter();
            complete(status == DecodeStatus::OutOfMemory ? NetError::OutOfMemory : NetError::ContentDecodingFailed);
            return;
        }
    }
    m_decoder.release();
    if (m_cacheWriter && error == NetError::None) {
        platform::trace::Scope timing("cache.commit", platform::trace::requestNavigation(m_traceRequest));
        m_context.cache->commitEntry(m_cacheWriter);
    }
    else
        discardCacheWriter();
    m_cacheWriter = nullptr;
    if (error == NetError::None && m_responsePending && m_active)
        deliverResponse();
    complete(error);
}

void ResourceLoader::restartHop(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    self->m_retryTimer = TimerId();
    if (self->holdTask(self->m_retryTimer, &restartHop))
        return;
    if (!self->startHop())
        self->complete(NetError::OutOfMemory);
}

void ResourceLoader::followRedirect(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    self->m_redirectTimer = TimerId();
    if (self->holdTask(self->m_redirectTimer, &followRedirect))
        return;
    ++self->m_redirects;
    self->m_timing.redirectEnd = platform::monotonicMicroseconds();
    self->m_timing.fetchStart = self->m_timing.redirectEnd;
    self->m_crossOriginRedirect = !isSameOrigin(self->m_url, self->m_pendingRedirect);
    if (self->m_crossOriginRedirect && self->m_initiator.isValid() && !isSameOrigin(self->m_initiator, self->m_url))
        self->m_opaqueOrigin = true;
    self->m_preflightApproved = false;
    self->m_url = move(self->m_pendingRedirect);
    platform::trace::requestStage(self->m_traceRequest, "redirect");
    platform::trace::requestTarget(self->m_traceRequest, self->m_url.hostname(), self->m_url.pathname());
    self->rewriteForRedirect();
    self->m_redirecting = false;
    self->m_client->onResourceRedirect(self->m_url, self->m_status);
    if (!self->m_active)
        return;
    if (!self->startHop())
        self->complete(NetError::InvalidRedirect);
}

void ResourceLoader::complete(NetError error)
{
    if (!m_active)
        return;
    m_active = false;
    platform::trace::endRequest(m_traceRequest, describeNetError(error));
    m_traceRequest = 0;
    m_blob.reset();
    if (error == NetError::None && m_mode != RequestMode::Navigate && m_timing.responseStart
        && (m_timingUrl.scheme() == "http" || m_timingUrl.scheme() == "https")) {
        m_timing.end = platform::monotonicMicroseconds();
        m_timing.allowed = m_timingAllowed && !m_opaqueOrigin && m_responseType != ResponseType::OpaqueRedirect;
        m_timing.protocol = lastHopProtocol();
        m_timing.transferSize = m_revalidated ? 300 : m_fromCache ? 0 : m_timing.encodedSize + 300;
        m_client->onResourceTiming(m_timingUrl, m_timing);
    }
    m_client->onResourceFinished(error);
}

void ResourceLoader::reportPolicyFailure(void* opaque)
{
    ResourceLoader* self = static_cast<ResourceLoader*>(opaque);
    self->m_retryTimer = TimerId();
    if (self->holdTask(self->m_retryTimer, &reportPolicyFailure))
        return;
    self->complete(self->m_bodyError);
}

}
