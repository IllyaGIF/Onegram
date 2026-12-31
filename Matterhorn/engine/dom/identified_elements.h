#pragma once

#include "base/vector.h"
#include "dom/element.h"

namespace mh::dom {

class IdentifiedElements {
public:
    Element* find(Node* root, StringView id);

private:
    struct Entry {
        Vector<char> id;
        Node* root { nullptr };
        Element* element { nullptr };
        u32 version { 0 };
    };

    static constexpr u32 kEntries = 64;

    Vector<Entry> m_entries;
};

}
