#pragma once

#include "dom/element.h"
#include "image/image.h"

namespace mh::paint { class DisplayList; struct Rect; }

namespace mh::layout {

class ReplacedContent {
public:
    virtual image::Image* imageFor(dom::Element* element) const = 0;
    virtual image::Image* styleImage(StringView source, bool mask) const = 0;
    virtual void paintFrame(dom::Element* element, paint::DisplayList& list, const paint::Rect& rect) const = 0;

protected:
    ~ReplacedContent() = default;
};

}
