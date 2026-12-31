#pragma once

#include "base/vector.h"

namespace mh::page {

constexpr usize kLargestChosenFile = 64u << 20;

struct FileRequest {
    Vector<char> accept;
    u32 documentId { 0 };
    u32 frame { 0 };
    u32 session { 0 };
    float x { 0 };
    float y { 0 };
    float width { 0 };
    float height { 0 };
    bool multiple { false };
    bool capture { false };
    bool frontCamera { false };
};

struct ChosenFile {
    Vector<char> path;
    Vector<char> name;
    Vector<char> type;
    double modified { 0 };
    bool temporary { false };
};

}
