#pragma once

#include "script/canvas_pixels.h"

namespace mh::script {

class CanvasQueue {
public:
    enum class Access : u32 { Submit, Read, Write, Count };

    static js::ClassId registerClass(js::Runtime*);
    static js::Value create(js::Context*, js::ClassId, u32 width, u32 height, bool opaque);
    static CanvasQueue* from(js::Value object, js::ClassId);

    explicit CanvasQueue(Ref<CanvasPixels>&&);
    ~CanvasQueue();

    CanvasQueue(const CanvasQueue&) = delete;
    CanvasQueue& operator=(const CanvasQueue&) = delete;

    CanvasRecording& recording() { return *m_recording; }
    void prepare(Access);
    Ref<image::Image> picture();

private:
    void submit();

    Ref<CanvasPixels> m_pixels;
    CanvasRecording* m_recording;
};

}
