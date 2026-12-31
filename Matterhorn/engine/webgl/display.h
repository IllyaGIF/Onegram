#pragma once

#include "image/live_surface.h"

namespace mh::webgl {

class Display {
public:
    virtual ~Display() = default;

    virtual bool makeCurrent() = 0;
    virtual bool attachRenderbuffer(image::LiveSurface& surface) = 0;
    virtual bool presentRenderbuffer() = 0;
    virtual void setOpaque(image::LiveSurface& surface, bool opaque) = 0;
    virtual void* procedure(const char* name) = 0;
    virtual usize memoryBudget() const = 0;
    virtual void release() = 0;
};

bool displayAvailable();
Display* createDisplay();

}
