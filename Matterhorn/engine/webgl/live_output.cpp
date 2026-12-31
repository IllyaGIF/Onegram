#include "webgl/live_output.h"

#include "base/utility.h"

#include <string.h>

namespace mh::webgl {

namespace {

constexpr usize kQueuedImages = 3;

constexpr char kVertexSource[] = "attribute vec2 position;varying vec2 place;void main(){place=position*.5+.5;gl_Position=vec4(position,0.,1.);}";
constexpr char kPlainSource[] = "precision mediump float;varying vec2 place;uniform sampler2D frame;uniform vec4 backdrop;"
                                 "void main(){vec4 color=texture2D(frame,place);gl_FragColor=color+backdrop*(1.-color.a);}";
constexpr char kMultiplyingSource[] = "precision mediump float;varying vec2 place;uniform sampler2D frame;uniform vec4 backdrop;"
                                      "void main(){vec4 color=texture2D(frame,place);gl_FragColor=vec4(color.rgb*color.a,color.a)+backdrop*(1.-color.a);}";

GLuint compile(GLenum kind, const char* source)
{
    const GLuint shader = glCreateShader(kind);
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    return shader;
}

}

usize LiveOutput::bytesFor(const image::LiveSurface& surface)
{
    return static_cast<usize>(surface.width()) * surface.height() * 4 * kQueuedImages;
}

bool LiveOutput::allocate(Display& display, const Ref<image::LiveSurface>& surface)
{
    m_surface = surface;
    glGenRenderbuffers(1, &m_renderbuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, m_renderbuffer);
    if (!display.attachRenderbuffer(*surface)) {
        release();
        return false;
    }
    glGenFramebuffers(1, &m_framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, m_framebuffer);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, m_renderbuffer);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        release();
        return false;
    }
    display.setOpaque(*surface, surface->isOpaque());
    prepareQuery(display);
    return true;
}

void LiveOutput::prepareQuery(Display& display)
{
    if (!strstr(reinterpret_cast<const char*>(glGetString(GL_EXTENSIONS)), "GL_EXT_occlusion_query_boolean"))
        return;
    const auto generate = reinterpret_cast<ChangeQueries>(display.procedure("glGenQueriesEXT"));
    m_deleteQueries = reinterpret_cast<DeleteQueries>(display.procedure("glDeleteQueriesEXT"));
    m_beginQuery = reinterpret_cast<BeginQuery>(display.procedure("glBeginQueryEXT"));
    m_endQuery = reinterpret_cast<EndQuery>(display.procedure("glEndQueryEXT"));
    m_readQuery = reinterpret_cast<ReadQuery>(display.procedure("glGetQueryObjectuivEXT"));
    if (generate && m_deleteQueries && m_beginQuery && m_endQuery && m_readQuery)
        generate(1, &m_query);
}

bool LiveOutput::hasDrawn()
{
    if (m_drawing) {
        GLuint available = 0;
        m_readQuery(m_query, GL_QUERY_RESULT_AVAILABLE_EXT, &available);
        m_drawing = !available;
    }
    return !m_drawing;
}

void LiveOutput::waitUntilDrawn()
{
    if (!m_drawing)
        return;
    GLuint result = 0;
    m_readQuery(m_query, GL_QUERY_RESULT_EXT, &result);
    m_drawing = false;
}

void LiveOutput::release()
{
    if (!m_surface)
        return;
    glDeleteFramebuffers(1, &m_framebuffer);
    glDeleteRenderbuffers(1, &m_renderbuffer);
    glDeleteBuffers(1, &m_vertices);
    if (m_query)
        m_deleteQueries(1, &m_query);
    for (Program& entry : m_programs) {
        glDeleteProgram(entry.name);
        entry = {};
    }
    m_framebuffer = m_renderbuffer = m_vertices = m_query = 0;
    m_drawing = false;
    m_backdrop = m_solidFrames = 0;
    m_surface.reset();
}

const LiveOutput::Program& LiveOutput::program(bool multipliesAlpha)
{
    Program& entry = m_programs[multipliesAlpha];
    if (entry.name) {
        glUseProgram(entry.name);
        return entry;
    }
    const GLuint vertex = compile(GL_VERTEX_SHADER, kVertexSource);
    const GLuint fragment = compile(GL_FRAGMENT_SHADER, multipliesAlpha ? kMultiplyingSource : kPlainSource);
    const GLuint name = entry.name = glCreateProgram();
    glAttachShader(name, vertex);
    glAttachShader(name, fragment);
    glBindAttribLocation(name, kPositionAttribute, "position");
    glLinkProgram(name);
    glDeleteShader(vertex);
    glDeleteShader(fragment);
    glUseProgram(name);
    glUniform1i(glGetUniformLocation(name, "frame"), 0);
    entry.backdrop = glGetUniformLocation(name, "backdrop");
    return entry;
}

void LiveOutput::draw(GLuint texture, bool multipliesAlpha, u32 backdrop)
{
    m_backdrop = backdrop;
    constexpr GLfloat corners[] { -1, -1, 3, -1, -1, 3 };
    glBindFramebuffer(GL_FRAMEBUFFER, m_framebuffer);
    glViewport(0, 0, static_cast<GLsizei>(m_surface->width()), static_cast<GLsizei>(m_surface->height()));
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    glBindTexture(GL_TEXTURE_2D, texture);
    const auto channel = [&](u32 shift) { return static_cast<GLfloat>(backdrop >> shift & 0xff) / 255; };
    glUniform4f(program(multipliesAlpha).backdrop, channel(24), channel(16), channel(8), channel(0));
    if (!m_vertices) {
        glGenBuffers(1, &m_vertices);
        glBindBuffer(GL_ARRAY_BUFFER, m_vertices);
        glBufferData(GL_ARRAY_BUFFER, sizeof(corners), corners, GL_STATIC_DRAW);
    } else {
        glBindBuffer(GL_ARRAY_BUFFER, m_vertices);
    }
    glEnableVertexAttribArray(kPositionAttribute);
    glVertexAttribPointer(kPositionAttribute, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
    if (m_query)
        m_beginQuery(GL_ANY_SAMPLES_PASSED_EXT, m_query);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    if (m_query) {
        m_endQuery(GL_ANY_SAMPLES_PASSED_EXT);
        m_drawing = true;
    }
    glBindTexture(GL_TEXTURE_2D, 0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

bool LiveOutput::present(Display& display)
{
    if (!m_backdrop && m_solidFrames) {
        display.setOpaque(*m_surface, m_surface->isOpaque());
        m_solidFrames = 0;
    }
    glBindRenderbuffer(GL_RENDERBUFFER, m_renderbuffer);
    if (!display.presentRenderbuffer())
        return false;
    if (m_backdrop && m_solidFrames <= kQueuedImages && ++m_solidFrames > kQueuedImages)
        display.setOpaque(*m_surface, true);
    return true;
}

}
