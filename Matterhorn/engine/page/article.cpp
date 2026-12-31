#include "page/article.h"

#include "page/content.h"

#include <lexbor/dom/interfaces/character_data.h>

#include <stdio.h>

namespace mh::page {

namespace {

using css::Keyword;

constexpr float kMinimumParagraph = 40;
constexpr float kFullParagraph = 60;
constexpr float kLongEntry = 200;
constexpr float kMinimumArticle = 500;
constexpr u32 kMinimumParagraphs = 2;
constexpr float kContainedShare = 0.7f;
constexpr float kSurroundingShare = 0.4f;
constexpr float kLargestCard = 2500;
constexpr float kLargestLinkedShare = 0.6f;
constexpr u32 kManyHeadings = 5;
constexpr float kMinimumSection = 150;
constexpr float kLargestStart = 2000;
constexpr float kLargestStartInScreens = 4;
constexpr float kSmallPicture = 100;
constexpr float kTrackingPicture = 3;
constexpr usize kLongestAuthor = 160;
constexpr usize kLongestDate = 60;
constexpr usize kLongestTitle = 600;
constexpr usize kTitleMatch = 24;
constexpr u32 kLargestSpan = 100;

const style::ComputedStyle* styleOf(dom::Element* element)
{
    const dom::ElementData* data = dom::data(element);
    return data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
}

bool isTag(const dom::Element* element, u32 tag)
{
    return dom::isHtml(element) && dom::tagId(element) == tag;
}

bool isTextNode(const dom::Node* node)
{
    return node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION;
}

StringView textOf(const dom::Node* node)
{
    const auto& data = reinterpret_cast<const lxb_dom_character_data_t*>(node)->data;
    return StringView(reinterpret_cast<const char*>(data.data), data.length);
}

u32 headingLevel(dom::Element* element)
{
    if (!dom::isHtml(element))
        return 0;
    switch (dom::tagId(element)) {
    case LXB_TAG_H1: return 1;
    case LXB_TAG_H2: return 2;
    case LXB_TAG_H3: return 3;
    case LXB_TAG_H4: return 4;
    case LXB_TAG_H5: return 5;
    case LXB_TAG_H6: return 6;
    default: break;
    }
    if (!dom::attribute(element, "role").equalsIgnoringAsciiCase("heading"))
        return 0;
    const StringView level = dom::attribute(element, "aria-level").trimmedAsciiWhitespace();
    return level.length() == 1 && level[0] >= '1' && level[0] <= '6' ? static_cast<u32>(level[0] - '0') : 2;
}

StringView inlineTag(const dom::Element* element)
{
    switch (dom::tagId(element)) {
    case LXB_TAG_ABBR: return "abbr";
    case LXB_TAG_B: return "b";
    case LXB_TAG_BDI: return "bdi";
    case LXB_TAG_CITE: return "cite";
    case LXB_TAG_CODE: return "code";
    case LXB_TAG_DEL: return "del";
    case LXB_TAG_DFN: return "dfn";
    case LXB_TAG_EM: return "em";
    case LXB_TAG_I: return "i";
    case LXB_TAG_INS: return "ins";
    case LXB_TAG_KBD: return "kbd";
    case LXB_TAG_MARK: return "mark";
    case LXB_TAG_Q: return "q";
    case LXB_TAG_S: return "s";
    case LXB_TAG_STRIKE: return "s";
    case LXB_TAG_SAMP: return "samp";
    case LXB_TAG_SMALL: return "small";
    case LXB_TAG_STRONG: return "strong";
    case LXB_TAG_SUB: return "sub";
    case LXB_TAG_SUP: return "sup";
    case LXB_TAG_TT: return "code";
    case LXB_TAG_U: return "u";
    case LXB_TAG_VAR: return "var";
    default: return {};
    }
}

bool isUsuallyInline(const dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    switch (dom::tagId(element)) {
    case LXB_TAG_A:
    case LXB_TAG_BDO:
    case LXB_TAG_BIG:
    case LXB_TAG_BR:
    case LXB_TAG_DATA:
    case LXB_TAG_FONT:
    case LXB_TAG_IMG:
    case LXB_TAG_LABEL:
    case LXB_TAG_PICTURE:
    case LXB_TAG_RUBY:
    case LXB_TAG_SPAN:
    case LXB_TAG_TIME:
    case LXB_TAG_WBR:
        return true;
    default:
        return !inlineTag(element).isEmpty();
    }
}

bool isAlwaysBlock(dom::Element* element)
{
    if (headingLevel(element))
        return true;
    switch (dom::tagId(element)) {
    case LXB_TAG_ARTICLE:
    case LXB_TAG_BLOCKQUOTE:
    case LXB_TAG_DD:
    case LXB_TAG_DL:
    case LXB_TAG_DT:
    case LXB_TAG_FIGCAPTION:
    case LXB_TAG_FIGURE:
    case LXB_TAG_HR:
    case LXB_TAG_LI:
    case LXB_TAG_OL:
    case LXB_TAG_P:
    case LXB_TAG_PRE:
    case LXB_TAG_TABLE:
    case LXB_TAG_TD:
    case LXB_TAG_TH:
    case LXB_TAG_TR:
    case LXB_TAG_UL:
        return true;
    default:
        return false;
    }
}

bool isInline(dom::Element* element)
{
    if (isAlwaysBlock(element))
        return false;
    const auto* style = styleOf(element);
    return style && style->display() == Keyword::Inline ? true : isUsuallyInline(element) && (!style || style->display() != Keyword::Block);
}

template <typename Visit> void visitWords(StringView text, Visit visit)
{
    char word[24];
    usize length = 0;
    for (usize index = 0; index <= text.length(); ++index) {
        const char c = index < text.length() ? asciiToLower(text[index]) : ' ';
        if (isAsciiAlpha(c)) {
            if (length < sizeof(word))
                word[length] = c;
            ++length;
            continue;
        }
        if (length && length <= sizeof(word))
            visit(StringView(word, length));
        length = 0;
    }
}

bool containsWord(StringView text, const StringView* words, usize count)
{
    bool found = false;
    visitWords(text, [&](StringView word) {
        for (usize index = 0; index < count && !found; ++index)
            found = word == words[index];
    });
    return found;
}

template <usize N> bool namedAs(dom::Element* element, const StringView (&words)[N])
{
    return containsWord(dom::attribute(element, "class"), words, N) || containsWord(dom::attribute(element, "id"), words, N);
}

constexpr StringView kSurroundingWords[] = { "ad", "ads", "advert", "advertisement", "banner", "breadcrumb", "breadcrumbs", "cookie", "cookies", "donate", "donation",
    "navbox", "newsletter", "noprint", "pagination", "popup", "promo", "promotion", "rating", "reactions", "recirculation", "recommend", "recommended", "recommendations", "related",
    "share", "sharing", "sidebar", "social", "sponsored", "subscribe", "subscription", "tags", "teaser", "toc", "toolbar", "tooltip", "widget" };
constexpr StringView kCommentWords[] = { "comment", "comments", "disqus", "replies" };
constexpr StringView kAuthorWords[] = { "author", "authors", "byline" };

bool isForScreenReaders(dom::Element* element)
{
    const StringView name = dom::attribute(element, "class");
    static constexpr StringView kChoices[] = { StringView("sr-only"), StringView("visually-hidden"), StringView("visuallyhidden"), StringView("VisuallyHidden"), StringView("screen-reader") };
    for (const StringView part : kChoices) {
        if (name.find(part) != StringView::kNotFound)
            return true;
    }
    return false;
}

bool holdsToken(StringView list, StringView token)
{
    usize start = 0;
    for (usize index = 0; index <= list.length(); ++index) {
        if (index < list.length() && !isAsciiWhitespace(list[index]))
            continue;
        if (list.substring(start, index - start).equalsIgnoringAsciiCase(token))
            return true;
        start = index + 1;
    }
    return false;
}

float readingLength(StringView text)
{
    float length = 0;
    bool space = true;
    for (char c : text) {
        const u8 byte = static_cast<u8>(c);
        if (isAsciiWhitespace(c)) {
            length += space ? 0 : 1;
            space = true;
            continue;
        }
        space = false;
        if (byte < 0x80 || byte >= 0xc0)
            length += byte >= 0xe3 && byte < 0xf0 ? 2 : 1;
    }
    return length;
}

bool holdsDigit(StringView text)
{
    for (char c : text) {
        if (isAsciiDigit(c))
            return true;
    }
    return false;
}

bool isWebAddress(const net::Url& url)
{
    return url.scheme() == "http" || url.scheme() == "https";
}

bool isFollowed(const net::Url& url)
{
    return isWebAddress(url) || url.scheme() == "mailto" || url.scheme() == "tel";
}

bool looksLikePicture(StringView address)
{
    usize end = address.length();
    for (usize index = 0; index < address.length(); ++index) {
        if (isAsciiWhitespace(address[index]) || address[index] == '{' || address[index] == ',')
            return false;
        if ((address[index] == '?' || address[index] == '#') && end == address.length())
            end = index;
    }
    const usize dot = address.substring(0, end).length() < 5 ? StringView::kNotFound : end;
    if (dot == StringView::kNotFound)
        return false;
    static constexpr StringView kChoices[] = { StringView(".jpg"), StringView(".jpeg"), StringView(".png"), StringView(".webp"), StringView(".gif"), StringView(".avif") };
    for (const StringView extension : kChoices) {
        if (end > extension.length() && address.substring(end - extension.length(), extension.length()).equalsIgnoringAsciiCase(extension))
            return true;
    }
    return false;
}

float numberOf(StringView text)
{
    float value = 0;
    text = text.trimmedAsciiWhitespace();
    for (char c : text) {
        if (!isAsciiDigit(c))
            return 0;
        value = value * 10 + static_cast<float>(c - '0');
        if (value > 100000)
            return 0;
    }
    return value;
}

void appendNumber(Vector<char>& output, u32 value)
{
    char digits[12];
    const int length = snprintf(digits, sizeof(digits), "%u", value);
    output.append(digits, static_cast<usize>(length));
}

void assign(Vector<char>& target, StringView text)
{
    target.clear();
    target.append(text.data(), text.length());
}

StringView viewOf(const Vector<char>& text)
{
    return StringView(text.data(), text.size());
}

bool readDay(StringView stamp, Vector<char>& output)
{
    if (stamp.length() < 10 || stamp[4] != '-' || stamp[7] != '-')
        return false;
    static constexpr usize kChoices[] = { 0u, 1u, 2u, 3u, 5u, 6u, 8u, 9u };
    for (const usize index : kChoices) {
        if (!isAsciiDigit(stamp[index]))
            return false;
    }
    output.clear();
    output.append(stamp.data() + 8, 2);
    output.push('.');
    output.append(stamp.data() + 5, 2);
    output.push('.');
    output.append(stamp.data(), 4);
    return true;
}

bool isFrontPage(const net::Url& url)
{
    StringView path = url.pathname();
    if (path.startsWith("/"))
        path = path.substring(1);
    if (path.endsWith("/"))
        path = path.substring(0, path.length() - 1);
    if (path.length() != 0 && path.length() != 2 && path.length() != 5)
        return false;
    for (usize index = 0; index < path.length(); ++index) {
        if (index == 2 ? path[index] != '-' && path[index] != '_' : !isAsciiAlpha(path[index]))
            return false;
    }
    return url.search().length() < 2;
}

StringView withoutSiteName(StringView title)
{
    static constexpr StringView kChoices[] = { StringView(" | "), StringView(" / "), StringView(" — "), StringView(" – "), StringView(" - "), StringView(" :: ") };
    for (const StringView separator : kChoices) {
        usize last = StringView::kNotFound;
        for (usize at = title.find(separator); at != StringView::kNotFound; at = title.find(separator, at + 1))
            last = at;
        if (last != StringView::kNotFound && last >= title.length() / 3)
            return title.substring(0, last);
    }
    return title;
}

}

ArticleParser::ArticleParser(Content& content)
    : m_content(content)
{
}

bool ArticleParser::isRevealed(dom::Element* element) const
{
    if (dom::attribute(element, "hidden").equalsIgnoringAsciiCase("until-found"))
        return true;
    const StringView id = dom::attribute(element, "id");
    if (id.isEmpty())
        return false;
    for (const StringView controlled : m_controlledSections) {
        if (holdsToken(controlled, id))
            return true;
    }
    return false;
}

bool ArticleParser::isSkipped(dom::Element* element) const
{
    if (!dom::isHtml(element))
        return true;
    switch (dom::tagId(element)) {
    case LXB_TAG_ASIDE:
    case LXB_TAG_AUDIO:
    case LXB_TAG_BUTTON:
    case LXB_TAG_CANVAS:
    case LXB_TAG_DIALOG:
    case LXB_TAG_EMBED:
    case LXB_TAG_FOOTER:
    case LXB_TAG_FORM:
    case LXB_TAG_FRAMESET:
    case LXB_TAG_HEAD:
    case LXB_TAG_IFRAME:
    case LXB_TAG_INPUT:
    case LXB_TAG_LINK:
    case LXB_TAG_MENU:
    case LXB_TAG_META:
    case LXB_TAG_NAV:
    case LXB_TAG_NOSCRIPT:
    case LXB_TAG_OBJECT:
    case LXB_TAG_SCRIPT:
    case LXB_TAG_SELECT:
    case LXB_TAG_STYLE:
    case LXB_TAG_TEMPLATE:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_TITLE:
    case LXB_TAG_VIDEO:
        return true;
    default:
        break;
    }
    const StringView role = dom::attribute(element, "role").trimmedAsciiWhitespace();
    static constexpr StringView kChoices[] = { StringView("alert"), StringView("banner"), StringView("complementary"), StringView("contentinfo"), StringView("dialog"),
             StringView("menu"), StringView("navigation"), StringView("search"), StringView("toolbar") };
    for (const StringView outer : kChoices) {
        if (role.equalsIgnoringAsciiCase(outer))
            return true;
    }
    const bool picture = isTag(element, LXB_TAG_IMG);
    if (!picture && dom::attribute(element, "aria-hidden").equalsIgnoringAsciiCase("true"))
        return true;
    if (isForScreenReaders(element))
        return true;
    const auto* style = styleOf(element);
    if (style && style->display() != Keyword::None)
        return style->text().visibility == Keyword::Hidden && !picture;
    for (dom::Node* node = dom::asNode(element); dom::isElement(node); node = dom::shadowIncludingParent(node)) {
        const auto* outer = styleOf(dom::asElement(node));
        if (outer && outer->display() != Keyword::None)
            return true;
        if (isRevealed(dom::asElement(node)))
            return false;
    }
    return true;
}

const ArticleParser::Block* ArticleParser::blockOf(dom::Element* element) const
{
    const u32* index = m_blockIndex.find(element);
    return index ? &m_blocks[*index] : nullptr;
}

bool ArticleParser::isDropped(dom::Element* element) const
{
    const Block* block = blockOf(element);
    return block && block->dropped;
}

void ArticleParser::collectControlledSections()
{
    dom::Node* root = m_content.m_document.root();
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        dom::Element* element = dom::asElement(node);
        if (!dom::attribute(element, "aria-expanded").equalsIgnoringAsciiCase("false"))
            continue;
        if (const StringView controlled = dom::attribute(element, "aria-controls"); !controlled.isEmpty())
            m_controlledSections.push(controlled);
    }
}

void ArticleParser::measure(dom::Element* element, u32 block, bool linked, u32 depth)
{
    if (depth > kMaximumDepth)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (isTextNode(child)) {
            const float length = readingLength(textOf(child));
            m_blocks[block].text += length;
            m_blocks[block].linkedText += linked ? length : 0;
            continue;
        }
        if (!dom::isElement(child))
            continue;
        dom::Element* inner = dom::asElement(child);
        if (isSkipped(inner))
            continue;
        const bool innerLinked = linked || (isTag(inner, LXB_TAG_A) && dom::hasAttribute(inner, "href"));
        if (isInline(inner)) {
            measure(inner, block, innerLinked, depth + 1);
            continue;
        }
        const u32 index = m_blocks.size();
        m_blocks.push(Block { inner, block });
        m_blockIndex.set(inner, index);
        measure(inner, index, innerLinked, depth + 1);
        weigh(m_blocks[index]);
    }
}

void ArticleParser::weigh(Block& block) const
{
    const float own = block.text - block.linkedText;
    block.ownParagraph = block.text >= kMinimumParagraph;
    if (headingLevel(block.element)) {
        block.headings = 1;
        return;
    }
    if (block.text < kMinimumParagraph || block.linkedText > block.text / 2)
        return;
    const u32 tag = dom::tagId(block.element);
    const bool entry = tag == LXB_TAG_LI || tag == LXB_TAG_TD || tag == LXB_TAG_DD || tag == LXB_TAG_DT || tag == LXB_TAG_TH || tag == LXB_TAG_FIGCAPTION;
    if (entry && block.text < kLongEntry) {
        block.weight = own / 2;
        return;
    }
    block.weight = own;
    if (block.text >= kFullParagraph)
        block.paragraphs = 1 + static_cast<u32>(block.text / 600);
}

void ArticleParser::sumBlocks()
{
    for (u32 index = m_blocks.size() - 1; index; --index) {
        const Block& block = m_blocks[index];
        if (block.dropped)
            continue;
        Block& parent = m_blocks[block.parent];
        parent.text += block.text;
        parent.linkedText += block.linkedText;
        parent.weight += block.weight;
        parent.paragraphs += block.paragraphs;
        parent.headings += block.headings;
    }
}

bool ArticleParser::leadsElsewhere(dom::Element* heading) const
{
    dom::Element* link = nullptr;
    dom::Node* root = dom::asNode(heading);
    for (dom::Node* node = root; node && !link; node = dom::nextInTree(root, node)) {
        if (dom::isElement(node) && isTag(dom::asElement(node), LXB_TAG_A) && dom::hasAttribute(dom::asElement(node), "href"))
            link = dom::asElement(node);
    }
    for (dom::Element* outer = heading; outer && !link; outer = dom::parentElement(outer)) {
        if (isTag(outer, LXB_TAG_A) && dom::hasAttribute(outer, "href"))
            link = outer;
    }
    net::Url url;
    if (!link || !m_content.parseAddress(dom::attribute(link, "href"), url) || !isWebAddress(url))
        return false;
    return url.withoutFragment() != m_content.m_url.withoutFragment() && url.pathname().length() > 1;
}

void ArticleParser::dropSurroundings()
{
    const float total = m_blocks[0].weight;
    Vector<bool, Pool::Dom> holdsTitle;
    holdsTitle.resize(m_blocks.size());
    for (u32 index = m_blocks.size() - 1; index; --index) {
        holdsTitle[index] = holdsTitle[index] || headingLevel(m_blocks[index].element) == 1;
        holdsTitle[m_blocks[index].parent] = holdsTitle[m_blocks[index].parent] || holdsTitle[index];
    }
    for (u32 index = 1; index < m_blocks.size(); ++index) {
        Block& block = m_blocks[index];
        if (holdsTitle[index])
            continue;
        if (namedAs(block.element, kCommentWords) || (block.weight < total * kSurroundingShare && namedAs(block.element, kSurroundingWords)))
            block.dropped = true;
    }
}

void ArticleParser::dropCards()
{
    for (u32 index = 1; index < m_blocks.size(); ++index) {
        const Block& heading = m_blocks[index];
        if (!headingLevel(heading.element) || !heading.text || heading.linkedText < heading.text * 0.8f || !leadsElsewhere(heading.element))
            continue;
        u32 card = index;
        while (m_blocks[card].parent && m_blocks[m_blocks[card].parent].headings == 1 && m_blocks[m_blocks[card].parent].weight < kLargestCard)
            card = m_blocks[card].parent;
        m_blocks[card].dropped = true;
    }
    for (u32 index = 1; index < m_blocks.size(); ++index) {
        const Block& block = m_blocks[index];
        if (block.text < 1 || block.text > kLongEntry || isTag(block.element, LXB_TAG_P))
            continue;
        for (dom::Element* child = dom::firstElementChild(dom::asNode(block.element)); child; child = dom::nextElementSibling(child)) {
            if (isTag(child, LXB_TAG_A) && !child->node.first_child && leadsElsewhere(child))
                m_blocks[index].dropped = true;
        }
    }
}

bool ArticleParser::selectRoot()
{
    u32 root = 0;
    for (u32 index = 1; index < m_blocks.size(); ++index) {
        const Block& block = m_blocks[index];
        if (block.parent == root && !block.dropped && block.weight >= m_blocks[root].weight * kContainedShare && !isTag(block.element, LXB_TAG_P)
            && !isTag(block.element, LXB_TAG_PRE) && !isTag(block.element, LXB_TAG_LI) && !isTag(block.element, LXB_TAG_BLOCKQUOTE))
            root = index;
    }
    const Block& chosen = m_blocks[root];
    if (chosen.weight < kMinimumArticle || chosen.paragraphs < kMinimumParagraphs || chosen.linkedText > chosen.text * kLargestLinkedShare
        || (chosen.headings >= kManyHeadings && chosen.weight < static_cast<float>(chosen.headings) * kMinimumSection))
        return false;
    for (u32 index = root; index < m_blocks.size(); ++index) {
        const Block& block = m_blocks[index];
        if (block.dropped || !block.paragraphs)
            continue;
        bool inner = false;
        for (u32 child = index + 1; child < m_blocks.size() && m_blocks[child].parent >= index && !inner; ++child)
            inner = m_blocks[child].parent == index && m_blocks[child].paragraphs && !m_blocks[child].dropped;
        float rect[4];
        if (inner || !m_content.scriptElementRect(block.element, rect))
            continue;
        const float screens = m_content.mediaEnvironment().viewportHeight * kLargestStartInScreens;
        if (rect[1] + m_content.m_scrollY > (screens > kLargestStart ? screens : kLargestStart))
            return false;
        break;
    }
    m_root = root;
    return true;
}

StringView ArticleParser::metaContent(StringView name) const
{
    dom::Node* root = m_content.m_document.root();
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        dom::Element* element = dom::asElement(node);
        if (isTag(element, LXB_TAG_BODY))
            break;
        if (isTag(element, LXB_TAG_META) && (dom::attribute(element, "property") == name || dom::attribute(element, "name") == name))
            return dom::attribute(element, "content").trimmedAsciiWhitespace();
    }
    return {};
}

void ArticleParser::readText(dom::Element* element, Text& output, Pieces pieces, bool linked, u32 depth) const
{
    if (depth > kMaximumDepth)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (isTextNode(child)) {
            for (char c : pieces == Pieces::Links && !linked ? StringView() : textOf(child)) {
                if (!isAsciiWhitespace(c))
                    output.push(c);
                else if (!output.isEmpty() && output.last() != ' ')
                    output.push(' ');
            }
        } else if (dom::isElement(child)) {
            dom::Element* inner = dom::asElement(child);
            const auto* style = styleOf(inner);
            if (isSkipped(inner) || (style && style->rare().userSelect == Keyword::None))
                continue;
            const bool link = isTag(inner, LXB_TAG_A);
            if ((pieces != Pieces::All && isTag(inner, LXB_TAG_TIME)) || (pieces == Pieces::Rest && link))
                continue;
            const bool separate = !isInline(inner) || isTag(inner, LXB_TAG_BR) || (pieces == Pieces::Links && link);
            if (separate && !output.isEmpty() && output.last() != ' ')
                output.push(' ');
            readText(inner, output, pieces, linked || link, depth + 1);
            if (separate && !output.isEmpty() && output.last() != ' ')
                output.push(' ');
        }
    }
    while (!depth && !output.isEmpty() && output.last() == ' ')
        output.pop();
}

void ArticleParser::selectTitle()
{
    const StringView announced = metaContent("og:title");
    const StringView pageTitle = m_content.title();
    i32 best = -1;
    for (u32 index = 1; index < m_blocks.size(); ++index) {
        dom::Element* element = m_blocks[index].element;
        if (headingLevel(element) != 1 || m_blocks[index].dropped)
            continue;
        Text text;
        readText(element, text);
        if (text.isEmpty() || text.size() > kLongestTitle)
            continue;
        const StringView start = viewOf(text).substring(0, kTitleMatch);
        const bool matches = pageTitle.find(start) != StringView::kNotFound || announced.find(start) != StringView::kNotFound;
        const i32 score = matches ? 1 : 0;
        if (score <= best)
            continue;
        best = score;
        m_titleElement = element;
        m_title = move(text);
    }
    if (m_titleElement)
        return;
    assign(m_title, announced.isEmpty() ? withoutSiteName(pageTitle) : announced);
}

void ArticleParser::findDetails(dom::Element* element, Details& details, u32 depth)
{
    if (depth > kMaximumDepth || details.finished)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child && !details.finished; child = dom::nextRenderedChild(parent, child)) {
        if (!dom::isElement(child))
            continue;
        dom::Element* inner = dom::asElement(child);
        if (isSkipped(inner) || isDropped(inner))
            continue;
        const bool exact = holdsToken(dom::attribute(inner, "rel"), "author") || holdsToken(dom::attribute(inner, "itemprop"), "author");
        if ((exact && !details.author) || (!details.authorHint && (namedAs(inner, kAuthorWords) || containsWord(dom::attribute(inner, "data-testid"), kAuthorWords, 3)))) {
            Text text;
            readText(inner, text);
            if (text.size() > 2 && text.size() <= kLongestAuthor)
                (exact ? details.author : details.authorHint) = inner;
        }
        if (!details.date && (isTag(inner, LXB_TAG_TIME) || holdsToken(dom::attribute(inner, "itemprop"), "datePublished"))) {
            Text text;
            readText(inner, text);
            if ((holdsDigit(viewOf(text)) && text.size() <= kLongestDate) || holdsDigit(dom::attribute(inner, "datetime")))
                details.date = inner;
        }
        findDetails(inner, details, depth + 1);
        details.finished = details.finished || inner == m_blocks[m_root].element;
    }
}

void ArticleParser::selectDetails()
{
    Details details;
    findDetails(m_blocks[0].element, details, 0);
    m_dateElement = details.date;
    if (m_dateElement) {
        readText(m_dateElement, m_date);
        if (!holdsDigit(viewOf(m_date)) || m_date.size() > kLongestDate) {
            m_date.clear();
            readDay(dom::attribute(m_dateElement, "datetime"), m_date);
        }
    }
    if (m_date.isEmpty())
        readDay(metaContent("article:published_time"), m_date);
    m_authorElement = details.author ? details.author : details.authorHint;
    if (m_authorElement) {
        readText(m_authorElement, m_author, Pieces::WithoutTime);
        Text names;
        if (holdsDigit(viewOf(m_author)))
            readText(m_authorElement, names, Pieces::Links);
        if (!names.isEmpty()) {
            Text rest;
            readText(m_authorElement, rest, Pieces::Rest);
            if (!m_date.isEmpty() || !holdsDigit(viewOf(rest)) || rest.size() > kLongestDate)
                rest.clear();
            m_author = move(names);
            if (!rest.isEmpty())
                m_date = move(rest);
        }
    } else if (const StringView author = metaContent("author"); author.length() <= kLongestAuthor && author.find("://") == StringView::kNotFound) {
        assign(m_author, author);
    }
}

bool ArticleParser::answersQuery() const
{
    if (m_content.m_url.search().length() < 2)
        return false;
    Text query;
    query.push('&');
    net::decodeFormComponent(m_content.m_url.search().substring(1), query);
    query.push('&');
    dom::Node* root = m_content.m_document.root();
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        dom::Element* element = dom::asElement(node);
        StringView value;
        if (isTag(element, LXB_TAG_INPUT)) {
            const StringView type = dom::attribute(element, "type");
            if (type.isEmpty() || type.equalsIgnoringAsciiCase("text") || type.equalsIgnoringAsciiCase("search"))
                value = dom::attribute(element, "value");
        } else if (isTag(element, LXB_TAG_TEXTAREA) && node->first_child && isTextNode(node->first_child)) {
            value = textOf(node->first_child);
        }
        value = value.trimmedAsciiWhitespace();
        if (value.isEmpty())
            continue;
        Text wanted;
        wanted.push('=');
        wanted.append(value.data(), value.length());
        wanted.push('&');
        if (viewOf(query).find(viewOf(wanted)) != StringView::kNotFound)
            return true;
    }
    return false;
}

bool ArticleParser::describesProduct() const
{
    if (metaContent("og:type").startsWith("product"))
        return true;
    dom::Node* root = m_content.m_document.root();
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        dom::Element* element = dom::asElement(node);
        if (dom::attribute(element, "itemtype").endsWith("schema.org/Product"))
            return true;
        if (!isTag(element, LXB_TAG_SCRIPT) || !dom::attribute(element, "type").equalsIgnoringAsciiCase("application/ld+json") || !node->first_child || !isTextNode(node->first_child))
            continue;
        const StringView data = textOf(node->first_child).trimmedAsciiWhitespace();
        const usize type = data.find("\"@type\"");
        if (type != StringView::kNotFound && data.substring(type + 7, 14).find("\"Product\"") != StringView::kNotFound)
            return true;
    }
    return false;
}

bool ArticleParser::find()
{
    dom::Element* body = nullptr;
    for (dom::Element* element = dom::firstElementChild(dom::asNode(m_content.m_document.documentElement())); element && !body; element = dom::nextElementSibling(element)) {
        if (isTag(element, LXB_TAG_BODY))
            body = element;
    }
    if (m_content.m_kind != ContentKind::Html || !body || (isWebAddress(m_content.m_url) && isFrontPage(m_content.m_url)) || answersQuery() || describesProduct())
        return false;
    collectControlledSections();
    m_blocks.push(Block { body, 0 });
    m_blockIndex.set(body, 0u);
    measure(body, 0, false, 0);
    weigh(m_blocks[0]);
    Vector<Block, Pool::Dom> measured;
    measured.append(m_blocks.data(), m_blocks.size());
    sumBlocks();
    dropSurroundings();
    dropCards();
    for (u32 index = 0; index < m_blocks.size(); ++index) {
        measured[index].dropped = m_blocks[index].dropped;
        m_blocks[index] = measured[index];
    }
    sumBlocks();
    return selectRoot();
}

bool ArticleParser::isPageFragment(const net::Url& url) const
{
    return isFragmentNavigation(m_content.m_url, url) && url.hash().length() > 1;
}

void ArticleParser::collectFragments(dom::Element* element)
{
    dom::Node* root = dom::asNode(element);
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node) || !isTag(dom::asElement(node), LXB_TAG_A))
            continue;
        net::Url url;
        if (m_content.parseAddress(dom::attribute(dom::asElement(node), "href"), url) && isPageFragment(url))
            m_fragments.push(move(url));
    }
}

void ArticleParser::putEscaped(StringView text)
{
    for (char c : text) {
        switch (c) {
        case '<': put("&lt;"); break;
        case '>': put("&gt;"); break;
        case '&': put("&amp;"); break;
        case '"': put("&quot;"); break;
        case '\0': break;
        default: m_output->push(c); break;
        }
    }
}

void ArticleParser::putAnchor()
{
    if (m_anchor.isEmpty())
        return;
    put("<span id=\"");
    putEscaped(m_anchor);
    put("\"></span>");
    m_anchor = {};
}

void ArticleParser::openParagraph()
{
    if (m_paragraphOpen || m_plainText)
        return;
    put("<p>");
    m_paragraphOpen = true;
    m_lineStarted = false;
    m_spacePending = false;
}

void ArticleParser::closeParagraph()
{
    if (!m_paragraphOpen)
        return;
    put("</p>");
    m_paragraphOpen = false;
    m_lineStarted = false;
    m_spacePending = false;
}

void ArticleParser::writeText(StringView text)
{
    for (usize index = 0; index < text.length();) {
        if (isAsciiWhitespace(text[index])) {
            m_spacePending = m_lineStarted;
            ++index;
            continue;
        }
        usize end = index;
        while (end < text.length() && !isAsciiWhitespace(text[end]))
            ++end;
        openParagraph();
        if (m_spacePending)
            put(" ");
        m_spacePending = false;
        putAnchor();
        putEscaped(text.substring(index, end - index));
        m_lineStarted = true;
        m_ink += end - index;
        index = end;
    }
}

void ArticleParser::writeVerbatim(dom::Element* element, u32 depth)
{
    if (depth > kMaximumDepth)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (isTextNode(child)) {
            putEscaped(textOf(child));
            m_ink += textOf(child).trimmedAsciiWhitespace().length();
            continue;
        }
        if (!dom::isElement(child) || isSkipped(dom::asElement(child)))
            continue;
        dom::Element* inner = dom::asElement(child);
        if (isTag(inner, LXB_TAG_BR)) {
            put("\n");
            continue;
        }
        const bool line = !isInline(inner) && !m_output->isEmpty() && m_output->last() != '\n' && m_output->last() != '>';
        if (line)
            put("\n");
        writeVerbatim(inner, depth + 1);
    }
}

bool ArticleParser::pictureOf(dom::Element* element, Picture& picture) const
{
    StringView source = m_content.chooseImageSource(element).url;
    image::Image* loaded = m_content.imageFor(element);
    float width = 0;
    float height = 0;
    if (loaded && loaded->hasInfo()) {
        const float density = m_content.imageDensity(element);
        width = static_cast<float>(loaded->info().width) / density;
        height = static_cast<float>(loaded->info().height) / density;
    }
    const bool placeholder = source.isEmpty() || source.startsWith("data:") || (width > 0 && width < kTrackingPicture);
    if (placeholder) {
        source = {};
        width = height = 0;
        dom::Element* owner = dom::parentElement(element);
        dom::Element* const holders[] = { element, owner && isTag(owner, LXB_TAG_PICTURE) ? owner : nullptr };
        for (dom::Element* holder : holders) {
            for (lxb_dom_attr_t* attribute = holder ? holder->first_attr : nullptr; attribute && source.isEmpty(); attribute = attribute->next) {
                usize length = 0;
                const auto* name = reinterpret_cast<const char*>(lxb_dom_attr_qualified_name(attribute, &length));
                if (!name || !StringView(name, length).startsWith("data-"))
                    continue;
                const StringView value = dom::attribute(holder, StringView(name, length)).trimmedAsciiWhitespace();
                if (looksLikePicture(value))
                    source = value;
            }
        }
    }
    if (source.isEmpty() || !m_content.parseAddress(source, picture.url) || !isWebAddress(picture.url))
        return false;
    float rect[4] {};
    m_content.scriptElementRect(element, rect);
    const float statedWidth = numberOf(dom::attribute(element, "width"));
    const float statedHeight = numberOf(dom::attribute(element, "height"));
    const float shown = placeholder ? 0 : rect[2];
    const float extent = shown > 0 ? shown : statedWidth > 0 ? statedWidth : width;
    if ((shown > 0 && shown < kTrackingPicture) || (statedWidth > 0 && statedWidth < kTrackingPicture))
        return false;
    picture.small = extent > 0 && extent < kSmallPicture;
    picture.width = width > 0 ? width : statedWidth;
    picture.height = width > 0 ? height : statedHeight;
    if (picture.small && shown > 0) {
        picture.width = shown;
        picture.height = rect[3];
    }
    return true;
}

void ArticleParser::writePicture(dom::Element* element)
{
    Picture picture;
    if (!pictureOf(element, picture))
        return;
    const StringView description = dom::attribute(element, "alt").trimmedAsciiWhitespace();
    if (picture.small) {
        dom::Element* owner = element;
        while (owner && !blockOf(owner))
            owner = dom::parentElement(owner);
        const Block* block = owner ? blockOf(owner) : nullptr;
        if (description.isEmpty() || !m_started || !block || block->text < kMinimumParagraph)
            return;
        openParagraph();
        if (m_spacePending)
            put(" ");
        m_spacePending = false;
        m_lineStarted = true;
    } else {
        if (m_plainText)
            return;
        for (const net::Url& shown : m_pictures) {
            if (shown.href() == picture.url.href())
                return;
        }
        m_pictures.push(picture.url.clone());
        if (!m_inlineDepth)
            closeParagraph();
    }
    putAnchor();
    put(picture.small ? StringView("<img src=\"") : StringView("<img class=\"wide\" src=\""));
    putEscaped(picture.url.href());
    put("\" alt=\"");
    putEscaped(description);
    put("\"");
    if (picture.width >= 1 && picture.height >= 1) {
        put(" width=\"");
        appendNumber(*m_output, static_cast<u32>(picture.width + 0.5f));
        put("\" height=\"");
        appendNumber(*m_output, static_cast<u32>(picture.height + 0.5f));
        put("\"");
    }
    put(">");
    ++m_ink;
}

bool ArticleParser::holdsBlock(dom::Element* element, u32 depth) const
{
    if (depth > kMaximumDepth)
        return true;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (!dom::isElement(child) || isSkipped(dom::asElement(child)))
            continue;
        dom::Element* inner = dom::asElement(child);
        if (isTag(inner, LXB_TAG_IMG)) {
            Picture picture;
            if (pictureOf(inner, picture) && !picture.small)
                return true;
        } else if (!isInline(inner) || holdsBlock(inner, depth + 1)) {
            return true;
        }
    }
    return false;
}

void ArticleParser::writeInline(StringView tag, dom::Element* element, u32 depth)
{
    if (holdsBlock(element, 0)) {
        writeChildren(element, depth);
        return;
    }
    openParagraph();
    const usize start = m_output->size();
    const usize ink = m_ink;
    if (m_spacePending && m_lineStarted) {
        put(" ");
        m_spacePending = false;
        m_lineStarted = false;
    }
    put("<");
    put(tag);
    put(">");
    ++m_inlineDepth;
    writeChildren(element, depth);
    --m_inlineDepth;
    if (ink == m_ink) {
        m_output->resize(start);
        m_spacePending = m_lineStarted = start && (*m_output)[start - 1] != '>';
        return;
    }
    put("</");
    put(tag);
    put(">");
}

void ArticleParser::writeLink(dom::Element* element, u32 depth)
{
    net::Url url;
    if (!dom::hasAttribute(element, "href") || !m_content.parseAddress(dom::attribute(element, "href"), url) || holdsBlock(element, 0)) {
        writeChildren(element, depth);
        return;
    }
    const bool fragment = isPageFragment(url);
    if (!fragment && !isFollowed(url)) {
        writeChildren(element, depth);
        return;
    }
    openParagraph();
    const usize start = m_output->size();
    const usize ink = m_ink;
    if (m_spacePending && m_lineStarted) {
        put(" ");
        m_spacePending = false;
        m_lineStarted = false;
    }
    put("<a href=\"");
    putEscaped(fragment ? url.hash() : url.href());
    put("\">");
    ++m_inlineDepth;
    writeChildren(element, depth);
    --m_inlineDepth;
    if (ink == m_ink) {
        m_output->resize(start);
        m_spacePending = m_lineStarted = start && (*m_output)[start - 1] != '>';
        return;
    }
    put("</a>");
}

void ArticleParser::writeGroup(StringView tag, dom::Element* element, u32 depth, StringView attributes)
{
    closeParagraph();
    const usize start = m_output->size();
    const usize ink = m_ink;
    put("<");
    put(tag);
    put(attributes);
    put(">");
    writeChildren(element, depth);
    closeParagraph();
    if (ink == m_ink) {
        m_output->resize(start);
        return;
    }
    put("</");
    put(tag);
    put(">");
}

void ArticleParser::writeFigure(dom::Element* element, u32 depth)
{
    dom::Element* caption = nullptr;
    bool pictured = false;
    bool textual = false;
    dom::Node* root = dom::asNode(element);
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        dom::Element* inner = dom::asElement(node);
        caption = !caption && isTag(inner, LXB_TAG_FIGCAPTION) ? inner : caption;
        pictured = pictured || isTag(inner, LXB_TAG_IMG);
        textual = textual || isTag(inner, LXB_TAG_PRE) || isTag(inner, LXB_TAG_TABLE) || isTag(inner, LXB_TAG_BLOCKQUOTE);
    }
    if (!caption || !pictured || textual) {
        writeGroup("figure", element, depth);
        return;
    }
    closeParagraph();
    const usize start = m_output->size();
    const usize ink = m_ink;
    put("<figure>");
    m_started = false;
    writeChildren(element, depth);
    m_started = true;
    if (ink == m_ink) {
        m_output->resize(start);
        return;
    }
    writeGroup("figcaption", caption, depth);
    put("</figure>");
}

void ArticleParser::writeHeading(u32 level, dom::Element* element, u32 depth)
{
    static constexpr StringView kTags[] = { "h2", "h2", "h3", "h4", "h5", "h6" };
    closeParagraph();
    Text text;
    readText(element, text);
    if (text.isEmpty() || viewOf(text) == viewOf(m_title))
        return;
    m_plainText = true;
    m_lineStarted = false;
    m_spacePending = false;
    m_lastHeading = m_output->size();
    m_lastHeadingInk = m_ink;
    writeGroup(kTags[level - 1], element, depth);
    m_lastHeadingInk = m_ink > m_lastHeadingInk ? m_ink : 0;
    m_plainText = false;
    m_lineStarted = false;
    m_spacePending = false;
}

void ArticleParser::writeList(StringView tag, dom::Element* element, u32 depth)
{
    closeParagraph();
    const usize start = m_output->size();
    const usize ink = m_ink;
    put("<");
    put(tag);
    if (const float first = tag == "ol" ? numberOf(dom::attribute(element, "start")) : 0; first > 1) {
        put(" start=\"");
        appendNumber(*m_output, static_cast<u32>(first));
        put("\"");
    }
    put(">");
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (!dom::isElement(child) || isSkipped(dom::asElement(child)) || isDropped(dom::asElement(child)))
            continue;
        dom::Element* entry = dom::asElement(child);
        if (tag == "dl" && isTag(entry, LXB_TAG_DIV)) {
            for (dom::Element* part = dom::firstElementChild(child); part; part = dom::nextElementSibling(part)) {
                if (!isSkipped(part) && !isDropped(part))
                    writeGroup(isTag(part, LXB_TAG_DT) ? StringView("dt") : StringView("dd"), part, depth + 2);
            }
            continue;
        }
        const StringView id = dom::attribute(entry, "id");
        for (const net::Url& fragment : m_fragments) {
            if (!id.isEmpty() && fragment.hash().substring(1) == id)
                m_anchor = id;
        }
        writeGroup(tag != "dl" ? StringView("li") : isTag(entry, LXB_TAG_DT) ? StringView("dt") : StringView("dd"), entry, depth + 1);
    }
    if (ink == m_ink) {
        m_output->resize(start);
        return;
    }
    put("</");
    put(tag);
    put(">");
}

void ArticleParser::writeTableParts(dom::Element* element, u32 depth)
{
    if (depth > kMaximumDepth)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (!dom::isElement(child) || isSkipped(dom::asElement(child)))
            continue;
        dom::Element* part = dom::asElement(child);
        switch (dom::tagId(part)) {
        case LXB_TAG_CAPTION:
            writeGroup("caption", part, depth + 1);
            break;
        case LXB_TAG_THEAD:
        case LXB_TAG_TBODY:
        case LXB_TAG_TFOOT:
            writeTableParts(part, depth + 1);
            break;
        case LXB_TAG_TR:
            put("<tr>");
            writeTableParts(part, depth + 1);
            put("</tr>");
            break;
        case LXB_TAG_TH:
        case LXB_TAG_TD: {
            const StringView tag = isTag(part, LXB_TAG_TH) ? StringView("th") : StringView("td");
            put("<");
            put(tag);
            static constexpr StringView kChoices[] = { StringView("colspan"), StringView("rowspan") };
            for (const StringView name : kChoices) {
                const u32 span = static_cast<u32>(numberOf(dom::attribute(part, name)));
                if (span < 2 || span > kLargestSpan)
                    continue;
                put(" ");
                put(name);
                put("=\"");
                appendNumber(*m_output, span);
                put("\"");
            }
            put(">");
            writeChildren(part, depth + 1);
            closeParagraph();
            put("</");
            put(tag);
            put(">");
            break;
        }
        default:
            break;
        }
    }
}

void ArticleParser::writeTable(dom::Element* element, u32 depth)
{
    closeParagraph();
    u32 widest = 0;
    dom::Node* root = dom::asNode(element);
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node) || !isTag(dom::asElement(node), LXB_TAG_TR))
            continue;
        u32 cells = 0;
        for (dom::Element* cell = dom::firstElementChild(node); cell; cell = dom::nextElementSibling(cell))
            ++cells;
        widest = cells > widest ? cells : widest;
    }
    if (widest < 2) {
        writeChildren(element, depth);
        closeParagraph();
        return;
    }
    const usize start = m_output->size();
    const usize ink = m_ink;
    put("<div class=\"table\"><table>");
    writeTableParts(element, depth);
    if (ink == m_ink) {
        m_output->resize(start);
        return;
    }
    put("</table></div>");
}

bool ArticleParser::isLinkList(const Block& block) const
{
    if (block.text < 1 || block.linkedText < block.text * kContainedShare)
        return false;
    const u32 tag = dom::tagId(block.element);
    if (tag == LXB_TAG_P || tag == LXB_TAG_BLOCKQUOTE || tag == LXB_TAG_LI || tag == LXB_TAG_TD || tag == LXB_TAG_TH || tag == LXB_TAG_TR || headingLevel(block.element))
        return false;
    u32 links = 0;
    bool illustrated = false;
    dom::Node* root = dom::asNode(block.element);
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        links += dom::isElement(node) && isTag(dom::asElement(node), LXB_TAG_A) ? 1 : 0;
        illustrated = illustrated || (dom::isElement(node) && isTag(dom::asElement(node), LXB_TAG_IMG));
    }
    const bool list = tag == LXB_TAG_UL || tag == LXB_TAG_OL || tag == LXB_TAG_DL;
    return links > 2 ? illustrated || !list : links && !illustrated && tag != LXB_TAG_PRE && tag != LXB_TAG_FIGCAPTION && !list;
}

void ArticleParser::writeElement(dom::Element* element, u32 depth)
{
    if (element == m_titleElement) {
        m_started = true;
        return;
    }
    if (isSkipped(element) || isDropped(element))
        return;
    if (element == m_authorElement || element == m_dateElement) {
        dom::Element* owner = element;
        while (owner && !blockOf(owner))
            owner = dom::parentElement(owner);
        const Block* block = owner ? blockOf(owner) : nullptr;
        if (!block || block->text < kLongEntry)
            return;
    }
    const auto* style = styleOf(element);
    if (m_plainText && style && style->rare().userSelect == Keyword::None)
        return;
    const Block* block = blockOf(element);
    if (block && isLinkList(*block))
        return;
    if (const StringView id = dom::attribute(element, "id"); !id.isEmpty()) {
        for (const net::Url& fragment : m_fragments) {
            if (fragment.hash().substring(1) == id)
                m_anchor = id;
        }
    }
    const u32 tag = dom::tagId(element);
    if (tag == LXB_TAG_IMG) {
        writePicture(element);
        return;
    }
    if (!m_started) {
        writeChildren(element, depth);
        return;
    }
    if (m_plainText) {
        if (tag == LXB_TAG_A)
            writeLink(element, depth);
        else if (const StringView kept = inlineTag(element); !kept.isEmpty())
            writeInline(kept, element, depth);
        else
            writeChildren(element, depth);
        return;
    }
    if (const u32 level = headingLevel(element)) {
        writeHeading(level, element, depth);
        return;
    }
    switch (tag) {
    case LXB_TAG_BR:
        if (m_paragraphOpen && m_lineStarted) {
            put("<br>");
            m_lineStarted = false;
            m_spacePending = false;
        } else if (!m_inlineDepth) {
            closeParagraph();
        }
        return;
    case LXB_TAG_HR:
        closeParagraph();
        put("<hr>");
        return;
    case LXB_TAG_A:
        writeLink(element, depth);
        return;
    case LXB_TAG_UL:
        writeList("ul", element, depth);
        return;
    case LXB_TAG_OL:
        writeList("ol", element, depth);
        return;
    case LXB_TAG_DL:
        writeList("dl", element, depth);
        return;
    case LXB_TAG_BLOCKQUOTE:
        writeGroup("blockquote", element, depth);
        return;
    case LXB_TAG_FIGURE:
        writeFigure(element, depth);
        return;
    case LXB_TAG_FIGCAPTION:
        closeParagraph();
        writeGroup("figcaption", element, depth);
        return;
    case LXB_TAG_TABLE:
        writeTable(element, depth);
        return;
    case LXB_TAG_PRE: {
        closeParagraph();
        const usize start = m_output->size();
        const usize ink = m_ink;
        put("<pre>\n");
        writeVerbatim(element, depth);
        if (ink == m_ink)
            m_output->resize(start);
        else
            put("</pre>");
        return;
    }
    default:
        break;
    }
    if (const StringView kept = inlineTag(element); !kept.isEmpty()) {
        writeInline(kept, element, depth);
        return;
    }
    if (isInline(element)) {
        writeChildren(element, depth);
        return;
    }
    if (!m_introduced && block && tag != LXB_TAG_P && !isTag(element, LXB_TAG_TABLE) && block->text < kMinimumParagraph && !block->paragraphs) {
        m_started = false;
        writeChildren(element, depth);
        m_started = true;
        return;
    }
    m_introduced = m_introduced || tag == LXB_TAG_P || (block && block->ownParagraph);
    closeParagraph();
    writeChildren(element, depth);
    closeParagraph();
}

void ArticleParser::writeChildren(dom::Element* element, u32 depth)
{
    if (depth > kMaximumDepth)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child; child = dom::nextRenderedChild(parent, child)) {
        if (isTextNode(child)) {
            if (m_started)
                writeText(textOf(child));
        } else if (dom::isElement(child)) {
            writeElement(dom::asElement(child), depth + 1);
        }
    }
}

void ArticleParser::writeLead(dom::Element* element, bool& started, bool& finished, u32 depth)
{
    if (depth > kMaximumDepth)
        return;
    dom::Node* parent = dom::asNode(element);
    for (dom::Node* child = dom::firstRenderedChild(parent); child && !finished; child = dom::nextRenderedChild(parent, child)) {
        if (!dom::isElement(child))
            continue;
        dom::Element* inner = dom::asElement(child);
        if (inner == m_blocks[m_root].element) {
            finished = true;
            return;
        }
        if (inner == m_titleElement) {
            started = true;
            continue;
        }
        if (isSkipped(inner) || isDropped(inner))
            continue;
        if (isTag(inner, LXB_TAG_IMG)) {
            Picture picture;
            if (started && pictureOf(inner, picture) && !picture.small)
                writePicture(inner);
            continue;
        }
        const Block* block = blockOf(inner);
        const bool text = isTag(inner, LXB_TAG_P) || headingLevel(inner) > 1;
        if (started && ((text && block && block->text >= kMinimumParagraph && block->linkedText < block->text / 2) || isTag(inner, LXB_TAG_FIGURE))) {
            writeElement(inner, depth + 1);
            continue;
        }
        writeLead(inner, started, finished, depth + 1);
    }
}

void ArticleParser::writeHeader()
{
    put("<header><h1>");
    putEscaped(viewOf(m_title));
    put("</h1>");
    if (!m_author.isEmpty() || !m_date.isEmpty()) {
        put("<p>");
        putEscaped(viewOf(m_author));
        if (!m_author.isEmpty() && !m_date.isEmpty())
            put(" · ");
        putEscaped(viewOf(m_date));
        put("</p>");
    }
    put("</header>");
}

void ArticleParser::write(const ReaderStyle& style, Vector<char>& output)
{
    static constexpr StringView kSheet =
        "html{background:#fbfbf9;color:#1c1c1e;font-size:18px;-webkit-text-size-adjust:100%}"
        "html[data-size=\"-2\"]{font-size:14px}html[data-size=\"-1\"]{font-size:16px}html[data-size=\"1\"]{font-size:21px}html[data-size=\"2\"]{font-size:25px}"
        "body{margin:0 auto;padding:1.1rem 1rem 4rem;max-width:36rem;font-family:system-ui,Roboto,sans-serif;line-height:1.55;word-wrap:break-word;overflow-wrap:break-word}"
        "h1{font-size:1.55rem;line-height:1.2;margin:0 0 .6rem}h2{font-size:1.25rem;line-height:1.3;margin:1.8rem 0 .6rem}h3{font-size:1.1rem;margin:1.5rem 0 .5rem}h4,h5,h6{font-size:1rem;margin:1.3rem 0 .4rem}"
        "header{margin:0 0 1.4rem;padding:0 0 .9rem;border-bottom:1px solid #dcdcd8}header p{margin:0;font-size:.8rem;color:#6b6b70}"
        "p{margin:0 0 1rem}a{color:#0a5bc4;text-decoration:none}"
        "img{max-width:100%;height:auto;vertical-align:middle}img.wide{display:block;margin:1.2rem auto}"
        "figure{margin:1.2rem 0}figure img.wide{margin:0 auto}figcaption,figcaption p{font-size:.8rem;line-height:1.4;color:#6b6b70}figcaption{margin:.5rem 0 0}figcaption p{margin:0}"
        "ul,ol{margin:0 0 1rem;padding:0 0 0 1.4rem}li{margin:0 0 .4rem}li p{margin:0 0 .3rem}ol{padding:0 0 0 2.1rem}dt{font-weight:bold}dd{margin:0 0 .6rem 1.2rem}dt p,dd p{margin:0}"
        "blockquote{margin:1.2rem 0;padding:0 0 0 1rem;border-left:3px solid #c4c4c0}"
        "pre,code,kbd,samp{font-family:Menlo,monospace;font-size:.82em}pre{margin:0 0 1rem;padding:.8rem;overflow-x:auto;background:#f0f0ec;border-radius:6px;font-size:.78rem;line-height:1.45}"
        "code{background:#f0f0ec;border-radius:3px;padding:.1em .25em}"
        ".table{overflow-x:auto;margin:0 0 1rem}td img.wide{max-width:14rem;margin:0 0 .4rem}table{border-collapse:collapse;font-size:.82rem;line-height:1.4}td,th{border:1px solid #d4d4d0;padding:.35rem .5rem;text-align:left;vertical-align:top}td p,th p{margin:0}caption{text-align:left;font-weight:bold;padding:0 0 .4rem}"
        "hr{border:0;border-top:1px solid #dcdcd8;margin:1.6rem 0}sup,sub{font-size:.72em;line-height:0}"
        "html[data-theme=\"dark\"]{background:#121214;color:#d9d9dc}[data-theme=\"dark\"] a{color:#7db4ff}[data-theme=\"dark\"] header,[data-theme=\"dark\"] hr{border-color:#333338}"
        "[data-theme=\"dark\"] header p,[data-theme=\"dark\"] figcaption,[data-theme=\"dark\"] figcaption p{color:#98989f}[data-theme=\"dark\"] blockquote{border-color:#4a4a50}"
        "[data-theme=\"dark\"] pre,[data-theme=\"dark\"] code{background:#1f1f23}[data-theme=\"dark\"] td,[data-theme=\"dark\"] th{border-color:#3a3a40}";
    dom::Element* root = m_blocks[m_root].element;
    m_output = &output;
    selectTitle();
    selectDetails();
    collectFragments(root);
    put("<!DOCTYPE html><html data-size=\"");
    if (style.textStep < 0)
        put("-");
    appendNumber(output, static_cast<u32>(style.textStep < 0 ? -style.textStep : style.textStep));
    put(style.dark ? StringView("\" data-theme=\"dark\"") : StringView("\" data-theme=\"light\""));
    for (dom::Element* element = root; element; element = dom::parentElement(element)) {
        if (const StringView language = dom::attribute(element, "lang"); !language.isEmpty()) {
            put(" lang=\"");
            putEscaped(language);
            put("\"");
            break;
        }
    }
    const auto* computed = styleOf(root);
    if (computed && computed->text().direction == Keyword::Rtl)
        put(" dir=\"rtl\"");
    put("><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>");
    putEscaped(m_content.title());
    put("</title><style>");
    put(kSheet);
    put("</style></head><body>");
    writeHeader();
    bool inside = false;
    for (dom::Element* element = m_titleElement; element && !inside; element = dom::parentElement(element))
        inside = element == root;
    m_started = !inside;
    if (!inside && m_titleElement) {
        bool started = false;
        bool finished = false;
        writeLead(m_blocks[0].element, started, finished, 0);
        closeParagraph();
    }
    writeChildren(root, 0);
    closeParagraph();
    if (m_lastHeadingInk && m_lastHeadingInk == m_ink)
        m_output->resize(m_lastHeading);
    put("</body></html>");
}

}
