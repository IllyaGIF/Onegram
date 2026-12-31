#include "script/canvas_pixels.h"

#include <string.h>

namespace mh::script {

namespace {

constexpr usize kMaximumPendingFrames = 8;

}

Ref<CanvasPixels> CanvasPixels::create(u32 width, u32 height, bool opaque)
{
    void* bytes = memory::tryAllocate(Pool::Script, static_cast<usize>(width) * height * sizeof(u32));
    if (!bytes)
        return {};
    return Ref<CanvasPixels>::adopt(constructAt<CanvasPixels>(memory::allocate(Pool::Script, sizeof(CanvasPixels)), static_cast<u8*>(bytes), width, height, opaque));
}

void CanvasPixels::destroy(CanvasPixels* pixels)
{
    destroyAt(pixels);
    memory::deallocate(Pool::Script, pixels, sizeof(CanvasPixels));
}

CanvasPixels::CanvasPixels(u8* bytes, u32 width, u32 height, bool opaque)
    : m_bytes(bytes)
    , m_width(width)
    , m_height(height)
    , m_opaque(opaque)
{
}

CanvasPixels::~CanvasPixels()
{
    for (const Frame& frame : m_frames)
        destroyRecording(frame.recording);
    memory::deallocate(Pool::Script, m_bytes, size());
}

CanvasRecording* CanvasPixels::newRecording() const
{
    return constructAt<CanvasRecording>(memory::allocate(Pool::Raster, sizeof(CanvasRecording)), m_width, m_height, m_opaque);
}

void CanvasPixels::destroyRecording(CanvasRecording* recording)
{
    destroyAt(recording);
    memory::deallocate(Pool::Raster, recording, sizeof(CanvasRecording));
}

void CanvasPixels::submit(CanvasRecording* recording)
{
    platform::MutexLocker locker(m_mutex);
    m_frames.push({ recording, ++m_lastFrame });
    m_pendingBytes += recording->bytes();
    discardHiddenFrames(m_lastFrame);
    if (recording->holdsImages() || m_pendingBytes >= CanvasRecording::kMaximumBytes || m_frames.size() > kMaximumPendingFrames)
        draw(m_lastFrame);
}

void CanvasPixels::prepareForReading()
{
    platform::MutexLocker locker(m_mutex);
    draw(m_lastFrame);
    clear();
    unpremultiply();
}

void CanvasPixels::prepareForWriting()
{
    platform::MutexLocker locker(m_mutex);
    draw(m_lastFrame);
    clear();
    preservePictures(++m_lastFrame);
    unpremultiply();
}

Ref<image::Image> CanvasPixels::picture()
{
    platform::MutexLocker locker(m_mutex);
    auto* picture = constructAt<Picture>(memory::allocate(Pool::Raster, sizeof(Picture)), Picture { Ref<CanvasPixels>::retain(this), m_lastFrame, nullptr });
    m_pictures.push(picture);
    return image::Image::createFromRecipe(m_width, m_height, { &paintPicture, &releasePicture, picture });
}

bool CanvasPixels::paintPicture(void* context, image::Bitmap& bitmap)
{
    const auto& picture = *static_cast<const Picture*>(context);
    CanvasPixels& pixels = *picture.pixels;
    platform::MutexLocker locker(pixels.m_mutex);
    pixels.draw(picture.frame);
    pixels.clear();
    if (picture.preserved)
        memcpy(bitmap.pixels, picture.preserved, pixels.size());
    else
        pixels.copyTo(bitmap.pixels);
    return true;
}

void CanvasPixels::releasePicture(void* context)
{
    auto* picture = static_cast<Picture*>(context);
    const Ref<CanvasPixels> pixels = picture->pixels;
    {
        platform::MutexLocker locker(pixels->m_mutex);
        auto& pictures = pixels->m_pictures;
        for (usize index = 0; index < pictures.size(); ++index) {
            if (pictures[index] == picture) {
                pictures.removeUnordered(index);
                break;
            }
        }
    }
    if (picture->preserved)
        memory::deallocate(Pool::Image, picture->preserved, pixels->size());
    destroyAt(picture);
    memory::deallocate(Pool::Raster, picture, sizeof(Picture));
}

void CanvasPixels::draw(u32 lastFrame)
{
    while (!m_frames.isEmpty() && m_frames[0].number <= lastFrame) {
        if (!isFrontHidden(lastFrame)) {
            preservePictures(m_frames[0].number);
            draw(*m_frames[0].recording);
        }
        removeFront();
    }
}

void CanvasPixels::draw(const CanvasRecording& recording)
{
    if (!recording.startsEmpty()) {
        clear();
        unpremultiply();
    } else if (m_opaque) {
        clear();
    }
    m_cleared = true;
    m_premultiplied = recording.isWorthAccelerating(m_missedSaving) && recording.accelerate(m_bytes);
    if (!m_premultiplied)
        recording.rasterize(m_bytes);
}

void CanvasPixels::discardHiddenFrames(u32 lastFrame)
{
    while (isFrontHidden(lastFrame))
        removeFront();
}

bool CanvasPixels::isFrontHidden(u32 lastFrame) const
{
    for (usize index = 1; index < m_frames.size() && m_frames[index].number <= lastFrame; ++index) {
        if (!m_frames[index].recording->startsEmpty())
            continue;
        for (const Picture* picture : m_pictures) {
            if (!picture->preserved && picture->frame >= m_frames[0].number && picture->frame < m_frames[index].number)
                return false;
        }
        return true;
    }
    return false;
}

void CanvasPixels::removeFront()
{
    m_pendingBytes -= m_frames[0].recording->bytes();
    destroyRecording(m_frames[0].recording);
    m_frames.remove(0);
}

void CanvasPixels::preservePictures(u32 nextFrame)
{
    for (Picture* picture : m_pictures) {
        if (picture->preserved || picture->frame >= nextFrame)
            continue;
        clear();
        picture->preserved = static_cast<u32*>(memory::tryAllocate(Pool::Image, size()));
        if (picture->preserved)
            copyTo(picture->preserved);
    }
}

void CanvasPixels::clear()
{
    if (!m_cleared) {
        u32* const pixels = reinterpret_cast<u32*>(m_bytes);
        if (m_opaque) {
            for (usize index = 0; index < count(); ++index)
                pixels[index] = 0xff000000;
        } else {
            memset(pixels, 0, size());
        }
    }
    m_cleared = true;
}

void CanvasPixels::unpremultiply()
{
    if (m_premultiplied)
        paint::unpremultiplyCanvasPixels(m_bytes, count());
    m_premultiplied = false;
}

void CanvasPixels::copyTo(u32* output) const
{
    if (m_premultiplied)
        paint::copyPremultipliedCanvasPixels(m_bytes, output, count());
    else
        image::premultiplyRgba(m_bytes, output, count());
}

}
