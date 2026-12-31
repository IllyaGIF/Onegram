#pragma once

#include "base/atom.h"
#include "base/hash_map.h"
#include "base/vector.h"
#include "dom/element.h"
#include "style/rule_set.h"

namespace mh::style {

constexpr u8 kElementScopeDepth = 0x80;
constexpr u8 kHostScopeDepth = 0xff;

struct MatchedBlock {
    const css::DeclarationBlock* block;
    u32 specificity;
    u32 position;
    u16 layer;
    CascadeOrigin origin;
    u8 attachment;
    u8 scopeDepth { kElementScopeDepth };
    bool cue { false };

    bool operator==(const MatchedBlock&) const = default;
};

using Kin = u32;
constexpr Kin kUnknownKin = 0;

class MatchReuse {
public:
    void begin(const RuleSet& rules, const AtomTable& atoms);
    void end();
    Kin distinct() { return kDistinctKin | ++m_distinct; }
    Kin kinOf(dom::Element* element, const dom::Node* renderedParent, Kin parent);
    bool recall(Kin kin, Vector<MatchedBlock, Pool::Style>& matches) const;
    void remember(Kin kin, const Vector<MatchedBlock, Pool::Style>& matches);

private:
    static constexpr Kin kDistinctKin = 0x80000000u;
    static constexpr u32 kMaximumFamilies = 4096;

    struct Family {
        dom::Element* element;
        Kin parent;
        Kin next;
        u32 first { 0 };
        u32 count { 0 };
        bool known { false };
    };

    enum class Relevance : u8 { None, OutsideSvg, Always };

    Relevance relevanceOf(lxb_dom_attr_t* attribute);
    lxb_dom_attr_t* firstRelevant(dom::Element* element);
    lxb_dom_attr_t* nextRelevant(dom::Element* element, lxb_dom_attr_t* attribute);
    bool sameKin(dom::Element* a, dom::Element* b);

    const RuleSet* m_rules { nullptr };
    const AtomTable* m_atoms { nullptr };
    Vector<Family, Pool::Style> m_families;
    Vector<MatchedBlock, Pool::Style> m_blocks;
    HashMap<u32, Kin, DefaultHash<u32>, Pool::Style> m_index;
    HashMap<u64, Relevance, DefaultHash<u64>, Pool::Style> m_relevance;
    u32 m_distinct { 0 };
    bool m_comparesClassAttribute { false };
    bool m_comparesStyleAttribute { false };
};

}
