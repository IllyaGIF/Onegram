#include "style/rule_set.h"

#include <string.h>

namespace mh::style {

namespace {

u32 originIndex(CascadeOrigin origin)
{
    return static_cast<u32>(origin);
}

struct SubjectKey {
    Atom id;
    Atom className;
    Atom tag;
};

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

}

void RuleIndex::add(const RuleData& data)
{
    ++m_count;
    const SubjectKey key = subjectKey(*data.selector);
    if (key.id) {
        m_ids.add(key.id).value->push(data);
    } else if (key.className) {
        m_classes.add(key.className).value->push(data);
    } else if (key.tag) {
        m_tags.add(key.tag).value->push(data);
    } else {
        m_universal.push(data);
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

void AddedRules::note(const css::Selector& selector)
{
    for (u16 index = 0; index < selector.compoundCount; ++index) {
        if (compounds.add(selector, index, index ? dom::kStyleChangeSubtree : dom::kStyleChangeSelf))
            return;
        if (!index && rootOnly(selector)) {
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
    compounds.clear();
    everyElement = false;
    root = false;
    keyframes = false;
}

void RuleIndex::clear()
{
    m_ids.clear();
    m_classes.clear();
    m_tags.clear();
    m_universal.clear();
    m_count = 0;
}

void RuleSet::clear()
{
    m_element.clear();
    for (RuleIndex& index : m_pseudo)
        index.clear();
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
    m_relationalSelectors = false;
    m_ancestorRelationalSelectors = false;
    m_precedingRelationalSelectors = false;
    m_siblingListSelectors = false;
    m_relationalAnchors.clear();
    m_relationalSiblingAnchors.clear();
    m_classDependents.clear();
    m_attributeDependents.clear();
    m_scopedRules = false;
    m_siblingSelectors = false;
    m_firstChildSelectors = false;
    m_lastChildSelectors = false;
    m_leadingPositionSelectors = false;
    m_trailingPositionSelectors = false;
    m_styleAttributeSelectors = false;
    m_formStateSelectors = false;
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
    m_relationalSelectors |= containsRelational(*list);
}

void RuleSet::noteSelectorFeatures(const css::Selector& selector, Atom styleAttribute, bool subject, bool relative, bool precedesSibling, u8 dependents)
{
    if (relative && (selector.leadingCombinator == css::Combinator::NextSibling || selector.leadingCombinator == css::Combinator::SubsequentSibling))
        m_precedingRelationalSelectors = true;
    for (u16 compound = 0; compound < selector.compoundCount; ++compound) {
        const css::Compound& current = selector.compounds[compound];
        if (compound) {
            const css::Combinator relation = selector.compounds[compound - 1].combinator;
            precedesSibling |= relation == css::Combinator::NextSibling || relation == css::Combinator::SubsequentSibling;
        }
        const bool subjectCompound = relative || (subject && compound == 0);
        const bool beforeSibling = current.combinator == css::Combinator::NextSibling || current.combinator == css::Combinator::SubsequentSibling;
        if (beforeSibling)
            m_siblingSelectors = true;
        const u8 compoundDependents = relative || !compound ? dependents : beforeSibling ? kDependentSiblings : kDependentSubtree;
        for (u16 offset = 0; offset < current.count; ++offset) {
            const css::SimpleSelector& simple = selector.simples[current.first + offset];
            if (simple.kind == css::SimpleKind::Attribute && simple.name == styleAttribute)
                m_styleAttributeSelectors = true;
            if (simple.kind == css::SimpleKind::Class)
                m_classDependents.add(simple.atom, u8 { 0 }).value[0] |= compoundDependents;
            else if (simple.kind == css::SimpleKind::Attribute)
                m_attributeDependents.add(simple.name, u8 { 0 }).value[0] |= compoundDependents;
            if (simple.kind == css::SimpleKind::PseudoClass) {
                switch (static_cast<css::PseudoClass>(simple.detail)) {
                case css::PseudoClass::Has:
                    if (subjectCompound || m_relationalAnchors.add(selector, compound, dom::kStyleChangeSubtree))
                        m_ancestorRelationalSelectors = true;
                    else
                        m_relationalSelectors = true;
                    if (precedesSibling && !m_relationalSiblingAnchors.add(selector, compound, dom::kStyleChangeSubtree))
                        m_relationalSelectors = true;
                    break;
                case css::PseudoClass::Valid:
                case css::PseudoClass::Invalid:
                case css::PseudoClass::InRange:
                case css::PseudoClass::OutOfRange:
                    m_formStateSelectors = true;
                    break;
                case css::PseudoClass::NthChild:
                    noteSiblingList(simple.list);
                    m_leadingPositionSelectors = true;
                    break;
                case css::PseudoClass::NthLastChild:
                    noteSiblingList(simple.list);
                    m_trailingPositionSelectors = true;
                    break;
                case css::PseudoClass::FirstChild:
                    m_firstChildSelectors = true;
                    break;
                case css::PseudoClass::FirstOfType:
                case css::PseudoClass::NthOfType:
                    m_leadingPositionSelectors = true;
                    break;
                case css::PseudoClass::LastChild:
                    m_lastChildSelectors = true;
                    break;
                case css::PseudoClass::LastOfType:
                case css::PseudoClass::NthLastOfType:
                    m_trailingPositionSelectors = true;
                    break;
                case css::PseudoClass::OnlyChild:
                    m_firstChildSelectors = true;
                    m_lastChildSelectors = true;
                    break;
                case css::PseudoClass::OnlyOfType:
                    m_leadingPositionSelectors = true;
                    m_trailingPositionSelectors = true;
                    break;
                default:
                    break;
                }
            }
            if (simple.list) {
                const bool relational = relative || (simple.kind == css::SimpleKind::PseudoClass && static_cast<css::PseudoClass>(simple.detail) == css::PseudoClass::Has);
                for (u32 index = 0; index < simple.list->count; ++index)
                    noteSelectorFeatures(simple.list->selectors[index], styleAttribute, subjectCompound, relational, precedesSibling,
                        relational ? kDependentSubtree | kDependentSiblings : compoundDependents);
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

void RuleSet::addSheet(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules* added)
{
    const css::StyleSheet& sheet = *entry.sheet;
    CascadeOrigin origin = entry.origin;
    const Atom styleAttribute = atoms.find("style");
    for (const css::StyleRule& rule : sheet.styleRules) {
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
        u32 position = m_position++;
        for (u32 index = 0; index < rule.selectors->count; ++index) {
            const css::Selector& selector = rule.selectors->selectors[index];
            RuleData data;
            data.rule = &rule;
            data.selector = &selector;
            data.condition = rule.condition;
            data.treeScope = entry.treeScope;
            data.specificity = selector.specificity;
            data.position = position;
            memcpy(data.ancestorHashes, selector.ancestorHashes, sizeof(data.ancestorHashes));
            data.layerOrder = order;
            data.origin = origin;
            data.flags = flags;
            noteSelectorFeatures(selector, styleAttribute, true, false, false,
                selector.pseudoElement == css::PseudoElement::ShadowPart ? kDependentSubtree : u8 { 0 });
            if (added)
                added->note(selector);
            if (selector.pseudoElement == css::PseudoElement::None)
                m_element.add(data);
            else
                m_pseudo[static_cast<u32>(selector.pseudoElement)].add(data);
            ++m_ruleCount;
        }
    }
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
        for (u32 index = 0; index < rule.selectors->count; ++index)
            changes.note(rule.selectors->selectors[index]);
    }
    for (const css::KeyframesRule& rule : sheet.keyframes) {
        u8 flags = 0;
        changes.keyframes |= conditionsActive(rule.condition, environment, flags);
    }
}

u8 RuleSet::classDependents(Atom name) const
{
    const u8* dependents = m_classDependents.find(name);
    return dependents ? *dependents : 0;
}

u8 RuleSet::attributeDependents(Atom name) const
{
    const u8* dependents = m_attributeDependents.find(name);
    return dependents ? *dependents : 0;
}

const css::PropertyRule* RuleSet::registeredProperty(Atom name) const
{
    const css::PropertyRule* const* rule = m_properties.find(name);
    return rule ? *rule : nullptr;
}

}
