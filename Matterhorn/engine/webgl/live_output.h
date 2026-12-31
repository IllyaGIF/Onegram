#pragma once

#include "webgl/display.h"
#include "webgl/gl.h"

namespace mh::webgl {

class LiveOutput {
public:
    static constexpr GLuint kPositionAttribute = 0;

    bool allocate(Display& display, const Ref<image::LiveSurface>& surface);
    void release();
    void draw(GLuint texture, bool multipliesAlpha, u32 backdrop);
    bool present(Display& display);

    const image::LiveSurface* surface() const { return m_surface.get(); }
    bool isDrawing() const { return m_drawing; }
    bool hasDrawn();
    void waitUntilDrawn();
    bool isSolid() const { return m_solidFrames; }
    usize bytes() const { return m_surface ? bytesFor(*m_surface) : 0; }
    static usize bytesFor(const image::LiveSurface& surface);

private:
    struct Program {
        GLuint name { 0 };
        GLint backdrop { -1 };
    };

    using ChangeQueries = void (GL_APIENTRY*)(GLsizei count, GLuint* names);
    using DeleteQueries = void (GL_APIENTRY*)(GLsizei count, const GLuint* names);
    using BeginQuery = void (GL_APIENTRY*)(GLenum target, GLuint name);
    using EndQuery = void (GL_APIENTRY*)(GLenum target);
    using ReadQuery = void (GL_APIENTRY*)(GLuint name, GLenum parameter, GLuint* value);

    const Program& program(bool multipliesAlpha);
    void prepareQuery(Display& display);

    Ref<image::LiveSurface> m_surface;
    GLuint m_framebuffer { 0 };
    GLuint m_renderbuffer { 0 };
    GLuint m_vertices { 0 };
    GLuint m_query { 0 };
    DeleteQueries m_deleteQueries { nullptr };
    BeginQuery m_beginQuery { nullptr };
    EndQuery m_endQuery { nullptr };
    ReadQuery m_readQuery { nullptr };
    Program m_programs[2];
    u32 m_backdrop { 0 };
    u32 m_solidFrames { 0 };
    bool m_drawing { false };
};

}
