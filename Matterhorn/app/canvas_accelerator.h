#pragma once

#include "paint/canvas_batch.h"

namespace mh::paint {

enum class CanvasAcceleration : u8 {
    Unavailable,
    Cold,
    Ready,
};

#if defined(__APPLE__)
bool hasDriverAddressSpace();
CanvasAcceleration canvasAcceleration();
bool drawCanvasBatch(const CanvasBatch& batch, u8* pixels);
#else
inline CanvasAcceleration canvasAcceleration() { return CanvasAcceleration::Unavailable; }
inline bool drawCanvasBatch(const CanvasBatch&, u8*) { return false; }
#endif

}
