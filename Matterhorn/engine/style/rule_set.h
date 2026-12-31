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
    u32 specificity;
    u32 position;
    u32 ancestorHashes[4];
    u16 layerOrder;
    CascadeOrigin origin;
    u8 flags;
    css::PseudoElement pseudoElement;
};

enum RuleDataFlag : u8 {
    kRuleRuntimeCondition = 1,
    kRuleStartingStyle = 2,
    kRuleScoped = 4,
    kRuleMatchedByKey = 8,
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
    const Vector<RuleData, Pool::Style>& rootRules() const { return m_root; }
    const Vector<RuleData, Pool::Style>& linkRules() const { return m_links; }
    const Vector<RuleData, Pool::Style>& stateRules() const { return m_stateful; }
    u32 states() const { return m_states; }
    struct AttributeRules {
        Atom name;
        Vector<RuleData, Pool::Style> rules;
    };
    const Vector<AttributeRules, Pool::Style>& attributeRules() const { return m_attributes; }
    bool isEmpty() const { return m_count == 0; }

private:
    void addUnkeyed(const RuleData& data);

    HashMap<Atom, Vector<RuleData, Pool::Style>, DefaultHash<Atom>, Pool::Style> m_ids;
    HashMap<Atom, Vector<RuleData, Pool::Style>, DefaultHash<Atom>, Pool::Style> m_classes;
    HashMap<Atom, Vector<RuleData, Pool::Style>, DefaultHash<Atom>, Pool::Style> m_tags;
    Vector<RuleData, Pool::Style> m_universal;
    Vector<RuleData, Pool::Style> m_root;
    Vector<RuleData, Pool::Style> m_links;
    Vector<RuleData, Pool::Style> m_stateful;
    Vector<AttributeRules, Pool::Style> m_attributes;
    u32 m_states { 0 };
    u32 m_count { 0 };
};

struct SheetRules {
    RuleIndex element;
    RuleIndex pseudo;
    RuleIndex slotted;
    RuleIndex part;
    u32 positions { 0 };
    u32 count { 0 };
};

struct ScopedSheet {
    const SheetRules* rules;
    u32 firstPosition;
};

using ScopedSheets = Vector<ScopedSheet, Pool::Style>;

struct SheetRulesKey {
    const css::StyleSheet* sheet;
    Atom layer;

    static u32 hash(const SheetRulesKey& key) { return combineHash(DefaultHash<const css::StyleSheet*>::hash(key.sheet), DefaultHash<Atom>::hash(key.layer)); }
    static bool equal(const SheetRulesKey& a, const SheetRulesKey& b) { return a.sheet == b.sheet && a.layer == b.layer; }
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
constexpr u8 kDependentSelf = 4;
constexpr u8 kDependentNextSibling = 8;
constexpr u8 kDependentAnySibling = kDependentSiblings | kDependentNextSibling;

struct RequiredAncestors {
    static constexpr u32 kCapacity = 3;
    Atom names[kCapacity];

    void add(Atom name);
    void add(const RequiredAncestors& other);
    bool operator==(const RequiredAncestors&) const = default;
    bool surround(dom::Element* element) const;
};

struct DependentSubject {
    enum class Kind : u8 {
        Any,
        State,
        Attribute,
        Id,
        Class,
        Tag,
    };

    Atom name;
    u32 states;
    Kind kind;
    u8 reach;
    RequiredAncestors ancestors;

    bool accepts(dom::Element* element, const dom::ElementData& data, const AtomTable& atoms) const;
};

class SelectorDependents {
public:
    enum class Tracks : u8 {
        OtherElements,
        EveryElement,
    };

    explicit SelectorDependents(Tracks tracks = Tracks::OtherElements)
        : m_tracks(tracks)
    {
    }

    void add(const css::Selector* subject, u8 reach, const RequiredAncestors& ancestors);
    void clear();
    u8 reach() const { return m_reach; }
    u8 trackedReach() const { return m_tracks == Tracks::EveryElement ? m_reach : m_reach & ~kDependentSelf; }
    u8 undescribedReach() const { return m_undescribedReach; }
    const Vector<DependentSubject, Pool::Style>& subjects() const { return m_subjects; }

private:
    Vector<DependentSubject, Pool::Style> m_subjects;
    u8 m_reach { 0 };
    Tracks m_tracks;
    u8 m_undescribedReach { 0 };
};

struct ActiveDependents {
    const AtomTable& atoms;
    Vector<const DependentSubject*, Pool::Style> subjects;
    u8 reach { 0 };
    u8 everyElementReach { 0 };

    ActiveDependents(const SelectorDependents& dependents, dom::Element* ancestorsOf, bool distinguishesSubjects, const AtomTable& atoms);
    u8 reachOf(dom::Element* element, const dom::ElementData& data) const;
};

struct SubjectKey {
    Atom id;
    Atom className;
    Atom tag;

    bool isEmpty() const { return !id && !className && !tag; }
};

struct RelationalAnchor {
    Atom name;
    DependentSubject::Kind kind;
    u8 change;
    bool precedesSiblings;
    bool followedByArgument;

    bool operator==(const RelationalAnchor&) const = default;
    bool accepts(const dom::ElementData& data) const;
};

struct AffectedAnchors {
    Vector<u32, Pool::Style> anchors;
    bool followedByArgument { false };

    bool isEmpty() const { return anchors.isEmpty(); }
};

class RelationalDependents {
public:
    void add(const SubjectKey& key, const css::SelectorList& argument, bool subject, bool precedesSiblings);
    void clear();
    bool isEmpty() const { return m_anchors.isEmpty(); }
    const RelationalAnchor& anchor(u32 index) const { return m_anchors[index]; }

    AffectedAnchors affectedByAnything() const;
    AffectedAnchors affectedByClasses(const dom::ElementData& data, const Atom* previous, u32 previousCount, Atom classAttribute) const;
    AffectedAnchors affectedByAttribute(Atom name, bool changesState) const;
    AffectedAnchors affectedByState() const;
    AffectedAnchors affectedByTree(dom::Node* root, const AtomTable& atoms) const;

private:
    using Anchors = Vector<u32, Pool::Style>;
    using NamedAnchors = HashMap<Atom, Anchors, DefaultHash<Atom>, Pool::Style>;

    void note(const css::SelectorList& list, u32 anchor);
    struct Collected {
        AffectedAnchors affected;
        Vector<const Anchors*, Pool::Style> sources;
    };

    void collect(const Anchors* anchors, Collected& collected) const;
    void collect(const NamedAnchors& names, Atom name, Collected& collected) const { collect(names.find(name), collected); }

    Vector<RelationalAnchor, Pool::Style> m_anchors;
    NamedAnchors m_ids;
    NamedAnchors m_classes;
    NamedAnchors m_tags;
    NamedAnchors m_attributes;
    Anchors m_states;
    Anchors m_structures;
};

struct AddedRules {
    CompoundChanges compounds;
    bool everyElement { false };
    bool root { false };
    bool keyframes { false };
    bool cues { false };
    HashMap<dom::Node*, bool, DefaultHash<dom::Node*>, Pool::Style> scopes;

    void note(const css::Selector& selector);
    u8 change(const dom::ElementData& data) const { return compounds.change(data); }
    bool isEmpty() const { return compounds.isEmpty() && scopes.isEmpty() && !everyElement && !root && !keyframes && !cues; }
    void clear();
};

constexpr u32 kPseudoElementCount = static_cast<u32>(css::PseudoElement::Cue) + 1;
constexpr u32 kSlottedRules = 1u << 31;
constexpr u32 kPartRules = 1u << 30;
static_assert(kPseudoElementCount <= 30);
constexpr u16 kUnlayeredOrder = 0xffff;

class RuleSet {
public:
    RuleSet() = default;
    ~RuleSet() { releaseSheetRules(); }

    RuleSet(const RuleSet&) = delete;
    RuleSet& operator=(const RuleSet&) = delete;

    void build(const SheetEntry* sheets, u32 count, const css::MediaEnvironment& environment, AtomTable& atoms);
    bool append(const SheetEntry* sheets, u32 count, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules& added);
    void noteRules(const SheetEntry& entry, const css::MediaEnvironment& environment, AddedRules& changes) const;
    void clear();

    const RuleIndex& elementRules() const { return m_element; }
    bool hasAuthorPseudoRules(css::PseudoElement pseudo) const { return m_authorPseudos & (1u << static_cast<u32>(pseudo)); }
    const RuleIndex& pseudoRules(css::PseudoElement pseudo) const { return m_pseudo[static_cast<u32>(pseudo)]; }
    const ScopedSheets* scopedSheets(dom::Node* scope) const { return m_scoped.isEmpty() ? nullptr : m_scoped.find(scope); }
    bool hasScope(dom::Node* scope) const { return !m_scoped.isEmpty() && m_scoped.contains(scope); }
    bool hasKeyframes() const { return !m_keyframes.isEmpty(); }
    const KeyframesEntry* keyframes(Atom name) const { return m_keyframes.find(name); }
    const Vector<FontFaceEntry, Pool::Style>& fontFaces() const { return m_fontFaces; }
    const css::PropertyRule* registeredProperty(Atom name) const;
    bool usesViewportMedia() const { return m_viewportMedia; }
    bool hasContainerQueries() const { return m_containerQueries; }
    bool hasPseudoRules(css::PseudoElement pseudo) const { return m_presentPseudos & (1u << static_cast<u32>(pseudo)); }
    u32 ruleCount() const { return m_ruleCount; }
    const RelationalDependents& relationalDependents() const { return m_relationalDependents; }
    bool hasUntrackedRelationalSelectors() const { return m_untrackedRelationalSelectors; }
    bool hasSiblingListSelectors() const { return m_siblingListSelectors; }
    bool hasScopedRules() const { return m_scopedRules; }
    bool hasSlottedRules() const { return m_presentPseudos & kSlottedRules; }
    bool hasPartRules() const { return m_presentPseudos & kPartRules; }
    const RuleIndex& partRules() const { return m_part; }
    const SelectorDependents* classDependents(Atom name) const { return m_classDependents.find(name); }
    const SelectorDependents* attributeDependents(Atom name) const { return m_attributeDependents.find(name); }
    const SelectorDependents& focusDependents() const { return m_focusDependents; }
    const SelectorDependents& focusWithinDependents() const { return m_focusWithinDependents; }
    const SelectorDependents& formControlDependents() const { return m_formControlDependents; }
    const SelectorDependents& siblingDependents() const { return m_siblingDependents; }
    const SelectorDependents& firstChildDependents() const { return m_firstChildDependents; }
    const SelectorDependents& emptyDependents() const { return m_emptyDependents; }
    const SelectorDependents& lastChildDependents() const { return m_lastChildDependents; }
    const SelectorDependents& leadingPositionDependents() const { return m_leadingPositionDependents; }
    const SelectorDependents& trailingPositionDependents() const { return m_trailingPositionDependents; }
    const SelectorDependents& languageDependents() const { return m_languageDependents; }
    const SelectorDependents& linkDependents() const { return m_linkDependents; }
    bool hasSiblingSelectors() const { return m_siblingDependents.reach() != 0; }
    bool hasStyleAttributeSelectors() const { return m_styleAttributeSelectors; }
    bool hasFormStateSelectors() const { return m_formStateSelectors; }
    bool hasCustomStateSelectors() const { return m_customStateSelectors; }

private:
    struct LayerNode {
        Atom name;
        u32 parent;
        Vector<u32, Pool::Style> children;
        u16 order;
    };

    void addSheet(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules* added);
    void addStyleRules(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, SheetRules* scoped, AddedRules* added);
    void addScopedSheet(const SheetEntry& entry, const css::MediaEnvironment& environment, AtomTable& atoms, AddedRules* added);
    void releaseSheetRules();
    void noteSiblingList(const css::SelectorList* list);
    void noteSelectorFeatures(const css::Selector& selector, Atom styleAttribute, bool subject, bool relative, bool precedesSibling, u8 dependents, const css::Selector* subjectSelector, const RequiredAncestors& outerAncestors, const SubjectKey& outerKey);
    u32 layerNode(CascadeOrigin origin, Atom qualified, AtomTable& atoms);
    void assignLayerOrders();
    Atom qualify(Atom prefix, Atom name, AtomTable& atoms) const;
    u16 layerOrder(const SheetEntry& entry, u16 layer, AtomTable& atoms) const;
    bool conditionsActive(const css::RuleCondition* condition, const css::MediaEnvironment& environment, u8& flags) const;

    RuleIndex m_element;
    RuleIndex m_pseudo[kPseudoElementCount];
    HashMap<dom::Node*, ScopedSheets, DefaultHash<dom::Node*>, Pool::Style> m_scoped;
    HashMap<SheetRulesKey, SheetRules*, SheetRulesKey, Pool::Style> m_sheetRules;
    u32 m_presentPseudos { 0 };
    u32 m_authorPseudos { 0 };
    HashMap<Atom, KeyframesEntry, DefaultHash<Atom>, Pool::Style> m_keyframes;
    Vector<FontFaceEntry, Pool::Style> m_fontFaces;
    HashMap<Atom, const css::PropertyRule*, DefaultHash<Atom>, Pool::Style> m_properties;
    Vector<LayerNode, Pool::Style> m_layers[3];
    HashMap<Atom, u16, DefaultHash<Atom>, Pool::Style> m_layerOrders[3];
    u32 m_position { 0 };
    u32 m_ruleCount { 0 };
    bool m_viewportMedia { false };
    bool m_containerQueries { false };
    bool m_untrackedRelationalSelectors { false };
    bool m_siblingListSelectors { false };
    RelationalDependents m_relationalDependents;
    HashMap<Atom, SelectorDependents, DefaultHash<Atom>, Pool::Style> m_classDependents;
    HashMap<Atom, SelectorDependents, DefaultHash<Atom>, Pool::Style> m_attributeDependents;
    SelectorDependents m_focusDependents;
    SelectorDependents m_focusWithinDependents;
    SelectorDependents m_formControlDependents;
    SelectorDependents m_siblingDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_firstChildDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_emptyDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_lastChildDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_leadingPositionDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_trailingPositionDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_languageDependents { SelectorDependents::Tracks::EveryElement };
    SelectorDependents m_linkDependents;
    bool m_scopedRules { false };
    bool m_styleAttributeSelectors { false };
    bool m_formStateSelectors { false };
    bool m_customStateSelectors { false };
    RuleIndex m_part;
};

}
