#pragma once

#include "base/hash_map.h"
#include "dom/element.h"

namespace mh::paint {

struct TextSelection {
    struct Boundary {
        dom::Node* node;
        u32 offset;
    };

    Boundary start;
    Boundary end;
    bool found { false };
};

struct TextSelectionOffsets {
    u32 start;
    u32 end;
};

using SelectedText = HashMap<dom::Node*, TextSelectionOffsets, DefaultHash<dom::Node*>, Pool::Layout>;

SelectedText selectedText(const TextSelection& selection);

}
