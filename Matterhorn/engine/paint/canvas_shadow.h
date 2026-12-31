#pragma once

#include "paint/canvas_layer.h"

namespace mh::paint {

struct CanvasShadow {
    u32 color;
    double blur;
    double x;
    double y;
};

class CanvasShadowLayer : public CanvasLayer {
public:
    CanvasShadowLayer(const CanvasSurface& target, const CanvasPaint& paint, const CanvasShadow& shadow, const CanvasArea& caster);

    void cast(const CanvasSurface& target, const CanvasPaint& paint);

private:
    void blur();

    CanvasClip m_visible {};
    float m_sigma { 0 };
    double m_left { 0 };
    double m_top { 0 };
};

}
