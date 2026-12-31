#include "script/selector_query.h"

#include "css/syntax.h"
#include "css/tokenizer.h"

namespace mh::script {

SelectorQuery::SelectorQuery(StringView text)
    : m_arena(Pool::Script, 512)
{
    m_text.append(text.data(), text.length());
}

SelectorQuery* SelectorQuery::parse(StringView text, AtomTable& atoms)
{
    auto* query = constructAt<SelectorQuery>(static_cast<SelectorQuery*>(memory::allocate(Pool::Script, sizeof(SelectorQuery))), text);
    css::TokenList tokens;
    css::tokenize(query->text(), query->m_arena, tokens);
    u32 begin = 0;
    u32 end = static_cast<u32>(tokens.size());
    while (end > begin && (tokens[end - 1].type == css::TokenType::EndOfFile || tokens[end - 1].type == css::TokenType::Whitespace))
        --end;
    while (begin < end && tokens[begin].type == css::TokenType::Whitespace)
        ++begin;
    css::SelectorParseContext parse { query->m_arena, atoms };
    query->m_list = begin < end ? css::parseSelectorList(tokens, css::TokenRange { begin, end }, parse) : nullptr;
    if (!query->m_list) {
        destroy(query);
        return nullptr;
    }
    for (u32 index = 0; index < query->m_list->count; ++index)
        query->m_keys.push(keyFor(query->m_list->selectors[index], atoms));
    return query;
}

void SelectorQuery::destroy(SelectorQuery* query)
{
    destroyAt(query);
    memory::deallocate(Pool::Script, query, sizeof(SelectorQuery));
}

static u32 attributeNameMark(StringView name)
{
    return lxb_dom_attr_name_mark(reinterpret_cast<const lxb_char_t*>(name.data()), name.length());
}

SelectorQuery::Key SelectorQuery::keyFor(const css::Selector& selector, const AtomTable& atoms)
{
    Key best;
    if (!selector.compoundCount || selector.pseudoElement != css::PseudoElement::None)
        return best;
    const css::Compound& compound = selector.compounds[0];
    for (u16 offset = 0; offset < compound.count; ++offset) {
        const css::SimpleSelector& simple = selector.simples[compound.first + offset];
        Key key;
        switch (simple.kind) {
        case css::SimpleKind::Id:
            key.kind = KeyKind::Id;
            key.atom = simple.atom;
            key.attributeMark = attributeNameMark("id");
            break;
        case css::SimpleKind::Class:
            key.kind = KeyKind::Class;
            key.atom = simple.atom;
            key.attributeMark = attributeNameMark("class");
            key.classMark = dom::classMark(simple.atom);
            break;
        case css::SimpleKind::Attribute:
            key.kind = KeyKind::Attribute;
            key.atom = simple.name;
            key.equals = static_cast<css::AttributeMatch>(simple.detail) == css::AttributeMatch::Equals;
            key.value = simple.value;
            if (const StringView name = atoms.string(simple.name); !name.isEmpty())
                key.attributeMark = attributeNameMark(name);
            break;
        case css::SimpleKind::Tag:
            key.kind = KeyKind::Tag;
            key.atom = simple.name;
            break;
        default:
            continue;
        }
        key.sufficient = key.kind != KeyKind::Attribute && selector.compoundCount == 1 && compound.count == 1 && !selector.relative;
        if (best.kind == KeyKind::None || (best.kind == KeyKind::Tag && key.kind != KeyKind::Tag)
            || (best.kind != KeyKind::Id && key.kind == KeyKind::Id))
            best = key;
    }
    return best;
}

SelectorQuery::Matcher::Matcher(const SelectorQuery& query, const Target& target)
    : m_query(query)
    , m_target(target)
    , m_context { target.document.atoms() }
{
    m_context.quirks = target.owner->compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
    m_context.xmlDocument = target.owner->type == LXB_DOM_DOCUMENT_DTYPE_XML;
    m_context.scope = target.scope;
    m_keysUsable = !m_context.quirks && !m_context.xmlDocument;
}

u32 SelectorQuery::Matcher::requiredMarks() const
{
    if (!m_keysUsable)
        return 0;
    u32 marks = 0;
    for (const Key& key : m_query.m_keys) {
        if (!key.attributeMark)
            return 0;
        marks |= key.attributeMark;
    }
    return marks;
}

bool SelectorQuery::Matcher::mayMatch() const
{
    if (!m_keysUsable)
        return true;
    for (const Key& key : m_query.m_keys) {
        if (key.kind != KeyKind::Tag || m_target.document.hasMetTag(key.atom))
            return true;
    }
    return false;
}

bool SelectorQuery::Matcher::passes(const Key& key, dom::Element* element)
{
    switch (key.kind) {
    case KeyKind::None:
        return true;
    case KeyKind::Tag: {
        const auto* data = dom::data(element);
        return data && data->tag == key.atom;
    }
    case KeyKind::Id: {
        if (!element->attr_id)
            return false;
        const auto* data = dom::data(element);
        return data && data->id == key.atom;
    }
    case KeyKind::Class: {
        if (!(element->class_marks & key.classMark))
            return false;
        const auto* data = element->attr_class ? dom::data(element) : nullptr;
        for (u32 index = 0; data && index < data->classCount; ++index) {
            if (data->classes[index] == key.atom)
                return true;
        }
        return false;
    }
    case KeyKind::Attribute: {
        if (!element->first_attr || (key.attributeMark && !(element->attr_names & key.attributeMark)))
            return false;
        if (!dom::isHtml(element) || element->node.owner_document->attrs != m_target.document.raw()->dom_document.attrs)
            return true;
        if (!m_attributeResolved || m_query.m_keys.size() > 1) {
            const StringView name = m_target.document.atoms().string(key.atom);
            m_attribute = lxb_dom_attr_data_by_local_name(element->node.owner_document->attrs,
                reinterpret_cast<const lxb_char_t*>(name.data()), name.length());
            m_attributeResolved = true;
        }
        for (auto* attribute = element->first_attr; attribute; attribute = attribute->next) {
            if (attribute->node.owner_document->attrs != element->node.owner_document->attrs)
                return true;
            if (!m_attribute || (attribute->node.local_name != m_attribute->attr_id && attribute->qualified_name != m_attribute->attr_id))
                continue;
            if (!key.equals)
                return true;
            const usize length = attribute->value ? attribute->value->length : 0;
            return length == key.value.length() && (!length || StringView(reinterpret_cast<const char*>(attribute->value->data), length).equalsIgnoringAsciiCase(key.value));
        }
        return false;
    }
    }
    return true;
}

bool SelectorQuery::Matcher::matches(dom::Element* element)
{
    const css::SelectorList& list = *m_query.m_list;
    for (u32 index = 0; index < list.count; ++index) {
        const Key& key = m_query.m_keys[index];
        if (m_keysUsable) {
            if (!passes(key, element))
                continue;
            if (key.sufficient)
                return true;
        }
        m_target.document.ensureData(element);
        if (css::matchesSelector(list.selectors[index], element, m_context))
            return true;
    }
    return false;
}

Atom SelectorQuery::wantedId(const Target& target) const
{
    const bool plain = target.owner->compat_mode != LXB_DOM_DOCUMENT_CMODE_QUIRKS && target.owner->type != LXB_DOM_DOCUMENT_DTYPE_XML;
    return plain && m_keys.size() == 1 && m_keys[0].kind == KeyKind::Id && m_keys[0].sufficient ? m_keys[0].atom : Atom();
}

bool SelectorQuery::matches(dom::Element* element, const Target& target) const
{
    return Matcher(*this, target).matches(element);
}

const SelectorQuery* SelectorCache::find(StringView text, AtomTable& atoms)
{
    if (m_atoms != &atoms) {
        clear();
        m_atoms = &atoms;
    }
    if (auto** cached = m_queries.find(text))
        return *cached;
    SelectorQuery* query = SelectorQuery::parse(text, atoms);
    if (!query)
        return nullptr;
    if (m_queries.size() >= kMaximumEntries)
        clear();
    m_queries.set(query->text(), query);
    return query;
}

void SelectorCache::clear()
{
    m_queries.forEach([](const StringView&, SelectorQuery*& query) { SelectorQuery::destroy(query); });
    m_queries.clear();
}

}
