#include "script/canvas_queue.h"

namespace mh::script {

js::ClassId CanvasQueue::registerClass(js::Runtime* runtime)
{
    js::ClassDefinition definition;
    definition.name = "CanvasQueue";
    definition.finalize = [](js::Runtime*, void* opaque) {
        auto* queue = static_cast<CanvasQueue*>(opaque);
        destroyAt(queue);
        memory::deallocate(Pool::Script, queue, sizeof(CanvasQueue));
    };
    return js::newClass(runtime, definition);
}

js::Value CanvasQueue::create(js::Context* context, js::ClassId id, u32 width, u32 height, bool opaque)
{
    Ref<CanvasPixels> pixels = CanvasPixels::create(width, height, opaque);
    if (!pixels)
        return js::throwRangeError(context, "Canvas bitmap allocation failed");
    js::Value object = js::newObjectOfClass(context, js::kNull, id);
    if (js::isException(object))
        return object;
    CanvasPixels* const shared = Ref<CanvasPixels>(pixels).leak();
    const auto release = [](void* opaquePixels, void*) { Ref<CanvasPixels>::adopt(static_cast<CanvasPixels*>(opaquePixels)).reset(); };
    js::Value result = js::newArray(context);
    js::setElement(context, result, 1, js::newArrayBuffer(context, pixels->bytes(), pixels->size(), release, shared));
    js::setOpaque(object, constructAt<CanvasQueue>(memory::allocate(Pool::Script, sizeof(CanvasQueue)), move(pixels)));
    js::setElement(context, result, 0, object);
    return result;
}

CanvasQueue* CanvasQueue::from(js::Value object, js::ClassId id)
{
    return static_cast<CanvasQueue*>(js::opaque(object, id));
}

CanvasQueue::CanvasQueue(Ref<CanvasPixels>&& pixels)
    : m_pixels(move(pixels))
    , m_recording(m_pixels->newRecording())
{
}

CanvasQueue::~CanvasQueue()
{
    CanvasPixels::destroyRecording(m_recording);
}

void CanvasQueue::submit()
{
    if (m_recording->isEmpty())
        return;
    CanvasRecording* const recorded = m_recording;
    m_recording = m_pixels->newRecording();
    m_pixels->submit(recorded);
}

void CanvasQueue::prepare(Access access)
{
    submit();
    if (access == Access::Read)
        m_pixels->prepareForReading();
    else if (access == Access::Write)
        m_pixels->prepareForWriting();
}

Ref<image::Image> CanvasQueue::picture()
{
    submit();
    return m_pixels->picture();
}

}
