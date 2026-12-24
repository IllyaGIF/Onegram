#include "css/selector_matcher.h"
#include "dom/form_control.h"

#include <lexbor/dom/interfaces/character_data.h>

namespace mh::css {

namespace {

enum class Result : u8 {
    Matches,
    FailsLocally,
    FailsAllSiblings,
    FailsCompletely,
};

const char* const kCaseInsensitiveAttributes[] = {
    "accept", "accept-charset", "align", "alink", "axis", "bgcolor", "charset", "checked", "clear", "codetype", "color", "compact", "declare", "defer", "dir", "direction", "disabled", "enctype", "face", "frame", "hreflang", "http-equiv", "lang", "language", "link", "media", "method", "multiple", "nohref", "noresize", "noshade", "nowrap", "readonly", "rel", "rev", "rules", "scope", "scrolling", "selected", "shape", "target", "text", "type", "valign", "valuetype", "vlink",
};

bool equalsMaybeIgnoringCase(StringView a, StringView b, bool ignoreCase)
{
    return ignoreCase ? a.equalsIgnoringAsciiCase(b) : a == b;
}

bool startsWithMaybeIgnoringCase(StringView text, StringView prefix, bool ignoreCase)
{
    if (prefix.length() > text.length())
        return false;
    return equalsMaybeIgnoringCase(text.substring(0, prefix.length()), prefix, ignoreCase);
}

bool endsWithMaybeIgnoringCase(StringView text, StringView suffix, bool ignoreCase)
{
    if (suffix.length() > text.length())
        return false;
    return equalsMaybeIgnoringCase(text.substring(text.length() - suffix.length()), suffix, ignoreCase);
}

bool containsMaybeIgnoringCase(StringView text, StringView needle, bool ignoreCase)
{
    if (needle.length() > text.length())
        return false;
    for (usize start = 0; start + needle.length() <= text.length(); ++start) {
        if (equalsMaybeIgnoringCase(text.substring(start, needle.length()), needle, ignoreCase))
            return true;
    }
    return false;
}

bool isHtmlWhitespace(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\f' || c == '\r';
}

class Matcher {
public:
    explicit Matcher(MatchContext& context)
        : m_context(context)
    {
    }

    bool selector(const Selector& selector, dom::Element* element, dom::Element* anchor);
    bool list(const SelectorList& list, dom::Element* element);

private:
    dom::Element* selectorParent(dom::Element* element);
    Result from(const Selector& selector, u16 index, dom::Element* element, dom::Element* anchor);
    bool compound(const Selector& selector, const Compound& compound, dom::Element* element);
    bool simple(const SimpleSelector& simple, dom::Element* element);
    bool attribute(const SimpleSelector& simple, dom::Element* element);
    bool pseudoClass(const SimpleSelector& simple, dom::Element* element);
    bool nth(const SimpleSelector& simple, dom::Element* element, bool fromEnd, bool ofType);
    bool has(const SelectorList& list, dom::Element* element);
    bool hasSearch(const Selector& selector, dom::Element* anchor, dom::Node* root);
    bool relationHolds(Combinator relation, dom::Element* candidate, dom::Element* anchor);
    bool atomEquals(Atom a, Atom b) const;
    bool isLink(dom::Element* element);
    bool isTextInput(dom::Element* element);
    bool isReadWrite(dom::Element* element);
    bool isChecked(dom::Element* element);
    StringView language(dom::Element* element);
    bool isRightToLeft(dom::Element* element);

    MatchContext& m_context;
};

bool Matcher::atomEquals(Atom a, Atom b) const
{
    if (a == b)
        return true;
    if (!m_context.quirks || a.isNull() || b.isNull())
        return false;
    return m_context.atoms.string(a).equalsIgnoringAsciiCase(m_context.atoms.string(b));
}

bool Matcher::selector(const Selector& selector, dom::Element* element, dom::Element* anchor)
{
    if (selector.pseudoElement != m_context.pseudoElement)
        return false;
    return from(selector, 0, element, anchor) == Result::Matches;
}

bool Matcher::list(const SelectorList& list, dom::Element* element)
{
    PseudoElement saved = m_context.pseudoElement;
    m_context.pseudoElement = PseudoElement::None;
    bool matched = false;
    for (u32 index = 0; index < list.count && !matched; ++index) {
        if (list.selectors[index].pseudoElement == PseudoElement::None)
            matched = from(list.selectors[index], 0, element, nullptr) == Result::Matches;
    }
    m_context.pseudoElement = saved;
    return matched;
}

bool Matcher::relationHolds(Combinator relation, dom::Element* candidate, dom::Element* anchor)
{
    switch (relation) {
    case Combinator::Child:
        return dom::parentElement(candidate) == anchor;
    case Combinator::Descendant:
        for (dom::Element* parent = dom::parentElement(candidate); parent; parent = dom::parentElement(parent)) {
            if (parent == anchor)
                return true;
        }
        return false;
    case Combinator::NextSibling:
        return dom::previousElementSibling(candidate) == anchor;
    case Combinator::SubsequentSibling:
        for (dom::Element* sibling = dom::previousElementSibling(candidate); sibling; sibling = dom::previousElementSibling(sibling)) {
            if (sibling == anchor)
                return true;
        }
        return false;
    case Combinator::None:
        return candidate == anchor;
    }
    return false;
}

dom::Element* Matcher::selectorParent(dom::Element* element)
{
    if (element == m_context.shadowHost)
        return nullptr;
    if (dom::Element* parent = dom::parentElement(element))
        return parent;
    dom::Element* host = dom::shadowHost(element->node.parent);
    return host == m_context.shadowHost ? host : nullptr;
}

Result Matcher::from(const Selector& selector, u16 index, dom::Element* element, dom::Element* anchor)
{
    const Compound& current = selector.compounds[index];
    if (!compound(selector, current, element))
        return Result::FailsLocally;
    if (index + 1 >= selector.compoundCount) {
        if (!anchor)
            return Result::Matches;
        return relationHolds(selector.leadingCombinator, element, anchor) ? Result::Matches : Result::FailsCompletely;
    }
    switch (current.combinator) {
    case Combinator::Descendant:
        for (dom::Element* parent = selectorParent(element); parent; parent = selectorParent(parent)) {
            if (anchor && parent == anchor)
                return Result::FailsCompletely;
            Result result = from(selector, static_cast<u16>(index + 1), parent, anchor);
            if (result == Result::Matches || result == Result::FailsCompletely)
                return result;
        }
        return Result::FailsCompletely;
    case Combinator::Child: {
        dom::Element* parent = selectorParent(element);
        if (!parent || (anchor && parent == anchor))
            return Result::FailsCompletely;
        return from(selector, static_cast<u16>(index + 1), parent, anchor);
    }
    case Combinator::NextSibling: {
        dom::Element* previous = dom::previousElementSibling(element);
        if (!previous || (anchor && previous == anchor))
            return Result::FailsAllSiblings;
        return from(selector, static_cast<u16>(index + 1), previous, anchor);
    }
    case Combinator::SubsequentSibling:
        for (dom::Element* previous = dom::previousElementSibling(element); previous; previous = dom::previousElementSibling(previous)) {
            if (anchor && previous == anchor)
                return Result::FailsAllSiblings;
            Result result = from(selector, static_cast<u16>(index + 1), previous, anchor);
            if (result == Result::Matches || result == Result::FailsAllSiblings || result == Result::FailsCompletely)
                return result;
        }
        return Result::FailsAllSiblings;
    case Combinator::None:
        return Result::Matches;
    }
    return Result::FailsCompletely;
}

bool Matcher::compound(const Selector& selector, const Compound& current, dom::Element* element)
{
    for (u16 offset = 0; offset < current.count; ++offset) {
        const SimpleSelector& part = selector.simples[current.first + offset];
        if (element == m_context.shadowHost && (part.kind != SimpleKind::PseudoClass || static_cast<PseudoClass>(part.detail) != PseudoClass::Host))
            return false;
        if (!simple(part, element))
            return false;
    }
    return true;
}

bool Matcher::simple(const SimpleSelector& simple, dom::Element* element)
{
    const dom::ElementData* data = dom::data(element);
    switch (simple.kind) {
    case SimpleKind::Universal:
        return true;
    case SimpleKind::Tag:
        if (m_context.xmlDocument)
            return dom::localName(element) == m_context.atoms.string(simple.atom);
        return data && data->tag == simple.name;
    case SimpleKind::Id:
        return data && atomEquals(data->id, simple.atom);
    case SimpleKind::Class:
        if (!data)
            return false;
        for (u32 index = 0; index < data->classCount; ++index) {
            if (atomEquals(data->classes[index], simple.atom))
                return true;
        }
        return false;
    case SimpleKind::Attribute:
        return attribute(simple, element);
    case SimpleKind::PseudoClass:
        return pseudoClass(simple, element);
    case SimpleKind::Nesting:
        if (!simple.list)
            return element == m_context.scope || (!m_context.scope && !dom::parentElement(element));
        return list(*simple.list, element);
    }
    return false;
}

bool Matcher::attribute(const SimpleSelector& simple, dom::Element* element)
{
    StringView name = m_context.atoms.string(m_context.xmlDocument ? simple.atom : simple.name);
    lxb_dom_attr_t* attr = nullptr;
    if (m_context.xmlDocument) {
        for (auto* candidate = element->first_attr; candidate; candidate = candidate->next) {
            if (candidate->node.ns != LXB_NS__UNDEF)
                continue;
            size_t length = 0;
            const auto* raw = lxb_dom_attr_local_name(candidate, &length);
            if (name == StringView(reinterpret_cast<const char*>(raw), length)) {
                attr = candidate;
                break;
            }
        }
    } else {
        attr = dom::attributeNamed(element, name);
    }
    if (!attr)
        return false;
    AttributeMatch match = static_cast<AttributeMatch>(simple.detail);
    if (match == AttributeMatch::Exists)
        return true;
    size_t length = 0;
    const lxb_char_t* raw = lxb_dom_attr_value(attr, &length);
    StringView value = raw ? StringView(reinterpret_cast<const char*>(raw), length) : StringView("", 0);
    bool ignoreCase = simple.caseInsensitive;
    if (!ignoreCase && !m_context.xmlDocument && dom::isHtml(element)) {
        for (const char* entry : kCaseInsensitiveAttributes) {
            if (name == StringView::fromCString(entry)) {
                ignoreCase = true;
                break;
            }
        }
    }
    StringView expected = simple.value;
    switch (match) {
    case AttributeMatch::Exists:
        return true;
    case AttributeMatch::Equals:
        return equalsMaybeIgnoringCase(value, expected, ignoreCase);
    case AttributeMatch::Includes: {
        if (expected.isEmpty())
            return false;
        for (char c : expected) {
            if (isHtmlWhitespace(c))
                return false;
        }
        usize start = 0;
        while (start < value.length()) {
            while (start < value.length() && isHtmlWhitespace(value[start]))
                ++start;
            usize end = start;
            while (end < value.length() && !isHtmlWhitespace(value[end]))
                ++end;
            if (end > start && equalsMaybeIgnoringCase(value.substring(start, end - start), expected, ignoreCase))
                return true;
            start = end;
        }
        return false;
    }
    case AttributeMatch::DashMatch:
        if (!startsWithMaybeIgnoringCase(value, expected, ignoreCase))
            return false;
        return value.length() == expected.length() || value[expected.length()] == '-';
    case AttributeMatch::Prefix:
        return !expected.isEmpty() && startsWithMaybeIgnoringCase(value, expected, ignoreCase);
    case AttributeMatch::Suffix:
        return !expected.isEmpty() && endsWithMaybeIgnoringCase(value, expected, ignoreCase);
    case AttributeMatch::Substring:
        return !expected.isEmpty() && containsMaybeIgnoringCase(value, expected, ignoreCase);
    }
    return false;
}

bool Matcher::nth(const SimpleSelector& simple, dom::Element* element, bool fromEnd, bool ofType)
{
    const dom::ElementData* data = dom::data(element);
    i64 position = 1;
    dom::Element* sibling = fromEnd ? dom::nextElementSibling(element) : dom::previousElementSibling(element);
    while (sibling) {
        bool counts;
        if (ofType) {
            const dom::ElementData* other = dom::data(sibling);
            counts = data && other && other->tag == data->tag && sibling->node.ns == element->node.ns;
        } else if (simple.list) {
            counts = list(*simple.list, sibling);
        } else {
            counts = true;
        }
        if (counts)
            ++position;
        sibling = fromEnd ? dom::nextElementSibling(sibling) : dom::previousElementSibling(sibling);
    }
    if (simple.list && !ofType && !list(*simple.list, element))
        return false;
    i64 a = simple.a;
    i64 b = simple.b;
    if (a == 0)
        return position == b;
    i64 difference = position - b;
    if (difference % a != 0)
        return false;
    return difference / a >= 0;
}

bool Matcher::isLink(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    u32 tag = dom::tagId(element);
    return (tag == LXB_TAG_A || tag == LXB_TAG_AREA) && dom::hasAttribute(element, "href");
}

bool Matcher::isTextInput(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    u32 tag = dom::tagId(element);
    if (tag == LXB_TAG_TEXTAREA)
        return true;
    if (tag != LXB_TAG_INPUT)
        return false;
    StringView type = dom::attribute(element, "type");
    if (type.isEmpty())
        return true;
    const char* const textTypes[] = { "text", "search", "url", "tel", "email", "password", "date", "month", "week", "time", "datetime-local", "number" };
    for (const char* entry : textTypes) {
        if (type.equalsIgnoringAsciiCase(StringView::fromCString(entry)))
            return true;
    }
    return false;
}

bool Matcher::isReadWrite(dom::Element* element)
{
    if (isTextInput(element))
        return !dom::hasAttribute(element, "readonly") && !dom::formControlDisabled(element);
    for (dom::Element* current = element; current; current = dom::parentElement(current)) {
        if (!dom::isHtml(current))
            return false;
        if (dom::hasAttribute(current, "contenteditable")) {
            StringView value = dom::attribute(current, "contenteditable");
            return !value.equalsIgnoringAsciiCase("false");
        }
    }
    return false;
}

bool Matcher::isChecked(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    const dom::ElementData* data = dom::data(element);
    u32 tag = dom::tagId(element);
    if (tag == LXB_TAG_INPUT) {
        StringView type = dom::attribute(element, "type");
        if (!type.equalsIgnoringAsciiCase("checkbox") && !type.equalsIgnoringAsciiCase("radio"))
            return false;
        if (data && (data->state & dom::kStateCheckedOverride))
            return data->state & dom::kStateChecked;
        return dom::hasAttribute(element, "checked");
    }
    if (tag == LXB_TAG_OPTION) {
        if (data && (data->state & dom::kStateCheckedOverride))
            return data->state & dom::kStateChecked;
        return dom::hasAttribute(element, "selected");
    }
    return false;
}

StringView Matcher::language(dom::Element* element)
{
    for (dom::Element* current = element; current; current = dom::parentElement(current)) {
        if (dom::hasAttribute(current, "xml:lang"))
            return dom::attribute(current, "xml:lang");
        if (dom::hasAttribute(current, "lang"))
            return dom::attribute(current, "lang");
    }
    return StringView();
}

bool Matcher::isRightToLeft(dom::Element* element)
{
    for (dom::Element* current = element; current; current = dom::parentElement(current)) {
        if (!dom::isHtml(current))
            continue;
        StringView dir = dom::attribute(current, "dir");
        if (dir.equalsIgnoringAsciiCase("rtl"))
            return true;
        if (dir.equalsIgnoringAsciiCase("ltr"))
            return false;
    }
    return false;
}

bool Matcher::hasSearch(const Selector& selector, dom::Element* anchor, dom::Node* root)
{
    for (dom::Node* node = root->first_child; node; node = node->next) {
        if (!dom::isElement(node))
            continue;
        dom::Element* candidate = dom::asElement(node);
        if (from(selector, 0, candidate, anchor) == Result::Matches)
            return true;
        if (hasSearch(selector, anchor, node))
            return true;
    }
    return false;
}

bool Matcher::has(const SelectorList& list, dom::Element* element)
{
    PseudoElement saved = m_context.pseudoElement;
    m_context.pseudoElement = PseudoElement::None;
    bool matched = false;
    for (u32 index = 0; index < list.count && !matched; ++index) {
        const Selector& relative = list.selectors[index];
        if (relative.pseudoElement != PseudoElement::None)
            continue;
        if (relative.leadingCombinator == Combinator::Child || relative.leadingCombinator == Combinator::Descendant) {
            matched = hasSearch(relative, element, dom::asNode(element));
            continue;
        }
        for (dom::Element* sibling = dom::nextElementSibling(element); sibling && !matched; sibling = dom::nextElementSibling(sibling)) {
            if (from(relative, 0, sibling, element) == Result::Matches)
                matched = true;
            else if (hasSearch(relative, element, dom::asNode(sibling)))
                matched = true;
            if (relative.leadingCombinator == Combinator::NextSibling)
                break;
        }
    }
    m_context.pseudoElement = saved;
    return matched;
}

bool Matcher::pseudoClass(const SimpleSelector& simple, dom::Element* element)
{
    const dom::ElementData* data = dom::data(element);
    u32 state = data ? data->state : 0;
    PseudoClass kind = static_cast<PseudoClass>(simple.detail);
    switch (kind) {
    case PseudoClass::Root:
        return element->node.parent && element->node.parent->type == LXB_DOM_NODE_TYPE_DOCUMENT;
    case PseudoClass::Empty:
        for (dom::Node* child = element->node.first_child; child; child = child->next) {
            if (child->type == LXB_DOM_NODE_TYPE_ELEMENT)
                return false;
            if (child->type == LXB_DOM_NODE_TYPE_TEXT || child->type == LXB_DOM_NODE_TYPE_CDATA_SECTION) {
                const lxb_dom_character_data_t* text = reinterpret_cast<const lxb_dom_character_data_t*>(child);
                if (text->data.length)
                    return false;
            }
        }
        return true;
    case PseudoClass::FirstChild:
        return !dom::previousElementSibling(element);
    case PseudoClass::LastChild:
        return !dom::nextElementSibling(element);
    case PseudoClass::OnlyChild:
        return !dom::previousElementSibling(element) && !dom::nextElementSibling(element);
    case PseudoClass::FirstOfType: {
        for (dom::Element* sibling = dom::previousElementSibling(element); sibling; sibling = dom::previousElementSibling(sibling)) {
            const dom::ElementData* other = dom::data(sibling);
            if (data && other && other->tag == data->tag && sibling->node.ns == element->node.ns)
                return false;
        }
        return true;
    }
    case PseudoClass::LastOfType: {
        for (dom::Element* sibling = dom::nextElementSibling(element); sibling; sibling = dom::nextElementSibling(sibling)) {
            const dom::ElementData* other = dom::data(sibling);
            if (data && other && other->tag == data->tag && sibling->node.ns == element->node.ns)
                return false;
        }
        return true;
    }
    case PseudoClass::OnlyOfType: {
        SimpleSelector first {};
        first.kind = SimpleKind::PseudoClass;
        first.detail = static_cast<u8>(PseudoClass::FirstOfType);
        SimpleSelector last = first;
        last.detail = static_cast<u8>(PseudoClass::LastOfType);
        return pseudoClass(first, element) && pseudoClass(last, element);
    }
    case PseudoClass::NthChild:
        return nth(simple, element, false, false);
    case PseudoClass::NthLastChild:
        return nth(simple, element, true, false);
    case PseudoClass::NthOfType:
        return nth(simple, element, false, true);
    case PseudoClass::NthLastOfType:
        return nth(simple, element, true, true);
    case PseudoClass::Host: {
        if (m_context.shadowHost != element)
            return false;
        if (!simple.list)
            return true;
        MatchContext argumentContext = m_context;
        argumentContext.shadowHost = nullptr;
        return matchesSelectorList(*simple.list, element, argumentContext);
    }
    case PseudoClass::Not:
        return !list(*simple.list, element);
    case PseudoClass::Is:
    case PseudoClass::Where:
        return list(*simple.list, element);
    case PseudoClass::Has:
        return has(*simple.list, element);
    case PseudoClass::Link:
        return isLink(element) && !(state & dom::kStateVisited);
    case PseudoClass::AnyLink:
        return isLink(element);
    case PseudoClass::Visited:
        return isLink(element) && (state & dom::kStateVisited);
    case PseudoClass::Hover:
        return state & dom::kStateHover;
    case PseudoClass::Active:
        return state & dom::kStateActive;
    case PseudoClass::Focus:
        return state & dom::kStateFocus;
    case PseudoClass::FocusVisible:
        return state & dom::kStateFocusVisible;
    case PseudoClass::FocusWithin:
        return state & (dom::kStateFocus | dom::kStateFocusWithin);
    case PseudoClass::Target:
        return state & dom::kStateTarget;
    case PseudoClass::Checked:
        return isChecked(element);
    case PseudoClass::Disabled:
        return dom::formControlDisabled(element);
    case PseudoClass::Enabled:
        return dom::canBeDisabled(element) && !dom::formControlDisabled(element);
    case PseudoClass::Required:
    case PseudoClass::Optional: {
        if (!dom::isHtml(element))
            return false;
        u32 tag = dom::tagId(element);
        if (tag != LXB_TAG_INPUT && tag != LXB_TAG_SELECT && tag != LXB_TAG_TEXTAREA)
            return false;
        bool required = dom::hasAttribute(element, "required");
        return kind == PseudoClass::Required ? required : !required;
    }
    case PseudoClass::ReadOnly:
        return dom::isHtml(element) && !isReadWrite(element);
    case PseudoClass::ReadWrite:
        return dom::isHtml(element) && isReadWrite(element);
    case PseudoClass::PlaceholderShown: {
        if (!isTextInput(element) || !dom::hasAttribute(element, "placeholder"))
            return false;
        Vector<char> value;
        dom::formControlValue(element, value);
        return value.isEmpty();
    }
    case PseudoClass::Default:
        if (!dom::isHtml(element))
            return false;
        if (dom::tagId(element) == LXB_TAG_INPUT)
            return dom::hasAttribute(element, "checked");
        if (dom::tagId(element) == LXB_TAG_OPTION)
            return dom::hasAttribute(element, "selected");
        return false;
    case PseudoClass::Indeterminate:
        if (state & dom::kStateIndeterminate)
            return true;
        return dom::isHtml(element) && dom::tagId(element) == LXB_TAG_PROGRESS && !dom::hasAttribute(element, "value");
    case PseudoClass::Valid:
    case PseudoClass::Invalid:
    case PseudoClass::InRange:
    case PseudoClass::OutOfRange: {
        if (!dom::isHtml(element))
            return false;
        const u32 tag = dom::tagId(element);
        if (!dom::isFormControl(element) && tag != LXB_TAG_FORM && tag != LXB_TAG_FIELDSET)
            return false;
        auto* document = static_cast<dom::Document*>(element->node.owner_document->user);
        if (!document)
            return false;
        const u32 flags = document->formState(element);
        switch (kind) {
        case PseudoClass::Valid: return flags & dom::FormValid;
        case PseudoClass::Invalid: return flags & dom::FormInvalid;
        case PseudoClass::InRange: return flags & dom::FormInRange;
        case PseudoClass::OutOfRange: return flags & dom::FormOutOfRange;
        default: break;
        }
        return false;
    }
    case PseudoClass::Lang: {
        StringView language = this->language(element);
        StringView wanted = simple.value;
        if (wanted == StringView("*"))
            return !language.isEmpty();
        if (!startsWithMaybeIgnoringCase(language, wanted, true))
            return false;
        return language.length() == wanted.length() || language[wanted.length()] == '-';
    }
    case PseudoClass::Dir:
        return isRightToLeft(element) == simple.value.equalsIgnoringAsciiCase("rtl");
    case PseudoClass::Scope:
        if (m_context.scope)
            return element == m_context.scope;
        return element->node.parent && element->node.parent->type == LXB_DOM_NODE_TYPE_DOCUMENT;
    case PseudoClass::Defined:
        return true;
    case PseudoClass::Autofill:
        return state & dom::kStateAutofill;
    case PseudoClass::Playing:
        return state & dom::kStatePlaying;
    case PseudoClass::Paused: {
        if (!dom::isHtml(element))
            return false;
        u32 tag = dom::tagId(element);
        return (tag == LXB_TAG_AUDIO || tag == LXB_TAG_VIDEO) && !(state & dom::kStatePlaying);
    }
    case PseudoClass::Fullscreen:
        return state & dom::kStateFullscreen;
    case PseudoClass::Modal:
        return state & dom::kStateModal;
    case PseudoClass::PopoverOpen:
        return state & dom::kStatePopoverOpen;
    case PseudoClass::Never:
        return false;
    }
    return false;
}

}

bool matchesSelector(const Selector& selector, dom::Element* element, MatchContext& context)
{
    Matcher matcher(context);
    return matcher.selector(selector, element, nullptr);
}

bool matchesSelectorList(const SelectorList& list, dom::Element* element, MatchContext& context)
{
    for (u32 index = 0; index < list.count; ++index) {
        if (matchesSelector(list.selectors[index], element, context))
            return true;
    }
    return false;
}

}
