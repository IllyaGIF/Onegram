#pragma once

#include "paint/canvas_layer.h"

namespace mh::paint {

class CanvasBlendLayer : public CanvasLayer {
public:
    CanvasBlendLayer(const CanvasSurface& target, const CanvasPaint& paint, const CanvasArea& caster);

    void tint(const u8* coverage, const CanvasPaint& paint);
    void blend(const CanvasSurface& target, const CanvasPaint& paint) const;

private:
    CanvasClip m_area {};
};

}
