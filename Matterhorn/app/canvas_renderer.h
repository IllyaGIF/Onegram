#pragma once

#include "paint/canvas_batch.h"

namespace mh::paint {

class CanvasRenderer {
public:
    CanvasRenderer() = default;
    CanvasRenderer(const CanvasRenderer&) = delete;
    CanvasRenderer& operator=(const CanvasRenderer&) = delete;

    bool initialize();
    bool draw(const CanvasBatch& batch, u8* pixels);

private:
    struct Program {
        u32 name { 0 };
        i32 surfaceScale { -1 };
        i32 atlasScale { -1 };
    };

    bool prepareTarget(u32 width, u32 height);
    void uploadAtlas(const CanvasBatch& batch);
    void drawRuns(const CanvasBatch& batch);

    Program m_programs[static_cast<u32>(CanvasPrimitive::Count)];
    u32 m_vertexBuffer { 0 };
    u32 m_indexBuffer { 0 };
    u32 m_framebuffer { 0 };
    u32 m_target { 0 };
    u32 m_atlas { 0 };
    i32 m_maximumSize { 0 };
};

}
