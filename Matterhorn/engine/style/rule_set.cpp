#include "style/rule_set.h"

#include "style/style_types.h"

#include <string.h>

namespace mh::style {

namespace {

constexpr usize kMaximumDependentSubjects = 256;

u32 originIndex(CascadeOrigin origin)
{
    return static_cast<u32>(origin);
}

SubjectKey compoundKey(const css::Selector& selector, u16 index)
{
    SubjectKey key;
    const css::Compound& compound = selector.compounds[index];
    for (u16 offset = 0; offset < compound.count; ++offset) {
        const css::SimpleSelector& simple = selector.simples[compound.first + offset];
        switch (simple.kind) {
        case css::SimpleKind::Id:
            key.id = simple.atom;
            break;
        case css::SimpleKind::Class:
            if (key.className.isNull())
                key.className = simple.atom;
            break;
        case css::SimpleKind::Tag:
            key.tag = simple.name;
            break;
        default:
            break;
        }
    }
    return key;
}

SubjectKey subjectKey(const css::Selector& selector)
{
    return compoundKey(selector, 0);
}

bool rootOnly(const css::Selector& selector)
{
    const css::Compound& subject = selector.compounds[0];
    if (!subject.count)
        return false;
    for (u16 offset = 0; offset < subject.count; ++offset) {
        const css::SimpleSelector& simple = selector.simples[subject.first + offset];
        if (simple.kind != css::SimpleKind::PseudoClass || static_cast<css::PseudoClass>(simple.detail) != css::PseudoClass::Root)
            return false;
    }
    return true;
}

u32 requiredStates(css::PseudoClass kind)
{
    switch (kind) {
    case css::PseudoClass::Hover:
        return dom::kStateHover;
    case css::PseudoClass::Active:
        return dom::kStateActive;
    case css::PseudoClass::Focus:
        return dom::kStateFocus;
    case css::PseudoClass::FocusVisible:
        return dom::kStateFocusVisible;
    case css::PseudoClass::FocusWithin:
        return dom::kStateFocus | dom::kStateFocusWithin;
    case css::PseudoClass::Target:
        return dom::kStateTarget;
    case css::PseudoClass::Autofill:
        return dom::kStateAutofill;
    case css::PseudoClass::Playing:
        return dom::kStatePlaying;
    case css::PseudoClass::Fullscreen:
        return dom::kStateFullscreen;
    case css::PseudoClass::FullscreenAncestor:
        return dom::kStateFullscreenAncestor;
    case css::PseudoClass::Modal:
        return dom::kStateModal;
    case css::PseudoClass::PopoverOpen:
        return dom::kStatePopoverOpen;
    default:
        return 0;
    }
}

bool collectAlternativeTags(const css::SelectorList& list, Vector<Atom, Pool::Style>& tags)
{
    for (u32 index = 0; index < list.count; ++index) {
        const Atom tag = subjectKey(list.selectors[index]).tag;
        if (!tag)
            return false;
        bool known = false;
        for (Atom existing : tags)
            known |= existing == tag;
        if (!known)
            tags.push(tag);
    }
    return !tags.isEmpty();
}

bool selectorListsEqual(const css::SelectorList* first, const css::SelectorList* second);

bool selectorsEqual(const css::Selector& first, const css::Selector& second)
{
    if (first.specificity != second.specificity || first.compoundCount != second.compoundCount || first.pseudoElement != second.pseudoElement
        || first.relative != second.relative || first.leadingCombinator != second.leadingCombinator || !selectorListsEqual(first.cueList, second.cueList)
        || first.innerSubject != second.innerSubject || !selectorListsEqual(first.innerList, second.innerList))
        return false;
    for (u16 index = 0; index < first.compoundCount; ++index) {
        const css::Compound& a = first.compounds[index];
        const css::Compound& b = second.compounds[index];
        if (a.count != b.count || a.combinator != b.combinator)
            return false;
        for (u16 offset = 0; offset < a.count; ++offset) {
            const css::SimpleSelector& x = first.simples[a.first + offset];
            const css::SimpleSelector& y = second.simples[b.first + offset];
            if (x.kind != y.kind || x.detail != y.detail || x.name != y.name || x.atom != y.atom || x.a != y.a || x.b != y.b
                || x.caseInsensitive != y.caseInsensitive || x.anyNamespace != y.anyNamespace || x.value != y.value || !selectorListsEqual(x.list, y.list))
                return false;
        }
    }
    return true;
}

bool selectorListsEqual(const css::SelectorList* first, const css::SelectorList* second)
{
    if (first == second)
        return true;
    if (!first || !second || first->count != second->count)
        return false;
    for (u32 index = 0; index < first->count; ++index) {
        if (!selectorsEqual(first->selectors[index], second->selectors[index]))
            return false;
    }
    return true;
}

bool blocksEqual(const css::DeclarationBlock& first, const css::DeclarationBlock& second)
{
    if (first.count != second.count)
        return false;
    if (first.baseUrl != second.baseUrl && (!first.baseUrl || !second.baseUrl || *first.baseUrl != *second.baseUrl))
        return false;
    for (u32 index = 0; index < first.count; ++index) {
        const css::Declaration& a = first.items[index];
        const css::Declaration& b = second.items[index];
        if (a.property != b.property || a.flags != b.flags || a.name != b.name || !valuesEqual(a.value, b.value))
            return false;
    }
    return true;
}

bool repeats(const RuleData& earlier, const RuleData& later)
{
    return earlier.origin == later.origin && earlier.layerOrder == later.layerOrder
        && earlier.condition == later.condition && earlier.flags == later.flags && selectorsEqual(*earlier.selector, *later.selector)
        && blocksEqual(earlier.rule->block, later.rule->block);
}

void appendRule(Vector<RuleData, Pool::Style>& rules, const RuleData& data)
{
    if (!rules.isEmpty() && repeats(rules.last(), data))
        rules.last() = data;
    else
        rules.push(data);
}

}

void RuleIndex::addUnkeyed(const RuleData& data)
{
    const css::Selector& selector = *data.selector;
    const css::Compound& subject = selector.compounds[0];
    for (u16 offset = 0; offset < subject.count; ++offset) {
        const css::SimpleSelector& simple = selector.simples[subject.first + offset];
        if (simple.kind == css::SimpleKind::Attribute) {
            for (AttributeRules& entry : m_attributes) {
                if (entry.name == simple.name) {
                    appendRule(entry.rules, data);
                    return;
                }
            }
            AttributeRules entry;
            entry.name = simple.name;
            entry.rules.push(data);
            m_attributes.push(move(entry));
            return;
        }
        if (simple.kind != css::SimpleKind::PseudoClass)
            continue;
        const css::PseudoClass kind = static_cast<css::PseudoClass>(simple.detail);
        if (kind == css::PseudoClass::Root) {
            appendRule(m_root, data);
            return;
        }
        if (kind == css::PseudoClass::Link || kind == css::PseudoClass::AnyLink || kind == css::PseudoClass::Visited) {
            appendRule(m_links, data);
            return;
        }
        if (const u32 states = requiredStates(kind)) {
            m_states |= states;
            appendRule(m_stateful, data);
            return;
        }
        if (kind == css::PseudoClass::Is || kind == css::PseudoClass::Where) {
            Vector<Atom, Pool::Style> tags;
            if (simple.list && collectAlternativeTags(*simple.list, tags)) {
                for (Atom tag : tags)
                    appendRule(*m_tags.add(tag).value, data);
                return;
            }
        }
    }
    appendRule(m_universal, data);
}

void RuleIndex::add(const RuleData& data)
{
    ++m_count;
    const SubjectKey key = subjectKey(*data.selector);
    if (key.id) {
        appendRule(*m_ids.add(key.id).value, data);
    } else if (key.className) {
        appendRule(*m_classes.add(key.className).value, data);
    } else if (key.tag) {
        appendRule(*m_tags.add(key.tag).value, data);
    } else {
        addUnkeyed(data);
    }
}

bool CompoundChanges::add(const css::Selector& selector, u16 compound, u8 change)
{
    const SubjectKey key = compoundKey(selector, compound);
    if (key.id)
        m_ids.add(key.id, u8 { 0 }).value[0] |= change;
    else if (key.className)
        m_classes.add(key.className, u8 { 0 }).value[0] |= change;
    else if (key.tag)
        m_tags.add(key.tag, u8 { 0 }).value[0] |= change;
    else
        return false;
    return true;
}

u8 CompoundChanges::change(const dom::ElementData& data) const
{
    u8 result = 0;
    if (data.id) {
        if (const u8* value = m_ids.find(data.id))
            result |= *value;
    }
    for (u32 index = 0; index < data.classCount; ++index) {
        if (const u8* value = m_classes.find(data.classes[index]))
            result |= *value;
    }
    if (data.tag) {
        if (const u8* value = m_tags.find(data.tag))
            result |= *value;
    }
    return result;
}

void CompoundChanges::clear()
{
    m_ids.clear();
    m_classes.clear();
    m_tags.clear();
}

bool RelationalAnchor::accepts(const dom::ElementData& data) const
{
    switch (kind) {
    case DependentSubject::Kind::Id:
        return data.id == name;
    case DependentSubject::Kind::Class:
        for (u32 index = 0; index < data.classCount; ++index) {
            if (data.classes[index] == name)
                return true;
        }
        return false;
    case DependentSubject::Kind::Tag:
        return data.tag == name;
    default:
        return true;
    }
}

void RelationalDependents::add(const SubjectKey& key, const css::SelectorList& argument, bool subject, bool precedesSiblings)
{
    RelationalAnchor anchor { Atom(), DependentSubject::Kind::Any, subject ? u8 { 0 } : u8 { dom::kStyleChangeSubtree }, precedesSiblings, false };
    if (key.id) {
        anchor.name = key.id;
        anchor.kind = DependentSubject::Kind::Id;
    } else if (key.className) {
        anchor.name = key.className;
        anchor.kind = DependentSubject::Kind::Class;
    } else if (key.tag) {
        anchor.name = key.tag;
        anchor.kind = DependentSubject::Kind::Tag;
    }
    for (u32 index = 0; index < argument.count; ++index) {
        const css::Combinator leading = argument.selectors[index].leadingCombinator;
        anchor.followedByArgument |= leading == css::Combinator::NextSibling || leading == css::Combinator::SubsequentSibling;
    }
    u32 position = 0;
    while (position < m_anchors.size() && !(m_anchors[position] == anchor))
        ++position;
    if (position == m_anchors.size())
        m_anchors.push(anchor);
    note(argument, position);
}

void RelationalDependents::clear()
{
    m_anchors.clear();
    m_ids.clear();
    m_classes.clear();
    m_tags.clear();
    m_attributes.clear();
    m_states.clear();
    m_structures.clear();
}

void RelationalDependents::note(const css::SelectorList& list, u32 anchor)
{
    const auto addTo = [anchor](Anchors& anchors) {
        for (u32 known : anchors) {
            if (known == anchor)
                return;
        }
        anchors.push(anchor);
    };
    for (u32 index = 0; index < list.count; ++index) {
        const css::Selector& selector = list.selectors[index];
        bool dependsOnStructure = selector.leadingCombinator == css::Combinator::NextSibling;
        for (u16 compound = 0; compound < selector.compoundCount; ++compound) {
            const css::Compound& current = selector.compounds[compound];
            dependsOnStructure |= current.combinator == css::Combinator::NextSibling;
            bool named = false;
            for (u16 offset = 0; offset < current.count; ++offset) {
                const css::SimpleSelector& simple = selector.simples[current.first + offset];
                if (simple.list)
                    note(*simple.list, anchor);
                switch (simple.kind) {
                case css::SimpleKind::Id:
                    addTo(*m_ids.add(simple.atom).value);
                    named = true;
                    break;
                case css::SimpleKind::Class:
                    addTo(*m_classes.add(simple.atom).value);
                    named = true;
                    break;
                case css::SimpleKind::Tag:
                    addTo(*m_tags.add(simple.name).value);
                    named = true;
                    break;
                case css::SimpleKind::Attribute:
                    addTo(*m_attributes.add(simple.name).value);
                    named = true;
                    break;
                case css::SimpleKind::Universal:
                case css::SimpleKind::Part:
                    break;
                case css::SimpleKind::Nesting:
                    addTo(m_states);
                    dependsOnStructure = true;
                    break;
                case css::SimpleKind::PseudoClass:
                    switch (static_cast<css::PseudoClass>(simple.detail)) {
                    case css::PseudoClass::Is:
                    case css::PseudoClass::Where:
                        named = true;
                        break;
                    case css::PseudoClass::Not:
                    case css::PseudoClass::Has:
                        break;
                    case css::PseudoClass::Hover:
                    case css::PseudoClass::Active:
                    case css::PseudoClass::Focus:
                    case css::PseudoClass::FocusVisible:
                    case css::PseudoClass::FocusWithin:
                        addTo(m_states);
                        break;
                    default:
                        addTo(m_states);
                        dependsOnStructure = true;
                        break;
                    }
                    break;
                }
            }
            dependsOnStructure |= !named;
        }
        if (dependsOnStructure)
            addTo(m_structures);
    }
}

void RelationalDependents::collect(const Anchors* anchors, Collected& collected) const
{
    if (!anchors || collected.affected.anchors.size() == m_anchors.size())
        return;
    for (const Anchors* source : collected.sources) {
        if (source == anchors)
            return;
    }
    collected.sources.push(anchors);
    const usize previous = collected.affected.anchors.size();
    for (u32 anchor : *anchors) {
        bool known = false;
        for (usize index = 0; index < previous && !known; ++index)
            known = collected.affected.anchors[index] == anchor;
        if (known)
            continue;
        collected.affected.anchors.push(anchor);
        collected.affected.followedByArgument |= m_anchors[anchor].followedByArgument;
    }
}

AffectedAnchors RelationalDependents::affectedByAnything() const
{
    AffectedAnchors affected;
    for (u32 index = 0; index < m_anchors.size(); ++index) {
        affected.anchors.push(index);
        affected.followedByArgument |= m_anchors[index].followedByArgument;
    }
    return affected;
}

AffectedAnchors RelationalDependents::affectedByClasses(const dom::ElementData& data, const Atom* previous, u32 previousCount, Atom classAttribute) const
{
    Collected collected;
    if (isEmpty())
        return move(collected.affected);
    collect(m_attributes, classAttribute, collected);
    const auto collectMissing = [&](const Atom* names, u32 count, const Atom* others, u32 otherCount) {
        for (u32 index = 0; index < count; ++index) {
            bool shared = false;
            for (u32 other = 0; other < otherCount; ++other)
                shared |= others[other] == names[index];
            if (!shared)
                collect(m_classes, names[index], collected);
        }
    };
    collectMissing(previous, previousCount, data.classes, data.classCount);
    collectMissing(data.classes, data.classCount, previous, previousCount);
    return move(collected.affected);
}

AffectedAnchors RelationalDependents::affectedByAttribute(Atom name, bool changesState) const
{
    Collected collected;
    if (isEmpty())
        return move(collected.affected);
    if (name)
        collect(m_attributes, name, collected);
    if (changesState)
        collect(&m_states, collected);
    return move(collected.affected);
}

AffectedAnchors RelationalDependents::affectedByState() const
{
    Collected collected;
    collect(&m_states, collected);
    return move(collected.affected);
}

AffectedAnchors RelationalDependents::affectedByTree(dom::Node* root, const AtomTable& atoms) const
{
    Collected collected;
    if (isEmpty())
        return move(collected.affected);
    collect(&m_structures, collected);
    for (dom::Node* node = root; node && collected.affected.anchors.size() < m_anchors.size(); node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        const dom::ElementData* data = dom::data(dom::asElement(node));
        if (!data)
            return affectedByAnything();
        collect(m_tags, data->tag, collected);
        if (data->id)
            collect(m_ids, data->id, collected);
        for (u32 index = 0; index < data->classCount; ++index)
            collect(m_classes, data->classes[index], collected);
        if (dom::asElement(node)->first_attr) {
            m_attributes.forEach([&](Atom name, const Anchors& anchors) {
                if (dom::attributeNamed(dom::asElement(node), atoms.string(name)))
                    collect(&anchors, collected);
            });
        }
    }
    return move(collected.affected);
}

void RequiredAncestors::add(Atom name)
{
    if (!name)
        return;
    for (Atom& entry : names) {
        if (entry == name)
            return;
        if (!entry) {
            entry = name;
            return;
        }
    }
}

void RequiredAncestors::add(const RequiredAncestors& other)
{
    for (Atom name : other.names)
        add(name);
}

static bool carriesName(const dom::ElementData& data, Atom name)
{
    if (data.id == name || data.tag == name)
        return true;
    for (u32 index = 0; index < data.classCount; ++index) {
        if (data.classes[index] == name)
            return true;
    }
    return false;
}

bool RequiredAncestors::surround(dom::Element* element) const
{
    u32 missing = 0;
    for (u32 index = 0; index < kCapacity && names[index]; ++index)
        missing |= 1u << index;
    for (dom::Element* ancestor = missing ? dom::parentElement(element) : nullptr; ancestor && missing; ancestor = dom::parentElement(ancestor)) {
        const dom::ElementData* data = dom::data(ancestor);
        for (u32 index = 0; data && index < kCapacity; ++index) {
            if ((missing & (1u << index)) && carriesName(*data, names[index]))
                missing &= ~(1u << index);
        }
    }
    return !missing;
}

static RequiredAncestors requiredAncestors(const css::Selector& selector, u16 compound)
{
    RequiredAncestors ancestors;
    for (u16 index = compound; index + 1 < selector.compoundCount; ++index) {
        const css::Combinator relation = selector.compounds[index].combinator;
        if (relation != css::Combinator::Descendant && relation != css::Combinator::Child)
            continue;
        const SubjectKey key = compoundKey(selector, index + 1);
        ancestors.add(key.id ? key.id : key.className ? key.className : key.tag);
    }
    return ancestors;
}

static Atom subjectAttribute(const css::Selector& selector)
{
    const css::Compound& subject = selector.compounds[0];
    for (u16 offset = 0; offset < subject.count; ++offset) {
        const css::SimpleSelector& simple = selector.simples[subject.first + offset];
        if (simple.kind == css::SimpleKind::Attribute)
            return simple.name;
    }
    return Atom();
}

static u32 subjectStates(const css::Selector& selector)
{
    const css::Compound& subject = selector.compounds[0];
    for (u16 offset = 0; offset < subject.count; ++offset) {
        const css::SimpleSelector& simple = selector.simples[subject.first + offset];
        if (simple.kind != css::SimpleKind::PseudoClass)
            continue;
        if (const u32 states = requiredStates(static_cast<css::PseudoClass>(simple.detail)))
            return states;
    }
    return 0;
}

bool DependentSubject::accepts(dom::Element* element, const dom::ElementData& data, const AtomTable& atoms) const
{
    switch (kind) {
    case Kind::Any:
        return true;
    case Kind::State:
        return data.state & states;
    case Kind::Attribute:
        return dom::attributeNamed(element, atoms.string(name)) != nullptr;
    case Kind::Id:
        return data.id == name;
    case Kind::Class:
        for (u32 index = 0; index < data.classCount; ++index) {
            if (data.classes[index] == name)
                return true;
        }
        return false;
    case Kind::Tag:
        return data.tag == name;
    }
    return true;
}

void SelectorDependents::add(const css::Selector* subject, u8 reach, const RequiredAncestors& ancestors)
{
    m_reach |= reach;
    const bool everyElement = m_tracks == Tracks::EveryElement;
    const u8 tracked = (everyElement ? reach : reach & ~kDependentSelf) & ~m_undescribedReach;
    if (!tracked)
        return;
    if (!subject) {
        m_undescribedReach |= tracked;
        return;
    }
    using Kind = DependentSubject::Kind;
    const SubjectKey key = subjectKey(*subject);
    Atom name = key.id ? key.id : key.className ? key.className : key.tag;
    Kind kind = key.id ? Kind::Id : key.className ? Kind::Class : key.tag ? Kind::Tag : Kind::Any;
    const u32 states = kind == Kind::Any ? subjectStates(*subject) : 0;
    if (states) {
        kind = Kind::State;
    } else if (kind == Kind::Any) {
        name = subjectAttribute(*subject);
        if (name)
            kind = Kind::Attribute;
    }
    for (DependentSubject& known : m_subjects) {
        if (known.name != name || known.kind != kind || known.states != states)
            continue;
        if (known.ancestors == ancestors) {
            known.reach |= tracked;
            return;
        }
    }
    if (m_subjects.size() >= kMaximumDependentSubjects) {
        m_undescribedReach |= tracked;
        return;
    }
    m_subjects.push({ name, states, kind, tracked, ancestors });
}

void SelectorDependents::clear()
{
    m_subjects.clear();
    m_reach = 0;
    m_undescribedReach = 0;
}

ActiveDependents::ActiveDependents(const SelectorDependents& dependents, dom::Element* ancestorsOf, bool distinguishesSubjects, const AtomTable& atoms)
    : atoms(atoms)
{
    if (!distinguishesSubjects) {
        reach = everyElementReach = dependents.trackedReach();
        return;
    }
    reach = everyElementReach = dependents.undescribedReach();
    for (const DependentSubject& subject : dependents.subjects()) {
        if (ancestorsOf && !subject.ancestors.surround(ancestorsOf))
            continue;
        reach |= subject.reach;
        if (subject.kind == DependentSubject::Kind::Any)
            everyElementReach |= subject.reach;
        else
            subjects.push(&subject);
    }
}

u8 ActiveDependents::reachOf(dom::Element* element, const dom::ElementData& data) const
{
    u8 result = everyElementReach;
    for (const DependentSubject* subject : subjects) {
        if (subject->accepts(element, data, atoms))
            result |= subject->reach;
    }
    return result;
}

void AddedRules::note(const css::Selector& selector)
{
    if (selector.pseudoElement == css::PseudoElement::Cue) {
        cues = true;
        return;
    }
    for (u16 index = 0; index < selector.compoundCount; ++index) {
        const bool inside = index || selector.innerSubject == css::InnerSubject::Part;
        if (compounds.add(selector, index, inside ? dom::kStyleChangeSubtree : dom::kStyleChangeSelf))
            return;
        if (!inside && rootOnly(selector)) {
            root = true;
            return;
        }
        const css::Combinator relation = selector.compounds[index].combinator;
        if (relation != css::Combinator::Descendant && relation != css::Combinator::Child)
            break;
    }
    everyElement = true;
}

void AddedRules::clear()
{
    scopes.clear();
    compounds.clear();
    everyElement = false;
    root = false;
    keyframes = false;
    cues = false;
}

void RuleIndex::clear()
{
    m_ids.clear();
    m_classes.clear();
    m_tags.clear();
    m_universal.clear();
    m_root.clear();
    m_links.clear();
    m_stateful.clear();
    m_attributes.clear();
    m_states = 0;
    m_count = 0;
}

void RuleSet::clear()
{
    m_element.clear();
    for (RuleIndex& index : m_pseudo)
        index.clear();
    m_part.clear();
    m_scoped.clear();
    releaseSheetRules();
    m_presentPseudos = 0;
    m_authorPseudos = 0;
    m_keyframes.clear();
    m_fontFaces.clear();
    m_properties.clear();
    for (u32 origin = 0; origin < 3; ++origin) {
        m_layers[origin].clear();
        m_layerOrders[origin].clear();
    }
    m_position = 0;
    m_ruleCount = 0;
    m_viewportMedia = false;
    m_containerQueries = false;
    m_untrackedRelationalSelectors = false;
    m_siblingListSelectors = false;
    m_relationalDependents.clear();
    m_classDependents.clear();
    m_attributeDependents.clear();
    m_focusDependents.clear();
    m_focusWithinDependents.clear();
    m_formControlDependents.clear();
    m_siblingDependents.clear();
    m_firstChildDependents.clear();
    m_emptyDependents.clear();
    m_lastChildDependents.clear();
    m_leadingPositionDependents.clear();
    m_trailingPositionDependents.clear();
    m_languageDependents.clear();
    m_linkDependents.clear();
    m_scopedRules = false;
    m_styleAttributeSelectors = false;
    m_formStateSelectors = false;
    m_customStateSelectors = false;
}

static bool containsRelational(const css::SelectorList& list)
{
    for (u32 index = 0; index < list.count; ++index) {
        const css::Selector& selector = list.selectors[index];
        for (u16 compound = 0; compound < selector.compoundCount; ++compound) {
            const css::Compound& current = selector.compounds[compound];
            for (u16 offset = 0; offset < current.count; ++offset) {
                const css::SimpleSelector& simple = selector.simples[current.first + offset];
                if (simple.kind == css::SimpleKind::PseudoClass && static_cast<css::PseudoClass>(simple.detail) == css::PseudoClass::Has)
                    return true;
                if (simple.list && containsRelational(*simple.list))
                    return true;
            }
        }
    }
    return false;
}

void RuleSet::noteSiblingList(const css::SelectorList* list)
{
    if (!list)
        return;
    m_siblingListSelectors = true;
    m_untrackedRelationalSelectors |= containsRelational(*list);
}

static bool matchedByKey(const css::Selector& selector)
{
    if (selector.compoundCount != 1 || selector.compounds[0].count != 1)
        return false;
    const css::SimpleKind kind = selector.simples[selector.compounds[0].first].kind;
    return kind == css::SimpleKind::Id || kind == css::SimpleKind::Class || kind == css::SimpleKind::Tag || kind == css::SimpleKind::Universal;
}

static bool dependsOnFormControl(const css::SimpleSelector& simple)
{
    if (simple.kind == css::SimpleKind::Attribute)
        return true;
    if (simple.kind != css::SimpleKind::PseudoClass)
        return false;
    switch (static_cast<css::PseudoClass>(simple.detail)) {
    case css::PseudoClass::Checked:
    case css::PseudoClass::Disabled:
    case css::PseudoClass::Enabled:
    case css::PseudoClass::Required:
    case css::PseudoClass::Optional:
    case css::PseudoClass::ReadOnly:
    case css::PseudoClass::ReadWrite:
    case css::PseudoClass::PlaceholderShown:
    case css::PseudoClass::Default:
    case css::PseudoClass::Indeterminate:
    case css::PseudoClass::Valid:
    case css::PseudoClass::Invalid:
    case css::PseudoClass::InRange:
    case css::PseudoClass::OutOfRange:
    case css::PseudoClass::Dir:
    case css::PseudoClass::Autofill:
    case css::PseudoClass::Defined:
    case css::PseudoClass::State:
        return true;
    default:
        return false;
    }
}

static bool matchesSameElement(const css::SimpleSelector& simple)
{
    if (simple.kind != css::SimpleKind::PseudoClass)
        return false;
    const auto pseudo = static_cast<css::PseudoClass>(simple.detail);
    return pseudo == css::PseudoClass::Is || pseudo == css::PseudoClass::Where || pseudo == css::PseudoClass::Not;
}

void RuleSet::noteSelectorFeatures(const css::Selector& selector, Atom styleAttribute, bool subject, bool relative, bool precedesSibling, u8 dependents, const css::Selector* subjectSelector, const RequiredAncestors& outerAncestors, const SubjectKey& outerKey)
{
    for (u16 compound = 0; compound < selector.compoundCount; ++compound) {
        const css::Compound& current = selector.compounds[compound];
        const css::Combinator relation = compound ? selector.compounds[compound - 1].combinator : css::Combinator::None;
        const bool beforeSibling = relation == css::Combinator::NextSibling || relation == css::Combinator::SubsequentSibling;
        precedesSibling |= beforeSibling;
        const bool subjectCompound = relative || (subject && compound == 0);
        const bool beforeSubject = compound == 1 && !(dependents & kDependentAnySibling);
        const css::Combinator nearerRelation = compound > 1 ? selector.compounds[compound - 2].combinator : css::Combinator::None;
        const bool nearerSibling = nearerRelation == css::Combinator::NextSibling || nearerRelation == css::Combinator::SubsequentSibling;
        const bool reachesOnlyNext = relation == css::Combinator::NextSibling && (beforeSubject || (compound > 1 && !nearerSibling));
        const u8 compoundDependents = relative || !compound ? dependents
            : !beforeSibling ? kDependentSubtree : reachesOnlyNext ? kDependentNextSibling : kDependentSiblings;
        RequiredAncestors ancestors = requiredAncestors(selector, compound);
        if (!compound)
            ancestors.add(outerAncestors);
        const bool precedesSubject = beforeSibling || (!relative && (compoundDependents & kDependentAnySibling));
        if (precedesSubject)
            m_siblingDependents.add(subjectSelector, compoundDependents, ancestors);
        const u8 positionReach = compoundDependents ? compoundDependents : kDependentSelf;
        const auto elementKey = [&] {
            const SubjectKey key = compoundKey(selector, compound);
            return !compound && key.isEmpty() ? outerKey : key;
        };
        for (u16 offset = 0; offset < current.count; ++offset) {
            const css::SimpleSelector& simple = selector.simples[current.first + offset];
            if (simple.kind == css::SimpleKind::Attribute && simple.name == styleAttribute)
                m_styleAttributeSelectors = true;
            if (simple.kind == css::SimpleKind::Class)
                m_classDependents.add(simple.atom).value->add(subjectSelector, compoundDependents, ancestors);
            else if (simple.kind == css::SimpleKind::Attribute)
                m_attributeDependents.add(simple.name).value->add(subjectSelector, compoundDependents, ancestors);
            if (precedesSubject && dependsOnFormControl(simple))
                m_formControlDependents.add(subjectSelector, compoundDependents, ancestors);
            if (simple.kind == css::SimpleKind::PseudoClass) {
                switch (static_cast<css::PseudoClass>(simple.detail)) {
                case css::PseudoClass::Has:
                    if (!relative)
                        m_relationalDependents.add(elementKey(), *simple.list, subjectCompound, precedesSibling);
                    break;
                case css::PseudoClass::Focus:
                case css::PseudoClass::FocusVisible:
                    m_focusDependents.add(subjectSelector, compoundDependents | kDependentSelf, ancestors);
                    break;
                case css::PseudoClass::FocusWithin:
                    m_focusWithinDependents.add(subjectSelector, compoundDependents | kDependentSelf, ancestors);
                    break;
                case css::PseudoClass::Valid:
                case css::PseudoClass::Invalid:
                case css::PseudoClass::InRange:
                case css::PseudoClass::OutOfRange:
                    m_formStateSelectors = true;
                    break;
                case css::PseudoClass::Defined:
                case css::PseudoClass::State:
                    m_customStateSelectors = true;
                    break;
                case css::PseudoClass::NthChild:
                    noteSiblingList(simple.list);
                    m_leadingPositionDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::NthLastChild:
                    noteSiblingList(simple.list);
                    m_trailingPositionDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::Empty:
                    m_emptyDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::FirstChild:
                    m_firstChildDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::FirstOfType:
                case css::PseudoClass::NthOfType:
                    m_leadingPositionDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::LastChild:
                    m_lastChildDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::LastOfType:
                case css::PseudoClass::NthLastOfType:
                    m_trailingPositionDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::OnlyChild:
                    m_firstChildDependents.add(subjectSelector, positionReach, ancestors);
                    m_lastChildDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::OnlyOfType:
                    m_leadingPositionDependents.add(subjectSelector, positionReach, ancestors);
                    m_trailingPositionDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::Dir:
                case css::PseudoClass::Lang:
                    m_languageDependents.add(subjectSelector, positionReach, ancestors);
                    break;
                case css::PseudoClass::Link:
                case css::PseudoClass::AnyLink:
                case css::PseudoClass::Visited:
                    m_linkDependents.add(subjectSelector, compoundDependents, ancestors);
                    break;
                default:
                    break;
                }
            }
            if (simple.list) {
                const bool relational = relative || (simple.kind == css::SimpleKind::PseudoClass && static_cast<css::PseudoClass>(simple.detail) == css::PseudoClass::Has);
                const bool sameElement = !relational && matchesSameElement(simple);
                for (u32 index = 0; index < simple.list->count; ++index)
                    noteSelectorFeatures(simple.list->selectors[index], styleAttribute, subjectCompound, relational, precedesSibling,
                        relational ? kDependentSubtree | kDependentSiblings : compoundDependents, relational ? nullptr : subjectSelector, relational ? RequiredAncestors {} : ancestors, sameElement ? elementKey() : SubjectKey {});
            }
        }
    }
}

u32 RuleSet::layerNode(CascadeOrigin origin, Atom qualified, AtomTable& atoms)
{
    Vector<LayerNode, Pool::Style>& layers = m_layers[originIndex(origin)];
    if (layers.isEmpty()) {
        LayerNode root;
        root.parent = 0;
        root.order = kUnlayeredOrder;
        layers.push(static_cast<LayerNode&&>(root));
    }
    StringView name = atoms.string(qualified);
    u32 current = 0;
    usize start = 0;
    while (start <= name.length()) {
        usize dot = name.find('.', start);
        usize end = dot == StringView::kNotFound ? name.length() : dot;
        Atom prefix = atoms.intern(name.substring(0, end));
        u32 found = 0;
        for (u32 child : layers[current].children) {
            if (layers[child].name == prefix) {
                found = child;
                break;
            }
        }
        if (!found) {
            LayerNode node;
            node.name = prefix;
            node.parent = current;
            node.order = 0;
            layers.push(static_cast<LayerNode&&>(node));
            found = static_cast<u32>(layers.size() - 1);
            layers[current].children.push(found);
        }
        current = found;
        if (dot == StringView::kNotFound)
            break;
        start = dot + 1;
    }
    return current;
}

void RuleSet::assignLayerOrders()
{
    for (u32 origin = 0; origin < 3; ++origin) {
        Vector<LayerNode, Pool::Style>& layers = m_layers[origin];
        if (layers.isEmpty())
            continue;
        u16 counter = 0;
        Vector<u32, Pool::Style> stack;
        Vector<u32, Pool::Style> cursor;
        stack.push(0);
        cursor.push(0);
        while (!stack.isEmpty()) {
            u32 node = stack.last();
            u32& next = cursor.last();
            if (next < layers[node].children.size()) {
                u32 child = layers[node].children[next++];
                stack.push(child);
                cursor.push(0);
                continue;
            }
            stack.pop();
            cursor.pop();
            if (node == 0)
                continue;
            layers[node].order = counter < kUnlayeredOrder - 1 ? ++counter : static_cast<u16>(kUnlayeredOrder - 1);
            m_layerOrders[origin].set(layers[node].name, layers[node].order);
        }
    }
}

Atom RuleSet::qualify(Atom prefix, Atom name, AtomTable& atoms) const
{
    if (prefix.isNull())
        return name;
    StringView first = atoms.string(prefix);
    StringView second = atoms.string(name);
    char buffer[512];
    usize length = 0;
    usize take = first.length() < 255 ? first.length() : 255;
    memcpy(buffer, first.data(), take);
    length = take;
    buffer[length++] = '.';
    take = second.length() < 255 ? second.length() : 255;
    memcpy(buffer + length, second.data(), take);
    length += take;
    return atoms.intern(StringView(buffer, length));
}

u16 RuleSet::layerOrder(const SheetEntry& entry, u16 layer, AtomTable& atoms) const
{
    Atom name;
    if (layer != 0 && layer <= entry.sheet->layerNames.size())
        name = qualify(entry.layer, entry.sheet->layerNames[layer - 1], atoms);
    else
        name = entry.layer;
    if (name.isNull())
        return kUnlayeredOrder;
    const u16* order = m_layerOrders[originIndex(entry.origin)].find(name);
    return order ? *order : kUnlayeredOrder;
}

bool RuleSet::conditionsActive(const css::RuleCondition* condition, const css::MediaEnvironment& environment, u8& flags) const
{
    for (const css::RuleCondition* current = condition; current; current = current->parent) {
        switch (current->type) {
        case css::RuleConditionType::Media:
            if (!css::evaluateMediaQueryList(current->media, environment))
                return false;
            break;
        case css::RuleConditionType::Container:
            flags |= kRuleRuntimeCondition;
            break;
        case css::RuleConditionType::StartingStyle:
            flags |= kRuleStartingStyle | kRuleRuntimeCondition;
            break;
        case css::RuleConditionType::Scope:
            flags |= kRuleScoped | kRuleRuntimeCondition;
            break;
        }
    }
    return true;
}

void RuleSet::addStyleRules(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, SheetRules* scoped, AddedRules* added)
{
    const CascadeOrigin origin = entry.origin;
    const Atom styleAttribute = atoms.find("style");
    u32& positions = scoped ? scoped->positions : m_position;
    for (const css::StyleRule& rule : entry.sheet->styleRules) {
        for (const css::RuleCondition* current = rule.condition; current; current = current->parent) {
            if (current->type == css::RuleConditionType::Media && css::mediaQueryUsesViewport(current->media))
                m_viewportMedia = true;
            if (current->type == css::RuleConditionType::Container)
                m_containerQueries = true;
            if (current->type == css::RuleConditionType::Scope)
                m_scopedRules = true;
        }
        u8 flags = 0;
        if (!conditionsActive(rule.condition, environment, flags))
            continue;
        u16 order = layerOrder(entry, rule.layer, atoms);
        u32 position = positions++;
        for (u32 index = 0; index < rule.selectors->count; ++index) {
            const css::Selector& selector = rule.selectors->selectors[index];
            const bool slotted = selector.innerSubject == css::InnerSubject::Slotted;
            const bool part = selector.innerSubject == css::InnerSubject::Part;
            if (slotted && !entry.treeScope)
                continue;
            RuleData data;
            data.rule = &rule;
            data.selector = &selector;
            data.condition = rule.condition;
            data.specificity = selector.specificity;
            data.position = position;
            memcpy(data.ancestorHashes, selector.ancestorHashes, sizeof(data.ancestorHashes));
            data.layerOrder = order;
            data.origin = origin;
            data.flags = matchedByKey(selector) ? flags | kRuleMatchedByKey : flags;
            data.pseudoElement = selector.pseudoElement;
            const bool styledInside = selector.pseudoElement == css::PseudoElement::Cue || slotted || part;
            if (slotted || part) {
                const css::Selector& inner = selector.innerList->selectors[0];
                noteSelectorFeatures(inner, styleAttribute, true, false, false, 0, &inner, {}, {});
                m_presentPseudos |= slotted ? kSlottedRules : kPartRules;
            }
            noteSelectorFeatures(selector, styleAttribute, true, false, false, styledInside ? kDependentSubtree : u8 { 0 }, styledInside ? nullptr : &selector, {}, {});
            const bool pseudo = selector.pseudoElement != css::PseudoElement::None;
            if (pseudo) {
                const u32 present = 1u << static_cast<u32>(selector.pseudoElement);
                m_presentPseudos |= present;
                if (origin != CascadeOrigin::UserAgent)
                    m_authorPseudos |= present;
            }
            if (scoped) {
                (slotted ? scoped->slotted : part ? scoped->part : pseudo ? scoped->pseudo : scoped->element).add(data);
                ++scoped->count;
                continue;
            }
            if (added)
                added->note(selector);
            (part ? m_part : pseudo ? m_pseudo[static_cast<u32>(selector.pseudoElement)] : m_element).add(data);
            ++m_ruleCount;
        }
    }
}

void RuleSet::addScopedSheet(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules* added)
{
    auto known = m_sheetRules.add(SheetRulesKey { entry.sheet, entry.layer }, nullptr);
    if (!*known.value) {
        *known.value = constructAt<SheetRules>(memory::allocate(Pool::Style, sizeof(SheetRules)));
        addStyleRules(entry, environment, atoms, *known.value, nullptr);
    }
    const SheetRules& rules = **known.value;
    const u32 firstPosition = m_position;
    m_position += rules.positions;
    m_ruleCount += rules.count;
    if (!rules.count)
        return;
    m_scoped.add(entry.treeScope).value->push({ &rules, firstPosition });
    if (added)
        added->scopes.set(entry.treeScope, true);
}

void RuleSet::releaseSheetRules()
{
    m_sheetRules.forEach([](const SheetRulesKey&, SheetRules* rules) {
        destroyAt(rules);
        memory::deallocate(Pool::Style, rules, sizeof(SheetRules));
    });
    m_sheetRules.clear();
}

void RuleSet::addSheet(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules* added)
{
    const css::StyleSheet& sheet = *entry.sheet;
    const CascadeOrigin origin = entry.origin;
    if (entry.treeScope)
        addScopedSheet(entry, environment, atoms, added);
    else
        addStyleRules(entry, environment, atoms, nullptr, added);
    for (const css::KeyframesRule& rule : sheet.keyframes) {
        u8 flags = 0;
        if (!conditionsActive(rule.condition, environment, flags))
            continue;
        u16 order = layerOrder(entry, rule.layer, atoms);
        KeyframesEntry entry { &rule, order, origin };
        KeyframesEntry* existing = m_keyframes.find(rule.name);
        if (!existing || static_cast<u32>(existing->origin) < static_cast<u32>(origin) || (existing->origin == origin && existing->layerOrder <= order)) {
            m_keyframes.set(rule.name, entry);
            if (added)
                added->keyframes = true;
        }
    }
    for (const css::FontFaceRule& rule : sheet.fontFaces) {
        u8 flags = 0;
        if (!conditionsActive(rule.condition, environment, flags))
            continue;
        m_fontFaces.push(FontFaceEntry { &rule, layerOrder(entry, rule.layer, atoms), origin });
        if (added)
            added->everyElement = true;
    }
    for (const css::PropertyRule& rule : sheet.properties) {
        m_properties.set(rule.name, &rule);
        if (added)
            added->everyElement = true;
    }
}

void RuleSet::build(const SheetEntry* sheets, u32 count, const css::MediaEnvironment& environment, AtomTable& atoms)
{
    clear();
    for (u32 index = 0; index < count; ++index) {
        const SheetEntry& entry = sheets[index];
        if (entry.media && !css::evaluateMediaQueryList(entry.media, environment))
            continue;
        if (entry.layer)
            layerNode(entry.origin, entry.layer, atoms);
        for (Atom name : entry.sheet->layerNames)
            layerNode(entry.origin, qualify(entry.layer, name, atoms), atoms);
    }
    assignLayerOrders();
    for (u32 index = 0; index < count; ++index) {
        const SheetEntry& entry = sheets[index];
        if (entry.media && css::mediaQueryUsesViewport(entry.media))
            m_viewportMedia = true;
        if (entry.media && !css::evaluateMediaQueryList(entry.media, environment))
            continue;
        addSheet(entry, environment, atoms, nullptr);
    }
}

bool RuleSet::append(const SheetEntry* sheets, u32 count, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules& added)
{
    for (u32 index = 0; index < count; ++index) {
        if (sheets[index].layer || !sheets[index].sheet->layerNames.isEmpty())
            return false;
    }
    for (u32 index = 0; index < count; ++index) {
        const SheetEntry& entry = sheets[index];
        if (entry.media && css::mediaQueryUsesViewport(entry.media))
            m_viewportMedia = true;
        if (entry.media && !css::evaluateMediaQueryList(entry.media, environment))
            continue;
        addSheet(entry, environment, atoms, &added);
    }
    return true;
}

void RuleSet::noteRules(const SheetEntry& entry, const css::MediaEnvironment& environment, AddedRules& changes) const
{
    const css::StyleSheet& sheet = *entry.sheet;
    if (entry.layer || !sheet.layerNames.isEmpty() || !sheet.properties.isEmpty() || !sheet.fontFaces.isEmpty()) {
        changes.everyElement = true;
        return;
    }
    for (const css::StyleRule& rule : sheet.styleRules) {
        u8 flags = 0;
        if (!conditionsActive(rule.condition, environment, flags))
            continue;
        if (entry.treeScope) {
            changes.scopes.set(entry.treeScope, true);
            break;
        }
        for (u32 index = 0; index < rule.selectors->count; ++index)
            changes.note(rule.selectors->selectors[index]);
    }
    for (const css::KeyframesRule& rule : sheet.keyframes) {
        u8 flags = 0;
        changes.keyframes |= conditionsActive(rule.condition, environment, flags);
    }
}

const css::PropertyRule* RuleSet::registeredProperty(Atom name) const
{
    const css::PropertyRule* const* rule = m_properties.find(name);
    return rule ? *rule : nullptr;
}

}
