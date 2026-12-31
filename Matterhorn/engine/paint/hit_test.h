#pragma once

#include "base/vector.h"
#include "layout/box.h"

namespace mh::layout { class LayoutContext; }
namespace mh::style { class StyleResolver; }

namespace mh::paint {

class SvgCache;

struct HitResult {
    layout::Box* box;
    dom::Node* node;
};

bool hitTest(layout::Box& viewport, float x, float y, HitResult& result, style::StyleResolver& resolver, layout::LayoutContext& context, float scrollX = 0, float scrollY = 0, SvgCache* cache = nullptr);
void hitTestAll(layout::Box& viewport, float x, float y, Vector<dom::Node*>& nodes, style::StyleResolver& resolver, layout::LayoutContext& context, float scrollX = 0, float scrollY = 0, SvgCache* cache = nullptr);

}
