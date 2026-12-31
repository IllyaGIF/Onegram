#include "style/match_reuse.h"

#include <string.h>

#include "dom/form_control.h"
#include "style/presentational_hints.h"

namespace mh::style {

namespace {

bool matchesByOwnState(dom::Element* element, const dom::ElementData& data)
{
    if (data.id || data.shadowRoot || element->node.owner_document->type == LXB_DOM_DOCUMENT_DTYPE_XML)
        return false;
    if (!dom::isHtml(element))
        return true;
    const u32 tag = dom::tagId(element);
    return !dom::isFormControl(element) && tag != LXB_TAG_FORM && tag != LXB_TAG_FIELDSET;
}

u32 attributeHash(const lxb_dom_attr_t* attribute)
{
    constexpr usize kHashedTail = 32;
    const u32 name = static_cast<u32>(attribute->node.local_name);
    if (!attribute->value || !attribute->value->length)
        return mixHash(name);
    const usize length = attribute->value->length;
    const usize hashed = length < kHashedTail ? length : kHashedTail;
    const u32 tail = hashBytes(reinterpret_cast<const char*>(attribute->value->data) + length - hashed, hashed);
    return combineHash(combineHash(name, static_cast<u32>(length)), tail);
}

bool sameValue(const lxb_dom_attr_t* a, const lxb_dom_attr_t* b)
{
    const usize length = a->value ? a->value->length : 0;
    return length == (b->value ? b->value->length : 0) && (!length || !memcmp(a->value->data, b->value->data, length));
}

}

void MatchReuse::begin(const RuleSet& rules, const AtomTable& atoms)
{
    m_rules = &rules;
    m_atoms = &atoms;
    m_distinct = 0;
    m_comparesClassAttribute = rules.attributeDependents(atoms.find("class")) != nullptr;
    m_comparesStyleAttribute = rules.attributeDependents(atoms.find("style")) != nullptr;
}

void MatchReuse::end()
{
    m_families = {};
    m_blocks = {};
    m_index.clear();
    m_relevance.clear();
}

MatchReuse::Relevance MatchReuse::relevanceOf(lxb_dom_attr_t* attribute)
{
    if (attribute->node.local_name == LXB_DOM_ATTR_CLASS)
        return m_comparesClassAttribute ? Relevance::Always : Relevance::None;
    if (attribute->node.local_name == LXB_DOM_ATTR_STYLE)
        return m_comparesStyleAttribute ? Relevance::Always : Relevance::None;
    const u64 key = attribute->node.local_name;
    if (const Relevance* known = m_relevance.find(key))
        return *known;
    size_t length = 0;
    const auto* raw = lxb_dom_attr_local_name(attribute, &length);
    const StringView name(reinterpret_cast<const char*>(raw), length);
    const Atom atom = m_atoms->findAsciiLowercase(name);
    Relevance relevance = Relevance::Always;
    if (!atom || !m_rules->attributeDependents(atom)) {
        if (name.startsWith("data-") || name.startsWith("aria-"))
            relevance = Relevance::None;
        else if (isSvgDrawingAttribute(name))
            relevance = Relevance::OutsideSvg;
    }
    m_relevance.set(key, relevance);
    return relevance;
}

lxb_dom_attr_t* MatchReuse::firstRelevant(dom::Element* element)
{
    return nextRelevant(element, element->first_attr);
}

lxb_dom_attr_t* MatchReuse::nextRelevant(dom::Element* element, lxb_dom_attr_t* attribute)
{
    const Relevance required = element->node.ns == LXB_NS_SVG ? Relevance::Always : Relevance::OutsideSvg;
    while (attribute && relevanceOf(attribute) < required)
        attribute = attribute->next;
    return attribute;
}

bool MatchReuse::sameKin(dom::Element* a, dom::Element* b)
{
    const dom::ElementData& first = *dom::data(a);
    const dom::ElementData& second = *dom::data(b);
    if (a->node.local_name != b->node.local_name || a->node.ns != b->node.ns || first.state != second.state || first.classCount != second.classCount)
        return false;
    for (u32 index = 0; index < first.classCount; ++index) {
        if (first.classes[index] != second.classes[index])
            return false;
    }
    lxb_dom_attr_t* left = firstRelevant(a);
    lxb_dom_attr_t* right = firstRelevant(b);
    for (; left && right; left = nextRelevant(a, left->next), right = nextRelevant(b, right->next)) {
        if (left->node.local_name != right->node.local_name || left->node.ns != right->node.ns || !sameValue(left, right))
            return false;
    }
    return left == right;
}

Kin MatchReuse::kinOf(dom::Element* element, const dom::Node* renderedParent, Kin parent)
{
    const dom::ElementData& data = *dom::data(element);
    if (element->node.parent != renderedParent || !matchesByOwnState(element, data))
        return distinct();
    u32 key = combineHash(mixHash(parent), static_cast<u32>(element->node.local_name));
    key = combineHash(key, data.state);
    for (u32 index = 0; index < data.classCount; ++index)
        key = combineHash(key, DefaultHash<Atom>::hash(data.classes[index]));
    for (auto* attribute = firstRelevant(element); attribute; attribute = nextRelevant(element, attribute->next))
        key = combineHash(key, attributeHash(attribute));
    Kin& head = *m_index.add(key, kUnknownKin).value;
    for (Kin kin = head; kin; kin = m_families[kin - 1].next) {
        const Family& family = m_families[kin - 1];
        if (family.parent == parent && sameKin(family.element, element))
            return kin;
    }
    if (m_families.size() >= kMaximumFamilies)
        return distinct();
    m_families.push(Family { element, parent, head });
    head = static_cast<Kin>(m_families.size());
    return head;
}

bool MatchReuse::recall(Kin kin, Vector<MatchedBlock, Pool::Style>& matches) const
{
    if (!kin || (kin & kDistinctKin) || !m_families[kin - 1].known)
        return false;
    const Family& family = m_families[kin - 1];
    matches.append(m_blocks.data() + family.first, family.count);
    return true;
}

void MatchReuse::remember(Kin kin, const Vector<MatchedBlock, Pool::Style>& matches)
{
    if (!kin || (kin & kDistinctKin))
        return;
    Family& family = m_families[kin - 1];
    family.first = static_cast<u32>(m_blocks.size());
    family.count = static_cast<u32>(matches.size());
    family.known = true;
    m_blocks.append(matches.data(), matches.size());
}

}
