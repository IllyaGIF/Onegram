#pragma once

#include "base/arena.h"
#include "base/hash_map.h"
#include "base/vector.h"
#include "css/selector.h"
#include "css/selector_matcher.h"
#include "dom/document.h"

namespace mh::script {

class SelectorQuery {
public:
    static SelectorQuery* parse(StringView text, AtomTable& atoms);
    static void destroy(SelectorQuery*);

    explicit SelectorQuery(StringView text);

    StringView text() const { return StringView(m_text.data(), m_text.size()); }

    struct Target {
        dom::Document& document;
        lxb_dom_document_t* owner;
        dom::Element* scope;
    };

    bool matches(dom::Element* element, const Target& target) const;
    Atom wantedId(const Target& target) const;
    template <typename Visitor> void walk(dom::Node* root, const Target& target, Visitor&& visit) const
    {
        Matcher matcher(*this, target);
        if (!matcher.mayMatch())
            return;
        const u32 requiredMarks = matcher.requiredMarks();
        dom::Node* node = root->first_child;
        while (node) {
            __builtin_prefetch(node->next);
            if (node->type == LXB_DOM_NODE_TYPE_ELEMENT) {
                auto* element = dom::asElement(node);
                if (requiredMarks && !(element->subtree_attr_names & requiredMarks)) {
                    node = dom::nextOutsideSubtree(root, node);
                    continue;
                }
                if ((!requiredMarks || (element->attr_names & requiredMarks)) && matcher.matches(element) && !visit(element))
                    return;
            }
            node = dom::nextInTree(root, node);
        }
    }

private:
    enum class KeyKind : u8 { None, Tag, Id, Class, Attribute };
    struct Key {
        KeyKind kind { KeyKind::None };
        bool sufficient { false };
        bool equals { false };
        Atom atom;
        u32 attributeMark { 0 };
        u32 classMark { 0 };
        StringView value;
    };
    class Matcher {
    public:
        Matcher(const SelectorQuery& query, const Target& target);
        bool matches(dom::Element* element);
        u32 requiredMarks() const;
        bool mayMatch() const;

    private:
        bool passes(const Key& key, dom::Element* element);

        const SelectorQuery& m_query;
        const Target& m_target;
        css::MatchContext m_context;
        const lxb_dom_attr_data_t* m_attribute { nullptr };
        bool m_attributeResolved { false };
        bool m_keysUsable;
    };

    static Key keyFor(const css::Selector& selector, const AtomTable& atoms);

    Vector<char, Pool::Script> m_text;
    Arena m_arena;
    const css::SelectorList* m_list { nullptr };
    Vector<Key, Pool::Script> m_keys;
};

class SelectorCache {
public:
    SelectorCache() = default;
    ~SelectorCache() { clear(); }
    SelectorCache(const SelectorCache&) = delete;
    SelectorCache& operator=(const SelectorCache&) = delete;

    const SelectorQuery* find(StringView text, AtomTable& atoms);
    void clear();

private:
    static constexpr u32 kMaximumEntries = 256;
    HashMap<StringView, SelectorQuery*, DefaultHash<StringView>, Pool::Script> m_queries;
    AtomTable* m_atoms { nullptr };
};

}
