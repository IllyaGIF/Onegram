#pragma once

#include "base/vector.h"

namespace mh::page {

struct ChoiceItem {
    Vector<char> label;
    bool heading { false };
    bool enabled { true };
    bool chosen { false };
};

struct ChoiceList {
    Vector<ChoiceItem> items;
    u32 documentId { 0 };
    u32 frame { 0 };
    u32 session { 0 };
    float x { 0 };
    float y { 0 };
    float width { 0 };
    float height { 0 };
    bool multiple { false };
};

}
