#include "page/content.h"
#include "dom/xml.h"
#include "media_backend.h"

#include "base/utf8.h"
#include "css/tokenizer.h"
#include "text/glyph_cache.h"
#include "text/segmentation.h"

#include <float.h>
#include <hb.h>
#include <math.h>
#include "net/cache_policy.h"
#include "net/fetch_metadata.h"
#include "net/http_date.h"
#include "net/mime_type.h"
#include "paint/hit_test.h"
#include "paint/painter.h"
#include "paint/svg.h"
#include "layout/inline_items.h"
#include "layout/box_model.h"
#include "style/computed_value.h"
#include "dom/form_control.h"
#include "platform/trace.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#include <lexbor/dom/interfaces/character_data.h>
#include <lexbor/dom/interfaces/processing_instruction.h>

namespace mh::page {

namespace {

dom::Node* touchParent(dom::Node* node)
{
    auto* slot = dom::assignedSlot(node);
    return slot ? &slot->node : dom::shadowIncludingParent(node);
}
const layout::Box* svgLayoutRoot(dom::Element* element)
{
    for (auto* ancestor = element->node.parent; ancestor && ancestor->ns == LXB_NS_SVG; ancestor = ancestor->parent) {
        if (dom::isElement(ancestor) && dom::tagId(dom::asElement(ancestor)) == LXB_TAG_SVG) {
            const auto* data = dom::data(dom::asElement(ancestor));
            if (data && data->box)
                return static_cast<const layout::Box*>(data->box);
        }
    }
    return nullptr;
}
constexpr usize kMaximumTouchDescendants = 256;
constexpr float kTouchEverywhere = 1e7f;

bool showsContent(const paint::DisplayList& list)
{
    for (usize offset = 0; offset < list.size();) {
        paint::CommandHeader header;
        memcpy(&header, list.data() + offset, sizeof(header));
        if (header.op == paint::Op::Glyphs || header.op == paint::Op::DrawImage)
            return true;
        offset += header.size;
    }
    return false;
}

bool scrollsTouchAxis(css::Keyword overflow)
{
    return overflow == css::Keyword::Scroll || overflow == css::Keyword::Auto || overflow == css::Keyword::Overlay;
}

bool scrollsTouch(const layout::Box& box)
{
    return box.has(layout::kBoxClipsOverflow) && box.kind != layout::BoxKind::Inline && dom::isElement(box.node)
        && (scrollsTouchAxis(box.computed().box().overflowX) || scrollsTouchAxis(box.computed().box().overflowY));
}

u8 touchDirections(const css::Value& action)
{
    u8 directions = 0;
    const auto* values = action.kind == css::ValueKind::List ? action.items() : &action;
    const u32 size = action.kind == css::ValueKind::List ? action.count : 1;
    for (u32 i = 0; i < size; ++i) {
        switch (values[i].keywordValue()) {
        case css::Keyword::Auto:
        case css::Keyword::Manipulation: directions |= kTouchAll; break;
        case css::Keyword::PanX: directions |= kTouchHorizontal; break;
        case css::Keyword::PanY: directions |= kTouchVertical; break;
        case css::Keyword::PanLeft: directions |= kTouchLeft; break;
        case css::Keyword::PanRight: directions |= kTouchRight; break;
        case css::Keyword::PanUp: directions |= kTouchUp; break;
        case css::Keyword::PanDown: directions |= kTouchDown; break;
        case css::Keyword::PinchZoom: directions |= kTouchPinch; break;
        default: break;
        }
    }
    return directions;
}

constexpr usize kMaximumSheetBytes = 4u << 20;
constexpr u32 kMaximumImportDepth = 16;
constexpr u32 kMaximumSheets = 256;
constexpr u32 kMaximumImages = 2048;
constexpr float kLazyImageMargin = 300;
constexpr u32 kInvalidationDelay = 150;
constexpr u32 kScriptInvalidationDelay = 48;
constexpr u32 kMaximumRenderingDelay = 1000;
constexpr u32 kHiddenRenderingInterval = 1000;
constexpr usize kMaximumScriptBytes = 8u << 20;
constexpr u32 kMaximumScripts = 1024;
constexpr u32 kNoImage = ~0u;
constexpr u32 kMaximumFrames = 32;
constexpr u32 kMaximumFrameDepth = 8;
constexpr usize kMaximumFrameBytes = 4u << 20;
constexpr usize kMaximumFrameTreeBytes = 12u << 20;

bool isAsciiWhitespace(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f';
}

bool hasToken(StringView list, StringView token)
{
    usize index = 0;
    while (index < list.length()) {
        while (index < list.length() && isAsciiWhitespace(list[index]))
            ++index;
        usize start = index;
        while (index < list.length() && !isAsciiWhitespace(list[index]))
            ++index;
        if (index > start && list.substring(start, index - start).equalsIgnoringAsciiCase(token))
            return true;
    }
    return false;
}

bool isHtmlElement(dom::Element* element, u32 tag)
{
    return dom::isHtml(element) && dom::tagId(element) == tag;
}

bool isSvgImage(dom::Element* element)
{
    return element->node.ns == LXB_NS_SVG && dom::localName(element) == "image";
}

void applyCrossOrigin(dom::Element* element, net::LoadOptions& options)
{
    if (!dom::hasAttribute(element, "crossorigin"))
        return;
    options.mode = net::RequestMode::Cors;
    options.credentials = dom::attribute(element, "crossorigin").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("use-credentials") ? net::CredentialsMode::Include : net::CredentialsMode::SameOrigin;
}

dom::Element* nextElementInTree(dom::Element* element, dom::Element* root)
{
    if (dom::Element* child = dom::firstElementChild(dom::asNode(element)))
        return child;
    while (element && element != root) {
        if (dom::Element* sibling = dom::nextElementSibling(element))
            return sibling;
        element = dom::parentElement(element);
    }
    return nullptr;
}

bool isSupportedImageType(StringView type)
{
    StringView trimmed = type.trimmedAsciiWhitespace();
    return trimmed.isEmpty() || trimmed.equalsIgnoringAsciiCase("image/jpeg") || trimmed.equalsIgnoringAsciiCase("image/png") || trimmed.equalsIgnoringAsciiCase("image/gif") || trimmed.equalsIgnoringAsciiCase("image/webp") || trimmed.equalsIgnoringAsciiCase("image/apng");
}

float parseDescriptorNumber(StringView text, bool& valid)
{
    float value = 0;
    float scale = 0;
    valid = false;
    for (char c : text) {
        if (c >= '0' && c <= '9') {
            valid = true;
            if (scale > 0) {
                value += static_cast<float>(c - '0') * scale;
                scale *= 0.1f;
            } else {
                value = value * 10 + static_cast<float>(c - '0');
            }
        } else if (c == '.' && scale == 0) {
            scale = 0.1f;
        } else {
            valid = false;
            return 0;
        }
    }
    return value;
}

StringView chooseFromSrcset(StringView srcset, float targetDensity, float sizesWidth)
{
    StringView best;
    float bestDensity = 0;
    StringView largest;
    float largestDensity = 0;
    usize index = 0;
    usize length = srcset.length();
    while (index < length) {
        while (index < length && (isAsciiWhitespace(srcset[index]) || srcset[index] == ','))
            ++index;
        if (index >= length)
            break;
        usize urlStart = index;
        while (index < length && !isAsciiWhitespace(srcset[index]))
            ++index;
        StringView url = srcset.substring(urlStart, index - urlStart);
        StringView descriptor;
        if (url.endsWith(",")) {
            while (url.endsWith(","))
                url = url.substring(0, url.length() - 1);
        } else {
            while (index < length && isAsciiWhitespace(srcset[index]))
                ++index;
            usize descriptorStart = index;
            u32 depth = 0;
            while (index < length && (srcset[index] != ',' || depth)) {
                if (srcset[index] == '(')
                    ++depth;
                else if (srcset[index] == ')' && depth)
                    --depth;
                ++index;
            }
            descriptor = srcset.substring(descriptorStart, index - descriptorStart).trimmedAsciiWhitespace();
        }
        if (url.isEmpty())
            continue;
        float density = 1;
        if (!descriptor.isEmpty()) {
            char unit = descriptor[descriptor.length() - 1];
            bool valid = false;
            float number = parseDescriptorNumber(descriptor.substring(0, descriptor.length() - 1), valid);
            if (!valid || number <= 0)
                continue;
            if (unit == 'x')
                density = number;
            else if (unit == 'w')
                density = sizesWidth > 0 ? number / sizesWidth : 1;
            else
                continue;
        }
        if (density >= targetDensity && (best.isEmpty() || density < bestDensity)) {
            best = url;
            bestDensity = density;
        }
        if (largest.isEmpty() || density > largestDensity) {
            largest = url;
            largestDensity = density;
        }
    }
    return best.isEmpty() ? largest : best;
}

bool isJavaScriptType(StringView type)
{
    return net::isJavaScriptMimeType(type);
}

bool isBlockedScriptMime(StringView essence)
{
    return essence.startsWith("image/") || essence.startsWith("audio/") || essence.startsWith("video/") || essence.equalsIgnoringAsciiCase("text/csv");
}

constexpr char kTextPrefix[] = "<!DOCTYPE html><plaintext style=\"word-wrap: break-word; white-space: pre-wrap\">";

}

class Content::Sheet final : public net::ResourceClient {
public:
    Sheet(Content& owner, Sheet* parent, const css::MediaQueryList* media, Atom layer, dom::Node* node)
        : owner(owner)
        , id(++owner.m_nextSheetId)
        , parent(parent)
        , node(node)
        , media(media)
        , layer(layer)
        , loader(owner.m_network, *this)
        , depth(parent ? parent->depth + 1 : 0)
    {
        const auto encoding = parent ? StringView(parent->charset.data(), parent->charset.size()) : owner.m_document.encodingName();
        charset.append(encoding.data(), encoding.length());
    }

    ~Sheet()
    {
        if (sheet)
            css::destroyStyleSheet(sheet);
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        finalUrl = url.clone();
        originClean = net::isSameOrigin(owner.m_url, url) || loader.responseType() == net::ResponseType::Cors || url.scheme() == StringView("data");
        accepted = status >= 200 && status < 300;
        if (!accepted)
            return;
        StringView type = headers.get("content-type");
        if (type.isEmpty())
            return;
        net::MimeType mime;
        if (net::MimeType::parse(type, mime) && mime.essence().equalsIgnoringAsciiCase("text/css")) {
            const auto encoding = mime.parameter("charset");
            if (!encoding.isEmpty()) {
                charset.clear();
                charset.append(encoding.data(), encoding.length());
            }
            return;
        }
        accepted = owner.m_document.quirks() && net::isSameOrigin(owner.m_url, url);
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!accepted || preload)
            return;
        if (body.size() + length > kMaximumSheetBytes) {
            accepted = false;
            body.clear();
            return;
        }
        body.append(data, length);
    }

    void onResourceTiming(const net::Url& url, const net::ResourceTiming& timing) override
    {
        if (owner.m_script)
            owner.m_script->resourceTiming(url, timing, "link");
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted)
            return;
        if (error != net::NetError::None)
            accepted = false;
        owner.sheetFinished(*this);
    }

    Content& owner;
    u32 id;
    Sheet* parent;
    dom::Node* node;
    Vector<char, Pool::Style> instructionData;
    Vector<char, Pool::Style> charset;
    bool disabled { false };
    bool explicitlyEnabled { false };
    Vector<char, Pool::Style> title;
    css::StyleSheet* sheet { nullptr };
    const css::MediaQueryList* media;
    Atom layer;
    net::ResourceLoader loader;
    net::Url requestedUrl;
    net::Url finalUrl;
    Vector<u8, Pool::Network> body;
    Vector<Sheet*, Pool::Style> imports;
    u32 depth;
    bool accepted { false };
    bool done { false };
    bool detached { false };
    bool preload { false };
    bool originClean { true };
};

class Content::MediaDownload final : public net::ResourceClient {
public:
    MediaDownload(Content& owner, const net::Url& url, bool video, Ref<net::BlobUrlEntry> blob)
        : m_loader(owner.m_network, *this)
        , m_secure(owner.scriptOriginUrl().scheme() == "https")
    {
        const char* profile = owner.m_runtime->profile();
        if (!profile || !profile[0])
            return;
        int length = snprintf(m_path, sizeof(m_path), "%s/.media-XXXXXX", profile);
        if (length < 0 || static_cast<usize>(length) >= sizeof(m_path) - 5) {
            m_path[0] = 0;
            return;
        }
        m_descriptor = mkstemp(m_path);
        if (m_descriptor < 0) {
            m_path[0] = 0;
            return;
        }
        char named[sizeof(m_path)];
        int total = snprintf(named, sizeof(named), "%s.%s", m_path, video ? "mp4" : "mp3");
        if (total < 0 || static_cast<usize>(total) >= sizeof(named) || rename(m_path, named) != 0)
            return;
        memcpy(m_path, named, static_cast<usize>(total) + 1);

        net::LoadOptions options;
        options.traceNavigation = owner.m_traceNavigation;
        options.destination = net::RequestDestination::Media;
        options.blobEntry = move(blob);
        options.cacheMode = net::CacheMode::NoStore;
        options.mode = net::RequestMode::NoCors;
        options.streamingResponse = true;
        options.siteForCookies = &owner.scriptTopOrigin();
        options.crossSiteCookies = owner.scriptCrossSiteCookies();
        options.initiator = &owner.scriptOriginUrl();
        options.referrer = &owner.m_url;
        pending = m_loader.start(url, options);
    }

    ~MediaDownload()
    {
        m_loader.cancel();
        if (m_descriptor >= 0)
            close(m_descriptor);
        if (m_path[0])
            unlink(m_path);
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList&) override
    {
        m_accepted = (status == 200 || status == 206) && (!m_secure || url.scheme() == "https" || url.scheme() == "blob");
    }

    void onResourceData(const u8* bytes, usize length) override
    {
#if defined(__ANDROID__)
        constexpr usize maximumBytes = 256u << 20;
#else
        constexpr usize maximumBytes = 16u << 20;
#endif
        if (!m_accepted)
            return;
        if (length > maximumBytes - m_bytes) {
            m_accepted = false;
            m_loader.cancel();
            return;
        }
        while (length) {
            ssize_t written = write(m_descriptor, bytes, length);
            if (written < 0 && errno == EINTR)
                continue;
            if (written <= 0) {
                m_accepted = false;
                m_loader.cancel();
                return;
            }
            auto count = static_cast<usize>(written);
            bytes += count;
            length -= count;
            m_bytes += count;
        }
    }

    void onResourceFinished(net::NetError error) override
    {
        pending = false;
        if (m_descriptor >= 0) {
            ready = close(m_descriptor) == 0 && m_accepted && m_bytes && error == net::NetError::None;
            m_descriptor = -1;
        }
    }

    StringView path() const { return StringView::fromCString(m_path); }
    usize bytesWritten() const { return m_bytes; }
    bool accepted() const { return m_accepted; }
    bool pending { false };
    bool ready { false };

private:
    net::ResourceLoader m_loader;
    char m_path[790] {};
    int m_descriptor { -1 };
    usize m_bytes { 0 };
    bool m_accepted { false };
    bool m_secure;
};

class Content::FontLoad final : public net::ResourceClient {
public:
    FontLoad(Content& owner, net::Url url)
        : owner(owner)
        , url(move(url))
        , loader(owner.m_network, *this)
    {
        net::LoadOptions options;
        options.traceNavigation = owner.m_traceNavigation;
        options.destination = net::RequestDestination::Font;
        options.mode = net::RequestMode::Cors;
        options.credentials = owner.scriptOpaqueOrigin() ? net::CredentialsMode::Omit : net::CredentialsMode::SameOrigin;
        options.siteForCookies = &owner.scriptTopOrigin();
        options.crossSiteCookies = owner.scriptCrossSiteCookies();
        options.initiator = &owner.scriptOriginUrl();
        options.referrer = &owner.m_url;
        pending = loader.start(this->url, options);
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url&, u16 status, const net::HeaderList&) override
    {
        accepted = status >= 200 && status < 300;
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!accepted)
            return;
        if (length > (8u << 20) - body.size() || length > (16u << 20) - owner.m_fontTransferBytes) {
            accepted = false;
            owner.m_fontTransferBytes -= body.size();
            body = {};
            return;
        }
        body.append(data, length);
        owner.m_fontTransferBytes += length;
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted)
            return;
        pending = false;
        owner.m_fontTransferBytes -= body.size();
        if (error == net::NetError::None && accepted && !body.isEmpty()) {
            auto data = text::FontData::fromWeb(body);
            if (data && data->size <= (20u << 20) - owner.m_fontDecodedBytes) {
                face = text::FontFace::create(move(data), 0);
                if (face)
                    owner.m_fontDecodedBytes += face->data().size;
            }
        }
        body = {};
        for (ScriptFont* font : owner.m_scriptFonts) {
            if (font->load == this)
                owner.advanceScriptFont(*font);
        }
        owner.layoutChanged();
        owner.invalidate(kScriptInvalidationDelay);
    }

    Content& owner;
    net::Url url;
    Vector<u8, Pool::Font> body;
    Ref<text::FontFace> face;
    bool pending { false };
    bool accepted { false };
    net::ResourceLoader loader;
};

class Content::ImageLoad final : public net::ResourceClient {
public:
    ImageLoad(Content& owner, net::Url url)
        : owner(owner)
        , image(image::Image::create())
        , loader(owner.m_network, *this)
        , url(move(url))
    {
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& finalUrl, u16 status, const net::HeaderList&) override
    {
        accepted = status >= 200 && status < 300;
        bool clean = finalUrl.scheme() == "data" || loader.responseType() == net::ResponseType::Cors
            || (loader.responseType() == net::ResponseType::Basic && net::isSameOrigin(owner.scriptOriginUrl(), loader.responseOrigin()));
        image->setOriginClean(clean);
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!accepted || failed)
            return;
        bool hadInfo = image->hasInfo();
        if (!image->append(data, length)) {
            failed = true;
            loader.cancel();
            return;
        }
        if (replaced && !hadInfo && image->hasInfo())
            owner.imageChanged(true);
    }

    void onResourceTiming(const net::Url& url, const net::ResourceTiming& timing) override
    {
        if (owner.m_script)
            owner.m_imageTimings.push({ url.clone(), timing.clone() });
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted && !failed)
            return;
        bool hadInfo = image->hasInfo();
        image->finish(error == net::NetError::None && accepted && !failed);
        owner.imageChanged(replaced && hadInfo != image->hasInfo());
        owner.imageFinished(*this);
    }

    Content& owner;
    Ref<image::Image> image;
    net::ResourceLoader loader;
    net::Url url;
    u32 nextWithHash { kNoImage };
    bool replaced { false };
    bool styled { false };
    net::RequestMode mode { net::RequestMode::NoCors };
    net::CredentialsMode credentials { net::CredentialsMode::Include };
    bool accepted { false };
    bool failed { false };
    bool pending { false };
};

class Content::ScriptLoad final : public net::ResourceClient {
public:
    ScriptLoad(Content& owner, dom::Element* element, ScriptQueue queue)
        : owner(owner)
        , element(element)
        , loader(owner.m_network, *this)
        , queue(queue)
    {
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        finalUrl = url.clone();
        accepted = status >= 200 && status < 300;
        StringView type = headers.get("content-type");
        net::MimeType mime;
        const auto policy = net::parseCacheControl(headers);
        cacheable = url.scheme() == "https" && !policy.noStore && net::isStorableResponse(status, headers, policy);
        if (accepted && !type.isEmpty() && net::MimeType::parse(type, mime) && isBlockedScriptMime(mime.essence()))
            accepted = false;
        if (module && (type.isEmpty() || !net::MimeType::parse(type, mime) || !isJavaScriptType(mime.essence())))
            accepted = false;
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!accepted)
            return;
        if (body.size() + length > kMaximumScriptBytes) {
            accepted = false;
            body = Vector<char, Pool::Script>();
            loader.cancel();
            owner.scriptLoadFinished(*this);
            return;
        }
        body.append(reinterpret_cast<const char*>(data), length);
    }

    void onResourceTiming(const net::Url& url, const net::ResourceTiming& timing) override
    {
        if (owner.m_script)
            owner.m_script->resourceTiming(url, timing, "script");
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted)
            return;
        if (error != net::NetError::None)
            accepted = false;
        owner.scriptLoadFinished(*this);
    }

    Content& owner;
    dom::Element* element;
    net::ResourceLoader loader;
    net::Url finalUrl;
    net::Url requestedUrl;
    Vector<char, Pool::Script> body;
    Ref<script::PreparedScript> prepared;
    ScriptQueue queue;
    bool external { false };
    bool cacheable { false };
    bool accepted { false };
    bool done { false };
    bool module { false };
    bool preparing { false };
    bool evaluating { false };
    bool credentials { false };
};

class Content::Frame final : public net::ResourceClient, public ContentClient {
public:
    Frame(Content& owner, dom::Element* element, u32 id)
        : m_owner(owner)
        , m_element(element)
        , m_id(id)
        , m_loader(owner.m_network, *this)
        , m_sandboxFlags(owner.frameSandboxFlags(element))
    {
        setName(dom::attribute(element, "name"));
    }

    ~Frame()
    {
        m_owner.m_network.loop.cancel(m_navigationTimer);
        m_owner.m_network.loop.cancel(m_loadTimer);
        m_loader.cancel();
        discard();
    }

    dom::Element* element() const { return m_element; }
    bool loading() const { return m_loading; }
    u32 id() const { return m_id; }
    StringView name() const { return StringView(m_name.data(), m_name.size()); }
    void setName(StringView value)
    {
        m_name.clear();
        m_name.append(value.data(), value.length());
    }

    u32 parentId() const { return m_owner.m_frameId; }
    const Content& owner() const { return m_owner; }

    Content* current(bool initialBlank)
    {
        if (initialBlank && !m_content && !m_committed && !m_detached)
            initializeBlank();
        return m_content;
    }

    bool navigateTo(Content& source, const net::Url& url, bool replace, bool userActivated = false, StringView policy = {})
    {
        if (m_detached || !allowedNavigation(url))
            return false;
        NavigationRequest request;
        request.url = url.clone();
        request.initiator = source.scriptOriginUrl().clone();
        request.referrer = source.m_url.clone();
        request.referrerPolicy = net::parseReferrerPolicy(policy, source.m_documentReferrerPolicy);
        request.replace = replace;
        request.userActivated = userActivated;
        contentNavigate(m_owner, move(request));
        return true;
    }

    void attributesChanged()
    {
        m_attributeNavigation = true;
        m_navigation = NavigationRequest {};
        m_pendingBlob.reset();
        StringView source = dom::attribute(m_element, "src").trimmedAsciiWhitespace();
        if (source.substring(0, 5).equalsIgnoringAsciiCase("blob:") && !dom::hasAttribute(m_element, "srcdoc")) {
            net::Url url;
            if (net::Url::parse(source, &m_owner.baseUrl(), url))
                m_pendingBlob = m_owner.m_network.blobUrls.find(url);
        }
        scheduleNavigation();
    }

    void detach()
    {
        m_owner.m_network.loop.cancel(m_navigationTimer);
        m_owner.m_network.loop.cancel(m_loadTimer);
        m_navigationTimer = net::TimerId();
        m_loadTimer = net::TimerId();
        m_loader.cancel();
        m_detached = true;
        if (m_content)
            m_content->unload();
    }

    void updateViewport(float width, float height)
    {
        if (!m_content)
            return;
        Screen screen { width, height, m_owner.m_screen.pixelRatio, m_owner.m_screen.darkColorScheme };
        if (!m_content->hasLayout() || m_content->m_screen.width != screen.width || m_content->m_screen.height != screen.height || m_content->m_screen.pixelRatio != screen.pixelRatio || m_content->m_screen.darkColorScheme != screen.darkColorScheme)
            m_content->layout(screen);
        else if (m_content->needsUpdate())
            m_content->update();
    }

    void paint(paint::DisplayList& list, const paint::Rect& rect)
    {
        if (!m_content || !m_content->isReady())
            return;
        updateViewport(rect.width, rect.height);
        list.pushClip(rect);
        list.fillRect(rect, m_content->canvasColor());
        if (const auto& scene = m_content->displayList())
            list.appendTranslated(*scene, rect.x - m_content->m_scrollX, rect.y - m_content->m_scrollY);
        list.popClip();
    }

    void click(float x, float y)
    {
        if (!m_content || !m_content->hasLayout())
            return;
        x += m_content->m_scrollX;
        y += m_content->m_scrollY;
        if (!m_content->click(x, y))
            return;
        net::Url target;
        StringView context;
        if (m_content->linkAt(x, y, target, context))
            m_content->navigateLinkTarget(context, target);
    }

private:
    void scheduleNavigation()
    {
        m_loading = true;
        m_owner.m_network.loop.cancel(m_loadTimer);
        m_loadTimer = net::TimerId();
        if (!m_navigationTimer.isValid())
            m_navigationTimer = m_owner.m_network.loop.schedule(0, &navigate, this);
    }

    static void navigate(void* opaque)
    {
        Frame& frame = *static_cast<Frame*>(opaque);
        frame.m_navigationTimer = net::TimerId();
        frame.beginNavigation();
    }

    bool loadLocalDocument(StringView location, StringView markup, bool initial)
    {
        net::Url url;
        if (!net::Url::parse(location, nullptr, url) || !beginContent(url, ContentKind::Html, "utf-8", true, m_owner.scriptOriginUrl()))
            return false;
        Vector<char, Pool::Network> referrer;
        net::computeReferrer(m_owner.m_url, m_owner.m_url, net::ReferrerPolicy::StrictOriginWhenCrossOrigin, referrer);
        m_content->setReferrer(StringView(referrer.data(), referrer.size()));
        if (!append(reinterpret_cast<const u8*>(markup.data()), markup.length()))
            return false;
        m_initialBlank = initial;
        m_content->finish();
        return true;
    }

    void initializeBlank()
    {
        if (!loadLocalDocument("about:blank", "<!doctype html>", true))
            discard();
    }

    void beginNavigation()
    {
        m_loader.cancel();
        m_waitingResponse = false;
        m_acceptBody = false;
        if (m_content && !m_initialBlank && !m_content->prepareToUnload()) {
            m_loading = false;
            return;
        }
        u16 previousSandbox = m_sandboxFlags;
        m_sandboxFlags = m_owner.frameSandboxFlags(m_element);
        NavigationRequest request = move(m_navigation);
        auto blob = move(m_pendingBlob);
        if (m_attributeNavigation) {
            m_attributeNavigation = false;
            bool srcdoc = dom::hasAttribute(m_element, "srcdoc");
            if (srcdoc) {
                m_committed = true;
                if (!loadLocalDocument("about:srcdoc", dom::attribute(m_element, "srcdoc"), false))
                    fail();
                return;
            }
            StringView source = dom::attribute(m_element, "src").trimmedAsciiWhitespace();
            if (source.isEmpty() || source == "about:blank" || !net::Url::parse(source, &m_owner.baseUrl(), request.url)) {
                m_committed = true;
                if (m_initialBlank && previousSandbox == m_sandboxFlags && m_content) {
                    m_initialBlank = false;
                    if (m_content->m_windowLoaded)
                        queueLoad();
                } else if (!loadLocalDocument("about:blank", "<!doctype html>", false)) {
                    fail();
                }
                return;
            }
        }
        if (!allowedNavigation(request.url)) {
            fail();
            return;
        }
        net::HeaderList headers;
        net::LoadOptions options;
        options.destination = net::RequestDestination::Iframe;
        options.blobEntry = move(blob);
        options.mode = net::RequestMode::Navigate;
        options.userActivated = request.userActivated;
        options.credentials = net::CredentialsMode::Include;
        options.initiator = request.initiator.isValid() ? &request.initiator : &m_owner.scriptOriginUrl();
        options.siteForCookies = &m_owner.scriptTopOrigin();
        options.crossSiteCookies = m_owner.scriptCrossSiteCookies();
        options.referrer = request.referrer.isValid() ? &request.referrer : &m_owner.m_url;
        options.referrerPolicy = request.referrer.isValid() ? request.referrerPolicy :
            net::parseReferrerPolicy(dom::attribute(m_element, "referrerpolicy"), m_owner.m_documentReferrerPolicy);
        options.traceNavigation = m_owner.m_traceNavigation;
        if (request.post) {
            options.method = net::HttpMethod::Post;
            headers.add("Content-Type", StringView(request.contentType.data(), request.contentType.size()));
            options.headers = &headers;
            options.body = request.body.data();
            options.bodyLength = request.body.size();
        }
        m_waitingResponse = true;
        if (!m_loader.start(request.url, options))
            fail();
    }

    bool allowedNavigation(const net::Url& url) const
    {
        if (!url.isValid() || (url.scheme() != "https" && url.scheme() != "http" && url.scheme() != "data" && url.scheme() != "blob"))
            return false;
        if (url.scheme() == "http" && m_owner.scriptOriginUrl().scheme() == "https")
            return false;
        for (const Content* ancestor = &m_owner; ancestor; ancestor = ancestor->m_embedder) {
            if (ancestor->m_url.href() == url.href())
                return false;
        }
        return true;
    }

    bool beginContent(const net::Url& url, ContentKind kind, StringView charset, bool inheritBase, const net::Url& origin, StringView mime = {})
    {
        bool opaque = (m_sandboxFlags & kSandboxOrigin) || (origin.scheme() != "http" && origin.scheme() != "https");
        Content* initialWindow = m_initialBlank && m_content && m_content->m_script && !opaque
            && !m_content->m_opaqueOrigin && m_content->m_sandboxFlags == m_sandboxFlags
            && net::isSameOrigin(m_content->scriptOriginUrl(), origin) ? m_content : nullptr;
        if (initialWindow) {
            m_content = nullptr;
            m_initialBlank = false;
        } else {
            if (m_content)
                m_content->unload();
            discard();
        }
        m_owner.frameChanged(m_element);
        Screen screen { 300, 150, m_owner.m_screen.pixelRatio, m_owner.m_screen.darkColorScheme };
        const dom::ElementData* data = dom::data(m_element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        if (box && box->contentWidth().toFloat() > 0 && box->contentHeight().toFloat() > 0) {
            screen.width = box->contentWidth().toFloat();
            screen.height = box->contentHeight().toFloat();
        }
        auto* runtime = opaque && (m_sandboxFlags & kSandboxScripts) ? nullptr : m_owner.m_runtime;
        m_content = constructAt<Content>(memory::allocate(Pool::Dom, sizeof(Content)), m_owner.m_network, m_owner.m_fonts, static_cast<ContentClient&>(*this), runtime, url.clone(), screen, m_owner.m_documentId);
        m_content->m_embedder = &m_owner;
        m_content->m_visible = m_owner.m_visible;
        m_content->m_frameTree = m_owner.m_frameTree;
        m_content->m_frameDepth = m_owner.m_frameDepth + 1;
        m_content->m_frameId = m_id;
        m_content->m_touchEpoch = ++m_owner.m_frameTree->m_nextTouchEpoch;
        m_content->m_sandboxFlags = m_sandboxFlags;
        if (opaque) {
            m_content->m_opaqueOrigin = true;
            if (inheritBase && !(m_sandboxFlags & kSandboxOrigin) && m_owner.m_opaqueOrigin)
                m_content->m_opaqueOriginId = m_owner.m_opaqueOriginId;
            net::Url nullOrigin;
            net::Url::parse("about:blank", nullptr, nullOrigin);
            m_content->setOriginOverride(nullOrigin);
        }
        if (inheritBase)
            m_content->m_frameBase = m_owner.baseUrl().clone();
        if (!opaque && (inheritBase || url.scheme() == "blob"))
            m_content->setOriginOverride(origin);
        if (!m_content->begin(kind, charset, mime, initialWindow)) {
            if (initialWindow && !m_content->m_initialWindowContent) {
                destroyAt(initialWindow);
                memory::deallocate(Pool::Dom, initialWindow, sizeof(Content));
            }
            return false;
        }
        if (m_content->m_script && m_owner.m_script && m_owner.m_frameTree->m_script)
            m_content->m_script->configureFrame(*m_owner.m_script, *m_owner.m_frameTree->m_script, m_element, m_id);
        return true;
    }

    bool append(const u8* data, usize length)
    {
        usize& treeBytes = m_owner.m_frameTree->m_frameBytes;
        if (length > kMaximumFrameBytes - m_bytes || length > kMaximumFrameTreeBytes - treeBytes || !m_content->append(data, length))
            return false;
        m_bytes += length;
        treeBytes += length;
        return true;
    }

    void discard()
    {
        m_initialBlank = false;
        if (!m_content)
            return;
        destroyAt(m_content);
        memory::deallocate(Pool::Dom, m_content, sizeof(Content));
        m_content = nullptr;
        m_owner.m_frameTree->m_frameBytes -= m_bytes;
        m_bytes = 0;
    }

    void fail()
    {
        m_acceptBody = false;
        m_waitingResponse = false;
        m_committed = true;
        discard();
        m_owner.frameChanged(m_element);
        queueLoad();
    }

    void queueLoad()
    {
        if (m_detached || m_initialBlank || m_waitingResponse || m_navigationTimer.isValid() || m_loadTimer.isValid())
            return;
        m_loadTimer = m_owner.m_network.loop.schedule(0, &deliverLoad, this);
    }

    static void deliverLoad(void* opaque)
    {
        Frame& frame = *static_cast<Frame*>(opaque);
        frame.m_loadTimer = net::TimerId();
        frame.m_loading = false;
        Content& owner = frame.m_owner;
        if (owner.m_script && owner.isConnected(dom::asNode(frame.m_element)))
            owner.m_script->dispatchEvent(dom::asNode(frame.m_element), "load", false, false);
        owner.checkLoadEvent();
    }

    void onResourceRedirect(const net::Url& url, u16) override
    {
        if (!allowedNavigation(url)) {
            m_loader.cancel();
            fail();
        }
    }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        if (status == 204 || status == 205) {
            m_waitingResponse = false;
            m_loader.cancel();
            if (m_content && !m_initialBlank && m_content->m_windowLoaded)
                queueLoad();
            else if (!m_content || m_initialBlank)
                m_loading = false;
            m_owner.scheduleScriptTask();
            return;
        }
        if (!m_owner.canEmbed(url, headers)) {
            m_loader.cancel();
            fail();
            return;
        }
        net::MimeType mime;
        bool valid = net::MimeType::parse(headers.get("content-type"), mime);
        StringView type = valid ? mime.essence() : StringView();
        const bool xml = dom::isXmlMimeType(type);
        ContentKind kind = xml ? ContentKind::Xml : type == "text/plain" ? ContentKind::Text : ContentKind::Html;
        if ((!xml && !type.isEmpty() && type != "text/html" && type != "text/plain") || net::headerTokenContains(headers.get("content-disposition"), "attachment")) {
            m_loader.cancel();
            fail();
            return;
        }
        m_sandboxFlags |= responseSandboxFlags(headers);
        m_committed = true;
        m_waitingResponse = false;
        m_acceptBody = beginContent(url, kind, valid ? mime.parameter("charset") : StringView(), false, m_loader.responseOrigin(), xml ? type : StringView());
        if (m_acceptBody) {
            m_content->setReferrer(m_loader.requestReferrer());
            m_content->setReferrerPolicy(headers.get("referrer-policy"));
            m_content->setLastModified(headers.get("last-modified"));
            m_content->setServerTiming(headers);
        }
        if (!m_acceptBody) {
            m_loader.cancel();
            fail();
        }
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!m_acceptBody)
            return;
        if (!append(data, length)) {
            m_acceptBody = false;
            m_loader.cancel();
            fail();
        }
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted)
            return;
        if (!m_acceptBody || error != net::NetError::None) {
            fail();
            return;
        }
        m_acceptBody = false;
        m_content->finish();
    }

    u32 contentContextId() const override { return m_id; }
    u32 contentAllocateContext() override { return m_owner.m_frameTree->m_client.contentAllocateContext(); }
    u32 contentWindowGroup() const override { return m_owner.windowGroup(); }
    void contentReady(Content&) override { m_owner.frameChanged(m_element); }
    void contentLoadComplete(Content&) override { queueLoad(); }
    void contentInvalidated(Content& content) override
    {
        m_owner.m_scrollNeedsPaint |= content.m_scrollNeedsPaint;
        m_owner.frameChanged(m_element);
    }

    void contentNavigate(Content&, NavigationRequest&& request) override
    {
        if (m_detached || (m_sandboxFlags & kSandboxForms && request.post))
            return;
        m_attributeNavigation = false;
        m_pendingBlob = request.url.scheme() == "blob" ? m_owner.m_network.blobUrls.find(request.url) : Ref<net::BlobUrlEntry>();
        m_navigation = move(request);
        scheduleNavigation();
    }

    void contentReload(Content& content) override
    {
        if (content.m_frameBase.isValid()) {
            attributesChanged();
            return;
        }
        NavigationRequest request;
        request.url = content.url().clone();
        contentNavigate(content, move(request));
    }

    void contentCancelNavigation(Content&) override
    {
        m_owner.m_network.loop.cancel(m_navigationTimer);
        m_navigationTimer = {};
        m_loader.cancel();
        m_waitingResponse = false;
        m_acceptBody = false;
        m_attributeNavigation = false;
        m_pendingBlob.reset();
    }

    usize contentHistoryLength(const Content&) const override
    {
        return m_owner.m_frameTree->m_client.contentHistoryLength(*m_owner.m_frameTree);
    }

    void contentTraverse(Content&, i32) override {}
    void contentPushState(Content& content, const net::Url& url, bool) override { content.replaceUrl(url.clone()); }
    void contentScroll(Content& content, float x, float y) override
    {
        content.setScrollPosition(x, y);
        m_owner.frameChanged(m_element);
    }

    bool contentDialog(Content&, script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override
    {
        return !(m_sandboxFlags & kSandboxModals) && m_owner.m_client.contentDialog(m_owner, kind, message, defaultValue, result);
    }

    void contentTextInput(Content&, TextInputState&&) override {}

    Content& m_owner;
    dom::Element* m_element;
    u32 m_id;
    net::ResourceLoader m_loader;
    Vector<char, Pool::Dom> m_name;
    Content* m_content { nullptr };
    NavigationRequest m_navigation;
    Ref<net::BlobUrlEntry> m_pendingBlob;
    net::TimerId m_navigationTimer;
    net::TimerId m_loadTimer;
    usize m_bytes { 0 };
    bool m_loading { false };
    bool m_initialBlank { false };
    bool m_committed { false };
    bool m_waitingResponse { false };
    bool m_attributeNavigation { false };
    u16 m_sandboxFlags { 0 };
    bool m_acceptBody { false };
    bool m_detached { false };
};

Content::Frame* Content::frameFor(dom::Element* element) const
{
    for (Frame* frame : m_frames) {
        if (frame->element() == element)
            return frame;
    }
    return nullptr;
}

u32 Content::scriptFrameId(dom::Element* element)
{
    Frame* frame = frameFor(element);
    return frame ? frame->id() : 0;
}

u32 Content::scriptNamedChild(StringView name, u32 parent)
{
    if (parent != m_frameId) {
        if (parent == m_frameTree->m_frameId)
            return m_frameTree->scriptNamedChild(name, m_frameTree->m_frameId);
        auto* frame = m_frameTree->findFrame(parent);
        auto* active = frame ? frame->current(false) : nullptr;
        return active ? active->scriptNamedChild(name, parent) : 0;
    }
    if (name.isEmpty() || m_frames.isEmpty())
        return 0;
    auto* root = m_document.root();
    for (auto* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node) || !isHtmlElement(dom::asElement(node), LXB_TAG_IFRAME))
            continue;
        auto* element = dom::asElement(node);
        auto* frame = frameFor(element);
        if (!frame || frame->name() != name)
            continue;
        const auto* child = frame->current(false);
        if (dom::attribute(element, "name") == name || (child && sharesOrigin(*child)))
            return frame->id();
        break;
    }
    return 0;
}

Content::Frame* Content::findFrame(u32 id) const
{
    for (Frame* frame : m_frames) {
        if (frame->id() == id)
            return frame;
        if (Content* child = frame->current(false)) {
            if (Frame* found = child->findFrame(id))
                return found;
        }
    }
    return nullptr;
}

Content::Frame* Content::findNamedFrame(StringView name)
{
    for (auto* node = m_document.root(); node; node = dom::nextInTree(m_document.root(), node)) {
        if (!dom::isElement(node) || !isHtmlElement(dom::asElement(node), LXB_TAG_IFRAME))
            continue;
        Frame* frame = frameFor(dom::asElement(node));
        if (!frame)
            continue;
        if (frame->name() == name)
            return frame;
        if (Content* child = frame->current(false)) {
            if (Frame* result = child->findNamedFrame(name))
                return result;
        }
    }
    return nullptr;
}

Content* Content::contextInTree(u32 id, bool initialBlank)
{
    if (id == m_frameId)
        return this;
    auto* frame = findFrame(id);
    return frame ? frame->current(initialBlank) : nullptr;
}

u32 Content::namedContextInTree(StringView name)
{
    if (name == scriptWindowName(nullptr))
        return m_frameId;
    auto* frame = findNamedFrame(name);
    return frame ? frame->id() : ~0u;
}

bool Content::prepareToUnload()
{
    if (m_unloaded)
        return true;
    const bool ignoringWrites = m_ignoreDestructiveWrites;
    m_ignoreDestructiveWrites = true;
    if (m_runtime)
        m_runtime->enterTermination();
    const bool proceed = !m_script || m_script->dispatchWindowEvent("beforeunload");
    if (m_runtime)
        m_runtime->leaveTermination();
    m_ignoreDestructiveWrites = ignoringWrites;
    if (!proceed && scriptHasUserActivation() && !(m_sandboxFlags & kSandboxModals)) {
        Vector<char> result;
        if (!m_client.contentDialog(*this, script::DialogKind::Confirm, "Leave this page?", {}, result))
            return false;
    }
    Vector<u32, Pool::Dom> children;
    for (auto* frame : m_frames)
        children.push(frame->id());
    for (auto id : children) {
        auto* frame = findFrame(id);
        if (auto* child = frame ? frame->current(false) : nullptr) {
            if (!child->prepareToUnload())
                return false;
        }
    }
    return true;
}

void Content::unload()
{
    if (m_unloaded)
        return;
    m_unloaded = true;
    const bool ignoringWrites = m_ignoreDestructiveWrites;
    m_ignoreDestructiveWrites = true;
    if (m_runtime)
        m_runtime->enterTermination();
    if (m_script)
        m_script->dispatchWindowEvent("pagehide");
    setVisible(false);
    if (m_script)
        m_script->dispatchWindowEvent("unload");
    Vector<u32, Pool::Dom> children;
    for (auto* frame : m_frames)
        children.push(frame->id());
    for (auto id : children) {
        auto* frame = findFrame(id);
        if (auto* child = frame ? frame->current(false) : nullptr)
            child->unload();
    }
    if (m_runtime)
        m_runtime->leaveTermination();
    m_ignoreDestructiveWrites = ignoringWrites;
}

void Content::inheritWindow(Content& creator, u16 flags)
{
    m_sandboxFlags = flags;
    m_openerPolicy = creator.m_frameTree->m_openerPolicy;
    m_opaqueOrigin = creator.m_opaqueOrigin || (flags & kSandboxOrigin);
    m_opaqueOriginId = creator.m_opaqueOrigin && !(flags & kSandboxOrigin) ? creator.m_opaqueOriginId : 0;
    m_frameBase = creator.baseUrl().clone();
    setOriginOverride(creator.scriptOriginUrl());
    m_documentReferrerPolicy = creator.m_documentReferrerPolicy;
}

script::ScriptDocument* Content::scriptFrameWindow(u32 id, bool& attached)
{
    auto* context = m_frameTree->contextInTree(id, true);
    if (!context)
        context = m_frameTree->m_client.contentWindow(id);
    attached = context != nullptr;
    return context ? context->m_script : nullptr;
}

bool Content::scriptBroadcastActive() const
{
    if (!m_frameTree->m_client.contentBroadcastActive(*m_frameTree))
        return false;
    if (!m_embedder)
        return m_script != nullptr;
    Frame* frame = m_frameTree->findFrame(m_frameId);
    return frame && frame->current(false) == this;
}

bool Content::scriptFrameRelations(u32 id, u32& parent, Vector<u32, Pool::Script>& children) const
{
    auto* target = m_frameTree->contextInTree(id, true);
    if (!target)
        target = m_frameTree->m_client.contentWindow(id);
    if (!target)
        return false;
    parent = target->m_embedder ? target->m_embedder->m_frameId : target->m_frameId;
    auto* root = target->m_document.root();
    for (auto* node = root; node; node = dom::nextInTree(root, node)) {
        if (dom::isElement(node) && isHtmlElement(dom::asElement(node), LXB_TAG_IFRAME)) {
            if (const auto* child = target->frameFor(dom::asElement(node)))
                children.push(child->id());
        }
    }
    return true;
}

u32 Content::scriptOpener(u32 id, bool disown)
{
    return m_frameTree->m_client.contentOpener(id, disown);
}

void Content::scriptWindowAction(u32 id, u32 action)
{
    if (action == 0 && !scriptCanNavigateFrame(id))
        return;
    m_frameTree->m_client.contentWindowAction(id, action);
}

bool Content::sharesOrigin(const Content& other) const
{
    if (m_opaqueOrigin || other.m_opaqueOrigin)
        return m_opaqueOrigin && other.m_opaqueOrigin && m_opaqueOriginId && m_opaqueOriginId == other.m_opaqueOriginId;
    return net::isSameOrigin(scriptOriginUrl(), other.scriptOriginUrl());
}

bool Content::canNavigate(const Content* target, const Content* parent, bool userActivated) const
{
    if (target == this)
        return true;
    for (auto* ancestor = parent; ancestor; ancestor = ancestor->m_embedder) {
        if (ancestor == this)
            return true;
    }
    if (!target)
        return false;
    const bool sameOrigin = sharesOrigin(*target);
    if (!target->m_embedder) {
        if (target->m_frameTree != m_frameTree) {
            if (m_sandboxFlags & kSandboxOtherNavigation)
                return false;
            const auto opener = target->m_client.contentOpener(target->m_frameId, false);
            return sameOrigin || opener == m_frameId || opener == m_frameTree->m_frameId;
        }
        const auto flag = userActivated ? kSandboxTopNavigationWithActivation : kSandboxTopNavigation;
        return !(m_sandboxFlags & flag) && (sameOrigin || userActivated);
    }
    return sameOrigin && !(m_sandboxFlags & kSandboxOtherNavigation);
}

bool Content::navigateExisting(u32 id, const net::Url& url, bool replace, bool userActivated, StringView policy)
{
    if (url.scheme() == "javascript")
        return false;
    if (id != m_frameTree->m_frameId) {
        if (auto* frame = m_frameTree->findFrame(id))
            return canNavigate(frame->current(false), &frame->owner(), userActivated)
                && frame->navigateTo(*this, url, replace, userActivated, policy);
        auto* target = m_frameTree->m_client.contentWindow(id);
        if (!target || !canNavigate(target, target->m_embedder, userActivated))
            return false;
        if (auto* frame = target->m_frameTree->findFrame(id))
            return frame->navigateTo(*this, url, replace, userActivated, policy);
        NavigationRequest request;
        request.url = url.clone();
        request.initiator = scriptOriginUrl().clone();
        request.referrer = m_url.clone();
        request.referrerPolicy = net::parseReferrerPolicy(policy, m_documentReferrerPolicy);
        request.userActivated = userActivated;
        request.replace = replace;
        target->m_frameTree->m_client.contentNavigate(*target->m_frameTree, move(request));
        return true;
    }
    if (!canNavigate(m_frameTree, nullptr, userActivated))
        return false;
    NavigationRequest request;
    request.url = url.clone();
    request.initiator = scriptOriginUrl().clone();
    request.referrer = m_url.clone();
    request.referrerPolicy = net::parseReferrerPolicy(policy, m_documentReferrerPolicy);
    request.userActivated = userActivated;
    request.replace = replace;
    m_frameTree->m_client.contentNavigate(*m_frameTree, move(request));
    return true;
}

bool Content::scriptCanNavigateFrame(u32 id) const
{
    auto* target = m_frameTree->contextInTree(id, true);
    if (!target)
        target = m_frameTree->m_client.contentWindow(id);
    return target && canNavigate(target, target->m_embedder, scriptHasUserActivation());
}

bool Content::scriptNavigateFrame(u32 id, const net::Url& url, bool replace)
{
    return navigateExisting(id, url, replace, scriptHasUserActivation(), {});
}

bool Content::scriptOpenWindow(StringView target, const net::Url* url, u32& id, bool userActivated, StringView policy, script::ScriptHost* entry, bool noopener)
{
    auto& source = entry ? *static_cast<Content*>(entry) : *this;
    if (target.isEmpty())
        target = "_blank";
    const bool special = target.equalsIgnoringAsciiCase("_self") || target.equalsIgnoringAsciiCase("_parent") || target.equalsIgnoringAsciiCase("_top");
    if (special) {
        id = target.equalsIgnoringAsciiCase("_top") ? m_frameTree->m_frameId
            : target.equalsIgnoringAsciiCase("_parent") && m_embedder ? m_embedder->m_frameId : m_frameId;
    } else {
        id = noopener || target.equalsIgnoringAsciiCase("_blank") ? ~0u : m_frameTree->m_client.contentNamedWindow(target);
        if (id == ~0u) {
            if (source.m_sandboxFlags & kSandboxPopups)
                return false;
            return m_frameTree->m_client.contentOpenWindow(*this, target, url, id, true, noopener, policy);
        }
    }
    if (!url)
        return true;
    return source.navigateExisting(id, *url, false, userActivated, policy);
}

void Content::setServerTiming(const net::HeaderList& headers)
{
    m_serverTiming.clear();
    headers.forEachValue("server-timing", [&](StringView value) {
        if (!m_serverTiming.isEmpty())
            m_serverTiming.append(", ", 2);
        m_serverTiming.append(value.data(), value.length());
    });
}

void Content::setLastModified(StringView header)
{
    i64 seconds = 0;
    m_lastModified = net::parseHttpDate(header.trimmedAsciiWhitespace(), seconds) ? static_cast<double>(seconds) * 1000 : __builtin_nan("");
}

void Content::setReferrer(StringView value)
{
    m_referrer.clear();
    m_referrer.append(value.data(), value.length());
}

bool Content::scriptHasUserActivation() const
{
    return platform::monotonicMilliseconds() < m_userActivationUntil;
}

void Content::scriptNotifyUserActivation()
{
    const auto until = platform::monotonicMilliseconds() + 5000;
    for (auto* context = this; context; context = context->m_embedder)
        context->m_userActivationUntil = until;
    Vector<Content*> contexts;
    contexts.push(this);
    while (!contexts.isEmpty()) {
        auto* context = contexts.takeLast();
        for (auto* frame : context->m_frames) {
            if (auto* child = frame->current(false)) {
                if (!scriptOpaqueOrigin() && !child->scriptOpaqueOrigin() && net::isSameOrigin(scriptOriginUrl(), child->scriptOriginUrl()))
                    child->m_userActivationUntil = until;
                contexts.push(child);
            }
        }
    }
}

StringView Content::scriptWindowName(const StringView* value)
{
    if (m_embedder) {
        if (Frame* frame = m_frameTree->findFrame(m_frameId)) {
            if (value) frame->setName(*value);
            return frame->name();
        }
        return {};
    }
    return m_client.contentWindowName(value);
}

u16 Content::frameSandboxFlags(dom::Element* element) const
{
    if (!dom::hasAttribute(element, "sandbox"))
        return m_sandboxFlags;
    StringView tokens = dom::attribute(element, "sandbox");
    return parseSandboxFlags(tokens) | m_sandboxFlags;
}

u16 Content::responseSandboxFlags(const net::HeaderList& headers)
{
    u16 flags = 0;
    headers.forEachValue("content-security-policy", [&](StringView policy) {
        bool seen = false;
        for (usize offset = 0; offset < policy.length();) {
            usize end = offset;
            while (end < policy.length() && policy[end] != ';' && policy[end] != ',')
                ++end;
            const auto directive = policy.substring(offset, end - offset).trimmedAsciiWhitespace();
            usize nameEnd = 0;
            while (nameEnd < directive.length() && !isAsciiWhitespace(directive[nameEnd]))
                ++nameEnd;
            if (!seen && directive.substring(0, nameEnd).equalsIgnoringAsciiCase("sandbox")) {
                flags |= parseSandboxFlags(directive.substring(nameEnd));
                seen = true;
            }
            if (end < policy.length() && policy[end] == ',')
                seen = false;
            offset = end + 1;
        }
    });
    return flags;
}

u16 Content::parseSandboxFlags(StringView tokens)
{
    u16 flags = kSandboxOrigin | kSandboxScripts | kSandboxForms | kSandboxModals |
        kSandboxOtherNavigation | kSandboxTopNavigation | kSandboxTopNavigationWithActivation | kSandboxPopups | kSandboxPropagate;
    for (usize start = 0; start < tokens.length();) {
        while (start < tokens.length() && isAsciiWhitespace(tokens[start]))
            ++start;
        usize end = start;
        while (end < tokens.length() && !isAsciiWhitespace(tokens[end]))
            ++end;
        StringView token = tokens.substring(start, end - start);
        if (token.equalsIgnoringAsciiCase("allow-same-origin"))
            flags &= ~kSandboxOrigin;
        else if (token.equalsIgnoringAsciiCase("allow-scripts"))
            flags &= ~kSandboxScripts;
        else if (token.equalsIgnoringAsciiCase("allow-forms"))
            flags &= ~kSandboxForms;
        else if (token.equalsIgnoringAsciiCase("allow-modals"))
            flags &= ~kSandboxModals;
        else if (token.equalsIgnoringAsciiCase("allow-popups"))
            flags &= ~kSandboxPopups;
        else if (token.equalsIgnoringAsciiCase("allow-popups-to-escape-sandbox"))
            flags &= ~kSandboxPropagate;
        else if (token.equalsIgnoringAsciiCase("allow-top-navigation"))
            flags &= ~(kSandboxTopNavigation | kSandboxTopNavigationWithActivation);
        else if (token.equalsIgnoringAsciiCase("allow-top-navigation-by-user-activation"))
            flags &= ~kSandboxTopNavigationWithActivation;
        start = end;
    }
    return flags;
}

bool Content::scriptCrossSiteCookies() const
{
    const auto& top = scriptTopOrigin();
    for (const Content* document = this; document; document = document->m_embedder) {
        if (document->scriptOpaqueOrigin() || !net::isSameSite(document->scriptOriginUrl(), top))
            return true;
    }
    return false;
}

void Content::addFrame(dom::Element* element)
{
    if (m_unloaded || m_frameDepth >= kMaximumFrameDepth || m_frameTree->m_frameCount >= kMaximumFrames || frameFor(element))
        return;
    const auto id = m_frameTree->m_client.contentAllocateContext();
    if (!id)
        return;
    Frame* frame = constructAt<Frame>(memory::allocate(Pool::Dom, sizeof(Frame)), *this, element, id);
    m_frames.push(frame);
    ++m_frameTree->m_frameCount;
    frame->attributesChanged();
}

void Content::destroyFrame(Frame* frame)
{
    destroyAt(frame);
    memory::deallocate(Pool::Dom, frame, sizeof(Frame));
    --m_frameTree->m_frameCount;
}

void Content::pruneFrames()
{
    bool removed = false;
    for (usize index = m_frames.size(); index; --index) {
        Frame* frame = m_frames[index - 1];
        if (isConnected(dom::asNode(frame->element())))
            continue;
        m_frames.remove(index - 1);
        frame->detach();
        m_retiredFrames.push(frame);
        removed = true;
    }
    if (!removed)
        return;
    if (!m_frameReapTimer.isValid())
        m_frameReapTimer = m_network.loop.schedule(0, &reapFramesFired, this);
    scheduleScriptTask();
}

void Content::reapFrames()
{
    while (!m_retiredFrames.isEmpty()) {
        Frame* frame = m_retiredFrames.last();
        m_retiredFrames.pop();
        destroyFrame(frame);
    }
}

void Content::reapFramesFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    if (content.m_runtime && content.m_runtime->isRunning()) {
        content.m_frameReapTimer = content.m_network.loop.schedule(1, &reapFramesFired, &content);
        return;
    }
    content.m_frameReapTimer = net::TimerId();
    content.reapFrames();
}

bool Content::framesLoading() const
{
    for (Frame* frame : m_frames) {
        if (frame->loading())
            return true;
    }
    return false;
}

void Content::purgeSvgCache()
{
    m_paintCache.svg.clear();
    if (m_initialWindowContent)
        m_initialWindowContent->purgeSvgCache();
    for (auto* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->purgeSvgCache();
    }
}

void Content::invalidatePaint(dom::Element* element)
{
    auto* data = element ? dom::data(element) : nullptr;
    if (data && data->box)
        static_cast<layout::Box*>(data->box)->invalidatePaint();
    else
        m_paintCache.clear();
}

void Content::frameChanged(dom::Element* element)
{
    invalidatePaint(element);
    m_needsPaint = true;
    if (hasLayout())
        invalidate(kScriptInvalidationDelay);
}

void Content::paintFrame(dom::Element* element, paint::DisplayList& list, const paint::Rect& rect) const
{
    if (Frame* frame = frameFor(element))
        frame->paint(list, rect);
}

bool Content::canEmbed(const net::Url& url, const net::HeaderList& headers) const
{
    for (usize index = 0; index < headers.size(); ++index) {
        StringView name = headers.name(index);
        StringView value = headers.value(index).trimmedAsciiWhitespace();
        if (name.equalsIgnoringAsciiCase("x-frame-options")) {
            if (value.equalsIgnoringAsciiCase("deny"))
                return false;
            if (!value.equalsIgnoringAsciiCase("sameorigin"))
                return false;
            for (const Content* ancestor = this; ancestor; ancestor = ancestor->m_embedder) {
                if (ancestor->scriptOpaqueOrigin() || !net::isSameOrigin(ancestor->scriptOriginUrl(), url))
                    return false;
            }
        } else if (name.equalsIgnoringAsciiCase("content-security-policy")) {
            usize offset = 0;
            while (offset < value.length()) {
                usize end = offset;
                while (end < value.length() && value[end] != ';' && value[end] != ',')
                    ++end;
                StringView directive = value.substring(offset, end - offset).trimmedAsciiWhitespace();
                offset = end + 1;
                usize split = 0;
                while (split < directive.length() && !isAsciiWhitespace(directive[split]))
                    ++split;
                if (!directive.substring(0, split).equalsIgnoringAsciiCase("frame-ancestors"))
                    continue;
                for (const Content* ancestor = this; ancestor; ancestor = ancestor->m_embedder) {
                    bool matched = false;
                    for (usize cursor = split; cursor < directive.length() && !matched;) {
                        while (cursor < directive.length() && isAsciiWhitespace(directive[cursor]))
                            ++cursor;
                        usize tokenEnd = cursor;
                        while (tokenEnd < directive.length() && !isAsciiWhitespace(directive[tokenEnd]))
                            ++tokenEnd;
                        StringView token = directive.substring(cursor, tokenEnd - cursor);
                        cursor = tokenEnd;
                        if (token.isEmpty() || ancestor->scriptOpaqueOrigin())
                            continue;
                        if (token == "*" || (token.equalsIgnoringAsciiCase("'self'") && net::isSameOrigin(ancestor->scriptOriginUrl(), url))) {
                            matched = true;
                        } else {
                            net::Url allowed;
                            if (net::Url::parse(token, nullptr, allowed) && allowed.pathname() == "/" && net::isSameOrigin(allowed, ancestor->scriptOriginUrl()))
                                matched = true;
                        }
                    }
                    if (!matched)
                        return false;
                }
            }
        }
    }
    return true;
}

Content::Content(net::NetworkContext& network, text::FontContext& fonts, ContentClient& client, script::ScriptRuntime* runtime, net::Url url, const Screen& screen, u32 documentId, bool compositeFixed)
    : m_network(network)
    , m_fonts(fonts)
    , m_client(client)
    , m_runtime(runtime)
    , m_url(move(url))
    , m_document(m_atoms)
    , m_resolver(m_atoms)
    , m_layout(fonts)
    , m_arena(Pool::Style, 4 * 1024)
    , m_screen(screen)
    , m_documentId(documentId)
    , m_traceNavigation(platform::trace::navigation())
    , m_compositeFixed(compositeFixed)
{
    m_layout.context().setReplacedContent(this);
    m_layout.context().setSelector(this);
    m_resolver.setIndependentAnimation([](const void* cache, const dom::Element* element) {
        return static_cast<const paint::PaintCache*>(cache)->animatesIndependently(element);
    }, &m_paintCache);
}

Content::~Content()
{
    if (m_frameTree && m_frameTree != this && m_frameTree->m_focusedFrame == this)
        m_frameTree->m_focusedFrame = nullptr;
    if (m_canvasGlyphs) {
        destroyAt(m_canvasGlyphs);
        memory::deallocate(Pool::Font, m_canvasGlyphs, sizeof(text::GlyphCache));
    }
    m_network.loop.cancel(m_invalidationTimer);
    m_network.loop.cancel(m_cssAnimationTimer);
    m_network.loop.cancel(m_scriptTimer);
    m_network.loop.cancel(m_frameReapTimer);
    m_network.loop.cancel(m_touchMomentum.timer);
    m_network.loop.cancel(m_scrollAnimationTimer);
    reapFrames();
    while (!m_frames.isEmpty()) {
        Frame* frame = m_frames.last();
        m_frames.pop();
        destroyFrame(frame);
    }
    while (!m_scriptLoads.isEmpty())
        destroyScriptLoad(m_scriptLoads.last());
    if (m_script) {
        destroyAt(m_script);
        memory::deallocate(Pool::Script, m_script, sizeof(script::ScriptDocument));
        m_script = nullptr;
    }
    if (m_initialWindowContent) {
        const auto pool = m_initialWindowContent->m_embedder ? Pool::Dom : Pool::Base;
        destroyAt(m_initialWindowContent);
        memory::deallocate(pool, m_initialWindowContent, sizeof(Content));
    }
    m_paintCache.clear();
    m_layout.clear();
    m_displayList.reset();
    m_fonts.removeSelector(this);
    for (MediaPlayer& player : m_mediaPlayers)
        destroyMediaPlayer(player);
    m_webFonts.clear();
    for (ScriptFont* font : m_scriptFonts) {
        destroyAt(font);
        memory::deallocate(Pool::Font, font, sizeof(ScriptFont));
    }
    for (FontLoad* load : m_fontLoads) {
        destroyAt(load);
        memory::deallocate(Pool::Font, load, sizeof(FontLoad));
    }
    for (Sheet* sheet : m_allSheets)
        destroySheet(sheet);
    for (css::StyleSheet* sheet : m_retiredSheets)
        css::destroyStyleSheet(sheet);
    for (ConstructedSheet& sheet : m_constructedSheets)
        css::destroyStyleSheet(sheet.sheet);
    for (ImageLoad* load : m_imageLoads) {
        destroyAt(load);
        memory::deallocate(Pool::Image, load, sizeof(ImageLoad));
    }
}

void Content::destroySheet(Sheet* sheet)
{
    destroyAt(sheet);
    memory::deallocate(Pool::Style, sheet, sizeof(Sheet));
}

bool Content::begin(ContentKind kind, StringView charset, StringView mime, Content* initialWindow)
{
    if (!m_embedder)
        m_frameId = m_client.contentContextId();
    m_kind = kind;
    if (m_opaqueOrigin && !m_opaqueOriginId && m_runtime)
        m_opaqueOriginId = m_runtime->allocateOpaqueOrigin();
    m_animationFrameTime = m_navigationTiming.start / 1000.0;
    m_mime.clear();
    m_mime.append(mime.data(), mime.length());
    if (kind == ContentKind::Image)
        m_documentImage = image::Image::create();
    m_charset.clear();
    m_charset.append(charset.data(), charset.length());
    bool realm = m_runtime && m_runtime->raw() && (kind == ContentKind::Html || kind == ContentKind::Xml || m_embedder);
    bool scripting = realm && kind == ContentKind::Html && scriptAllowsAuthorCode();
    m_document.setScripting(scripting);
    const auto encoding = StringView(m_charset.data(), m_charset.size());
    if (kind == ContentKind::Xml ? !m_document.beginXml(encoding) : !m_document.begin(encoding, "windows-1252"))
        return false;
    if (kind == ContentKind::Text && !m_document.append(reinterpret_cast<const u8*>(kTextPrefix), sizeof(kTextPrefix) - 1))
        return false;
    if (realm && initialWindow && initialWindow->m_script) {
        auto& previous = *initialWindow;
        previous.m_unloaded = true;
        previous.m_network.loop.cancel(previous.m_invalidationTimer);
        previous.m_network.loop.cancel(previous.m_cssAnimationTimer);
        previous.m_network.loop.cancel(previous.m_scriptTimer);
        previous.m_network.loop.cancel(previous.m_frameReapTimer);
        previous.m_network.loop.cancel(previous.m_scrollAnimationTimer);
        previous.stopTouchMomentum();
        previous.reapFrames();
        while (!previous.m_frames.isEmpty()) {
            auto* frame = previous.m_frames.last();
            previous.m_frames.pop();
            frame->detach();
            previous.destroyFrame(frame);
        }
        while (!previous.m_scriptLoads.isEmpty())
            previous.destroyScriptLoad(previous.m_scriptLoads.last());
        for (auto* sheet : previous.m_allSheets)
            previous.detachSheet(*sheet);
        for (auto* load : previous.m_imageLoads)
            load->loader.cancel();
        for (auto* load : previous.m_fontLoads)
            load->loader.cancel();
        previous.m_webFonts.clear();
        previous.m_scriptFontChanges.clear();
        m_scriptFonts = move(previous.m_scriptFonts);
        m_scriptFontId = previous.m_scriptFontId;
        for (ScriptFont* font : m_scriptFonts) {
            if (font->status == ScriptFontStatus::Loading) {
                font->status = ScriptFontStatus::Unloaded;
                font->load = nullptr;
            }
            previous.m_fontDecodedBytes -= font->decodedBytes;
            m_fontDecodedBytes += font->decodedBytes;
        }
        m_initialWindowContent = initialWindow;
        m_script = initialWindow->m_script;
        initialWindow->m_script = nullptr;
        initialWindow->m_visible = false;
        initialWindow->m_unloaded = true;
        m_script->replaceHost(*this);
    } else if (realm) {
        script::ScriptHost& host = *this;
        m_script = constructAt<script::ScriptDocument>(memory::allocate(Pool::Script, sizeof(script::ScriptDocument)), *m_runtime, host);
        if (!m_script->isValid()) {
            destroyAt(m_script);
            memory::deallocate(Pool::Script, m_script, sizeof(script::ScriptDocument));
            m_script = nullptr;
            m_document.setScripting(false);
        }
    }
    if (scripting && m_script) {
        if (m_miniAppBridge)
            m_script->installMiniAppBridge();
        m_streamingScripts = true;
        m_document.pauseForScripts();
    }
    return true;
}

bool Content::append(const u8* data, usize length)
{
    if (m_replacedNetworkMarkup)
        return true;
    platform::trace::Scope timing("html.append", m_traceNavigation, m_url.hostname());
    if (m_kind == ContentKind::Image)
        return m_documentImage && m_documentImage->append(data, length);
    return m_document.append(data, length) && (!m_streamingScripts || advanceParser());
}

void Content::finish()
{
    if (m_replacedNetworkMarkup)
        return;
    platform::trace::Scope timing("html.finish", m_traceNavigation, m_url.hostname(), true);
    if (!m_document.finish())
        return;
    if (m_streamingScripts) {
        advanceParser();
        return;
    }
    m_parsed = true;
    if (m_kind == ContentKind::Html || m_kind == ContentKind::Xml)
        discover();
    if (m_kind == ContentKind::Xml && m_script)
        m_script->dispatchWindowEvent("matterhorn:interactive");
    if (isReady())
        m_client.contentReady(*this);
    scheduleScriptTask();
    if (!m_script)
        checkLoadEvent();
}

void Content::finishImage(bool complete)
{
    if (m_kind != ContentKind::Image || !m_documentImage)
        return;
    m_documentImage->finish(complete);
    constexpr StringView markup = "<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'>"
        "<body style='margin:0;background:#0e0e0e'><img style='display:block;margin:auto' alt='Image could not be decoded'>";
    if (!m_document.append(reinterpret_cast<const u8*>(markup.data()), markup.length()) || !m_document.finish())
        return;
    auto* root = m_document.documentElement();
    dom::Element* image = nullptr;
    for (auto* node = dom::asNode(root); node; node = dom::nextInTree(dom::asNode(root), node)) {
        if (dom::isElement(node) && isHtmlElement(dom::asElement(node), LXB_TAG_IMG)) {
            image = dom::asElement(node);
            break;
        }
    }
    if (!image)
        return;
    m_elementImages.set(image, m_documentImage.get());
    m_parsed = true;
    m_client.contentReady(*this);
    checkLoadEvent();
}

bool Content::parserBlockedByStyles()
{
    const auto environment = mediaEnvironment();
    for (const Sheet* sheet : m_allSheets) {
        if (sheet->done || sheet->preload)
            continue;
        bool applies = true;
        for (const Sheet* ancestor = sheet; ancestor; ancestor = ancestor->parent) {
            if (ancestor->detached || ancestor->disabled || (ancestor->node && (!isConnected(ancestor->node)
                    || (dom::isElement(ancestor->node) && dom::hasAttribute(dom::asElement(ancestor->node), "disabled"))))
                || !css::evaluateMediaQueryList(ancestor->media, environment)) {
                applies = false;
                break;
            }
        }
        if (applies)
            return true;
    }
    return false;
}

bool Content::advanceParser(usize leave, bool writing)
{
    if (m_parsed)
        return true;
    for (;;) {
        if (m_parserBlocked) {
            ScriptLoad* blocking = nullptr;
            for (ScriptLoad* load : m_scriptLoads) {
                if (load->element == m_parserBlocked && load->queue == ScriptQueue::Parser) {
                    blocking = load;
                    break;
                }
            }
            if (blocking && (!blocking->done || parserBlockedByStyles()))
                return true;
            m_parserBlocked = nullptr;
            if (blocking) {
                auto* element = blocking->element;
                const bool accepted = blocking->accepted;
                const bool external = blocking->external;
                auto body = move(blocking->body);
                auto prepared = move(blocking->prepared);
                auto url = move(blocking->finalUrl);
                destroyScriptLoad(blocking);
                if (accepted) {
                    const usize previousLeave = m_parserInsertionLeave;
                    const bool previousDefined = m_parserInsertionDefined;
                    m_parserInsertionLeave = m_document.pendingMarkup();
                    m_parserInsertionDefined = true;
                    ++m_parserScriptDepth;
                    executeScript(element, prepared.get(), StringView(body.data(), body.size()), url.href());
                    --m_parserScriptDepth;
                    m_parserInsertionLeave = previousLeave;
                    m_parserInsertionDefined = previousDefined;
                }
                if (external)
                    m_script->dispatchEvent(dom::asNode(element), accepted ? "load" : "error", false, false);
                continue;
            }
        }
        if (writing && m_document.pendingMarkup() <= leave)
            return true;
        if (!m_document.pumpParser(leave, !writing))
            return false;
        auto elements = m_document.takeParserElements();
        if (!elements.isEmpty()) {
            for (auto* element : elements)
                m_script->parserInserted(element);
            continue;
        }
        if (auto* script = m_document.pausedScript()) {
            discoverThrough(script);
            m_parserBlocked = script;
            continue;
        }
        if (m_document.parserEnded()) {
            m_parsed = true;
            discoverThrough(nullptr);
            m_discoveredParserElements.clear();
            m_navigationTiming.interactive = platform::monotonicMicroseconds();
            m_script->dispatchWindowEvent("matterhorn:interactive");
            if (isReady())
                m_client.contentReady(*this);
            scheduleScriptTask();
        }
        return true;
    }
}

bool Content::scriptWriteMarkup(StringView markup)
{
    if (m_ignoreDestructiveWrites)
        return true;
    if (!m_parserInsertionDefined && !m_scriptCreatedParser)
        return false;
    const usize leave = m_parserInsertionDefined ? m_parserInsertionLeave : 0;
    return m_document.insertMarkup(markup, leave) && advanceParser(leave, true);
}

int Content::scriptOpenMarkup(const script::ScriptHost& entry)
{
    if (m_kind != ContentKind::Html)
        return -1;
    if (m_parserScriptDepth || m_ignoreDestructiveWrites)
        return 0;
    m_client.contentCancelNavigation(*this);
    m_initialWindow = false;
    m_replacedNetworkMarkup = true;
    if (!m_document.restartHtmlParser())
        return -1;
    stopTouchMomentum();
    m_touchPan = {};
    m_touchEpoch = ++m_frameTree->m_nextTouchEpoch;
    for (usize index = 0; index < m_frameTree->m_touchRoutes.size();) {
        if (this == m_frameTree || m_frameTree->m_touchRoutes[index].frameId == m_frameId)
            m_frameTree->m_touchRoutes.remove(index);
        else
            ++index;
    }
    m_frameTree->updatePinch(TouchPhase::Cancel);
    if (m_frameTree->m_touchRoutes.isEmpty())
        m_frameTree->m_touchHadMultiple = false;
    m_network.loop.cancel(m_scrollAnimationTimer);
    m_scrollAnimationTimer = {};
    m_scrollAnimations.clear();
    m_pendingScrollEvents.clear();
    m_pendingScrollEnds.clear();
    if (&entry != this && entry.scriptUrl().href() != "about:srcdoc") {
        net::Url inherited;
        if (net::Url::parse(entry.scriptUrl().withoutFragment(), nullptr, inherited)) {
            m_frameBase = inherited.href() == "about:blank" ? entry.scriptBaseUrl().clone() : net::Url {};
            m_url = inherited.clone();
            m_client.contentPushState(*this, inherited, true);
        }
    }
    if (m_focusedControl)
        scriptFocus(m_focusedControl, false);
    while (!m_scriptLoads.isEmpty())
        destroyScriptLoad(m_scriptLoads.last());
    for (Sheet* sheet : m_allSheets) {
        sheet->detached = true;
        if (!sheet->done) {
            sheet->loader.cancel();
            sheet->done = true;
        }
    }
    m_pendingSheets = 0;
    m_elementEvents.clear();
    m_imageTimings.clear();
    m_sheets.clear();
    m_preferredStyleSet.clear();
    m_discoveredParserElements.clear();
    m_parserBlocked = nullptr;
    m_base = {};
    m_titleSeen = false;
    m_title.clear();
    m_navigationTiming.interactive = 0;
    m_parsed = false;
    m_contentLoaded = false;
    m_windowLoaded = false;
    m_scriptCreatedParser = true;
    m_streamingScripts = true;
    scriptMutated(nullptr, script::Mutation::Document);
    return 1;
}

bool Content::scriptCloseMarkup()
{
    if (!m_scriptCreatedParser)
        return true;
    m_scriptCreatedParser = false;
    return m_document.finish() && advanceParser();
}

void Content::collectText(dom::Node* node, Vector<char, Pool::Dom>& output) const
{
    for (dom::Node* child = node->first_child; child; child = child->next) {
        if (child->type == LXB_DOM_NODE_TYPE_TEXT || child->type == LXB_DOM_NODE_TYPE_CDATA_SECTION) {
            const lxb_dom_character_data_t* text = reinterpret_cast<const lxb_dom_character_data_t*>(child);
            output.append(reinterpret_cast<const char*>(text->data.data), text->data.length);
        } else if (child->type == LXB_DOM_NODE_TYPE_ELEMENT) {
            collectText(child, output);
        }
    }
}

void Content::discover()
{
    refreshXmlSheets();
    Vector<dom::Node*> pending;
    if (dom::Element* root = m_document.documentElement())
        pending.push(dom::asNode(root));
    while (!pending.isEmpty()) {
        dom::Node* node = pending.last();
        pending.pop();
        if (dom::isElement(node))
            discoverElement(dom::asElement(node), false);
        for (dom::Node* child = node->last_child; child; child = child->prev)
            pending.push(child);
        if (dom::isElement(node)) {
            if (dom::Node* shadow = dom::shadowRoot(dom::asElement(node)))
                pending.push(shadow);
        }
    }
}

void Content::discoverThrough(dom::Element* script)
{
    Vector<dom::Node*> pending;
    if (auto* root = m_document.documentElement())
        pending.push(dom::asNode(root));
    while (!pending.isEmpty()) {
        auto* node = pending.takeLast();
        if (dom::isElement(node)) {
            auto* element = dom::asElement(node);
            const auto* data = dom::data(element);
            if (!data || data->tag.isNull())
                m_document.refreshElement(element);
            if (element == script) {
                m_discoveredParserElements.set(element, true);
                prepareScript(element, true);
                break;
            }
            if (dom::tagId(element) != LXB_TAG_SCRIPT && m_discoveredParserElements.add(element, true).isNew)
                discoverElement(element, false);
            if (auto* shadow = dom::shadowRoot(element))
                pending.push(shadow);
        }
        for (auto* child = node->last_child; child; child = child->prev)
            pending.push(child);
    }
}

void Content::discoverElement(dom::Element* element, bool dynamic)
{
    if (dom::tagId(element) == LXB_TAG_STYLE && (dom::isHtml(element) || element->node.ns == LXB_NS_SVG)) {
        addInlineSheet(element);
        return;
    }
    if (dom::tagId(element) == LXB_TAG_SCRIPT && (dom::isHtml(element) || element->node.ns == LXB_NS_SVG)) {
        prepareScript(element, !dynamic);
        return;
    }
    if (isSvgImage(element)) {
        addImage(element);
        return;
    }
    if (!dom::isHtml(element))
        return;
    switch (dom::tagId(element)) {
    case LXB_TAG_IFRAME:
        addFrame(element);
        break;
    case LXB_TAG_LINK:
        addLinkedSheet(element);
        preloadModule(element);
        break;
    case LXB_TAG_IMG:
        addImage(element);
        break;
    case LXB_TAG_INPUT:
        if (dom::attribute(element, "type").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("image"))
            addImage(element);
        break;
    case LXB_TAG_TITLE: {
        if (dom::shadowHost(dom::treeRoot(dom::asNode(element))))
            break;
        if (dynamic) {
            dom::Element* root = m_document.documentElement();
            dom::Element* first = root;
            while (first && !isHtmlElement(first, LXB_TAG_TITLE))
                first = nextElementInTree(first, root);
            if (first != element)
                break;
            m_title.clear();
        } else if (m_titleSeen) {
            break;
        }
        m_titleSeen = true;
        Vector<char, Pool::Dom> raw;
        collectText(dom::asNode(element), raw);
        bool pendingSpace = false;
        for (char c : raw) {
            if (isAsciiWhitespace(c)) {
                pendingSpace = !m_title.isEmpty();
                continue;
            }
            if (pendingSpace)
                m_title.push(' ');
            pendingSpace = false;
            m_title.push(c);
        }
        break;
    }
    case LXB_TAG_BASE: {
        if (dom::shadowHost(dom::treeRoot(dom::asNode(element))) || m_base.isValid() || !dom::hasAttribute(element, "href"))
            break;
        net::Url parsed;
        if (net::Url::parse(dom::attribute(element, "href").trimmedAsciiWhitespace(), &m_url, parsed) && parsed.scheme() != StringView("data") && parsed.scheme() != StringView("javascript")) {
            m_base = move(parsed);
            m_styleInputsDirty = true;
        }
        break;
    }
    case LXB_TAG_META:
        if (!dom::shadowHost(dom::treeRoot(dom::asNode(element)))) {
            const auto name = dom::attribute(element, "name").trimmedAsciiWhitespace();
            if (name.equalsIgnoringAsciiCase("viewport")) {
                m_viewport = ViewportDescription {};
                parseViewportContent(dom::attribute(element, "content"), m_viewport);
                m_styleInputsDirty = true;
            } else if (name.equalsIgnoringAsciiCase("referrer")) {
                setReferrerPolicy(dom::attribute(element, "content"));
            } else if (name.equalsIgnoringAsciiCase("color-scheme")) {
                layoutChanged();
                m_needsPaint = true;
            }
        }
        break;
    default:
        break;
    }
}

const css::MediaQueryList* Content::parseMedia(StringView text)
{
    StringView trimmed = text.trimmedAsciiWhitespace();
    if (trimmed.isEmpty())
        return nullptr;
    char* copy = static_cast<char*>(m_arena.allocate(trimmed.length(), 1));
    memcpy(copy, trimmed.data(), trimmed.length());
    StringView source(copy, trimmed.length());
    css::TokenList tokens;
    css::tokenize(source, m_arena, tokens);
    return css::parseMediaQueryList(tokens, source, css::TokenRange { 0, static_cast<u32>(tokens.size()) }, m_arena);
}

Content::Sheet* Content::sheetFor(dom::Node* node) const
{
    for (Sheet* sheet : m_sheets) {
        if (sheet->node == node && !sheet->detached)
            return sheet;
    }
    return nullptr;
}

Content::Sheet* Content::createSheet(Sheet* parent, const css::MediaQueryList* media, Atom layer, dom::Node* owner)
{
    if (m_allSheets.size() >= kMaximumSheets)
        return nullptr;
    Sheet* sheet = constructAt<Sheet>(memory::allocate(Pool::Style, sizeof(Sheet)), *this, parent, media, layer, owner);
    m_allSheets.push(sheet);
    m_styleInputsDirty = true;
    if (parent)
        parent->imports.push(sheet);
    else
        m_sheets.push(sheet);
    return sheet;
}

void Content::parseSheet(Sheet& sheet, StringView text)
{
    if (text.length() >= 3 && static_cast<u8>(text[0]) == 0xef && static_cast<u8>(text[1]) == 0xbb && static_cast<u8>(text[2]) == 0xbf)
        text = text.substring(3);
    css::StyleSheetParseOptions options { m_atoms };
    options.quirks = m_document.quirks();
    options.baseUrl = sheet.finalUrl.href();
    if (sheet.sheet)
        m_retiredSheets.push(sheet.sheet);
    for (Sheet* imported : sheet.imports)
        imported->detached = true;
    sheet.imports.clear();
    sheet.sheet = css::parseStyleSheet(text, options);
    m_styleInputsDirty = true;
    startImports(sheet);
}

void Content::detachSheet(Sheet& sheet)
{
    sheet.detached = true;
    m_styleInputsDirty = true;
    if (!sheet.done) {
        sheet.loader.cancel();
        sheet.done = true;
        --m_pendingSheets;
    }
    for (auto* child : sheet.imports)
        detachSheet(*child);
}

void Content::refreshXmlSheets()
{
    if (m_kind != ContentKind::Xml)
        return;
    for (auto* sheet : m_sheets) {
        if (sheet->node && sheet->node->type == LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION && sheet->node->parent != m_document.root())
            detachSheet(*sheet);
    }
    for (auto* node = m_document.root()->first_child; node; node = node->next) {
        if (node->type != LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION)
            continue;
        const auto* instruction = lxb_dom_interface_processing_instruction(node);
        if (StringView(reinterpret_cast<const char*>(instruction->target.data), instruction->target.length) != "xml-stylesheet")
            continue;
        const auto data = StringView(reinterpret_cast<const char*>(instruction->char_data.data.data), instruction->char_data.data.length);
        auto* previous = sheetFor(node);
        if (previous && StringView(previous->instructionData.data(), previous->instructionData.size()) == data)
            continue;
        if (previous)
            detachSheet(*previous);
        Vector<dom::XmlPseudoAttribute> attributes;
        if (!dom::parseXmlPseudoAttributes(data, attributes))
            continue;
        auto attribute = [&](StringView name) -> StringView {
            for (const auto& item : attributes) {
                if (StringView(item.name.data(), item.name.size()) == name)
                    return StringView(item.value.data(), item.value.size());
            }
            return {};
        };
        const auto type = attribute("type");
        const auto href = attribute("href");
        const auto alternate = attribute("alternate");
        const auto title = attribute("title");
        if ((!type.isEmpty() && type != "text/css") || href.isEmpty() || href.startsWith("#") || (alternate != "" && alternate != "yes" && alternate != "no")
            || (alternate == "yes" && title.isEmpty()))
            continue;
        net::Url url;
        if (!net::Url::parse(href, &baseUrl(), url))
            continue;
        auto* sheet = createSheet(nullptr, parseMedia(attribute("media")), Atom(), node);
        if (!sheet)
            continue;
        sheet->instructionData.append(data.data(), data.length());
        const auto encoding = attribute("charset");
        if (!encoding.isEmpty()) {
            sheet->charset.clear();
            sheet->charset.append(encoding.data(), encoding.length());
        }
        sheet->disabled = alternate == "yes";
        sheet->title.append(title.data(), title.length());
        if (!sheet->disabled && m_preferredStyleSet.isEmpty())
            m_preferredStyleSet.append(title.data(), title.length());
        sheet->requestedUrl = url.clone();
        net::LoadOptions options;
        options.traceNavigation = m_traceNavigation;
        options.destination = net::RequestDestination::Style;
        options.mode = net::RequestMode::NoCors;
        options.siteForCookies = &scriptTopOrigin();
        options.crossSiteCookies = scriptCrossSiteCookies();
        options.initiator = &scriptOriginUrl();
        options.referrer = &m_url;
        options.referrerPolicy = m_documentReferrerPolicy;
        if (scriptOpaqueOrigin())
            options.credentials = net::CredentialsMode::Omit;
        ++m_pendingSheets;
        if (!sheet->loader.start(url, options)) {
            sheet->done = true;
            --m_pendingSheets;
        }
    }
}

void Content::addInlineSheet(dom::Element* element)
{
    if (dom::isHtml(element) && dom::hasAttribute(element, "type")) {
        StringView type = dom::attribute(element, "type").trimmedAsciiWhitespace();
        if (!type.isEmpty() && !type.equalsIgnoringAsciiCase("text/css"))
            return;
    }
    Vector<char, Pool::Dom> text;
    collectText(dom::asNode(element), text);
    Sheet* sheet = sheetFor(element);
    if (!sheet)
        sheet = createSheet(nullptr, parseMedia(dom::attribute(element, "media")), Atom(), dom::asNode(element));
    if (!sheet)
        return;
    sheet->finalUrl = baseUrl().clone();
    sheet->accepted = true;
    sheet->done = true;
    sheet->media = parseMedia(dom::attribute(element, "media"));
    sheet->body.clear();
    sheet->body.append(reinterpret_cast<const u8*>(text.data()), text.size());
    parseSheet(*sheet, StringView(reinterpret_cast<const char*>(sheet->body.data()), sheet->body.size()));
}

void Content::scriptAdoptStyleSheets(const u32* ids, const StringView* sources, dom::Node* const* scopes, usize count)
{
    bool unchanged = count == m_adoptedSheets.size();
    for (usize index = 0; index < count && unchanged; ++index) {
        unchanged = m_adoptedSheets[index].id == ids[index] && m_adoptedSheets[index].scope == scopes[index];
        for (usize position = 0; position < m_constructedSheets.size() && unchanged; ++position) {
            const ConstructedSheet& sheet = m_constructedSheets[position];
            unchanged = sheet.id != ids[index] || StringView(sheet.source.data(), sheet.source.size()) == sources[index];
        }
    }
    if (unchanged)
        return;
    Vector<ConstructedSheet, Pool::Style> next;
    css::StyleSheetParseOptions options { m_atoms };
    options.quirks = m_document.quirks();
    for (usize index = 0; index < count; ++index) {
        bool found = false;
        for (const ConstructedSheet& sheet : next)
            found = found || sheet.id == ids[index];
        if (found)
            continue;
        ConstructedSheet* previous = nullptr;
        for (ConstructedSheet& sheet : m_constructedSheets) {
            if (sheet.id == ids[index]) {
                previous = &sheet;
                break;
            }
        }
        ConstructedSheet sheet { ids[index], nullptr, {} };
        if (previous && StringView(previous->source.data(), previous->source.size()) == sources[index]) {
            sheet.sheet = previous->sheet;
            previous->sheet = nullptr;
            sheet.source = move(previous->source);
        } else {
            sheet.source.append(sources[index].data(), sources[index].length());
            sheet.sheet = css::parseStyleSheet(sources[index], options);
        }
        next.push(move(sheet));
    }
    for (ConstructedSheet& sheet : m_constructedSheets) {
        if (sheet.sheet)
            m_retiredSheets.push(sheet.sheet);
    }
    m_constructedSheets = move(next);
    m_adoptedSheets.clear();
    for (usize index = 0; index < count; ++index)
        m_adoptedSheets.push({ ids[index], scopes[index] });
    scriptMutated(nullptr, script::Mutation::Document);
}

u32 Content::scriptSheetState(dom::Node* node, bool* disabled, bool write)
{
    refreshXmlSheets();
    auto* sheet = sheetFor(node);
    if (!sheet || !sheet->done || !sheet->accepted)
        return 0;
    if (disabled) {
        if (write) {
            sheet->disabled = *disabled;
            sheet->explicitlyEnabled = !*disabled;
            layoutChanged();
            invalidate(kScriptInvalidationDelay);
        } else *disabled = sheet->disabled;
    }
    return sheet->id;
}

int Content::scriptStyleSheet(dom::Node* node, bool write, StringView text, Vector<char>& output)
{
    refreshXmlSheets();
    Sheet* sheet = sheetFor(node);
    if (!sheet || !sheet->done || !sheet->accepted || !sheet->sheet)
        return 0;
    if (!sheet->originClean)
        return -1;
    if (write) {
        sheet->body.clear();
        sheet->body.append(reinterpret_cast<const u8*>(text.data()), text.length());
        parseSheet(*sheet, StringView(reinterpret_cast<const char*>(sheet->body.data()), sheet->body.size()));
        scriptMutated(nullptr, script::Mutation::Document);
    } else {
        output.append(reinterpret_cast<const char*>(sheet->body.data()), sheet->body.size());
    }
    return 1;
}

void Content::preloadModule(dom::Element* element)
{
    const StringView as = dom::attribute(element, "as").trimmedAsciiWhitespace();
    const StringView href = dom::attribute(element, "href").trimmedAsciiWhitespace();
    if (!m_script || !scriptAllowsAuthorCode() || !hasToken(dom::attribute(element, "rel"), "modulepreload")
        || href.isEmpty() || (!as.isEmpty() && !as.equalsIgnoringAsciiCase("script")))
        return;
    net::Url url;
    if (net::Url::parse(href, &baseUrl(), url))
        m_script->moduleControl(element, "preload", {}, url.href(), {}, dom::attribute(element, "crossorigin").equalsIgnoringAsciiCase("use-credentials"));
}

void Content::addLinkedSheet(dom::Element* element)
{
    StringView rel = dom::attribute(element, "rel");
    bool stylesheet = hasToken(rel, "stylesheet") && !hasToken(rel, "alternate");
    bool preload = !stylesheet && hasToken(rel, "preload")
        && dom::attribute(element, "as").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("style");
    Sheet* existing = sheetFor(element);
    if (!stylesheet && !preload) {
        if (existing) {
            existing->detached = true;
            if (!existing->preload && hasLayout()) {
                layoutChanged();
                invalidate(kScriptInvalidationDelay);
            }
        }
        return;
    }
    if (stylesheet && dom::hasAttribute(element, "disabled"))
        return;
    StringView type = dom::attribute(element, "type").trimmedAsciiWhitespace();
    if (!type.isEmpty() && !type.equalsIgnoringAsciiCase("text/css"))
        return;
    StringView href = dom::attribute(element, "href").trimmedAsciiWhitespace();
    net::Url url;
    if (href.isEmpty() || !net::Url::parse(href, &baseUrl(), url))
        return;
    if (existing && existing->requestedUrl.href() == url.href() && existing->preload == preload)
        return;
    Sheet* sheet = createSheet(nullptr, parseMedia(dom::attribute(element, "media")), Atom(), dom::asNode(element));
    if (!sheet)
        return;
    if (existing) {
        existing->detached = true;
        for (Sheet*& entry : m_sheets) {
            if (entry == existing) {
                entry = sheet;
                break;
            }
        }
        m_sheets.pop();
    }
    sheet->preload = preload;
    sheet->requestedUrl = url.clone();
    net::LoadOptions options;
    options.traceNavigation = m_traceNavigation;
    options.destination = net::RequestDestination::Style;
    applyCrossOrigin(element, options);
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    options.siteForCookies = &scriptTopOrigin();
    options.crossSiteCookies = scriptCrossSiteCookies();
    options.initiator = &scriptOriginUrl();
    options.referrer = &m_url;
    if (!preload)
        ++m_pendingSheets;
    if (!sheet->loader.start(url, options)) {
        sheet->done = true;
        if (!preload)
            --m_pendingSheets;
    }
}

void Content::startImports(Sheet& sheet)
{
    if (!sheet.sheet || sheet.depth >= kMaximumImportDepth)
        return;
    for (const css::ImportRule& rule : sheet.sheet->imports) {
        if (!rule.supported)
            continue;
        net::Url url;
        if (!net::Url::parse(rule.url, &sheet.finalUrl, url))
            continue;
        Atom layer = sheet.layer;
        if (rule.layer != 0 && rule.layer <= sheet.sheet->layerNames.size()) {
            Atom name = sheet.sheet->layerNames[rule.layer - 1];
            if (layer.isNull()) {
                layer = name;
            } else {
                Vector<char, Pool::Style> qualified;
                StringView outer = m_atoms.string(layer);
                StringView inner = m_atoms.string(name);
                qualified.append(outer.data(), outer.length());
                qualified.push('.');
                qualified.append(inner.data(), inner.length());
                layer = m_atoms.intern(StringView(qualified.data(), qualified.size()));
            }
        }
        Sheet* child = createSheet(&sheet, rule.media, layer, nullptr);
        if (!child)
            return;
        net::LoadOptions options;
    options.traceNavigation = m_traceNavigation;
        options.destination = net::RequestDestination::Style;
        if (scriptOpaqueOrigin())
            options.credentials = net::CredentialsMode::Omit;
        options.siteForCookies = &scriptTopOrigin();
        options.crossSiteCookies = scriptCrossSiteCookies();
        options.initiator = &scriptOriginUrl();
        options.referrer = &sheet.finalUrl;
        ++m_pendingSheets;
        if (!child->loader.start(url, options)) {
            child->done = true;
            --m_pendingSheets;
        }
    }
}

void Content::sheetFinished(Sheet& sheet)
{
    sheet.done = true;
    if (sheet.preload) {
        if (!sheet.detached && m_script && isConnected(sheet.node))
            m_script->dispatchEvent(sheet.node, sheet.accepted ? "load" : "error", false, false);
        return;
    }
    if (!sheet.detached && sheet.accepted) {
        Vector<u8, Pool::Dom> decoded;
        if (dom::Document::decodeText(sheet.body.data(), sheet.body.size(), StringView(sheet.charset.data(), sheet.charset.size()), decoded)) {
            sheet.body.clear();
            sheet.body.append(decoded.data(), decoded.size());
            parseSheet(sheet, StringView(reinterpret_cast<const char*>(sheet.body.data()), sheet.body.size()));
        } else sheet.accepted = false;
    }
    --m_pendingSheets;
    if (!sheet.detached && m_script && sheet.node && !sheet.parent && isConnected(sheet.node))
        m_script->dispatchEvent(sheet.node, sheet.accepted ? "load" : "error", false, false);
    if (isReady())
        m_client.contentReady(*this);
    if (hasLayout()) {
        styleChanged();
        invalidate(kScriptInvalidationDelay);
    }
    scheduleScriptTask();
    if (!m_script)
        checkLoadEvent();
}

static bool precedesInTree(dom::Node* first, dom::Node* second)
{
    Vector<dom::Node*, Pool::Style> firstChain;
    Vector<dom::Node*, Pool::Style> secondChain;
    for (dom::Node* node = first; node; node = dom::shadowIncludingParent(node))
        firstChain.push(node);
    for (dom::Node* node = second; node; node = dom::shadowIncludingParent(node))
        secondChain.push(node);
    usize firstIndex = firstChain.size();
    usize secondIndex = secondChain.size();
    if (!firstIndex || !secondIndex || firstChain[firstIndex - 1] != secondChain[secondIndex - 1])
        return false;
    while (firstIndex > 1 && secondIndex > 1 && firstChain[firstIndex - 2] == secondChain[secondIndex - 2]) {
        --firstIndex;
        --secondIndex;
    }
    if (firstIndex == 1)
        return secondIndex > 1;
    if (secondIndex == 1)
        return false;
    dom::Node* firstBranch = firstChain[firstIndex - 2];
    dom::Node* secondBranch = secondChain[secondIndex - 2];
    if (dom::shadowHost(firstBranch))
        return true;
    if (dom::shadowHost(secondBranch))
        return false;
    for (dom::Node* sibling = firstBranch->next; sibling; sibling = sibling->next) {
        if (sibling == secondBranch)
            return true;
    }
    return false;
}

void Content::orderSheets()
{
    for (usize index = 1; index < m_sheets.size(); ++index) {
        Sheet* sheet = m_sheets[index];
        if (!sheet->node || sheet->detached || !isConnected(sheet->node))
            continue;
        auto movable = [&](const Sheet* previous) {
            return previous->node && (previous->detached || !isConnected(previous->node) || precedesInTree(sheet->node, previous->node));
        };
        usize position = index;
        while (position > 0 && movable(m_sheets[position - 1])) {
            m_sheets[position] = m_sheets[position - 1];
            --position;
        }
        m_sheets[position] = sheet;
    }
}

void Content::collectEntries(const Vector<Sheet*, Pool::Style>& sheets, Vector<style::SheetEntry, Pool::Style>& entries, const css::MediaEnvironment& environment, dom::Node* treeScope)
{
    for (const Sheet* sheet : sheets) {
        if (sheet->detached || (sheet->node && !isConnected(sheet->node)))
            continue;
        if (sheet->disabled || (dom::isElement(sheet->node) && dom::isHtml(dom::asElement(sheet->node)) && dom::hasAttribute(dom::asElement(sheet->node), "disabled")))
            continue;
        if (!sheet->explicitlyEnabled && !sheet->title.isEmpty()
            && StringView(sheet->title.data(), sheet->title.size()) != StringView(m_preferredStyleSet.data(), m_preferredStyleSet.size()))
            continue;
        if (sheet->media && !css::evaluateMediaQueryList(sheet->media, environment))
            continue;
        dom::Node* scope = treeScope;
        if (sheet->node) {
            dom::Node* root = dom::treeRoot(sheet->node);
            scope = dom::shadowHost(root) ? root : nullptr;
        }
        collectEntries(sheet->imports, entries, environment, scope);
        if (sheet->sheet) {
            entries.push({ sheet->sheet, nullptr, style::CascadeOrigin::Author, sheet->layer, scope });
            collectWebFonts(*sheet->sheet, sheet->finalUrl.isValid() ? sheet->finalUrl : baseUrl(), environment);
        }
    }
}

void Content::collectWebFonts(const css::StyleSheet& sheet, const net::Url& base, const css::MediaEnvironment& environment)
{
    for (const css::FontFaceRule& rule : sheet.fontFaces) {
        bool active = true;
        for (auto* condition = rule.condition; condition; condition = condition->parent) {
            if (condition->type == css::RuleConditionType::Media && !css::evaluateMediaQueryList(condition->media, environment)) {
                active = false;
                break;
            }
        }
        if (!active)
            continue;
        WebFont& font = m_webFonts.emplace();
        font.rule = &rule;
        for (u32 index = 0; index < rule.sourceCount; ++index) {
            const css::FontSource& source = rule.sources[index];
            if (source.kind == css::FontSourceKind::Local) {
                auto& database = m_fonts.database();
                if (const auto* local = database.findLocal(source.location)) {
                    font.face = database.loadFace(static_cast<u32>(local - &database.faceEntry(0)));
                    if (font.face)
                        break;
                }
                continue;
            }

            net::Url url;
            if (!net::Url::parse(source.location, &base, url))
                continue;
            FontLoad* load = fontLoad(move(url));
            if (load && (load->pending || load->face)) {
                font.pending = load->pending;
                font.face = load->face;
                break;
            }
        }
    }
}

Content::FontLoad* Content::fontLoad(net::Url url)
{
    for (FontLoad* candidate : m_fontLoads) {
        if (candidate->url.href() == url.href())
            return candidate;
    }
    if (m_fontLoads.size() >= 64)
        return nullptr;
    FontLoad* load = constructAt<FontLoad>(memory::allocate(Pool::Font, sizeof(FontLoad)), *this, move(url));
    m_fontLoads.push(load);
    return load;
}

Content::ScriptFont* Content::scriptFont(u32 id)
{
    for (ScriptFont* font : m_scriptFonts) {
        if (font->id == id)
            return font;
    }
    return nullptr;
}

bool Content::advanceScriptFont(ScriptFont& font)
{
    const ScriptFontStatus initial = font.status;
    if (font.status == ScriptFontStatus::Unloaded) {
        font.status = ScriptFontStatus::Loading;
        font.nextSource = 0;
    }
    while (font.status == ScriptFontStatus::Loading) {
        if (font.load) {
            if (font.load->pending)
                break;
            Ref<text::FontFace> face = font.load->face;
            font.load = nullptr;
            if (face) {
                font.face = move(face);
                font.status = ScriptFontStatus::Loaded;
                break;
            }
        }
        if (font.nextSource >= font.sources.size()) {
            font.status = ScriptFontStatus::Error;
            break;
        }
        const css::FontSource& source = font.sources[font.nextSource++];
        if (source.kind == css::FontSourceKind::Local) {
            auto& database = m_fonts.database();
            if (const auto* local = database.findLocal(source.location)) {
                font.face = database.loadFace(static_cast<u32>(local - &database.faceEntry(0)));
                if (font.face)
                    font.status = ScriptFontStatus::Loaded;
            }
            continue;
        }
        net::Url url;
        if (net::Url::parse(source.location, &baseUrl(), url))
            font.load = fontLoad(move(url));
    }
    if (font.status == initial)
        return false;
    if (font.status == ScriptFontStatus::Loaded || font.status == ScriptFontStatus::Error)
        scriptFontChanged(font);
    return true;
}

void Content::scriptFontChanged(ScriptFont& font)
{
    for (u32 id : m_scriptFontChanges) {
        if (id == font.id)
            return;
    }
    m_scriptFontChanges.push(font.id);
    scheduleScriptTask();
}

void Content::collectScriptFonts()
{
    for (ScriptFont* script : m_scriptFonts) {
        if (!script->member)
            continue;
        WebFont& font = m_webFonts.emplace();
        font.rule = &script->rule;
        font.face = script->face;
        font.script = script;
        font.pending = script->status == ScriptFontStatus::Unloaded || script->status == ScriptFontStatus::Loading;
    }
}

i32 Content::scriptFontFace(script::FontFaceCommand command, u32 id, StringView name, StringView value, const u8* data, usize length)
{
    using script::FontFaceCommand;
    if (command == FontFaceCommand::Create) {
        ScriptFont* font = constructAt<ScriptFont>(memory::allocate(Pool::Font, sizeof(ScriptFont)));
        font->id = ++m_scriptFontId;
        font->family.append(name.data(), name.length());
        font->rule.family = StringView(font->family.data(), font->family.size());
        font->rule.weightMinimum = font->rule.weightMaximum = 400;
        font->rule.stretchMinimum = font->rule.stretchMaximum = 100;
        m_scriptFonts.push(font);
        return static_cast<i32>(font->id);
    }
    ScriptFont* font = scriptFont(id);
    if (!font)
        return -1;
    switch (command) {
    case FontFaceCommand::Create:
        return -1;
    case FontFaceCommand::Descriptor: {
        if (name == "family") {
            font->family.clear();
            font->family.append(value.data(), value.length());
            font->rule.family = StringView(font->family.data(), font->family.size());
        } else {
            static constexpr StringView kNames[][2] = {
                { "style", "font-style" },
                { "weight", "font-weight" },
                { "stretch", "font-stretch" },
                { "unicodeRange", "unicode-range" },
                { "featureSettings", "font-feature-settings" },
                { "display", "font-display" },
                { "sizeAdjust", "size-adjust" },
            };
            StringView property;
            for (const auto& entry : kNames) {
                if (name == entry[0])
                    property = entry[1];
            }
            if (property.isEmpty())
                return -1;
            css::StyleSheetParseOptions options { m_atoms };
            css::FontFaceRule rule = font->rule;
            Vector<css::FontSource, Pool::Style> sources;
            Vector<css::UnicodeRange, Pool::Style> ranges;
            Arena scratch(Pool::Style, 1024);
            if (!css::parseFontFaceDescriptor(property, value, options, scratch, rule, sources, ranges))
                return 0;
            if (property == "unicode-range") {
                font->ranges = move(ranges);
                rule.ranges = font->ranges.data();
                rule.rangeCount = static_cast<u32>(font->ranges.size());
            }
            rule.family = StringView(font->family.data(), font->family.size());
            font->rule = rule;
        }
        if (font->member)
            layoutChanged();
        return 1;
    }
    case FontFaceCommand::Source: {
        if (data) {
            Vector<u8, Pool::Font> bytes;
            bytes.append(data, length);
            auto fontData = text::FontData::fromWeb(bytes);
            if (fontData && fontData->size <= (20u << 20) - m_fontDecodedBytes) {
                font->face = text::FontFace::create(move(fontData), 0);
                if (font->face) {
                    font->decodedBytes = font->face->data().size;
                    m_fontDecodedBytes += font->decodedBytes;
                }
            }
            font->status = font->face ? ScriptFontStatus::Loaded : ScriptFontStatus::Error;
            return static_cast<i32>(font->status);
        }
        css::StyleSheetParseOptions options { m_atoms };
        css::FontFaceRule rule = font->rule;
        Vector<css::UnicodeRange, Pool::Style> ranges;
        if (!css::parseFontFaceDescriptor("src", value, options, font->arena, rule, font->sources, ranges)) {
            font->sources.clear();
            font->status = ScriptFontStatus::Error;
        }
        font->rule.sources = font->sources.data();
        font->rule.sourceCount = static_cast<u32>(font->sources.size());
        return static_cast<i32>(font->status);
    }
    case FontFaceCommand::Fail:
        font->status = ScriptFontStatus::Error;
        font->sources.clear();
        font->rule.sources = nullptr;
        font->rule.sourceCount = 0;
        return static_cast<i32>(font->status);
    case FontFaceCommand::Status:
        if (font->status == ScriptFontStatus::Loading)
            advanceScriptFont(*font);
        return static_cast<i32>(font->status);
    case FontFaceCommand::Load:
        if (font->status == ScriptFontStatus::Unloaded || font->status == ScriptFontStatus::Loading)
            advanceScriptFont(*font);
        return static_cast<i32>(font->status);
    case FontFaceCommand::Member:
        if (font->member != !name.isEmpty()) {
            font->member = !font->member;
            layoutChanged();
        }
        return static_cast<i32>(font->status);
    case FontFaceCommand::Release: {
        for (usize index = 0; index < m_webFonts.size(); ++index) {
            if (m_webFonts[index].script == font) {
                m_webFonts.remove(index--);
                ++m_fontGeneration;
            }
        }
        for (usize index = 0; index < m_scriptFontChanges.size(); ++index) {
            if (m_scriptFontChanges[index] == font->id)
                m_scriptFontChanges.remove(index--);
        }
        for (usize index = 0; index < m_scriptFonts.size(); ++index) {
            if (m_scriptFonts[index] == font) {
                m_scriptFonts.remove(index);
                break;
            }
        }
        m_fontDecodedBytes -= font->decodedBytes;
        destroyAt(font);
        memory::deallocate(Pool::Font, font, sizeof(ScriptFont));
        return 0;
    }
    }
    return -1;
}

bool Content::hasFamily(StringView family) const
{
    for (const WebFont& font : m_webFonts) {
        if (font.rule->family.equalsIgnoringAsciiCase(family))
            return true;
    }
    return false;
}

Ref<text::FontFace> Content::selectFace(StringView family, const text::FontRequest& request, u32 code)
{
    const WebFont* best = nullptr;
    float bestScore = 0;
    for (WebFont& font : m_webFonts) {
        const auto& rule = *font.rule;
        if (!rule.family.equalsIgnoringAsciiCase(family))
            continue;
        bool covers = !rule.rangeCount;
        for (u32 index = 0; index < rule.rangeCount && !covers; ++index)
            covers = rule.ranges[index].first <= code && code <= rule.ranges[index].last;
        if (covers && font.script && font.script->status == ScriptFontStatus::Unloaded) {
            advanceScriptFont(*font.script);
            font.face = font.script->face;
            font.pending = font.script->status == ScriptFontStatus::Loading;
        }
        if (!covers || !font.face || !font.face->glyphFor(code))
            continue;
        float stretch = request.stretch < rule.stretchMinimum ? rule.stretchMinimum - request.stretch : fmaxf(0, request.stretch - rule.stretchMaximum);
        float weight = request.weight < rule.weightMinimum ? rule.weightMinimum - request.weight : fmaxf(0, request.weight - rule.weightMaximum);
        float score = 4096 * stretch + 1024 * (rule.style != static_cast<u8>(request.slope)) + weight;
        if (!best || score <= bestScore) {
            best = &font;
            bestScore = score;
        }
    }
    return best ? best->face : Ref<text::FontFace>();
}

bool Content::scriptFontsLoading()
{
    if (!m_parsed || m_pendingSheets)
        return true;
    if (m_needsLayout || !m_layout.root())
        ensureLayout();
    for (const FontLoad* font : m_fontLoads) {
        if (font->pending)
            return true;
    }
    for (ScriptFont* font : m_scriptFonts) {
        if (!font->member || font->status != ScriptFontStatus::Loading)
            continue;
        advanceScriptFont(*font);
        if (font->status == ScriptFontStatus::Loading)
            return true;
    }
    return false;
}

int Content::scriptFontCheck(StringView font, StringView value, bool load)
{
    if (m_parsed)
        ensureLayout();
    auto resolved = m_resolver.resolveCanvasFont(font, nullptr);
    if (!resolved)
        return -1;

    text::FontDescription description;
    layout::describeFont(*resolved, description);
    Vector<u16, Pool::Script> units;
    decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.length(), units);
    bool failed = false;
    bool pending = false;
    for (WebFont& candidate : m_webFonts) {
        const auto& rule = *candidate.rule;
        bool familyMatches = false;
        for (u32 index = 0; index < description.familyCount && !familyMatches; ++index)
            familyMatches = !description.families[index].generic && rule.family.equalsIgnoringAsciiCase(description.familyName(index));
        if (!familyMatches)
            continue;
        bool covers = !rule.rangeCount && !units.isEmpty();
        for (usize index = 0; index < units.size() && !covers; ++index) {
            u32 code = units[index];
            if (code >= 0xd800 && code <= 0xdbff && index + 1 < units.size() && units[index + 1] >= 0xdc00 && units[index + 1] <= 0xdfff)
                code = 0x10000 + ((code - 0xd800) << 10) + units[++index] - 0xdc00;
            for (u32 range = 0; range < rule.rangeCount && !covers; ++range)
                covers = rule.ranges[range].first <= code && code <= rule.ranges[range].last;
        }
        if (covers && load && candidate.script && candidate.script->status == ScriptFontStatus::Unloaded) {
            advanceScriptFont(*candidate.script);
            candidate.face = candidate.script->face;
            candidate.pending = candidate.script->status == ScriptFontStatus::Loading;
        }
        if (covers && candidate.pending)
            pending = true;
        else if (covers && !candidate.face)
            failed = true;
    }
    if (pending || !m_parsed || m_pendingSheets)
        return 0;
    return failed ? 2 : 1;
}

float Content::layoutViewportWidth() const
{
    return m_embedder ? m_screen.width : viewportLayoutWidth(m_viewport, m_screen);
}

css::MediaEnvironment Content::mediaEnvironment() const
{
    float layoutWidth = layoutViewportWidth();
    css::MediaEnvironment environment;
    environment.viewportWidth = layoutWidth;
    environment.viewportHeight = m_screen.width > 0 ? m_screen.height * layoutWidth / m_screen.width : 0;
    environment.deviceWidth = m_screen.width;
    environment.deviceHeight = m_screen.height;
    environment.devicePixelRatio = m_screen.pixelRatio;
    environment.colorScheme = m_screen.darkColorScheme ? css::ColorScheme::Dark : css::ColorScheme::Light;
    environment.scripting = m_script != nullptr;
    return environment;
}

void Content::layout(const Screen& screen)
{
    if (!m_runtime || !m_runtime->isRunning())
        m_animationFrameTime = platform::monotonicMicroseconds() / 1000.0;
    bool resized = m_screen.width != screen.width || m_screen.height != screen.height;
    bool schemeChanged = m_screen.darkColorScheme != screen.darkColorScheme;
    m_refreshImages = m_refreshImages || resized || schemeChanged || m_screen.pixelRatio != screen.pixelRatio;
    m_screen = screen;
    layoutChanged();
    relayout();
    paint();
    if (resized && m_script) {
        if (m_embedder || (m_runtime && m_runtime->isYielding())) {
            m_frameResized = true;
            scheduleScriptTask();
        } else {
            m_script->dispatchWindowEvent("resize");
        }
    } else if (schemeChanged && m_script) {
        m_colorSchemeChanged = true;
        scheduleScriptTask();
    }
}

void Content::refreshDeferredFormState()
{
    if (!m_script || !m_script->hasDeferredFormState() || (m_runtime && m_runtime->isYielding()))
        return;
    m_script->clearDeferredFormState();
    Vector<dom::Node*, Pool::Dom> roots;
    roots.push(m_document.root());
    bool changed = false;
    while (!roots.isEmpty()) {
        dom::Node* root = roots.takeLast();
        for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
            if (!dom::isElement(node))
                continue;
            dom::Element* element = dom::asElement(node);
            if (dom::Node* shadow = dom::shadowRoot(element))
                roots.push(shadow);
            auto* data = dom::data(element);
            if (!data || !data->formStateDeferred)
                continue;
            data->formStateDeferred = false;
            const u8 previous = data->formState;
            if (static_cast<u8>(m_document.formState(element)) == previous)
                continue;
            m_resolver.invalidateFormControl(element);
            changed = true;
        }
    }
    if (!changed)
        return;
    elementStyleChanged();
    invalidate(0);
}

void Content::ensureLayout()
{
    refreshDeferredFormState();
    if (!m_layout.root() || m_needsLayout) {
        relayout();
        invalidate(kScriptInvalidationDelay);
    } else if (m_needsStyleUpdate) {
        restyle();
        invalidate(kScriptInvalidationDelay);
    }
}

void Content::updateStyleInputs(const css::MediaEnvironment& environment)
{
    m_styleInputsDirty = false;
    Vector<style::SheetEntry, Pool::Style> entries;
    auto previousFonts = move(m_webFonts);
    orderSheets();
    collectEntries(m_sheets, entries, environment);
    for (const AdoptedSheet& adoption : m_adoptedSheets) {
        if (adoption.scope && !isConnected(adoption.scope))
            continue;
        for (const ConstructedSheet& sheet : m_constructedSheets) {
            if (sheet.id == adoption.id && sheet.sheet) {
                entries.push({ sheet.sheet, nullptr, style::CascadeOrigin::Author, Atom(), adoption.scope });
                collectWebFonts(*sheet.sheet, baseUrl(), environment);
                break;
            }
        }
    }
    collectScriptFonts();
    bool changedFonts = previousFonts.size() != m_webFonts.size();
    for (usize index = 0; index < m_webFonts.size() && !changedFonts; ++index) {
        changedFonts = previousFonts[index].rule != m_webFonts[index].rule
            || previousFonts[index].face.get() != m_webFonts[index].face.get();
    }
    if (changedFonts) {
        ++m_fontGeneration;
        m_document.invalidateLayoutTree();
    }
    m_resolver.setAuthorSheets(entries.data(), static_cast<u32>(entries.size()));
}

void Content::ensureStyle()
{
    refreshDeferredFormState();
    if (m_styleCurrent && !m_styleInputsDirty)
        return;
    if (!m_parsed)
        m_resolver.invalidateAll("parser");
    const css::MediaEnvironment environment = mediaEnvironment();
    m_resolver.setEnvironment(environment);
    m_resolver.setQuirks(m_document.quirks());
    if (m_styleInputsDirty || !m_parsed)
        updateStyleInputs(environment);
    m_resolver.setAnimationEventSampling(m_samplingAnimationFrame || !m_runtime || !m_runtime->isRunning());
    m_resolver.beginAnimationUpdate(m_animationFrameTime);
    {
        platform::trace::Scope scope("style.resolve", m_traceNavigation, m_url.hostname());
        m_resolver.resolveDocument(m_document);
    }
    constexpr u32 reportedStyles = 200;
    if (const auto& pass = m_resolver.lastPass(); pass.resolved >= reportedStyles)
        platform::trace::event("style.pass", m_traceNavigation, "resolved=%u changed=%u all=%d cause=%s widest=%u tag=%u added=%u", pass.resolved, pass.changed, pass.all, pass.cause,
            pass.widestCount, pass.widest ? static_cast<unsigned>(pass.widest->node.local_name) : 0, pass.matchedAddedRules);
    m_styleCurrent = true;
    if (m_script && m_script->hasDeferredFormState())
        scheduleScriptTask();
}

void Content::relayout()
{
    platform::trace::Scope timing("layout.total", m_traceNavigation, m_url.hostname());
    float layoutWidth = layoutViewportWidth();
    if (!(m_screen.width > 0 && m_screen.height > 0 && layoutWidth > 0))
        return;
    if (m_refreshImages) {
        m_refreshImages = false;
        refreshImages();
    }
    float layoutHeight = m_screen.height * layoutWidth / m_screen.width;
    const u64 start = m_runtime && m_runtime->isMeasuringJob() ? platform::monotonicMicroseconds() : 0;
    ensureStyle();
    paint::PaintCache::Rebuild rebuild;
    if (m_pageSelection.start.node || m_pageSelection.end.node)
        m_paintCache.clear();
    rebuild.capture(m_paintCache, m_layout.root());
    if (!m_parsed)
        m_document.invalidateLayoutTree();
    for (;;) {
        {
            platform::trace::Scope scope("layout.build", m_traceNavigation, m_url.hostname());
            m_layout.build(m_document, m_resolver);
        }
        {
            platform::trace::Scope scope("layout.geometry", m_traceNavigation, m_url.hostname());
            m_layout.layout(layout::LayoutUnit::fromFloat(layoutWidth), layout::LayoutUnit::fromFloat(layoutHeight));
        }
        style::StyleResolver::SizeContainers containers;
        auto* root = m_layout.root();
        if (root && m_resolver.hasSizeContainers()) {
            const auto* element = m_document.documentElement();
            const auto* data = element ? dom::data(element) : nullptr;
            const auto* rootStyle = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
            const float rootFontSize = rootStyle ? rootStyle->fontSize() : 16;
            for (const auto* box = root; box;) {
                if (box->node && dom::isElement(box->node) && layout::supportsSizeContainment(*box)) {
                    const bool width = layout::containsSize(*box, true);
                    const bool height = layout::containsSize(*box, false);
                    if (width || height) {
                        const auto& computed = box->computed();
                        const bool vertical = computed.text().writingMode != style::Keyword::HorizontalTb;
                        containers.set(dom::asElement(box->node), css::ContainerDimensions {
                            width ? layout::maxUnit(layout::LayoutUnit(), box->contentWidth()).toFloat() : 0,
                            height ? layout::maxUnit(layout::LayoutUnit(), box->contentHeight()).toFloat() : 0,
                            computed.fontSize(), rootFontSize, vertical });
                    }
                }
                if (box->firstChild) {
                    box = box->firstChild;
                } else {
                    while (box != root && !box->next)
                        box = box->parent;
                    box = box == root ? nullptr : box->next;
                }
            }
        }
        if (!m_resolver.replaceSizeContainers(move(containers)))
            break;
        m_resolver.resolveDocument(m_document);
    }
    if (!m_parsed)
        m_document.invalidateLayoutTree();
    rebuild.restore(m_paintCache, m_layout.root());
    if (start)
        m_runtime->recordFullLayout(platform::monotonicMicroseconds() - start);
    m_resolver.clearRestyles();
    for (css::StyleSheet* sheet : m_retiredSheets)
        css::destroyStyleSheet(sheet);
    m_retiredSheets.clear();
    layoutUpdated();
}

void Content::restyle()
{
    platform::trace::Scope timing("layout.restyle", m_traceNavigation, m_url.hostname());
    if (!m_layout.root() || !(m_screen.width > 0 && m_screen.height > 0 && layoutViewportWidth() > 0)) {
        relayout();
        return;
    }
    const u64 start = m_runtime && m_runtime->isMeasuringJob() ? platform::monotonicMicroseconds() : 0;
    ensureStyle();
    const u32 orderRevision = m_layout.context().paintOrderRevision;
    const bool applied = m_resolver.tracksRestyles() && !m_resolver.animatesMarkerOrBackdrop()
        && m_layout.restyle(m_resolver.restyledElements(), m_resolver.generatedRestyles());
    if (start)
        m_runtime->recordRestyle(platform::monotonicMicroseconds() - start);
    if (!applied) {
        relayout();
        return;
    }
    m_resolver.retainGeneratedTransitions();
    if (m_layout.hasStickyContent() && orderRevision != m_layout.context().paintOrderRevision)
        m_paintCache.clear();
    if (m_paintCache.invalidateSvg(m_resolver))
        m_needsPaint = true;
    const bool restyled = m_resolver.hasRestyles();
    m_resolver.clearRestyles();
    if (restyled) {
        layoutUpdated();
        return;
    }
    m_needsStyleUpdate = false;
    m_touchMapDirty = true;
    finishAnimationUpdate();
}

void Content::finishAnimationUpdate()
{
    m_resolver.finishAnimationUpdate();
    scheduleAnimationTick();
    if (m_resolver.hasAnimationEvents()) {
        if (m_script)
            scheduleScriptTask();
        else {
            for (const auto& event : m_resolver.takeAnimationEvents())
                m_resolver.completeAnimationEvent(event.animation);
        }
    }
}

void Content::scheduleAnimationTick()
{
    const double next = m_resolver.nextAnimationTime(m_animationFrameTime);
    if (!isfinite(next)) {
        m_network.loop.cancel(m_cssAnimationTimer);
        m_cssAnimationTimer = {};
        return;
    }
    const double wait = next > m_animationFrameTime ? ceil(next - platform::monotonicMicroseconds() / 1000.0) + 1 : 0;
    const u64 deadline = platform::monotonicMilliseconds() + static_cast<u64>(fmax(m_visible ? 16 : kHiddenRenderingInterval, wait));
    if (m_cssAnimationTimer.isValid()) {
        if (m_cssAnimationDeadline <= deadline)
            return;
        m_network.loop.cancel(m_cssAnimationTimer);
    }
    m_cssAnimationDeadline = deadline;
    m_cssAnimationTimer = m_network.loop.scheduleFrame(deadline, &cssAnimationTick, this);
}

void Content::sampleIndependentAnimations(dom::Element* element)
{
    const double now = platform::monotonicMicroseconds() / 1000.0;
    if (!m_resolver.wakeAnimations(element, now))
        return;
    m_animationFrameTime = now;
    elementStyleChanged();
}

void Content::layoutUpdated()
{
    m_touchMapDirty = true;
    finishAnimationUpdate();
    for (usize index = 0; index < m_scrolledElements.size();) {
        auto* element = m_scrolledElements[index];
        auto* data = dom::data(element);
        const float oldX = data->scrollX, oldY = data->scrollY;
        clampScrollPosition(static_cast<const layout::Box*>(data->box), data->scrollX, data->scrollY);
        if (oldX != data->scrollX || oldY != data->scrollY) {
            invalidatePaint(element);
            queueScrollEvent(element);
        }
        if (!data->scrollX && !data->scrollY)
            m_scrolledElements.removeUnordered(index);
        else
            ++index;
    }
    const float layoutWidth = layoutViewportWidth();
    m_geometry = m_embedder ? ViewportGeometry { layoutWidth, m_screen.height * layoutWidth / m_screen.width, 1, 1, 1 } : resolveViewport(m_viewport, m_screen, contentWidth());
    m_needsLayout = false;
    m_needsStyleUpdate = false;
    m_needsPaint = true;
    resumeLazyImages();
    if (m_focusedControl)
        publishTextInput();
    if (m_script && m_contentLoaded) {
        if (m_embedder || m_runningScripts || (m_runtime && m_runtime->isYielding())) {
            m_frameGeometryChanged = true;
            scheduleScriptTask();
        } else {
            m_script->geometryChanged();
        }
    }
}

void Content::paint()
{
    platform::trace::Scope timing("paint.list", m_traceNavigation, m_url.hostname());
    m_needsPaint = false;
    m_scrollPaintPending = false;
    Ref<paint::DisplayList> previous;
    if (!m_paintCache.isEmpty())
        previous = move(m_displayList);
    if (!m_displayList || m_displayList->refCount.load() > 1)
        m_displayList = paint::DisplayList::create();
    else
        m_displayList->clear();
    m_displayList->setViewportOffset(m_scrollX, m_scrollY);
    if (layout::Box* root = m_layout.root()) {
        dom::Element* editor = nullptr;
#if defined(__APPLE__) || defined(__ANDROID__)
        if (m_focusedControl && !m_embedder && dom::isTextControl(m_focusedControl)
            && !dom::formControlDisabled(m_focusedControl) && !dom::hasAttribute(m_focusedControl, "readonly"))
            editor = m_focusedControl;
#endif
        paint::Painter painter(*m_displayList, m_layout.context(), m_resolver, m_scrollX, m_scrollY, m_screen.pixelRatio, editor, !m_embedder, m_pageSelection);
        painter.paint(*root, &m_paintCache, previous.get());
        m_displayList->finishFixedForeground();
        m_canvasColor = painter.canvasColor();
        m_contentShown = m_contentShown || showsContent(*m_displayList);
    }
    loadStyleImages();
}

bool Content::defersRendering()
{
    if (!m_contentShown || m_scrollNeedsPaint || !m_runtime || !m_runtime->isYielding() || m_unfinishedTask != m_runtime->taskSequence())
        return false;
    const u64 now = platform::monotonicMilliseconds();
    if (!m_renderingDeferredSince)
        m_renderingDeferredSince = now;
    if (now - m_renderingDeferredSince >= kMaximumRenderingDelay)
        return false;
    invalidate(kScriptInvalidationDelay);
    return true;
}

bool Content::update()
{
    if (defersRendering()) {
        const bool scrolled = m_scrollPaintPending;
        m_scrollPaintPending = false;
        return scrolled;
    }
    if (!m_runtime || !m_runtime->isRunning() || m_renderingDeferredSince)
        m_animationFrameTime = platform::monotonicMicroseconds() / 1000.0;
    if (m_needsLayout)
        relayout();
    else if (m_needsStyleUpdate)
        restyle();
    const bool changed = m_needsPaint || m_scrollPaintPending;
    if (m_needsPaint) {
        paint();
        scheduleAnimationTick();
    }
    m_scrollPaintPending = false;
    m_unfinishedTask = 0;
    m_scrollNeedsPaint = false;
    m_renderingDeferredSince = 0;
    return changed;
}

StringView Content::chooseImageSource(dom::Element* element) const
{
    if (isSvgImage(element))
        return dom::attribute(element, dom::hasAttribute(element, "href") ? StringView("href") : StringView("xlink:href")).trimmedAsciiWhitespace();
    float density = m_screen.pixelRatio > 0 ? m_screen.pixelRatio : 1;
    float sizesWidth = layoutViewportWidth();
    dom::Element* parent = dom::parentElement(element);
    if (parent && isHtmlElement(parent, LXB_TAG_PICTURE)) {
        for (dom::Element* source = dom::firstElementChild(dom::asNode(parent)); source && source != element; source = dom::nextElementSibling(source)) {
            if (!isHtmlElement(source, LXB_TAG_SOURCE) || !isSupportedImageType(dom::attribute(source, "type")))
                continue;
            StringView media = dom::attribute(source, "media").trimmedAsciiWhitespace();
            if (!media.isEmpty()) {
                css::MediaEnvironment environment = mediaEnvironment();
                Arena arena(Pool::Style, 1024);
                css::TokenList tokens;
                css::tokenize(media, arena, tokens);
                const css::MediaQueryList* list = css::parseMediaQueryList(tokens, media, css::TokenRange { 0, static_cast<u32>(tokens.size()) }, arena);
                if (list && !css::evaluateMediaQueryList(list, environment))
                    continue;
            }
            StringView chosen = chooseFromSrcset(dom::attribute(source, "srcset"), density, sizesWidth);
            if (!chosen.isEmpty())
                return chosen;
        }
    }
    StringView srcset = dom::attribute(element, "srcset");
    if (!srcset.trimmedAsciiWhitespace().isEmpty()) {
        StringView chosen = chooseFromSrcset(srcset, density, sizesWidth);
        if (!chosen.isEmpty())
            return chosen;
    }
    return dom::attribute(element, "src").trimmedAsciiWhitespace();
}

bool Content::shouldLazyLoad(dom::Element* element) const
{
    return m_script && scriptAllowsAuthorCode() && isHtmlElement(element, LXB_TAG_IMG)
        && dom::attribute(element, "loading").equalsIgnoringAsciiCase("lazy");
}

void Content::refreshImages()
{
    Vector<dom::Element*, Pool::Image> responsive;
    Vector<dom::Element*, Pool::Image> detached;
    m_imageElements.forEach([&](dom::Element* const& element, bool& deferred) {
        if (!isConnected(dom::asNode(element))) {
            detached.push(element);
            return;
        }
        if (deferred)
            return;
        dom::Element* parent = dom::parentElement(element);
        if (dom::hasAttribute(element, "srcset") || (parent && isHtmlElement(parent, LXB_TAG_PICTURE)))
            responsive.push(element);
    });
    for (dom::Element* element : detached)
        m_imageElements.remove(element);
    for (dom::Element* element : responsive)
        addImage(element);
}

void Content::resumeLazyImages()
{
    if (!m_layout.root() || m_needsLayout || !(m_screen.width > 0 && m_screen.height > 0 && m_geometry.initialScale > 0))
        return;
    const float width = m_screen.width / m_geometry.initialScale;
    const float height = m_screen.height / m_geometry.initialScale;
    Vector<dom::Element*, Pool::Image> ready;
    m_imageElements.forEach([&](dom::Element* const& element, bool& deferred) {
        if (!deferred || !isConnected(dom::asNode(element)))
            return;
        const dom::ElementData* data = dom::data(element);
        const layout::Box* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        layout::BoxGeometry rect {};
        if (!box || !layout::LayoutEngine::absoluteGeometry(*box, rect, m_scrollX, m_scrollY))
            return;
        const float x = rect.x.toFloat() - m_scrollX;
        const float y = rect.y.toFloat() - m_scrollY;
        if (x <= width + kLazyImageMargin && y <= height + kLazyImageMargin
            && x + rect.width.toFloat() >= -kLazyImageMargin && y + rect.height.toFloat() >= -kLazyImageMargin)
            ready.push(element);
    });
    for (dom::Element* element : ready)
        addImage(element, true);
}

void Content::addImage(dom::Element* element, bool resume)
{
    const bool connected = isConnected(dom::asNode(element));
    const bool tracked = isHtmlElement(element, LXB_TAG_IMG) && connected;
    const bool lazy = shouldLazyLoad(element);
    StringView source = chooseImageSource(element);
    net::Url url;
    image::Image* current = imageFor(element);
    if (source.isEmpty() || !net::Url::parse(source, &baseUrl(), url)) {
        if (tracked)
            m_imageElements.set(element, false);
        if (m_elementImages.remove(element))
            imageChanged(true);
        return;
    }
    net::LoadOptions options;
    applyCrossOrigin(element, options);
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    ImageLoad* existing = findImage(url, options);
    if (current && existing && existing->image.get() == current) {
        if (tracked)
            m_imageElements.set(element, false);
        return;
    }
    if (lazy && !resume && !(existing && existing->image->isDecodable())) {
        if (tracked)
            m_imageElements.set(element, true);
        if (m_elementImages.remove(element))
            imageChanged(true);
        return;
    }
    if (tracked)
        m_imageElements.set(element, false);
    if (image::Image* picture = loadImage(url, element)) {
        m_elementImages.set(element, picture);
        if (current || picture->hasInfo())
            imageChanged(true);
        if (picture->isComplete() && m_script && m_parsed) {
            m_elementEvents.push({ element, picture, picture->isDecodable() });
            scheduleScriptTask();
        }
    } else if (m_elementImages.remove(element)) {
        imageChanged(true);
    }
}

Content::ImageLoad* Content::findImage(const net::Url& url, const net::LoadOptions& options) const
{
    StringView href = url.href();
    u32 hash = hashBytes(href.data(), href.length());
    const u32* first = m_imagesByUrl.find(hash);
    for (u32 index = first ? *first : kNoImage; index != kNoImage; index = m_imageLoads[index]->nextWithHash) {
        ImageLoad* load = m_imageLoads[index];
        if (load->url.href() == href && load->mode == options.mode && load->credentials == options.credentials)
            return load;
    }
    return nullptr;
}

image::Image* Content::loadImage(const net::Url& url, dom::Element* element, bool mask)
{
    net::LoadOptions options;
    options.traceNavigation = m_traceNavigation;
    options.destination = net::RequestDestination::Image;
    options.delivery = net::Delivery::DuringScript;
    if (element) {
        applyCrossOrigin(element, options);
    } else if (mask) {
        options.mode = net::RequestMode::Cors;
        options.credentials = net::CredentialsMode::SameOrigin;
    }
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    if (ImageLoad* existing = findImage(url, options)) {
        existing->replaced |= element != nullptr;
        existing->styled |= element == nullptr;
        return existing->image.get();
    }
    StringView href = url.href();
    u32 hash = hashBytes(href.data(), href.length());
    const u32* first = m_imagesByUrl.find(hash);
    if (m_imageLoads.size() >= kMaximumImages)
        return nullptr;
    ImageLoad* load = constructAt<ImageLoad>(memory::allocate(Pool::Image, sizeof(ImageLoad)), *this, url.clone());
    load->mode = options.mode;
    load->credentials = options.credentials;
    load->replaced = element != nullptr;
    load->styled = element == nullptr;
    u32 index = static_cast<u32>(m_imageLoads.size());
    load->nextWithHash = first ? *first : kNoImage;
    m_imageLoads.push(load);
    if (first)
        *m_imagesByUrl.find(hash) = index;
    else
        m_imagesByUrl.add(hash, index);
    options.siteForCookies = &scriptTopOrigin();
    options.crossSiteCookies = scriptCrossSiteCookies();
    options.initiator = &scriptOriginUrl();
    options.referrer = &m_url;
    if (load->loader.start(load->url, options)) {
        load->pending = true;
        ++m_pendingImages;
    } else {
        load->image->finish(false);
    }
    return load->image.get();
}

image::Image* Content::styleImage(StringView source, bool mask) const
{
    const u32 hash = hashBytes(source.data(), source.length(), mask ? 1 : 0);
    u32* first = m_styleImageIndex.find(hash);
    for (u32 index = first ? *first : kNoImage; index != kNoImage; index = m_styleImages[index].next) {
        const StyleImage& known = m_styleImages[index];
        if (known.mask == mask && StringView(known.source.data(), known.source.size()) == source)
            return known.image.get();
    }
    if (m_styleImages.size() >= kMaximumImages)
        return nullptr;
    const u32 index = static_cast<u32>(m_styleImages.size());
    StyleImage added { {}, {}, first ? *first : kNoImage, mask };
    added.source.append(source.data(), source.length());
    m_styleImages.push(move(added));
    if (first)
        *first = index;
    else
        m_styleImageIndex.add(hash, index);
    return nullptr;
}

void Content::loadStyleImages()
{
    bool ready = false;
    while (m_requestedStyleImages < m_styleImages.size()) {
        const usize index = m_requestedStyleImages++;
        const StringView source(m_styleImages[index].source.data(), m_styleImages[index].source.size());
        net::Url url;
        if (!net::Url::parse(source, &baseUrl(), url))
            continue;
        image::Image* picture = loadImage(url, nullptr, m_styleImages[index].mask);
        if (!picture)
            continue;
        m_styleImages[index].image = Ref<image::Image>::retain(picture);
        ready |= picture->isDecodable();
    }
    if (ready) {
        m_paintCache.clear();
        imageChanged(false);
    }
}

void Content::imageFinished(ImageLoad& load)
{
    if (load.styled)
        m_paintCache.clear();
    if (load.pending) {
        load.pending = false;
        --m_pendingImages;
    }
    image::Image* picture = load.image.get();
    m_elementImages.forEach([&](void* const& key, image::Image*& value) {
        if (value != picture)
            return;
        auto* element = static_cast<dom::Element*>(key);
        invalidatePaint(element);
        if (m_script && (m_script->hasWrapper(dom::asNode(element)) || dom::hasAttribute(element, "onload") || dom::hasAttribute(element, "onerror")))
            m_elementEvents.push({ element, picture, picture->isDecodable() });
    });
    scheduleScriptTask();
    if (!m_script)
        checkLoadEvent();
}

image::Image* Content::imageFor(dom::Element* element) const
{
    if (isHtmlElement(element, LXB_TAG_CANVAS)) {
        const Ref<image::Image>* canvas = m_canvasImages.find(element);
        return canvas ? canvas->get() : nullptr;
    }
    if (isHtmlElement(element, LXB_TAG_VIDEO)) {
        for (const MediaPlayer& player : m_mediaPlayers) {
            if (player.element == element && player.frame)
                return player.frame.get();
        }
    }
    image::Image* const* found = m_elementImages.find(element);
    return found ? *found : nullptr;
}

bool Content::scriptMediaAvailable() const
{
    return media::available();
}

void Content::destroyMediaPlayer(MediaPlayer& player)
{
    media::destroy(player.backend);
    if (player.download) {
        destroyAt(player.download);
        memory::deallocate(Pool::Image, player.download, sizeof(MediaDownload));
    }
}

StringView Content::scriptMedia(dom::Element* element, u32 command, StringView source, double value, double extra, double state[7])
{
    bool video = isHtmlElement(element, LXB_TAG_VIDEO);
    if (!video && !isHtmlElement(element, LXB_TAG_AUDIO))
        return {};

    usize index = 0;
    while (index < m_mediaPlayers.size() && m_mediaPlayers[index].element != element)
        ++index;
    if (command == 1 || command == 6) {
        if (index < m_mediaPlayers.size()) {
            destroyMediaPlayer(m_mediaPlayers[index]);
            m_mediaPlayers.removeUnordered(index);
            if (video && isConnected(dom::asNode(element))) {
                invalidatePaint(element);
                m_needsPaint = true;
                invalidate(16);
            }
        }
        if (command == 6 || source.isEmpty() || m_mediaPlayers.size() >= 16)
            return {};
        net::Url url;
        if (!net::Url::parse(source, &baseUrl(), url))
            return {};
        bool isHttp = (url.scheme() == "http" || url.scheme() == "https");
        bool isBlob = (url.scheme() == "blob");
        if ((!isHttp && !isBlob) || (isHttp && scriptOriginUrl().scheme() == "https" && url.scheme() != "https"))
            return {};
        if (scriptOpaqueOrigin() && !isBlob)
            return {};
        void* backend = nullptr;
#if defined(__ANDROID__)
        if (isBlob && m_script)
            backend = media::createMsePlayer(url.href(), video, m_script->mediaSessionOwner());
#endif
        if (isBlob && !backend)
            return {};
        if (!backend)
            backend = media::create(url.href(), video);
        if (!backend)
            return {};
        m_mediaPlayers.push({ element, backend, move(url), {} });
        return m_mediaPlayers.last().url.href();
    }
    if (index == m_mediaPlayers.size())
        return {};

    MediaPlayer& player = m_mediaPlayers[index];
    if (command == 2) {
        player.playRequested = true;
        media::play(player.backend);
    } else if (command == 3) {
        player.playRequested = false;
        media::pause(player.backend);
    } else if (command == 4) {
        player.seekTo = value;
        media::seek(player.backend, value);
    } else if (command == 5) {
        player.muted = value != 0;
        player.volume = extra;
        media::configure(player.backend, player.muted, player.volume);
    } else if (command == 8) {
        player.playbackRate = value;
        media::setPlaybackRate(player.backend, value);
    } else if (command == 9) {
        auto snap = media::snapshot(player.backend);
        state[0] = snap.decodedFrames;
        state[1] = snap.droppedFrames;
        return player.url.href();
    }
    auto result = media::snapshot(player.backend);
    if (!command && result.status == 2 && !player.download && m_runtime && player.url.scheme() != "blob") {
        player.download = constructAt<MediaDownload>(memory::allocate(Pool::Image, sizeof(MediaDownload)), *this, player.url, video, Ref<net::BlobUrlEntry>());
    }
    if (player.download) {
        if (!player.fromFile) {
#if defined(__ANDROID__)
            const bool enoughBuffered = player.download->pending && player.download->accepted() && player.download->bytesWritten() >= (256u << 10);
#else
            const bool enoughBuffered = false;
#endif
            if (!command && (enoughBuffered || player.download->ready)) {
                if (void* replacement = media::createFile(player.download->path(), video, player.download->pending)) {
                    player.fromFile = true;
                    player.completeNotified = !player.download->pending;
                    media::destroy(player.backend);
                    player.backend = replacement;
                    media::configure(replacement, player.muted, player.volume);
                    media::setPlaybackRate(replacement, player.playbackRate);
                    if (player.seekTo >= 0)
                        media::seek(replacement, player.seekTo);
                    if (player.playRequested)
                        media::play(replacement);
                    result = media::snapshot(replacement);
                }
            } else if (player.download->pending) {
                result = {};
            }
        } else if (!player.completeNotified && !player.download->pending) {
            player.completeNotified = true;
#if defined(__ANDROID__)
            media::markFileComplete(player.backend);
#endif
        }
    }
    if (!command && result.status == 1 && video && isConnected(dom::asNode(element))) {
        if (auto frame = media::frame(player.backend)) {
            if (!player.frame) {
                m_document.invalidateLayoutTree();
                m_needsLayout = true;
            }
            player.frame = move(frame);
            invalidatePaint(element);
            m_needsPaint = true;
            invalidate(0);
        }
    }
    state[0] = result.status;
    state[1] = result.time;
    state[2] = result.duration;
    state[3] = result.width;
    state[4] = result.height;
    state[5] = result.playing;
    state[6] = result.ended;
    return player.url.href();
}

bool Content::scriptPresentCanvas(dom::Element* element, u32 width, u32 height, const u8* pixels)
{
    constexpr usize maximumPagePixels = 4u << 20;
    usize previous = 0;
    if (const Ref<image::Image>* found = m_canvasImages.find(element))
        previous = static_cast<usize>((*found)->info().width) * (*found)->info().height;
    usize count = static_cast<usize>(width) * height;
    if (count > maximumPagePixels - (m_canvasPixels - previous))
        return false;
    if (count) {
        Ref<image::Image> image = image::Image::createFromRgba(width, height, pixels);
        if (!image)
            return false;
        m_canvasImages.set(element, move(image));
    } else {
        m_canvasImages.remove(element);
    }
    m_canvasPixels = m_canvasPixels - previous + count;
    if (isConnected(dom::asNode(element))) {
        invalidatePaint(element);
        imageChanged(false);
    }
    return true;
}

void Content::imageChanged(bool layoutAffected)
{
    if (layoutAffected) {
        m_document.invalidateLayoutTree();
        m_needsLayout = true;
    } else {
        m_needsPaint = true;
    }
    invalidate(kInvalidationDelay);
}

void Content::invalidate(u32 delay)
{
    if (!m_visible && m_contentShown && delay < kHiddenRenderingInterval)
        delay = kHiddenRenderingInterval;
    const u64 deadline = platform::monotonicMilliseconds() + delay;
    if (m_invalidationTimer.isValid()) {
        if (deadline >= m_invalidationDeadline)
            return;
        m_network.loop.cancel(m_invalidationTimer);
    }
    m_invalidationDeadline = deadline;
    m_invalidationTimer = m_network.loop.scheduleFrame(deadline, &invalidationFired, this);
}

void Content::cssAnimationTick(void* opaque)
{
    auto& content = *static_cast<Content*>(opaque);
    content.m_cssAnimationTimer = {};
    content.m_animationFrameTime = platform::monotonicMicroseconds() / 1000.0;
    if (content.m_resolver.nextAnimationTime(content.m_animationFrameTime) > content.m_animationFrameTime) {
        content.scheduleAnimationTick();
        return;
    }
    content.elementStyleChanged();
    if (content.hasLayout() && !content.m_invalidationTimer.isValid())
        content.m_client.contentInvalidated(content);
}

void Content::invalidationFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    content.m_invalidationTimer = net::TimerId();
    if (content.m_embedder && content.defersRendering())
        return;
    if (content.hasLayout() && content.needsUpdate())
        content.m_client.contentInvalidated(content);
}

bool Content::linkAt(float x, float y, net::Url& target, StringView& context)
{
    layout::Box* root = m_layout.root();
    if (!root)
        return false;
    paint::HitResult hit;
    if (!paint::hitTest(*root, x, y, hit, m_resolver, m_scrollX, m_scrollY, &m_paintCache.svg))
        return false;
    dom::Node* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    for (dom::Element* element = node ? dom::asElement(node) : nullptr; element; element = dom::parentElement(element)) {
        if (dom::data(element) && (dom::data(element)->state & dom::kStateModal))
            break;
        if (!dom::isHtml(element) || (dom::tagId(element) != LXB_TAG_A && dom::tagId(element) != LXB_TAG_AREA) || !dom::hasAttribute(element, "href"))
            continue;
        context = dom::attribute(element, "target");
        if (!dom::hasAttribute(element, "target")) {
            for (auto* base = m_document.documentElement(); base; base = nextElementInTree(base, m_document.documentElement())) {
                if (isHtmlElement(base, LXB_TAG_BASE) && dom::hasAttribute(base, "target")) {
                    context = dom::attribute(base, "target");
                    break;
                }
            }
        }
        const StringView rel = dom::attribute(element, "rel");
        if (!context.isEmpty() && context[0] != '_' && (hasToken(rel, "noopener") || hasToken(rel, "noreferrer")))
            context = "_blank";
        return net::Url::parse(dom::attribute(element, "href").trimmedAsciiWhitespace(), &baseUrl(), target);
    }
    return false;
}

bool Content::navigateLinkTarget(StringView target, const net::Url& url)
{
    u32 id;
    return scriptOpenWindow(target.isEmpty() ? StringView("_self") : target, &url, id, true);
}

bool Content::fragmentPosition(StringView fragment, float& x, float& y) const
{
    dom::Element* root = m_document.documentElement();
    dom::Element* found = nullptr;
    for (dom::Element* element = root; element && !found; element = nextElementInTree(element, root)) {
        if (dom::attribute(element, "id") == fragment)
            found = element;
    }
    for (dom::Element* element = root; element && !found; element = nextElementInTree(element, root)) {
        if (isHtmlElement(element, LXB_TAG_A) && dom::attribute(element, "name") == fragment)
            found = element;
    }
    if (!found)
        return false;
    const dom::ElementData* data = dom::data(found);
    const layout::Box* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box)
        return false;
    const layout::Box* block = box;
    while (block && block->kind == layout::BoxKind::Inline)
        block = block->parent;
    if (!block)
        return false;
    layout::BoxGeometry geometry {};
    if (!layout::LayoutEngine::absoluteGeometry(*block, geometry, m_scrollX, m_scrollY))
        return false;
    x = geometry.x.toFloat();
    y = geometry.y.toFloat();
    if (block == box || !layout::hasBlockContainerStorage(block->kind) || !block->childrenInline())
        return true;
    const layout::InlineContent* content = layout::asBlock(block)->inlineContent;
    if (!content)
        return true;
    for (const layout::FragmentItem& item : content->fragments) {
        if (item.box == box || (item.type == layout::FragmentType::Text && content->items[item.item].box && content->items[item.item].box->parent == box)) {
            x += item.x.toFloat();
            y += item.y.toFloat();
            return true;
        }
    }
    return true;
}

bool Content::isConnected(dom::Node* node) const
{
    return dom::shadowIncludingRoot(node) == m_document.root();
}

bool Content::isClassicScript(dom::Element* element) const
{
    if (dom::hasAttribute(element, "type")) {
        StringView type = dom::attribute(element, "type").trimmedAsciiWhitespace();
        return type.isEmpty() || isJavaScriptType(type);
    }
    if (dom::hasAttribute(element, "language")) {
        StringView language = dom::attribute(element, "language").trimmedAsciiWhitespace();
        if (language.isEmpty())
            return true;
        Vector<char> type;
        type.append("text/", 5);
        type.append(language.data(), language.length());
        return isJavaScriptType(StringView(type.data(), type.size()));
    }
    return true;
}

void Content::prepareScript(dom::Element* element, bool parserInserted)
{
    bool module = dom::attribute(element, "type").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("module");
    const dom::ElementData* data = dom::data(element);
    if (!m_script || !scriptAllowsAuthorCode() || (m_kind != ContentKind::Html && m_kind != ContentKind::Xml) || (data && data->inertScript) || m_startedScripts.contains(element) || !isConnected(dom::asNode(element)) || (!module && (!isClassicScript(element) || dom::hasAttribute(element, "nomodule"))))
        return;
    bool external = dom::hasAttribute(element, "src");
    Vector<char, Pool::Dom> text;
    if (!external) {
        collectText(dom::asNode(element), text);
        if (text.isEmpty())
            return;
    }
    m_startedScripts.add(element, 1);
    if (!external && !parserInserted && !module) {
        executeScript(element, nullptr, StringView(text.data(), text.size()), m_url.href());
        return;
    }
    if (m_scriptLoads.size() >= kMaximumScripts)
        return;
    ScriptQueue queue = module ? ScriptQueue::Deferred : ScriptQueue::Parser;
    if (!parserInserted)
        queue = ScriptQueue::Dynamic;
    else if ((external || module) && dom::hasAttribute(element, "async"))
        queue = ScriptQueue::Async;
    else if (external && dom::hasAttribute(element, "defer"))
        queue = ScriptQueue::Deferred;
    ScriptLoad* load = constructAt<ScriptLoad>(memory::allocate(Pool::Script, sizeof(ScriptLoad)), *this, element, queue);
    load->module = module;
    load->credentials = dom::attribute(element, "crossorigin").equalsIgnoringAsciiCase("use-credentials");
    m_scriptLoads.push(load);
    if (!external) {
        load->body.append(text.data(), text.size());
        load->finalUrl = baseUrl().clone();
        load->accepted = true;
        load->done = true;
        if (module)
            prepareModule(*load);
        return;
    }
    load->external = true;
    StringView source = dom::attribute(element, "src").trimmedAsciiWhitespace();
    net::Url url;
    if (source.isEmpty() || !net::Url::parse(source, &baseUrl(), url)) {
        load->done = true;
        scheduleScriptTask();
        return;
    }
    net::LoadOptions options;
    options.traceNavigation = m_traceNavigation;
    options.destination = net::RequestDestination::Script;
    applyCrossOrigin(element, options);
    if (module) {
        options.mode = net::RequestMode::Cors;
        options.credentials = load->credentials ? net::CredentialsMode::Include : net::CredentialsMode::SameOrigin;
    }
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    options.siteForCookies = &scriptTopOrigin();
    options.crossSiteCookies = scriptCrossSiteCookies();
    options.initiator = &scriptOriginUrl();
    options.referrer = &m_url;
    load->finalUrl = url.clone();
    load->requestedUrl = url.clone();
    if (!load->loader.start(url, options)) {
        load->done = true;
        scheduleScriptTask();
    }
}

void Content::executeScript(dom::Element* element, const script::PreparedScript* prepared, StringView source, StringView url)
{
    if (prepared)
        m_script->evaluate(*prepared, url, element);
    else
        m_script->evaluate(source, url, element);
}

void Content::scriptLoadFinished(ScriptLoad& load)
{
    if (load.module && load.accepted)
        prepareModule(load);
    else
        load.done = !load.accepted || !prepareClassic(load);
    scheduleScriptTask();
}

bool Content::prepareClassic(ScriptLoad& load)
{
    load.prepared = m_script->prepareClassic(StringView(load.body.data(), load.body.size()), load.finalUrl.href(), load.cacheable);
    if (!load.prepared)
        return false;
    load.body = Vector<char, Pool::Script>();
    return m_script->compileInBackground(*load.prepared, &classicPrepared, &load, load.queue == ScriptQueue::Parser);
}

void Content::classicPrepared(void* context)
{
    ScriptLoad& load = *static_cast<ScriptLoad*>(context);
    load.done = true;
    load.owner.scheduleScriptTask();
}

void Content::prepareModule(ScriptLoad& load)
{
    load.preparing = true;
    load.done = false;
    if (m_script->moduleControl(load.element, "prepare", StringView(load.body.data(), load.body.size()), load.requestedUrl.href(), load.finalUrl.href(), load.credentials, load.cacheable) < 0) {
        load.accepted = false;
        load.done = true;
        load.preparing = false;
    }
    load.body = Vector<char, Pool::Script>();
}

void Content::destroyScriptLoad(ScriptLoad* load)
{
    for (usize index = 0; index < m_scriptLoads.size(); ++index) {
        if (m_scriptLoads[index] == load) {
            m_scriptLoads.remove(index);
            break;
        }
    }
    destroyAt(load);
    memory::deallocate(Pool::Script, load, sizeof(ScriptLoad));
}

void Content::scheduleScriptTask()
{
    if (!m_script || m_scriptTimer.isValid())
        return;
    m_scriptTimer = m_network.loop.schedule(0, &scriptTaskFired, this);
}

void Content::queueScrollEvent(dom::Element* element)
{
    if (!m_script || (element && !isConnected(dom::asNode(element))))
        return;
    for (auto* target : m_pendingScrollEvents) {
        if (target == element)
            return;
    }
    m_pendingScrollEvents.push(element);
    scheduleScriptTask();
}

void Content::scriptTaskFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    content.m_scriptTimer = net::TimerId();
    content.refreshDeferredFormState();
    if (content.m_frameResized) {
        content.m_frameResized = false;
        content.m_script->dispatchWindowEvent("resize");
    }
    if (content.m_colorSchemeChanged) {
        content.m_colorSchemeChanged = false;
        content.m_script->dispatchWindowEvent("colorschemechange");
    }
    if (content.m_frameGeometryChanged) {
        content.m_frameGeometryChanged = false;
        content.m_script->geometryChanged();
    }
    if (!content.m_scriptFontChanges.isEmpty()) {
        Vector<u32, Pool::Font> ids = move(content.m_scriptFontChanges);
        Vector<u32, Pool::Font> changes;
        bool relayout = false;
        for (u32 id : ids) {
            if (ScriptFont* font = content.scriptFont(id)) {
                relayout = relayout || font->member;
                changes.push(id);
                changes.push(static_cast<u32>(font->status));
            }
        }
        if (relayout) {
            content.layoutChanged();
            content.invalidate(kScriptInvalidationDelay);
        }
        content.m_script->fontFacesChanged(changes.data(), changes.size());
    }
    Vector<ImageTiming, Pool::Image> timings = move(content.m_imageTimings);
    for (const ImageTiming& timing : timings)
        content.m_script->resourceTiming(timing.url, timing.timing, "img");
    Vector<ElementEvent, Pool::Script> events = move(content.m_elementEvents);
    for (const ElementEvent& event : events) {
        if (content.imageFor(event.element) == event.picture)
            content.m_script->dispatchEvent(dom::asNode(event.element), event.success ? "load" : "error", false, false);
    }
    auto animationEvents = content.m_resolver.takeAnimationEvents();
    for (const auto& event : animationEvents) {
        if (event.type == style::AnimationEventType::PlaybackFinish)
            content.m_script->notifyAnimationFinished(event.animation);
    }
    for (const auto& event : animationEvents) {
        content.m_script->dispatchAnimationEvent(event, content.m_atoms.string(event.name));
        content.m_resolver.completeAnimationEvent(event.animation);
    }
    auto scrollTargets = move(content.m_pendingScrollEvents);
    for (auto* target : scrollTargets)
        content.m_script->dispatchEvent(target ? dom::asNode(target) : content.m_document.root(), "scroll", !target, false);
    auto scrollEnds = move(content.m_pendingScrollEnds);
    for (auto* target : scrollEnds)
        content.m_script->dispatchEvent(target ? dom::asNode(target) : content.m_document.root(), "scrollend", !target, false);
    if (content.m_streamingScripts && !content.m_parsed)
        content.advanceParser();
    content.runScripts();
}

void Content::runScripts()
{
    if (!m_script || m_runningScripts || m_parserScriptDepth)
        return;
    m_runningScripts = true;
    for (;;) {
        for (ScriptLoad* load : m_scriptLoads) {
            if (!load->module || load->done || (!load->preparing && !load->evaluating))
                continue;
            int status = m_script->moduleControl(load->element, "status");
            if (status) {
                load->done = true;
                load->accepted = load->accepted && status > 0;
                load->preparing = false;
            }
        }
        ScriptLoad* next = nullptr;
        bool blocked = false;
        for (ScriptLoad* load : m_scriptLoads) {
            if (load->queue == ScriptQueue::Async && load->done) {
                next = load;
                break;
            }
        }
        if (!next && m_parsed && !parserBlockedByStyles()) {
            static const ScriptQueue kOrderedQueues[] = { ScriptQueue::Parser, ScriptQueue::Deferred };
            for (ScriptQueue queue : kOrderedQueues) {
                for (ScriptLoad* load : m_scriptLoads) {
                    if (load->queue != queue)
                        continue;
                    if (load->done)
                        next = load;
                    else
                        blocked = true;
                    break;
                }
                if (next || blocked)
                    break;
            }
        }
        if (!next) {
            for (ScriptLoad* load : m_scriptLoads) {
                if (load->queue == ScriptQueue::Dynamic) {
                    if (load->done)
                        next = load;
                    break;
                }
            }
        }
        if (!next) {
            bool documentScriptsPending = !m_parsed;
            for (ScriptLoad* load : m_scriptLoads)
                documentScriptsPending = documentScriptsPending || load->queue == ScriptQueue::Parser || load->queue == ScriptQueue::Deferred;
            if (m_contentLoaded || documentScriptsPending)
                break;
            m_contentLoaded = true;
            platform::trace::event("dom.ready", m_traceNavigation, "doc=%u sheets=%u images=%u scripts=%u", m_documentId, m_pendingSheets, m_pendingImages, static_cast<unsigned>(m_scriptLoads.size()));
            m_navigationTiming.contentLoadedStart = platform::monotonicMicroseconds();
            m_script->documentLoaded();
            m_navigationTiming.contentLoadedEnd = platform::monotonicMicroseconds();
            continue;
        }
        dom::Element* element = next->element;
        if (next->module && next->accepted && !next->evaluating) {
            next->evaluating = true;
            next->done = false;
            if (m_script->moduleControl(element, "evaluate") < 0) {
                next->accepted = false;
                next->done = true;
            }
            continue;
        }
        bool external = next->external;
        bool accepted = next->accepted;
        bool module = next->module;
        Vector<char, Pool::Script> body = move(next->body);
        Ref<script::PreparedScript> prepared = move(next->prepared);
        net::Url url = move(next->finalUrl);
        destroyScriptLoad(next);
        if (!module && accepted && isConnected(dom::asNode(element))) {
            m_ignoreDestructiveWrites = external;
            executeScript(element, prepared.get(), StringView(body.data(), body.size()), url.href());
            m_ignoreDestructiveWrites = false;
        }
        if (external || (module && !accepted))
            m_script->dispatchEvent(dom::asNode(element), accepted ? "load" : "error", false, false);
    }
    m_runningScripts = false;
    checkLoadEvent();
}

bool Content::imagesBlockLoad() const
{
    if (!m_pendingImages)
        return false;
    bool blocked = false;
    m_elementImages.forEach([&](void* const& key, image::Image* const& picture) {
        auto* element = static_cast<dom::Element*>(key);
        if (!blocked && !picture->isComplete() && isConnected(dom::asNode(element)) && !shouldLazyLoad(element))
            blocked = true;
    });
    return blocked;
}

void Content::checkLoadEvent()
{
    if (!m_parsed || (m_script && !m_contentLoaded) || m_windowLoaded || m_pendingSheets || imagesBlockLoad() || !m_elementEvents.isEmpty() || !m_scriptLoads.isEmpty() || framesLoading())
        return;
    m_windowLoaded = true;
    platform::trace::event("window.loaded", m_traceNavigation, "doc=%u", m_documentId);
    m_navigationTiming.complete = platform::monotonicMicroseconds();
    m_navigationTiming.loadStart = m_navigationTiming.complete;
    if (m_script)
        m_script->windowLoaded();
    m_navigationTiming.loadEnd = platform::monotonicMicroseconds();
    if (m_script)
        m_script->navigationTimingReady();
    m_client.contentLoadComplete(*this);
}

void Content::scriptInserted(dom::Node* node)
{
    if (!node || (!m_parsed && !m_streamingScripts))
        return;
    if (dom::isElement(node)) {
        Vector<dom::Node*> roots;
        roots.push(node);
        while (!roots.isEmpty()) {
            dom::Node* root = roots.last();
            roots.pop();
            for (dom::Node* current = root; current; current = dom::nextInTree(root, current)) {
                if (!dom::isElement(current))
                    continue;
                dom::Element* element = dom::asElement(current);
                if (!m_parsed)
                    m_discoveredParserElements.set(element, true);
                discoverElement(element, true);
                if (dom::Node* shadow = dom::shadowRoot(element))
                    roots.push(shadow);
            }
        }
    } else if (dom::Element* parent = node->parent && dom::isElement(node->parent) ? dom::asElement(node->parent) : nullptr) {
        u32 tag = dom::tagId(parent);
        if (tag == LXB_TAG_SCRIPT || tag == LXB_TAG_STYLE || (tag == LXB_TAG_TITLE && dom::isHtml(parent)))
            discoverElement(parent, true);
    }
    styleChanged();
}

void Content::scriptAttributeChanged(dom::Element* element, StringView name)
{
    if (name == "ontouchstart" || name == "ontouchmove")
        m_touchMapDirty = true;
    if (!m_parsed && !m_streamingScripts)
        return;
    if (!dom::isHtml(element)) {
        if (dom::tagId(element) == LXB_TAG_SCRIPT && (name == StringView("href") || name == StringView("src")))
            prepareScript(element, false);
        else if (isSvgImage(element) && (name == "href" || name == "xlink:href" || name == "crossorigin"))
            addImage(element);
        return;
    }
    switch (dom::tagId(element)) {
    case LXB_TAG_IMG:
        if (name == "src" || name == "srcset" || name == "sizes" || name == "loading" || name == "crossorigin")
            addImage(element);
        break;
    case LXB_TAG_INPUT:
        if ((name == StringView("src") || name == StringView("type")) && dom::attribute(element, "type").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("image"))
            addImage(element);
        break;
    case LXB_TAG_IFRAME:
        if (isConnected(dom::asNode(element)) && (name == "srcdoc" || (name == "src" && !dom::hasAttribute(element, "srcdoc")))) {
            if (Frame* frame = frameFor(element))
                frame->attributesChanged();
            else
                addFrame(element);
        }
        break;
    case LXB_TAG_SOURCE:
        if (dom::Element* parent = dom::parentElement(element)) {
            if (isHtmlElement(parent, LXB_TAG_PICTURE)) {
                for (dom::Element* child = dom::firstElementChild(dom::asNode(parent)); child; child = dom::nextElementSibling(child)) {
                    if (isHtmlElement(child, LXB_TAG_IMG))
                        addImage(child);
                }
            }
        }
        break;
    case LXB_TAG_LINK:
        if (name == StringView("href") || name == StringView("rel") || name == StringView("media") || name == StringView("type") || name == StringView("disabled") || name == StringView("as")) {
            if (name == StringView("media")) {
                if (Sheet* sheet = sheetFor(element))
                    sheet->media = parseMedia(dom::attribute(element, "media"));
            } else if (isConnected(dom::asNode(element))) {
                addLinkedSheet(element);
                preloadModule(element);
            }
        }
        break;
    case LXB_TAG_STYLE:
        if (name == StringView("media") || name == StringView("type"))
            addInlineSheet(element);
        break;
    case LXB_TAG_SCRIPT:
        if (name == StringView("src"))
            prepareScript(element, false);
        break;
    case LXB_TAG_META:
    case LXB_TAG_BASE:
        if (isConnected(dom::asNode(element)))
            discoverElement(element, true);
        break;
    default:
        break;
    }
}

static bool formStateElement(dom::Node* node)
{
    if (!node || !dom::isElement(node) || !dom::isHtml(dom::asElement(node)))
        return false;
    switch (dom::tagId(dom::asElement(node))) {
    case LXB_TAG_INPUT:
    case LXB_TAG_SELECT:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_OPTION:
    case LXB_TAG_OPTGROUP:
    case LXB_TAG_DATALIST:
    case LXB_TAG_BUTTON:
    case LXB_TAG_OUTPUT:
    case LXB_TAG_FIELDSET:
    case LXB_TAG_LEGEND:
    case LXB_TAG_FORM:
    case LXB_TAG_SLOT:
        return true;
    default:
        return false;
    }
}

static bool formStateContainer(dom::Node* node)
{
    if (!node || !dom::isElement(node) || !dom::isHtml(dom::asElement(node)))
        return false;
    switch (dom::tagId(dom::asElement(node))) {
    case LXB_TAG_SELECT:
    case LXB_TAG_OPTION:
    case LXB_TAG_OPTGROUP:
    case LXB_TAG_DATALIST:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_OUTPUT:
    case LXB_TAG_FIELDSET:
    case LXB_TAG_FORM:
    case LXB_TAG_SLOT:
        return true;
    default:
        return false;
    }
}

static bool ownsOnlyItsFormState(dom::Node* node)
{
    if (!dom::isElement(node) || !dom::isHtml(dom::asElement(node)))
        return false;
    dom::Element* element = dom::asElement(node);
    if (dom::hasAttribute(element, "form"))
        return false;
    switch (dom::tagId(element)) {
    case LXB_TAG_BUTTON:
    case LXB_TAG_TEXTAREA:
        return true;
    case LXB_TAG_INPUT:
        return !dom::attribute(element, "type").equalsIgnoringAsciiCase("radio");
    default:
        return false;
    }
}

static bool affectsFormStructure(dom::Node* node)
{
    return (formStateElement(node) && !ownsOnlyItsFormState(node)) || formStateContainer(node->parent);
}

void Content::invalidateMutationStyle(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change)
{
    using script::Mutation;
    switch (mutation) {
    case Mutation::Document:
        m_document.invalidateLayoutTree();
        m_resolver.invalidateAll("document");
        platform::trace::event("dom.document_mutation", m_traceNavigation, "tag=%u attribute=%.*s", node && dom::isElement(node) ? static_cast<unsigned>(dom::tagId(dom::asElement(node))) : 0,
            change ? static_cast<int>(change->name.length()) : 0, change ? change->name.data() : "");
        break;
    case Mutation::FormControl:
        m_document.noteLayoutChange(node);
        m_resolver.invalidateFormControl(dom::asElement(node));
        break;
    case Mutation::Attribute:
        m_document.noteLayoutChange(node);
        if (change)
            m_resolver.invalidateAttribute(dom::asElement(node), change->name);
        else
            m_resolver.invalidateElement(dom::asElement(node));
        break;
    case Mutation::ClassAttribute:
        if (change)
            m_resolver.invalidateClasses(dom::asElement(node), change->previousClasses, change->previousClassCount);
        else
            m_resolver.invalidateElement(dom::asElement(node));
        break;
    case Mutation::InlineStyle:
        m_resolver.invalidateInlineStyle(dom::asElement(node));
        break;
    case Mutation::Insertion:
        m_document.noteLayoutInsertion(node);
        if (affectsFormStructure(node))
            m_resolver.invalidateAll("form");
        else
            m_resolver.invalidateInsertion(node);
        break;
    case Mutation::Removal:
        break;
    case Mutation::Children:
        m_document.noteLayoutChange(node);
        if (formStateContainer(node))
            m_resolver.invalidateAll("form");
        else
            m_resolver.invalidateChildren(node);
        break;
    }
}

void Content::scriptWillRemove(dom::Node* node)
{
    if (m_runtime)
        m_unfinishedTask = m_runtime->taskSequence();
    m_document.noteLayoutChange(node);
    if (affectsFormStructure(node))
        m_resolver.invalidateAll("form");
    else
        m_resolver.invalidateRemoval(node);
    styleChanged();
}

void Content::scriptMutated(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change)
{
    if (m_runtime)
        m_unfinishedTask = m_runtime->taskSequence();
    refreshXmlSheets();
    m_document.pruneTopLayer();
    pruneFrames();
    m_refreshImages = true;
    if (!m_windowLoaded)
        scheduleScriptTask();
    if (m_focusedControl && !isConnected(dom::asNode(m_focusedControl)))
        scriptFocus(m_focusedControl, false);
    else if (m_focusedControl)
        publishTextInput();
    invalidateMutationStyle(node, mutation, change);
    const auto& rules = m_resolver.rules();
    const bool classChange = mutation == script::Mutation::ClassAttribute
        && !rules.hasPseudoRules(css::PseudoElement::Marker) && !rules.hasPseudoRules(css::PseudoElement::Backdrop);
    if (mutation == script::Mutation::InlineStyle || classChange) {
        if (node && node->ns == LXB_NS_SVG)
            m_paintCache.noteSvgMutation();
        elementStyleChanged();
    } else {
        styleChanged();
    }
    if (hasLayout())
        invalidate(kScriptInvalidationDelay);
}

float Content::scriptElementMetric(dom::Element* element, u32 metric)
{
    if (metric > 5 || !isConnected(dom::asNode(element)))
        return 0;
    ensureLayout();
    const dom::ElementData* data = dom::data(element);
    const layout::Box* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box || box->kind == layout::BoxKind::Inline)
        return 0;
    if (metric == 2)
        return box->border.left.toFloat();
    if (metric == 3)
        return box->border.top.toFloat();
    bool root = element == m_document.documentElement();
    bool quirksBody = m_document.quirks() && isHtmlElement(element, LXB_TAG_BODY);
    if (root || quirksBody) {
        if (metric == 0)
            return layoutViewportWidth();
        if (metric == 1)
            return m_screen.width > 0 ? m_screen.height * layoutViewportWidth() / m_screen.width : 0;
        return metric == 4 ? contentWidth() : contentHeight();
    }
    if (metric == 0)
        return (box->width - box->border.horizontal()).toFloat();
    if (metric == 1)
        return (box->height - box->border.vertical()).toFloat();
    layout::LayoutUnit width;
    layout::LayoutUnit height;
    m_layout.scrollExtent(*box, width, height);
    return metric == 4 ? width.toFloat() : height.toFloat();
}

void Content::scriptElementScrollPosition(dom::Element* element, float& x, float& y)
{
    if (!isConnected(dom::asNode(element)))
        return;
    ensureLayout();
    auto* data = dom::data(element);
    auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    bool root = element == m_document.documentElement();
    bool quirksBody = m_document.quirks() && isHtmlElement(element, LXB_TAG_BODY) && box && !box->has(layout::kBoxClipsOverflow);
    if ((root && !m_document.quirks()) || quirksBody)
        scriptScrollPosition(x, y);
    else if (box && !root)
        layout::LayoutEngine::scrollOffset(*box, x, y);
}

PlanePoint Content::scriptElementScrollTo(dom::Element* element, float x, float y, script::ScrollBehavior behavior)
{
    if (!isConnected(dom::asNode(element)))
        return {};
    ensureLayout();
    auto* data = dom::data(element);
    if (!data || !data->box)
        return {};
    auto* box = static_cast<const layout::Box*>(data->box);
    bool root = element == m_document.documentElement();
    bool quirksBody = m_document.quirks() && isHtmlElement(element, LXB_TAG_BODY) && !box->has(layout::kBoxClipsOverflow);
    if ((root && !m_document.quirks()) || quirksBody) {
        const auto environment = mediaEnvironment();
        x = isfinite(x) ? fmaxf(0, fminf(contentWidth() - environment.viewportWidth, x)) : 0;
        y = isfinite(y) ? fmaxf(0, fminf(contentHeight() - environment.viewportHeight, y)) : 0;
        scriptScrollTo(isfinite(x) ? x : 0, isfinite(y) ? y : 0, behavior);
        return { x, y };
    }
    if (root)
        return {};
    clampScrollPosition(box, x, y);
    if (!scheduleSmoothScroll(element, data->scrollX, data->scrollY, x, y, behavior))
        applyElementScroll(element, x, y);
    return { x, y };
}

bool Content::scriptScrollPortRect(dom::Element* element, PlaneRect& rect, bool toLocal)
{
    sampleIndependentAnimations(element);
    ensureLayout();
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box)
        return false;
    const auto transform = PlaneTransform::translation(-m_scrollX, -m_scrollY)
        * layout::LayoutEngine::absoluteTransform(*box, m_scrollX, m_scrollY);
    auto mapping = transform;
    if (toLocal && !transform.inverse(mapping))
        return false;
    rect = mapping.bounds(rect.x, rect.y, rect.width, rect.height);
    return true;
}

dom::Element* Content::scriptFixedScrollScope(dom::Element* element)
{
    ensureLayout();
    const auto* data = dom::data(element);
    auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    for (; box; box = box->parent) {
        if (layout::isViewportFixed(*box) && dom::isElement(box->node))
            return dom::asElement(box->node);
    }
    return nullptr;
}

void Content::clampScrollPosition(const layout::Box* box, float& x, float& y)
{
    layout::LayoutUnit limitX, limitY;
    if (box)
        m_layout.scrollRange(*box, limitX, limitY);
    auto clamp = [](float value, float limit) {
        if (!isfinite(value))
            return 0.0f;
        return layout::LayoutUnit::fromFloat(fmaxf(fminf(0, limit), fminf(fmaxf(0, limit), value))).toFloat();
    };
    x = clamp(x, limitX.toFloat());
    y = clamp(y, limitY.toFloat());
}

void Content::applyElementScroll(dom::Element* element, float x, float y)
{
    auto* data = dom::data(element);
    if (data->scrollX == x && data->scrollY == y)
        return;
    if (!data->scrollX && !data->scrollY) {
        m_scrolledElements.push(element);
    } else if (!x && !y) {
        for (usize index = 0; index < m_scrolledElements.size(); ++index) {
            if (m_scrolledElements[index] == element) {
                m_scrolledElements.removeUnordered(index);
                break;
            }
        }
    }
    data->scrollX = x;
    data->scrollY = y;
    m_touchMapDirty = true;
    if (element == m_delegatedScroller.element && !m_applyingPannedScroll)
        m_client.contentPanMoved(*this, paint::scrollerIdentity(element), x, y);
    invalidatePaint(element);
    if (m_layout.hasStickyContent() && !m_anchorsDetached)
        m_paintCache.clear();
    m_needsPaint = true;
    m_scrollNeedsPaint = true;
    m_frameGeometryChanged = true;
    queueScrollEvent(element);
    resumeLazyImages();
    invalidate(kScriptInvalidationDelay);
}

dom::Element* Content::scriptElementAt(float x, float y)
{
    float width = layoutViewportWidth();
    float height = m_screen.width > 0 ? m_screen.height * width / m_screen.width : 0;
    if (!(x >= 0 && y >= 0 && x < width && y < height))
        return nullptr;
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    paint::HitResult hit;
    if (!m_layout.root() || !paint::hitTest(*m_layout.root(), x + m_scrollX, y + m_scrollY, hit, m_resolver, m_scrollX, m_scrollY, &m_paintCache.svg))
        return nullptr;
    dom::Node* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    return node ? dom::asElement(node) : nullptr;
}

void Content::scriptElementsAt(float x, float y, Vector<dom::Element*>& elements)
{
    float width = layoutViewportWidth();
    float height = m_screen.width > 0 ? m_screen.height * width / m_screen.width : 0;
    if (!(x >= 0 && y >= 0 && x < width && y < height))
        return;
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    if (!m_layout.root())
        return;
    Vector<dom::Node*> nodes;
    paint::hitTestAll(*m_layout.root(), x + m_scrollX, y + m_scrollY, nodes, m_resolver, m_scrollX, m_scrollY, &m_paintCache.svg);
    auto add = [&](dom::Element* element) {
        for (dom::Element* existing : elements) {
            if (existing == element)
                return;
        }
        elements.emplace(element);
    };
    for (dom::Node* node : nodes) {
        while (node && !dom::isElement(node))
            node = node->parent;
        if (node)
            add(dom::asElement(node));
    }
    dom::Element* root = m_document.documentElement();
    if (root && (elements.isEmpty() || elements[elements.size() - 1] != root))
        add(root);
}

void Content::scriptResizeGeometry(dom::Element* element, double values[9])
{
    if (!isConnected(dom::asNode(element)))
        return;
    ensureLayout();
    const dom::ElementData* data = dom::data(element);
    const layout::Box* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box || box->kind == layout::BoxKind::Inline || box->kind == layout::BoxKind::LineBreak)
        return;
    double width = box->contentWidth().toFloat();
    double height = box->contentHeight().toFloat();
    width = width > 0 ? width : 0;
    height = height > 0 ? height : 0;
    values[0] = box->padding.left.toFloat();
    values[1] = box->padding.top.toFloat();
    values[2] = width;
    values[3] = height;
    values[4] = box->width.toFloat();
    values[5] = box->height.toFloat();
    layout::BoxGeometry geometry {};
    layout::LayoutEngine::absoluteGeometry(*box, geometry);
    double x = geometry.x.toFloat() + box->border.left.toFloat() + values[0];
    double y = geometry.y.toFloat() + box->border.top.toFloat() + values[1];
    double ratio = m_screen.pixelRatio > 0 ? m_screen.pixelRatio : 1;
    values[6] = round((x + width) * ratio) - round(x * ratio);
    values[7] = round((y + height) * ratio) - round(y * ratio);
    values[8] = box->computed().text().writingMode != style::Keyword::HorizontalTb;
}

void Content::scriptElementRects(dom::Element* element, Vector<float, Pool::Script>& rects)
{
    if (!isConnected(dom::asNode(element)))
        return;
    sampleIndependentAnimations(element);
    ensureLayout();
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    auto append = [&](const PlaneRect& rect) {
        const float values[] { rect.x, rect.y, rect.width, rect.height };
        rects.append(values, 4);
    };
    if (!box) {
        if (const auto* frame = svgLayoutRoot(element)) {
            auto* root = dom::asElement(frame->node);
            const auto transform = layout::LayoutEngine::absoluteTransform(*frame, m_scrollX, m_scrollY)
                * PlaneTransform::translation((frame->border.left + frame->padding.left).toFloat(),
                    (frame->border.top + frame->padding.top).toFloat());
            PlaneRect bounds;
            if (paint::inlineSvgBounds(root, element, frame->contentWidth().toFloat(), frame->contentHeight().toFloat(), transform, bounds, m_resolver, &m_paintCache.svg))
                append(bounds);
        }
        return;
    }
    if (box->kind != layout::BoxKind::Inline && box->kind != layout::BoxKind::LineBreak) {
        const auto transform = layout::LayoutEngine::absoluteTransform(*box, m_scrollX, m_scrollY);
        const auto bounds = transform.bounds(0, 0, box->width.toFloat(), box->height.toFloat());
        append(bounds);
        return;
    }

    const auto* block = box->parent;
    while (block && !(layout::hasBlockContainerStorage(block->kind) && block->childrenInline()))
        block = block->parent;
    if (!block)
        return;
    const auto* content = layout::asBlock(block)->inlineContent;
    if (!content)
        return;
    float x, y;
    layout::LayoutEngine::scrollOffset(*block, x, y);
    layout::LayoutUnit stickyX, stickyY;
    layout::LayoutEngine::inlineStickyOffset(box, m_scrollX, m_scrollY, stickyX, stickyY);
    const auto transform = layout::LayoutEngine::absoluteTransform(*block, m_scrollX, m_scrollY)
        * PlaneTransform::translation(stickyX.toFloat() - x, stickyY.toFloat() - y);
    for (const auto& item : content->fragments) {
        if (item.type != layout::FragmentType::InlineBox || item.box != box)
            continue;
        const auto fragment = transform.bounds(item.x.toFloat(), item.y.toFloat(), item.width.toFloat(), item.height.toFloat());
        append(fragment);
    }
}

dom::Node* Content::scriptSelectionLine(dom::Node* node, u32& offset, bool forward, u32 movement)
{
    if (!node || node->type != LXB_DOM_NODE_TYPE_TEXT || !isConnected(node))
        return nullptr;
    ensureLayout();
    auto* box = static_cast<layout::TextBox*>(node->user);
    if (!box || !box->offsetRunCount)
        return nullptr;
    auto* block = box->parent;
    while (block && !(layout::hasBlockContainerStorage(block->kind) && block->childrenInline()))
        block = block->parent;
    auto* content = block ? layout::asBlock(block)->inlineContent : nullptr;
    if (!content)
        return nullptr;
    const bool boundary = movement == 1;
    const bool visual = movement == 2;
    const auto rendered = layout::renderedTextOffset(*content, *box, offset, false);
    usize line = 0, currentLine = ~static_cast<usize>(0);
    float inlinePosition = 0;
    for (usize index = 0; index < content->fragments.size(); ++index) {
        const auto& fragment = content->fragments[index];
        if (fragment.type == layout::FragmentType::Line)
            line = index;
        if (fragment.type == layout::FragmentType::Text && fragment.box == box && rendered >= fragment.start && rendered <= fragment.end) {
            currentLine = line;
            const auto region = layout::textFragmentRegion(*content, fragment, rendered, rendered, true);
            inlinePosition = content->vertical ? region.y.toFloat() : region.x.toFloat();
            break;
        }
    }
    if (currentLine == ~static_cast<usize>(0))
        return nullptr;
    usize targetLine = currentLine;
    if (!boundary && !visual) {
        targetLine = ~static_cast<usize>(0);
        for (usize index = 0; index < content->fragments.size(); ++index) {
            if (content->fragments[index].type != layout::FragmentType::Line)
                continue;
            if (forward && index > currentLine) { targetLine = index; break; }
            if (!forward && index < currentLine) targetLine = index;
        }
        if (targetLine == ~static_cast<usize>(0)) {
            auto* root = dom::treeRoot(node);
            dom::Node* candidate = nullptr;
            bool after = false;
            for (auto* item = root; item; item = dom::nextInTree(root, item)) {
                if (item->type != LXB_DOM_NODE_TYPE_TEXT || !item->user)
                    continue;
                auto* textBox = static_cast<layout::TextBox*>(item->user);
                auto* parent = textBox->parent;
                while (parent && !(layout::hasBlockContainerStorage(parent->kind) && parent->childrenInline()))
                    parent = parent->parent;
                if (item == node) {
                    if (!forward) break;
                    after = true;
                    continue;
                }
                if (parent == block || !parent)
                    continue;
                if (forward) {
                    if (!after) continue;
                    candidate = item;
                    break;
                }
                candidate = item;
            }
            if (!candidate)
                return nullptr;
            auto* targetBox = static_cast<layout::TextBox*>(candidate->user);
            auto* targetBlock = targetBox->parent;
            while (targetBlock && !(layout::hasBlockContainerStorage(targetBlock->kind) && targetBlock->childrenInline()))
                targetBlock = targetBlock->parent;
            auto* nextContent = targetBlock ? layout::asBlock(targetBlock)->inlineContent : nullptr;
            if (!nextContent || nextContent->vertical != content->vertical)
                return nullptr;
            const auto& current = content->fragments[currentLine];
            float oldScrollX, oldScrollY, newScrollX, newScrollY;
            layout::LayoutEngine::scrollOffset(*block, oldScrollX, oldScrollY);
            layout::LayoutEngine::scrollOffset(*targetBlock, newScrollX, newScrollY);
            const auto from = layout::LayoutEngine::absoluteTransform(*block, m_scrollX, m_scrollY)
                * PlaneTransform::translation(-oldScrollX, -oldScrollY);
            const auto to = layout::LayoutEngine::absoluteTransform(*targetBlock, m_scrollX, m_scrollY)
                * PlaneTransform::translation(-newScrollX, -newScrollY);
            PlaneTransform inverse;
            if (!to.inverse(inverse))
                return nullptr;
            const auto absolute = from.map(content->vertical ? current.x.toFloat() : inlinePosition,
                content->vertical ? inlinePosition : current.y.toFloat());
            const auto point = inverse.map(absolute.x, absolute.y);
            inlinePosition = content->vertical ? point.y : point.x;
            content = nextContent;
            for (usize index = 0; index < content->fragments.size(); ++index) {
                if (content->fragments[index].type == layout::FragmentType::Line) {
                    targetLine = index;
                    if (forward) break;
                }
            }
            if (targetLine == ~static_cast<usize>(0))
                return nullptr;
        }
    }
    const layout::TextBox* target = nullptr;
    u32 targetOffset = 0;
    float distance = INFINITY;
    for (usize index = targetLine + 1; index < content->fragments.size(); ++index) {
        const auto& fragment = content->fragments[index];
        if (fragment.type == layout::FragmentType::Line)
            break;
        if (fragment.type != layout::FragmentType::Text || !fragment.box->node || fragment.box->has(layout::kBoxGenerated))
            continue;
        const auto* textBox = layout::asText(fragment.box);
        if (dom::treeRoot(textBox->node) != dom::treeRoot(node))
            continue;
        bool selectable = true;
        for (const auto* ancestor = fragment.box; ancestor; ancestor = ancestor->parent) {
            if (ancestor->computed().rare().userSelect == style::Keyword::None) { selectable = false; break; }
        }
        if (!selectable)
            continue;
        for (u32 position = fragment.start;;) {
            const auto region = layout::textFragmentRegion(*content, fragment, position, position, true);
            const auto coordinate = content->vertical ? region.y.toFloat() : region.x.toFloat();
            const auto candidate = boundary ? forward ? -static_cast<float>(position) : static_cast<float>(position)
                : visual ? (coordinate - inlinePosition) * (forward ? 1 : -1) : fabsf(coordinate - inlinePosition);
            if ((!visual || candidate > 0.01f) && (!target || candidate < distance)) {
                target = textBox;
                targetOffset = position;
                distance = candidate;
            }
            if (position == fragment.end)
                break;
            const auto next = text::nextGraphemeBoundary(content->text.data(), content->text.size(), position);
            position = next > position && next < fragment.end ? next : fragment.end;
        }
    }
    if (!target)
        return nullptr;
    u32 low = 0;
    u32 high = content->offsetRuns[target->firstOffsetRun + target->offsetRunCount - 1].sourceEnd;
    while (low < high) {
        const auto middle = low + (high - low) / 2;
        if (layout::renderedTextOffset(*content, *target, middle, false) < targetOffset) low = middle + 1;
        else high = middle;
    }
    offset = low;
    return target->node;
}

dom::Node* Content::scriptCaretAt(float x, float y, u32& offset)
{
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    const auto* root = m_layout.root();
    paint::HitResult hit {};
    if (!root || !paint::hitTest(*m_layout.root(), x + m_scrollX, y + m_scrollY, hit, m_resolver, m_scrollX, m_scrollY, &m_paintCache.svg)
        || !hit.box || hit.box->kind != layout::BoxKind::Text || hit.box->has(layout::kBoxGenerated))
        return nullptr;
    const auto* box = layout::asText(hit.box);
    if (!box->node || !box->offsetRunCount)
        return nullptr;
    const auto* block = box->parent;
    while (block && !(layout::hasBlockContainerStorage(block->kind) && block->childrenInline()))
        block = block->parent;
    const auto* content = block ? layout::asBlock(block)->inlineContent : nullptr;
    if (!content)
        return nullptr;
    for (const auto* ancestor = box->parent; ancestor; ancestor = ancestor->parent) {
        if (ancestor->computed().rare().userSelect == style::Keyword::None)
            return nullptr;
        if (ancestor->node && dom::isElement(ancestor->node) && dom::isFormControl(dom::asElement(ancestor->node)))
            return nullptr;
    }
    float scrollX, scrollY;
    layout::LayoutEngine::scrollOffset(*block, scrollX, scrollY);
    layout::LayoutUnit stickyX, stickyY;
    layout::LayoutEngine::inlineStickyOffset(box->parent, m_scrollX, m_scrollY, stickyX, stickyY);
    const auto transform = layout::LayoutEngine::absoluteTransform(*block, m_scrollX, m_scrollY)
        * PlaneTransform::translation(stickyX.toFloat() - scrollX, stickyY.toFloat() - scrollY);
    PlaneTransform inverse;
    if (!transform.inverse(inverse))
        return nullptr;
    const auto point = inverse.map(x + m_scrollX, y + m_scrollY);
    for (const auto& fragment : content->fragments) {
        if (fragment.type != layout::FragmentType::Text || fragment.box != box || point.x < fragment.x.toFloat()
            || point.x > (fragment.x + fragment.width).toFloat() || point.y < fragment.y.toFloat()
            || point.y > (fragment.y + fragment.height).toFloat())
            continue;
        const bool reversed = bool(fragment.bidiLevel & 1) != content->sidewaysLeft;
        const float coordinate = content->vertical ? point.y : point.x;
        auto caret = [&](u32 source) {
            const auto rendered = layout::renderedTextOffset(*content, *box, source, false);
            const auto region = layout::textFragmentRegion(*content, fragment, rendered, rendered, true);
            return content->vertical ? region.y.toFloat() : region.x.toFloat();
        };
        u32 first = 0;
        u32 last = content->offsetRuns[box->firstOffsetRun + box->offsetRunCount - 1].sourceEnd;
        while (last > first + 1) {
            const auto middle = first + (last - first) / 2;
            if ((caret(middle) < coordinate) != reversed)
                first = middle;
            else
                last = middle;
        }
        offset = fabsf(caret(first) - coordinate) <= fabsf(caret(last) - coordinate) ? first : last;
        return box->node;
    }
    return nullptr;
}

void Content::scriptSelection(dom::Node* first, u32 firstOffset, dom::Node* last, u32 lastOffset)
{
    m_pageSelection = { { first, firstOffset }, { last, lastOffset } };
    m_paintCache.clear();
    m_needsPaint = true;
    invalidate(kInvalidationDelay);
}

void Content::scriptTextRects(dom::Node* node, u32 start, u32 end, Vector<float, Pool::Script>& rects)
{
    if (!isConnected(node))
        return;
    sampleIndependentAnimations(node->parent && dom::isElement(node->parent) ? dom::asElement(node->parent) : nullptr);
    ensureLayout();
    const auto* box = static_cast<const layout::TextBox*>(node->user);
    if (!box || !box->offsetRunCount)
        return;
    const auto* block = box->parent;
    while (block && !(layout::hasBlockContainerStorage(block->kind) && block->childrenInline()))
        block = block->parent;
    if (!block)
        return;
    const auto* content = layout::asBlock(block)->inlineContent;
    if (!content)
        return;
    float scrollX, scrollY;
    layout::LayoutEngine::scrollOffset(*block, scrollX, scrollY);
    layout::LayoutUnit stickyX, stickyY;
    layout::LayoutEngine::inlineStickyOffset(box->parent, m_scrollX, m_scrollY, stickyX, stickyY);
    const auto transform = layout::LayoutEngine::absoluteTransform(*block, m_scrollX, m_scrollY)
        * PlaneTransform::translation(stickyX.toFloat() - scrollX, stickyY.toFloat() - scrollY);

    const bool collapsed = start == end;
    start = layout::renderedTextOffset(*content, *box, start, false);
    end = layout::renderedTextOffset(*content, *box, end, !collapsed);
    if (!collapsed && end <= start)
        return;

    Vector<const layout::FragmentItem*, Pool::Script> fragments;
    for (const auto& fragment : content->fragments) {
        if (fragment.type != layout::FragmentType::Text || fragment.box != box)
            continue;
        if (collapsed ? start >= fragment.start && start <= fragment.end : end > fragment.start && start < fragment.end) {
            usize index = fragments.size();
            fragments.push(&fragment);
            while (index && fragments[index - 1]->start > fragment.start) {
                fragments[index] = fragments[index - 1];
                --index;
            }
            fragments[index] = &fragment;
        }
    }
    for (const auto* fragment : fragments) {
        const auto region = layout::textFragmentRegion(*content, *fragment, start, end, collapsed);
        const auto bounds = transform.bounds(region.x.toFloat(), region.y.toFloat(), region.width.toFloat(), region.height.toFloat());
        const float values[] { bounds.x, bounds.y, bounds.width, bounds.height };
        rects.append(values, 4);
        if (collapsed)
            break;
    }
}

bool Content::scriptElementRect(dom::Element* element, float rect[4])
{
    rect[0] = rect[1] = rect[2] = rect[3] = 0;
    Vector<float, Pool::Script> rects;
    scriptElementRects(element, rects);
    if (rects.isEmpty())
        return false;

    memcpy(rect, rects.data(), 4 * sizeof(float));
    bool hasArea = false;
    float left = 0, top = 0, right = 0, bottom = 0;
    for (usize index = 0; index < rects.size(); index += 4) {
        const float* fragment = rects.data() + index;
        if (!fragment[2] || !fragment[3])
            continue;
        float x = fragment[0], y = fragment[1];
        if (!hasArea) {
            left = x;
            top = y;
            right = x + fragment[2];
            bottom = y + fragment[3];
            hasArea = true;
            continue;
        }
        left = fminf(left, x);
        top = fminf(top, y);
        right = fmaxf(right, x + fragment[2]);
        bottom = fmaxf(bottom, y + fragment[3]);
    }
    if (hasArea) {
        rect[0] = left;
        rect[1] = top;
        rect[2] = right - left;
        rect[3] = bottom - top;
    }
    return true;
}

void Content::scriptViewport(script::ViewportMetrics& metrics)
{
    float width = layoutViewportWidth();
    metrics.width = width;
    metrics.height = m_screen.width > 0 ? m_screen.height * width / m_screen.width : 0;
    metrics.pixelRatio = m_screen.pixelRatio > 0 ? m_screen.pixelRatio : 1;
    metrics.screenWidth = m_screen.width;
    metrics.screenHeight = m_screen.height;
}

bool Content::scriptMatchMedia(StringView query)
{
    StringView trimmed = query.trimmedAsciiWhitespace();
    if (trimmed.isEmpty())
        return true;
    Arena arena(Pool::Style, 1024);
    css::TokenList tokens;
    css::tokenize(trimmed, arena, tokens);
    const css::MediaQueryList* list = css::parseMediaQueryList(tokens, trimmed, css::TokenRange { 0, static_cast<u32>(tokens.size()) }, arena);
    return !list || css::evaluateMediaQueryList(list, mediaEnvironment());
}

void Content::scriptNavigate(const net::Url& url, bool replace)
{
    NavigationRequest request;
    request.url = url.clone();
    request.initiator = scriptOriginUrl().clone();
    request.referrer = m_url.clone();
    request.referrerPolicy = m_documentReferrerPolicy;
    request.replace = replace;
    m_client.contentNavigate(*this, move(request));
}

void Content::scriptSubmit(const net::Url& url, StringView body, StringView contentType)
{
    NavigationRequest request;
    request.url = url.clone();
    request.initiator = scriptOriginUrl().clone();
    request.referrer = m_url.clone();
    request.referrerPolicy = m_documentReferrerPolicy;
    request.post = true;
    request.body.append(reinterpret_cast<const u8*>(body.data()), body.length());
    request.contentType.append(contentType.data(), contentType.length());
    m_client.contentNavigate(*this, move(request));
}

void Content::scriptReload()
{
    m_client.contentReload(*this);
}

void Content::scriptHistory(i32 delta)
{
    m_client.contentTraverse(*this, delta);
}

bool Content::scriptPushState(const net::Url& url, bool replace)
{
    bool allowed = m_url.scheme() == "blob" ? m_url.withoutFragment() == url.withoutFragment() : net::isSameOrigin(m_url, url);
    if (!allowed)
        return false;
    replaceUrl(url.clone());
    m_client.contentPushState(*this, m_url, replace);
    return true;
}

bool Content::scriptCanvasText(dom::Element* element, StringView font, StringView value, StringView direction, bool draw, float strokeWidth, bool serializeFont, script::CanvasText& output)
{
    if (isConnected(dom::asNode(element)))
        ensureLayout();
    const auto* data = dom::data(element);
    const auto* elementStyle = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    style::StyleRef resolved = m_resolver.resolveCanvasFont(font, elementStyle);
    if (!resolved)
        return false;
    if (serializeFont) {
        const auto& font = resolved->font();
        auto append = [&](css::PropertyId property) {
            style::serializeComputedValue(*resolved, property, output.font);
            output.font.push(' ');
        };
        if (const auto* value = font.fontStyle.get(); value && !value->isKeyword(css::Keyword::Normal))
            append(css::PropertyId::FontStyle);
        if (font.fontVariantCaps == css::Keyword::SmallCaps)
            append(css::PropertyId::FontVariantCaps);
        if (font.fontWeight == 700)
            output.font.append("bold ", 5);
        else if (font.fontWeight != 400)
            append(css::PropertyId::FontWeight);
        if (font.fontStretch != 100) {
            style::serializeComputedValue(*resolved, css::PropertyId::FontStretch, output.font);
            output.font.append("% ", 2);
        }
        append(css::PropertyId::FontSize);
        style::serializeComputedValue(*resolved, css::PropertyId::FontFamily, output.font);
        return true;
    }
    if (resolved->fontSize() <= 0)
        return true;

    output.rtl = direction == "rtl" || (direction == "inherit" && elementStyle && elementStyle->text().direction == css::Keyword::Rtl);
    if (value.length() > (32u << 10))
        return true;
    auto& context = m_layout.context();
    text::FontCascade& fonts = context.fontsFor(*resolved);
    if (text::Font* primary = fonts.primaryFont()) {
        output.ascent = primary->metrics().ascent;
        output.descent = primary->metrics().descent;
    }
    if (value.isEmpty())
        return true;
    Vector<u16, Pool::Script> units;
    decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.length(), units);
    for (u16& unit : units) {
        if (unit == 9 || unit == 10 || unit == 12 || unit == 13)
            unit = ' ';
    }
    text::ShapeResult shaped;
    context.shaper().shape(units.data(), units.size(), 0, static_cast<u32>(units.size()), fonts, output.rtl, shaped);
    output.width = shaped.width / 64.0f;
    if (draw && !m_canvasGlyphs && resolved->fontSize() <= 512) {
        void* storage = memory::tryAllocate(Pool::Font, sizeof(text::GlyphCache));
        if (storage)
            m_canvasGlyphs = constructAt<text::GlyphCache>(storage);
    }
    u32 strokeRadius = strokeWidth > 0 ? static_cast<u32>(fmaxf(1.0f, roundf(fminf(strokeWidth, 256) * 32))) : 0;
    bool hasBounds = false;
    i32 maskLeft = 0, maskTop = 0, maskRight = 0, maskBottom = 0;
    bool hasMask = false;
    float pen = 0;
    auto visit = [&](bool rasterize) {
        pen = 0;
        for (const auto& run : shaped.runs) {
            for (u32 index = 0; index < run.glyphCount; ++index) {
                const auto& glyph = shaped.glyphs[run.glyphStart + index];
                float x = pen + glyph.offsetX / 64.0f;
                float y = -glyph.offsetY / 64.0f;
                pen += glyph.advance / 64.0f;
                if (!rasterize) {
                    hb_glyph_extents_t extents;
                    if (hb_font_get_glyph_extents(run.font->harfBuzzFont(), glyph.glyph, &extents) && extents.width && extents.height) {
                        float left = x + extents.x_bearing / 64.0f;
                        float right = left + extents.width / 64.0f;
                        float top = y - extents.y_bearing / 64.0f;
                        float bottom = top - extents.height / 64.0f;
                        output.left = hasBounds ? fminf(output.left, left) : left;
                        output.right = hasBounds ? fmaxf(output.right, right) : right;
                        output.top = hasBounds ? fminf(output.top, top) : top;
                        output.bottom = hasBounds ? fmaxf(output.bottom, bottom) : bottom;
                        hasBounds = true;
                    }
                }
                if (!draw || !m_canvasGlyphs || resolved->fontSize() > 512)
                    continue;
                float origin = floorf(x);
                u32 subpixel = static_cast<u32>((x - origin) * text::kSubpixelSteps) % text::kSubpixelSteps;
                const auto* glyphImage = m_canvasGlyphs->glyph(*run.font, glyph.glyph, subpixel, 1, strokeRadius);
                if (!glyphImage || !glyphImage->pixels || glyphImage->format != text::kGlyphAlpha)
                    continue;
                i32 left = static_cast<i32>(origin) + glyphImage->left;
                i32 top = static_cast<i32>(lroundf(y)) - glyphImage->top;
                if (!rasterize) {
                    maskLeft = hasMask ? (left < maskLeft ? left : maskLeft) : left;
                    maskTop = hasMask ? (top < maskTop ? top : maskTop) : top;
                    i32 right = left + glyphImage->width;
                    i32 bottom = top + glyphImage->height;
                    maskRight = hasMask ? (right > maskRight ? right : maskRight) : right;
                    maskBottom = hasMask ? (bottom > maskBottom ? bottom : maskBottom) : bottom;
                    hasMask = true;
                    continue;
                }
                for (u32 row = 0; row < glyphImage->height; ++row) {
                    auto* target = output.mask.data() + static_cast<usize>(top - maskTop + row) * output.maskWidth + left - maskLeft;
                    const auto* source = glyphImage->pixels + static_cast<usize>(row) * glyphImage->width;
                    for (u32 column = 0; column < glyphImage->width; ++column)
                        target[column] += static_cast<u8>((source[column] * (255 - target[column]) + 127) / 255);
                }
            }
        }
    };
    visit(false);
    if (!hasMask)
        return true;
    i32 width = maskRight - maskLeft, height = maskBottom - maskTop;
    if (width > 32768 || height > 4096 || static_cast<u64>(width) * height > (2u << 20))
        return true;
    output.maskLeft = maskLeft;
    output.maskTop = maskTop;
    output.maskWidth = width;
    output.maskHeight = height;
    output.mask.resize(static_cast<usize>(width) * height);
    memset(output.mask.data(), 0, output.mask.size());
    visit(true);
    return true;
}

void Content::scriptRenderingTick()
{
    m_animationFrameTime = platform::monotonicMicroseconds() / 1000.0;
    if (m_resolver.nextAnimationTime(m_animationFrameTime) <= m_animationFrameTime) {
        m_network.loop.cancel(m_cssAnimationTimer);
        m_cssAnimationTimer = {};
        elementStyleChanged();
    } else {
        m_resolver.updateAnimationTime(m_animationFrameTime);
    }
    m_samplingAnimationFrame = true;
    ensureLayout();
    m_samplingAnimationFrame = false;
}

u32 Content::scriptCommitAnimation(u32 id, Vector<style::AnimationStyleValue, Pool::Script>& output, Arena& arena)
{
    style::AnimationInfo info;
    if (!scriptAnimationInfo(id, info) || !info.target)
        return 0;
    if (info.pseudo != css::PseudoElement::None || (info.target->node.ns != LXB_NS_HTML && info.target->node.ns != LXB_NS_SVG))
        return 1;
    ensureLayout();
    if (!isConnected(dom::asNode(info.target)))
        return 2;
    for (auto* node = dom::asNode(info.target); node; node = touchParent(node)) {
        if (!dom::isElement(node))
            continue;
        const auto* data = dom::data(dom::asElement(node));
        if (!data || !data->style || static_cast<const style::ComputedStyle*>(data->style)->display() == style::Keyword::None)
            return 2;
    }
    style::StyleRef computed;
    m_resolver.commitAnimation(id, output, arena, computed);
    const auto* transform = computed ? computed->visual().transform.get() : nullptr;
    bool deferred = false;
    if (transform && transform->kind == css::ValueKind::List) {
        for (u32 index = 0; index < transform->count; ++index)
            deferred |= transform->items()[index].kind == css::ValueKind::Function && transform->items()[index].functionName() == css::Keyword::Invalid;
    }
    if (deferred) {
        const auto* data = dom::data(info.target);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        Vector<char> value;
        const bool serialized = box ? layout::serializeBoxStyleTransform(*box, computed->visual(), value)
            : layout::serializeStyleTransform(computed->visual(), {}, value);
        if (serialized) {
            for (auto& item : output) {
                if (item.name == "transform")
                    item.value = StringView(arena.copyString(value.data(), value.size()), value.size());
            }
        }
    }
    return 0;
}

u32 Content::scriptCreateAnimation()
{
    return m_resolver.createAnimation(platform::monotonicMilliseconds());
}

bool Content::scriptConfigureAnimation(u32 id, dom::Element* target, const style::AnimationTiming& timing,
    StringView easing, StringView composition, StringView pseudo, const style::AnimationFrameInput* frames, u32 count, bool updateKeyframes, bool iterationAccumulate)
{
    const auto type = pseudo.startsWith("::") ? css::pseudoElementForName(pseudo.substring(2)) : css::PseudoElement::None;
    if (!pseudo.isEmpty() && type == css::PseudoElement::None)
        return false;
    if (!m_resolver.configureAnimation(id, target, timing, easing, css::lookupKeyword(composition), type, frames, count, updateKeyframes, iterationAccumulate))
        return false;
    elementStyleChanged();
    invalidate(kScriptInvalidationDelay);
    return true;
}

void Content::scriptAnimationKeyframes(u32 id, Vector<style::AnimationFrameInput, Pool::Script>& output, Arena& arena)
{
    ensureLayout();
    m_resolver.animationKeyframes(id, output, arena);
}

void Content::scriptWillDetach(dom::Node* node)
{
    m_resolver.removedAnimationSubtree(node, platform::monotonicMilliseconds());
    if (m_resolver.hasAnimationEvents())
        scheduleScriptTask();
}

void Content::scriptAnimations(dom::Node* node, bool subtree, Vector<u32, Pool::Script>& output)
{
    ensureLayout();
    m_resolver.animationsFor(node, subtree, output);
}

bool Content::scriptAnimationInfo(u32 id, style::AnimationInfo& info) const
{
    const auto time = m_resolver.animationFrameTime();
    return m_resolver.animationInfo(id, time ? time : m_navigationTiming.start / 1000.0, info);
}

bool Content::scriptAnimationAction(u32 id, style::AnimationAction action, double number, dom::Element* target)
{
    if (action == style::AnimationAction::StartTime && !isnan(number))
        number += m_navigationTiming.start / 1000.0;
    const double frameTime = m_resolver.animationFrameTime();
    const auto time = frameTime ? frameTime : m_navigationTiming.start / 1000.0;
    if (!m_resolver.animationAction(id, time, action, number, target))
        return false;
    if (action != style::AnimationAction::Retain && action != style::AnimationAction::Release) {
        elementStyleChanged();
        const u64 deadline = platform::monotonicMilliseconds() + (m_visible ? 16 : kHiddenRenderingInterval);
        if (!m_cssAnimationTimer.isValid() || m_cssAnimationDeadline > deadline) {
            m_network.loop.cancel(m_cssAnimationTimer);
            m_cssAnimationDeadline = deadline;
            m_cssAnimationTimer = m_network.loop.scheduleFrame(deadline, &cssAnimationTick, this);
        }
        if (m_resolver.hasAnimationEvents())
            scheduleScriptTask();
    }
    return true;
}

bool Content::scriptComputedStyle(dom::Element* element, StringView property, StringView pseudo, Vector<char>& output)
{
    if (!isConnected(dom::asNode(element)))
        return false;
    css::PropertyId id = css::lookupProperty(property);
    if (id == css::PropertyId::Invalid && !property.startsWith("--"))
        return false;
    const auto usesGeometry = [](css::PropertyId id) {
        switch (id) {
        case css::PropertyId::Transform:
        case css::PropertyId::Width:
        case css::PropertyId::Height:
        case css::PropertyId::MarginTop:
        case css::PropertyId::MarginRight:
        case css::PropertyId::MarginBottom:
        case css::PropertyId::MarginLeft:
        case css::PropertyId::PaddingTop:
        case css::PropertyId::PaddingRight:
        case css::PropertyId::PaddingBottom:
        case css::PropertyId::PaddingLeft:
            return true;
        default:
            return false;
        }
    };
    if (id == css::PropertyId::Invalid || css::isShorthand(id) || style::StyleResolver::isVisualProperty(id))
        sampleIndependentAnimations(element);
    ensureStyle();
    const bool logical = id != css::PropertyId::Invalid && !css::isShorthand(id) && css::propertyInfo(id).logical();
    if (logical || usesGeometry(id) || m_resolver.rules().hasContainerQueries() || m_resolver.hasSizeContainers()
        || (!pseudo.isEmpty() && m_resolver.rules().hasKeyframes()))
        ensureLayout();
    const auto* computed = m_resolver.resolveStyleForCSSOM(m_document, element);
    if (!computed)
        return false;
    style::StyleRef pseudoStyle;
    if (!pseudo.isEmpty()) {
        css::PseudoElement type = css::PseudoElement::None;
        if (pseudo == "::before") type = css::PseudoElement::Before;
        else if (pseudo == "::after") type = css::PseudoElement::After;
        else if (pseudo == "::marker") type = css::PseudoElement::Marker;
        else if (pseudo == "::backdrop") type = css::PseudoElement::Backdrop;
        else return false;
        pseudoStyle = m_resolver.resolvePseudoElement(element, type, *computed);
        if (!pseudoStyle)
            return false;
        computed = pseudoStyle.get();
    }
    if (property.startsWith("--")) {
        const style::TreeRef* value = computed->customProperty(m_atoms.intern(property));
        if (value && value->get())
            style::serializeCssValue(*value->get(), output);
        return true;
    }
    if (logical)
        id = style::physicalProperty(id, computed->text().writingMode, computed->text().direction);
    const bool usedGeometry = usesGeometry(id);
    const layout::Box* box = usedGeometry ? static_cast<const layout::Box*>(dom::data(element)->box) : nullptr;
    if (!pseudo.isEmpty()) {
        const auto* root = box;
        box = nullptr;
        for (const auto* candidate = root; candidate;) {
            if (candidate->has(layout::kBoxGenerated) && candidate->node == dom::asNode(element) && candidate->style.get() == computed) {
                box = candidate;
                break;
            }
            if (candidate->firstChild) candidate = candidate->firstChild;
            else {
                while (candidate != root && !candidate->next) candidate = candidate->parent;
                candidate = candidate == root ? nullptr : candidate->next;
            }
        }
    }
    if (id == css::PropertyId::LineHeight && computed->text().lineHeight.isNumber()) {
        style::appendCssNumber(output, computed->text().lineHeight.value() * computed->fontSize());
        output.append("px", 2);
        return true;
    }
    if (id == css::PropertyId::Transform) {
        if (box && layout::serializeBoxTransform(*box, output))
            return true;
        if (!box) {
            if (const auto* root = svgLayoutRoot(element)) {
                if (paint::inlineSvgComputedTransform(dom::asElement(root->node), element, root->contentWidth().toFloat(),
                        root->contentHeight().toFloat(), output, m_resolver, &m_paintCache.svg))
                    return true;
            }
        }
    }
    if (box && box->kind != layout::BoxKind::Inline && box->kind != layout::BoxKind::Text && box->kind != layout::BoxKind::LineBreak) {
        layout::LayoutUnit value;
        bool used = true;
        switch (id) {
        case css::PropertyId::Width:
            value = computed->box().boxSizing == css::Keyword::BorderBox ? box->width : box->contentWidth();
            break;
        case css::PropertyId::Height:
            value = computed->box().boxSizing == css::Keyword::BorderBox ? box->height : box->contentHeight();
            break;
        case css::PropertyId::MarginTop:
            value = box->margin.top;
            break;
        case css::PropertyId::MarginRight:
            value = box->margin.right;
            break;
        case css::PropertyId::MarginBottom:
            value = box->margin.bottom;
            break;
        case css::PropertyId::MarginLeft:
            value = box->margin.left;
            break;
        case css::PropertyId::PaddingTop:
            value = box->padding.top;
            break;
        case css::PropertyId::PaddingRight:
            value = box->padding.right;
            break;
        case css::PropertyId::PaddingBottom:
            value = box->padding.bottom;
            break;
        case css::PropertyId::PaddingLeft:
            value = box->padding.left;
            break;
        default:
            used = false;
            break;
        }
        if (used) {
            style::appendCssNumber(output, value.toFloat());
            output.append("px", 2);
            return true;
        }
    }
    return style::serializeComputedValue(*computed, id, output);
}

bool Content::scheduleSmoothScroll(dom::Element* element, float fromX, float fromY, float x, float y, script::ScrollBehavior behavior)
{
    for (usize index = 0; index < m_scrollAnimations.size(); ++index) {
        if (m_scrollAnimations[index].element == element) {
            m_scrollAnimations.remove(index);
            break;
        }
    }
    if (behavior == script::ScrollBehavior::Auto) {
        auto* root = element ? element : m_document.documentElement();
        const auto* data = root ? dom::data(root) : nullptr;
        const auto* computed = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
        behavior = computed && computed->rare().scrollBehavior == css::Keyword::Smooth
            ? script::ScrollBehavior::Smooth : script::ScrollBehavior::Instant;
    }
    if (behavior != script::ScrollBehavior::Smooth || (fromX == x && fromY == y))
        return false;
    const float distance = hypotf(x - fromX, y - fromY);
    const float duration = fminf(500, 120 + sqrtf(distance) * 12);
    m_scrollAnimations.push({ element, fromX, fromY, x, y, platform::monotonicMilliseconds(), duration });
    if (!m_scrollAnimationTimer.isValid())
        m_scrollAnimationTimer = m_network.loop.scheduleFrame(platform::monotonicMilliseconds() + 16, &scrollAnimationTick, this);
    return true;
}

void Content::scrollAnimationTick(void* context)
{
    auto& content = *static_cast<Content*>(context);
    content.m_scrollAnimationTimer = {};
    content.ensureLayout();
    const u64 now = platform::monotonicMilliseconds();
    for (usize index = 0; index < content.m_scrollAnimations.size();) {
        const auto animation = content.m_scrollAnimations[index];
        auto* element = animation.element;
        const auto* data = element && content.isConnected(dom::asNode(element)) ? dom::data(element) : nullptr;
        if (element && (!data || !data->box)) {
            content.m_scrollAnimations.remove(index);
            continue;
        }
        const float fraction = fminf(1, (now - animation.start) / animation.duration);
        const float progress = fraction * fraction * (3 - fraction * 2);
        float x = animation.startX + (animation.endX - animation.startX) * progress;
        float y = animation.startY + (animation.endY - animation.startY) * progress;
        if (element) {
            content.clampScrollPosition(static_cast<const layout::Box*>(data->box), x, y);
            content.applyElementScroll(element, x, y);
        } else {
            content.applyViewportScroll(x, y);
        }
        if (fraction >= 1) {
            content.m_pendingScrollEnds.push(element);
            content.m_scrollAnimations.remove(index);
            content.scheduleScriptTask();
        } else {
            ++index;
        }
    }
    if (!content.m_scrollAnimations.isEmpty())
        content.m_scrollAnimationTimer = content.m_network.loop.scheduleFrame(platform::monotonicMilliseconds() + 16, &scrollAnimationTick, &content);
}

void Content::scriptScrollTo(float x, float y, script::ScrollBehavior behavior)
{
    ensureLayout();
    const auto environment = mediaEnvironment();
    x = isfinite(x) ? fmaxf(0, fminf(contentWidth() - environment.viewportWidth, x)) : 0;
    y = isfinite(y) ? fmaxf(0, fminf(contentHeight() - environment.viewportHeight, y)) : 0;
    if (!scheduleSmoothScroll(nullptr, m_scrollX, m_scrollY, x, y, behavior))
        applyViewportScroll(x, y);
}

void Content::applyViewportScroll(float x, float y)
{
    float viewportWidth = layoutViewportWidth();
    float viewportHeight = m_screen.width > 0 ? m_screen.height * viewportWidth / m_screen.width : 0;
    float maximumX = contentWidth() - viewportWidth;
    float maximumY = contentHeight() - viewportHeight;
    x = x > maximumX ? maximumX : x;
    y = y > maximumY ? maximumY : y;
    x = x > 0 ? x : 0;
    y = y > 0 ? y : 0;
    if (x != m_scrollX || y != m_scrollY) {
        setScrollPosition(x, y);
        m_client.contentScroll(*this, x, y);
    }
}

void Content::scriptScrollPosition(float& x, float& y)
{
    x = m_scrollX;
    y = m_scrollY;
}

bool Content::scriptImage(dom::Element* element, script::ImageMetrics& metrics)
{
    image::Image* picture = imageFor(element);
    if (!picture) {
        const bool* deferred = m_imageElements.find(element);
        if ((deferred && *deferred) || (!isConnected(dom::asNode(element)) && shouldLazyLoad(element) && !chooseImageSource(element).isEmpty())) {
            metrics = { 0, 0, script::ImageState::Loading, StringView() };
            return true;
        }
        return false;
    }
    metrics.width = picture->hasInfo() ? picture->info().width : 0;
    metrics.height = picture->hasInfo() ? picture->info().height : 0;
    metrics.state = !picture->isComplete() ? script::ImageState::Loading : picture->isDecodable() ? script::ImageState::Complete : script::ImageState::Broken;
    for (const ImageLoad* load : m_imageLoads) {
        if (load->image.get() == picture) {
            metrics.source = load->url.href();
            break;
        }
    }
    return true;
}

bool Content::scriptPendingActivity(dom::Element* element)
{
    for (const MediaPlayer& player : m_mediaPlayers) {
        if (player.element == element)
            return true;
    }
    for (const ScriptLoad* load : m_scriptLoads) {
        if (load->element == element)
            return true;
    }
    for (const ElementEvent& event : m_elementEvents) {
        if (event.element == element)
            return true;
    }
    script::ImageMetrics metrics {};
    return scriptImage(element, metrics) && metrics.state == script::ImageState::Loading;
}

bool Content::scriptDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result)
{
    return m_client.contentDialog(*this, kind, message, defaultValue, result);
}

bool Content::dialogKey(StringView key)
{
    if (!m_script)
        return false;
    const auto& layer = m_document.topLayer();
    if (!layer.isEmpty())
        return m_script->controlAction(layer[layer.size() - 1], "dialogKey", key);
    auto* element = m_document.documentElement();
    return element && m_script->controlAction(element, "selectionKey", key);
}

Content* Content::touchTarget(TouchInput& input, dom::Node*& target)
{
    target = nullptr;
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    auto* root = m_layout.root();
    paint::HitResult hit;
    if (!root || !paint::hitTest(*root, input.clientX + m_scrollX, input.clientY + m_scrollY, hit, m_resolver, m_scrollX, m_scrollY, &m_paintCache.svg))
        return this;
    auto* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    target = node;
    auto* frame = node ? frameFor(dom::asElement(node)) : nullptr;
    auto* child = frame ? frame->current(false) : nullptr;
    if (!child || !hit.box)
        return this;
    PlaneTransform inverse;
    if (!layout::LayoutEngine::absoluteTransform(*hit.box, m_scrollX, m_scrollY).inverse(inverse))
        return this;
    const auto point = inverse.map(input.clientX + m_scrollX, input.clientY + m_scrollY);
    const float x = point.x - (hit.box->border.left + hit.box->padding.left).toFloat();
    const float y = point.y - (hit.box->border.top + hit.box->padding.top).toFloat();
    if (!(x >= 0 && y >= 0 && x < hit.box->contentWidth().toFloat() && y < hit.box->contentHeight().toFloat()))
        return this;
    frame->updateViewport(hit.box->contentWidth().toFloat(), hit.box->contentHeight().toFloat());
    input.clientX = x;
    input.clientY = y;
    return child->touchTarget(input, target);
}

void Content::touch(TouchPhase phase, const TouchInput* contacts, usize count)
{
    if (!m_visible || !count)
        return;
    if (phase == TouchPhase::Start) {
        stopTouchMomentum();
    }
    struct Batch {
        u32 frameId;
        u32 epoch;
        Vector<TouchInput> inputs;
        Vector<dom::Node*> targets;
    };
    Vector<Batch> batches;
    for (usize i = 0; i < count; ++i) {
        auto input = contacts[i];
        usize route = 0;
        while (route < m_touchRoutes.size() && m_touchRoutes[route].last.identifier != input.identifier)
            ++route;
        Content* destination = nullptr;
        dom::Node* target = nullptr;
        if (phase == TouchPhase::Start) {
            if (route < m_touchRoutes.size() || m_touchRoutes.size() == 32)
                continue;
            input.primary = m_touchRoutes.isEmpty();
            m_touchHadMultiple |= !input.primary;
            destination = touchTarget(input, target);
            const bool pinchAllowed = (destination->touchActions(target, false) & kTouchPinch) != 0;
            m_touchRoutes.push({ contacts[i], input, destination->m_frameId, destination->m_touchEpoch, pinchAllowed });
        } else {
            if (route == m_touchRoutes.size())
                continue;
            const auto entry = m_touchRoutes[route];
            if (phase == TouchPhase::End || phase == TouchPhase::Cancel)
                m_touchRoutes.remove(route);
            else
                m_touchRoutes[route].last = contacts[i];
            auto* frame = entry.frameId ? findFrame(entry.frameId) : nullptr;
            destination = entry.frameId ? frame ? frame->current(false) : nullptr : this;
            if (!destination || destination->m_touchEpoch != entry.epoch)
                continue;
            input.primary = entry.local.primary;
            input.tapAllowed = !m_touchHadMultiple;
            PlaneTransform toRoot;
            bool valid = true;
            for (auto* child = destination; child->m_embedder; child = child->m_embedder) {
                PlaneTransform toParent;
                if (!child->frameToParent(toParent)) {
                    valid = false;
                    break;
                }
                toRoot = toParent * toRoot;
            }
            PlaneTransform inverse;
            if (valid && toRoot.inverse(inverse)) {
                const auto position = inverse.map(input.clientX, input.clientY);
                valid = isfinite(position.x) && isfinite(position.y);
                if (valid) {
                    input.clientX = position.x;
                    input.clientY = position.y;
                    if (destination->m_script && !destination->m_touchPan.scrolling) {
                        if (auto* hit = destination->scriptElementAt(position.x, position.y))
                            target = dom::asNode(hit);
                    }
                }
            } else {
                valid = false;
            }
            if (!valid) {
                input.clientX = entry.local.clientX;
                input.clientY = entry.local.clientY;
            }
            if (phase == TouchPhase::Move)
                m_touchRoutes[route].local = input;
        }
        usize batch = 0;
        while (batch < batches.size() && batches[batch].frameId != destination->m_frameId)
            ++batch;
        if (batch == batches.size())
            batches.push({ destination->m_frameId, destination->m_touchEpoch, {}, {} });
        batches[batch].inputs.push(input);
        batches[batch].targets.push(target);
    }
    for (auto& batch : batches) {
        auto* frame = batch.frameId ? findFrame(batch.frameId) : nullptr;
        auto* owner = batch.frameId ? frame ? frame->current(false) : nullptr : this;
        if (!owner || owner->m_touchEpoch != batch.epoch)
            continue;
        if (!owner->dispatchTouch(phase, batch.inputs.data(), batch.targets.data(), batch.inputs.size(), m_touchRoutes.size() == 1)
            && (phase == TouchPhase::Start || phase == TouchPhase::Move))
            m_pinch.rejected = true;
    }
    updatePinch(phase);
    if (m_touchRoutes.isEmpty())
        m_touchHadMultiple = false;
}

bool Content::frameToParent(PlaneTransform& transform) const
{
    auto* parent = m_embedder;
    if (!parent)
        return false;
    parent->ensureLayout();
    auto* owner = parent->findFrame(m_frameId);
    const auto* data = owner ? dom::data(owner->element()) : nullptr;
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box)
        return false;
    const auto frameMatrix = layout::LayoutEngine::absoluteTransform(*box, parent->m_scrollX, parent->m_scrollY);
    transform = PlaneTransform::translation(-parent->m_scrollX, -parent->m_scrollY) * frameMatrix
        * PlaneTransform::translation((box->border.left + box->padding.left).toFloat(),
            (box->border.top + box->padding.top).toFloat());
    return true;
}

void Content::updatePinch(TouchPhase phase)
{
    if (m_touchRoutes.size() < 2 || phase == TouchPhase::Cancel) {
        if (m_pinch.active)
            m_client.contentZoom(*this, { 1, m_pinch.centerX, m_pinch.centerY, m_pinch.centerX, m_pinch.centerY, true });
        m_pinch.active = false;
        m_pinch.span = 0;
        if (m_touchRoutes.isEmpty())
            m_pinch = {};
        return;
    }
    const auto viewport = resolveViewport(m_viewport, m_screen, contentWidth());
    if (m_pinch.rejected || !m_viewport.userScalable || viewport.minimumScale >= viewport.maximumScale)
        return;
    for (const auto& route : m_touchRoutes) {
        if (!route.pinchAllowed) {
            m_pinch.rejected = true;
            return;
        }
    }
    const auto& a = m_touchRoutes[0].last;
    const auto& b = m_touchRoutes[1].last;
    const float span = hypotf(a.screenX - b.screenX, a.screenY - b.screenY);
    const float centerX = (a.screenX + b.screenX) / 2, centerY = (a.screenY + b.screenY) / 2;
    if (!m_pinch.span) {
        m_pinch.span = span;
        m_pinch.centerX = centerX;
        m_pinch.centerY = centerY;
        return;
    }
    if (!m_pinch.active) {
        if (phase != TouchPhase::Move || fabsf(span - m_pinch.span) <= kTouchSlop)
            return;
        m_pinch.active = true;
        for (const auto& route : m_touchRoutes) {
            auto* frame = route.frameId ? findFrame(route.frameId) : nullptr;
            auto* owner = route.frameId ? frame ? frame->current(false) : nullptr : this;
            if (!owner || owner->m_touchEpoch != route.epoch)
                continue;
            owner->m_touchPan.scrolling = true;
            owner->m_touchPan.blocked = true;
            if (owner->m_script) {
                dom::Node* target = nullptr;
                owner->m_script->dispatchTouch(TouchPhase::Pan, &route.local, &target, 1, false);
            }
        }
    }
    if (phase == TouchPhase::Move && span > 0) {
        m_client.contentZoom(*this, { span / m_pinch.span, m_pinch.centerX, m_pinch.centerY, centerX, centerY, false });
        m_pinch.span = span;
        m_pinch.centerX = centerX;
        m_pinch.centerY = centerY;
    } else if (phase != TouchPhase::Move) {
        m_pinch.span = span;
        m_pinch.centerX = centerX;
        m_pinch.centerY = centerY;
    }
}

bool Content::panTouch(dom::Node* start, float dx, float dy, GestureScrollTarget& target)
{
    if (!start || !isConnected(start))
        return false;
    ensureLayout();
    const bool ownTarget = target.frameId == m_frameId && target.epoch == m_touchEpoch;
    const auto scroll = [&](dom::Element* element, float x, float y) {
        if (target.latched) {
            if (element)
                scriptElementScrollTo(element, x, y, script::ScrollBehavior::Instant);
            else
                scriptScrollTo(x, y, script::ScrollBehavior::Instant);
            target.moved = true;
        } else {
            target = { m_frameId, m_touchEpoch, element, true, false };
        }
        return true;
    };
    const auto stop = [](css::Keyword value) { return value == css::Keyword::Contain || value == css::Keyword::None; };
    const auto axisScrolls = [](css::Keyword keyword) {
        return keyword == css::Keyword::Scroll || keyword == css::Keyword::Auto || keyword == css::Keyword::Overlay;
    };
    for (auto* node = start; node && (dx || dy); node = touchParent(node)) {
        if (!dom::isElement(node))
            continue;
        auto* element = dom::asElement(node);
        if (target.latched && (!ownTarget || target.element != element))
            continue;
        const auto* data = dom::data(element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        if (!box || !box->has(layout::kBoxClipsOverflow))
            continue;
        const float previousX = data->scrollX, previousY = data->scrollY;
        const auto transform = layout::LayoutEngine::absoluteTransform(*box, m_scrollX, m_scrollY);
        PlaneTransform inverse;
        if (!transform.inverse(inverse))
            continue;
        const auto middle = transform.map(box->width.toFloat() / 2, box->height.toFloat() / 2);
        const auto origin = inverse.map(middle.x, middle.y);
        const auto moved = inverse.map(middle.x + dx, middle.y + dy);
        if (!isfinite(origin.x) || !isfinite(origin.y) || !isfinite(moved.x) || !isfinite(moved.y))
            continue;
        float nextX = previousX + (axisScrolls(box->computed().box().overflowX) ? moved.x - origin.x : 0);
        float nextY = previousY + (axisScrolls(box->computed().box().overflowY) ? moved.y - origin.y : 0);
        clampScrollPosition(box, nextX, nextY);
        if (nextX != previousX || nextY != previousY)
            return scroll(element, nextX, nextY);
        if (target.latched)
            return false;
        const auto& style = box->computed().rare();
        const float localX = stop(style.overscrollBehaviorX) && axisScrolls(box->computed().box().overflowX) ? moved.x : origin.x;
        const float localY = stop(style.overscrollBehaviorY) && axisScrolls(box->computed().box().overflowY) ? moved.y : origin.y;
        const auto consumed = transform.map(localX, localY);
        dx -= consumed.x - middle.x;
        dy -= consumed.y - middle.y;
    }
    const auto environment = mediaEnvironment();
    const float nextX = fmaxf(0, fminf(m_scrollX + dx, contentWidth() - environment.viewportWidth));
    const float nextY = fmaxf(0, fminf(m_scrollY + dy, contentHeight() - environment.viewportHeight));
    if ((!target.latched || (ownTarget && !target.element)) && (nextX != m_scrollX || nextY != m_scrollY))
        return scroll(nullptr, nextX, nextY);
    if (target.latched && ownTarget)
        return false;
    if (auto* root = m_document.documentElement()) {
        const auto* data = dom::data(root);
        if (const auto* style = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr) {
            if (!target.latched && stop(style->rare().overscrollBehaviorX)) dx = 0;
            if (!target.latched && stop(style->rare().overscrollBehaviorY)) dy = 0;
        }
    }
    PlaneTransform toParent;
    if ((fabsf(dx) > .001f || fabsf(dy) > .001f) && frameToParent(toParent)) {
        auto* frame = m_embedder->findFrame(m_frameId);
        const float x = environment.viewportWidth / 2, y = environment.viewportHeight / 2;
        const auto begin = toParent.map(x, y), end = toParent.map(x + dx, y + dy);
        const float parentX = end.x - begin.x, parentY = end.y - begin.y;
        if (frame && isfinite(parentX) && isfinite(parentY))
            return m_embedder->panTouch(dom::asNode(frame->element()), parentX, parentY, target);
    }
    return false;
}

void Content::endTouchScroll(const GestureScrollTarget& target)
{
    if (!target.moved)
        return;
    auto* frame = target.frameId ? m_frameTree->findFrame(target.frameId) : nullptr;
    auto* owner = target.frameId ? frame ? frame->current(false) : nullptr : m_frameTree;
    if (!owner || owner->m_touchEpoch != target.epoch || !owner->m_script
        || (target.element && !owner->isConnected(dom::asNode(target.element))))
        return;
    for (auto* element : owner->m_pendingScrollEnds) {
        if (element == target.element)
            return;
    }
    owner->m_pendingScrollEnds.push(target.element);
    owner->scheduleScriptTask();
}

bool Content::delegatePan(const TouchInput& point, float slop)
{
    const auto& pan = m_touchPan;
    if (this != m_frameTree || pan.scroller.frameId)
        return false;
    PanGesture gesture;
    gesture.identifier = pan.identifier;
    gesture.screenX = pan.screenStartX + (point.screenX - pan.screenStartX) * slop;
    gesture.screenY = pan.screenStartY + (point.screenY - pan.screenStartY) * slop;
    gesture.horizontal = (pan.directions & kTouchHorizontal) != 0;
    gesture.vertical = (pan.directions & kTouchVertical) != 0;
    auto* element = pan.scroller.element;
    if (!element) {
        scheduleSmoothScroll(nullptr, m_scrollX, m_scrollY, m_scrollX, m_scrollY, script::ScrollBehavior::Instant);
    } else {
        const auto* data = dom::data(element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        if (!box)
            return false;
        const auto transform = layout::LayoutEngine::absoluteTransform(*box, m_scrollX, m_scrollY);
        if (!transform.affine() || transform.b || transform.c || transform.a <= 0 || transform.d <= 0)
            return false;
        scheduleSmoothScroll(element, data->scrollX, data->scrollY, data->scrollX, data->scrollY, script::ScrollBehavior::Instant);
        gesture.scroller = paint::scrollerIdentity(element);
        gesture.scrollX = data->scrollX;
        gesture.scrollY = data->scrollY;
        gesture.minimumX = gesture.minimumY = -FLT_MAX;
        gesture.maximumX = gesture.maximumY = FLT_MAX;
        clampScrollPosition(box, gesture.minimumX, gesture.minimumY);
        clampScrollPosition(box, gesture.maximumX, gesture.maximumY);
        gesture.unitsX = 1 / transform.a;
        gesture.unitsY = 1 / transform.d;
    }
    if (!m_client.contentPan(*this, gesture))
        return false;
    m_delegatedScroller = pan.scroller;
    m_delegatedScroller.moved = true;
    return true;
}

void Content::scrollPannedElement(u64 scroller, float x, float y)
{
    const auto target = m_delegatedScroller;
    if (!target.element || target.epoch != m_touchEpoch || paint::scrollerIdentity(target.element) != scroller || !isConnected(dom::asNode(target.element)))
        return;
    m_applyingPannedScroll = true;
    scriptElementScrollTo(target.element, x, y, script::ScrollBehavior::Instant);
    m_applyingPannedScroll = false;
}

void Content::setAnchorsDetached(bool detached)
{
    const bool reattached = m_anchorsDetached && !detached;
    m_anchorsDetached = detached;
    if (!reattached || !(m_layout.hasStickyContent() || m_layout.hasFixedContent()))
        return;
    m_paintCache.clear();
    m_needsPaint = true;
    m_scrollNeedsPaint = true;
    invalidate(kScriptInvalidationDelay);
}

class Content::TouchMapBuilder {
public:
    TouchMapBuilder(Content& content, TouchMap& map)
        : m_content(content)
        , m_map(map)
    {
    }

    void run()
    {
        if (!m_content.m_document.topLayer().isEmpty()) {
            block("top-layer");
            return;
        }
        if (m_content.m_script) {
            if (m_content.m_script->windowBlocksTouch())
                contest("window");
            Vector<dom::Node*> blockers;
            m_content.m_script->touchBlockers(blockers);
            for (dom::Node* node : blockers) {
                if (!m_content.isConnected(node))
                    continue;
                while (node && !dom::isElement(node) && touchParent(node))
                    node = touchParent(node);
                addBlocker(node);
            }
        }
        Box* root = m_content.m_layout.root();
        for (Box* box = root; box;) {
            visit(*box);
            if (box->firstChild) {
                box = box->firstChild;
                continue;
            }
            while (box != root && !box->next)
                box = box->parent;
            box = box == root ? nullptr : box->next;
        }
        for (dom::Element* element : m_blockers) {
            if (!m_indices.contains(element)) {
                TouchRegion region;
                region.contested = true;
                region.bounds = subtreeBounds(element);
                if (!region.bounds.isEmpty())
                    add(element, region, nullptr);
            }
        }
        for (usize index = 0; index < m_elements.size(); ++index) {
            for (auto* node = touchParent(dom::asNode(m_elements[index])); node; node = touchParent(node)) {
                const i32* parent = dom::isElement(node) ? m_indices.find(dom::asElement(node)) : nullptr;
                if (!parent)
                    continue;
                m_map.regions[index].parent = *parent;
                break;
            }
        }
        m_map.prune();
    }

private:
    using Box = layout::Box;

    static void describe(dom::Element* element, char (&label)[32])
    {
        usize length = 0;
        const auto append = [&](StringView text) {
            for (usize index = 0; index < text.length() && length + 1 < sizeof(label); ++index)
                label[length++] = text.data()[index];
        };
        append(dom::localName(element));
        const StringView id = dom::attribute(element, "id"), classes = dom::attribute(element, "class");
        if (!id.isEmpty()) {
            append("#");
            append(id);
        } else if (!classes.isEmpty()) {
            append(".");
            append(classes);
        }
        for (usize index = 0; index < length; ++index) {
            if (static_cast<u8>(label[index]) <= ' ')
                label[index] = '.';
        }
        label[length] = 0;
    }

    void block(const char* name)
    {
        m_map.blocked = true;
        rename(name);
    }

    void contest(const char* name)
    {
        if (m_map.contested)
            return;
        m_map.contested = true;
        rename(name);
    }

    void rename(const char* name)
    {
        usize length = 0;
        for (; name[length] && length + 1 < sizeof(m_map.label); ++length)
            m_map.label[length] = name[length];
        m_map.label[length] = 0;
    }

    static bool isPageRoot(const dom::Element* element)
    {
        return dom::isHtml(element) && (dom::tagId(element) == LXB_TAG_HTML || dom::tagId(element) == LXB_TAG_BODY);
    }

    void addBlocker(dom::Node* node)
    {
        if (!node || !dom::isElement(node)) {
            contest("document");
            return;
        }
        auto* element = dom::asElement(node);
        if (isPageRoot(element))
            contest(dom::tagId(element) == LXB_TAG_HTML ? "html" : "body");
        else if (!isBlocker(element))
            m_blockers.push(element);
    }

    bool isBlocker(const dom::Element* element) const
    {
        for (const dom::Element* blocker : m_blockers) {
            if (blocker == element)
                return true;
        }
        return false;
    }

    PlaneTransform transform(const Box& box) const
    {
        return PlaneTransform::translation(-m_content.m_scrollX, -m_content.m_scrollY)
            * layout::LayoutEngine::absoluteTransform(box, m_content.m_scrollX, m_content.m_scrollY);
    }

    paint::Rect ownBounds(const Box& box) const
    {
        const auto bounds = transform(box).bounds(0, 0, box.width.toFloat(), box.height.toFloat());
        return { bounds.x, bounds.y, bounds.width, bounds.height };
    }

    static const Box* container(const Box& box)
    {
        const Box* parent = box.parent;
        if (box.isOutOfFlow()) {
            while (parent && !parent->has(layout::kBoxPositionedContainer) && !layout::establishesTransformContext(*parent))
                parent = parent->parent;
        }
        return parent;
    }

    paint::Rect clippedBounds(const Box& box) const
    {
        paint::Rect bounds = ownBounds(box);
        for (const Box* current = &box; !bounds.isEmpty() && !layout::isViewportFixed(*current);) {
            current = container(*current);
            if (!current || scrollsTouch(*current))
                break;
            if (!current->has(layout::kBoxClipsOverflow) || current->kind == layout::BoxKind::Inline)
                continue;
            const paint::Rect clip = ownBounds(*current);
            const float right = fminf(bounds.right(), clip.right()), bottom = fminf(bounds.bottom(), clip.bottom());
            bounds.x = fmaxf(bounds.x, clip.x);
            bounds.y = fmaxf(bounds.y, clip.y);
            bounds.width = right - bounds.x;
            bounds.height = bottom - bounds.y;
        }
        return bounds;
    }

    paint::Rect subtreeBounds(dom::Element* element) const
    {
        paint::Rect bounds {};
        usize visited = 0;
        dom::Node* const start = dom::asNode(element);
        for (dom::Node* node = start; node;) {
            if (++visited > kMaximumTouchDescendants)
                return { -kTouchEverywhere, -kTouchEverywhere, 2 * kTouchEverywhere, 2 * kTouchEverywhere };
            const auto* data = dom::isElement(node) ? dom::data(dom::asElement(node)) : nullptr;
            const auto* box = data ? static_cast<const Box*>(data->box) : nullptr;
            if (box && box->kind != layout::BoxKind::Inline) {
                const paint::Rect own = clippedBounds(*box);
                if (bounds.isEmpty()) {
                    bounds = own;
                } else if (!own.isEmpty()) {
                    const float right = fmaxf(bounds.right(), own.right()), bottom = fmaxf(bounds.bottom(), own.bottom());
                    bounds.x = fminf(bounds.x, own.x);
                    bounds.y = fminf(bounds.y, own.y);
                    bounds.width = right - bounds.x;
                    bounds.height = bottom - bounds.y;
                }
            }
            dom::Node* child = nullptr;
            if (!box || !scrollsTouch(*box)) {
                if (data && data->shadowRoot)
                    return { -kTouchEverywhere, -kTouchEverywhere, 2 * kTouchEverywhere, 2 * kTouchEverywhere };
                child = node->first_child;
            }
            if (child) {
                node = child;
                continue;
            }
            while (node != start && !node->next)
                node = node->parent;
            node = node == start ? nullptr : node->next;
        }
        return bounds;
    }

    i32 scrollerFrame(const Box& box)
    {
        if (const i32* existing = m_frames.find(&box))
            return *existing;
        const auto matrix = transform(box);
        TouchFrame frame;
        frame.parent = frameFor(box);
        frame.scroller = paint::scrollerIdentity(dom::asElement(box.node));
        layout::LayoutEngine::scrollOffset(box, frame.scrollX, frame.scrollY);
        frame.scaleX = matrix.a;
        frame.scaleY = matrix.d;
        frame.bounds = clippedBounds(box);
        return addFrame(box, frame);
    }

    i32 stickyFrame(const Box& box, const layout::StickyConstraint& constraint)
    {
        if (const i32* existing = m_stickyFrames.find(&box))
            return *existing;
        const auto matrix = transform(box);
        TouchFrame frame;
        frame.sticky = true;
        frame.port = constraint.port->kind == layout::BoxKind::Viewport || !scrollsTouch(*constraint.port) ? kViewportFrame : scrollerFrame(*constraint.port);
        const Box* parent = container(box);
        frame.parent = parent ? frameInside(*parent) : kViewportFrame;
        frame.scaleX = matrix.a;
        frame.scaleY = matrix.d;
        frame.horizontal = paint::stickyRange(constraint.horizontal);
        frame.vertical = paint::stickyRange(constraint.vertical);
        m_map.frames.push(frame);
        const i32 index = static_cast<i32>(m_map.frames.size() - 1);
        m_stickyFrames.set(&box, index);
        return index;
    }

    i32 addFrame(const Box& box, const TouchFrame& frame)
    {
        m_map.frames.push(frame);
        const i32 index = static_cast<i32>(m_map.frames.size() - 1);
        m_frames.set(&box, index);
        return index;
    }

    i32 frameInside(const Box& box)
    {
        return scrollsTouch(box) ? scrollerFrame(box) : frameFor(box);
    }

    i32 frameFor(const Box& start)
    {
        for (const Box* box = &start; box;) {
            if (layout::isViewportFixed(*box))
                return kFixedFrame;
            layout::StickyConstraint constraint;
            if (box->has(layout::kBoxSticky) && box->kind != layout::BoxKind::Inline
                && layout::LayoutEngine::stickyConstraint(*box, m_content.m_scrollX, m_content.m_scrollY, constraint) && constraint.port)
                return stickyFrame(*box, constraint);
            box = container(*box);
            if (box && scrollsTouch(*box))
                return scrollerFrame(*box);
        }
        return kViewportFrame;
    }

    void visit(const Box& box)
    {
        if (!dom::isElement(box.node) || box.has(layout::kBoxGenerated | layout::kBoxAnonymous) || box.kind == layout::BoxKind::Text)
            return;
        auto* element = dom::asElement(box.node);
        if (m_indices.contains(element))
            return;
        const auto& style = box.computed();
        const bool reachable = style.text().pointerEvents != css::Keyword::None
            && (style.text().visibility == css::Keyword::Visible || style.text().visibility == css::Keyword::Invalid);
        if (!isPageRoot(element) && m_content.scriptAllowsAuthorCode() && (dom::hasAttribute(element, "ontouchstart") || dom::hasAttribute(element, "ontouchmove")))
            addBlocker(box.node);
        TouchRegion region;
        region.contested = isBlocker(element);
        region.blocked = m_content.frameFor(element);
        const bool block = box.kind != layout::BoxKind::Inline;
        if (const auto* action = block ? style.rare().touchAction.get() : nullptr)
            region.directions = touchDirections(*action) & kTouchPan;
        const bool scrolls = reachable && scrollsTouch(box);
        const Box* parent = box.parent;
        const bool overlay = reachable && block && (box.has(layout::kBoxOutOfFlow | layout::kBoxRelative | layout::kBoxSticky)
            || (parent && parent->style && parent->computed().text().pointerEvents == css::Keyword::None));
        if (region.isPlain() && !scrolls && !overlay)
            return;
        const auto matrix = transform(box);
        if (!matrix.affine() || matrix.b || matrix.c || matrix.a <= 0 || matrix.d <= 0) {
            if (!scrolls && region.isPlain())
                return;
            region.blocked = true;
        }
        if (scrolls && !region.blocked) {
            region.port = scrollerFrame(box);
            region.scrollsX = scrollsTouchAxis(style.box().overflowX);
            region.scrollsY = scrollsTouchAxis(style.box().overflowY);
            const auto stops = [](css::Keyword value) { return value == css::Keyword::Contain || value == css::Keyword::None; };
            region.stopsX = stops(style.rare().overscrollBehaviorX);
            region.stopsY = stops(style.rare().overscrollBehaviorY);
            region.minimumX = region.minimumY = -FLT_MAX;
            region.maximumX = region.maximumY = FLT_MAX;
            m_content.clampScrollPosition(&box, region.minimumX, region.minimumY);
            m_content.clampScrollPosition(&box, region.maximumX, region.maximumY);
        }
        region.bounds = scrollsTouch(box) || region.isPlain() ? clippedBounds(box) : subtreeBounds(element);
        if (!region.bounds.isEmpty())
            add(element, region, &box);
    }

    void add(dom::Element* element, TouchRegion& region, const Box* box)
    {
        if (region.bounds.width >= 2 * kTouchEverywhere)
            region.frame = kFixedFrame;
        else if (box)
            region.frame = frameFor(*box);
        else
            region.frame = kViewportFrame;
        if (region.blocked || !region.isPlain())
            describe(element, region.label);
        m_indices.set(element, static_cast<i32>(m_map.regions.size()));
        m_elements.push(element);
        m_map.regions.push(region);
    }

    Content& m_content;
    TouchMap& m_map;
    Vector<dom::Element*> m_blockers;
    Vector<dom::Element*> m_elements;
    HashMap<const dom::Element*, i32, DefaultHash<const dom::Element*>, Pool::Base> m_indices;
    HashMap<const Box*, i32, DefaultHash<const Box*>, Pool::Base> m_frames;
    HashMap<const Box*, i32, DefaultHash<const Box*>, Pool::Base> m_stickyFrames;
};

const Ref<TouchMap>& Content::touchMap()
{
    if (m_touchMapDirty && hasLayout() && !m_needsLayout && !m_needsStyleUpdate) {
        platform::trace::Scope timing("touch.map", m_traceNavigation, m_url.hostname());
        m_touchMapDirty = false;
        m_touchMap = TouchMap::create();
        m_touchMap->scrollX = m_scrollX;
        m_touchMap->scrollY = m_scrollY;
        TouchMapBuilder(*this, *m_touchMap).run();
    }
    return m_touchMap;
}

void Content::startPan(u32 identifier, u64 scroller, bool horizontal)
{
    auto& pan = m_touchPan;
    dom::Element* element = nullptr;
    if (pan.scrolling && pan.delegated && pan.identifier == identifier
        && (pan.scroller.element ? paint::scrollerIdentity(pan.scroller.element) : 0) == scroller
        && (pan.directions & (horizontal ? kTouchHorizontal : kTouchVertical)))
        return;
    bool accepted = this == m_frameTree && m_touchRoutes.size() == 1 && m_touchRoutes[0].last.identifier == identifier
        && m_touchRoutes[0].frameId == m_frameId && m_touchRoutes[0].epoch == m_touchEpoch
        && pan.target && pan.identifier == identifier && !pan.scrolling;
    if (accepted && scroller) {
        for (auto* node = pan.target; node && !element; node = touchParent(node)) {
            if (dom::isElement(node) && paint::scrollerIdentity(dom::asElement(node)) == scroller)
                element = dom::asElement(node);
        }
        accepted = element && isConnected(dom::asNode(element));
    }
    if (!accepted) {
        PanGesture gesture;
        gesture.identifier = identifier;
        gesture.scroller = scroller;
        gesture.refused = true;
        m_client.contentPan(*this, gesture);
        return;
    }
    const TouchInput input = m_touchRoutes[0].local;
    dom::Node* const target = pan.target;
    pan.blocked = false;
    pan.scrolling = pan.delegated = true;
    pan.directions &= horizontal ? kTouchHorizontal : kTouchVertical;
    pan.scroller = { m_frameId, m_touchEpoch, element, true, false };
    m_delegatedScroller = pan.scroller;
    m_delegatedScroller.moved = true;
    const auto* data = element ? dom::data(element) : nullptr;
    const float x = data ? data->scrollX : m_scrollX, y = data ? data->scrollY : m_scrollY;
    scheduleSmoothScroll(element, x, y, x, y, script::ScrollBehavior::Instant);
    if (m_script)
        m_script->dispatchTouch(TouchPhase::Pan, &input, &target, 1, false);
}

void Content::finishPan()
{
    const auto target = m_delegatedScroller;
    m_delegatedScroller = {};
    endTouchScroll(target);
}

void Content::stopTouchMomentum()
{
    m_network.loop.cancel(m_touchMomentum.timer);
    const auto target = m_touchMomentum.scroller;
    m_touchMomentum = {};
    endTouchScroll(target);
    for (auto* frame : m_frames) {
        if (auto* content = frame->current(false))
            content->stopTouchMomentum();
    }
}

void Content::touchMomentum(void* context)
{
    auto& content = *static_cast<Content*>(context);
    auto& momentum = content.m_touchMomentum;
    momentum.timer = {};
    if (!content.m_visible || !content.isConnected(momentum.target)) {
        content.stopTouchMomentum();
        return;
    }
    const u64 now = platform::monotonicMilliseconds();
    const float elapsed = static_cast<float>(now >= momentum.timestamp ? now - momentum.timestamp : 0);
    momentum.timestamp = now;
    const float damping = expf(-elapsed / 230);
    const float dx = momentum.x * 230 * (1 - damping), dy = momentum.y * 230 * (1 - damping);
    if (hypotf(momentum.x, momentum.y) < 0.02f || (elapsed > 0 && !content.panTouch(momentum.target, dx, dy, momentum.scroller))) {
        content.stopTouchMomentum();
        return;
    }
    momentum.x *= damping;
    momentum.y *= damping;
    momentum.timer = content.m_network.loop.scheduleFrame(platform::monotonicMilliseconds() + 16, &touchMomentum, &content);
}

u8 Content::touchActions(dom::Node* target, bool stopAtScrollContainer, Vector<TouchRestriction>* restrictions)
{
    u8 allowed = kTouchAll;
    for (auto* node = target; node; node = touchParent(node)) {
        if (!dom::isElement(node))
            continue;
        const auto* data = dom::data(dom::asElement(node));
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        if (!box || box->kind == layout::BoxKind::Inline)
            continue;
        if (const auto* action = box->computed().rare().touchAction.get()) {
            const u8 directions = touchDirections(*action);
            allowed &= directions;
            if (restrictions && (directions & kTouchPan) != kTouchPan) {
                PlaneTransform inverse;
                const auto transform = PlaneTransform::translation(-m_scrollX, -m_scrollY)
                    * layout::LayoutEngine::absoluteTransform(*box, m_scrollX, m_scrollY);
                const bool mapped = transform.inverse(inverse);
                restrictions->push({ inverse, mapped ? static_cast<u8>(directions & kTouchPan) : static_cast<u8>(0) });
            }
        }
        if ((!restrictions && !allowed) || (stopAtScrollContainer && box->has(layout::kBoxClipsOverflow)
            && (box->computed().box().overflowX != css::Keyword::Clip || box->computed().box().overflowY != css::Keyword::Clip)))
            break;
    }
    return allowed;
}

bool Content::dispatchTouch(TouchPhase phase, const TouchInput* contacts, dom::Node* const* targets, usize count, bool singleContact)
{
    auto& pan = m_touchPan;
    const auto& first = contacts[0];
    const u64 now = platform::monotonicMilliseconds();
    const u32 epoch = m_touchEpoch;
    if (phase == TouchPhase::Start) {
        stopTouchMomentum();
        if (!pan.target) {
            pan.target = targets[0] ? targets[0] : m_document.root();
            pan.identifier = first.identifier;
            pan.startX = pan.lastX = first.clientX;
            pan.startY = pan.lastY = first.clientY;
            pan.screenStartX = first.screenX;
            pan.screenStartY = first.screenY;
            pan.velocity.add(first.timestamp, first.clientX, first.clientY);
            pan.directions = kTouchPan;
            touchActions(pan.target, true, &pan.restrictions);
        }
        if (!singleContact)
            pan.blocked = true;
    }
    const bool allow = !m_script || m_script->dispatchTouch(phase, contacts, targets, count, !pan.scrolling && !m_frameTree->m_pinch.active);
    if (epoch != m_touchEpoch)
        return allow;
    if (!allow && (phase == TouchPhase::Start || phase == TouchPhase::Move))
        pan.blocked = true;
    if (phase == TouchPhase::Move && !singleContact)
        pan.blocked = true;
    for (usize i = 0; phase == TouchPhase::Move && singleContact && i < count && !pan.blocked; ++i) {
        const auto& point = contacts[i];
        if (point.identifier != pan.identifier)
            continue;
        pan.velocity.add(point.timestamp, point.clientX, point.clientY);
        float dx = pan.lastX - point.clientX, dy = pan.lastY - point.clientY;
        if (!pan.scrolling) {
            const float distance = hypotf(pan.screenStartX - point.screenX, pan.screenStartY - point.screenY);
            if (distance > kTouchSlop) {
                const float totalX = pan.startX - point.clientX, totalY = pan.startY - point.clientY;
                const bool horizontal = fabsf(totalX) > fabsf(totalY);
                const u8 axis = horizontal ? kTouchHorizontal : kTouchVertical;
                bool permitted = true;
                for (const auto& restriction : pan.restrictions) {
                    const auto start = restriction.local.map(pan.startX, pan.startY);
                    const auto current = restriction.local.map(point.clientX, point.clientY);
                    const float localX = start.x - current.x, localY = start.y - current.y;
                    const u8 direction = fabsf(localX) > fabsf(localY) ? (localX >= 0 ? kTouchLeft : kTouchRight)
                        : (localY >= 0 ? kTouchUp : kTouchDown);
                    if (!(restriction.directions & direction)) {
                        permitted = false;
                        break;
                    }
                }
                if (permitted) {
                    pan.directions &= axis;
                    const float fraction = 1 - kTouchSlop / distance;
                    dx = totalX * fraction;
                    dy = totalY * fraction;
                    const float horizontalDelta = pan.directions & kTouchHorizontal ? dx : 0;
                    const float verticalDelta = pan.directions & kTouchVertical ? dy : 0;
                    pan.scrolling = panTouch(pan.target, horizontalDelta, verticalDelta, pan.scroller);
                    if (pan.scrolling)
                        pan.delegated = delegatePan(point, kTouchSlop / distance);
                    if (pan.scrolling && m_script)
                        m_script->dispatchTouch(TouchPhase::Pan, contacts + count - 1, targets + count - 1, 1, false);
                    if (epoch != m_touchEpoch)
                        return allow;
                } else {
                    pan.blocked = true;
                }
            }
        }
        if (pan.scrolling && !pan.delegated) {
            const float horizontalDelta = pan.directions & kTouchHorizontal ? dx : 0;
            const float verticalDelta = pan.directions & kTouchVertical ? dy : 0;
            panTouch(pan.target, horizontalDelta, verticalDelta, pan.scroller);
        }
        pan.lastX = point.clientX;
        pan.lastY = point.clientY;
    }
    if (pan.blocked && !pan.answered && (phase == TouchPhase::Start || phase == TouchPhase::Move)) {
        pan.answered = true;
        PanGesture gesture;
        gesture.identifier = pan.identifier;
        gesture.prevented = true;
        m_client.contentPan(*this, gesture);
    }
    if (phase == TouchPhase::End || phase == TouchPhase::Cancel) {
        for (usize i = 0; i < count; ++i) {
            if (contacts[i].identifier == pan.identifier) {
                float velocityX, velocityY;
                const bool estimated = pan.velocity.estimate(contacts[i].timestamp, velocityX, velocityY);
                velocityX = pan.directions & kTouchHorizontal ? fmaxf(-4, fminf(4, velocityX)) : 0;
                velocityY = pan.directions & kTouchVertical ? fmaxf(-4, fminf(4, velocityY)) : 0;
                if (phase == TouchPhase::End && pan.scrolling && !pan.delegated && !pan.blocked && estimated && hypotf(velocityX, velocityY) > 0.15f)
                    m_touchMomentum = { pan.target, velocityX, velocityY, now, m_network.loop.scheduleFrame(platform::monotonicMilliseconds() + 16, &touchMomentum, this), pan.scroller };
                else
                    endTouchScroll(pan.scroller);
                pan = {};
            }
        }
    }
    return allow;
}

bool Content::click(float x, float y)
{
    if (hasLayout()) {
        sampleIndependentAnimations(nullptr);
        ensureLayout();
    }
    layout::Box* root = m_layout.root();
    if (!root)
        return true;
    paint::HitResult hit;
    if (!paint::hitTest(*root, x, y, hit, m_resolver, m_scrollX, m_scrollY, &m_paintCache.svg))
        return m_document.topLayer().isEmpty();
    dom::Node* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    if (!node)
        return true;
    dom::Element* target = dom::asElement(node);
    if (Frame* frame = frameFor(target)) {
        PlaneTransform inverse;
        if (layout::LayoutEngine::absoluteTransform(*hit.box, m_scrollX, m_scrollY).inverse(inverse)) {
            const auto point = inverse.map(x, y);
            float frameX = point.x - (hit.box->border.left + hit.box->padding.left).toFloat();
            float frameY = point.y - (hit.box->border.top + hit.box->padding.top).toFloat();
            if (frameX >= 0 && frameY >= 0 && frameX < hit.box->contentWidth().toFloat() && frameY < hit.box->contentHeight().toFloat())
                frame->click(frameX, frameY);
        }
        return false;
    }
    if (!m_script)
        return true;
    while (target && !dom::isFormControl(target))
        target = dom::parentElement(target);
    if (target && dom::formControlDisabled(target))
        return true;
    scriptNotifyUserActivation();
    bool mouseDown = m_script->dispatchEvent(node, "mousedown", true, true);
    if (mouseDown) {
        if (target && !dom::formControlDisabled(target))
            m_script->controlAction(target, "focus");
        else if (m_focusedControl)
            m_script->controlAction(m_focusedControl, "blur");
    }
    m_script->dispatchEvent(node, "mouseup", true, true);
    return m_script->dispatchEvent(node, "click", true, true);
}

void Content::scriptFocus(dom::Element* element, bool focused)
{
    if ((!focused && element != m_focusedControl) || (focused && element == m_focusedControl))
        return;
    dom::Element* previous = m_focusedControl;
    bool changed = false;
    if (previous) {
        Vector<char> value;
        dom::formControlValue(previous, value);
        changed = m_userEdited && StringView(value.data(), value.size()) != StringView(m_focusValue.data(), m_focusValue.size());
        for (dom::Element* parent = previous; parent; parent = dom::parentElement(parent)) {
            if (dom::ElementData* data = dom::data(parent))
                data->state &= ~(dom::kStateFocus | dom::kStateFocusVisible | dom::kStateFocusWithin);
        }
    }
    m_focusedControl = focused ? element : nullptr;
    m_focusValue.clear();
    m_userEdited = false;
    m_textInputRevision = 0;
    if (++m_textInputSession == 0)
        ++m_textInputSession;
    if (m_focusedControl) {
        for (dom::Element* parent = element; parent; parent = dom::parentElement(parent))
            m_document.ensureData(parent)->state |= dom::kStateFocusWithin;
        m_document.ensureData(element)->state |= dom::kStateFocus | dom::kStateFocusVisible;
        dom::formControlValue(element, m_focusValue);
    }
    layoutChanged();
    if (hasLayout())
        ensureLayout();
    publishTextInput();
    if (previous && changed && m_script)
        m_script->controlAction(previous, "change");
    if (focused)
        focusFrame();
}

void Content::focusFrame()
{
    Content* root = m_frameTree;
    Content* previous = root->m_focusedFrame ? root->m_focusedFrame : root;
    if (previous == this)
        return;
    root->m_focusedFrame = this;
    if (previous->m_script)
        previous->m_script->dispatchWindowEvent("blur");
    for (Content* child = this; child->m_embedder; child = child->m_embedder) {
        Content* parent = child->m_embedder;
        Frame* frame = parent->findFrame(child->m_frameId);
        if (frame && parent->m_script)
            parent->m_script->controlAction(frame->element(), "frameFocus");
    }
    if (root->m_focusedFrame == this && m_script)
        m_script->dispatchWindowEvent("focus");
}

void Content::publishTextInput()
{
    TextInputState state;
    state.documentId = m_documentId;
    state.session = m_textInputSession;
    state.revision = m_textInputRevision;
    dom::Element* element = m_focusedControl;
    if (element && dom::isTextControl(element) && isConnected(dom::asNode(element)) && !dom::formControlDisabled(element)) {
        state.active = true;
        state.multiline = dom::tagId(element) == LXB_TAG_TEXTAREA;
        state.readOnly = dom::hasAttribute(element, "readonly");
        dom::formControlValue(element, state.value);
        dom::formControlSelection(element, state.selectionStart, state.selectionEnd);
        StringView type = state.multiline ? StringView("textarea") : dom::attribute(element, "type");
        if (type.isEmpty())
            type = "text";
        state.type.append(type.data(), type.length());
        const dom::ElementData* data = dom::data(element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        layout::BoxGeometry geometry {};
        if (box && layout::LayoutEngine::absoluteGeometry(*box, geometry, m_scrollX, m_scrollY)) {
            state.x = geometry.x.toFloat() + (box->border.left + box->padding.left).toFloat();
            state.y = geometry.y.toFloat() + (box->border.top + box->padding.top).toFloat();
            state.width = box->contentWidth().toFloat();
            state.height = box->contentHeight().toFloat();
            state.fontSize = box->computed().font().fontSize;
            state.color = box->computed().color();
            state.background = box->computed().background().backgroundColor.resolve(state.color);
            if (!state.multiline && state.width > 0) {
                float lineHeight = ceilf(state.fontSize * 1.25f);
                if (state.height < lineHeight) {
                    float center = geometry.y.toFloat() + geometry.height.toFloat() * 0.5f;
                    state.y = center - lineHeight * 0.5f;
                    state.height = lineHeight;
                }
            }
        }
    }
    m_client.contentTextInput(*this, move(state));
}

void Content::scriptSelectionChanged(dom::Element* element)
{
    if (element == m_focusedControl)
        publishTextInput();
}

void Content::editTextInput(u32 session, u32 revision, StringView value, u32 start, u32 end, bool finish, bool submit)
{
    dom::Element* element = m_focusedControl;
    if (!element || session != m_textInputSession || revision < m_textInputRevision || !isConnected(dom::asNode(element)))
        return;
    platform::trace::event("input.apply", m_traceNavigation, "doc=%u session=%u revision=%u finish=%d submit=%d", m_documentId, session, revision, finish, submit);
    m_textInputRevision = revision;
    bool writable = !dom::hasAttribute(element, "readonly") && !dom::formControlDisabled(element);
    Vector<char> previous;
    dom::formControlValue(element, previous);
    bool changed = StringView(previous.data(), previous.size()) != value;
    bool committed = false;
    if (changed && writable && m_script && m_script->controlAction(element, "beforeinput", value) && m_focusedControl == element && session == m_textInputSession && isConnected(dom::asNode(element))) {
        dom::setFormControlValue(m_document, element, value, true);
        dom::setFormControlSelection(m_document, element, start, end);
        m_userEdited = true;
        committed = true;
        layoutChanged();
        const auto* data = dom::data(element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        if (box && box->computed().rare().fieldSizing == css::Keyword::Content)
            m_needsLayout = true;
        m_script->controlAction(element, "input");
    } else if (!changed) {
        u32 previousStart = 0;
        u32 previousEnd = 0;
        dom::formControlSelection(element, previousStart, previousEnd);
        if (start != previousStart || end != previousEnd)
            dom::setFormControlSelection(m_document, element, start, end);
    }
    if (m_focusedControl != element || session != m_textInputSession)
        return;
    if (committed) {
        invalidatePaint(element);
        m_needsPaint = true;
        invalidate(kScriptInvalidationDelay);
    }
    if (submit && m_script)
        m_script->controlAction(element, "submit");
    if (finish && m_script && m_focusedControl == element)
        m_script->controlAction(element, "blur");
    else if (!finish)
        publishTextInput();
}

void Content::setVisible(bool visible, bool notify)
{
    if (notify && !visible && !m_touchRoutes.isEmpty()) {
        Vector<TouchInput> inputs;
        for (const auto& entry : m_touchRoutes)
            inputs.push(entry.last);
        touch(TouchPhase::Cancel, inputs.data(), inputs.size());
    }
    Vector<Content*, Pool::Dom> changed;
    updateVisibility(visible, notify ? &changed : nullptr);
    for (Content* content : changed) {
        if (content->m_frameId && !content->m_frameTree->findFrame(content->m_frameId))
            continue;
        content->m_script->dispatchEvent(content->m_document.root(), "visibilitychange", true, false);
        content->m_script->dispatchEvent(content->m_document.root(), "webkitvisibilitychange", true, false);
    }
}

void Content::updateVisibility(bool visible, Vector<Content*, Pool::Dom>* changed)
{
    if (m_visible == visible)
        return;
    m_visible = visible;
    if (!visible) {
        stopTouchMomentum();
    } else {
        if (m_invalidationTimer.isValid())
            invalidate(0);
        if (m_cssAnimationTimer.isValid())
            scheduleAnimationTick();
    }
    if (changed && m_script)
        changed->push(this);
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->updateVisibility(visible, changed);
    }
}

void Content::setScrollPosition(float x, float y)
{
    if (x == m_scrollX && y == m_scrollY)
        return;
    m_scrollX = x;
    m_scrollY = y;
    resumeLazyImages();
    const bool anchored = m_anchorsDetached && !m_embedder;
    if (!anchored && (m_layout.hasStickyContent() || (m_layout.hasFixedContent() && !(m_compositeFixed && m_displayList && m_displayList->hasFixedForeground())))) {
        if (m_embedder || m_layout.hasStickyContent()) {
            m_paintCache.clear();
            m_needsPaint = true;
            m_scrollNeedsPaint = true;
        } else {
            m_scrollPaintPending = true;
        }
        invalidate(kScriptInvalidationDelay);
    }
    queueScrollEvent(nullptr);
}

void Content::dispatchHistoryEvents(bool popState, bool hashChanged)
{
    if (!m_script)
        return;
    if (popState)
        m_script->dispatchWindowEvent("popstate");
    if (hashChanged)
        m_script->dispatchWindowEvent("hashchange");
}

}
