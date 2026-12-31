#pragma once

#include "base/hash_map.h"
#include "base/vector.h"
#include "css/selector.h"
#include "dom/element.h"

namespace mh::css {

class RelationalMatches {
public:
    struct Question {
        const Selector* selector;
        const dom::Element* anchor;
        const dom::Element* scope;
        const dom::Element* shadowHost;

        bool operator==(const Question&) const = default;
    };

    void clear();
    const bool* find(const Question& question) const { return m_answers.find(question); }
    void remember(const Question& question, bool matched);
    bool failedAbove(Question question) const;
    void noteSearch(dom::Element* root);
    bool mayContain(dom::Element* root, const u32* hashes, u32 count);

private:
    static constexpr u32 kMaximumNames = 128;
    static constexpr u32 kMaximumAnswers = 16384;
    static constexpr u32 kNone = 0xffffffffu;

    struct Names {
        u32 bits[128] {};

        void add(u32 hash) { bits[(hash >> 5) & 127] |= 1u << (hash & 31); }
        bool contains(u32 hash) const { return bits[(hash >> 5) & 127] & (1u << (hash & 31)); }
    };

    struct Subtree {
        u32 names { kNone };
        bool searched { false };
        bool own { false };
    };

    struct QuestionHash {
        static u32 hash(const Question& question);
        static bool equal(const Question& a, const Question& b) { return a == b; }
    };

    Subtree& subtree(dom::Element* root);

    HashMap<Question, bool, QuestionHash, Pool::Style> m_answers;
    HashMap<const dom::Element*, Subtree, DefaultHash<const dom::Element*>, Pool::Style> m_subtrees;
    Vector<Names, Pool::Style> m_names;
};

class SiblingMatches {
public:
    struct Place {
        const void* selector;
        const dom::Node* parent;
        const dom::Element* scope;
        const dom::Element* shadowHost;
        u32 part;
        u32 space;

        bool operator==(const Place&) const = default;
    };

    struct Reached {
        const dom::Element* element;
        i64 position;
        bool matched;
    };

    static constexpr u32 kNearSiblings = 16;

    void clear() { m_reached = {}; }
    Reached& at(const Place& place);

private:
    static constexpr u32 kMaximumPlaces = 4096;

    struct PlaceHash {
        static u32 hash(const Place& place);
        static bool equal(const Place& a, const Place& b) { return a == b; }
    };

    HashMap<Place, Reached, PlaceHash, Pool::Style> m_reached;
};

struct MatchContext {
    const AtomTable& atoms;
    bool quirks { false };
    bool xmlDocument { false };
    dom::Element* scope { nullptr };
    PseudoElement pseudoElement { PseudoElement::None };
    dom::Element* shadowHost { nullptr };
    bool dependsOnSurroundings { false };
    dom::Element* cueElement { nullptr };
    dom::Element* cueRoot { nullptr };
    InnerSubject innerSubject { InnerSubject::None };
    dom::Element* innerElement { nullptr };
    const dom::Element* partHost { nullptr };
    RelationalMatches* relational { nullptr };
    SiblingMatches* siblings { nullptr };
};

bool isCueRoot(const dom::Element* element);
bool matchesSelector(const Selector& selector, dom::Element* element, MatchContext& context);
bool matchesSelectorList(const SelectorList& list, dom::Element* element, MatchContext& context);

}
