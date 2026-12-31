#pragma once

#include "image/image.h"
#include "js/js.h"

namespace mh::webgl {

struct Host {
    js::ClassId (*classId)(js::Context* context);
    image::Image* (*source)(js::Context* context, js::Value element);
    Ref<image::Image> (*pixels)(js::Context* context, const image::Image& picture, u32 width, u32 height);
    bool (*present)(js::Context* context, js::Value canvas, Ref<image::Image>&& frame);
};

js::ClassId registerClass(js::Runtime* runtime);
js::Value createLibrary(js::Context* context, const Host& host, js::Value platform);

void destroyContexts(const js::Context* owner);

bool isAvailable();
void suspend();
void resume();
void releaseMemory();

}
