#include "page/content.h"
#include "page/rendered_text.h"
#include "dom/preload_scanner.h"
#include "dom/xml.h"
#include "media_backend.h"

#include "base/utf8.h"
#include "css/shorthand_serializer.h"
#include "css/tokenizer.h"
#include "text/glyph_cache.h"
#include "text/segmentation.h"

#include <float.h>
#include <hb.h>
#include <math.h>
#include "net/public_suffix.h"
#include "net/cache_policy.h"
#include "net/fetch_metadata.h"
#include "net/http_date.h"
#include "net/integrity.h"
#include "net/mime_type.h"
#include "paint/hit_test.h"
#include "paint/painter.h"
#include "paint/svg.h"
#include "layout/inline_items.h"
#include "layout/box_builder.h"
#include "layout/box_model.h"
#include "style/computed_value.h"
#include "dom/form_control.h"
#include "platform/system_memory.h"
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
const layout::Box* svgFrame(dom::Element* element)
{
    if (element->node.ns != LXB_NS_SVG)
        return nullptr;
    const auto* data = dom::data(element);
    if (dom::tagId(element) == LXB_TAG_SVG && data && data->box)
        return static_cast<const layout::Box*>(data->box);
    return svgLayoutRoot(element);
}

u32 sourceTextOffset(const layout::InlineContent& content, const layout::TextBox& box, u32 rendered)
{
    u32 low = 0;
    u32 high = content.offsetRuns[box.firstOffsetRun + box.offsetRunCount - 1].sourceEnd;
    while (low < high) {
        const auto middle = low + (high - low) / 2;
        if (layout::renderedTextOffset(content, box, middle, false) < rendered)
            low = middle + 1;
        else
            high = middle;
    }
    return low;
}

u32 textOffsetAt(const layout::InlineContent& content, const layout::TextBox& box, const layout::FragmentItem& fragment, PlanePoint point)
{
    const bool reversed = bool(fragment.bidiLevel & 1) != content.sidewaysLeft;
    const float start = (content.vertical ? fragment.y : fragment.x).toFloat();
    const float size = (content.vertical ? fragment.height : fragment.width).toFloat();
    const float coordinate = fminf(fmaxf(content.vertical ? point.y : point.x, start), start + size);
    auto caret = [&](u32 source) {
        const auto rendered = layout::renderedTextOffset(content, box, source, false);
        const auto region = layout::textFragmentRegion(content, fragment, rendered, rendered, true);
        return content.vertical ? region.y.toFloat() : region.x.toFloat();
    };
    u32 first = sourceTextOffset(content, box, fragment.start);
    u32 last = sourceTextOffset(content, box, fragment.end);
    while (last > first + 1) {
        const auto middle = first + (last - first) / 2;
        if ((caret(middle) < coordinate) != reversed)
            first = middle;
        else
            last = middle;
    }
    return fabsf(caret(first) - coordinate) <= fabsf(caret(last) - coordinate) ? first : last;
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
constexpr float kMomentumDuration = 230;
constexpr u32 kMaximumImportDepth = 16;
constexpr u32 kMaximumLoadedSheets = 256;
constexpr u32 kMaximumImages = 2048;
constexpr float kAutomaticImageWidth = 300;
constexpr u32 kMaximumSvgFiles = 64;
constexpr usize kMaximumSvgFileBytes = 4u << 20;
constexpr float kLazyImageMargin = 300;
constexpr u32 kInvalidationDelay = 150;
constexpr u32 kScriptInvalidationDelay = 48;
constexpr u32 kParsedContentDelay = 500;
constexpr u64 kParsedContentRest = 10;
constexpr usize kSubstantialTextLength = 200;
constexpr u32 kMaximumRenderingDelay = 1000;
constexpr u32 kHiddenRenderingInterval = 1000;
constexpr float kSightMargin = 64;
constexpr double kMaximumAnimationWait = 86400000;
constexpr usize kMaximumScriptBytes = 8u << 20;
constexpr u32 kMaximumScripts = 1024;
constexpr u32 kMaximumPrefetches = 32;
constexpr usize kMaximumPreloads = 256;
constexpr usize kMaximumPreloadBytes = 4u << 20;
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

bool integrityHolds(const Vector<char, Pool::Network>& metadata, net::ResponseType type, const u8* data, usize length)
{
    return metadata.isEmpty() || (type != net::ResponseType::Opaque && net::matchesIntegrity(StringView(metadata.data(), metadata.size()), data, length));
}

template<typename Tag>
void applyFetchAttributes(const Tag& element, net::LoadOptions& options)
{
    options.referrerPolicy = net::parseReferrerPolicy(dom::attribute(element, "referrerpolicy"), options.referrerPolicy);
    if (!dom::hasAttribute(element, "crossorigin"))
        return;
    options.mode = net::RequestMode::Cors;
    options.credentials = dom::attribute(element, "crossorigin").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("use-credentials") ? net::CredentialsMode::Include : net::CredentialsMode::SameOrigin;
}

u8 hexValue(char c)
{
    if (isAsciiDigit(c))
        return static_cast<u8>(c - '0');
    char lower = static_cast<char>(c | 0x20);
    if (lower >= 'a' && lower <= 'f')
        return static_cast<u8>(lower - 'a' + 10);
    return 0xff;
}

void percentDecode(StringView text, Vector<char>& output)
{
    for (usize index = 0; index < text.length(); ++index) {
        if (text[index] == '%' && index + 2 < text.length()) {
            u8 high = hexValue(text[index + 1]);
            u8 low = hexValue(text[index + 2]);
            if (high != 0xff && low != 0xff) {
                output.push(static_cast<char>((high << 4) | low));
                index += 2;
                continue;
            }
        }
        output.push(text[index]);
    }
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
    return trimmed.isEmpty() || trimmed.equalsIgnoringAsciiCase("image/jpeg") || trimmed.equalsIgnoringAsciiCase("image/png") || trimmed.equalsIgnoringAsciiCase("image/gif") || trimmed.equalsIgnoringAsciiCase("image/webp") || trimmed.equalsIgnoringAsciiCase("image/apng")
        || (image::kDecodesAvif && trimmed.equalsIgnoringAsciiCase("image/avif"));
}

double parseDescriptorNumber(StringView text, bool& valid)
{
    double value = 0;
    double scale = 0;
    valid = false;
    for (char c : text) {
        if (c >= '0' && c <= '9') {
            valid = true;
            if (scale > 0) {
                value += static_cast<double>(c - '0') * scale;
                scale *= 0.1;
            } else {
                value = value * 10 + static_cast<double>(c - '0');
            }
        } else if (c == '.' && scale == 0) {
            scale = 0.1;
        } else {
            valid = false;
            return 0;
        }
    }
    return value;
}

template<typename Visitor>
void visitCandidates(StringView srcset, StringView fallback, float sizesWidth, const Visitor& visit)
{
    bool needsFallback = !fallback.isEmpty();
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
            const double number = parseDescriptorNumber(descriptor.substring(0, descriptor.length() - 1), valid);
            if (!valid || number <= 0)
                continue;
            if (unit == 'x')
                density = static_cast<float>(number);
            else if (unit == 'w') {
                density = static_cast<float>(number / sizesWidth);
                needsFallback = false;
            } else
                continue;
        }
        if (density == 1)
            needsFallback = false;
        visit(url, density);
    }
    if (needsFallback)
        visit(fallback, 1);
}

ImageProgress ignoreProgress(StringView)
{
    return ImageProgress::Unrequested;
}

template<typename Progress>
ImageSource chooseFromSrcset(StringView srcset, StringView fallback, float targetDensity, float sizesWidth, const Progress& progress)
{
    ImageSource best;
    ImageSource largest;
    visitCandidates(srcset, fallback, sizesWidth, [&](StringView url, float density) {
        if (density >= targetDensity && (best.url.isEmpty() || density < best.density))
            best = { url, density };
        if (largest.url.isEmpty() || density > largest.density)
            largest = { url, density };
    });
    if (best.url.isEmpty())
        return largest;
    if (largest.density == best.density || progress(best.url) != ImageProgress::Unrequested)
        return best;
    ImageSource loaded;
    visitCandidates(srcset, fallback, sizesWidth, [&](StringView url, float density) {
        if (density > best.density && (loaded.url.isEmpty() || density < loaded.density) && progress(url) == ImageProgress::Loaded)
            loaded = { url, density };
    });
    return loaded.url.isEmpty() ? best : loaded;
}

bool isJavaScriptType(StringView type)
{
    return net::isJavaScriptMimeType(type);
}

template<typename Tag>
bool isClassicScriptTag(const Tag& element)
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

bool mediaMatches(StringView media, const css::MediaEnvironment& environment)
{
    media = media.trimmedAsciiWhitespace();
    if (media.isEmpty())
        return true;
    Arena arena(Pool::Style, 1024);
    css::TokenList tokens;
    css::tokenize(media, arena, tokens);
    const css::MediaQueryList* list = css::parseMediaQueryList(tokens, media, css::TokenRange { 0, static_cast<u32>(tokens.size()) }, arena);
    return !list || css::evaluateMediaQueryList(list, environment);
}

template<typename Tag, typename Progress>
ImageSource choosePictureSource(const Tag& source, StringView imageSizes, const css::MediaEnvironment& environment, float density, float automaticWidth, const Progress& progress)
{
    if (!isSupportedImageType(dom::attribute(source, "type")) || !mediaMatches(dom::attribute(source, "media"), environment))
        return {};
    const StringView sizes = dom::hasAttribute(source, "sizes") ? dom::attribute(source, "sizes") : imageSizes;
    return chooseFromSrcset(dom::attribute(source, "srcset"), {}, density, css::resolveImageSizes(sizes, environment, automaticWidth), progress);
}

template<typename Tag, typename Progress>
ImageSource chooseOwnSource(const Tag& element, StringView srcsetName, StringView sizesName, StringView sourceName, const css::MediaEnvironment& environment, float density, float automaticWidth, const Progress& progress)
{
    const StringView source = dom::attribute(element, sourceName).trimmedAsciiWhitespace();
    const StringView srcset = dom::attribute(element, srcsetName);
    if (!srcset.trimmedAsciiWhitespace().isEmpty()) {
        const auto chosen = chooseFromSrcset(srcset, source, density, css::resolveImageSizes(dom::attribute(element, sizesName), environment, automaticWidth), progress);
        if (!chosen.url.isEmpty())
            return chosen;
    }
    return { source };
}

struct PreloadRequest {
    StringView address;
    net::RequestDestination destination { net::RequestDestination::Empty };
};

template<typename Tag>
PreloadRequest describePreload(const Tag& link, const css::MediaEnvironment& environment, float density)
{
    if (!hasToken(dom::attribute(link, "rel"), "preload") || !mediaMatches(dom::attribute(link, "media"), environment))
        return {};
    const StringView as = dom::attribute(link, "as").trimmedAsciiWhitespace();
    const StringView type = dom::attribute(link, "type").trimmedAsciiWhitespace();
    if (as.equalsIgnoringAsciiCase("image")) {
        if (isSupportedImageType(type))
            return { chooseOwnSource(link, "imagesrcset", "imagesizes", "href", environment, density, -1, ignoreProgress).url, net::RequestDestination::Image };
    } else if (as.equalsIgnoringAsciiCase("style")) {
        if (type.isEmpty() || type.equalsIgnoringAsciiCase("text/css"))
            return { dom::attribute(link, "href").trimmedAsciiWhitespace(), net::RequestDestination::Style };
    } else if (as.equalsIgnoringAsciiCase("script")) {
        if (type.isEmpty() || isJavaScriptType(type))
            return { dom::attribute(link, "href").trimmedAsciiWhitespace(), net::RequestDestination::Script };
    }
    return {};
}

bool isBlockedScriptMime(StringView essence)
{
    return essence.startsWith("image/") || essence.startsWith("audio/") || essence.startsWith("video/") || essence.equalsIgnoringAsciiCase("text/csv");
}


}

class Content::PreloadTarget : public net::ResourceClient {
public:
    explicit PreloadTarget(Content& owner)
        : loader(owner.m_network, *this)
    {
    }

    net::ResponseType responseType() const;
    void cancel();

    net::ResourceLoader loader;
    Preload* preload { nullptr };

protected:
    ~PreloadTarget() = default;
};

class Content::Preload final : public net::ResourceClient {
public:
    Preload(Content& owner, const net::Url& url, const net::LoadOptions& options, StringView digest, bool link)
        : owner(owner)
        , loader(owner.m_network, *this)
        , url(url.clone())
        , destination(options.destination)
        , mode(options.mode)
        , credentials(options.credentials)
        , fromLink(link)
    {
        integrity.append(digest.data(), digest.length());
    }

    ~Preload()
    {
        owner.m_network.loop.cancel(timer);
        dropBody();
        if (target)
            target->preload = nullptr;
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& address, u16 code, const net::HeaderList& fields) override
    {
        succeeded = code >= 200 && code < 300;
        if (target && !holds()) {
            target->onResourceResponse(address, code, fields);
            return;
        }
        responded = true;
        status = code;
        finalUrl = address.clone();
        for (usize index = 0; index < fields.size(); ++index)
            headers.add(fields.name(index), fields.value(index));
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (target && !holds()) {
            target->onResourceData(data, length);
            return;
        }
        if (discarded)
            return;
        body.append(data, length);
        owner.m_preloadBytes += length;
        if (target || owner.m_preloadBytes <= kMaximumPreloadBytes)
            return;
        if (fromLink) {
            discard();
            return;
        }
        paused = true;
        loader.setReadPaused(true);
    }

    void onResourceTiming(const net::Url& address, const net::ResourceTiming& value) override
    {
        if (fromLink) {
            if (owner.m_script)
                owner.m_script->resourceTiming(address, value, "link");
            return;
        }
        timingUrl = address.clone();
        timing = value.clone();
        timed = true;
    }

    void onResourceFinished(net::NetError result) override
    {
        if (result == net::NetError::Aborted)
            return;
        if (holds() && result == net::NetError::None && !integrityHolds(integrity, loader.responseType(), body.data(), body.size()))
            result = net::NetError::AccessDenied;
        const bool held = holds();
        finish(result);
        if (held && target)
            replay();
    }

    void finish(net::NetError result)
    {
        error = result;
        finished = true;
        settleSoon();
    }

    void attach(PreloadTarget& client)
    {
        client.preload = this;
        target = &client;
        if (!holds())
            replay();
        resume();
        if (finished)
            settleSoon();
    }

    void replay()
    {
        if (responded)
            target->onResourceResponse(finalUrl, status, headers);
        if (target && !body.isEmpty())
            target->onResourceData(body.data(), body.size());
        dropBody();
    }

    bool holds() const { return fromLink && !finished && !discarded && !integrity.isEmpty(); }

    bool answers(StringView digest) const
    {
        return !target && !delivered && !picture && (digest.isEmpty() || digest == StringView(integrity.data(), integrity.size()));
    }

    void settleSoon()
    {
        if (!timer.isValid())
            timer = owner.m_network.loop.schedule(0, &fired, this);
    }

    static void fired(void* context)
    {
        Preload* preload = static_cast<Preload*>(context);
        preload->timer = net::TimerId();
        preload->owner.settlePreload(preload);
    }

    void discard()
    {
        delivered = true;
        discarded = true;
        dropBody();
        resume();
    }

    void resume()
    {
        if (!paused)
            return;
        paused = false;
        loader.setReadPaused(false);
    }

    void dropBody()
    {
        owner.m_preloadBytes -= body.size();
        body = Vector<u8, Pool::Network>();
    }

    Content& owner;
    net::ResourceLoader loader;
    net::Url url;
    net::Url finalUrl;
    net::HeaderList headers;
    Vector<char, Pool::Network> integrity;
    Vector<u8, Pool::Network> body;
    Vector<dom::Element*, Pool::Network> links;
    net::Url timingUrl;
    net::ResourceTiming timing;
    PreloadTarget* target { nullptr };
    image::Image* picture { nullptr };
    net::TimerId timer;
    net::NetError error { net::NetError::None };
    usize announced { 0 };
    u16 status { 0 };
    net::RequestDestination destination;
    net::RequestMode mode;
    net::CredentialsMode credentials;
    bool fromLink;
    bool responded { false };
    bool succeeded { false };
    bool finished { false };
    bool delivered { false };
    bool timed { false };
    bool paused { false };
    bool discarded { false };
    bool settling { false };
    bool released { false };
};

net::ResponseType Content::PreloadTarget::responseType() const
{
    return preload ? preload->loader.responseType() : loader.responseType();
}

void Content::PreloadTarget::cancel()
{
    loader.cancel();
    if (!preload)
        return;
    preload->target = nullptr;
    preload->delivered = true;
    preload->loader.cancel();
    preload = nullptr;
}

template<typename Tag>
bool Content::isLazyImage(const Tag& element) const
{
    return m_script && scriptAllowsAuthorCode() && dom::attribute(element, "loading").equalsIgnoringAsciiCase("lazy");
}

class Content::Speculation final : public dom::PreloadScannerClient {
public:
    explicit Speculation(Content& owner)
        : scanner(*this, owner.m_script && owner.scriptAllowsAuthorCode())
        , m_owner(owner)
        , m_viewport(owner.m_viewport)
        , m_referrerPolicy(owner.m_documentReferrerPolicy)
        , m_upgradesInsecure(owner.m_upgradesInsecure)
    {
    }

    void onScannedTag(const dom::ScannedTag& tag) override
    {
        switch (tag.id()) {
        case LXB_TAG_BASE:
            readBase(tag);
            break;
        case LXB_TAG_META:
            readMeta(tag);
            break;
        case LXB_TAG_LINK:
            readLink(tag);
            break;
        case LXB_TAG_SCRIPT:
            readScript(tag);
            break;
        case LXB_TAG_PICTURE:
            m_inPicture = !tag.closes();
            m_pictureSrcset.clear();
            m_pictureSizes.clear();
            m_pictureHasSizes = false;
            break;
        case LXB_TAG_SOURCE:
            if (m_inPicture && m_pictureSrcset.isEmpty()
                && !choosePictureSource(tag, {}, environment(), m_owner.imageDensityTarget(), -1, ignoreProgress).url.isEmpty()) {
                const StringView srcset = dom::attribute(tag, "srcset");
                const StringView sizes = dom::attribute(tag, "sizes");
                m_pictureSrcset.append(srcset.data(), srcset.length());
                m_pictureSizes.append(sizes.data(), sizes.length());
                m_pictureHasSizes = dom::hasAttribute(tag, "sizes");
            }
            break;
        case LXB_TAG_IMG:
        case LXB_TAG_IMAGE:
            if (!m_owner.isLazyImage(tag)) {
                const auto media = environment();
                const float density = m_owner.imageDensityTarget();
                const StringView sizes = m_pictureHasSizes ? StringView(m_pictureSizes.data(), m_pictureSizes.size()) : dom::attribute(tag, "sizes");
                const auto progress = [&](StringView address) {
                    net::Url url;
                    net::LoadOptions options;
                    applyFetchAttributes(tag, options);
                    return resolve(address, url) ? m_owner.imageProgress(url, options) : ImageProgress::Unrequested;
                };
                const auto source = m_pictureSrcset.isEmpty()
                    ? chooseOwnSource(tag, "srcset", "sizes", "src", media, density, -1, progress)
                    : chooseFromSrcset(StringView(m_pictureSrcset.data(), m_pictureSrcset.size()), {}, density, css::resolveImageSizes(sizes, media, -1), progress);
                requestImage(tag, source.url);
            }
            break;
        case LXB_TAG_INPUT:
            if (dom::attribute(tag, "type").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("image"))
                requestImage(tag, dom::attribute(tag, "src").trimmedAsciiWhitespace());
            break;
        default:
            break;
        }
    }

    void releaseHeld()
    {
        auto held = move(m_held);
        for (Held& entry : held)
            start(entry.url, entry.options, StringView(entry.integrity.data(), entry.integrity.size()));
    }

    void forget(const net::Url& url)
    {
        for (usize index = m_held.size(); index-- > 0;) {
            if (m_held[index].url.href() == url.href())
                m_held.remove(index);
        }
    }

    dom::PreloadScanner scanner;

private:
    css::MediaEnvironment environment() const { return m_owner.mediaEnvironment(m_viewport); }

    bool resolve(StringView address, net::Url& url) const
    {
        return !address.isEmpty()
            && net::Url::parse(address, m_base.isValid() ? &m_base : &m_owner.baseUrl(), url, m_owner.m_document.encodingName())
            && (url.scheme() == StringView("https") || url.scheme() == StringView("http"));
    }

    void readBase(const dom::ScannedTag& tag)
    {
        if (m_baseSeen || !dom::hasAttribute(tag, "href"))
            return;
        m_baseSeen = true;
        net::Url base;
        if (net::Url::parse(dom::attribute(tag, "href"), &m_owner.fallbackBaseUrl(), base) && base.scheme() != StringView("data") && base.scheme() != StringView("javascript"))
            m_base = move(base);
    }

    void readMeta(const dom::ScannedTag& tag)
    {
        const auto name = dom::attribute(tag, "name").trimmedAsciiWhitespace();
        const auto content = dom::attribute(tag, "content");
        if (name.equalsIgnoringAsciiCase("viewport")) {
            m_viewport = ViewportDescription {};
            if (!m_owner.m_desktopLayout)
                parseViewportContent(content, m_viewport);
        } else if (name.equalsIgnoringAsciiCase("referrer")) {
            m_referrerPolicy = net::parseReferrerPolicy(content, m_referrerPolicy);
        } else if (dom::attribute(tag, "http-equiv").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("content-security-policy")) {
            m_upgradesInsecure |= requestsUpgrade(content);
        }
    }

    void readLink(const dom::ScannedTag& tag)
    {
        const auto rel = dom::attribute(tag, "rel");
        net::Url url;
        if (hasToken(rel, "stylesheet")) {
            const auto type = dom::attribute(tag, "type").trimmedAsciiWhitespace();
            if (hasToken(rel, "alternate") || dom::hasAttribute(tag, "disabled") || (!type.isEmpty() && !type.equalsIgnoringAsciiCase("text/css"))
                || !mediaMatches(dom::attribute(tag, "media"), environment()) || !resolve(dom::attribute(tag, "href").trimmedAsciiWhitespace(), url))
                return;
            net::LoadOptions options;
            options.destination = net::RequestDestination::Style;
            request(tag, url, options, false);
            return;
        }
        const auto described = describePreload(tag, environment(), m_owner.imageDensityTarget());
        if (described.destination == net::RequestDestination::Image) {
            requestImage(tag, described.address);
        } else if (resolve(described.address, url)) {
            net::LoadOptions options;
            options.destination = described.destination;
            request(tag, url, options, true);
        }
    }

    void readScript(const dom::ScannedTag& tag)
    {
        const bool module = dom::attribute(tag, "type").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("module");
        net::Url url;
        if (!m_owner.m_script || !m_owner.scriptAllowsAuthorCode() || (!module && (!isClassicScriptTag(tag) || dom::hasAttribute(tag, "nomodule")))
            || !resolve(dom::attribute(tag, "src").trimmedAsciiWhitespace(), url))
            return;
        net::LoadOptions options;
        options.destination = net::RequestDestination::Script;
        if (module) {
            options.mode = net::RequestMode::Cors;
            options.credentials = net::CredentialsMode::SameOrigin;
        }
        if (module || dom::hasAttribute(tag, "async") || dom::hasAttribute(tag, "defer"))
            hold(tag, url, options);
        else
            request(tag, url, options, false);
    }

    void hold(const dom::ScannedTag& tag, net::Url& url, net::LoadOptions& options)
    {
        options.referrerPolicy = m_referrerPolicy;
        applyFetchAttributes(tag, options);
        const StringView integrity = dom::attribute(tag, "integrity");
        if (net::isSameOrigin(m_owner.scriptOriginUrl(), url)) {
            start(url, options, integrity);
            return;
        }
        if (m_held.size() >= kMaximumPreloads)
            return;
        m_held.push({ move(url), options, {} });
        m_held.last().integrity.append(integrity.data(), integrity.length());
    }

    void start(const net::Url& url, net::LoadOptions& options, StringView integrity)
    {
        if (options.destination == net::RequestDestination::Image) {
            m_owner.loadImage(url, options, m_upgradesInsecure);
            return;
        }
        m_owner.completeOptions(options, m_upgradesInsecure);
        m_owner.preload(url, options, integrity, false);
    }

    void request(const dom::ScannedTag& tag, const net::Url& url, net::LoadOptions& options, bool link)
    {
        options.referrerPolicy = m_referrerPolicy;
        applyFetchAttributes(tag, options);
        m_owner.completeOptions(options, m_upgradesInsecure);
        m_owner.preload(url, options, dom::attribute(tag, "integrity"), link);
    }

    void requestImage(const dom::ScannedTag& tag, StringView address)
    {
        net::Url url;
        if (!resolve(address, url))
            return;
        net::LoadOptions options;
        options.destination = net::RequestDestination::Image;
        hold(tag, url, options);
    }

    struct Held {
        net::Url url;
        net::LoadOptions options;
        Vector<char, Pool::Network> integrity;
    };

    Content& m_owner;
    Vector<Held, Pool::Network> m_held;
    net::Url m_base;
    ViewportDescription m_viewport;
    Vector<char, Pool::Network> m_pictureSrcset;
    Vector<char, Pool::Network> m_pictureSizes;
    net::ReferrerPolicy m_referrerPolicy;
    bool m_upgradesInsecure;
    bool m_baseSeen { false };
    bool m_inPicture { false };
    bool m_pictureHasSizes { false };
};

class Content::Sheet final : public PreloadTarget {
public:
    Sheet(Content& owner, Sheet* parent, const css::MediaQueryList* media, Atom layer, dom::Node* node)
        : PreloadTarget(owner)
        , owner(owner)
        , id(++owner.m_nextSheetId)
        , parent(parent)
        , node(node)
        , media(media)
        , layer(layer)
        , depth(parent ? parent->depth + 1 : 0)
    {
        const auto encoding = parent ? StringView(parent->charset.data(), parent->charset.size()) : owner.m_document.encodingName();
        charset.append(encoding.data(), encoding.length());
    }

    void useCharset(StringView label)
    {
        charset.clear();
        charset.append(label.data(), label.length());
    }

    ~Sheet()
    {
        cancel();
        owner.m_sheetStore->release(sheet);
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        finalUrl = url.clone();
        originClean = net::isSameOrigin(owner.m_url, url) || responseType() == net::ResponseType::Cors || url.scheme() == StringView("data");
        accepted = status >= 200 && status < 300;
        if (!accepted)
            return;
        if (headers.get("content-type").isEmpty())
            return;
        net::MimeType mime;
        if (net::MimeType::extract(headers, mime) && mime.essence().equalsIgnoringAsciiCase("text/css")) {
            const auto encoding = mime.parameter("charset");
            if (dom::Document::knowsEncoding(encoding)) {
                useCharset(encoding);
                charsetFromResponse = true;
            }
            return;
        }
        accepted = owner.m_document.quirks() && net::isSameOrigin(owner.m_url, url);
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!accepted)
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
        if (error != net::NetError::None || !integrityHolds(integrity, responseType(), body.data(), body.size()))
            accepted = false;
        owner.sheetFinished(*this);
    }

    Content& owner;
    u32 id;
    Sheet* parent;
    dom::Node* node;
    Vector<char, Pool::Style> instructionData;
    Vector<char, Pool::Network> integrity;
    Vector<char, Pool::Style> charset;
    bool charsetFromResponse { false };
    bool disabled { false };
    bool explicitlyEnabled { false };
    Vector<char, Pool::Style> title;
    const css::StyleSheet* sheet { nullptr };
    const css::MediaQueryList* media;
    Atom layer;
    net::Url requestedUrl;
    net::Url finalUrl;
    Vector<u8, Pool::Network> body;
    Vector<Sheet*, Pool::Style> imports;
    u32 depth;
    bool accepted { false };
    bool done { false };
    bool connected { false };
    bool detached { false };
    bool removed { false };
    bool loaded { false };
    bool finishing { false };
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
        owner.prepareMediaRequest(options);
        options.destination = net::RequestDestination::Media;
        options.blobEntry = move(blob);
        options.cacheMode = net::CacheMode::NoStore;
        options.mode = net::RequestMode::NoCors;
        options.streamingResponse = true;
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
            pending = false;
            m_loader.cancel();
            return;
        }
        while (length) {
            ssize_t written = write(m_descriptor, bytes, length);
            if (written < 0 && errno == EINTR)
                continue;
            if (written <= 0) {
                m_accepted = false;
                pending = false;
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
        options.group = owner.scriptLoadGroup();
        options.traceNavigation = owner.m_traceNavigation;
        options.destination = net::RequestDestination::Font;
        options.mode = net::RequestMode::Cors;
        options.credentials = owner.scriptOpaqueOrigin() ? net::CredentialsMode::Omit : net::CredentialsMode::SameOrigin;
        options.siteForCookies = &owner.scriptTopOrigin();
        options.crossSiteCookies = owner.scriptCrossSiteCookies();
        options.upgradeInsecure = owner.m_upgradesInsecure;
        options.initiator = &owner.scriptOriginUrl();
        options.referrer = &owner.m_url;
        options.referrerPolicy = owner.m_documentReferrerPolicy;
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
            owner.imageLayoutChanged(image.get());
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
        if (replaced && hadInfo != image->hasInfo())
            owner.imageLayoutChanged(image.get());
        else
            owner.imageChanged();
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

class Content::SvgFile final : public net::ResourceClient {
public:
    SvgFile(Content& owner, net::Url&& url)
        : url(move(url))
        , m_owner(owner)
        , m_loader(owner.m_network, *this)
        , m_document(*owner.m_sheetStore, owner.m_svgImages.resolver())
    {
    }

    bool start(const net::LoadOptions& options)
    {
        m_pending = m_loader.start(url, options);
        return m_pending;
    }

    layout::SvgReference find(StringView fragment)
    {
        if (m_pending)
            return { nullptr, nullptr, true };
        Vector<char> id;
        percentDecode(fragment, id);
        dom::Element* element = m_document.find({ id.data(), id.size() });
        return { element, element ? &m_document.resolver() : nullptr, false };
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url&, u16 status, const net::HeaderList& headers) override
    {
        net::MimeType mime;
        m_accepted = status >= 200 && status < 300 && net::MimeType::extract(headers, mime) && dom::isXmlMimeType(mime.essence())
            && m_document.begin(mime.parameter("charset"));
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!m_accepted)
            return;
        m_bytes += length;
        m_accepted = m_bytes <= kMaximumSvgFileBytes && m_document.append(data, length);
        if (!m_accepted)
            m_loader.cancel();
    }

    void onResourceTiming(const net::Url& finalUrl, const net::ResourceTiming& timing) override
    {
        if (m_owner.m_script)
            m_owner.m_script->resourceTiming(finalUrl, timing, "use");
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted && m_accepted)
            return;
        m_pending = false;
        if (error == net::NetError::None && m_accepted && m_document.finish(url.href()))
            m_document.setEnvironment(m_owner.mediaEnvironment());
        m_owner.svgFileFinished();
    }

    const net::Url url;

private:
    Content& m_owner;
    net::ResourceLoader m_loader;
    paint::SvgDocument m_document;
    usize m_bytes { 0 };
    bool m_accepted { false };
    bool m_pending { false };
};

class Content::LinkPrefetch final : public net::ResourceClient {
public:
    LinkPrefetch(Content& owner, dom::Element* element, const net::Url& url)
        : owner(owner)
        , element(element)
        , url(url.clone())
        , loader(owner.m_network, *this)
    {
    }

    void onResourceRedirect(const net::Url&, u16) override { }
    void onResourceResponse(const net::Url&, u16, const net::HeaderList&) override { }
    void onResourceData(const u8*, usize) override { }
    void onResourceFinished(net::NetError error) override { finish(error == net::NetError::None); }

    void finish(bool loaded)
    {
        finished = true;
        succeeded = loaded;
        if (!owner.m_prefetchTimer.isValid())
            owner.m_prefetchTimer = owner.m_network.loop.schedule(0, &prefetchFinished, &owner);
    }

    Content& owner;
    dom::Element* element;
    net::Url url;
    net::ResourceLoader loader;
    bool started { false };
    bool finished { false };
    bool succeeded { false };
};

class Content::ScriptLoad final : public PreloadTarget {
public:
    void useCharset(StringView label)
    {
        charset.clear();
        charset.append(label.data(), label.length());
    }

    bool decode()
    {
        const StringView label(charset.data(), charset.size());
        const u8* bytes = reinterpret_cast<const u8*>(body.data());
        const bool wide = body.size() >= 2 && ((bytes[0] == 0xfe && bytes[1] == 0xff) || (bytes[0] == 0xff && bytes[1] == 0xfe));
        if (!external || (!wide && (label.equalsIgnoringAsciiCase("utf-8") || label.equalsIgnoringAsciiCase("utf8"))))
            return true;
        Vector<u8, Pool::Dom> decoded;
        if (!dom::Document::decodeText(bytes, body.size(), label, decoded))
            return false;
        body.clear();
        body.append(reinterpret_cast<const char*>(decoded.data()), decoded.size());
        return true;
    }

    ScriptLoad(Content& owner, dom::Element* element, ScriptQueue queue)
        : PreloadTarget(owner)
        , owner(owner)
        , element(element)
        , queue(queue)
    {
    }

    ~ScriptLoad() { cancel(); }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        finalUrl = url.clone();
        accepted = status >= 200 && status < 300;
        net::MimeType mime;
        const bool typed = net::MimeType::extract(headers, mime);
        if (typed && dom::Document::knowsEncoding(mime.parameter("charset")))
            useCharset(mime.parameter("charset"));
        const auto policy = net::parseCacheControl(headers);
        cacheable = url.scheme() == "https" && !policy.noStore && net::isStorableResponse(status, headers, policy);
        if (accepted && typed && isBlockedScriptMime(mime.essence()))
            accepted = false;
        if (module && (!typed || !isJavaScriptType(mime.essence())))
            accepted = false;
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!accepted)
            return;
        if (body.size() + length > kMaximumScriptBytes) {
            accepted = false;
            body = Vector<char, Pool::Script>();
            cancel();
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
        if (error != net::NetError::None || !integrityHolds(integrity, responseType(), reinterpret_cast<const u8*>(body.data()), body.size()))
            accepted = false;
        owner.scriptLoadFinished(*this);
    }

    Content& owner;
    dom::Element* element;
    net::Url finalUrl;
    net::Url requestedUrl;
    Vector<char, Pool::Script> body;
    Vector<char, Pool::Network> charset;
    Vector<char, Pool::Network> integrity;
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
        destroyDocument();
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

    void showRecord(const Ref<HistoryRecord>& record)
    {
        if (m_content && m_content->m_history.get() == record.get())
            return;
        if (m_content && m_content->m_history->documentId == record->documentId) {
            contentCancelNavigation(*m_content);
            m_loading = false;
            m_content->showHistory(record);
            return;
        }
        NavigationRequest request;
        request.url = record->url.clone();
        loadDocument(move(request), record);
    }

    void dispatchLoad()
    {
        if (!m_owner.m_script || !m_owner.isConnected(dom::asNode(m_element)) || (m_content && m_content->m_frameLoadMuted))
            return;
        m_dispatchingLoad = true;
        if (m_content)
            m_content->m_frameLoadInProgress = true;
        m_owner.m_script->dispatchEvent(dom::asNode(m_element), "load", false, false);
        m_dispatchingLoad = false;
        if (m_content)
            m_content->m_frameLoadInProgress = false;
    }

    bool finishBlankInsertion()
    {
        if (!m_attributeNavigation || m_committed || dom::hasAttribute(m_element, "srcdoc"))
            return false;
        const StringView source = dom::attribute(m_element, "src").trimmedAsciiWhitespace();
        net::Url url;
        if (!source.isEmpty() && m_owner.parseAddress(source, url) && !isBlank(url))
            return false;
        if (url.isValid())
            m_blankUrl = move(url);
        m_owner.m_network.loop.cancel(m_navigationTimer);
        m_navigationTimer = net::TimerId();
        m_attributeNavigation = false;
        m_loading = false;
        return true;
    }

    void stop()
    {
        m_owner.m_network.loop.cancel(m_navigationTimer);
        m_owner.m_network.loop.cancel(m_loadTimer);
        m_navigationTimer = net::TimerId();
        m_loadTimer = net::TimerId();
        m_attributeNavigation = false;
        m_pendingBlob.reset();
        m_traversalRecord.reset();
        m_loading = false;
        if (m_waitingResponse) {
            m_waitingResponse = false;
            m_loader.cancel();
        } else if (m_content) {
            m_content->scriptStop();
        }
    }

    bool navigateTo(NavigationRequest&& request)
    {
        if (m_detached)
            return false;
        if (allowedNavigation(request.url) || (m_content && isFragmentNavigation(m_content->url(), request.url)))
            contentNavigate(m_owner, move(request));
        return true;
    }

    void attributesChanged(bool replace = false)
    {
        m_replaceHistory = replace || !m_content || !m_content->m_loadFinished;
        m_traversalRecord.reset();
        m_attributeNavigation = true;
        m_navigation = NavigationRequest {};
        m_pendingBlob.reset();
        StringView source = dom::attribute(m_element, "src").trimmedAsciiWhitespace();
        if (source.substring(0, 5).equalsIgnoringAsciiCase("blob:") && !dom::hasAttribute(m_element, "srcdoc")) {
            net::Url url;
            if (m_owner.parseAddress(source, url))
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
        if (m_content) {
            m_content->unload();
            m_content->discardScript();
        }
    }

    Screen screenFor(float width, float height) const
    {
        Screen screen { width, height, m_owner.m_screen.pixelRatio, m_owner.m_screen.darkColorScheme, m_owner.m_screen.orientation, m_owner.m_screen.fullscreen, m_owner.m_screen.preferences };
        const dom::ElementData* data = dom::data(m_element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        if (box && box->contentWidth() > layout::LayoutUnit() && box->contentHeight() > layout::LayoutUnit()) {
            screen.width = box->contentWidth().toFloat();
            screen.height = box->contentHeight().toFloat();
        }
        return screen;
    }

    void updateViewport(float width, float height)
    {
        if (!m_content)
            return;
        const Screen screen = screenFor(width, height);
        if (!m_content->hasLayout() || m_content->m_screen != screen)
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
        const layout::Box* root = m_content->m_layout.root() ? m_content->m_layout.root()->firstChild : nullptr;
        const dom::ElementData* data = dom::data(m_element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        const bool sameScheme = !root || !box || root->computed().has(style::kStyleUsedDarkScheme) == box->computed().has(style::kStyleUsedDarkScheme);
        const u32 background = sameScheme ? m_content->m_canvasBackground : m_content->canvasColor();
        if (background & 0xff)
            list.fillRect(rect, background);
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
        if (frame.m_owner.m_runtime && frame.m_owner.m_runtime->isRunning()) {
            frame.m_navigationTimer = frame.m_owner.m_network.loop.schedule(1, &navigate, &frame);
            return;
        }
        frame.m_navigationTimer = net::TimerId();
        frame.beginNavigation();
    }

    bool loadLocalDocument(StringView location, StringView markup, bool initial, const Ref<DocumentSource>& source)
    {
        net::Url url;
        if (!net::Url::parse(location, nullptr, url) || !beginContent(url, ContentKind::Html, "utf-8", source, source->origin.url))
            return false;
        Vector<char, Pool::Network> referrer;
        net::computeReferrer(source->referrer, source->referrer, net::ReferrerPolicy::StrictOriginWhenCrossOrigin, referrer);
        m_content->setReferrer(StringView(referrer.data(), referrer.size()));
        if (!append(reinterpret_cast<const u8*>(markup.data()), markup.length()))
            return false;
        m_initialBlank = initial;
        m_content->finish();
        return true;
    }

    void initializeBlank()
    {
        if (!loadLocalDocument(m_blankUrl.isValid() ? m_blankUrl.href() : StringView("about:blank"), StringView(), true, m_owner.source())) {
            discard();
            return;
        }
        m_content->m_contentLoaded = true;
        m_content->m_windowLoaded = true;
        m_content->m_loadFinished = true;
        m_content->m_frameLoadInProgress = m_dispatchingLoad;
        if (m_content->m_script)
            m_content->m_script->dispatchWindowEvent("load");
    }

    bool replaceDocument(StringView markup)
    {
        const net::Url url = m_content->url().clone();
        const net::Url origin = m_content->scriptOriginUrl().clone();
        Ref<DocumentSource> source;
        if (url.scheme() == "about") {
            const auto& recorded = m_content->m_history->source;
            source = recorded && recorded->origin.matches(origin, m_content->m_opaqueOriginId, m_content->m_opaqueOrigin) ? recorded : m_content->source();
        }
        m_traversalRecord.reset();
        Vector<char, Pool::Network> referrer;
        referrer.append(m_content->m_referrer.data(), m_content->m_referrer.size());
        m_loading = true;
        m_committed = true;
        if (!beginContent(url, ContentKind::Html, "utf-8", source, origin))
            return false;
        m_content->setReferrer(StringView(referrer.data(), referrer.size()));
        if (!append(reinterpret_cast<const u8*>(markup.data()), markup.length()))
            return false;
        m_content->finish();
        return true;
    }

    void runJavascriptSource(const net::Url& url)
    {
        const bool initial = !m_content || m_initialBlank;
        if (!m_content)
            initializeBlank();
        Vector<char> markup;
        const bool replaces = m_content && m_owner.sharesOrigin(*m_content) && m_content->runJavascriptUrl(url, markup);
        if (m_detached || m_navigationTimer.isValid())
            return;
        if (replaces) {
            if (!replaceDocument(StringView(markup.data(), markup.size())))
                dropDocument();
        } else if (initial) {
            queueLoad();
        } else {
            m_loading = false;
            m_owner.scheduleScriptTask();
        }
    }

    void beginNavigation()
    {
        m_loader.cancel();
        m_waitingResponse = false;
        m_acceptBody = false;
        if (m_content && !m_initialBlank && !m_content->prepareToUnload()) {
            m_traversalRecord.reset();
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
                const StringView markup = dom::attribute(m_element, "srcdoc");
                const auto source = m_owner.source();
                source->markup.append(markup.data(), markup.length());
                if (!loadLocalDocument("about:srcdoc", StringView(source->markup.data(), source->markup.size()), false, source))
                    dropDocument();
                return;
            }
            StringView source = dom::attribute(m_element, "src").trimmedAsciiWhitespace();
            if (source.isEmpty() || source == "about:blank" || !m_owner.parseAddress(source, request.url)) {
                if (!m_committed && (!m_content || m_initialBlank)) {
                    if (previousSandbox != m_sandboxFlags)
                        discard();
                    queueLoad();
                    return;
                }
                m_committed = true;
                if (!loadLocalDocument("about:blank", StringView(), false, m_owner.source()))
                    dropDocument();
                return;
            }
            if (request.url.scheme() == "javascript") {
                runJavascriptSource(request.url);
                return;
            }
        }
        const Ref<DocumentSource> source = m_traversalRecord ? m_traversalRecord->source : request.source;
        if (m_traversalRecord && source && request.url.scheme() == "about" && request.url.pathname() == "srcdoc") {
            m_committed = true;
            if (!loadLocalDocument(request.url.href(), StringView(source->markup.data(), source->markup.size()), false, source))
                dropDocument();
            return;
        }
        if (m_owner.m_upgradesInsecure)
            net::upgradeInsecureUrl(request.url);
        const auto policy = navigationPolicy(request.url);
        if (policy != NavigationPolicy::Allow) {
            if (policy == NavigationPolicy::Ignore)
                keepDocument();
            else
                fail(request.url);
            return;
        }
        if (isBlank(request.url)) {
            m_committed = true;
            if (!loadLocalDocument(request.url.href(), StringView(), false, source ? source : m_owner.source()))
                dropDocument();
            return;
        }
        net::HeaderList headers;
        net::LoadOptions options;
        options.group = m_owner.scriptLoadGroup();
        options.destination = net::RequestDestination::Iframe;
        options.blobEntry = move(blob);
        options.mode = net::RequestMode::Navigate;
        options.userActivated = request.userActivated;
        options.credentials = net::CredentialsMode::Include;
        options.initiator = request.initiator.isValid() ? &request.initiator : &m_owner.scriptOriginUrl();
        options.siteForCookies = &m_owner.scriptTopOrigin();
        options.crossSiteCookies = m_owner.scriptCrossSiteCookies();
        options.upgradeInsecure = m_owner.m_upgradesInsecure;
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
        m_requestedUrl = request.url.clone();
        if (!m_loader.start(request.url, options))
            fail(request.url);
    }

    static bool isBlank(const net::Url& url)
    {
        return url.scheme() == "about" && url.pathname() == "blank";
    }

    enum class NavigationPolicy : u8 {
        Allow,
        Ignore,
        Block,
    };

    bool allowedNavigation(const net::Url& url) const { return navigationPolicy(url) == NavigationPolicy::Allow; }

    NavigationPolicy navigationPolicy(const net::Url& url) const
    {
        if (isBlank(url))
            return NavigationPolicy::Allow;
        if (!url.isValid() || (url.scheme() != "https" && url.scheme() != "http" && url.scheme() != "data" && url.scheme() != "blob"))
            return NavigationPolicy::Ignore;
        if (url.scheme() == "http" && m_owner.scriptOriginUrl().scheme() == "https")
            return NavigationPolicy::Block;
        bool repeated = false;
        for (const Content* ancestor = &m_owner; ancestor; ancestor = ancestor->m_embedder) {
            if (ancestor->m_url.withoutFragment() != url.withoutFragment())
                continue;
            if (repeated)
                return NavigationPolicy::Ignore;
            repeated = true;
        }
        return NavigationPolicy::Allow;
    }

    bool beginContent(const net::Url& url, ContentKind kind, StringView charset, const Ref<DocumentSource>& source, const net::Url& origin, StringView mime = {})
    {
        const bool opaque = (m_sandboxFlags & kSandboxOrigin) || (source ? source->origin.opaque : origin.scheme() != "http" && origin.scheme() != "https");
        const Ref<HistoryRecord> previousRecord = m_content ? m_content->m_history : Ref<HistoryRecord>();
        const bool replace = m_replaceHistory || !m_content || m_initialBlank;
        Content* initialWindow = m_initialBlank && m_content && m_content->m_script && !opaque
            && !m_content->m_opaqueOrigin && m_content->m_sandboxFlags == m_sandboxFlags
            && net::isSameOrigin(m_content->scriptOriginUrl(), origin) ? m_content : nullptr;
        if (initialWindow) {
            m_content = nullptr;
            m_initialBlank = false;
        } else {
            if (m_content) {
                m_content->unload();
                m_content->releaseWindow();
            }
            discard();
        }
        const Ref<HistoryRecord> record = move(m_traversalRecord);
        m_replaceHistory = false;
        m_owner.frameChanged(m_element);
        const Screen screen = screenFor(300, 150);
        auto* runtime = m_showsError || (opaque && (m_sandboxFlags & kSandboxScripts)) ? nullptr : m_owner.m_runtime;
        m_content = constructAt<Content>(memory::allocate(Pool::Dom, sizeof(Content)), m_owner.m_network, m_owner.m_fonts, m_owner.m_sharedSheetStore, static_cast<ContentClient&>(*this), runtime, url.clone(), screen, m_owner.m_documentId);
        m_content->m_embedder = &m_owner;
        m_content->m_visible = m_owner.m_visible;
        m_content->m_frozen = m_owner.m_frozen;
        m_content->m_frameTree = m_owner.m_frameTree;
        m_content->m_frameDepth = m_owner.m_frameDepth + 1;
        m_content->m_frameId = m_id;
        m_content->m_touchEpoch = ++m_owner.m_frameTree->m_nextTouchEpoch;
        m_content->m_sandboxFlags = m_sandboxFlags;
        const u32 documentId = contentAllocateContext();
        if (opaque) {
            m_content->m_opaqueOrigin = true;
            if (source && !(m_sandboxFlags & kSandboxOrigin))
                m_content->m_opaqueOriginId = source->origin.opaqueId;
            net::Url nullOrigin;
            net::Url::parse("about:blank", nullptr, nullOrigin);
            m_content->setOriginOverride(nullOrigin);
        }
        m_content->m_upgradesInsecure = m_owner.m_upgradesInsecure || (source && source->upgradesInsecure);
        if (source)
            m_content->m_frameBase = source->base.clone();
        if (source || url.scheme() == "blob") {
            m_content->inheritSecurity(source ? source->secure
                : net::isPotentiallyTrustworthy(origin) || (m_owner.m_opaqueOrigin && m_owner.scriptSecureContext()));
            if (!opaque)
                m_content->setOriginOverride(origin);
        }
        if (record && m_content->accepts(*record)) {
            record->documentId = documentId;
            m_content->setHistory(record);
        } else {
            m_content->setHistory(HistoryRecord::create(m_id, documentId, url));
        }
        if (source)
            m_content->m_history->source = source;
        net::Url attributeUrl;
        const StringView address = dom::attribute(m_element, "src").trimmedAsciiWhitespace();
        if (!address.isEmpty())
            net::Url::parse(address, &m_owner.baseUrl(), attributeUrl);
        const bool sharesEmbedder = m_owner.m_opaqueOrigin
            ? opaque && m_content->m_opaqueOriginId && m_content->m_opaqueOriginId == m_owner.m_opaqueOriginId
            : !opaque && net::isSameOrigin(origin, m_owner.scriptOriginUrl());
        m_content->m_permissionsPolicy.inherit(m_owner.m_permissionsPolicy, dom::attribute(m_element, "allow"), attributeUrl,
            { origin, opaque, sharesEmbedder, static_cast<bool>(source), dom::hasAttribute(m_element, "allowfullscreen") });
        Content& root = *m_owner.m_frameTree;
        root.m_client.contentAddFrameHistory(root, m_content->m_history, record ? record : previousRecord, replace || record);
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
        destroyDocument();
        if (m_owner.m_runtime)
            m_owner.m_runtime->collectClosedPages();
    }

    void destroyDocument()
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

    void fail(const net::Url& address)
    {
        m_acceptBody = false;
        m_waitingResponse = false;
        m_committed = true;
        const net::Url url = address.clone();
        net::Url origin;
        net::Url::parse("about:blank", nullptr, origin);
        m_showsError = true;
        const bool shown = beginContent(url, ContentKind::Html, "utf-8", {}, origin);
        m_showsError = false;
        if (shown)
            m_content->finish();
        else
            dropDocument();
    }

    void dropDocument()
    {
        m_acceptBody = false;
        discard();
        m_owner.frameChanged(m_element);
        queueLoad();
    }

    void keepDocument()
    {
        m_waitingResponse = false;
        m_traversalRecord.reset();
        if (m_content && !m_initialBlank && m_content->m_windowLoaded)
            queueLoad();
        else if (!m_content || m_initialBlank)
            m_loading = false;
        m_owner.scheduleScriptTask();
    }

    void queueLoad()
    {
        if (m_detached || m_waitingResponse || m_navigationTimer.isValid() || m_loadTimer.isValid())
            return;
        m_loadTimer = m_owner.m_network.loop.schedule(0, &deliverLoad, this);
    }

    static void deliverLoad(void* opaque)
    {
        Frame& frame = *static_cast<Frame*>(opaque);
        frame.m_loadTimer = net::TimerId();
        frame.m_loading = false;
        Content& owner = frame.m_owner;
        frame.dispatchLoad();
        if (frame.m_content && frame.m_content->m_windowLoaded)
            frame.m_content->m_loadFinished = true;
        owner.checkLoadEvent();
    }

    void onResourceRedirect(const net::Url& url, u16) override
    {
        if (isBlank(url) || !allowedNavigation(url)) {
            m_loader.cancel();
            fail(url);
            return;
        }
        m_requestedUrl = url.clone();
    }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        if (status == 204 || status == 205) {
            m_loader.cancel();
            keepDocument();
            return;
        }
        if (!m_owner.canEmbed(url, headers)) {
            m_loader.cancel();
            fail(url);
            return;
        }
        net::MimeType mime;
        bool valid = net::MimeType::extract(headers, mime);
        StringView type = valid ? mime.essence() : StringView();
        ContentKind kind;
        const bool attachment = net::headerTokenContains(headers.get("content-disposition"), "attachment");
        if (attachment || !contentKindForType(type, kind)) {
            if (!attachment && type == "application/pdf") {
                m_loader.cancel();
                fail(url);
                return;
            }
            if (status < 400 && !(m_sandboxFlags & kSandboxDownloads))
                m_owner.m_frameTree->m_client.contentDownload(downloadFromResponse(m_loader, url, headers));
            m_loader.cancel();
            keepDocument();
            return;
        }
        m_sandboxFlags |= responseSandboxFlags(headers);
        m_committed = true;
        m_waitingResponse = false;
        m_acceptBody = beginContent(url, kind, valid ? mime.parameter("charset") : StringView(), {}, m_loader.responseOrigin(), kind == ContentKind::Html ? StringView() : type);
        if (m_acceptBody) {
            m_content->setReferrer(m_loader.requestReferrer());
            m_content->setReferrerPolicy(headers.get("referrer-policy"));
            m_content->setInsecureRequestPolicy(headers);
            m_content->setLastModified(headers.get("last-modified"));
            m_content->setServerTiming(headers);
            m_content->setPermissionsPolicy(headers);
        }
        if (!m_acceptBody) {
            m_loader.cancel();
            dropDocument();
        }
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (!m_acceptBody)
            return;
        if (!append(data, length)) {
            m_loader.cancel();
            dropDocument();
        }
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::Aborted)
            return;
        if (!m_acceptBody) {
            if (m_waitingResponse)
                fail(m_requestedUrl);
            return;
        }
        m_acceptBody = false;
        if (m_content->m_kind == ContentKind::Image)
            m_content->finishImage(error == net::NetError::None);
        else
            m_content->finish();
    }

    u32 contentContextId() const override { return m_id; }
    u32 contentAllocateContext() override { return m_owner.m_frameTree->m_client.contentAllocateContext(); }
    u64 contentWindowGroup() const override { return m_owner.windowGroup(); }
    void contentReady(Content& content) override
    {
        m_owner.frameChanged(m_element);
        if (!content.m_scrollX && !content.m_scrollY)
            content.followFragment(true);
    }
    void contentLoadComplete(Content&) override
    {
        const bool running = m_owner.m_runtime && m_owner.m_runtime->isRunning();
        if (running || m_detached || m_waitingResponse || m_navigationTimer.isValid() || m_loadTimer.isValid())
            queueLoad();
        else
            deliverLoad(this);
    }
    void contentInvalidated(Content& content) override
    {
        m_owner.m_scrollNeedsPaint |= content.m_scrollNeedsPaint;
        m_owner.frameChanged(m_element);
    }

    void contentNavigate(Content&, NavigationRequest&& request) override
    {
        if (m_detached || (m_sandboxFlags & kSandboxForms && request.post))
            return;
        if (m_content && !request.post && isFragmentNavigation(m_content->url(), request.url)) {
            m_content->navigateToFragment(request.url, request.replace);
            return;
        }
        m_replaceHistory = request.replace || replacesEntry(request);
        loadDocument(move(request));
    }

    bool replacesEntry(const NavigationRequest& request) const
    {
        return !request.post && m_content && request.url.href() == m_content->url().href()
            && request.initiator.isValid() && net::isSameOrigin(request.initiator, m_content->scriptOriginUrl());
    }

    void loadDocument(NavigationRequest&& request, Ref<HistoryRecord> record = {})
    {
        m_attributeNavigation = false;
        m_traversalRecord = move(record);
        m_pendingBlob = move(request.blob);
        m_navigation = move(request);
        scheduleNavigation();
    }

    void contentReload(Content& content) override
    {
        m_replaceHistory = true;
        NavigationRequest request;
        request.url = content.url().clone();
        loadDocument(move(request), content.m_history);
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
        m_traversalRecord.reset();
    }

    usize contentHistoryLength(const Content&) const override
    {
        return m_owner.m_frameTree->m_client.contentHistoryLength(*m_owner.m_frameTree);
    }

    void contentTraverse(Content& content, i32 delta) override
    {
        if (!delta) {
            contentReload(content);
            return;
        }
        Content& root = *m_owner.m_frameTree;
        root.m_client.contentTraverse(root, delta);
    }

    void contentAddHistory(Content& content, const Ref<HistoryRecord>& record, bool replace) override
    {
        Content& root = *m_owner.m_frameTree;
        root.m_client.contentAddFrameHistory(root, record, content.m_history, replace || m_initialBlank);
    }

    void contentReplaceDocument(Content&, StringView markup) override
    {
        m_replaceHistory = true;
        if (!replaceDocument(markup))
            dropDocument();
    }

    void contentStopped(Content&) override
    {
        m_loading = false;
        m_owner.scheduleScriptTask();
    }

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
    Ref<HistoryRecord> m_traversalRecord;
    net::Url m_blankUrl;
    bool m_replaceHistory { false };
    bool m_dispatchingLoad { false };
    usize m_bytes { 0 };
    bool m_loading { false };
    bool m_initialBlank { false };
    bool m_committed { false };
    bool m_showsError { false };
    net::Url m_requestedUrl;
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
    if (m_script)
        m_script->releaseLocks();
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

void Content::discardScript()
{
    if (m_script)
        m_script->discard();
    for (auto* frame : m_frames) {
        if (auto* child = frame->current(false))
            child->discardScript();
    }
}

void Content::inheritWindow(const Ref<DocumentSource>& creator, u16 flags)
{
    m_sandboxFlags = flags;
    m_opaqueOrigin = creator->origin.opaque || (flags & kSandboxOrigin);
    m_opaqueOriginId = flags & kSandboxOrigin ? 0 : creator->origin.opaqueId;
    m_frameBase = creator->base.clone();
    if (!(flags & kSandboxOrigin))
        setOriginOverride(creator->origin.url);
    inheritSecurity(creator->secure);
    m_documentReferrerPolicy = creator->referrerPolicy;
    m_upgradesInsecure = creator->upgradesInsecure;
    m_history->source = creator;
}

Ref<DocumentSource> Content::source() const
{
    auto source = DocumentSource::create();
    source->origin = { scriptOriginUrl().clone(), m_opaqueOriginId, m_opaqueOrigin };
    source->base = baseUrl().clone();
    source->referrer = m_url.clone();
    source->referrerPolicy = m_documentReferrerPolicy;
    source->secure = scriptSecureContext();
    source->upgradesInsecure = m_upgradesInsecure;
    return source;
}

bool Content::accepts(const HistoryRecord& record) const
{
    const auto& origin = record.origin;
    if (!m_runtime || !origin.url.isValid() || (origin.opaque && m_opaqueOrigin))
        return net::isSameOrigin(record.url, m_url);
    return origin.matches(scriptOriginUrl(), m_opaqueOriginId, m_opaqueOrigin);
}

Ref<HistoryRecord> Content::nextHistory(const net::Url& url) const
{
    auto record = HistoryRecord::create(m_history->frameId, m_history->documentId, url);
    record->manualScrollRestoration = m_history->manualScrollRestoration;
    record->origin = m_history->origin.clone();
    record->source = m_history->source;
    record->initiator = m_history->initiator.clone();
    record->referrer = m_history->referrer.clone();
    record->referrerPolicy = m_history->referrerPolicy;
    return record;
}

void Content::releaseWindow()
{
    if (m_script)
        m_script->releaseWindow();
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
    if (action == 1) {
        if (Content* target = m_frameTree->contextInTree(id, false))
            target->focusFrame();
    }
    m_frameTree->m_client.contentWindowAction(id, action);
}

bool Content::scriptSecureContext() const
{
    return (m_inheritsSecurity ? m_inheritedSecurity : net::isPotentiallyTrustworthy(m_url))
        && (!m_embedder || m_embedder->scriptSecureContext());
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

NavigationRequest Content::navigationRequest(const net::Url& url, StringView policy, bool userActivated, const script::FormBody* form) const
{
    NavigationRequest request;
    request.url = url.clone();
    request.initiator = scriptOriginUrl().clone();
    request.source = source();
    request.referrer = m_url.clone();
    request.referrerPolicy = net::parseReferrerPolicy(policy, m_documentReferrerPolicy);
    request.userActivated = userActivated;
    if (form) {
        request.post = true;
        request.body.append(reinterpret_cast<const u8*>(form->bytes.data()), form->bytes.length());
        request.contentType.append(form->contentType.data(), form->contentType.length());
    }
    if (url.scheme() == "blob")
        request.blob = m_network.blobUrls.find(url);
    if (m_upgradesInsecure && (form || (url.hostname() == m_url.hostname() && url.port() == m_url.port())))
        net::upgradeInsecureUrl(request.url);
    return request;
}

DownloadRequest downloadFromResponse(const net::ResourceLoader& loader, const net::Url& url, const net::HeaderList& headers)
{
    DownloadRequest download;
    download.request.url = url.clone();
    download.request.initiator = loader.initiator().clone();
    net::Url::parse(loader.requestReferrer(), nullptr, download.request.referrer);
    download.request.referrerPolicy = net::ReferrerPolicy::UnsafeUrl;
    download.request.blob = loader.blobEntry();
    download.request.post = loader.method() == net::HttpMethod::Post;
    if (download.request.post) {
        const StringView type = loader.requestContentType();
        download.request.body.append(loader.requestBody().data(), loader.requestBody().size());
        download.request.contentType.append(type.data(), type.length());
    }
    const StringView disposition = headers.get("content-disposition");
    download.disposition.append(disposition.data(), disposition.length());
    net::MimeType mime;
    if (net::MimeType::extract(headers, mime))
        download.type.append(mime.essence().data(), mime.essence().length());
    u64 size = 0;
    if (!headers.contains("content-encoding") && net::parseDecimal(headers.get("content-length").trimmedAsciiWhitespace(), size))
        download.size = static_cast<i64>(size);
    return download;
}

bool Content::scriptDownload(const net::Url& url, StringView name, StringView policy)
{
    if (m_sandboxFlags & kSandboxDownloads)
        return true;
    const bool blob = url.scheme() == "blob";
    if (!blob && url.scheme() != "data" && (m_opaqueOrigin || !net::isSameOrigin(url, scriptOriginUrl())))
        return false;
    DownloadRequest download;
    download.request = navigationRequest(url, policy, scriptHasUserActivation(), nullptr);
    if (blob) {
        if (!download.request.blob)
            return false;
        const StringView type = download.request.blob->type();
        download.type.append(type.data(), type.length());
        download.size = static_cast<i64>(download.request.blob->size());
    }
    download.name.append(name.data(), name.length());
    return m_frameTree->m_client.contentDownload(move(download));
}

bool Content::parseAddress(StringView source, net::Url& url) const
{
    return net::Url::parse(source, &baseUrl(), url, m_document.encodingName());
}

bool Content::navigateExisting(u32 id, NavigationRequest&& request)
{
    if (request.url.scheme() == "javascript") {
        auto* target = m_frameTree->contextInTree(id, true);
        if (!target)
            target = m_frameTree->m_client.contentWindow(id);
        if (!target || !canNavigate(target, target->m_embedder, request.userActivated))
            return false;
        if (sharesOrigin(*target))
            target->queueJavascriptUrl(request.url);
        return true;
    }
    if (id != m_frameTree->m_frameId) {
        if (auto* frame = m_frameTree->findFrame(id))
            return canNavigate(frame->current(false), &frame->owner(), request.userActivated) && frame->navigateTo(move(request));
        auto* target = m_frameTree->m_client.contentWindow(id);
        if (!target || !canNavigate(target, target->m_embedder, request.userActivated))
            return false;
        if (auto* frame = target->m_frameTree->findFrame(id))
            return frame->navigateTo(move(request));
        target->m_frameTree->m_client.contentNavigate(*target->m_frameTree, move(request));
        return true;
    }
    if (!canNavigate(m_frameTree, nullptr, request.userActivated))
        return false;
    m_frameTree->m_client.contentNavigate(*m_frameTree, move(request));
    return true;
}

void Content::queueJavascriptUrl(const net::Url& url)
{
    if (m_unloaded)
        return;
    m_javascriptUrls.push(url.clone());
    if (!m_javascriptTimer.isValid())
        m_javascriptTimer = m_network.loop.schedule(0, &javascriptUrlFired, this);
}

bool Content::runJavascriptUrl(const net::Url& url, Vector<char>& markup)
{
    if (!m_script || !scriptAllowsAuthorCode())
        return false;
    Vector<char> bytes;
    percentDecode(url.href().substring(11), bytes);
    Vector<u8, Pool::Dom> source;
    if (!dom::Document::decodeText(reinterpret_cast<const u8*>(bytes.data()), bytes.size(), "utf-8", source))
        return false;
    return m_script->evaluateUrl(StringView(reinterpret_cast<const char*>(source.data()), source.size()), m_url.href(), markup);
}

void Content::javascriptUrlFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    if (content.m_runtime && content.m_runtime->isRunning()) {
        content.m_javascriptTimer = content.m_network.loop.schedule(1, &javascriptUrlFired, &content);
        return;
    }
    content.m_javascriptTimer = net::TimerId();
    if (content.m_unloaded || content.m_javascriptUrls.isEmpty())
        return;
    const net::Url url = move(content.m_javascriptUrls[0]);
    content.m_javascriptUrls.remove(0);
    if (!content.m_javascriptUrls.isEmpty())
        content.m_javascriptTimer = content.m_network.loop.schedule(0, &javascriptUrlFired, &content);
    Vector<char> markup;
    if (content.runJavascriptUrl(url, markup) && !content.m_unloaded)
        content.m_client.contentReplaceDocument(content, StringView(markup.data(), markup.size()));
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
    auto request = navigationRequest(url, {}, scriptHasUserActivation());
    const Content* target = m_frameTree->contextInTree(id, false);
    request.replace = replace || (target && !target->m_loadFinished && !request.userActivated);
    return navigateExisting(id, move(request));
}

bool Content::scriptOpenWindow(StringView target, const net::Url* url, u32& id, bool userActivated, StringView policy, script::ScriptHost* entry, bool noopener, const script::FormBody* form, bool popup)
{
    auto& source = entry ? *static_cast<Content*>(entry) : *this;
    if (target.isEmpty())
        target = "_blank";
    const bool special = target.equalsIgnoringAsciiCase("_self") || target.equalsIgnoringAsciiCase("_parent") || target.equalsIgnoringAsciiCase("_top");
    if (special) {
        id = target.equalsIgnoringAsciiCase("_top") ? m_frameTree->m_frameId
            : target.equalsIgnoringAsciiCase("_parent") && m_embedder ? m_embedder->m_frameId : m_frameId;
    } else {
        id = target.equalsIgnoringAsciiCase("_blank") ? ~0u : m_frameTree->m_client.contentNamedWindow(target);
        if (id == ~0u) {
            if (source.m_sandboxFlags & kSandboxPopups)
                return false;
            if (m_screen.preferences.blocksPopups) {
                if (!userActivated && !source.scriptHasUserActivation())
                    return false;
                source.m_frameTree->consumeUserActivation();
            }
            NavigationRequest request;
            if (url)
                request = source.navigationRequest(*url, policy, userActivated, form);
            if (!m_frameTree->m_client.contentOpenWindow(*this, target, url ? &request : nullptr, id, noopener, popup))
                return false;
            if (noopener)
                id = ~0u;
            return true;
        }
    }
    const bool opened = !url || source.navigateExisting(id, source.navigationRequest(*url, policy, userActivated, form));
    if (noopener && !special)
        id = ~0u;
    return opened;
}

bool Content::scriptDomainSettable(StringView value) const
{
    if (m_opaqueOrigin || (m_sandboxFlags & kSandboxDomain) || value.isEmpty())
        return false;
    const StringView host = scriptOriginUrl().hostname();
    if (host == value)
        return true;
    return host.length() > value.length() && host.endsWith(value) && host[host.length() - value.length() - 1] == '.' && !net::isPublicSuffix(value);
}

void Content::setPermissionsPolicy(const net::HeaderList& headers)
{
    headers.forEachValue("permissions-policy", [&](StringView policy) { m_permissionsPolicy.declare(policy); });
}

device::FeatureMask Content::scriptDeviceFeatures() const
{
    device::FeatureMask features = 0;
    if (m_frameTree->m_opaqueOrigin || !scriptSecureContext())
        return features;
    for (u32 index = 0; index < device::kFeatureCount; ++index) {
        const auto feature = static_cast<device::Feature>(index);
        if (m_permissionsPolicy.allows(feature))
            features |= device::maskOf(feature);
    }
    for (const Content* content = this; content->m_embedder; content = content->m_embedder) {
        if (!sharesOrigin(*content->m_embedder))
            features &= static_cast<device::FeatureMask>(~device::maskOf(device::Feature::Notifications));
    }
    return features;
}

bool Content::scriptDeviceFocused() const
{
    const Content* focused = m_frameTree->m_focusedFrame ? m_frameTree->m_focusedFrame : m_frameTree;
    return focused == this || sharesOrigin(*focused);
}

void Content::focusedFrameChanged()
{
    if (m_script)
        m_script->focusedFrameChanged();
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->focusedFrameChanged();
    }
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

template <class Visit> void Content::visitContents(Visit visit)
{
    Vector<Content*> contents;
    contents.push(this);
    while (!contents.isEmpty()) {
        Content* content = contents.takeLast();
        for (auto* frame : content->m_frames) {
            if (Content* child = frame->current(false))
                contents.push(child);
        }
        visit(*content);
    }
}

void Content::consumeUserActivation()
{
    visitContents([](Content& content) { content.m_userActivationUntil = 0; });
}

bool Content::scriptFullscreenAllowed() const
{
    return !m_unloaded && m_permissionsPolicy.allows(device::Feature::Fullscreen) && m_frameTree->m_client.contentSupportsFullscreen();
}

bool Content::scriptEnterFullscreen()
{
    Content& root = *m_frameTree;
    root.consumeUserActivation();
    if (!root.m_fullscreen.wanted) {
        if (!root.m_client.contentFullscreenRequested(true))
            return false;
        root.m_fullscreen.wanted = true;
    } else if (root.m_screen.fullscreen) {
        root.m_fullscreen.entered = true;
        root.scheduleScriptTask();
    }
    return true;
}

Content* Content::fullscreenHolder() const
{
    if (!m_embedder || m_fullscreen.elements > 1)
        return nullptr;
    const Frame* frame = m_embedder->findFrame(m_frameId);
    const auto* data = frame ? dom::data(frame->element()) : nullptr;
    return data && (data->state & dom::kStateFullscreenFrame) ? nullptr : m_embedder;
}

void Content::scriptLeaveFullscreen()
{
    Content& root = *m_frameTree;
    const Content* outermost = this;
    while (const Content* holder = outermost->fullscreenHolder())
        outermost = holder;
    if (outermost == &root && root.m_fullscreen.elements <= 1 && root.m_fullscreen.wanted) {
        root.m_fullscreen.wanted = false;
        root.m_client.contentFullscreenRequested(false);
        return;
    }
    root.m_fullscreen.leaving.push(m_frameId);
    root.scheduleScriptTask();
}

void Content::fullscreenAction(dom::Element* element, const char* action)
{
    if (!element)
        element = m_document.documentElement();
    if (m_script && element)
        m_script->controlAction(element, action);
}

void Content::settleFullscreen()
{
    if (m_embedder)
        return;
    if (!m_fullscreen.entered && !m_fullscreen.left && m_fullscreen.leaving.isEmpty())
        return;
    const auto leaving = move(m_fullscreen.leaving);
    m_fullscreen.leaving = {};
    if (m_fullscreen.left) {
        m_fullscreen.left = false;
        Vector<u32> contents;
        visitContents([&](Content& content) { contents.push(content.m_frameId); });
        for (const u32 id : contents) {
            if (Content* content = contextInTree(id, false))
                content->fullscreenAction(nullptr, "leaveAllFullscreen");
        }
    } else {
        for (const u32 id : leaving) {
            Content* content = contextInTree(id, false);
            if (!content)
                continue;
            Vector<u32> descendants;
            for (auto* frame : content->m_frames) {
                if (Content* child = frame->current(false))
                    child->visitContents([&](Content& inner) { descendants.push(inner.m_frameId); });
            }
            for (const u32 descendant : descendants) {
                if (Content* inner = contextInTree(descendant, false))
                    inner->fullscreenAction(nullptr, "leaveAllFullscreen");
            }
            while (content) {
                Content* holder = content->fullscreenHolder();
                content->fullscreenAction(nullptr, "leaveFullscreen");
                content = holder;
            }
        }
    }
    const bool entered = m_fullscreen.entered;
    m_fullscreen.entered = false;
    Vector<u32> contents;
    visitContents([&](Content& content) { contents.push(content.m_frameId); });
    for (const u32 id : contents) {
        Content* content = contextInTree(id, false);
        if (!entered || !content || !content->m_script || !content->m_document.documentElement()
            || !content->m_script->controlAction(content->m_document.documentElement(), "finishFullscreenRequests"))
            continue;
        for (; content && content->m_embedder; content = content->m_embedder) {
            Frame* frame = content->m_embedder->findFrame(content->m_frameId);
            if (!frame)
                break;
            content->m_embedder->fullscreenAction(frame->element(), "enterFullscreen");
        }
    }
    for (const u32 id : contents) {
        if (Content* content = contextInTree(id, false))
            content->fullscreenAction(nullptr, "announceFullscreen");
    }
    if (entered && m_fullscreen.wanted && !m_fullscreen.elements) {
        m_fullscreen.wanted = false;
        m_client.contentFullscreenRequested(false);
    }
}

u16 Content::frameSandboxFlags(dom::Element* element) const
{
    if (!dom::hasAttribute(element, "sandbox"))
        return m_sandboxFlags;
    StringView tokens = dom::attribute(element, "sandbox");
    return parseSandboxFlags(tokens) | m_sandboxFlags;
}

template<typename Callback>
static void forEachPolicyDirective(StringView policies, Callback&& callback)
{
    bool first = true;
    for (usize offset = 0; offset < policies.length();) {
        usize end = offset;
        while (end < policies.length() && policies[end] != ';' && policies[end] != ',')
            ++end;
        const auto directive = policies.substring(offset, end - offset).trimmedAsciiWhitespace();
        usize nameEnd = 0;
        while (nameEnd < directive.length() && !isAsciiWhitespace(directive[nameEnd]))
            ++nameEnd;
        callback(directive.substring(0, nameEnd), directive.substring(nameEnd), first);
        first = end < policies.length() && policies[end] == ',';
        offset = end + 1;
    }
}

u16 Content::responseSandboxFlags(const net::HeaderList& headers)
{
    u16 flags = 0;
    headers.forEachValue("content-security-policy", [&](StringView policy) {
        bool seen = false;
        forEachPolicyDirective(policy, [&](StringView name, StringView value, bool first) {
            if (first)
                seen = false;
            if (!seen && name.equalsIgnoringAsciiCase("sandbox")) {
                flags |= parseSandboxFlags(value);
                seen = true;
            }
        });
    });
    return flags;
}

bool Content::requestsUpgrade(StringView policy)
{
    bool upgrades = false;
    forEachPolicyDirective(policy, [&](StringView name, StringView, bool) {
        upgrades |= name.equalsIgnoringAsciiCase("upgrade-insecure-requests");
    });
    return upgrades;
}

void Content::setInsecureRequestPolicy(StringView policy)
{
    m_upgradesInsecure |= requestsUpgrade(policy);
}

void Content::setInsecureRequestPolicy(const net::HeaderList& headers)
{
    headers.forEachValue("content-security-policy", [&](StringView policy) { setInsecureRequestPolicy(policy); });
}

u16 Content::parseSandboxFlags(StringView tokens)
{
    u16 flags = kSandboxOrigin | kSandboxScripts | kSandboxForms | kSandboxModals |
        kSandboxOtherNavigation | kSandboxTopNavigation | kSandboxTopNavigationWithActivation | kSandboxPopups | kSandboxPropagate |
        kSandboxDomain | kSandboxDownloads;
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
        else if (token.equalsIgnoringAsciiCase("allow-downloads"))
            flags &= ~kSandboxDownloads;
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
        m_frameTree->m_client.contentFrameRemoved(*m_frameTree, frame->id());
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
    if (content.m_runtime)
        content.m_runtime->collectClosedPages();
}

bool Content::framesLoading() const
{
    for (Frame* frame : m_frames) {
        if (frame->loading())
            return true;
    }
    return false;
}

static bool keepsTypedText(dom::Element* element)
{
    if (!dom::isTextControl(element) || dom::attribute(element, "type").equalsIgnoringAsciiCase("password"))
        return false;
    const StringView filling = dom::attribute(element, "autocomplete").trimmedAsciiWhitespace();
    return !filling.equalsIgnoringAsciiCase("off") && !filling.equalsIgnoringAsciiCase("one-time-code") && filling.find("cc-") == StringView::kNotFound;
}

template <typename Visitor> static void visitTypedFields(dom::Node* root, Visitor&& visit)
{
    u32 order = 0;
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (dom::isElement(node) && keepsTypedText(dom::asElement(node)))
            visit(dom::asElement(node), order++);
    }
}

void Content::collectTypedFields(Vector<TypedField>& fields)
{
    visitTypedFields(m_document.root(), [&](dom::Element* element, u32 order) {
        const auto* data = dom::data(element);
        if (!data || !data->control || !data->control->userValue)
            return;
        TypedField field;
        const StringView id = dom::attribute(element, "id"), name = dom::attribute(element, "name");
        field.id.append(id.data(), id.length());
        field.name.append(name.data(), name.length());
        field.value.append(data->control->value.data(), data->control->value.size());
        field.order = order;
        fields.push(move(field));
    });
}

void Content::restoreTypedFields()
{
    if (m_typedFields.isEmpty())
        return;
    Vector<dom::Element*> restored;
    visitTypedFields(m_document.root(), [&](dom::Element* element, u32 order) {
        const auto* data = dom::data(element);
        if (data && data->control && data->control->userValue)
            return;
        const StringView id = dom::attribute(element, "id"), name = dom::attribute(element, "name");
        for (usize index = 0; index < m_typedFields.size(); ++index) {
            const TypedField& field = m_typedFields[index];
            if (StringView(field.id.data(), field.id.size()) != id || StringView(field.name.data(), field.name.size()) != name
                || (id.isEmpty() && field.order != order))
                continue;
            dom::setFormControlValue(m_document, element, StringView(field.value.data(), field.value.size()), true);
            scriptMutated(dom::asNode(element), script::Mutation::FormControl);
            restored.push(element);
            m_typedFields.remove(index);
            break;
        }
    });
    for (dom::Element* element : restored) {
        if (m_script && isConnected(dom::asNode(element))) {
            m_script->controlAction(element, "input", "insertReplacementText");
            m_script->controlAction(element, "change");
        }
    }
}

void Content::purgeSvgCache()
{
    m_paintCache.svg.clear();
    m_svgImages.clear();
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
    if (!data || !data->box) {
        m_paintCache.clear();
        return;
    }
    static_cast<layout::Box*>(data->box)->invalidatePaint();
    if (m_paintRebuildPending && !m_paintCache.isEmpty() && (m_unpaintedElements.isEmpty() || m_unpaintedElements.last() != data))
        m_unpaintedElements.push(data);
}

void Content::invalidateSvgPaint(dom::Node* node)
{
    dom::Element* root = nullptr;
    for (; node && node->ns == LXB_NS_SVG; node = node->parent) {
        if (dom::isElement(node) && dom::tagId(dom::asElement(node)) == LXB_TAG_SVG)
            root = dom::asElement(node);
    }
    if (const auto* data = root ? dom::data(root) : nullptr; data && data->box)
        invalidatePaint(root);
}

void Content::beginPaintRebuild()
{
    if (m_paintRebuildPending)
        return;
    m_paintRebuildPending = true;
    m_paintRebuild.capture(m_paintCache, m_layout.root());
}

void Content::finishPaintRebuild()
{
    if (m_paintRebuildPending) {
        m_paintRebuildPending = false;
        m_paintRebuild.restore(m_paintCache, m_layout.root(), m_layout.context().replacedContent());
        m_paintRebuild = {};
    }
    for (const dom::ElementData* owner : m_unpaintedElements)
        m_layout.invalidateElementPaint(owner);
    for (const dom::ElementData* owner : m_redecoratedElements)
        m_layout.invalidateDecoratedText(owner);
    m_unpaintedElements.clear();
    m_redecoratedElements.clear();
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

static bool sourceSchemeMatches(StringView allowed, StringView actual)
{
    return allowed.equalsIgnoringAsciiCase(actual) || (allowed.equalsIgnoringAsciiCase("http") && actual == "https");
}

static bool originMatchesSource(StringView source, const net::Url& self, const net::Url& origin)
{
    if (source == "*")
        return origin.scheme() == "http" || origin.scheme() == "https" || origin.scheme() == self.scheme();
    if (source.equalsIgnoringAsciiCase("'self'"))
        return net::isSameOrigin(origin, self)
            || (origin.scheme() == "https" && self.scheme() == "http" && origin.hostname() == self.hostname() && origin.effectivePort() == 443 && self.effectivePort() == 80);
    if (source.isEmpty() || source[0] == '\'')
        return false;
    StringView scheme = self.scheme();
    StringView host = source;
    if (const auto separator = source.find("://"); separator != StringView::kNotFound) {
        scheme = source.substring(0, separator);
        host = source.substring(separator + 3);
    } else if (source[source.length() - 1] == ':') {
        return sourceSchemeMatches(source.substring(0, source.length() - 1), origin.scheme());
    }
    if (!sourceSchemeMatches(scheme, origin.scheme()))
        return false;
    if (const auto slash = host.find('/'); slash != StringView::kNotFound) {
        if (slash + 1 != host.length())
            return false;
        host = host.substring(0, slash);
    }
    StringView port;
    if (const auto colon = host.find(':'); colon != StringView::kNotFound) {
        port = host.substring(colon + 1);
        host = host.substring(0, colon);
    }
    if (host.isEmpty())
        return false;
    const StringView actualHost = origin.hostname();
    if (host.startsWith("*.")) {
        const StringView suffix = host.substring(1);
        if (actualHost.length() <= suffix.length()
            || !actualHost.substring(actualHost.length() - suffix.length()).equalsIgnoringAsciiCase(suffix))
            return false;
    } else if (host != "*" && !host.equalsIgnoringAsciiCase(actualHost)) {
        return false;
    }
    const bool secure = origin.scheme() == "https";
    const auto actualPort = static_cast<u32>(origin.effectivePort());
    if (port.isEmpty())
        return actualPort == (secure ? 443u : 80u);
    if (port == "*")
        return true;
    u32 number = 0;
    for (char digit : port) {
        if (!isAsciiDigit(digit) || number > 65535)
            return false;
        number = number * 10 + static_cast<u32>(digit - '0');
    }
    return number == actualPort || (number == 80 && actualPort == 443 && secure);
}

bool Content::canEmbed(const net::Url& url, const net::HeaderList& headers) const
{
    bool restricted = false;
    bool allowed = true;
    headers.forEachValue("content-security-policy", [&](StringView policy) {
        bool seen = false;
        forEachPolicyDirective(policy, [&](StringView name, StringView sources, bool first) {
            if (first)
                seen = false;
            if (seen || !name.equalsIgnoringAsciiCase("frame-ancestors"))
                return;
            seen = true;
            restricted = true;
            for (const Content* ancestor = this; ancestor && allowed; ancestor = ancestor->m_embedder) {
                bool matched = false;
                for (usize cursor = 0; cursor < sources.length() && !matched && !ancestor->scriptOpaqueOrigin();) {
                    while (cursor < sources.length() && isAsciiWhitespace(sources[cursor]))
                        ++cursor;
                    usize end = cursor;
                    while (end < sources.length() && !isAsciiWhitespace(sources[end]))
                        ++end;
                    matched = originMatchesSource(sources.substring(cursor, end - cursor), url, ancestor->scriptOriginUrl());
                    cursor = end;
                }
                allowed = matched;
            }
        });
    });
    if (restricted)
        return allowed;
    StringView option;
    bool present = false;
    bool conflicting = false;
    bool known = false;
    headers.forEachValue("x-frame-options", [&](StringView values) {
        for (usize offset = 0; offset <= values.length();) {
            usize end = offset;
            while (end < values.length() && values[end] != ',')
                ++end;
            const StringView value = values.substring(offset, end - offset).trimmedAsciiWhitespace();
            offset = end + 1;
            known |= value.equalsIgnoringAsciiCase("deny") || value.equalsIgnoringAsciiCase("sameorigin") || value.equalsIgnoringAsciiCase("allowall");
            conflicting |= present && !option.equalsIgnoringAsciiCase(value);
            option = value;
            present = true;
        }
    });
    if (conflicting)
        return !known;
    if (option.equalsIgnoringAsciiCase("deny"))
        return false;
    if (!option.equalsIgnoringAsciiCase("sameorigin"))
        return true;
    for (const Content* ancestor = this; ancestor; ancestor = ancestor->m_embedder) {
        if (ancestor->scriptOpaqueOrigin() || !net::isSameOrigin(ancestor->scriptOriginUrl(), url))
            return false;
    }
    return true;
}

Ref<HistoryRecord> HistoryRecord::create(u32 frameId, u32 documentId, const net::Url& url)
{
    auto record = Ref<HistoryRecord>::adopt(constructAt<HistoryRecord>(memory::allocate(Pool::Dom, sizeof(HistoryRecord))));
    record->frameId = frameId;
    record->documentId = documentId;
    record->url = url.clone();
    return record;
}

Ref<DocumentSource> DocumentSource::create()
{
    return Ref<DocumentSource>::adopt(constructAt<DocumentSource>(memory::allocate(Pool::Dom, sizeof(DocumentSource))));
}

void DocumentSource::destroy(DocumentSource* source)
{
    destroyAt(source);
    memory::deallocate(Pool::Dom, source, sizeof(DocumentSource));
}

void HistoryRecord::destroy(HistoryRecord* record)
{
    destroyAt(record);
    memory::deallocate(Pool::Dom, record, sizeof(HistoryRecord));
}

Content::Content(net::NetworkContext& network, text::FontContext& fonts, css::SharedSheetStore& sheetStore, ContentClient& client, script::ScriptRuntime* runtime, net::Url url, const Screen& screen, u32 documentId, bool compositeFixed)
    : m_network(network)
    , m_fonts(fonts)
    , m_client(client)
    , m_runtime(runtime)
    , m_url(move(url))
    , m_sharedSheetStore(sheetStore)
    , m_sheetStore(sheetStore.current())
    , m_atoms(m_sheetStore->atoms())
    , m_document(m_atoms)
    , m_resolver(*m_sheetStore)
    , m_layout(fonts)
    , m_svgImages(*m_sheetStore, fonts)
    , m_arena(Pool::Style, 4 * 1024)
    , m_screen(screen)
    , m_documentId(documentId)
    , m_traceNavigation(platform::trace::navigation())
    , m_compositeFixed(compositeFixed)
{
    m_history = HistoryRecord::create(0, m_documentId, m_url);
    m_layout.context().setReplacedContent(this);
    m_layout.context().setSelector(this);
    m_resolver.setIndependentAnimation([](const void* context, const dom::Element* element) {
        const auto& content = *static_cast<const Content*>(context);
        return content.m_paintCache.animatesIndependently(element) || content.animatesOutOfSight(element);
    }, this);
    watchNodeRelease(true);
}

void Content::watchNodeRelease(bool watching)
{
    using dom::DetachedTree;
    using dom::NodeReleaseOwner;
    dom::NodeReleaseHooks style, layout, page, paint;
    if (watching) {
        style = { &m_resolver,
            [](void* context, const DetachedTree& tree) { return static_cast<style::StyleResolver*>(context)->usesNodes(tree); },
            [](void* context, const DetachedTree& tree) { static_cast<style::StyleResolver*>(context)->forgetNodes(tree); } };
        layout = { &m_layout,
            [](void* context, const DetachedTree& tree) { return static_cast<layout::LayoutEngine*>(context)->usesNodes(tree); },
            [](void*, const DetachedTree&) { } };
        page = { this,
            [](void* context, const DetachedTree& tree) { return static_cast<Content*>(context)->usesNodes(tree); },
            [](void* context, const DetachedTree& tree) { static_cast<Content*>(context)->forgetNodes(tree); } };
        paint = { this,
            [](void*, const DetachedTree&) { return false; },
            [](void* context, const DetachedTree& tree) {
                auto* content = static_cast<Content*>(context);
                content->m_paintCache.forgetNodes(tree);
                content->m_paintRebuild.forgetNodes(tree);
            } };
    }
    m_document.setNodeReleaseHooks(NodeReleaseOwner::Style, style);
    m_document.setNodeReleaseHooks(NodeReleaseOwner::Layout, layout);
    m_document.setNodeReleaseHooks(NodeReleaseOwner::Page, page);
    m_document.setNodeReleaseHooks(NodeReleaseOwner::Paint, paint);
}

template<typename Predicate>
bool Content::linksPreload(Predicate predicate) const
{
    for (const Preload* preload : m_preloads) {
        for (dom::Element* link : preload->links) {
            if (predicate(link))
                return true;
        }
    }
    return false;
}

bool Content::usesNodes(const dom::DetachedTree& tree) const
{
    if (tree.contains(m_focusedControl) || tree.contains(m_parserBlocked)
        || tree.contains(m_pageSelection.start.node) || tree.contains(m_pageSelection.end.node)
        || tree.contains(m_textMatch.start.node) || tree.contains(m_textMatch.end.node)
        || tree.contains(m_touchPan.target) || tree.contains(m_touchPan.scroller.element)
        || tree.contains(m_touchMomentum.target) || tree.contains(m_touchMomentum.scroller.element)
        || tree.contains(m_delegatedScroller.element))
        return true;
    const auto referenced = [&](const auto& entries, auto nodeOf) {
        for (const auto& entry : entries) {
            if (tree.contains(nodeOf(entry)))
                return true;
        }
        return false;
    };
    for (dom::Node* node : tree.nodes()) {
        if (m_nodeSheets.contains(node))
            return true;
    }
    const auto itself = [](const dom::Element* element) { return element; };
    return referenced(m_scriptLoads, [](const ScriptLoad* load) { return load->element; })
        || referenced(m_prefetches, [](const LinkPrefetch* prefetch) { return prefetch->element; })
        || linksPreload([&](dom::Element* link) { return tree.contains(link); })
        || referenced(m_openElements, [](const OpenElement& open) { return open.element; })
        || referenced(m_adoptedSheets, [](const AdoptedSheet& sheet) { return sheet.scope; })
        || referenced(m_frames, [](const Frame* frame) { return frame->element(); })
        || referenced(m_retiredFrames, [](const Frame* frame) { return frame->element(); })
        || referenced(m_mediaPlayers, [](const MediaPlayer& player) { return player.element; })
        || referenced(m_elementEvents, [](const ElementEvent& event) { return event.element; })
        || referenced(m_scrollAnimations, [](const ScrollAnimation& animation) { return animation.element; })
        || referenced(m_pendingScrollEvents, itself) || referenced(m_pendingScrollEnds, itself);
}

void Content::forgetNodes(const dom::DetachedTree& tree)
{
    for (usize index = m_snapTargets.size(); index-- > 0;) {
        const SnapTarget& target = m_snapTargets[index];
        if (tree.contains(target.container) || tree.contains(target.x) || tree.contains(target.y))
            m_snapTargets.removeUnordered(index);
    }
    for (usize index = m_scrolledElements.size(); index-- > 0;) {
        if (tree.contains(m_scrolledElements[index]))
            m_scrolledElements.removeUnordered(index);
    }
    for (usize index = m_unpaintedElements.size(); index-- > 0;) {
        if (tree.containsData(m_unpaintedElements[index]))
            m_unpaintedElements.removeUnordered(index);
    }
    for (usize index = m_redecoratedElements.size(); index-- > 0;) {
        if (tree.containsData(m_redecoratedElements[index]))
            m_redecoratedElements.removeUnordered(index);
    }
    for (dom::Node* node : tree.nodes()) {
        if (!dom::isElement(node))
            continue;
        dom::Element* element = dom::asElement(node);
        if (node->local_name == LXB_TAG_SCRIPT)
            m_startedScripts.remove(element);
        if (element == m_baseElement) {
            m_baseElement = nullptr;
            m_baseStale = true;
        }
        m_discoveredParserElements.remove(element);
        m_imageElements.remove(element);
        m_imageDensities.remove(element);
        m_imageWidths.remove(element);
        m_elementImages.remove(element);
        m_awaitedImageOwners.remove(element);
        if (const Ref<image::Image>* canvas = m_canvasImages.find(element)) {
            m_canvasPixels -= static_cast<usize>((*canvas)->info().width) * (*canvas)->info().height;
            m_canvasImages.remove(element);
        }
        for (usize index = m_unpaintedCanvases.size(); index-- > 0;) {
            if (m_unpaintedCanvases[index] == element)
                m_unpaintedCanvases.removeUnordered(index);
        }
    }
}

Content::~Content()
{
    watchNodeRelease(false);
    if (m_frameTree && m_frameTree != this && m_frameTree->m_focusedFrame == this) {
        m_frameTree->m_focusedFrame = nullptr;
        m_frameTree->scheduleTextInput();
    }
    if (m_canvasGlyphs) {
        destroyAt(m_canvasGlyphs);
        memory::deallocate(Pool::Font, m_canvasGlyphs, sizeof(text::GlyphCache));
    }
    m_network.loop.cancel(m_invalidationTimer);
    m_network.loop.cancel(m_renderingTimer);
    m_network.loop.cancel(m_cssAnimationTimer);
    m_network.loop.cancel(m_scriptTimer);
    m_network.loop.cancel(m_javascriptTimer);
    m_network.loop.cancel(m_hashChangeTimer);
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
    cancelPrefetches();
    if (m_script) {
        destroyAt(m_script);
        memory::deallocate(Pool::Script, m_script, sizeof(script::ScriptDocument));
        m_script = nullptr;
    }
    m_network.loop.cancel(m_textInputTimer);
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
    for (const css::StyleSheet* sheet : m_retiredSheets)
        m_sheetStore->release(sheet);
    for (ConstructedSheet& sheet : m_constructedSheets)
        m_sheetStore->release(sheet.sheet);
    for (ImageLoad* load : m_imageLoads) {
        destroyAt(load);
        memory::deallocate(Pool::Image, load, sizeof(ImageLoad));
    }
    for (SvgFile* file : m_svgFiles) {
        destroyAt(file);
        memory::deallocate(Pool::Dom, file, sizeof(SvgFile));
    }
    if (m_initialWindowContent) {
        const auto pool = m_initialWindowContent->m_embedder ? Pool::Dom : Pool::Base;
        destroyAt(m_initialWindowContent);
        memory::deallocate(pool, m_initialWindowContent, sizeof(Content));
    }
}

void Content::destroySheet(Sheet* sheet)
{
    destroyAt(sheet);
    memory::deallocate(Pool::Style, sheet, sizeof(Sheet));
}

bool Content::isAttached(const Sheet& sheet) const
{
    const Sheet* root = &sheet;
    while (root->parent)
        root = root->parent;
    return !root->detached && (!root->node || isConnected(root->node));
}

bool Content::isSettled(const Sheet& sheet)
{
    if (!sheet.done || sheet.finishing)
        return false;
    for (const Sheet* imported : sheet.imports) {
        if (!isSettled(*imported))
            return false;
    }
    return true;
}

void Content::releaseSheet(Sheet* sheet)
{
    for (Sheet* imported : sheet->imports)
        releaseSheet(imported);
    if (sheet->sheet)
        m_retiredSheets.push(sheet->sheet);
    sheet->sheet = nullptr;
    if (Sheet* const* current = m_nodeSheets.find(sheet->node); current && *current == sheet)
        m_nodeSheets.remove(sheet->node);
    destroySheet(sheet);
}

void Content::releaseRemovedSheets()
{
    Vector<Sheet*, Pool::Style> removed;
    for (Sheet* sheet : m_allSheets) {
        sheet->removed = !sheet->parent && !isAttached(*sheet) && isSettled(*sheet);
        if (sheet->removed)
            removed.push(sheet);
    }
    if (removed.isEmpty())
        return;
    const auto keep = [&](Vector<Sheet*, Pool::Style>& sheets) {
        Vector<Sheet*, Pool::Style> kept;
        for (Sheet* sheet : sheets) {
            const Sheet* root = sheet;
            while (root->parent)
                root = root->parent;
            if (!root->removed)
                kept.push(sheet);
        }
        sheets = move(kept);
    };
    keep(m_sheets);
    keep(m_allSheets);
    for (Sheet* sheet : removed)
        releaseSheet(sheet);
}

bool contentKindForType(StringView essence, ContentKind& kind)
{
    if (essence.isEmpty() || essence == "text/html")
        kind = ContentKind::Html;
    else if (dom::isXmlMimeType(essence))
        kind = ContentKind::Xml;
    else if (essence == "image/png" || essence == "image/apng" || essence == "image/jpeg" || essence == "image/gif" || essence == "image/webp" || (image::kDecodesAvif && essence == "image/avif"))
        kind = ContentKind::Image;
    else if (essence.startsWith("text/") || essence == "application/json" || essence == "application/javascript" || essence == "application/ecmascript"
        || essence.endsWith("+json"))
        kind = ContentKind::Text;
    else
        return false;
    return true;
}

bool Content::begin(ContentKind kind, StringView charset, StringView mime, Content* initialWindow)
{
    if (!m_embedder)
        m_frameId = m_client.contentContextId();
    m_kind = kind;
    if (m_opaqueOrigin && !m_opaqueOriginId && m_runtime)
        m_opaqueOriginId = m_runtime->allocateOpaqueOrigin();
    if (m_runtime)
        m_history->origin = { scriptOriginUrl().clone(), m_opaqueOriginId, m_opaqueOrigin };
    m_animationFrameTime = m_navigationTiming.start / 1000.0;
    m_mime.clear();
    m_mime.append(mime.data(), mime.length());
    if (kind == ContentKind::Image)
        m_documentImage = image::Image::create();
    m_charset.clear();
    m_charset.append(charset.data(), charset.length());
    bool realm = m_runtime && m_runtime->raw() && (kind == ContentKind::Html || kind == ContentKind::Xml || m_embedder || m_client.contentOpener(m_frameId, false) != ~0u);
    bool scripting = realm && kind == ContentKind::Html && scriptAllowsAuthorCode();
    m_document.setScripting(scripting);
    m_document.setSrcdoc(kind == ContentKind::Text || (m_embedder && m_url.withoutFragment() == "about:srcdoc"));
    const auto encoding = StringView(m_charset.data(), m_charset.size());
    if (kind == ContentKind::Xml ? !m_document.beginXml(encoding) : !m_document.begin(encoding, "windows-1252"))
        return false;
    if (kind == ContentKind::Text && !m_document.beginPlainText())
        return false;
    if (realm && initialWindow && initialWindow->m_script) {
        auto& previous = *initialWindow;
        previous.m_unloaded = true;
        previous.m_network.loop.cancel(previous.m_invalidationTimer);
        previous.m_network.loop.cancel(previous.m_renderingTimer);
        previous.m_network.loop.cancel(previous.m_textInputTimer);
        previous.m_network.loop.cancel(previous.m_cssAnimationTimer);
        previous.m_network.loop.cancel(previous.m_scriptTimer);
        previous.m_network.loop.cancel(previous.m_javascriptTimer);
        previous.m_network.loop.cancel(previous.m_hashChangeTimer);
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
        previous.cancelPrefetches();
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
    if (m_kind == ContentKind::Html)
        m_document.observeMarkup(&scanMarkup, this);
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
    endSpeculation();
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

void Content::endInput()
{
    if (m_parsed || m_replacedNetworkMarkup || !m_document.finish())
        return;
    scheduleScriptTask();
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
        if (sheet->done)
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

bool Content::hasSubstantialContent()
{
    dom::Node* body = nullptr;
    if (auto* root = m_document.documentElement()) {
        for (dom::Node* child = dom::asNode(root)->first_child; child && !body; child = child->next) {
            if (dom::isElement(child) && isHtmlElement(dom::asElement(child), LXB_TAG_BODY))
                body = child;
        }
    }
    usize length = 0;
    for (dom::Node* node = body; node;) {
        bool skipped = false;
        if (dom::isElement(node)) {
            dom::Element* element = dom::asElement(node);
            const u32 tag = dom::tagId(element);
            if (isHtmlElement(element, LXB_TAG_IMG))
                return true;
            skipped = tag == LXB_TAG_SCRIPT || tag == LXB_TAG_STYLE || tag == LXB_TAG_NOSCRIPT || tag == LXB_TAG_TEMPLATE || dom::hasAttribute(element, "hidden");
        } else if (node->type == LXB_DOM_NODE_TYPE_TEXT) {
            const auto& value = lxb_dom_interface_text(node)->char_data.data;
            const StringView text(reinterpret_cast<const char*>(value.data), value.length);
            for (usize index = 0; index < text.length(); ++index)
                length += static_cast<u8>(text[index]) > ' ' && (static_cast<u8>(text[index]) & 0xc0) != 0x80;
            if (length >= kSubstantialTextLength)
                return true;
        }
        node = skipped ? dom::nextOutsideSubtree(body, node) : dom::nextInTree(body, node);
    }
    return false;
}

void Content::showParsedContent()
{
    if (m_parsed || !m_visible || m_embedder || m_pendingSheets || m_parserScriptDepth || (m_runtime && m_runtime->isRunning()))
        return;
    if (!m_shownWhileParsing && !hasSubstantialContent())
        return;
    if (!m_parserBlocked) {
        Vector<dom::Element*, Pool::Dom> open;
        m_document.collectOpenElements(open);
        discoverThrough(nullptr, open.isEmpty() ? nullptr : open.last());
    }
    if (m_shownWhileParsing) {
        if (m_needsLayout)
            invalidate(kParsedContentDelay);
        return;
    }
    if (m_pendingSheets)
        return;
    const u64 started = platform::monotonicMilliseconds();
    m_shownWhileParsing = m_client.contentShowable(*this);
    restAfterRendering(started);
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
            if (blocking && !writing)
                showParsedContent();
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
        treeChanged();
        auto elements = m_document.takeParserElements();
        const bool observed = m_script && m_script->deliverParserMoves();
        if (!elements.isEmpty()) {
            for (auto* element : elements)
                m_script->parserInserted(element);
            continue;
        }
        if (observed) {
            m_script->afterTask();
            if (m_parsed)
                return true;
        }
        if (auto* script = m_document.pausedScript()) {
            discoverThrough(script);
            m_parserBlocked = script;
            continue;
        }
        if (m_document.parserEnded()) {
            m_parsed = true;
            endSpeculation();
            discoverThrough(nullptr);
            releasePausedPreloads();
            m_discoveredParserElements.clear();
            m_navigationTiming.interactive = platform::monotonicMicroseconds();
            if (!m_stopped)
                m_script->dispatchWindowEvent("matterhorn:interactive");
            if (isReady())
                m_client.contentReady(*this);
            scheduleScriptTask();
        } else if (!writing) {
            showParsedContent();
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
    m_frameLoadMuted |= m_frameLoadInProgress;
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
            replaceUrl(inherited.clone());
            m_client.contentHistoryChanged(*this);
        }
    }
    if (m_focusedControl)
        scriptFocus(m_focusedControl, false, false);
    while (!m_scriptLoads.isEmpty())
        destroyScriptLoad(m_scriptLoads.last());
    cancelPrefetches();
    for (Sheet* sheet : m_allSheets) {
        sheet->detached = true;
        if (!sheet->done) {
            sheet->cancel();
            sheet->done = true;
        }
    }
    m_pendingSheets = 0;
    m_elementEvents.clear();
    m_imageTimings.clear();
    m_sheets.clear();
    m_nodeSheets.clear();
    m_preferredStyleSet.clear();
    m_discoveredParserElements.clear();
    m_parserBlocked = nullptr;
    m_base = {};
    m_baseElement = nullptr;
    m_baseStale = false;
    m_titleSeen = false;
    m_title.clear();
    m_navigationTiming.interactive = 0;
    m_parsed = false;
    m_openElements.clear();
    m_contentLoaded = false;
    m_windowLoaded = false;
    m_scriptCreatedParser = true;
    m_shownWhileParsing = false;
    m_stopped = false;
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

void Content::discoverThrough(dom::Element* script, const dom::Element* unfinished)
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
            if (element != unfinished && dom::tagId(element) != LXB_TAG_SCRIPT && m_discoveredParserElements.add(element, true).isNew)
                discoverElement(element, false);
            if (auto* shadow = dom::shadowRoot(element))
                pending.push(shadow);
        }
        for (auto* child = node->last_child; child; child = child->prev)
            pending.push(child);
    }
}

void Content::refreshBase()
{
    m_baseStale = false;
    m_baseElement = nullptr;
    dom::Node* root = dom::asNode(m_document.documentElement());
    for (dom::Node* node = root; node && !m_baseElement; node = dom::nextInTree(root, node)) {
        if (dom::isElement(node) && isHtmlElement(dom::asElement(node), LXB_TAG_BASE) && dom::hasAttribute(dom::asElement(node), "href"))
            m_baseElement = dom::asElement(node);
    }
    net::Url parsed;
    if (m_baseElement && (!net::Url::parse(dom::attribute(m_baseElement, "href"), m_frameBase.isValid() ? &m_frameBase : &m_url, parsed)
        || parsed.scheme() == StringView("data") || parsed.scheme() == StringView("javascript")))
        parsed = {};
    if (parsed.href() == m_base.href())
        return;
    m_base = move(parsed);
    m_styleInputsDirty = true;
}

void Content::discoverElement(dom::Element* element, bool dynamic)
{
    if (dom::tagId(element) == LXB_TAG_STYLE && (dom::isHtml(element) || element->node.ns == LXB_NS_SVG)) {
        addInlineSheet(element);
        return;
    }
    if (dom::tagId(element) == LXB_TAG_SCRIPT && (dom::isHtml(element) || element->node.ns == LXB_NS_SVG)) {
        if (dynamic)
            m_insertedElements.push(dom::asNode(element));
        else
            prepareScript(element, true);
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
        if (dynamic)
            m_insertedElements.push(dom::asNode(element));
        else
            addFrame(element);
        break;
    case LXB_TAG_LINK:
        preloadLink(element);
        addLinkedSheet(element);
        preloadModule(element);
        followLinkHints(element);
        break;
    case LXB_TAG_IMG:
        m_imageWidths.remove(element);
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
    case LXB_TAG_BASE:
        refreshBase();
        break;
    case LXB_TAG_META:
        if (!dom::shadowHost(dom::treeRoot(dom::asNode(element)))) {
            const auto name = dom::attribute(element, "name").trimmedAsciiWhitespace();
            if (name.equalsIgnoringAsciiCase("viewport")) {
                m_viewport = ViewportDescription {};
                if (!m_desktopLayout)
                    parseViewportContent(dom::attribute(element, "content"), m_viewport);
                m_styleInputsDirty = true;
            } else if (name.equalsIgnoringAsciiCase("referrer")) {
                setReferrerPolicy(dom::attribute(element, "content"));
            } else if (dom::attribute(element, "http-equiv").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("content-security-policy")) {
                setInsecureRequestPolicy(dom::attribute(element, "content"));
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
    Sheet* const* sheet = m_nodeSheets.find(node);
    return sheet && !(*sheet)->detached ? *sheet : nullptr;
}

Content::Sheet* Content::createSheet(Sheet* parent, const css::MediaQueryList* media, Atom layer, dom::Node* owner)
{
    const bool loaded = !owner || !dom::isElement(owner) || dom::tagId(dom::asElement(owner)) != LXB_TAG_STYLE;
    if (loaded && m_allSheets.size() >= kMaximumLoadedSheets) {
        u32 attached = 0;
        for (const Sheet* sheet : m_allSheets)
            attached += sheet->loaded && isAttached(*sheet);
        if (attached >= kMaximumLoadedSheets)
            return nullptr;
    }
    Sheet* sheet = constructAt<Sheet>(memory::allocate(Pool::Style, sizeof(Sheet)), *this, parent, media, layer, owner);
    sheet->loaded = loaded;
    m_allSheets.push(sheet);
    if (owner)
        m_nodeSheets.set(owner, sheet);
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
    if (sheet.sheet)
        m_retiredSheets.push(sheet.sheet);
    for (Sheet* imported : sheet.imports) {
        imported->detached = true;
        imported->parent = nullptr;
    }
    sheet.imports.clear();
    sheet.sheet = m_sheetStore->acquire({ text, sheet.finalUrl.href(), css::CascadeOrigin::Author, m_document.quirks() });
    m_styleInputsDirty = true;
    startImports(sheet);
}

void Content::detachSheet(Sheet& sheet)
{
    sheet.detached = true;
    m_styleInputsDirty = true;
    if (!sheet.done) {
        sheet.cancel();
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
        if (!parseAddress(href, url))
            continue;
        auto* sheet = createSheet(nullptr, parseMedia(attribute("media")), Atom(), node);
        if (!sheet)
            continue;
        sheet->instructionData.append(data.data(), data.length());
        const auto encoding = attribute("charset");
        if (!encoding.isEmpty())
            sheet->useCharset(encoding);
        sheet->disabled = alternate == "yes";
        sheet->title.append(title.data(), title.length());
        if (!sheet->disabled && m_preferredStyleSet.isEmpty())
            m_preferredStyleSet.append(title.data(), title.length());
        sheet->requestedUrl = url.clone();
        net::LoadOptions options;
        options.group = scriptLoadGroup();
        options.traceNavigation = m_traceNavigation;
        options.destination = net::RequestDestination::Style;
        options.mode = net::RequestMode::NoCors;
        options.siteForCookies = &scriptTopOrigin();
        options.crossSiteCookies = scriptCrossSiteCookies();
        options.upgradeInsecure = m_upgradesInsecure;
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
    parseSheet(*sheet, StringView(text.data(), text.size()));
}

void Content::scriptAdoptedSheetsChanged()
{
    m_adoptedSheetsStale = true;
    scriptSheetsChanged();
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
            sheet.sheet = m_sheetStore->acquire({ sources[index], {}, css::CascadeOrigin::Author, m_document.quirks() });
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
        m_adoptedSheets.push({ ids[index], scopes[index], false });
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
        parseSheet(*sheet, text);
        scriptSheetsChanged();
    } else {
        const StringView source = m_sheetStore->text(sheet->sheet);
        output.append(source.data(), source.length());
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
    if (parseAddress(href, url))
        m_script->moduleControl(element, "preload", {}, url.href(), {}, dom::attribute(element, "crossorigin").equalsIgnoringAsciiCase("use-credentials"));
}

void Content::followLinkHints(dom::Element* element)
{
    const StringView rel = dom::attribute(element, "rel");
    const bool connects = hasToken(rel, "preconnect");
    const bool prefetches = hasToken(rel, "prefetch");
    if (!connects && !prefetches && !hasToken(rel, "dns-prefetch"))
        return;
    const StringView href = dom::attribute(element, "href").trimmedAsciiWhitespace();
    net::Url url;
    if (href.isEmpty() || !parseAddress(href, url) || (url.scheme() != "https" && url.scheme() != "http"))
        return;
    if (!prefetches) {
        net::prepareConnection(m_network, url, scriptOriginUrl(), scriptTopOrigin(), m_upgradesInsecure, connects ? net::ConnectionHint::Connect : net::ConnectionHint::Resolve);
        return;
    }
    if (m_prefetches.size() >= kMaximumPrefetches)
        return;
    for (const LinkPrefetch* prefetch : m_prefetches) {
        if (prefetch->element == element && prefetch->url.href() == url.href())
            return;
    }
    m_prefetches.push(constructAt<LinkPrefetch>(memory::allocate(Pool::Network, sizeof(LinkPrefetch)), *this, element, url));
    startPrefetch();
}

void Content::startPrefetch()
{
    if (!m_windowLoaded || m_prefetches.isEmpty() || m_prefetches[0]->started)
        return;
    LinkPrefetch& prefetch = *m_prefetches[0];
    prefetch.started = true;
    net::LoadOptions options;
    options.group = scriptLoadGroup();
    options.traceNavigation = m_traceNavigation;
    options.prefetch = true;
    options.referrerPolicy = m_documentReferrerPolicy;
    applyFetchAttributes(prefetch.element, options);
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    options.siteForCookies = &scriptTopOrigin();
    options.crossSiteCookies = scriptCrossSiteCookies();
    options.upgradeInsecure = m_upgradesInsecure;
    options.initiator = &scriptOriginUrl();
    options.referrer = &m_url;
    if (!prefetch.loader.start(prefetch.url, options))
        prefetch.finish(false);
}

void Content::prefetchFinished(void* context)
{
    auto& content = *static_cast<Content*>(context);
    content.m_prefetchTimer = net::TimerId();
    if (content.m_prefetches.isEmpty() || !content.m_prefetches[0]->finished)
        return;
    LinkPrefetch* prefetch = content.m_prefetches[0];
    dom::Node* node = dom::asNode(prefetch->element);
    const bool succeeded = prefetch->succeeded;
    content.m_prefetches.remove(0);
    destroyAt(prefetch);
    memory::deallocate(Pool::Network, prefetch, sizeof(LinkPrefetch));
    if (content.m_script && content.isConnected(node))
        content.m_script->dispatchEvent(node, succeeded ? "load" : "error", false, false);
    content.startPrefetch();
}

void Content::cancelPrefetches()
{
    m_network.loop.cancel(m_prefetchTimer);
    m_prefetchTimer = net::TimerId();
    for (LinkPrefetch* prefetch : m_prefetches) {
        destroyAt(prefetch);
        memory::deallocate(Pool::Network, prefetch, sizeof(LinkPrefetch));
    }
    m_prefetches.clear();
    endSpeculation();
    while (!m_preloads.isEmpty())
        releasePreload(m_preloads.last());
}

void Content::scanMarkup(void* context, StringView markup)
{
    Content& content = *static_cast<Content*>(context);
    if (!content.m_speculation)
        content.m_speculation = constructAt<Speculation>(memory::allocate(Pool::Network, sizeof(Speculation)), content);
    content.m_speculation->scanner.scan(markup);
    content.releaseHeldRequests();
}

void Content::releaseHeldRequests()
{
    if (!m_speculation || m_pendingSheets)
        return;
    for (const Preload* preload : m_preloads) {
        if (preload->destination == net::RequestDestination::Style && !preload->fromLink && !preload->finished)
            return;
    }
    m_speculation->releaseHeld();
}

void Content::endSpeculation()
{
    if (!m_speculation)
        return;
    destroyAt(m_speculation);
    memory::deallocate(Pool::Network, m_speculation, sizeof(Speculation));
    m_speculation = nullptr;
}

void Content::completeOptions(net::LoadOptions& options, bool upgradesInsecure)
{
    options.group = scriptLoadGroup();
    options.traceNavigation = m_traceNavigation;
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    options.siteForCookies = &scriptTopOrigin();
    options.crossSiteCookies = scriptCrossSiteCookies();
    options.upgradeInsecure = upgradesInsecure;
    options.initiator = &scriptOriginUrl();
    options.referrer = &m_url;
}

Content::Preload* Content::findPreload(const net::Url& url, const net::LoadOptions& options) const
{
    for (Preload* preload : m_preloads) {
        if (preload->destination == options.destination && preload->mode == options.mode && preload->credentials == options.credentials
            && preload->url.href() == url.href())
            return preload;
    }
    return nullptr;
}

bool Content::startLoad(PreloadTarget& target, const net::Url& url, const net::LoadOptions& options, StringView integrity)
{
    if (m_speculation)
        m_speculation->forget(url);
    Preload* preload = findPreload(url, options);
    if (preload && preload->answers(integrity)) {
        preload->attach(target);
        return true;
    }
    return target.loader.start(url, options);
}

Content::Preload* Content::preload(const net::Url& url, const net::LoadOptions& options, StringView integrity, bool link)
{
    if (Preload* existing = findPreload(url, options))
        return existing;
    if (m_preloads.size() >= kMaximumPreloads)
        return nullptr;
    Preload* preload = constructAt<Preload>(memory::allocate(Pool::Network, sizeof(Preload)), *this, url, options, integrity, link);
    m_preloads.push(preload);
    if (options.destination != net::RequestDestination::Image && !preload->loader.start(preload->url, options))
        preload->finish(net::NetError::InvalidUrl);
    return preload;
}

void Content::preloadLink(dom::Element* element)
{
    const auto described = describePreload(element, mediaEnvironment(), imageDensityTarget());
    net::Url url;
    if (described.address.isEmpty() || !parseAddress(described.address, url))
        return;
    net::LoadOptions options;
    options.destination = described.destination;
    options.referrerPolicy = m_documentReferrerPolicy;
    applyFetchAttributes(element, options);
    completeOptions(options, m_upgradesInsecure);
    Preload* preload = this->preload(url, options, dom::attribute(element, "integrity"), true);
    if (!preload)
        return;
    for (dom::Element* link : preload->links) {
        if (link == element)
            return;
    }
    preload->fromLink = true;
    if (preload->paused)
        preload->discard();
    if (options.destination == net::RequestDestination::Image && !preload->picture) {
        preload->picture = loadImage(url, options, m_upgradesInsecure);
        if (!preload->picture)
            return;
    }
    preload->links.push(element);
    if (preload->finished || (preload->picture && preload->picture->isComplete()))
        preload->settleSoon();
}

void Content::settlePreload(Preload* preload)
{
    preload->settling = true;
    if (preload->picture) {
        preload->finished = preload->picture->isComplete();
        preload->succeeded = preload->picture->isDecodable();
    }
    if (preload->target && !preload->delivered) {
        preload->delivered = true;
        if (preload->timed)
            preload->target->onResourceTiming(preload->timingUrl, preload->timing);
        preload->target->onResourceFinished(preload->error);
        if (preload->target) {
            preload->target->preload = nullptr;
            preload->target = nullptr;
        }
    }
    const bool succeeded = preload->succeeded && preload->error == net::NetError::None;
    while (!preload->released && preload->announced < preload->links.size()) {
        dom::Node* node = dom::asNode(preload->links[preload->announced++]);
        if (m_script && isConnected(node))
            m_script->dispatchEvent(node, succeeded ? "load" : "error", false, false);
    }
    preload->settling = false;
    releaseHeldRequests();
    if (preload->released || (m_windowLoaded && !preload->fromLink))
        releasePreload(preload);
}

void Content::releasePreload(Preload* preload)
{
    for (usize index = 0; index < m_preloads.size(); ++index) {
        if (m_preloads[index] == preload) {
            m_preloads.remove(index);
            break;
        }
    }
    if (preload->settling) {
        preload->released = true;
        return;
    }
    destroyAt(preload);
    memory::deallocate(Pool::Network, preload, sizeof(Preload));
}

void Content::releasePausedPreloads()
{
    for (usize index = m_preloads.size(); index-- > 0;) {
        if (m_preloads[index]->paused)
            releasePreload(m_preloads[index]);
    }
}

void Content::releaseUnusedPreloads()
{
    for (usize index = m_preloads.size(); index-- > 0;) {
        Preload* preload = m_preloads[index];
        if ((preload->finished || preload->picture) && !preload->target && (preload->delivered || !preload->fromLink || preload->picture)
            && preload->announced == preload->links.size() && (!preload->picture || preload->picture->isComplete()))
            releasePreload(preload);
    }
}

void Content::addLinkedSheet(dom::Element* element)
{
    StringView rel = dom::attribute(element, "rel");
    bool stylesheet = hasToken(rel, "stylesheet") && !hasToken(rel, "alternate");
    Sheet* existing = sheetFor(element);
    if (!stylesheet) {
        if (existing) {
            existing->detached = true;
            if (hasLayout()) {
                layoutChanged();
                invalidate(kScriptInvalidationDelay);
            }
        }
        return;
    }
    if (dom::hasAttribute(element, "disabled"))
        return;
    StringView type = dom::attribute(element, "type").trimmedAsciiWhitespace();
    if (!type.isEmpty() && !type.equalsIgnoringAsciiCase("text/css"))
        return;
    StringView href = dom::attribute(element, "href").trimmedAsciiWhitespace();
    net::Url url;
    if (href.isEmpty() || !parseAddress(href, url))
        return;
    if (existing && existing->requestedUrl.href() == url.href())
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
    const auto integrity = dom::attribute(element, "integrity");
    sheet->integrity.append(integrity.data(), integrity.length());
    sheet->requestedUrl = url.clone();
    net::LoadOptions options;
    options.destination = net::RequestDestination::Style;
    options.referrerPolicy = m_documentReferrerPolicy;
    applyFetchAttributes(element, options);
    completeOptions(options, m_upgradesInsecure);
    ++m_pendingSheets;
    if (!startLoad(*sheet, url, options, integrity)) {
        sheet->done = true;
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
    options.group = scriptLoadGroup();
    options.traceNavigation = m_traceNavigation;
        options.destination = net::RequestDestination::Style;
        if (scriptOpaqueOrigin())
            options.credentials = net::CredentialsMode::Omit;
        options.siteForCookies = &scriptTopOrigin();
        options.crossSiteCookies = scriptCrossSiteCookies();
        options.upgradeInsecure = m_upgradesInsecure;
        options.initiator = &scriptOriginUrl();
        options.referrer = &sheet.finalUrl;
        options.referrerPolicy = m_documentReferrerPolicy;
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
    sheet.finishing = true;
    if (!sheet.detached && sheet.accepted) {
        const auto declared = sheet.charsetFromResponse ? StringView() : dom::Document::declaredSheetEncoding(sheet.body.data(), sheet.body.size());
        if (!declared.isEmpty())
            sheet.useCharset(declared);
        Vector<u8, Pool::Dom> decoded;
        if (dom::Document::decodeText(sheet.body.data(), sheet.body.size(), StringView(sheet.charset.data(), sheet.charset.size()), decoded)) {
            sheet.body = Vector<u8, Pool::Network>();
            parseSheet(sheet, StringView(reinterpret_cast<const char*>(decoded.data()), decoded.size()));
        } else sheet.accepted = false;
    }
    --m_pendingSheets;
    releaseHeldRequests();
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
    sheet.finishing = false;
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
    constexpr u32 kNone = 0xffffffff;
    HashMap<dom::Node*, u32, DefaultHash<dom::Node*>, Pool::Style> lastOfTree;
    Vector<u32, Pool::Style> previousOfTree;
    for (u32 index = 0; index < m_sheets.size(); ++index) {
        Sheet* const sheet = m_sheets[index];
        previousOfTree.push(kNone);
        if (!sheet->node || sheet->detached || !isConnected(sheet->node))
            continue;
        const auto last = lastOfTree.add(dom::treeRoot(sheet->node), index);
        if (last.isNew)
            continue;
        previousOfTree[index] = *last.value;
        *last.value = index;
        u32 position = index;
        while (previousOfTree[position] != kNone && precedesInTree(sheet->node, m_sheets[previousOfTree[position]]->node)) {
            m_sheets[position] = m_sheets[previousOfTree[position]];
            position = previousOfTree[position];
        }
        m_sheets[position] = sheet;
    }
}

void Content::collectEntries(const Vector<Sheet*, Pool::Style>& sheets, Vector<style::SheetEntry, Pool::Style>& entries, const css::MediaEnvironment& environment,
    const Vector<WebFont, Pool::Font>& previousFonts, dom::Node* treeScope)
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
        collectEntries(sheet->imports, entries, environment, previousFonts, scope);
        if (sheet->sheet) {
            entries.push({ sheet->sheet, nullptr, style::CascadeOrigin::Author, sheet->layer, scope });
            collectWebFonts(*sheet->sheet, sheet->finalUrl.isValid() ? sheet->finalUrl : baseUrl(), environment, previousFonts);
        }
    }
}

void Content::collectWebFonts(const css::StyleSheet& sheet, const net::Url& base, const css::MediaEnvironment& environment, const Vector<WebFont, Pool::Font>& previous)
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
        font.base = &base;
        const usize position = m_webFonts.size() - 1;
        if (position < previous.size() && previous[position].rule == &rule) {
            font.requested = previous[position].requested;
        } else {
            for (const WebFont& candidate : previous) {
                if (candidate.rule == &rule) {
                    font.requested = candidate.requested;
                    break;
                }
            }
        }
        if (font.requested)
            resolveWebFont(font);
    }
}

void Content::resolveWebFont(WebFont& font)
{
    font.pending = false;
    for (u32 index = 0; index < font.rule->sourceCount && !font.face && !font.pending; ++index) {
        const css::FontSource& source = font.rule->sources[index];
        if (source.kind == css::FontSourceKind::Local) {
            auto& database = m_fonts.database();
            if (const auto* local = database.findLocal(source.location))
                font.face = database.loadFace(static_cast<u32>(local - &database.faceEntry(0)));
            continue;
        }
        net::Url url;
        if (!net::Url::parse(source.location, font.base, url))
            continue;
        const FontLoad* load = fontLoad(move(url));
        font.pending = load->pending;
        font.face = load->face;
    }
}

void Content::requestWebFont(WebFont& font)
{
    if (font.script) {
        if (font.script->status != ScriptFontStatus::Unloaded)
            return;
        advanceScriptFont(*font.script);
        font.face = font.script->face;
        font.pending = font.script->status == ScriptFontStatus::Loading;
    } else if (!font.requested) {
        font.requested = true;
        resolveWebFont(font);
    }
}

Content::FontLoad* Content::fontLoad(net::Url url)
{
    for (FontLoad* candidate : m_fontLoads) {
        if (candidate->url.href() == url.href())
            return candidate;
    }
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
        if (parseAddress(source.location, url))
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
        if (font->member) {
            layoutChanged();
            invalidate(kScriptInvalidationDelay);
        }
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
            invalidate(kScriptInvalidationDelay);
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

static bool coversCode(const css::FontFaceRule& rule, u32 code)
{
    for (u32 index = 0; index < rule.rangeCount; ++index) {
        if (rule.ranges[index].first <= code && code <= rule.ranges[index].last)
            return true;
    }
    return !rule.rangeCount;
}

static float faceDistance(const css::FontFaceRule& rule, const text::FontRequest& request)
{
    const float stretch = request.stretch < rule.stretchMinimum ? rule.stretchMinimum - request.stretch : fmaxf(0, request.stretch - rule.stretchMaximum);
    const float weight = request.weight < rule.weightMinimum ? rule.weightMinimum - request.weight : fmaxf(0, request.weight - rule.weightMaximum);
    return 4096 * stretch + 1024 * (rule.style != static_cast<u8>(request.slope)) + weight;
}

Ref<text::FontFace> Content::selectFace(StringView family, const text::FontRequest& request, u32 code)
{
    WebFont* wanted = nullptr;
    float wantedDistance = 0;
    for (WebFont& font : m_webFonts) {
        if (!font.rule->family.equalsIgnoringAsciiCase(family) || !coversCode(*font.rule, code))
            continue;
        const float distance = faceDistance(*font.rule, request);
        if (!wanted || distance <= wantedDistance) {
            wanted = &font;
            wantedDistance = distance;
        }
    }
    if (!wanted)
        return {};
    requestWebFont(*wanted);
    if (wanted->face && wanted->face->glyphFor(code))
        return wanted->face;
    const WebFont* best = nullptr;
    float bestDistance = 0;
    for (const WebFont& font : m_webFonts) {
        if (!font.face || !font.rule->family.equalsIgnoringAsciiCase(family) || !coversCode(*font.rule, code) || !font.face->glyphFor(code))
            continue;
        const float distance = faceDistance(*font.rule, request);
        if (!best || distance <= bestDistance) {
            best = &font;
            bestDistance = distance;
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
    const auto matches = [&](const css::FontFaceRule& rule) {
        bool familyMatches = false;
        for (u32 index = 0; index < description.familyCount && !familyMatches; ++index)
            familyMatches = !description.families[index].generic && rule.family.equalsIgnoringAsciiCase(description.familyName(index));
        if (!familyMatches)
            return false;
        for (usize index = 0; index < units.size(); ++index) {
            u32 code = units[index];
            if (code >= 0xd800 && code <= 0xdbff && index + 1 < units.size() && units[index + 1] >= 0xdc00 && units[index + 1] <= 0xdfff)
                code = 0x10000 + ((code - 0xd800) << 10) + units[++index] - 0xdc00;
            if (coversCode(rule, code))
                return true;
        }
        return false;
    };
    for (WebFont& candidate : m_webFonts) {
        if (!matches(*candidate.rule))
            continue;
        const float distance = faceDistance(*candidate.rule, description.request);
        bool closest = true;
        for (const WebFont& other : m_webFonts) {
            if (other.rule->family.equalsIgnoringAsciiCase(candidate.rule->family) && faceDistance(*other.rule, description.request) < distance && matches(*other.rule)) {
                closest = false;
                break;
            }
        }
        if (!closest)
            continue;
        if (load)
            requestWebFont(candidate);
        if (candidate.pending || (!candidate.script && !candidate.requested))
            pending = true;
        else if (!candidate.face)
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

float Content::shownViewportHeight() const
{
    return m_screen.width > 0 ? (m_screen.height + m_screen.revealedHeight) * layoutViewportWidth() / m_screen.width : 0;
}

css::MediaEnvironment Content::mediaEnvironment() const
{
    return mediaEnvironment(m_viewport);
}

css::MediaEnvironment Content::mediaEnvironment(const ViewportDescription& viewport) const
{
    const float layoutWidth = m_embedder ? m_screen.width : viewportLayoutWidth(viewport, m_screen);
    css::MediaEnvironment environment;
    environment.viewportWidth = layoutWidth;
    const float scale = m_screen.width > 0 ? layoutWidth / m_screen.width : 0;
    environment.viewportHeight = m_screen.height * scale;
    environment.largeViewportHeight = (m_screen.height + m_screen.coveredHeight) * scale;
    environment.dynamicViewportHeight = m_resolver.usesDynamicHeight() ? shownViewportHeight() : environment.viewportHeight;
    environment.deviceWidth = m_screen.width;
    environment.deviceHeight = m_screen.height;
    environment.devicePixelRatio = m_screen.pixelRatio;
    environment.colorScheme = m_screen.darkColorScheme ? css::ColorScheme::Dark : css::ColorScheme::Light;
    environment.fullscreen = m_screen.fullscreen;
    environment.scripting = m_script && scriptAllowsAuthorCode();
    return environment;
}

void Content::layout(const Screen& screen)
{
    dom::setInterfaceLanguage(screen.preferences.language);
    if (!m_runtime || !m_runtime->isRunning())
        updateAnimationFrameTime();
    bool resized = m_screen.width != screen.width || m_screen.height != screen.height;
    const bool revealed = m_screen.revealedHeight != screen.revealedHeight;
    bool schemeChanged = m_screen.darkColorScheme != screen.darkColorScheme;
    if (m_screen.orientation != screen.orientation && m_script) {
        m_screenTurned = true;
        scheduleScriptTask();
    }
    if (m_screen.fullscreen != screen.fullscreen && !m_embedder) {
        m_fullscreen.wanted = screen.fullscreen;
        m_fullscreen.entered |= screen.fullscreen;
        m_fullscreen.left |= !screen.fullscreen;
        scheduleScriptTask();
    }
    m_refreshImages = m_refreshImages || resized || schemeChanged || m_screen.pixelRatio != screen.pixelRatio;
    Screen settled = m_screen;
    settled.revealedHeight = screen.revealedHeight;
    const bool restyled = !revealed || settled != screen || m_resolver.usesDynamicHeight();
    m_screen = screen;
    if (awaitsRelease()) {
        m_needsLayout = true;
        return;
    }
    if (restyled)
        layoutChanged();
    else if (m_layout.hasFixedContent())
        m_needsLayout = true;
    if (m_needsLayout) {
        relayout();
        if (awaitsRelease())
            return;
        paint();
    } else {
        resumeLazyImages();
    }
    if ((resized || revealed) && m_script) {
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

void Content::adoptFrameViewport()
{
    if (!m_embedder)
        return;
    m_embedder->ensureLayout();
    const Frame* frame = m_embedder->findFrame(m_frameId);
    if (!frame)
        return;
    const Screen screen = frame->screenFor(m_screen.width, m_screen.height);
    if (screen == m_screen)
        return;
    m_screenTurned = m_screenTurned || screen.orientation != m_screen.orientation;
    m_screen = screen;
    m_refreshImages = true;
    if (!hasLayout())
        return;
    layoutChanged();
    if (m_script) {
        m_frameResized = true;
        scheduleScriptTask();
    }
}

bool Content::awaitsRelease() const
{
    return m_runtime && (m_runtime->isExhausted() || platform::awaitsRelease());
}

void Content::ensureLayout()
{
    if (awaitsRelease())
        return;
    adoptFrameViewport();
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
    if (m_adoptedSheetsStale && m_script) {
        m_adoptedSheetsStale = false;
        m_script->deliverAdoptedSheets();
    }
    m_styleInputsDirty = false;
    m_sheetPlacementStale = false;
    Vector<style::SheetEntry, Pool::Style> entries;
    auto previousFonts = move(m_webFonts);
    orderSheets();
    for (Sheet* sheet : m_sheets)
        sheet->connected = sheet->node && isConnected(sheet->node);
    collectEntries(m_sheets, entries, environment, previousFonts);
    for (AdoptedSheet& adoption : m_adoptedSheets) {
        adoption.connected = !adoption.scope || isConnected(adoption.scope);
        if (!adoption.connected)
            continue;
        for (const ConstructedSheet& sheet : m_constructedSheets) {
            if (sheet.id == adoption.id && sheet.sheet) {
                entries.push({ sheet.sheet, nullptr, style::CascadeOrigin::Author, Atom(), adoption.scope });
                collectWebFonts(*sheet.sheet, baseUrl(), environment, previousFonts);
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
    releaseRemovedSheets();
}

bool Content::bearsSheet(dom::Node* node) const
{
    if (!node || !dom::isElement(node))
        return false;
    const lxb_tag_id_t tag = dom::tagId(dom::asElement(node));
    if (tag == LXB_TAG_STYLE || tag == LXB_TAG_LINK)
        return true;
    const dom::Node* shadow = dom::shadowRoot(dom::asElement(node));
    for (usize index = 0; shadow && index < m_adoptedSheets.size(); ++index) {
        if (m_adoptedSheets[index].scope == shadow)
            return true;
    }
    return false;
}

bool Content::sheetPlacementChanged() const
{
    for (const Sheet* sheet : m_sheets) {
        if (sheet->node && !sheet->detached && sheet->connected != isConnected(sheet->node))
            return true;
    }
    for (const AdoptedSheet& adoption : m_adoptedSheets) {
        if (adoption.scope && adoption.connected != isConnected(adoption.scope))
            return true;
    }
    return false;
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

static bool hasContent(dom::Element* element)
{
    for (const dom::Node* child = dom::asNode(element)->first_child; child; child = child->next) {
        if (child->type == LXB_DOM_NODE_TYPE_ELEMENT || child->type == LXB_DOM_NODE_TYPE_TEXT || child->type == LXB_DOM_NODE_TYPE_CDATA_SECTION)
            return true;
    }
    return false;
}

void Content::rememberOpenElements()
{
    m_openElements.clear();
    if (m_parsed || !m_streamingScripts)
        return;
    Vector<dom::Element*, Pool::Dom> elements;
    m_document.collectOpenElements(elements);
    for (dom::Element* element : elements) {
        dom::Element* parent = dom::tagId(element) == LXB_TAG_TABLE ? dom::parentElement(element) : nullptr;
        bool known = !parent;
        for (usize index = 0; index < m_openElements.size() && !known; ++index)
            known = m_openElements[index].element == parent;
        if (!known)
            m_openElements.push({ parent, false });
        m_openElements.push({ element, !hasContent(element) });
    }
}

bool Content::noteParsedChildren(dom::Element* parent)
{
    const auto* data = dom::data(parent);
    const auto* computed = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    if (!computed || computed->display() == css::Keyword::None) {
        if (!m_resolver.rules().relationalDependents().isEmpty())
            m_resolver.invalidateChildren(dom::asNode(parent));
        return true;
    }
    dom::Node* first = nullptr;
    dom::Node* last = nullptr;
    for (dom::Node* child = dom::asNode(parent)->first_child; child; child = child->next) {
        if (dom::isElement(child)) {
            const auto* known = dom::data(dom::asElement(child));
            if (!known || !known->style) {
                for (dom::Node* node = child; node; node = dom::nextInTree(child, node)) {
                    if (formStateElement(node) && (!ownsOnlyItsFormState(node) || m_resolver.rules().hasFormStateSelectors()))
                        return false;
                }
                m_document.noteLayoutInsertion(child);
                first = first ? first : child;
                last = child;
                continue;
            }
            if (first)
                m_resolver.invalidateInsertions(first, last);
            first = nullptr;
        }
    }
    if (first)
        m_resolver.invalidateInsertions(first, last);
    return true;
}

void Content::noteParsedContent()
{
    if (m_parsed && m_openElements.isEmpty())
        return;
    bool precise = !m_document.takeParserRearranged() && !m_document.parsesShadowTree() && !m_openElements.isEmpty();
    for (usize index = 0; index < m_openElements.size() && precise; ++index) {
        const OpenElement& open = m_openElements[index];
        dom::Node* node = dom::asNode(open.element);
        if (!isConnected(node))
            continue;
        m_document.noteLayoutChange(node);
        if (open.empty && hasContent(open.element))
            m_resolver.invalidateFilledElement(open.element);
        const u32 tag = dom::tagId(open.element);
        precise = (tag == LXB_TAG_FORM || tag == LXB_TAG_FIELDSET || !formStateContainer(node)) && noteParsedChildren(open.element);
    }
    if (precise)
        return;
    m_document.invalidateLayoutTree();
    m_resolver.invalidateAll("parser");
}

void Content::ensureStyle()
{
    refreshDeferredFormState();
    if (m_sheetPlacementStale) {
        m_sheetPlacementStale = false;
        m_styleInputsDirty |= sheetPlacementChanged();
    }
    if (m_styleCurrent && !m_styleInputsDirty)
        return;
    noteParsedContent();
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
    if (awaitsRelease()) {
        m_resolver.invalidateAll("memory");
        return;
    }
    constexpr u32 reportedStyles = 200;
    if (const auto& pass = m_resolver.lastPass(); pass.resolved >= reportedStyles)
        platform::trace::event("style.pass", m_traceNavigation, "resolved=%u changed=%u all=%d cause=%s widest=%u tag=%u added=%u", pass.resolved, pass.changed, pass.all, pass.cause,
            pass.widestCount, pass.widest ? static_cast<unsigned>(pass.widest->node.local_name) : 0, pass.matchedAddedRules);
    m_styleCurrent = true;
    rememberOpenElements();
    if (m_script && m_script->hasDeferredFormState())
        scheduleScriptTask();
}

bool Content::abandonLayout()
{
    if (!awaitsRelease())
        return false;
    m_paintCache.clear();
    m_layout.clear();
    m_needsLayout = true;
    return true;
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
    m_layout.setRevealedHeight(layout::LayoutUnit::fromFloat(shownViewportHeight() - layoutHeight));
    const u64 start = m_runtime && m_runtime->isMeasuringJob() ? platform::monotonicMicroseconds() : 0;
    ensureStyle();
    if (abandonLayout())
        return;
    m_layout.adoptStyles(m_document, m_resolver.restyledElements());
    if (m_pageSelection.start.node || m_pageSelection.end.node || m_textMatch.start.node)
        m_paintCache.clear();
    beginPaintRebuild();
    for (;;) {
        {
            platform::trace::Scope scope("layout.build", m_traceNavigation, m_url.hostname());
            if (m_generatedImageArrived)
                rebuildImageOwners();
            m_layout.build(m_document, m_resolver);
            loadStyleImages();
            if (m_generatedImageArrived) {
                rebuildImageOwners();
                m_layout.build(m_document, m_resolver);
            }
        }
        if (abandonLayout())
            return;
        {
            platform::trace::Scope scope("layout.geometry", m_traceNavigation, m_url.hostname());
            m_layout.layout(layout::LayoutUnit::fromFloat(layoutWidth), layout::LayoutUnit::fromFloat(layoutHeight));
        }
        if (abandonLayout())
            return;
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
        m_layout.adoptStyles(m_document, m_resolver.restyledElements());
    }
    if (start)
        m_runtime->recordFullLayout(platform::monotonicMicroseconds() - start);
    finishRestyles();
    for (const css::StyleSheet* sheet : m_retiredSheets)
        m_sheetStore->release(sheet);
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
    if (abandonLayout())
        return;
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
    finishRestyles();
    if (restyled) {
        layoutUpdated();
        return;
    }
    m_needsStyleUpdate = false;
    m_touchMapDirty = true;
    finishAnimationUpdate();
}

void Content::finishRestyles()
{
    m_resolver.restyledElements().forEach([&](const dom::ElementData* owner, const style::StyleRef& previous) {
        const auto* next = static_cast<const style::ComputedStyle*>(owner->style);
        if (previous && next && layout::affectsDecoratedText(*previous, *next))
            m_redecoratedElements.push(owner);
    });
    m_resolver.clearRestyles();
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
    if (m_frozen)
        return;
    const double next = m_resolver.nextAnimationTime(m_animationFrameTime);
    if (!isfinite(next)) {
        m_network.loop.cancel(m_cssAnimationTimer);
        m_cssAnimationTimer = {};
        return;
    }
    const double wait = next > m_animationFrameTime ? ceil(next - platform::monotonicMicroseconds() / 1000.0) + 1 : 0;
    const u64 deadline = m_network.loop.nextRefresh(static_cast<u32>(fmin(fmax(m_visible ? 0 : kHiddenRenderingInterval, wait), kMaximumAnimationWait)));
    if (m_cssAnimationTimer.isValid()) {
        if (m_cssAnimationDeadline <= deadline)
            return;
        m_network.loop.cancel(m_cssAnimationTimer);
    }
    m_cssAnimationDeadline = deadline;
    m_cssAnimationTimer = m_network.loop.scheduleFrame(deadline, &cssAnimationTick, this);
}

bool Content::animatesOutOfSight(const dom::Element* element) const
{
    if (m_embedder || element->node.ns != LXB_NS_SVG || !(m_screen.width > 0))
        return false;
    auto* shape = const_cast<dom::Element*>(element);
    const auto* data = dom::data(shape);
    const auto* frame = data && data->box ? nullptr : svgLayoutRoot(shape);
    if (!frame || frame->computed().box().overflowX == css::Keyword::Visible || frame->computed().box().overflowY == css::Keyword::Visible)
        return false;
    style::VisualMotion motion;
    if (!m_resolver.visualMotion(shape, css::PseudoElement::None, motion))
        return false;
    const auto bounds = layout::LayoutEngine::absoluteTransform(*frame, m_scrollX, m_scrollY)
        .bounds(0, 0, frame->width.toFloat(), frame->height.toFloat());
    const float width = layoutViewportWidth(), height = shownViewportHeight();
    const float x = bounds.x - m_scrollX, y = bounds.y - m_scrollY;
    return x >= width + kSightMargin || y >= height + kSightMargin
        || x + bounds.width <= -kSightMargin || y + bounds.height <= -kSightMargin;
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
            queueScrollEnd(element);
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
    restoreSnapPositions();
    updateAutomaticImages();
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
    m_unpaintedCanvases.clear();
    finishPaintRebuild();
    Ref<paint::DisplayList> previous;
    if (!m_paintCache.isEmpty())
        previous = move(m_displayList);
    if (!m_displayList || m_displayList->refCount.load() > 1)
        m_displayList = paint::DisplayList::create();
    else
        m_displayList->clear();
    m_displayList->setViewportOffset(m_scrollX, m_scrollY);
    m_displayList->setRevealedHeight(m_layout.context().revealedHeight().toFloat());
    if (layout::Box* root = m_layout.root()) {
        dom::Element* editor = nullptr;
#if defined(__APPLE__) || defined(__ANDROID__)
        if (m_focusedControl && !m_embedder && dom::isTextControl(m_focusedControl)
            && !dom::formControlDisabled(m_focusedControl) && !dom::hasAttribute(m_focusedControl, "readonly"))
            editor = m_focusedControl;
#endif
        m_svgImages.setEnvironment(mediaEnvironment());
        paint::Painter painter(*m_displayList, m_layout.context(), m_resolver, m_scrollX, m_scrollY, m_screen.pixelRatio, editor, !m_embedder, m_textMatch.start.node ? m_textMatch : m_pageSelection);
        painter.paint(*root, &m_paintCache, previous.get());
        m_displayList->finishFixedForeground();
        m_canvasColor = painter.canvasColor();
        m_canvasBackground = painter.canvasBackground();
        m_contentShown = m_contentShown || showsContent(*m_displayList);
    }
    loadStyleImages();
    m_needsLayout |= m_generatedImageArrived;
    loadSvgFiles();
}

bool Content::awaitsScriptChanges() const
{
    return m_scriptChangesUnrendered && !m_scrollNeedsPaint && m_runtime && m_runtime->isYielding();
}

void Content::restAfterRendering(u64 started)
{
    const u64 now = platform::monotonicMilliseconds();
    m_renderingRestUntil = now + (now - started) * kParsedContentRest;
}

u32 Content::renderingRest() const
{
    if (m_parsed || !m_shownWhileParsing || m_scrollNeedsPaint || scriptHasUserActivation())
        return 0;
    const u64 now = platform::monotonicMilliseconds();
    return now < m_renderingRestUntil ? static_cast<u32>(m_renderingRestUntil - now) : 0;
}

bool Content::defersRendering()
{
    if (const u32 rest = renderingRest()) {
        invalidate(rest);
        return true;
    }
    if (!m_contentShown || !awaitsScriptChanges())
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
    if (awaitsRelease())
        return false;
    if (defersRendering()) {
        const bool scrolled = m_scrollPaintPending;
        m_scrollPaintPending = false;
        return scrolled;
    }
    const u64 started = platform::monotonicMilliseconds();
    if (!m_runtime || !m_runtime->isRunning() || m_renderingDeferredSince)
        updateAnimationFrameTime();
    if (m_needsLayout)
        relayout();
    else if (m_needsStyleUpdate)
        restyle();
    if (awaitsRelease())
        return false;
    if (m_textInputStale)
        publishTextInput();
    const bool changed = m_needsPaint || m_scrollPaintPending;
    if (m_needsPaint) {
        paint();
        scheduleAnimationTick();
    }
    m_scrollPaintPending = false;
    m_scriptChangesUnrendered = false;
    m_scrollNeedsPaint = false;
    m_renderingDeferredSince = 0;
    restAfterRendering(started);
    return changed;
}

float Content::renderedImageWidth(dom::Element* image) const
{
    const auto* data = dom::data(image);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    layout::BoxGeometry rect {};
    if (!box || !layout::LayoutEngine::absoluteGeometry(*box, rect, m_scrollX, m_scrollY))
        return -1;
    const float width = box->contentWidth().toFloat();
    const auto& style = box->computed().box();
    return style.width.isAuto() && layout::aspectRatioOf(*box) <= 0 ? fmaxf(width, kAutomaticImageWidth) : width;
}

bool Content::hasAutomaticSizes(dom::Element* image) const
{
    const StringView sizes = dom::attribute(image, "sizes");
    return sizes.length() >= 4 && sizes.substring(0, 4).equalsIgnoringAsciiCase("auto") && (sizes.length() == 4 || sizes[4] == ',');
}

float Content::automaticImageWidth(dom::Element* image) const
{
    if (!isConnected(dom::asNode(image)))
        return -1;
    const float width = renderedImageWidth(image);
    const float* last = width < 0 ? m_imageWidths.find(image) : nullptr;
    return last ? *last : width;
}

void Content::updateAutomaticImages()
{
    Vector<dom::Element*, Pool::Image> grown;
    m_imageElements.forEach([&](dom::Element* const& element, bool& deferred) {
        if (!hasAutomaticSizes(element) || !shouldLazyLoad(element) || !isConnected(dom::asNode(element)))
            return;
        const float width = renderedImageWidth(element);
        const float* last = m_imageWidths.find(element);
        if (width < 0 || (last && *last == width))
            return;
        if (!deferred && (!last || width > *last))
            grown.push(element);
        m_imageWidths.set(element, width);
    });
    for (dom::Element* element : grown)
        addImage(element);
}

ImageProgress Content::imageProgress(const net::Url& url, net::LoadOptions& options) const
{
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    const ImageLoad* load = findImage(url, options);
    return !load ? ImageProgress::Unrequested : load->image->isDecodable() ? ImageProgress::Loaded : ImageProgress::Requested;
}

ImageSource Content::chooseImageSource(dom::Element* element, bool resume) const
{
    if (isSvgImage(element))
        return { dom::attribute(element, dom::hasAttribute(element, "href") ? StringView("href") : StringView("xlink:href")).trimmedAsciiWhitespace() };
    dom::Element* parent = dom::parentElement(element);
    const bool inPicture = parent && isHtmlElement(parent, LXB_TAG_PICTURE);
    if (!inPicture && !dom::hasAttribute(element, "srcset"))
        return { dom::attribute(element, "src").trimmedAsciiWhitespace() };
    const float density = imageDensityTarget();
    const float automatic = (resume || shouldLazyLoad(element)) && hasAutomaticSizes(element) ? automaticImageWidth(element) : -1;
    net::LoadOptions options;
    applyFetchAttributes(element, options);
    const auto progress = [&](StringView address) {
        net::Url url;
        return parseAddress(address, url) ? imageProgress(url, options) : ImageProgress::Unrequested;
    };
    const auto environment = mediaEnvironment();
    if (inPicture) {
        for (dom::Element* source = dom::firstElementChild(dom::asNode(parent)); source && source != element; source = dom::nextElementSibling(source)) {
            if (!isHtmlElement(source, LXB_TAG_SOURCE))
                continue;
            const auto chosen = choosePictureSource(source, dom::attribute(element, "sizes"), environment, density, automatic, progress);
            if (!chosen.url.isEmpty())
                return chosen;
        }
    }
    return chooseOwnSource(element, "srcset", "sizes", "src", environment, density, automatic, progress);
}

bool Content::setImageDensity(dom::Element* element, float density)
{
    if (imageDensity(element) == density)
        return false;
    if (density == 1)
        m_imageDensities.remove(element);
    else
        m_imageDensities.set(element, density);
    return true;
}

float Content::imageDensity(dom::Element* element) const
{
    const float* density = m_imageDensities.find(element);
    return density ? *density : 1;
}

bool Content::shouldLazyLoad(dom::Element* element) const
{
    return isHtmlElement(element, LXB_TAG_IMG) && isLazyImage(element);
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
        const bool chosenWhileLazy = m_imageWidths.find(element) && !shouldLazyLoad(element) && imageFor(element);
        if (deferred || chosenWhileLazy)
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
    const float height = (m_screen.height + m_screen.revealedHeight) / m_geometry.initialScale;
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
    if (!lazy && !resume)
        m_imageWidths.remove(element);
    const auto source = chooseImageSource(element, resume);
    net::Url url;
    image::Image* current = imageFor(element);
    if (source.url.isEmpty() || !parseAddress(source.url, url)) {
        if (tracked)
            m_imageElements.set(element, false);
        if (m_elementImages.remove(element))
            imageLayoutChanged(element);
        return;
    }
    net::LoadOptions options;
    options.group = scriptLoadGroup();
    options.referrerPolicy = m_documentReferrerPolicy;
    applyFetchAttributes(element, options);
    if (scriptOpaqueOrigin())
        options.credentials = net::CredentialsMode::Omit;
    ImageLoad* existing = findImage(url, options);
    if (current && existing && existing->image.get() == current) {
        if (tracked)
            m_imageElements.set(element, false);
        if (setImageDensity(element, source.density) && current->hasInfo())
            imageLayoutChanged(element);
        return;
    }
    if (lazy && !resume && !(existing && existing->image->isDecodable())) {
        if (tracked)
            m_imageElements.set(element, true);
        if (m_elementImages.remove(element))
            imageLayoutChanged(element);
        return;
    }
    if (tracked)
        m_imageElements.set(element, false);
    if (image::Image* picture = loadImage(url, element)) {
        m_elementImages.set(element, picture);
        setImageDensity(element, source.density);
        if (current || picture->hasInfo())
            imageLayoutChanged(element);
        if (picture->isComplete() && m_script) {
            m_elementEvents.push({ element, picture, picture->isDecodable(), !m_parsed });
            scheduleScriptTask();
        }
    } else if (m_elementImages.remove(element)) {
        imageLayoutChanged(element);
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
    if (element) {
        options.referrerPolicy = m_documentReferrerPolicy;
        applyFetchAttributes(element, options);
    } else if (mask) {
        options.mode = net::RequestMode::Cors;
        options.credentials = net::CredentialsMode::SameOrigin;
    }
    image::Image* picture = loadImage(url, options, m_upgradesInsecure);
    if (ImageLoad* load = picture ? findImage(url, options) : nullptr) {
        load->replaced |= element != nullptr;
        load->styled |= element == nullptr;
    }
    return picture;
}

image::Image* Content::loadImage(const net::Url& url, net::LoadOptions& options, bool upgradesInsecure)
{
    completeOptions(options, upgradesInsecure);
    options.destination = net::RequestDestination::Image;
    options.delivery = net::Delivery::DuringScript;
    if (ImageLoad* existing = findImage(url, options))
        return existing->image.get();
    if (m_imageLoads.size() >= kMaximumImages)
        return nullptr;
    StringView href = url.href();
    u32 hash = hashBytes(href.data(), href.length());
    const u32* first = m_imagesByUrl.find(hash);
    ImageLoad* load = constructAt<ImageLoad>(memory::allocate(Pool::Image, sizeof(ImageLoad)), *this, url.clone());
    load->mode = options.mode;
    load->credentials = options.credentials;
    u32 index = static_cast<u32>(m_imageLoads.size());
    load->nextWithHash = first ? *first : kNoImage;
    m_imageLoads.push(load);
    if (first)
        *m_imagesByUrl.find(hash) = index;
    else
        m_imagesByUrl.add(hash, index);
    const bool allowed = m_screen.preferences.loadsImages || (load->url.scheme() != "http" && load->url.scheme() != "https");
    if (allowed && load->loader.start(load->url, options)) {
        load->pending = true;
        ++m_pendingImages;
    } else {
        load->image->finish(false);
    }
    return load->image.get();
}

u32 Content::styleImageIndex(StringView source, bool mask) const
{
    const u32 hash = hashBytes(source.data(), source.length(), mask ? 1 : 0);
    u32* first = m_styleImageIndex.find(hash);
    for (u32 index = first ? *first : kNoImage; index != kNoImage; index = m_styleImages[index].next) {
        const StyleImage& known = m_styleImages[index];
        if (known.mask == mask && StringView(known.source.data(), known.source.size()) == source)
            return index;
    }
    if (m_styleImages.size() >= kMaximumImages)
        return kNoImage;
    const u32 index = static_cast<u32>(m_styleImages.size());
    StyleImage added { {}, {}, first ? *first : kNoImage, mask };
    added.source.append(source.data(), source.length());
    m_styleImages.push(move(added));
    if (first)
        *first = index;
    else
        m_styleImageIndex.add(hash, index);
    return index;
}

image::Image* Content::styleImage(StringView source, bool mask) const
{
    const u32 index = styleImageIndex(source, mask);
    return index == kNoImage ? nullptr : m_styleImages[index].image.get();
}

layout::GeneratedImage Content::generatedImage(dom::Element* element, const css::Value& value) const
{
    layout::GeneratedImage result;
    result.value = css::selectImage(&value, m_screen.pixelRatio, result.density);
    if (!result.value || result.value->kind != css::ValueKind::Url || result.value->text().isEmpty())
        return result;
    const u32 index = styleImageIndex(result.value->text(), false);
    if (index == kNoImage)
        return result;
    StyleImage& known = m_styleImages[index];
    known.generated = true;
    image::Image* picture = known.image.get();
    if (picture && picture->isDecodable())
        result.picture = picture;
    else if (!picture || !picture->isComplete())
        m_awaitedImageOwners.set(element, true);
    return result;
}

void Content::rebuildImageOwners()
{
    m_generatedImageArrived = false;
    m_awaitedImageOwners.forEach([&](dom::Element* const& element, bool&) { m_document.noteLayoutChange(dom::asNode(element)); });
    m_awaitedImageOwners.clear();
}

void Content::loadStyleImages()
{
    bool ready = false;
    while (m_requestedStyleImages < m_styleImages.size()) {
        const usize index = m_requestedStyleImages++;
        const StringView source(m_styleImages[index].source.data(), m_styleImages[index].source.size());
        net::Url url;
        if (!parseAddress(source, url))
            continue;
        image::Image* picture = loadImage(url, nullptr, m_styleImages[index].mask);
        if (!picture)
            continue;
        m_styleImages[index].image = Ref<image::Image>::retain(picture);
        ready |= picture->isDecodable();
        m_generatedImageArrived |= picture->isDecodable() && m_styleImages[index].generated;
    }
    if (ready) {
        m_paintCache.styleImagesArrived();
        imageChanged();
    }
}

layout::SvgReference Content::svgReference(StringView href) const
{
    net::Url url;
    if (!parseAddress(href.trimmedAsciiWhitespace(), url) || url.hash().length() < 2)
        return {};
    const StringView fragment = url.hash().substring(1);
    const StringView address = url.withoutFragment();
    if (address == m_url.withoutFragment()) {
        dom::Element* element = fragmentElement(fragment);
        if (!element || element->node.ns != LXB_NS_SVG)
            return {};
        return { element, const_cast<style::StyleResolver*>(&m_resolver), false };
    }
    for (SvgFile* file : m_svgFiles) {
        if (file->url.withoutFragment() == address)
            return file->find(fragment);
    }
    for (const net::Url& requested : m_requestedSvgFiles) {
        if (requested.withoutFragment() == address)
            return { nullptr, nullptr, true };
    }
    if (m_svgFiles.size() + m_requestedSvgFiles.size() >= kMaximumSvgFiles)
        return {};
    m_requestedSvgFiles.push(move(url));
    return { nullptr, nullptr, true };
}

void Content::loadSvgFiles()
{
    auto requested = move(m_requestedSvgFiles);
    for (net::Url& url : requested) {
        net::LoadOptions options;
        options.group = scriptLoadGroup();
        options.traceNavigation = m_traceNavigation;
        options.destination = net::RequestDestination::Image;
        options.delivery = net::Delivery::DuringScript;
        options.mode = net::RequestMode::SameOrigin;
        options.credentials = scriptOpaqueOrigin() ? net::CredentialsMode::Omit : net::CredentialsMode::SameOrigin;
        options.referrerPolicy = m_documentReferrerPolicy;
        options.siteForCookies = &scriptTopOrigin();
        options.crossSiteCookies = scriptCrossSiteCookies();
        options.upgradeInsecure = m_upgradesInsecure;
        options.initiator = &scriptOriginUrl();
        options.referrer = &m_url;
        SvgFile* file = constructAt<SvgFile>(memory::allocate(Pool::Dom, sizeof(SvgFile)), *this, move(url));
        m_svgFiles.push(file);
        if (file->start(options))
            ++m_pendingImages;
    }
}

void Content::svgFileFinished()
{
    --m_pendingImages;
    m_paintCache.styleImagesArrived();
    imageChanged();
    scheduleScriptTask();
    if (!m_script)
        checkLoadEvent();
}

bool Content::observesImage(dom::Element* element) const
{
    return m_script->hasWrapper(dom::asNode(element)) || dom::hasAttribute(element, "onload") || dom::hasAttribute(element, "onerror");
}

void Content::imageFinished(ImageLoad& load)
{
    if (load.styled) {
        m_paintCache.styleImagesArrived();
        for (usize index = 0; !m_generatedImageArrived && load.image->isDecodable() && index < m_styleImages.size(); ++index)
            m_generatedImageArrived = m_styleImages[index].generated && m_styleImages[index].image.get() == load.image.get();
        m_needsLayout |= m_generatedImageArrived;
    }
    if (load.pending) {
        load.pending = false;
        --m_pendingImages;
    }
    image::Image* picture = load.image.get();
    for (Preload* preload : m_preloads) {
        if (preload->picture == picture)
            preload->settleSoon();
    }
    m_elementImages.forEach([&](void* const& key, image::Image*& value) {
        if (value != picture)
            return;
        auto* element = static_cast<dom::Element*>(key);
        invalidatePaint(element);
        if (m_script && observesImage(element))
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

image::Image* Content::scriptCanvasSource(dom::Element* element)
{
    for (MediaPlayer& player : m_mediaPlayers) {
        if (player.element == element && isHtmlElement(element, LXB_TAG_VIDEO))
            takeMediaFrame(player, true);
    }
    return imageFor(element);
}

Ref<image::Image> Content::scriptSvgPixels(const image::Image& picture, u32 width, u32 height)
{
    m_svgImages.setEnvironment(mediaEnvironment());
    return m_svgImages.pixels(picture, width, height);
}

void Content::takeMediaFrame(MediaPlayer& player, bool readsPixels)
{
    const bool first = readsPixels && !player.readsPixels;
    Ref<image::Image> frame = media::frame(player.backend, first ? media::FrameUse::FirstPixels : player.readsPixels ? media::FrameUse::Pixels : media::FrameUse::Preview);
    if (!frame)
        return;
    player.readsPixels |= readsPixels;
    if (!player.readsPixels && player.frame && player.frame->liveSurface())
        frame->setLiveSurface(Ref<image::LiveSurface>::retain(player.frame->liveSurface()));
    replaceMediaFrame(player, move(frame));
}

bool Content::showMediaLayer(MediaPlayer& player, u32 width, u32 height)
{
    const Ref<image::LiveSurface> surface = media::surface(player.backend, width, height);
    if (!surface)
        return false;
    if (!player.frame || player.frame->liveSurface() != surface.get() || player.layerWidth != width || player.layerHeight != height) {
        player.layerWidth = width;
        player.layerHeight = height;
        const auto paint = [](void*, image::Bitmap& bitmap) {
            for (usize index = 0; index < static_cast<usize>(bitmap.width) * bitmap.height; ++index)
                bitmap.pixels[index] = 0xff000000;
            return true;
        };
        Ref<image::Image> frame = image::Image::createFromRecipe(width, height, { paint, [](void*) {}, nullptr });
        frame->setLiveSurface(surface);
        replaceMediaFrame(player, move(frame));
        return true;
    }
    return surface->isComposited();
}

void Content::replaceMediaFrame(MediaPlayer& player, Ref<image::Image>&& frame)
{
    frame->setOriginClean(player.url.scheme() == "blob" || net::isSameOrigin(scriptOriginUrl(), player.url));
    const bool resized = !player.frame || player.frame->info().width != frame->info().width || player.frame->info().height != frame->info().height;
    player.frame = move(frame);
    if (!isConnected(dom::asNode(player.element)))
        return;
    if (resized) {
        m_document.invalidateLayoutTree();
        m_needsLayout = true;
    }
    invalidatePaint(player.element);
    m_needsPaint = true;
    invalidate(0);
}

bool Content::scriptMediaAvailable() const
{
    return media::available();
}

bool Content::scriptMediaPlays(StringView type, StringView codecs) const
{
    return media::plays(type, codecs);
}

void Content::countPlaying(MediaPlayer& player, bool playing)
{
    if (player.counted == playing)
        return;
    player.counted = playing;
    m_frameTree->m_client.contentMediaChanged(playing);
}

void Content::destroyMediaPlayer(MediaPlayer& player)
{
    countPlaying(player, false);
    media::destroy(player.backend);
    if (player.relay) {
        destroyAt(player.relay);
        memory::deallocate(Pool::Image, player.relay, sizeof(media::MediaRelay));
    }
    if (player.download) {
        destroyAt(player.download);
        memory::deallocate(Pool::Image, player.download, sizeof(MediaDownload));
    }
}

void Content::prepareMediaRequest(net::LoadOptions& options)
{
    options.group = scriptLoadGroup();
    options.traceNavigation = m_traceNavigation;
    options.siteForCookies = &scriptTopOrigin();
    options.crossSiteCookies = scriptCrossSiteCookies();
    options.upgradeInsecure = m_upgradesInsecure;
    options.initiator = &scriptOriginUrl();
    options.referrer = &m_url;
    options.referrerPolicy = m_documentReferrerPolicy;
}

bool Content::acceptsMediaFrom(const net::Url& url)
{
    return scriptOriginUrl().scheme() != "https" || url.scheme() == "https";
}

void Content::replaceMediaBackend(MediaPlayer& player, void* backend)
{
    media::destroy(player.backend);
    player.backend = backend;
    media::configure(backend, player.muted, player.volume);
    media::setPlaybackRate(backend, player.playbackRate);
    if (player.seekTo >= 0)
        media::seek(backend, player.seekTo);
    if (player.playRequested && !m_frozen)
        media::play(backend);
}

bool Content::relayMedia(MediaPlayer& player, bool video)
{
    player.relay = constructAt<media::MediaRelay>(memory::allocate(Pool::Image, sizeof(media::MediaRelay)), m_network, static_cast<media::MediaRelay::Owner&>(*this));
    void* const backend = player.relay->start(player.url) ? media::create(player.relay->address(), video) : nullptr;
    if (!backend)
        return false;
    replaceMediaBackend(player, backend);
    return true;
}

StringView Content::scriptMedia(dom::Element* element, u32 command, StringView source, double value, double extra, double state[10])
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
        if (!parseAddress(source, url))
            return {};
        if (m_upgradesInsecure || (scriptOriginUrl().scheme() == "https" && url.hostKind() == net::HostKind::Domain))
            net::upgradeInsecureUrl(url);
        bool isHttp = (url.scheme() == "http" || url.scheme() == "https");
        bool isBlob = (url.scheme() == "blob");
        if ((!isHttp && !isBlob) || (isHttp && scriptOriginUrl().scheme() == "https" && url.scheme() != "https"))
            return {};
        if (scriptOpaqueOrigin() && !isBlob)
            return {};
        void* backend = nullptr;
        if (isBlob && m_script)
            backend = media::createMsePlayer(url.href(), video, m_script->mediaSessionOwner());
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
    if (player.resting && !m_frozen && (command == 2 || command == 4)) {
        player.resting = false;
        media::setResting(player.backend, false);
    }
    if (command == 2) {
        countPlaying(player, !m_frozen);
        player.playRequested = true;
        if (!m_frozen)
            media::play(player.backend);
    } else if (command == 3) {
        player.playRequested = false;
        countPlaying(player, false);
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
    const bool failed = !command && result.status == 2 && player.url.scheme() != "blob";
    if (failed && !player.relay && relayMedia(player, video)) {
        result = {};
    } else if (failed && !player.download && m_runtime) {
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
                    replaceMediaBackend(player, replacement);
                    result = media::snapshot(replacement);
                }
            } else if (player.download->pending) {
                result = {};
            } else if (!player.download->ready) {
                result.status = 3;
            }
        } else if (!player.completeNotified && !player.download->pending) {
            player.completeNotified = true;
#if defined(__ANDROID__)
            media::markFileComplete(player.backend);
#endif
        }
    }
    bool layered = false;
    if (!command && result.status == 1 && video && isConnected(dom::asNode(element))) {
        layered = !player.readsPixels && showMediaLayer(player, result.width, result.height);
        if (!layered)
            takeMediaFrame(player, false);
    }
    state[0] = result.status;
    state[1] = result.time;
    state[2] = result.duration;
    state[3] = result.width;
    state[4] = result.height;
    state[5] = result.playing;
    state[6] = result.ended;
    state[7] = result.seeking;
    state[8] = layered;
    state[9] = result.maximumRate;
    return player.url.href();
}

void Content::scriptMediaTracks(dom::Element* element, Vector<media::Track>& tracks)
{
    for (const MediaPlayer& player : m_mediaPlayers) {
        if (player.element != element)
            continue;
        media::Track known[media::kMaximumTracks];
        tracks.append(known, media::tracks(player.backend, known, media::kMaximumTracks));
    }
}

void Content::scriptChooseMediaTrack(dom::Element* element, u32 index, bool enabled)
{
    for (const MediaPlayer& player : m_mediaPlayers) {
        if (player.element == element)
            media::chooseTrack(player.backend, index, enabled);
    }
}

bool Content::scriptPresentCanvas(dom::Element* element, Ref<image::Image>&& picture)
{
    constexpr usize maximumPagePixels = 4u << 20;
    usize previous = 0;
    if (const Ref<image::Image>* found = m_canvasImages.find(element))
        previous = static_cast<usize>((*found)->info().width) * (*found)->info().height;
    const bool shownByLayer = picture && picture->liveSurface() && picture->liveSurface()->isComposited();
    const usize count = picture ? static_cast<usize>(picture->info().width) * picture->info().height : 0;
    if (count > maximumPagePixels - (m_canvasPixels - previous))
        return false;
    if (picture)
        m_canvasImages.set(element, move(picture));
    else
        m_canvasImages.remove(element);
    m_canvasPixels = m_canvasPixels - previous + count;
    if (!isConnected(dom::asNode(element)))
        return true;
    if (!shownByLayer) {
        invalidatePaint(element);
        imageChanged();
        return true;
    }
    for (const dom::Element* canvas : m_unpaintedCanvases) {
        if (canvas == element)
            return true;
    }
    invalidatePaint(element);
    m_unpaintedCanvases.push(element);
    return true;
}

void Content::repaintLiveCanvases()
{
    if (!m_unpaintedCanvases.isEmpty())
        imageChanged();
    for (MediaPlayer& player : m_mediaPlayers) {
        if (player.frame && player.frame->liveSurface() && !player.frame->liveSurface()->isComposited())
            takeMediaFrame(player, false);
    }
}

void Content::imageChanged()
{
    m_needsPaint = true;
    invalidate(kInvalidationDelay);
}

void Content::imageLayoutChanged(dom::Element* element)
{
    m_document.noteLayoutChange(dom::asNode(element));
    m_needsLayout = true;
    invalidate(kInvalidationDelay);
}

void Content::imageLayoutChanged(const image::Image* changed)
{
    m_elementImages.forEach([&](void* const& element, image::Image* const& picture) {
        if (picture == changed)
            m_document.noteLayoutChange(dom::asNode(static_cast<dom::Element*>(element)));
    });
    m_needsLayout = true;
    invalidate(kInvalidationDelay);
}

void Content::invalidate(u32 delay)
{
    if (m_frozen)
        return;
    if (!m_visible && m_contentShown && delay < kHiddenRenderingInterval)
        delay = kHiddenRenderingInterval;
    delay = max(delay, renderingRest());
    if (m_invalidationTimer.isValid() && delay >= m_invalidationDelay)
        return;
    const u64 deadline = platform::monotonicMilliseconds() + delay;
    if (m_invalidationTimer.isValid()) {
        if (deadline >= m_invalidationDeadline)
            return;
        m_network.loop.cancel(m_invalidationTimer);
    }
    m_invalidationDeadline = deadline;
    m_invalidationDelay = delay;
    m_invalidationTimer = m_network.loop.scheduleFrame(deadline, &invalidationFired, this);
}

void Content::cssAnimationTick(void* opaque)
{
    auto& content = *static_cast<Content*>(opaque);
    content.m_cssAnimationTimer = {};
    if (content.awaitsScriptChanges()) {
        content.scheduleAnimationTick();
        return;
    }
    content.updateAnimationFrameTime();
    if (!content.m_needsStyleUpdate && content.m_resolver.nextAnimationTime(content.m_animationFrameTime) > content.m_animationFrameTime) {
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
    if (content.letsDueTimersRunFirst()) {
        content.m_renderingTimer = content.m_network.loop.schedule(0, &renderingFired, &content);
        content.invalidate(kScriptInvalidationDelay);
        return;
    }
    content.renderChanges();
}

bool Content::letsDueTimersRunFirst() const
{
    return !m_embedder && !m_scrollNeedsPaint && !m_renderingTimer.isValid() && m_invalidationDelay >= kScriptInvalidationDelay
        && !(m_runtime && m_runtime->isYielding());
}

void Content::renderingFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    content.m_renderingTimer = net::TimerId();
    content.renderChanges();
}

void Content::renderChanges()
{
    m_network.loop.cancel(m_renderingTimer);
    m_renderingTimer = net::TimerId();
    m_network.loop.cancel(m_invalidationTimer);
    m_invalidationTimer = net::TimerId();
    if (hasLayout() && needsUpdate())
        m_client.contentInvalidated(*this);
}

static bool shown(const layout::Box& box)
{
    const auto visibility = box.computed().text().visibility;
    return visibility == css::Keyword::Visible || visibility == css::Keyword::Invalid;
}

static u32 iconSide(StringView sizes, u32 fallback)
{
    u32 largest = 0, value = 0;
    for (usize index = 0; index <= sizes.length(); ++index) {
        const char character = index < sizes.length() ? sizes[index] : ' ';
        if (character >= '0' && character <= '9') {
            value = min(value * 10 + static_cast<u32>(character - '0'), 4096u);
            continue;
        }
        largest = max(largest, value);
        value = 0;
    }
    return largest ? largest : fallback;
}

void Content::collectIcons(Vector<net::Url>& icons) const
{
    constexpr u32 kWantedSide = 96, kTouchIconSide = 180, kPlainIconSide = 32, kLargestRank = 8192;
    struct Candidate {
        net::Url url;
        u32 rank;
    };
    Vector<Candidate> candidates;
    dom::Element* const root = m_document.documentElement();
    for (dom::Element* element = root; element; element = nextElementInTree(element, root)) {
        if (!isHtmlElement(element, LXB_TAG_LINK))
            continue;
        const StringView rel = dom::attribute(element, "rel");
        const bool touch = hasToken(rel, "apple-touch-icon") || hasToken(rel, "apple-touch-icon-precomposed");
        Candidate candidate;
        if ((!touch && !hasToken(rel, "icon")) || !parseAddress(dom::attribute(element, "href").trimmedAsciiWhitespace(), candidate.url))
            continue;
        if (dom::attribute(element, "type").startsWith("image/svg") || candidate.url.pathname().endsWith(".svg"))
            continue;
        const u32 side = iconSide(dom::attribute(element, "sizes"), touch ? kTouchIconSide : kPlainIconSide);
        candidate.rank = side >= kWantedSide ? side - kWantedSide : kLargestRank - side;
        usize place = candidates.size();
        candidates.push(move(candidate));
        for (; place && candidates[place].rank < candidates[place - 1].rank; --place) {
            Candidate previous = move(candidates[place - 1]);
            candidates[place - 1] = move(candidates[place]);
            candidates[place] = move(previous);
        }
    }
    for (Candidate& candidate : candidates)
        icons.push(move(candidate.url));
    net::Url common;
    if (net::Url::parse("/favicon.ico", &m_url, common))
        icons.push(move(common));
}

bool Content::linkAt(float x, float y, net::Url& target, StringView& context)
{
    layout::Box* root = m_layout.root();
    if (!root)
        return false;
    paint::HitResult hit;
    if (!paint::hitTest(*root, x, y, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg))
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
        return parseAddress(dom::attribute(element, "href").trimmedAsciiWhitespace(), target);
    }
    return false;
}

void Content::followLinkAt(float x, float y)
{
    net::Url target;
    StringView context;
    if (linkAt(x, y, target, context))
        m_client.contentNavigate(*this, navigationRequest(target, {}, true));
}

bool Content::targetAt(float x, float y, net::Url& link, Vector<char>& linkText, net::Url& image)
{
    layout::Box* root = m_layout.root();
    paint::HitResult hit;
    if (!root || !paint::hitTest(*root, x, y, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg))
        return false;
    dom::Node* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    if (!node)
        return false;
    if (Frame* frame = frameFor(dom::asElement(node))) {
        float frameX;
        float frameY;
        Content* content = frame->current(false);
        return content && framePoint(*hit.box, x, y, frameX, frameY)
            && content->targetAt(frameX + content->m_scrollX, frameY + content->m_scrollY, link, linkText, image);
    }
    for (dom::Element* element = dom::asElement(node); element; element = dom::parentElement(element)) {
        if (!image.isValid()) {
            if (const auto* picture = isHtmlElement(element, LXB_TAG_IMG) ? imageFor(element) : nullptr) {
                for (const ImageLoad* load : m_imageLoads) {
                    if (load->image.get() == picture)
                        image = load->url.clone();
                }
            }
        }
        if (isHtmlElement(element, LXB_TAG_A) && dom::hasAttribute(element, "href")
            && parseAddress(dom::attribute(element, "href").trimmedAsciiWhitespace(), link)) {
            for (dom::Node* child = dom::asNode(element); child; child = dom::nextInTree(dom::asNode(element), child)) {
                if (child->type == LXB_DOM_NODE_TYPE_TEXT) {
                    const auto& data = reinterpret_cast<const lxb_dom_character_data_t*>(child)->data;
                    linkText.append(reinterpret_cast<const char*>(data.data), data.length);
                }
            }
            break;
        }
    }
    return link.isValid() || image.isValid();
}

bool Content::selectTextAt(float x, float y)
{
    layout::Box* root = m_layout.root();
    paint::HitResult hit;
    if (!root || !paint::hitTest(*root, x, y, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg) || !hit.box)
        return false;
    if (Frame* frame = dom::isElement(hit.node) ? frameFor(dom::asElement(hit.node)) : nullptr) {
        float frameX;
        float frameY;
        Content* content = frame->current(false);
        return content && framePoint(*hit.box, x, y, frameX, frameY)
            && content->selectTextAt(frameX + content->m_scrollX, frameY + content->m_scrollY);
    }
    const layout::Box* block = hit.box;
    while (block && (block->kind == layout::BoxKind::Text || block->kind == layout::BoxKind::Inline))
        block = block->parent;
    const auto* content = block && layout::hasBlockContainerStorage(block->kind) && block->childrenInline() ? layout::asBlock(block)->inlineContent : nullptr;
    if (!content)
        return false;
    const auto selectable = [](const layout::Box* box) {
        for (; box; box = box->parent) {
            if (box->computed().rare().userSelect == style::Keyword::None)
                return false;
            if (dom::isElement(box->node) && dom::isFormControl(dom::asElement(box->node)))
                return false;
        }
        return true;
    };
    if (!selectable(hit.box))
        return false;
    dom::Node* first = nullptr;
    dom::Node* last = nullptr;
    for (const auto& item : content->items) {
        if (item.type != layout::InlineItemType::Text)
            continue;
        const auto* text = layout::asText(item.box);
        if (!text->node || text->node->type != LXB_DOM_NODE_TYPE_TEXT || !text->offsetRunCount || !shown(*text) || !selectable(text))
            continue;
        const auto& data = reinterpret_cast<const lxb_dom_character_data_t*>(text->node)->data;
        if (StringView(reinterpret_cast<const char*>(data.data), data.length).trimmedAsciiWhitespace().isEmpty())
            continue;
        if (!first)
            first = text->node;
        last = text->node;
    }
    if (!first)
        return false;
    m_frameTree->clearSelection();
    const auto& data = reinterpret_cast<const lxb_dom_character_data_t*>(last)->data;
    Vector<u16, Pool::Layout> units;
    decodeUtf8ToUtf16(data.data, data.length, units);
    scriptSelection(first, 0, last, static_cast<u32>(units.size()));
    return true;
}

void Content::clearSelection()
{
    Vector<Content*, Pool::Dom> children;
    frameContents(children);
    for (Content* child : children)
        child->clearSelection();
    if (m_pageSelection.start.node || m_pageSelection.end.node)
        scriptSelection(nullptr, 0, nullptr, 0);
}

bool Content::framePoint(const layout::Box& box, float x, float y, float& frameX, float& frameY) const
{
    PlaneTransform inverse;
    if (!layout::LayoutEngine::absoluteTransform(box, m_scrollX, m_scrollY).inverse(inverse))
        return false;
    const auto point = inverse.map(x, y);
    frameX = point.x - (box.border.left + box.padding.left).toFloat();
    frameY = point.y - (box.border.top + box.padding.top).toFloat();
    return frameX >= 0 && frameY >= 0 && frameX < box.contentWidth().toFloat() && frameY < box.contentHeight().toFloat();
}

bool Content::navigateLinkTarget(StringView target, const net::Url& url)
{
    u32 id;
    return scriptOpenWindow(target.isEmpty() ? StringView("_self") : target, &url, id, true);
}

dom::Element* Content::fragmentElement(StringView fragment) const
{
    dom::Element* root = m_document.documentElement();
    const auto find = [root](StringView name) -> dom::Element* {
        for (dom::Element* element = root; element; element = nextElementInTree(element, root)) {
            if (dom::attribute(element, "id") == name)
                return element;
        }
        for (dom::Element* element = root; element; element = nextElementInTree(element, root)) {
            if (isHtmlElement(element, LXB_TAG_A) && dom::attribute(element, "name") == name)
                return element;
        }
        return nullptr;
    };
    if (fragment.isEmpty())
        return nullptr;
    if (auto* element = find(fragment))
        return element;
    Vector<char> bytes;
    percentDecode(fragment, bytes);
    Vector<u8, Pool::Dom> name;
    sanitizeUtf8(reinterpret_cast<const u8*>(bytes.data()), bytes.size(), name);
    return find(StringView(reinterpret_cast<const char*>(name.data()), name.size()));
}

void Content::openFragmentAncestors(dom::Element* target)
{
    if (!m_script)
        return;
    Vector<dom::Element*> closed;
    dom::Node* child = dom::asNode(target);
    for (dom::Node* node = child->parent; node; child = node, node = node->parent) {
        if (dom::isElement(node) && isHtmlElement(dom::asElement(node), LXB_TAG_DETAILS) && !dom::hasAttribute(dom::asElement(node), "open")
            && dom::asNode(dom::detailsSummary(dom::asElement(node))) != child)
            closed.push(dom::asElement(node));
    }
    for (dom::Element* details : closed)
        m_script->controlAction(details, "revealDetails");
}

bool Content::scrollToFragment(StringView fragment, bool parentFrames)
{
    ensureLayout();
    if (!hasLayout())
        return false;
    if (dom::Element* target = fragmentElement(fragment)) {
        openFragmentAncestors(target);
        script::RevealOptions options;
        options.parentFrames = parentFrames;
        return scriptReveal(target, options);
    }
    if (!fragment.isEmpty() && !fragment.equalsIgnoringAsciiCase("top"))
        return false;
    scriptScrollTo(0, 0, script::ScrollBehavior::Auto);
    return true;
}

void Content::followFragment(bool parentFrames)
{
    const StringView hash = m_url.hash();
    if (hash.length() < 2)
        return;
    scrollToFragment(hash.substring(1), parentFrames);
    m_followsFragment = !m_windowLoaded;
    m_fragmentScrollX = m_scrollX;
    m_fragmentScrollY = m_scrollY;
}

bool Content::isConnected(dom::Node* node) const
{
    return dom::shadowIncludingRoot(node) == m_document.root();
}

bool Content::isClassicScript(dom::Element* element) const
{
    return isClassicScriptTag(element);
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
    const auto charset = dom::attribute(element, "charset");
    load->useCharset(dom::Document::knowsEncoding(charset) ? charset : m_document.encodingName());
    const auto integrity = dom::attribute(element, "integrity");
    load->integrity.append(integrity.data(), integrity.length());
    StringView source = dom::attribute(element, "src").trimmedAsciiWhitespace();
    net::Url url;
    if (source.isEmpty() || !parseAddress(source, url)) {
        load->done = true;
        scheduleScriptTask();
        return;
    }
    net::LoadOptions options;
    options.destination = net::RequestDestination::Script;
    options.referrerPolicy = m_documentReferrerPolicy;
    applyFetchAttributes(element, options);
    if (module) {
        options.mode = net::RequestMode::Cors;
        options.credentials = load->credentials ? net::CredentialsMode::Include : net::CredentialsMode::SameOrigin;
    }
    completeOptions(options, m_upgradesInsecure);
    load->finalUrl = url.clone();
    load->requestedUrl = url.clone();
    if (!startLoad(*load, url, options, integrity)) {
        load->done = true;
        scheduleScriptTask();
    }
}

void Content::executeScript(dom::Element* element, const script::PreparedScript* prepared, StringView source, StringView url)
{
    m_script->afterTask();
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
    if (!load.decode())
        return false;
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

void Content::queueScrollEnd(dom::Element* element)
{
    if (!m_script)
        return;
    for (auto* target : m_pendingScrollEnds) {
        if (target == element)
            return;
    }
    m_pendingScrollEnds.push(element);
    scheduleScriptTask();
}

void Content::panElement(dom::Element* element, float x, float y)
{
    if (!element) {
        scheduleSmoothScroll(nullptr, x, y, x, y, script::ScrollBehavior::Instant);
        applyViewportScroll(x, y);
        return;
    }
    scheduleSmoothScroll(element, x, y, x, y, script::ScrollBehavior::Instant);
    applyElementScroll(element, x, y);
}

void Content::scriptTaskFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    content.m_scriptTimer = net::TimerId();
    content.refreshDeferredFormState();
    if (content.m_screenTurned) {
        content.m_screenTurned = false;
        content.m_script->dispatchWindowEvent("matterhorn:screen-orientation");
    }
    if (content.m_frameResized) {
        content.m_frameResized = false;
        content.m_script->dispatchWindowEvent("resize");
    }
    if (content.m_visualViewportResized) {
        content.m_visualViewportResized = false;
        content.m_script->dispatchWindowEvent("matterhorn:visual-viewport");
    }
    if (content.m_colorSchemeChanged) {
        content.m_colorSchemeChanged = false;
        content.m_script->dispatchWindowEvent("colorschemechange");
    }
    content.settleFullscreen();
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
        if (content.imageFor(event.element) == event.picture && (!event.observedOnly || content.observesImage(event.element)))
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
            const bool failed = m_script->moduleControl(element, "evaluate") < 0;
            for (ScriptLoad* load : m_scriptLoads) {
                if (failed && load == next) {
                    next->accepted = false;
                    next->done = true;
                }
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
    if (m_followsFragment && m_scrollX == m_fragmentScrollX && m_scrollY == m_fragmentScrollY)
        followFragment(false);
    m_followsFragment = false;
    platform::trace::event("window.loaded", m_traceNavigation, "doc=%u", m_documentId);
    restoreTypedFields();
    m_typedFields.clear();
    m_navigationTiming.complete = platform::monotonicMicroseconds();
    m_navigationTiming.loadStart = m_navigationTiming.complete;
    if (m_script)
        m_script->windowLoaded();
    m_navigationTiming.loadEnd = platform::monotonicMicroseconds();
    if (m_script)
        m_script->navigationTimingReady();
    if (!m_embedder)
        m_loadFinished = true;
    m_client.contentLoadComplete(*this);
    releaseUnusedPreloads();
    startPrefetch();
}

void Content::discoverInserted(dom::Node* root)
{
    for (dom::Node* current = root; current; current = dom::nextInTree(root, current)) {
        if (!dom::isElement(current))
            continue;
        dom::Element* element = dom::asElement(current);
        if (!m_parsed)
            m_discoveredParserElements.set(element, true);
        discoverElement(element, true);
        m_styleInputsDirty |= bearsSheet(current);
        if (dom::Node* shadow = dom::shadowRoot(element))
            discoverInserted(shadow);
    }
}

void Content::scriptInserted(dom::Node* node)
{
    if (!node || (!m_parsed && !m_streamingScripts))
        return;
    if (dom::isElement(node)) {
        discoverInserted(node);
    } else if (dom::Element* parent = node->parent && dom::isElement(node->parent) ? dom::asElement(node->parent) : nullptr) {
        u32 tag = dom::tagId(parent);
        if (tag == LXB_TAG_SCRIPT || tag == LXB_TAG_STYLE || (tag == LXB_TAG_TITLE && dom::isHtml(parent)))
            discoverElement(parent, true);
    }
    treeChanged();
}

void Content::takeInsertedElements(Vector<dom::Node*, Pool::Script>& scripts)
{
    scripts = move(m_insertedElements);
}

void Content::runInsertedElement(dom::Element* element)
{
    if (dom::tagId(element) == LXB_TAG_SCRIPT)
        prepareScript(element, false);
    else if (isConnected(dom::asNode(element)) && !frameFor(element)) {
        addFrame(element);
        if (Frame* frame = frameFor(element); frame && frame->finishBlankInsertion())
            frame->dispatchLoad();
    }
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
        if (name == "loading") {
            if (!imageFor(element) && !shouldLazyLoad(element))
                addImage(element, true);
        } else if (name == "src" || name == "srcset" || name == "sizes" || name == "crossorigin") {
            addImage(element);
        }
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
        if (name == StringView("href") || name == StringView("rel") || name == StringView("media") || name == StringView("type") || name == StringView("disabled") || name == StringView("as")
            || name == StringView("crossorigin") || name == StringView("imagesrcset") || name == StringView("imagesizes")) {
            if (name == StringView("media")) {
                if (Sheet* sheet = sheetFor(element))
                    sheet->media = parseMedia(dom::attribute(element, "media"));
                if (isConnected(dom::asNode(element)))
                    preloadLink(element);
            } else if (isConnected(dom::asNode(element))) {
                preloadLink(element);
                addLinkedSheet(element);
                preloadModule(element);
                followLinkHints(element);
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

static bool affectsFormStructure(dom::Node* node)
{
    return (formStateElement(node) && !ownsOnlyItsFormState(node)) || formStateContainer(node->parent);
}

static bool controlStateAffectsGeometry(dom::Node* node)
{
    if (!node || !dom::isElement(node) || !dom::isHtml(dom::asElement(node)))
        return true;
    dom::Element* element = dom::asElement(node);
    if (dom::tagId(element) == LXB_TAG_INPUT) {
        const StringView type = dom::attribute(element, "type").trimmedAsciiWhitespace();
        if (type.equalsIgnoringAsciiCase("checkbox") || type.equalsIgnoringAsciiCase("radio"))
            return false;
    }
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (box && (box->kind != layout::BoxKind::Replaced || box->computed().rare().fieldSizing == css::Keyword::Content))
        return true;
    if (dom::tagId(element) == LXB_TAG_TEXTAREA)
        return false;
    if (dom::tagId(element) != LXB_TAG_INPUT)
        return true;
    const StringView type = dom::attribute(element, "type").trimmedAsciiWhitespace();
    static const char* const sizedByValue[] = { "submit", "reset", "button", "image" };
    for (const char* candidate : sizedByValue) {
        if (type.equalsIgnoringAsciiCase(StringView::fromCString(candidate)))
            return true;
    }
    return false;
}

static bool attributeAffectsBoxes(dom::Node* node, StringView name, const style::StyleResolver& resolver)
{
    if (!node || !dom::isElement(node) || !dom::isHtml(dom::asElement(node)))
        return true;
    if (!name.startsWith("data-") && !name.startsWith("aria-") && name != StringView("role") && name != StringView("title")
        && name != StringView("tabindex") && name != StringView("id"))
        return true;
    return resolver.hasGeneratedBoxes(dom::asElement(node));
}

static dom::Element* ownerSelect(dom::Element* element)
{
    if (!dom::isHtml(element) || dom::tagId(element) != LXB_TAG_OPTION)
        return nullptr;
    for (dom::Node* ancestor = dom::asNode(element)->parent; ancestor && dom::isElement(ancestor); ancestor = ancestor->parent) {
        dom::Element* candidate = dom::asElement(ancestor);
        if (dom::isHtml(candidate) && dom::tagId(candidate) == LXB_TAG_SELECT)
            return dom::hasAttribute(candidate, "form") ? nullptr : candidate;
    }
    return nullptr;
}

static bool hostsOnlyEmptyShadowRoot(dom::Element* element)
{
    const dom::Node* root = dom::shadowRoot(element);
    return root && !root->first_child && !dom::asNode(element)->first_child;
}

bool Content::invalidateLocalMutation(dom::Node* node)
{
    if (!node || !dom::isElement(node))
        return false;
    dom::Element* element = dom::asElement(node);
    if (hostsOnlyEmptyShadowRoot(element)) {
        m_document.noteLayoutChange(node);
        m_resolver.invalidateElement(element);
        return true;
    }
    dom::Element* select = m_resolver.rules().hasFormStateSelectors() ? nullptr : ownerSelect(element);
    if (!select)
        return false;
    m_document.noteLayoutChange(node);
    m_resolver.invalidateFormControl(select);
    return true;
}

void Content::scriptSheetsChanged()
{
    m_scriptChangesUnrendered = true;
    m_refreshImages = true;
    if (!m_windowLoaded)
        scheduleScriptTask();
    styleChanged();
    if (hasLayout())
        invalidate(kScriptInvalidationDelay);
}

void Content::invalidateMutationStyle(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change)
{
    using script::Mutation;
    switch (mutation) {
    case Mutation::Document:
        if (!change && invalidateLocalMutation(node))
            break;
        m_document.invalidateLayoutTree();
        m_resolver.invalidateAll("document");
        platform::trace::event("dom.document_mutation", m_traceNavigation, "tag=%u attribute=%.*s", node && dom::isElement(node) ? static_cast<unsigned>(dom::tagId(dom::asElement(node))) : 0,
            change ? static_cast<int>(change->name.length()) : 0, change ? change->name.data() : "");
        break;
    case Mutation::FormControl:
        m_document.noteLayoutChange(node);
        m_resolver.invalidateFormControl(dom::asElement(node));
        break;
    case Mutation::CustomState:
        m_resolver.invalidateCustomState(dom::asElement(node));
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
    m_scriptChangesUnrendered = true;
    m_document.noteLayoutChange(node);
    if (affectsFormStructure(node))
        m_resolver.invalidateAll("form");
    else
        m_resolver.invalidateRemoval(node);
    m_sheetPlacementStale = true;
    treeChanged();
}

void Content::refreshFieldText(dom::Element* element)
{
    if (!isHtmlElement(element, LXB_TAG_TEXTAREA) || m_document.layoutTreeInvalid())
        return;
    if (!m_layout.updateFieldText(element)) {
        m_document.noteLayoutChange(dom::asNode(element));
        m_needsLayout = true;
        return;
    }
    const auto* data = dom::data(element);
    float x = data->scrollX, y = data->scrollY;
    clampScrollPosition(static_cast<const layout::Box*>(data->box), x, y);
    applyElementScroll(element, x, y);
}

static u32 textAreaOffsetAt(const layout::BlockBox& lines, PlanePoint point)
{
    const auto* content = lines.inlineContent;
    const auto* text = lines.firstChild && lines.firstChild->kind == layout::BoxKind::Text ? layout::asText(lines.firstChild) : nullptr;
    if (!content || !text || !text->offsetRunCount)
        return 0;
    u32 offset = 0, end = 0;
    float nearestLine = INFINITY, nearestText = INFINITY;
    bool chosen = false, wrapped = false;
    for (usize index = 0; index < content->fragments.size(); ++index) {
        const auto& fragment = content->fragments[index];
        if (fragment.type == layout::FragmentType::Line) {
            const auto* next = index + 1 < content->fragments.size() ? &content->fragments[index + 1] : nullptr;
            const bool blank = !next || next->type == layout::FragmentType::Line;
            const float top = fragment.y.toFloat();
            const float distance = fmaxf(0, fmaxf(top - point.y, point.y - top - fragment.height.toFloat()));
            chosen = distance < nearestLine;
            if (blank)
                end = index ? end + 1 : 0;
            if (chosen) {
                nearestLine = distance;
                nearestText = INFINITY;
                offset = end;
            }
        } else if (fragment.type == layout::FragmentType::Text) {
            const float left = fragment.x.toFloat();
            const float distance = fmaxf(0, fmaxf(left - point.x, point.x - left - fragment.width.toFloat()));
            end = fragment.end;
            wrapped = end < content->text.size() && content->text[end] != '\n';
            if (chosen && distance < nearestText) {
                nearestText = distance;
                offset = textOffsetAt(*content, *text, fragment, point);
                if (wrapped && offset == sourceTextOffset(*content, *text, end) && offset)
                    --offset;
            }
        }
    }
    return offset;
}

void Content::scriptPlaceFieldCaret(dom::Element* element, float x, float y)
{
    if (element == m_focusedControl || !dom::isTextControl(element) || !isConnected(dom::asNode(element)))
        return;
    ensureLayout();
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    PlaneTransform inverse;
    if (!box || !layout::LayoutEngine::absoluteTransform(*box, m_scrollX, m_scrollY).inverse(inverse))
        return;
    auto point = inverse.map(x + m_scrollX, y + m_scrollY);
    point.x -= (box->border.left + box->padding.left).toFloat();
    point.y -= (box->border.top + box->padding.top).toFloat();
    u32 offset = 0;
    if (layout::holdsFieldText(*box))
        offset = textAreaOffsetAt(*layout::asBlock(box->firstChild), { point.x + data->scrollX, point.y + data->scrollY });
    else if (layout::isTextField(*box))
        offset = layout::fieldOffsetAt(*box, point.x, m_layout.context());
    else
        return;
    dom::setFormControlSelection(m_document, element, offset, offset);
}

void Content::describeField(dom::Element* element, const layout::Box& box, TextInputState& state)
{
    auto& context = m_layout.context();
    const auto& style = box.computed();
    const text::Font* primary = context.primaryFont(style);
    if (!primary)
        return;
    state.lineHeight = layout::lineHeightOf(style, static_cast<i32>(primary->metrics().lineSpacing)).toFloat();
    state.letterSpacing = style.text().letterSpacing.isFixed() ? style.text().letterSpacing.value() : 0;
    const auto align = style.text().textAlign;
    const bool rtl = style.rightToLeft();
    if (align == css::Keyword::Center)
        state.alignment = TextInputAlignment::Center;
    else if (align == css::Keyword::Right || (align == css::Keyword::Start && rtl) || (align == css::Keyword::End && !rtl))
        state.alignment = TextInputAlignment::Right;
    state.scrollY = dom::data(element)->scrollY;
    const auto& database = context.fontContext().database();
    const StringView name = database.postscriptName(primary->face());
    state.fontName.append(name.data(), name.length());
    const auto* content = layout::holdsFieldText(box) ? layout::asBlock(box.firstChild)->inlineContent : nullptr;
    const float textHeight = primary->metrics().roundedAscent + primary->metrics().roundedDescent;
    state.baseline = floorf((state.lineHeight - textHeight) / 2) + primary->metrics().roundedAscent;
    if (!content)
        return;
    struct Fallback {
        const text::FontFace* face;
        Vector<u32> blocks;
    };
    Vector<Fallback> fallbacks;
    bool measured = false;
    for (const auto& fragment : content->fragments) {
        if (fragment.type == layout::FragmentType::Line && !measured) {
            state.baseline = fragment.baseline.toFloat();
            measured = true;
        }
        if (!fragment.shape)
            continue;
        for (const text::ShapedRun& run : fragment.shape->runs) {
            const text::FontFace* face = &run.font->face();
            if (face == &primary->face())
                continue;
            Fallback* fallback = nullptr;
            for (Fallback& known : fallbacks)
                fallback = known.face == face ? &known : fallback;
            if (!fallback) {
                fallback = &fallbacks.emplace();
                fallback->face = face;
            }
            for (u32 index = run.start; index < run.end; ++index) {
                const u32 unit = content->text[index];
                const bool pair = (unit & 0xfc00) == 0xd800 && index + 1 < run.end;
                const u32 code = pair ? 0x10000 + ((unit - 0xd800) << 10) + (content->text[index + 1] - 0xdc00) : unit;
                index += pair;
                const u32 block = code < 0x100 ? code : code & ~0xffu;
                bool listed = false;
                for (const u32 known : fallback->blocks)
                    listed = listed || known == block;
                if (!listed)
                    fallback->blocks.push(block);
            }
        }
    }
    for (const Fallback& fallback : fallbacks) {
        const StringView other = database.postscriptName(*fallback.face);
        if (other.isEmpty())
            continue;
        if (!state.fallbackFonts.isEmpty())
            state.fallbackFonts.push('\n');
        state.fallbackFonts.append(other.data(), other.length());
        char separator = ' ';
        for (const u32 block : fallback.blocks) {
            char range[32];
            const int length = block < 0x100 ? snprintf(range, sizeof(range), "%cU+%X", separator, block)
                : snprintf(range, sizeof(range), "%cU+%X-%X", separator, block, block + 0xff);
            state.fallbackFonts.append(range, static_cast<usize>(length));
            separator = ',';
        }
    }
}

void Content::revealFieldCaret(dom::Element* element, u32 caret)
{
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    layout::LayoutUnit top, bottom;
    if (!box || !m_layout.fieldCaret(element, caret, top, bottom))
        return;
    float x = data->scrollX, y = data->scrollY;
    y = fminf(y, top.toFloat());
    y = fmaxf(y, bottom.toFloat() - box->contentHeight().toFloat());
    clampScrollPosition(box, x, y);
    applyElementScroll(element, x, y);
}

void Content::scriptMutated(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change)
{
    if (mutation == script::Mutation::CustomState && !m_resolver.tracksCustomState())
        return;
    m_scriptChangesUnrendered = true;
    invalidateSvgPaint(node);
    refreshXmlSheets();
    if (m_baseStale || (m_baseElement && !isConnected(dom::asNode(m_baseElement))))
        refreshBase();
    m_document.pruneTopLayer();
    pruneFrames();
    m_refreshImages = true;
    if (!m_windowLoaded)
        scheduleScriptTask();
    if (m_focusedControl && !isConnected(dom::asNode(m_focusedControl)))
        scriptFocus(m_focusedControl, false, false);
    else if (m_focusedControl && node == dom::asNode(m_focusedControl))
        scheduleTextInput();
    else
        m_textInputStale = m_textInputStale || m_focusedControl != nullptr;
    const auto& rules = m_resolver.rules();
    const bool restylesInPlace = !rules.hasAuthorPseudoRules(css::PseudoElement::Marker) && !rules.hasAuthorPseudoRules(css::PseudoElement::Backdrop);
    if (restylesInPlace && m_layout.root()
        && ((mutation == script::Mutation::FormControl && !controlStateAffectsGeometry(node))
            || (mutation == script::Mutation::Attribute && change && !attributeAffectsBoxes(node, change->name, m_resolver)))) {
        if (mutation == script::Mutation::FormControl) {
            m_resolver.invalidateFormControl(dom::asElement(node));
            refreshFieldText(dom::asElement(node));
        } else {
            m_resolver.invalidateAttribute(dom::asElement(node), change->name);
        }
        if (const auto* data = dom::data(dom::asElement(node)); data && data->box)
            invalidatePaint(dom::asElement(node));
        m_needsPaint = true;
        elementStyleChanged();
        if (hasLayout())
            invalidate(kScriptInvalidationDelay);
        return;
    }
    invalidateMutationStyle(node, mutation, change);
    if (mutation == script::Mutation::InlineStyle || mutation == script::Mutation::CustomState || (mutation == script::Mutation::ClassAttribute && restylesInPlace)) {
        if (node && node->ns == LXB_NS_SVG)
            m_paintCache.noteSvgMutation();
        elementStyleChanged();
    } else {
        m_styleInputsDirty |= mutation == script::Mutation::Document || m_kind == ContentKind::Xml || bearsSheet(node);
        m_sheetPlacementStale |= mutation == script::Mutation::Children;
        treeChanged();
    }
    if (hasLayout())
        invalidate(kScriptInvalidationDelay);
}

static const layout::InlineContent* inlineContentAround(const layout::Box& box, const layout::Box*& block)
{
    block = box.parent;
    while (block && !(layout::hasBlockContainerStorage(block->kind) && block->childrenInline()))
        block = block->parent;
    return block ? layout::asBlock(block)->inlineContent : nullptr;
}

static PlaneRect layoutRect(const layout::Box& box, float scrollX, float scrollY)
{
    PlaneRect rect { 0, 0, box.width.toFloat(), box.height.toFloat() };
    const layout::Box* origin = &box;
    if (box.kind == layout::BoxKind::Inline || box.kind == layout::BoxKind::LineBreak) {
        rect = {};
        const auto* content = inlineContentAround(box, origin);
        if (!content)
            return rect;
        bool found = false;
        float left = 0, top = 0, right = 0, bottom = 0;
        for (const auto& item : content->fragments) {
            if (item.type != layout::FragmentType::InlineBox || item.box != &box)
                continue;
            const float x = item.x.toFloat(), y = item.y.toFloat();
            if (!found) {
                rect.x = left = right = x;
                rect.y = top = bottom = y;
                found = true;
            }
            left = fminf(left, x);
            top = fminf(top, y);
            right = fmaxf(right, x + item.width.toFloat());
            bottom = fmaxf(bottom, y + item.height.toFloat());
        }
        rect.width = right - left;
        rect.height = bottom - top;
    }
    for (; origin; origin = origin->parent) {
        if (origin->kind == layout::BoxKind::Inline)
            continue;
        layout::LayoutUnit x = origin->x, y = origin->y;
        if (origin->has(layout::kBoxSticky))
            layout::LayoutEngine::stickyOffset(*origin, scrollX, scrollY, x, y);
        rect.x += x.toFloat();
        rect.y += y.toFloat();
    }
    return rect;
}

static bool visibleFromTree(dom::Node* node, dom::Node* candidate)
{
    dom::Node* target = dom::treeRoot(candidate);
    for (dom::Node* root = dom::treeRoot(node); root;) {
        if (root == target)
            return true;
        auto* host = dom::shadowHost(root);
        root = host ? dom::treeRoot(dom::asNode(host)) : nullptr;
    }
    return false;
}

const layout::Box* Content::offsetParentBox(const layout::Box& box) const
{
    const bool positioned = box.isOutOfFlow() || box.has(layout::kBoxRelative | layout::kBoxSticky);
    if (box.node == dom::asNode(m_document.documentElement()) || layout::isViewportFixed(box)
        || (dom::isElement(box.node) && isHtmlElement(dom::asElement(box.node), LXB_TAG_BODY)))
        return nullptr;
    for (const layout::Box* ancestor = box.parent; ancestor; ancestor = ancestor->parent) {
        if (!ancestor->node || ancestor->has(layout::kBoxAnonymous | layout::kBoxGenerated) || !dom::isElement(ancestor->node)
            || !visibleFromTree(box.node, ancestor->node))
            continue;
        auto* element = dom::asElement(ancestor->node);
        if (layout::establishesTransformContext(*ancestor) || (!box.has(layout::kBoxFixed) && ancestor->has(layout::kBoxPositionedContainer))
            || isHtmlElement(element, LXB_TAG_BODY)
            || (!positioned && (isHtmlElement(element, LXB_TAG_TD) || isHtmlElement(element, LXB_TAG_TH) || isHtmlElement(element, LXB_TAG_TABLE))))
            return ancestor;
    }
    return nullptr;
}

dom::Element* Content::scriptOffsetParent(dom::Element* element)
{
    if (!isConnected(dom::asNode(element)))
        return nullptr;
    ensureLayout();
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    const auto* parent = box ? offsetParentBox(*box) : nullptr;
    return parent ? dom::asElement(parent->node) : nullptr;
}

float Content::offsetMetric(dom::Element* element, const layout::Box& box, u32 metric) const
{
    const auto rect = layoutRect(box, m_scrollX, m_scrollY);
    if (metric == 8)
        return rect.width;
    if (metric == 9)
        return rect.height;
    const bool horizontal = metric == 6 || metric == 10;
    float value = horizontal ? rect.x : rect.y;
    if (metric > 9)
        return value;
    if (isHtmlElement(element, LXB_TAG_BODY))
        return 0;
    const auto* parent = offsetParentBox(box);
    if (!parent)
        return element == m_document.documentElement() ? 0 : value;
    const bool body = isHtmlElement(dom::asElement(parent->node), LXB_TAG_BODY);
    if (body && !parent->has(layout::kBoxPositionedContainer))
        return value;
    const auto origin = layoutRect(*parent, m_scrollX, m_scrollY);
    value -= horizontal ? origin.x : origin.y;
    if (!body && parent->kind != layout::BoxKind::Inline)
        value -= (horizontal ? parent->border.left : parent->border.top).toFloat();
    return value;
}

float Content::scriptElementMetric(dom::Element* element, u32 metric)
{
    if (metric > 11 || !isConnected(dom::asNode(element)))
        return 0;
    ensureLayout();
    const dom::ElementData* data = dom::data(element);
    const layout::Box* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (metric > 5)
        return box ? offsetMetric(element, *box, metric) : 0;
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
            return shownViewportHeight();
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
    if (x && layout::isTextField(*box))
        clampScrollPosition(box, x, y);
}

PlanePoint Content::scriptElementScrollTo(dom::Element* element, float x, float y, script::ScrollBehavior behavior, bool directed)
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
        scriptScrollTo(isfinite(x) ? x : 0, isfinite(y) ? y : 0, behavior, directed);
        return { x, y };
    }
    if (root)
        return {};
    clampScrollPosition(box, x, y);
    snapScroll(element, x, y, directed);
    if (!scheduleSmoothScroll(element, data->scrollX, data->scrollY, x, y, behavior) && (data->scrollX != x || data->scrollY != y)) {
        applyElementScroll(element, x, y);
        queueScrollEnd(element);
    }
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

static float alignmentDistance(script::ScrollAlignment mode, float start, float end, float edgeStart, float edgeEnd)
{
    using script::ScrollAlignment;
    if (mode == ScrollAlignment::CenterIfNeeded)
        mode = end <= edgeStart || start >= edgeEnd ? ScrollAlignment::Center : ScrollAlignment::Nearest;
    if (mode == ScrollAlignment::Start)
        return start - edgeStart;
    if (mode == ScrollAlignment::End)
        return end - edgeEnd;
    if (mode == ScrollAlignment::Center)
        return (start + end - edgeStart - edgeEnd) / 2;
    if ((start >= edgeStart && end <= edgeEnd) || (start < edgeStart && end > edgeEnd))
        return 0;
    const bool larger = end - start > edgeEnd - edgeStart;
    return (start < edgeStart) != larger ? start - edgeStart : end - edgeEnd;
}

static script::ScrollAlignment physicalAlignment(const style::ComputedStyle& style, const script::RevealOptions& options, bool horizontal)
{
    using script::ScrollAlignment;
    const auto mode = style.text().writingMode;
    const bool vertical = mode != css::Keyword::HorizontalTb;
    const bool blockAxis = horizontal == vertical;
    const bool reverse = blockAxis ? horizontal && (mode == css::Keyword::VerticalRl || mode == css::Keyword::SidewaysRl)
        : (style.text().direction == css::Keyword::Rtl) != (!horizontal && mode == css::Keyword::SidewaysLr);
    const auto alignment = blockAxis ? options.block : options.inlineAxis;
    if (!reverse || (alignment != ScrollAlignment::Start && alignment != ScrollAlignment::End))
        return alignment;
    return alignment == ScrollAlignment::Start ? ScrollAlignment::End : ScrollAlignment::Start;
}

static PlanePoint revealDistance(const style::ComputedStyle& style, const PlaneRect& rect, const PlaneRect& margin, const PlaneRect& port, const script::RevealOptions& options)
{
    const PlaneRect target { rect.x + margin.x, rect.y + margin.y, rect.width + margin.width, rect.height + margin.height };
    const auto& rare = style.rare();
    const auto padding = [](const style::Length& length, float basis) {
        return layout::isAutoSize(length) ? 0 : layout::resolveLength(length, layout::LayoutUnit::fromFloat(basis)).toFloat();
    };
    return {
        alignmentDistance(physicalAlignment(style, options, true), target.x, target.x + target.width,
            port.x + padding(rare.scrollPaddingLeft, port.width), port.x + port.width - padding(rare.scrollPaddingRight, port.width)),
        alignmentDistance(physicalAlignment(style, options, false), target.y, target.y + target.height,
            port.y + padding(rare.scrollPaddingTop, port.height), port.y + port.height - padding(rare.scrollPaddingBottom, port.height)),
    };
}

void Content::revealRect(const layout::Box& start, PlaneRect rect, const PlaneRect& margin, const script::RevealOptions& options)
{
    const auto scrolls = [](css::Keyword value) { return value != css::Keyword::Visible && value != css::Keyword::Clip; };
    Vector<dom::Element*> scrollers;
    bool fixed = false;
    for (const layout::Box* box = &start;;) {
        fixed = layout::isViewportFixed(*box);
        const auto* next = fixed ? nullptr : box->isOutOfFlow() ? layout::containingBlockFor(*box) : box->parent;
        if (!next || next->kind == layout::BoxKind::Viewport)
            break;
        box = next;
        const auto& overflow = box->computed().box();
        if (box->has(layout::kBoxClipsOverflow) && (scrolls(overflow.overflowX) || scrolls(overflow.overflowY)) && dom::isElement(box->node))
            scrollers.push(dom::asElement(box->node));
    }
    for (dom::Element* element : scrollers) {
        PlaneRect target = rect;
        if (!scriptScrollPortRect(element, target, true))
            continue;
        const auto* current = static_cast<const layout::Box*>(dom::data(element)->box);
        if (!current)
            continue;
        const auto& overflow = current->computed().box();
        const bool horizontal = scrolls(overflow.overflowX), vertical = scrolls(overflow.overflowY);
        const PlaneRect port { current->border.left.toFloat(), current->border.top.toFloat(),
            (current->width - current->border.horizontal()).toFloat(), (current->height - current->border.vertical()).toFloat() };
        const auto distance = revealDistance(current->computed(), target, margin, port, options);
        const auto* data = dom::data(element);
        const float previousX = data->scrollX, previousY = data->scrollY;
        const float x = horizontal ? distance.x : 0, y = vertical ? distance.y : 0;
        if (x || y) {
            const auto position = scriptElementScrollTo(element, roundf(previousX + x), roundf(previousY + y), options.behavior);
            target.x -= position.x - previousX;
            target.y -= position.y - previousY;
        }
        if (options.nearestContainer)
            return;
        const float left = fmaxf(port.x, target.x), top = fmaxf(port.y, target.y);
        const float right = fminf(port.x + port.width, target.x + target.width), bottom = fminf(port.y + port.height, target.y + target.height);
        if (right > left && bottom > top)
            target = { left, top, right - left, bottom - top };
        if (scriptScrollPortRect(element, target, false))
            rect = target;
    }
    if (fixed)
        return;
    const auto* root = m_document.documentElement();
    const auto* data = root ? dom::data(root) : nullptr;
    const auto* style = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    if (!style)
        return;
    const auto environment = mediaEnvironment();
    const auto distance = revealDistance(*style, rect, margin, { 0, 0, environment.viewportWidth, environment.viewportHeight }, options);
    const float previousX = m_scrollX, previousY = m_scrollY;
    const float x = fmaxf(0, fminf(contentWidth() - environment.viewportWidth, roundf(previousX + distance.x)));
    const float y = fmaxf(0, fminf(contentHeight() - environment.viewportHeight, roundf(previousY + distance.y)));
    if (distance.x || distance.y)
        scriptScrollTo(distance.x ? x : previousX, distance.y ? y : previousY, options.behavior);
    if (options.nearestContainer || !options.parentFrames || !m_embedder || (!options.foreignFrames && !m_embedder->sharesOrigin(*this)))
        return;
    PlaneTransform toParent;
    if (!frameToParent(toParent))
        return;
    const auto* frame = m_embedder->findFrame(m_frameId);
    const auto* owner = frame ? dom::data(frame->element()) : nullptr;
    if (!owner || !owner->box)
        return;
    if (distance.x)
        rect.x -= x - previousX;
    if (distance.y)
        rect.y -= y - previousY;
    m_embedder->revealRect(*static_cast<const layout::Box*>(owner->box), toParent.bounds(rect.x, rect.y, rect.width, rect.height), margin, options);
}

bool Content::scriptReveal(dom::Element* element, const script::RevealOptions& options)
{
    if (!isConnected(dom::asNode(element)))
        return false;
    float values[4];
    const bool measured = scriptElementRect(element, values);
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    const auto* scope = box ? box : svgLayoutRoot(element);
    if (!scope)
        return false;
    PlaneRect rect;
    if (measured)
        rect = { values[0], values[1], values[2], values[3] };
    else
        rect = layoutRect(*scope, m_scrollX, m_scrollY);
    rect.x -= m_scrollX;
    rect.y -= m_scrollY;
    PlaneRect margin {};
    if (box) {
        const auto& rare = box->computed().rare();
        const auto length = [](const style::Length& value) { return layout::resolveLength(value, layout::LayoutUnit()).toFloat(); };
        const float left = length(rare.scrollMarginLeft), top = length(rare.scrollMarginTop);
        margin = { -left, -top, left + length(rare.scrollMarginRight), top + length(rare.scrollMarginBottom) };
    }
    revealRect(*scope, rect, margin, options);
    return true;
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
        m_layout.invalidateStickyPaint();
    m_needsPaint = true;
    m_scrollNeedsPaint = true;
    m_frameGeometryChanged = true;
    if (m_resolver.hasRestingAnimations())
        scheduleAnimationTick();
    queueScrollEvent(element);
    resumeLazyImages();
    invalidate(kScriptInvalidationDelay);
}

dom::Element* Content::scriptElementAt(float x, float y)
{
    float width = layoutViewportWidth();
    float height = shownViewportHeight();
    if (!(x >= 0 && y >= 0 && x < width && y < height))
        return nullptr;
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    paint::HitResult hit;
    if (!m_layout.root() || !paint::hitTest(*m_layout.root(), x + m_scrollX, y + m_scrollY, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg))
        return m_document.documentElement();
    dom::Node* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    return node ? dom::asElement(node) : m_document.documentElement();
}

void Content::scriptElementsAt(float x, float y, Vector<dom::Element*>& elements)
{
    float width = layoutViewportWidth();
    float height = shownViewportHeight();
    if (!(x >= 0 && y >= 0 && x < width && y < height))
        return;
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    if (!m_layout.root())
        return;
    Vector<dom::Node*> nodes;
    paint::hitTestAll(*m_layout.root(), x + m_scrollX, y + m_scrollY, nodes, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg);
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
            if (paint::inlineSvgBounds(root, element, frame->contentWidth().toFloat(), frame->contentHeight().toFloat(), transform, bounds, m_resolver, m_layout.context(), &m_paintCache.svg))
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

    const layout::Box* block = nullptr;
    const auto* content = inlineContentAround(*box, block);
    if (!content)
        return;
    float x, y;
    layout::LayoutEngine::scrollOffset(*block, x, y);
    layout::LayoutUnit stickyX, stickyY;
    layout::LayoutEngine::inlineStickyOffset(box, m_scrollX, m_scrollY, stickyX, stickyY);
    const auto transform = layout::LayoutEngine::absoluteTransform(*block, m_scrollX, m_scrollY)
        * PlaneTransform::translation(stickyX.toFloat() - x, stickyY.toFloat() - y);
    for (const auto& item : content->fragments) {
        if (item.type == layout::FragmentType::Line && item.box) {
            const layout::Box* ancestor = item.box->parent;
            while (ancestor && ancestor != box && ancestor != block)
                ancestor = ancestor->parent;
            if (ancestor != box)
                continue;
        } else if (item.type != layout::FragmentType::InlineBox || item.box != box) {
            continue;
        }
        const auto fragment = transform.bounds(item.x.toFloat(), item.y.toFloat(), item.width.toFloat(), item.height.toFloat());
        append(fragment);
    }
}

bool Content::scriptSvgTransform(dom::Element* element, PlaneTransform& transform)
{
    if (!isConnected(dom::asNode(element)))
        return false;
    sampleIndependentAnimations(element);
    ensureLayout();
    const auto* frame = svgFrame(element);
    PlaneTransform user;
    if (!frame || !paint::inlineSvgUserTransform(dom::asElement(frame->node), element, frame->contentWidth().toFloat(),
            frame->contentHeight().toFloat(), user, m_resolver, m_layout.context(), &m_paintCache.svg))
        return false;
    transform = PlaneTransform::translation(-m_scrollX, -m_scrollY)
        * layout::LayoutEngine::absoluteTransform(*frame, m_scrollX, m_scrollY)
        * PlaneTransform::translation((frame->border.left + frame->padding.left).toFloat(),
            (frame->border.top + frame->padding.top).toFloat())
        * user;
    return true;
}

bool Content::scriptSvgBounds(dom::Element* element, PlaneRect& bounds)
{
    if (!isConnected(dom::asNode(element)))
        return false;
    sampleIndependentAnimations(element);
    ensureLayout();
    const auto* frame = svgFrame(element);
    return frame && paint::inlineSvgObjectBounds(dom::asElement(frame->node), element, frame->contentWidth().toFloat(),
        frame->contentHeight().toFloat(), bounds, m_resolver, m_layout.context(), &m_paintCache.svg, this);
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
    offset = sourceTextOffset(*content, *target, targetOffset);
    return target->node;
}

dom::Node* Content::scriptCaretAt(float x, float y, u32& offset)
{
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    const auto* root = m_layout.root();
    paint::HitResult hit {};
    if (!root || !paint::hitTest(*m_layout.root(), x + m_scrollX, y + m_scrollY, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg)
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
        offset = textOffsetAt(*content, *box, fragment, point);
        return box->node;
    }
    return nullptr;
}

dom::Node* Content::scriptCaretPosition(float x, float y, u32& offset)
{
    const float viewportWidth = layoutViewportWidth();
    const float viewportHeight = shownViewportHeight();
    if (!(x >= 0 && y >= 0 && x < viewportWidth && y < viewportHeight))
        return nullptr;
    sampleIndependentAnimations(nullptr);
    ensureLayout();
    paint::HitResult hit {};
    if (!m_layout.root() || !paint::hitTest(*m_layout.root(), x + m_scrollX, y + m_scrollY, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg)
        || !hit.box)
        return nullptr;

    const auto indivisible = [](const layout::Box& box) {
        return box.node && dom::isElement(box.node)
            && (box.kind == layout::BoxKind::Replaced || dom::isFormControl(dom::asElement(box.node)));
    };
    const layout::Box* enclosing = nullptr;
    for (const layout::Box* ancestor = hit.box; ancestor; ancestor = ancestor->parent) {
        if (indivisible(*ancestor))
            enclosing = ancestor;
    }
    if (enclosing && enclosing->node->parent) {
        const auto bounds = layout::LayoutEngine::absoluteTransform(*enclosing, m_scrollX, m_scrollY)
            .bounds(0, 0, enclosing->width.toFloat(), enclosing->height.toFloat());
        offset = x + m_scrollX > bounds.x + bounds.width / 2 ? 1 : 0;
        for (const auto* sibling = enclosing->node->prev; sibling; sibling = sibling->prev)
            ++offset;
        return enclosing->node->parent;
    }

    const layout::Box* text = hit.box->kind == layout::BoxKind::Text && !hit.box->has(layout::kBoxGenerated) ? hit.box : nullptr;
    const layout::Box* scope = hit.box;
    while (scope->parent && (scope->kind == layout::BoxKind::Text || scope->kind == layout::BoxKind::Inline || scope->kind == layout::BoxKind::LineBreak))
        scope = scope->parent;
    const layout::InlineContent* nearestContent = nullptr;
    const layout::FragmentItem* nearestFragment = nullptr;
    PlanePoint nearestPoint {};
    float nearestLine = INFINITY, nearestInline = INFINITY;
    const auto consider = [&](const layout::Box& block) {
        const auto* content = layout::hasBlockContainerStorage(block.kind) && block.childrenInline()
            ? layout::asBlock(&block)->inlineContent : nullptr;
        if (!content)
            return;
        float scrollX, scrollY;
        layout::LayoutEngine::scrollOffset(block, scrollX, scrollY);
        PlaneTransform inverse;
        if (!(layout::LayoutEngine::absoluteTransform(block, m_scrollX, m_scrollY)
                * PlaneTransform::translation(-scrollX, -scrollY)).inverse(inverse))
            return;
        const auto origin = inverse.map(x + m_scrollX, y + m_scrollY);
        for (const auto& fragment : content->fragments) {
            if (fragment.type != layout::FragmentType::Text || !fragment.box || (text && fragment.box != text)
                || fragment.box->kind != layout::BoxKind::Text || !fragment.box->node || fragment.box->has(layout::kBoxGenerated)
                || !layout::asText(fragment.box)->offsetRunCount
                || fragment.box->computed().text().visibility == style::Keyword::Hidden
                || fragment.box->computed().text().visibility == style::Keyword::Collapse)
                continue;
            layout::LayoutUnit stickyX, stickyY;
            layout::LayoutEngine::inlineStickyOffset(fragment.box->parent, m_scrollX, m_scrollY, stickyX, stickyY);
            const PlanePoint point { origin.x - stickyX.toFloat(), origin.y - stickyY.toFloat() };
            const float left = fragment.x.toFloat(), top = fragment.y.toFloat();
            const float horizontal = fmaxf(0, fmaxf(left - point.x, point.x - left - fragment.width.toFloat()));
            const float vertical = fmaxf(0, fmaxf(top - point.y, point.y - top - fragment.height.toFloat()));
            const float line = content->vertical ? horizontal : vertical;
            const float inlineDistance = content->vertical ? vertical : horizontal;
            if (line > nearestLine || (line == nearestLine && inlineDistance >= nearestInline))
                continue;
            nearestContent = content;
            nearestFragment = &fragment;
            nearestPoint = point;
            nearestLine = line;
            nearestInline = inlineDistance;
        }
    };
    for (const layout::Box* box = scope; box;) {
        const bool divisible = !indivisible(*box);
        if (divisible)
            consider(*box);
        if (divisible && box->firstChild) {
            box = box->firstChild;
            continue;
        }
        while (box != scope && !box->next)
            box = box->parent;
        box = box == scope ? nullptr : box->next;
    }
    if (nearestFragment) {
        const auto* box = layout::asText(nearestFragment->box);
        offset = textOffsetAt(*nearestContent, *box, *nearestFragment, nearestPoint);
        return box->node;
    }

    auto* container = hit.node;
    while (container && !dom::isElement(container))
        container = container->parent;
    offset = 0;
    return container;
}

void Content::scriptSelection(dom::Node* first, u32 firstOffset, dom::Node* last, u32 lastOffset)
{
    m_pageSelection = { { first, firstOffset }, { last, lastOffset } };
    m_paintCache.clear();
    m_needsPaint = true;
    invalidate(kInvalidationDelay);
}

static u16 foldSearchUnit(u32 unit)
{
    if (unit == 0xa0 || isAsciiWhitespace(static_cast<char>(unit < 0x80 ? unit : 0)))
        return ' ';
    const u32 lower = unit >= 0xd800 && unit < 0xe000 ? unit : text::toLower(unit);
    return static_cast<u16>(lower > 0xffff ? unit : lower);
}

void Content::foldSearchText(StringView text, Vector<u16, Pool::Layout>& folded)
{
    decodeUtf8ToUtf16(reinterpret_cast<const u8*>(text.data()), text.length(), folded);
    for (u16& unit : folded)
        unit = foldSearchUnit(unit);
}

void Content::frameContents(Vector<Content*, Pool::Dom>& contents) const
{
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            contents.push(child);
    }
}

void Content::findText(const Vector<u16, Pool::Layout>& text, Vector<TextMatch, Pool::Layout>& matches)
{
    ensureLayout();
    if (const layout::Box* root = m_layout.root(); root && !text.isEmpty())
        findTextIn(*root, text, matches);
}

void Content::findTextIn(const layout::Box& box, const Vector<u16, Pool::Layout>& text, Vector<TextMatch, Pool::Layout>& matches)
{
    if (dom::isElement(box.node)) {
        Frame* frame = m_frames.isEmpty() ? nullptr : frameFor(dom::asElement(box.node));
        if (Content* child = frame ? frame->current(false) : nullptr) {
            if (shown(box))
                child->findText(text, matches);
            return;
        }
    }
    const auto* content = layout::hasBlockContainerStorage(box.kind) && box.childrenInline() ? layout::asBlock(&box)->inlineContent : nullptr;
    if (!content) {
        for (const layout::Box* child = box.firstChild; child; child = child->next)
            findTextIn(*child, text, matches);
        return;
    }
    const auto textBoxAt = [&](u32 offset) -> const layout::TextBox* {
        usize first = 0, last = content->items.size();
        while (first < last) {
            const usize middle = first + (last - first) / 2;
            if (content->items[middle].end <= offset)
                first = middle + 1;
            else
                last = middle;
        }
        if (first == content->items.size() || content->items[first].type != layout::InlineItemType::Text)
            return nullptr;
        const auto* textBox = layout::asText(content->items[first].box);
        return textBox->node && textBox->node->type == LXB_DOM_NODE_TYPE_TEXT && textBox->offsetRunCount
                && shown(*textBox)
            ? textBox
            : nullptr;
    };
    const usize length = text.size();
    u32 position = 0;
    const auto searchUntil = [&](u32 limit) {
        for (; position < limit && position + length <= content->text.size(); ++position) {
            usize matched = 0;
            while (matched < length && foldSearchUnit(content->text[position + matched]) == text[matched])
                ++matched;
            if (matched != length)
                continue;
            const u32 end = position + static_cast<u32>(length);
            const auto* first = textBoxAt(position);
            const auto* last = textBoxAt(end - 1);
            if (!first || !last)
                continue;
            matches.push({ this, { { first->node, sourceTextOffset(*content, *first, position) }, { last->node, sourceTextOffset(*content, *last, end) } } });
            position = end - 1;
        }
    };
    for (const auto& item : content->items) {
        if (item.type != layout::InlineItemType::Atomic && item.type != layout::InlineItemType::Floating
            && item.type != layout::InlineItemType::OutOfFlow && item.type != layout::InlineItemType::BlockInInline)
            continue;
        searchUntil(item.start);
        if (item.box)
            findTextIn(*item.box, text, matches);
    }
    searchUntil(static_cast<u32>(content->text.size()));
}

bool Content::textMatchRect(const paint::TextSelection& range, PlaneRect& rect)
{
    Vector<float, Pool::Script> rects;
    scriptTextRects(range.start.node, range.start.offset, range.end.node == range.start.node ? range.end.offset : ~0u, rects);
    if (rects.isEmpty())
        return false;
    rect = { rects[0] - m_scrollX, rects[1] - m_scrollY, rects[2], rects[3] };
    return true;
}

void Content::showTextMatch(const paint::TextSelection& range)
{
    m_textMatch = range;
    m_textMatch.found = true;
    m_paintCache.clear();
    m_needsPaint = true;
    invalidate(kInvalidationDelay);
    PlaneRect rect;
    const auto* box = static_cast<const layout::Box*>(range.start.node->user);
    if (!box || !textMatchRect(range, rect))
        return;
    script::RevealOptions options;
    options.block = options.inlineAxis = script::ScrollAlignment::CenterIfNeeded;
    options.behavior = script::ScrollBehavior::Instant;
    options.foreignFrames = true;
    revealRect(*box, rect, {}, options);
}

void Content::clearTextMatch()
{
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->clearTextMatch();
    }
    if (!m_textMatch.start.node)
        return;
    m_textMatch = {};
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
    adoptFrameViewport();
    float width = layoutViewportWidth();
    metrics.width = width;
    metrics.height = shownViewportHeight();
    metrics.pixelRatio = m_screen.pixelRatio > 0 ? m_screen.pixelRatio : 1;
    metrics.screenWidth = m_screen.width;
    metrics.screenHeight = m_screen.height;
    metrics.orientation = static_cast<u8>(m_screen.orientation.type);
    metrics.orientationAngle = m_screen.orientation.angle;
}

void Content::scriptVisualViewport(script::VisualViewport& viewport)
{
    viewport = m_visualViewport;
    if (viewport.scale > 0)
        return;
    script::ViewportMetrics metrics {};
    scriptViewport(metrics);
    viewport = { 1, metrics.width, metrics.height };
}

bool Content::scriptMatchMedia(StringView query)
{
    StringView trimmed = query.trimmedAsciiWhitespace();
    if (trimmed.isEmpty())
        return true;
    adoptFrameViewport();
    Arena arena(Pool::Style, 1024);
    css::TokenList tokens;
    css::tokenize(trimmed, arena, tokens);
    const css::MediaQueryList* list = css::parseMediaQueryList(tokens, trimmed, css::TokenRange { 0, static_cast<u32>(tokens.size()) }, arena);
    return !list || css::evaluateMediaQueryList(list, mediaEnvironment());
}

void Content::scriptNavigate(const net::Url& url, bool replace)
{
    auto request = navigationRequest(url, {}, false);
    request.replace = replace;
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

bool Content::scriptPushState(const net::Url* url, bool replace, Vector<u8>&& state)
{
    if (url) {
        const bool network = m_url.scheme() == "http" || m_url.scheme() == "https";
        if (network ? !net::isSameOrigin(m_url, *url) || m_url.username() != url->username() || m_url.password() != url->password()
                    : m_url.withoutFragment() != url->withoutFragment())
            return false;
    }
    if (m_unloaded)
        return true;
    auto record = m_history;
    if (!replace) {
        record = nextHistory(m_url);
    }
    record->state = move(state);
    if (!replace)
        m_client.contentAddHistory(*this, record, false);
    setHistory(record);
    if (url)
        replaceUrl(url->clone());
    m_client.contentHistoryChanged(*this);
    return true;
}

void Content::scriptAncestorOrigins(Vector<char>& output) const
{
    for (const Content* ancestor = m_embedder; ancestor; ancestor = ancestor->m_embedder) {
        Vector<char, Pool::Network> origin;
        if (!ancestor->m_opaqueOrigin)
            net::serializeOrigin(ancestor->scriptOriginUrl(), origin);
        const StringView text = ancestor->m_opaqueOrigin ? StringView("null") : StringView(origin.data(), origin.size());
        output.append(text.data(), text.length());
        output.push('\n');
    }
}

bool Content::scriptManualScrollRestoration(const bool* value)
{
    if (value)
        m_history->manualScrollRestoration = *value;
    return m_history->manualScrollRestoration;
}

void Content::navigateToFragment(const net::Url& url, bool replace)
{
    const bool hashChanged = url.hash() != m_url.hash();
    if (hashChanged)
        m_hashChanges.push({ m_url.clone(), url.clone() });
    auto record = nextHistory(url);
    m_client.contentAddHistory(*this, record, replace || url.href() == m_url.href());
    setHistory(record);
    replaceUrl(url.clone());
    m_client.contentHistoryChanged(*this);
    if (hashChanged && !m_hashChangeTimer.isValid())
        m_hashChangeTimer = m_network.loop.schedule(0, &hashChangeFired, this);
    if (m_script)
        m_script->dispatchWindowEvent("popstate");
    m_followsFragment = false;
    const StringView hash = m_url.hash();
    const StringView fragment = hash.startsWith("#") ? hash.substring(1) : hash;
    scrollToFragment(fragment, false);
    if (m_script)
        m_script->focusElement(fragmentElement(fragment));
}

void Content::hashChangeFired(void* opaque)
{
    Content& content = *static_cast<Content*>(opaque);
    if (content.m_runtime && content.m_runtime->isRunning()) {
        content.m_hashChangeTimer = content.m_network.loop.schedule(1, &hashChangeFired, &content);
        return;
    }
    content.m_hashChangeTimer = net::TimerId();
    const auto changes = move(content.m_hashChanges);
    for (const auto& change : changes) {
        if (!content.m_unloaded)
            content.dispatchHashChange(change);
    }
}

void Content::dispatchHashChange(const HashChange& change)
{
    if (m_script)
        m_script->dispatchHashChange(change.from.href(), change.to.href());
}

void Content::saveHistoryScroll()
{
    m_history->scrollX = m_scrollX;
    m_history->scrollY = m_scrollY;
    m_history->title.clear();
    m_history->title.append(m_title.data(), m_title.size());
}

void Content::showHistory(const Ref<HistoryRecord>& record)
{
    const auto target = record;
    const HashChange change { m_url.clone(), target->url.clone() };
    const float x = target->scrollX;
    const float y = target->scrollY;
    setHistory(target);
    replaceUrl(target->url.clone());
    m_client.contentHistoryChanged(*this);
    if (m_script)
        m_script->dispatchWindowEvent("popstate");
    if (!target->manualScrollRestoration && m_history.get() == target.get()) {
        ensureLayout();
        if (hasLayout())
            applyViewportScroll(x, y);
    }
    if (change.from.hash() != change.to.hash())
        dispatchHashChange(change);
}

void Content::saveFrameScroll(const Vector<Ref<HistoryRecord>>& records)
{
    for (const auto& record : records) {
        Frame* frame = findFrame(record->frameId);
        Content* child = frame ? frame->current(false) : nullptr;
        if (child && child->m_history.get() == record.get())
            child->saveHistoryScroll();
    }
}

void Content::traverseFrames(const Vector<Ref<HistoryRecord>>& records)
{
    for (const auto& record : records) {
        if (Frame* frame = findFrame(record->frameId))
            frame->showRecord(record);
    }
}

void Content::scriptStop()
{
    m_client.contentCancelNavigation(*this);
    m_network.loop.cancel(m_javascriptTimer);
    m_javascriptTimer = net::TimerId();
    m_javascriptUrls.clear();
    Vector<u32, Pool::Dom> children;
    for (const Frame* frame : m_frames)
        children.push(frame->id());
    for (u32 id : children) {
        for (Frame* frame : m_frames) {
            if (frame->id() == id) {
                frame->stop();
                break;
            }
        }
    }
    while (!m_scriptLoads.isEmpty())
        destroyScriptLoad(m_scriptLoads.last());
    cancelPrefetches();
    if (!m_windowLoaded) {
        m_stopped = true;
        m_replacedNetworkMarkup = true;
        m_contentLoaded = true;
        m_windowLoaded = true;
        if (m_script)
            m_script->dispatchWindowEvent("matterhorn:stopped");
    }
    if (!m_parsed && m_streamingScripts) {
        m_scriptCreatedParser = false;
        m_document.discardInput();
        if (!m_parserScriptDepth)
            scheduleScriptTask();
    }
    m_client.contentStopped(*this);
}

u32 Content::scriptCanvasTextState(dom::Element* element, script::TextDirection direction, bool& rightToLeft)
{
    if (isConnected(dom::asNode(element)))
        ensureLayout();
    const auto* data = direction == script::TextDirection::Inherited ? dom::data(element) : nullptr;
    const auto* style = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    rightToLeft = direction == script::TextDirection::RightToLeft || (style && style->text().direction == css::Keyword::Rtl);
    return m_fontGeneration;
}

bool Content::scriptCanvasText(dom::Element* element, StringView font, StringView value, bool rightToLeft, bool draw, float strokeWidth, bool serializeFont, script::CanvasText& output)
{
    if (serializeFont && isConnected(dom::asNode(element)))
        ensureLayout();
    const auto* data = dom::data(element);
    const auto* elementStyle = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    style::StyleRef resolved = serializeFont ? m_resolver.resolveCanvasFont(font, elementStyle) : m_resolver.serializedCanvasFont(font);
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

    output.rtl = rightToLeft;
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

u64 Content::updateAnimationFrameTime()
{
    const u64 refresh = m_network.loop.refreshTime();
    m_animationFrameTime = fmax(m_animationFrameTime, refresh / 1000.0);
    return refresh;
}

u64 Content::scriptRenderingTick()
{
    const u64 refresh = updateAnimationFrameTime();
    const bool sampled = !m_needsStyleUpdate && m_resolver.animationFrameTime() >= m_animationFrameTime;
    if (!sampled && m_resolver.nextAnimationTime(m_animationFrameTime) <= m_animationFrameTime) {
        m_network.loop.cancel(m_cssAnimationTimer);
        m_cssAnimationTimer = {};
        elementStyleChanged();
    } else {
        m_resolver.updateAnimationTime(m_animationFrameTime);
    }
    m_samplingAnimationFrame = true;
    ensureLayout();
    m_samplingAnimationFrame = false;
    m_frameTree->layoutLoadedFrames();
    return refresh;
}

void Content::layoutLoadedFrames()
{
    if (!m_visible || !hasLayout())
        return;
    for (Frame* frame : m_frames) {
        Content* child = frame->current(false);
        const auto* data = dom::data(frame->element());
        if (!child || !child->m_windowLoaded || !data || !data->box)
            continue;
        if (child->hasLayout())
            child->adoptFrameViewport();
        else
            child->ensureLayout();
        child->layoutLoadedFrames();
    }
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
    if (m_resolver.hasAnimationTargets())
        m_resolver.removedAnimationSubtree(node);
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
        const u64 deadline = m_network.loop.nextRefresh(m_visible ? 0 : kHiddenRenderingInterval);
        if (!m_frozen && (!m_cssAnimationTimer.isValid() || m_cssAnimationDeadline > deadline)) {
            m_network.loop.cancel(m_cssAnimationTimer);
            m_cssAnimationDeadline = deadline;
            m_cssAnimationTimer = m_network.loop.scheduleFrame(deadline, &cssAnimationTick, this);
        }
        if (m_resolver.hasAnimationEvents())
            scheduleScriptTask();
    }
    return true;
}

static void appendPixels(Vector<char>& output, float value)
{
    style::appendCssNumber(output, value);
    output.append("px", 2);
}

static bool usedInset(const layout::Box& box, css::PropertyId side, float viewportHeight, layout::LayoutUnit& value)
{
    const bool sticky = box.has(layout::kBoxSticky), relative = box.has(layout::kBoxRelative) || sticky;
    if (!relative && !box.isOutOfFlow())
        return false;
    const auto& surround = box.computed().surround();
    const bool horizontal = side == css::PropertyId::Left || side == css::PropertyId::Right;
    const bool leading = side == css::PropertyId::Left || side == css::PropertyId::Top;
    const style::Length& start = horizontal ? surround.left : surround.top;
    const style::Length& end = horizontal ? surround.right : surround.bottom;
    const style::Length& own = leading ? start : end;
    const style::Length& opposite = leading ? end : start;
    const layout::Box* container = relative ? box.parent : layout::containingBlockFor(box);
    while (relative && container && container->kind == layout::BoxKind::Inline)
        container = container->parent;
    if (!container)
        return false;
    const layout::LayoutUnit width = relative ? container->contentWidth() : container->width - container->border.horizontal();
    const layout::LayoutUnit height = relative ? container->contentHeight()
        : container->kind == layout::BoxKind::Viewport ? layout::LayoutUnit::fromFloat(viewportHeight)
        : container->height - container->border.vertical();
    const layout::LayoutUnit basis = horizontal ? width : height;
    if (!layout::isAutoSize(own)) {
        value = layout::resolveLength(own, basis);
        return true;
    }
    if (sticky)
        return false;
    if (relative) {
        value = layout::isAutoSize(opposite) ? layout::LayoutUnit() : -layout::resolveLength(opposite, basis);
        return true;
    }
    layout::LayoutUnit offset = horizontal ? box.x - box.margin.left : box.y - box.margin.top;
    for (const layout::Box* parent = box.parent; parent && parent != container; parent = parent->parent)
        offset += horizontal ? parent->x : parent->y;
    offset -= horizontal ? container->border.left : container->border.top;
    value = leading ? offset : basis - offset - (horizontal ? box.marginBoxWidth() : box.marginBoxHeight());
    return true;
}

static bool appendOrigin(const style::TreeRef& origin, float width, float height, Vector<char>& output)
{
    const css::Value* value = origin.get();
    const bool listed = value && value->kind == css::ValueKind::List;
    if (value && !listed)
        return false;
    const auto resolve = [](const css::Value& item, float basis) {
        if (item.kind == css::ValueKind::Calc)
            return style::evaluateCalcNode(static_cast<const css::CalcValue*>(item.pointer)->root, basis);
        return item.unit == css::Unit::Percent ? item.number * basis / 100 : item.number;
    };
    appendPixels(output, listed ? resolve(value->items()[0], width) : width / 2);
    output.push(' ');
    appendPixels(output, listed ? resolve(value->items()[1], height) : height / 2);
    const float depth = listed && value->count > 2 ? resolve(value->items()[2], 0) : 0;
    if (depth) {
        output.push(' ');
        appendPixels(output, depth);
    }
    return true;
}

bool Content::usedShorthand(dom::Element* element, css::PropertyId shorthand, StringView pseudo, Vector<char>& output)
{
    constexpr u32 kMaximumLonghands = 24;
    const auto& info = css::shorthandInfo(shorthand);
    if (!info.longhandCount || info.longhandCount > kMaximumLonghands)
        return false;
    Vector<char> texts[kMaximumLonghands];
    StringView values[kMaximumLonghands];
    for (u32 index = 0; index < info.longhandCount; ++index) {
        if (!scriptComputedStyle(element, css::propertyName(css::kShorthandLonghands[info.longhandOffset + index]), pseudo, texts[index]))
            return false;
        values[index] = StringView(texts[index].data(), texts[index].size());
    }
    return css::serializeShorthand(shorthand, values, StringView(), output);
}

bool Content::scriptRenderedText(dom::Element* element, Vector<u16, Pool::Layout>& output)
{
    if (!isConnected(dom::asNode(element)))
        return false;
    ensureLayout();
    if (!isBeingRendered(element))
        return false;
    output = renderedText(element);
    return true;
}

u8 Content::scriptRegisterProperty(StringView name, StringView syntax, bool inherits, const StringView* initial)
{
    const auto result = m_resolver.registerProperty(name, syntax, inherits, initial);
    if (result == style::StyleResolver::Registration::Accepted)
        styleChanged();
    return static_cast<u8>(result);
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
        case css::PropertyId::Margin:
        case css::PropertyId::Padding:
        case css::PropertyId::Inset:
        case css::PropertyId::Left:
        case css::PropertyId::Right:
        case css::PropertyId::Top:
        case css::PropertyId::Bottom:
        case css::PropertyId::MinWidth:
        case css::PropertyId::MinHeight:
        case css::PropertyId::TransformOrigin:
        case css::PropertyId::PerspectiveOrigin:
        case css::PropertyId::GridTemplateColumns:
        case css::PropertyId::GridTemplateRows:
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
        const css::PseudoElement type = pseudo.startsWith("::") ? css::pseudoElementForName(pseudo.substring(2)) : css::PseudoElement::None;
        if (type == css::PseudoElement::None)
            return false;
        pseudoStyle = m_resolver.resolvePseudoElement(element, type, *computed);
        if (!pseudoStyle)
            pseudoStyle = layout::BoxBuilder(m_resolver, m_layout.context()).anonymousStyle(*computed, css::Keyword::Inline);
        computed = pseudoStyle.get();
    }
    if (property.startsWith("--")) {
        const style::TreeRef* value = computed->customProperty(m_atoms.intern(property));
        if (value && value->get())
            style::serializeCssValue(*value->get(), output);
        else if (const css::PropertyRule* registration = m_resolver.registeredProperty(m_atoms.intern(property)))
            output.append(registration->initial.data(), registration->initial.length());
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
                        root->contentHeight().toFloat(), output, m_resolver, m_layout.context(), &m_paintCache.svg))
                    return true;
            }
        }
    }
    if (id == css::PropertyId::Margin || id == css::PropertyId::Padding || id == css::PropertyId::Inset)
        return usedShorthand(element, id, pseudo, output);
    if (id == css::PropertyId::MinWidth || id == css::PropertyId::MinHeight) {
        const auto& limit = id == css::PropertyId::MinWidth ? computed->box().minWidth : computed->box().minHeight;
        const bool item = box && box->parent && (box->parent->kind == layout::BoxKind::Flex || box->parent->kind == layout::BoxKind::Grid) && !box->isOutOfFlow();
        if (layout::isAutoSize(limit) && !item) {
            output.append("0px", 3);
            return true;
        }
    }
    if (box && (id == css::PropertyId::GridTemplateColumns || id == css::PropertyId::GridTemplateRows)
        && layout::serializeGridTracks(*box, id == css::PropertyId::GridTemplateColumns, output))
        return true;
    if (box && (id == css::PropertyId::TransformOrigin || id == css::PropertyId::PerspectiveOrigin)) {
        const auto& visual = computed->visual();
        const bool inlineBox = box->kind == layout::BoxKind::Inline;
        if (appendOrigin(id == css::PropertyId::TransformOrigin ? visual.transformOrigin : visual.perspectiveOrigin,
                inlineBox ? 0 : box->width.toFloat(), inlineBox ? 0 : box->height.toFloat(), output))
            return true;
    }
    if (box && (id == css::PropertyId::Left || id == css::PropertyId::Right || id == css::PropertyId::Top || id == css::PropertyId::Bottom)) {
        layout::LayoutUnit value;
        if (usedInset(*box, id, box->has(layout::kBoxFixed) ? shownViewportHeight() : mediaEnvironment().viewportHeight, value)) {
            appendPixels(output, value.toFloat());
            return true;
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
            appendPixels(output, value.toFloat());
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
    if (!m_frozen && !m_scrollAnimationTimer.isValid())
        m_scrollAnimationTimer = m_network.loop.scheduleFrame(m_network.loop.nextRefresh(), &scrollAnimationTick, this);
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
            content.queueScrollEnd(element);
            content.m_scrollAnimations.remove(index);
        } else {
            ++index;
        }
    }
    if (!content.m_scrollAnimations.isEmpty())
        content.m_scrollAnimationTimer = content.m_network.loop.scheduleFrame(content.m_network.loop.nextRefresh(), &scrollAnimationTick, &content);
}

void Content::scriptScrollTo(float x, float y, script::ScrollBehavior behavior, bool directed)
{
    ensureLayout();
    const auto environment = mediaEnvironment();
    x = isfinite(x) ? fmaxf(0, fminf(contentWidth() - environment.viewportWidth, x)) : 0;
    y = isfinite(y) ? fmaxf(0, fminf(contentHeight() - environment.viewportHeight, y)) : 0;
    snapScroll(nullptr, x, y, directed);
    if (!scheduleSmoothScroll(nullptr, m_scrollX, m_scrollY, x, y, behavior) && (x != m_scrollX || y != m_scrollY)) {
        applyViewportScroll(x, y);
        queueScrollEnd(nullptr);
    }
}

void Content::applyViewportScroll(float x, float y)
{
    float viewportWidth = layoutViewportWidth();
    float viewportHeight = shownViewportHeight();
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
        if ((deferred && *deferred) || (!isConnected(dom::asNode(element)) && shouldLazyLoad(element) && !chooseImageSource(element).url.isEmpty())) {
            metrics = { 0, 0, script::ImageState::Loading, StringView() };
            return true;
        }
        return false;
    }
    const float density = imageDensity(element);
    metrics.width = picture->hasInfo() ? static_cast<u32>(lroundf(picture->info().width / density)) : 0;
    metrics.height = picture->hasInfo() ? static_cast<u32>(lroundf(picture->info().height / density)) : 0;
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
    for (const LinkPrefetch* prefetch : m_prefetches) {
        if (prefetch->element == element)
            return true;
    }
    if (linksPreload([&](dom::Element* link) { return link == element; }))
        return true;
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
    if (!root || !paint::hitTest(*root, input.clientX + m_scrollX, input.clientY + m_scrollY, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg))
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
            destination = contextInTree(entry.frameId, false);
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
        auto* owner = contextInTree(batch.frameId, false);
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
            auto* owner = contextInTree(route.frameId, false);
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
            panElement(element, x, y);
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
    bool holdsX, holdsY;
    viewportHolds(holdsX, holdsY);
    const auto moved = [](float position, float distance, float limit, bool holds, float held, float room) {
        const float minimum = holds ? fminf(position, held) : 0;
        const float maximum = holds ? fmaxf(position, held + fmaxf(0, room)) : limit;
        return fmaxf(minimum, fminf(position + distance, maximum));
    };
    const bool zoomed = !m_embedder && m_visualViewport.scale > 0;
    const float nextX = moved(m_scrollX, dx, contentWidth() - environment.viewportWidth, holdsX, m_heldX, zoomed ? environment.viewportWidth - m_visualViewport.width : 0);
    const float nextY = moved(m_scrollY, dy, contentHeight() - environment.viewportHeight, holdsY, m_heldY, zoomed ? environment.viewportHeight - m_visualViewport.height : 0);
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

Content* Content::touchScrollOwner(const GestureScrollTarget& target)
{
    auto* owner = target.moved ? m_frameTree->contextInTree(target.frameId, false) : nullptr;
    if (!owner || owner->m_touchEpoch != target.epoch || (target.element && !owner->isConnected(dom::asNode(target.element))))
        return nullptr;
    return owner;
}

void Content::endTouchScroll(const GestureScrollTarget& target)
{
    auto* owner = touchScrollOwner(target);
    if (owner && !owner->settleScroll(target.element, 0, 0))
        owner->queueScrollEnd(target.element);
}

bool Content::delegatePan(const TouchInput& point, float slop)
{
    const auto& pan = m_touchPan;
    const bool scrollsChildFrame = pan.scroller.frameId && pan.scroller.frameId != m_frameId;
    if (this != m_frameTree || scrollsChildFrame)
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
    ensureLayout();
    const auto* data = dom::data(target.element);
    if (!data || !data->box)
        return;
    clampScrollPosition(static_cast<const layout::Box*>(data->box), x, y);
    m_applyingPannedScroll = true;
    panElement(target.element, x, y);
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
        viewportHolds(m_touchMap->holdsX, m_touchMap->holdsY);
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
    const float damping = expf(-elapsed / kMomentumDuration);
    const float dx = momentum.x * kMomentumDuration * (1 - damping), dy = momentum.y * kMomentumDuration * (1 - damping);
    if (hypotf(momentum.x, momentum.y) < 0.02f || (elapsed > 0 && !content.panTouch(momentum.target, dx, dy, momentum.scroller))) {
        content.stopTouchMomentum();
        return;
    }
    momentum.x *= damping;
    momentum.y *= damping;
    momentum.timer = content.m_network.loop.scheduleFrame(content.m_network.loop.nextRefresh(), &touchMomentum, &content);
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
                const auto permits = [&](bool horizontal) {
                    for (const auto& restriction : pan.restrictions) {
                        const auto start = restriction.local.map(pan.startX, pan.startY);
                        const auto current = restriction.local.map(horizontal ? point.clientX : pan.startX, horizontal ? pan.startY : point.clientY);
                        const float localX = start.x - current.x, localY = start.y - current.y;
                        const u8 direction = fabsf(localX) > fabsf(localY) ? (localX >= 0 ? kTouchLeft : kTouchRight)
                            : (localY >= 0 ? kTouchUp : kTouchDown);
                        if (!(restriction.directions & direction))
                            return false;
                    }
                    return true;
                };
                const bool horizontal = pansHorizontally(totalX, totalY);
                const bool leans = !horizontal && fabsf(totalX) > fabsf(totalY);
                bool permitted = permits(horizontal);
                if (permitted || (leans && permits(true))) {
                    const float fraction = 1 - kTouchSlop / distance;
                    dx = totalX * fraction;
                    dy = totalY * fraction;
                    if (permitted)
                        pan.scrolling = panTouch(pan.target, horizontal ? dx : 0, horizontal ? 0 : dy, pan.scroller);
                    const bool turned = !pan.scrolling && leans && permits(true) && panTouch(pan.target, dx, 0, pan.scroller);
                    pan.scrolling = pan.scrolling || turned;
                    pan.directions &= horizontal || turned ? kTouchHorizontal : kTouchVertical;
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
                if (phase == TouchPhase::End && !m_script && !pan.blocked && !pan.scrolling
                    && hypotf(pan.screenStartX - contacts[i].screenX, pan.screenStartY - contacts[i].screenY) <= kTouchSlop)
                    followLinkAt(contacts[i].clientX, contacts[i].clientY);
                float velocityX, velocityY;
                const bool estimated = pan.velocity.estimate(contacts[i].timestamp, velocityX, velocityY);
                velocityX = pan.directions & kTouchHorizontal ? fmaxf(-4, fminf(4, velocityX)) : 0;
                velocityY = pan.directions & kTouchVertical ? fmaxf(-4, fminf(4, velocityY)) : 0;
                const bool flung = phase == TouchPhase::End && pan.scrolling && !pan.delegated && !pan.blocked && estimated && hypotf(velocityX, velocityY) > 0.15f;
                auto* owner = flung ? touchScrollOwner(pan.scroller) : nullptr;
                if (!owner || !owner->settleScroll(pan.scroller.element, velocityX * kMomentumDuration, velocityY * kMomentumDuration)) {
                    if (flung)
                        m_touchMomentum = { pan.target, velocityX, velocityY, now, m_network.loop.scheduleFrame(m_network.loop.nextRefresh(), &touchMomentum, this), pan.scroller };
                    else
                        endTouchScroll(pan.scroller);
                }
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
    if (!paint::hitTest(*root, x, y, hit, m_resolver, m_layout.context(), m_scrollX, m_scrollY, &m_paintCache.svg))
        return !m_document.hasModal();
    dom::Node* node = hit.node;
    while (node && !dom::isElement(node))
        node = node->parent;
    if (!node)
        return true;
    dom::Element* target = dom::asElement(node);
    if (Frame* frame = frameFor(target)) {
        float frameX;
        float frameY;
        if (framePoint(*hit.box, x, y, frameX, frameY)) {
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
        const bool elsewhere = m_frameTree->focusedFrame() != this;
        if (dom::Element* element = elsewhere ? m_document.documentElement() : nullptr)
            m_script->controlAction(element, "leaveFrame");
        if (target)
            scriptPlaceFieldCaret(target, x - m_scrollX, y - m_scrollY);
        if (target && !dom::formControlDisabled(target))
            m_script->controlAction(target, "focus");
        else if (m_focusedControl)
            m_script->controlAction(m_focusedControl, "blur");
        if (elsewhere)
            focusFrame();
    }
    m_script->dispatchEvent(node, "mouseup", true, true);
    return m_script->dispatchEvent(node, "click", true, true);
}

void Content::scriptFocus(dom::Element* element, bool focused, bool visible)
{
    const bool requested = scriptHasUserActivation() || m_frameTree->m_keyboardShown;
    if (focused && element == m_focusedControl) {
        if (requested && !m_keyboardRequested) {
            m_keyboardRequested = true;
            publishTextInput();
        }
        focusFrame();
        return;
    }
    if (!focused && element != m_focusedControl)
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
    m_keyboardRequested = focused && requested;
    m_focusValue.clear();
    m_userEdited = false;
    m_textInputRevision = 0;
    m_textInputSession = m_frameTree->takeTextInputSession();
    if (m_focusedControl) {
        for (dom::Element* parent = element; parent; parent = dom::parentElement(parent))
            m_document.ensureData(parent)->state |= dom::kStateFocusWithin;
        m_document.ensureData(element)->state |= visible ? dom::kStateFocus | dom::kStateFocusVisible : dom::kStateFocus;
        dom::formControlValue(element, m_focusValue);
    }
    dom::Element* const affected[] = { previous, m_focusedControl };
    for (dom::Element* control : affected) {
        if (!control)
            continue;
        m_resolver.invalidateFocus(control);
        m_document.noteLayoutChange(dom::asNode(control));
    }
    elementStyleChanged();
    m_needsLayout = true;
    if (hasLayout())
        ensureLayout();
    if (focused)
        publishTextInput();
    else
        scheduleTextInput();
    if (previous && changed && m_script)
        m_script->controlAction(previous, "change");
    if (focused)
        focusFrame();
}

bool Content::rectInPage(dom::Element* element, PlaneRect& rect)
{
    ensureLayout();
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box)
        return false;
    rect = layoutRect(*box, m_scrollX, m_scrollY);
    return placeInRoot(rect);
}

void Content::scriptOpenChoices(dom::Element* element, ChoiceList&& list)
{
    PlaneRect rect;
    if (!isConnected(dom::asNode(element)) || !rectInPage(element, rect))
        return;
    Content* root = m_frameTree;
    if (++root->m_choiceSession == 0)
        ++root->m_choiceSession;
    m_choiceSession = root->m_choiceSession;
    list.documentId = root->m_documentId;
    list.frame = m_frameId;
    list.session = m_choiceSession;
    list.x = rect.x;
    list.y = rect.y;
    list.width = rect.width;
    list.height = rect.height;
    root->m_client.contentChoices(move(list));
}

void Content::finishChoices(u32 frame, u32 session, bool accepted, StringView chosen)
{
    Content* content = contextInTree(frame, false);
    dom::Element* element = content ? content->m_document.documentElement() : nullptr;
    if (element && content->m_script && content->m_choiceSession == session)
        content->m_script->controlAction(element, accepted ? "choose" : "dismissChoices", chosen);
}

void Content::scriptChooseFiles(dom::Element* element, FileRequest&& request)
{
    Content* root = m_frameTree;
    if (++root->m_fileSession == 0)
        ++root->m_fileSession;
    m_fileSession = root->m_fileSession;
    request.documentId = root->m_documentId;
    request.frame = m_frameId;
    request.session = m_fileSession;
    if (PlaneRect rect; isConnected(dom::asNode(element)) && rectInPage(element, rect)) {
        request.x = rect.x;
        request.y = rect.y;
        request.width = rect.width;
        request.height = rect.height;
    }
    root->m_client.contentChooseFiles(move(request));
}

void Content::finishFiles(u32 frame, u32 session, const Vector<ChosenFile>& files)
{
    Content* content = contextInTree(frame, false);
    dom::Element* element = content ? content->m_document.documentElement() : nullptr;
    if (element && content->m_script && content->m_fileSession == session)
        content->m_script->filesChosen(element, files);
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
    root->focusedFrameChanged();
    root->focusedFrame()->publishTextInput();
}

Content* Content::focusedFrame()
{
    return m_focusedFrame ? m_focusedFrame : this;
}

u32 Content::takeTextInputSession()
{
    if (++m_lastTextInputSession == 0)
        ++m_lastTextInputSession;
    return m_lastTextInputSession;
}

bool Content::placeInRoot(PlaneRect& rect)
{
    for (Content* child = this; child->m_embedder; child = child->m_embedder) {
        PlaneTransform toParent;
        if (!child->frameToParent(toParent))
            return false;
        rect = toParent.bounds(rect.x, rect.y, rect.width, rect.height);
    }
    rect.x += m_frameTree->m_scrollX;
    rect.y += m_frameTree->m_scrollY;
    return true;
}

static StringView inheritedInputAttribute(dom::Element* element, StringView name)
{
    if (dom::hasAttribute(element, name))
        return dom::attribute(element, name);
    for (dom::Element* parent = dom::parentElement(element); parent; parent = dom::parentElement(parent)) {
        if (dom::tagId(parent) == LXB_TAG_FORM)
            return dom::attribute(parent, name);
    }
    return {};
}

void Content::publishTextInput()
{
    m_textInputStale = false;
    if (m_frameTree->focusedFrame() != this || (!m_keyboardRequested && !m_frameTree->m_keyboardShown))
        return;
    TextInputState state;
    state.documentId = m_frameTree->m_documentId;
    state.session = m_textInputSession;
    state.revision = m_textInputRevision;
    dom::Element* element = m_keyboardRequested ? m_focusedControl : nullptr;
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
        const StringView hint = dom::attribute(element, "enterkeyhint");
        state.enterKeyHint.append(hint.data(), hint.length());
        const StringView capitalization = inheritedInputAttribute(element, "autocapitalize");
        state.capitalization.append(capitalization.data(), capitalization.length());
        state.corrects = state.multiline && !inheritedInputAttribute(element, "autocorrect").equalsIgnoringAsciiCase("off")
            && !dom::attribute(element, "spellcheck").equalsIgnoringAsciiCase("false");
        const dom::ElementData* data = dom::data(element);
        const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
        layout::BoxGeometry geometry {};
        if (box && layout::LayoutEngine::absoluteGeometry(*box, geometry, m_scrollX, m_scrollY)) {
            state.x = geometry.x.toFloat() + (box->border.left + box->padding.left).toFloat();
            state.y = geometry.y.toFloat() + (box->border.top + box->padding.top).toFloat();
            state.width = box->contentWidth().toFloat();
            state.height = box->contentHeight().toFloat();
            state.fontSize = box->computed().font().fontSize;
            state.wraps = box->computed().text().textWrapMode != css::Keyword::Nowrap;
            describeField(element, *box, state);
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
            if (m_embedder) {
                PlaneRect rect { state.x - m_scrollX, state.y - m_scrollY, state.width, state.height };
                state.active = placeInRoot(rect);
                state.x = rect.x;
                state.y = rect.y;
                state.width = rect.width;
                state.height = rect.height;
            }
            const Content* root = this;
            const layout::Box* placed = box;
            while (placed && root->m_embedder) {
                const auto* frame = root->m_embedder->findFrame(root->m_frameId);
                const dom::ElementData* holder = frame ? dom::data(frame->element()) : nullptr;
                placed = holder ? static_cast<const layout::Box*>(holder->box) : nullptr;
                root = root->m_embedder;
            }
            while (placed && !layout::isViewportFixed(*placed))
                placed = placed->parent;
            if (placed) {
                state.fixed = true;
                state.x -= root->m_scrollX;
                state.y -= root->m_scrollY;
            }
        }
    }
    m_frameTree->m_keyboardShown = state.active;
    m_frameTree->m_client.contentTextInput(*m_frameTree, move(state));
}

void Content::scriptSelectionChanged(dom::Element* element)
{
    if (element == m_focusedControl)
        scheduleTextInput();
}

void Content::scheduleTextInput()
{
    m_textInputStale = true;
    if (!m_textInputTimer.isValid())
        m_textInputTimer = m_network.loop.schedule(0, &textInputDue, this);
}

void Content::textInputDue(void* opaque)
{
    auto& content = *static_cast<Content*>(opaque);
    content.m_textInputTimer = {};
    if (content.m_textInputStale)
        content.publishTextInput();
}

bool Content::acceptsTextInput(dom::Element* element, u32 session) const
{
    return m_script && m_focusedControl == element && session == m_textInputSession && isConnected(dom::asNode(element));
}

static StringView describeInput(Vector<char>& description, StringView inputType, const StringView* text)
{
    description.append(inputType.data(), inputType.length());
    if (text) {
        description.push('\n');
        description.append(text->data(), text->length());
    }
    return StringView(description.data(), description.size());
}

bool Content::replaceControlText(dom::Element* element, u32 start, u32 end, StringView text, StringView inputType, bool describesText)
{
    const u32 session = m_textInputSession;
    if (dom::hasAttribute(element, "readonly") || dom::formControlDisabled(element))
        return false;
    Vector<char> before;
    dom::formControlValue(element, before);
    Vector<char> description;
    const StringView event = describeInput(description, inputType, describesText ? &text : nullptr);
    if (!m_script->controlAction(element, "beforeinput", event) || !acceptsTextInput(element, session))
        return false;
    Vector<char> current;
    dom::formControlValue(element, current);
    const StringView value(current.data(), current.size());
    if (value != StringView(before.data(), before.size()))
        dom::formControlSelection(element, start, end);
    const usize first = textInputOffset(value, start);
    const usize last = max(first, textInputOffset(value, end));
    if (first == last && text.isEmpty())
        return true;
    Vector<char> edited;
    edited.append(value.data(), first);
    edited.append(text.data(), text.length());
    edited.append(value.data() + last, value.length() - last);
    const u32 caret = textInputLength(value.substring(0, first)) + textInputLength(text);
    dom::setFormControlValue(m_document, element, StringView(edited.data(), edited.size()), true);
    dom::setFormControlSelection(m_document, element, caret, caret);
    m_userEdited = true;
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const layout::Box*>(data->box) : nullptr;
    if (!box || box->computed().rare().fieldSizing == css::Keyword::Content) {
        layoutChanged();
        m_needsLayout = m_needsLayout || box;
    } else {
        m_resolver.invalidateFormControl(element);
        refreshFieldText(element);
        elementStyleChanged();
        revealFieldCaret(element, caret);
    }
    invalidatePaint(element);
    m_needsPaint = true;
    invalidate(0);
    m_script->controlAction(element, "input", event);
    return acceptsTextInput(element, session);
}

void Content::pressTextInputKey(dom::Element* element, TextInputKey key)
{
    const u32 session = m_textInputSession;
    const char* const name = key == TextInputKey::Enter ? "Enter" : "Backspace";
    if (m_script->controlAction(element, "keydown", StringView::fromCString(name)) && acceptsTextInput(element, session)) {
        u32 start = 0;
        u32 end = 0;
        dom::formControlSelection(element, start, end);
        if (key == TextInputKey::Backspace) {
            replaceControlText(element, start, end, {}, "deleteContentBackward", false);
        } else if (dom::tagId(element) == LXB_TAG_TEXTAREA) {
            replaceControlText(element, start, end, "\n", "insertLineBreak", false);
        } else if (m_script->controlAction(element, "beforeinput", "insertLineBreak") && acceptsTextInput(element, session)) {
            Vector<char> value;
            dom::formControlValue(element, value);
            const bool edited = m_userEdited && StringView(value.data(), value.size()) != StringView(m_focusValue.data(), m_focusValue.size());
            m_userEdited = false;
            m_focusValue = move(value);
            if (edited)
                m_script->controlAction(element, "change");
            if (acceptsTextInput(element, session))
                m_script->controlAction(element, "submit");
        }
    }
    if (m_script && isConnected(dom::asNode(element)))
        m_script->controlAction(element, "keyup", StringView::fromCString(name));
}

static bool isOneCharacter(StringView text)
{
    return !text.isEmpty() && textInputOffset(text, 1) == text.length();
}

void Content::insertTextInput(dom::Element* element, const TextInputEdit& edit, StringView text)
{
    const u32 session = m_textInputSession;
    u32 start = edit.start;
    u32 end = edit.end;
    u32 selectionStart = 0;
    u32 selectionEnd = 0;
    dom::formControlSelection(element, selectionStart, selectionEnd);
    Vector<char> value;
    dom::formControlValue(element, value);
    if (textInputHash(StringView(value.data(), value.size())) != edit.previousText) {
        const u32 removed = end - start;
        end = selectionEnd;
        start = selectionStart != selectionEnd ? selectionStart : text.isEmpty() ? end - min(end, removed) : end;
    }
    const bool collapsed = selectionStart == selectionEnd;
    const bool replacesSelection = start == selectionStart && end == selectionEnd;
    if (edit.composing) {
        replaceControlText(element, start, end, text, "insertCompositionText", true);
    } else if (text.isEmpty() || (isOneCharacter(text) && replacesSelection)) {
        const StringView key = text.isEmpty() ? StringView("Backspace") : text;
        if (!text.isEmpty() || replacesSelection || (collapsed && end == selectionEnd)) {
            if (m_script->controlAction(element, "keydown", key) && acceptsTextInput(element, session)) {
                if (text.isEmpty())
                    replaceControlText(element, start, end, text, "deleteContentBackward", false);
                else
                    replaceControlText(element, start, end, text, "insertText", true);
            }
            if (m_script && isConnected(dom::asNode(element)))
                m_script->controlAction(element, "keyup", key);
        } else {
            replaceControlText(element, start, end, text, "deleteContent", false);
        }
    } else {
        replaceControlText(element, start, end, text, start == end || replacesSelection ? StringView("insertText") : StringView("insertReplacementText"), true);
    }
}

void Content::editTextInput(const TextInputEdit& edit, StringView text)
{
    if (Content* focused = m_frameTree->focusedFrame(); focused != this) {
        focused->editTextInput(edit, text);
        return;
    }
    dom::Element* element = m_focusedControl;
    if (!element || edit.revision < m_textInputRevision || !acceptsTextInput(element, edit.session))
        return;
    platform::trace::event("input.apply", m_traceNavigation, "doc=%u session=%u revision=%u finish=%d key=%u", m_documentId, edit.session, edit.revision, edit.finish, static_cast<u32>(edit.key));
    m_textInputRevision = edit.revision;
    if (edit.changed || edit.key != TextInputKey::None)
        scriptNotifyUserActivation();
    if (edit.changed) {
        insertTextInput(element, edit, text);
    } else if (edit.key == TextInputKey::None) {
        Vector<char> value;
        dom::formControlValue(element, value);
        u32 start = 0;
        u32 end = 0;
        dom::formControlSelection(element, start, end);
        if (textInputHash(StringView(value.data(), value.size())) == edit.previousText && (edit.selectionStart != start || edit.selectionEnd != end))
            dom::setFormControlSelection(m_document, element, edit.selectionStart, edit.selectionEnd);
    }
    if (edit.key != TextInputKey::None && acceptsTextInput(element, edit.session))
        pressTextInputKey(element, edit.key);
    if (!acceptsTextInput(element, edit.session))
        return;
    if (edit.scrollY >= 0 && isHtmlElement(element, LXB_TAG_TEXTAREA)) {
        ensureLayout();
        const auto* data = dom::data(element);
        float x = data->scrollX, y = edit.scrollY;
        clampScrollPosition(static_cast<const layout::Box*>(data->box), x, y);
        if (data->box)
            applyElementScroll(element, x, y);
    }
    if (edit.finish)
        m_script->controlAction(element, "blur");
    else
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
        if (!content->m_frameTree->contextInTree(content->m_frameId, false))
            continue;
        content->m_script->dispatchEvent(content->m_document.root(), "visibilitychange", true, false);
        content->m_script->dispatchEvent(content->m_document.root(), "webkitvisibilitychange", true, false);
    }
}

bool Content::scriptThrottlesTimers() const
{
    if (m_visible)
        return false;
    for (const MediaPlayer& player : m_mediaPlayers) {
        if (player.playRequested)
            return false;
    }
    return true;
}

bool Content::playsMedia()
{
    for (const MediaPlayer& player : m_mediaPlayers) {
        if (player.playRequested)
            return true;
    }
    for (Frame* frame : m_frames) {
        Content* child = frame->current(false);
        if (child && child->playsMedia())
            return true;
    }
    return false;
}

void Content::restPausedMedia()
{
    for (MediaPlayer& player : m_mediaPlayers) {
        if (player.playRequested || player.resting)
            continue;
        player.resting = true;
        media::setResting(player.backend, true);
    }
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->restPausedMedia();
    }
}

void Content::setFrozen(bool frozen)
{
    if (m_frozen == frozen)
        return;
    m_frozen = frozen;
    if (m_script)
        m_script->setFrozen(frozen);
    if (frozen) {
        stopTouchMomentum();
        net::TimerId* const timers[] = { &m_invalidationTimer, &m_renderingTimer, &m_cssAnimationTimer, &m_scrollAnimationTimer };
        for (net::TimerId* timer : timers) {
            m_network.loop.cancel(*timer);
            *timer = {};
        }
        for (MediaPlayer& player : m_mediaPlayers) {
            countPlaying(player, false);
            media::pause(player.backend);
            media::setResting(player.backend, true);
        }
    } else {
        for (MediaPlayer& player : m_mediaPlayers) {
            countPlaying(player, player.playRequested);
            player.resting = player.resting && !player.playRequested;
            media::setResting(player.backend, player.resting);
            if (player.playRequested)
                media::play(player.backend);
        }
        if (!m_scrollAnimations.isEmpty())
            m_scrollAnimationTimer = m_network.loop.scheduleFrame(m_network.loop.nextRefresh(), &scrollAnimationTick, this);
        scheduleAnimationTick();
        invalidate(0);
    }
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->setFrozen(frozen);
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
    if (m_script)
        m_script->visibilityChanged();
    if (changed && m_script)
        changed->push(this);
    for (Frame* frame : m_frames) {
        if (Content* child = frame->current(false))
            child->updateVisibility(visible, changed);
    }
}

bool Content::isFrameWithoutScrolling() const
{
    const Frame* frame = m_embedder ? m_embedder->findFrame(m_frameId) : nullptr;
    if (!frame)
        return false;
    const StringView scrolling = dom::attribute(frame->element(), "scrolling");
    return scrolling.equalsIgnoringAsciiCase("no") || scrolling.equalsIgnoringAsciiCase("off") || scrolling.equalsIgnoringAsciiCase("noscroll");
}

void Content::viewportHolds(bool& horizontal, bool& vertical)
{
    horizontal = vertical = isFrameWithoutScrolling();
    if (horizontal)
        return;
    dom::Element* source = layout::viewportOverflowSource(m_document.documentElement());
    if (!source)
        return;
    const auto& box = static_cast<const style::ComputedStyle*>(dom::data(source)->style)->box();
    const auto holds = [](css::Keyword overflow) { return overflow == css::Keyword::Hidden || overflow == css::Keyword::Clip; };
    horizontal = holds(box.overflowX);
    vertical = holds(box.overflowY);
}

void Content::acceptScrollPosition(float x, float y)
{
    const float heldX = m_heldX, heldY = m_heldY;
    bool horizontal, vertical;
    viewportHolds(horizontal, vertical);
    setScrollPosition(x, y);
    if (horizontal)
        m_heldX = heldX;
    if (vertical)
        m_heldY = heldY;
}

void Content::setScrollPosition(float x, float y)
{
    m_heldX = x;
    m_heldY = y;
    if (x == m_scrollX && y == m_scrollY)
        return;
    m_scrollX = x;
    m_scrollY = y;
    if (m_embedder)
        m_frameTree->focusedFrame()->scheduleTextInput();
    if (m_resolver.hasRestingAnimations())
        scheduleAnimationTick();
    resumeLazyImages();
    const bool anchored = m_anchorsDetached && !m_embedder;
    if (!anchored && (m_layout.hasStickyContent() || (m_layout.hasFixedContent() && !(m_compositeFixed && m_displayList && m_displayList->hasFixedForeground())))) {
        if (m_embedder || m_layout.hasStickyContent()) {
            if (m_embedder)
                m_paintCache.clear();
            else
                m_layout.invalidateStickyPaint();
            m_needsPaint = true;
            m_scrollNeedsPaint = true;
        } else {
            m_scrollPaintPending = true;
        }
        invalidate(kScriptInvalidationDelay);
    }
    queueScrollEvent(nullptr);
}

void Content::setVisualViewport(float scale, float width, float height)
{
    const script::VisualViewport viewport { scale, width, height };
    if (viewport == m_visualViewport)
        return;
    m_visualViewport = viewport;
    if (!m_script)
        return;
    m_visualViewportResized = true;
    scheduleScriptTask();
}

}
