#pragma once

#include "css/selector.h"
#include "dom/element.h"

namespace mh::css {

struct MatchContext {
    const AtomTable& atoms;
    bool quirks { false };
    bool xmlDocument { false };
    dom::Element* scope { nullptr };
    PseudoElement pseudoElement { PseudoElement::None };
    dom::Element* shadowHost { nullptr };
};

bool matchesSelector(const Selector& selector, dom::Element* element, MatchContext& context);
bool matchesSelectorList(const SelectorList& list, dom::Element* element, MatchContext& context);

}
