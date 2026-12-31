#pragma once

#include "base/ref.h"
#include "image/image.h"
#include "platform/thread.h"
#include "script/canvas_recording.h"

namespace mh::script {

class CanvasPixels {
public:
    static Ref<CanvasPixels> create(u32 width, u32 height, bool opaque);
    static void destroy(CanvasPixels*);

    CanvasPixels(u8* bytes, u32 width, u32 height, bool opaque);
    ~CanvasPixels();

    CanvasPixels(const CanvasPixels&) = delete;
    CanvasPixels& operator=(const CanvasPixels&) = delete;

    u8* bytes() const { return m_bytes; }
    usize size() const { return count() * sizeof(u32); }
    CanvasRecording* newRecording() const;
    static void destroyRecording(CanvasRecording*);

    void submit(CanvasRecording*);
    void prepareForReading();
    void prepareForWriting();
    Ref<image::Image> picture();

    AtomicRefCount refCount { 1 };

private:
    struct Frame {
        CanvasRecording* recording;
        u32 number;
    };

    struct Picture {
        Ref<CanvasPixels> pixels;
        u32 frame;
        u32* preserved;
    };

    usize count() const { return static_cast<usize>(m_width) * m_height; }
    void draw(u32 lastFrame);
    void draw(const CanvasRecording&);
    void discardHiddenFrames(u32 lastFrame);
    bool isFrontHidden(u32 lastFrame) const;
    void removeFront();
    void preservePictures(u32 nextFrame);
    void clear();
    void unpremultiply();
    void copyTo(u32* output) const;
    static bool paintPicture(void* context, image::Bitmap& bitmap);
    static void releasePicture(void* context);

    platform::Mutex m_mutex;
    u8* const m_bytes;
    const u32 m_width;
    const u32 m_height;
    const bool m_opaque;
    bool m_cleared { false };
    bool m_premultiplied { false };
    u32 m_lastFrame { 0 };
    usize m_pendingBytes { 0 };
    double m_missedSaving { 0 };
    Vector<Frame, Pool::Raster> m_frames;
    Vector<Picture*, Pool::Raster> m_pictures;
};

}
