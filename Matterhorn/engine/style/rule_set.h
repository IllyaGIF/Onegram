#pragma once

#include "base/hash_map.h"
#include "css/stylesheet.h"
#include "dom/element.h"

namespace mh::style {

using css::CascadeOrigin;

struct RuleData {
    const css::StyleRule* rule;
    const css::Selector* selector;
    const css::RuleCondition* condition;
    dom::Node* treeScope;
    u32 specificity;
    u32 position;
    u32 ancestorHashes[4];
    u16 layerOrder;
    CascadeOrigin origin;
    u8 flags;
};

enum RuleDataFlag : u8 {
    kRuleRuntimeCondition = 1,
    kRuleStartingStyle = 2,
    kRuleScoped = 4,
};

struct SheetEntry {
    const css::StyleSheet* sheet;
    const css::MediaQueryList* media;
    CascadeOrigin origin;
    Atom layer;
    dom::Node* treeScope { nullptr };

    bool operator==(const SheetEntry&) const = default;
};

class RuleIndex {
public:
    void add(const RuleData& data);
    void clear();

    const Vector<RuleData, Pool::Style>* idRules(Atom id) const { return m_ids.find(id); }
    const Vector<RuleData, Pool::Style>* classRules(Atom name) const { return m_classes.find(name); }
    const Vector<RuleData, Pool::Style>* tagRules(Atom name) const { return m_tags.find(name); }
    const Vector<RuleData, Pool::Style>& universalRules() const { return m_universal; }
    bool isEmpty() const { return m_count == 0; }

private:
    HashMap<Atom, Vector<RuleData, Pool::Style>, DefaultHash<Atom>, Pool::Style> m_ids;
    HashMap<Atom, Vector<RuleData, Pool::Style>, DefaultHash<Atom>, Pool::Style> m_classes;
    HashMap<Atom, Vector<RuleData, Pool::Style>, DefaultHash<Atom>, Pool::Style> m_tags;
    Vector<RuleData, Pool::Style> m_universal;
    u32 m_count { 0 };
};

struct KeyframesEntry {
    const css::KeyframesRule* rule;
    u16 layerOrder;
    CascadeOrigin origin;
};

struct FontFaceEntry {
    const css::FontFaceRule* rule;
    u16 layerOrder;
    CascadeOrigin origin;
};

class CompoundChanges {
public:
    bool add(const css::Selector& selector, u16 compound, u8 change);
    u8 change(const dom::ElementData& data) const;
    bool isEmpty() const { return m_ids.isEmpty() && m_classes.isEmpty() && m_tags.isEmpty(); }
    void clear();

private:
    HashMap<Atom, u8, DefaultHash<Atom>, Pool::Style> m_ids;
    HashMap<Atom, u8, DefaultHash<Atom>, Pool::Style> m_classes;
    HashMap<Atom, u8, DefaultHash<Atom>, Pool::Style> m_tags;
};

constexpr u8 kDependentSubtree = 1;
constexpr u8 kDependentSiblings = 2;

struct AddedRules {
    CompoundChanges compounds;
    bool everyElement { false };
    bool root { false };
    bool keyframes { false };

    void note(const css::Selector& selector);
    u8 change(const dom::ElementData& data) const { return compounds.change(data); }
    bool isEmpty() const { return compounds.isEmpty() && !everyElement && !root && !keyframes; }
    void clear();
};

constexpr u32 kPseudoElementCount = static_cast<u32>(css::PseudoElement::ShadowPart) + 1;
constexpr u16 kUnlayeredOrder = 0xffff;

class RuleSet {
public:
    void build(const SheetEntry* sheets, u32 count, const css::MediaEnvironment& environment, AtomTable& atoms);
    bool append(const SheetEntry* sheets, u32 count, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules& added);
    void noteRules(const SheetEntry& entry, const css::MediaEnvironment& environment, AddedRules& changes) const;
    void clear();

    const RuleIndex& elementRules() const { return m_element; }
    const RuleIndex& pseudoRules(css::PseudoElement pseudo) const { return m_pseudo[static_cast<u32>(pseudo)]; }
    bool hasKeyframes() const { return !m_keyframes.isEmpty(); }
    const KeyframesEntry* keyframes(Atom name) const { return m_keyframes.find(name); }
    const Vector<FontFaceEntry, Pool::Style>& fontFaces() const { return m_fontFaces; }
    const css::PropertyRule* registeredProperty(Atom name) const;
    bool usesViewportMedia() const { return m_viewportMedia; }
    bool hasContainerQueries() const { return m_containerQueries; }
    bool hasPseudoRules(css::PseudoElement pseudo) const { return !m_pseudo[static_cast<u32>(pseudo)].isEmpty(); }
    u32 ruleCount() const { return m_ruleCount; }
    bool hasRelationalSelectors() const { return m_relationalSelectors; }
    bool hasAncestorRelationalSelectors() const { return m_ancestorRelationalSelectors; }
    bool hasPrecedingRelationalSelectors() const { return m_precedingRelationalSelectors; }
    bool hasSiblingListSelectors() const { return m_siblingListSelectors; }
    u8 relationalAnchorChange(const dom::ElementData& data) const { return m_relationalAnchors.change(data); }
    bool affectsRelationalSiblings(const dom::ElementData& data) const { return m_relationalSiblingAnchors.change(data) != 0; }
    bool hasScopedRules() const { return m_scopedRules; }
    u8 classDependents(Atom name) const;
    u8 attributeDependents(Atom name) const;
    bool hasSiblingSelectors() const { return m_siblingSelectors; }
    bool hasFirstChildSelectors() const { return m_firstChildSelectors; }
    bool hasLastChildSelectors() const { return m_lastChildSelectors; }
    bool hasLeadingPositionSelectors() const { return m_leadingPositionSelectors; }
    bool hasTrailingPositionSelectors() const { return m_trailingPositionSelectors; }
    bool hasStyleAttributeSelectors() const { return m_styleAttributeSelectors; }
    bool hasFormStateSelectors() const { return m_formStateSelectors; }

private:
    struct LayerNode {
        Atom name;
        u32 parent;
        Vector<u32, Pool::Style> children;
        u16 order;
    };

    void addSheet(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules* added);
    void noteSiblingList(const css::SelectorList* list);
    void noteSelectorFeatures(const css::Selector& selector, Atom styleAttribute, bool subject, bool relative, bool precedesSibling, u8 dependents);
    u32 layerNode(CascadeOrigin origin, Atom qualified, AtomTable& atoms);
    void assignLayerOrders();
    Atom qualify(Atom prefix, Atom name, AtomTable& atoms) const;
    u16 layerOrder(const SheetEntry& entry, u16 layer, AtomTable& atoms) const;
    bool conditionsActive(const css::RuleCondition* condition, const css::MediaEnvironment& environment, u8& flags) const;

    RuleIndex m_element;
    RuleIndex m_pseudo[kPseudoElementCount];
    HashMap<Atom, KeyframesEntry, DefaultHash<Atom>, Pool::Style> m_keyframes;
    Vector<FontFaceEntry, Pool::Style> m_fontFaces;
    HashMap<Atom, const css::PropertyRule*, DefaultHash<Atom>, Pool::Style> m_properties;
    Vector<LayerNode, Pool::Style> m_layers[3];
    HashMap<Atom, u16, DefaultHash<Atom>, Pool::Style> m_layerOrders[3];
    u32 m_position { 0 };
    u32 m_ruleCount { 0 };
    bool m_viewportMedia { false };
    bool m_containerQueries { false };
    bool m_relationalSelectors { false };
    bool m_ancestorRelationalSelectors { false };
    bool m_precedingRelationalSelectors { false };
    bool m_siblingListSelectors { false };
    CompoundChanges m_relationalAnchors;
    CompoundChanges m_relationalSiblingAnchors;
    HashMap<Atom, u8, DefaultHash<Atom>, Pool::Style> m_classDependents;
    HashMap<Atom, u8, DefaultHash<Atom>, Pool::Style> m_attributeDependents;
    bool m_scopedRules { false };
    bool m_siblingSelectors { false };
    bool m_firstChildSelectors { false };
    bool m_lastChildSelectors { false };
    bool m_leadingPositionSelectors { false };
    bool m_trailingPositionSelectors { false };
    bool m_styleAttributeSelectors { false };
    bool m_formStateSelectors { false };
};

}
