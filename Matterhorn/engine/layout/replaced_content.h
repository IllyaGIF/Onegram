#pragma once

#include "css/value.h"
#include "dom/element.h"
#include "image/image.h"

namespace mh::paint { class DisplayList; class SvgImages; struct Rect; }
namespace mh::style { class StyleResolver; }

namespace mh::layout {

struct SvgReference {
    dom::Element* element { nullptr };
    style::StyleResolver* resolver { nullptr };
    bool pending { false };
};

struct GeneratedImage {
    const css::Value* value { nullptr };
    image::Image* picture { nullptr };
    float density { 1 };

    bool isAvailable() const { return value && (value->kind == css::ValueKind::Gradient || picture); }
};

class ReplacedContent {
public:
    virtual image::Image* imageFor(dom::Element* element) const = 0;
    virtual float imageDensity(dom::Element* element) const = 0;
    virtual image::Image* styleImage(StringView source, bool mask) const = 0;
    virtual GeneratedImage generatedImage(dom::Element* element, const css::Value& value) const = 0;
    virtual SvgReference svgReference(StringView href) const = 0;
    virtual paint::SvgImages* svgImages() const = 0;
    virtual void paintFrame(dom::Element* element, paint::DisplayList& list, const paint::Rect& rect) const = 0;

protected:
    ~ReplacedContent() = default;
};

}
