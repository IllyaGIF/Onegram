#include "canvas_renderer.h"

#include <OpenGLES/ES2/gl.h>
#include <stddef.h>

namespace mh::paint {

namespace {

constexpr u32 kQuadsPerDraw = 16384;
constexpr u32 kIndicesPerQuad = 6;

constexpr char kVertexSource[] =
    "attribute vec2 position;"
    "attribute vec2 local;"
    "attribute vec2 extent;"
    "attribute vec4 color;"
    "uniform vec2 surfaceScale;"
    "uniform vec2 atlasScale;"
    "varying highp vec2 place;"
    "varying highp vec2 size;"
    "varying lowp vec4 paint;"
    "void main() {"
    "    gl_Position = vec4(position * surfaceScale - 1.0, 0.0, 1.0);"
    "    place = local * atlasScale;"
    "    size = extent;"
    "    paint = color;"
    "}";

constexpr char kDiscSource[] =
    "precision highp float;"
    "varying highp vec2 place;"
    "varying highp vec2 size;"
    "varying lowp vec4 paint;"
    "void main() {"
    "    float distance = length(place);"
    "    gl_FragColor = paint * (clamp(size.x + 0.5 - distance, 0.0, 1.0) - clamp(size.y + 0.5 - distance, 0.0, 1.0));"
    "}";

constexpr char kBoxSource[] =
    "precision highp float;"
    "varying highp vec2 place;"
    "varying highp vec2 size;"
    "varying lowp vec4 paint;"
    "void main() {"
    "    vec2 covered = clamp(min(place + 0.5, size) + min(0.5 - place, size), 0.0, 1.0);"
    "    gl_FragColor = paint * (covered.x * covered.y);"
    "}";

constexpr char kMaskSource[] =
    "precision highp float;"
    "varying highp vec2 place;"
    "varying lowp vec4 paint;"
    "uniform sampler2D atlas;"
    "void main() {"
    "    gl_FragColor = paint * texture2D(atlas, place).a;"
    "}";

constexpr const char* kFragmentSources[] = { kDiscSource, kBoxSource, kMaskSource };
static_assert(sizeof(kFragmentSources) / sizeof(kFragmentSources[0]) == static_cast<usize>(CanvasPrimitive::Count));

enum Attribute : GLuint { Position, Local, Extent, Color };
constexpr GLuint kAttributes[] = { Position, Local, Extent, Color };

GLuint compileShader(GLenum kind, const char* source)
{
    const GLuint shader = glCreateShader(kind);
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled)
        return shader;
    glDeleteShader(shader);
    return 0;
}

GLuint linkProgram(GLuint vertex, GLuint fragment)
{
    const GLuint program = glCreateProgram();
    glAttachShader(program, vertex);
    glAttachShader(program, fragment);
    glBindAttribLocation(program, Position, "position");
    glBindAttribLocation(program, Local, "local");
    glBindAttribLocation(program, Extent, "extent");
    glBindAttribLocation(program, Color, "color");
    glLinkProgram(program);
    GLint linked = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (linked)
        return program;
    glDeleteProgram(program);
    return 0;
}

GLuint createTexture()
{
    GLuint texture = 0;
    glGenTextures(1, &texture);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    return texture;
}

const void* vertexOffset(usize firstQuad, usize field)
{
    return reinterpret_cast<const void*>(firstQuad * 4 * sizeof(CanvasVertex) + field);
}

}

bool CanvasRenderer::initialize()
{
    const GLuint vertex = compileShader(GL_VERTEX_SHADER, kVertexSource);
    if (!vertex)
        return false;
    for (u32 index = 0; index < static_cast<u32>(CanvasPrimitive::Count); ++index) {
        const GLuint fragment = compileShader(GL_FRAGMENT_SHADER, kFragmentSources[index]);
        Program& program = m_programs[index];
        program.name = fragment ? linkProgram(vertex, fragment) : 0;
        if (!program.name)
            return false;
        glDeleteShader(fragment);
        program.surfaceScale = glGetUniformLocation(program.name, "surfaceScale");
        program.atlasScale = glGetUniformLocation(program.name, "atlasScale");
    }
    glDeleteShader(vertex);
    Vector<u16, Pool::Raster> indices;
    indices.reserve(kQuadsPerDraw * kIndicesPerQuad);
    for (u32 quad = 0; quad < kQuadsPerDraw; ++quad) {
        const u16 first = static_cast<u16>(quad * 4);
        const u16 corners[kIndicesPerQuad] = { first, static_cast<u16>(first + 1), static_cast<u16>(first + 2), static_cast<u16>(first + 2),
            static_cast<u16>(first + 1), static_cast<u16>(first + 3) };
        indices.append(corners, kIndicesPerQuad);
    }
    glGenBuffers(1, &m_vertexBuffer);
    glGenBuffers(1, &m_indexBuffer);
    glGenFramebuffers(1, &m_framebuffer);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, m_indexBuffer);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, static_cast<GLsizeiptr>(indices.size() * sizeof(u16)), indices.data(), GL_STATIC_DRAW);
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &m_maximumSize);
    return glGetError() == GL_NO_ERROR;
}

bool CanvasRenderer::draw(const CanvasBatch& batch, u8* pixels)
{
    if (!prepareTarget(batch.width(), batch.height()))
        return false;
    glDisable(GL_SCISSOR_TEST);
    glClearColor(0, 0, 0, batch.isOpaque() ? 1 : 0);
    glClear(GL_COLOR_BUFFER_BIT);
    if (batch.atlasHeight())
        uploadAtlas(batch);
    drawRuns(batch);
    glPixelStorei(GL_PACK_ALIGNMENT, 4);
    const bool drawn = glGetError() == GL_NO_ERROR;
    if (drawn)
        glReadPixels(0, 0, static_cast<GLsizei>(batch.width()), static_cast<GLsizei>(batch.height()), GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, 0, 0);
    glDeleteTextures(1, &m_target);
    glDeleteTextures(1, &m_atlas);
    m_target = m_atlas = 0;
    glBufferData(GL_ARRAY_BUFFER, 0, nullptr, GL_STREAM_DRAW);
    return drawn && glGetError() == GL_NO_ERROR;
}

bool CanvasRenderer::prepareTarget(u32 width, u32 height)
{
    if (width > static_cast<u32>(m_maximumSize) || height > static_cast<u32>(m_maximumSize) || CanvasBatch::kMaximumAtlasHeight > static_cast<u32>(m_maximumSize))
        return false;
    m_target = createTexture();
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, static_cast<GLsizei>(width), static_cast<GLsizei>(height), 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glBindFramebuffer(GL_FRAMEBUFFER, m_framebuffer);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, m_target, 0);
    glViewport(0, 0, static_cast<GLsizei>(width), static_cast<GLsizei>(height));
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE)
        return true;
    glDeleteTextures(1, &m_target);
    m_target = 0;
    return false;
}

void CanvasRenderer::uploadAtlas(const CanvasBatch& batch)
{
    m_atlas = createTexture();
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_ALPHA, CanvasBatch::kAtlasWidth, static_cast<GLsizei>(batch.atlasHeight()), 0, GL_ALPHA, GL_UNSIGNED_BYTE, batch.atlas());
}

void CanvasRenderer::drawRuns(const CanvasBatch& batch)
{
    const Span<const CanvasVertex> vertices = batch.vertices();
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, m_indexBuffer);
    glBindBuffer(GL_ARRAY_BUFFER, m_vertexBuffer);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(vertices.size() * sizeof(CanvasVertex)), vertices.data(), GL_STREAM_DRAW);
    glEnable(GL_SCISSOR_TEST);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    for (const GLuint attribute : kAttributes)
        glEnableVertexAttribArray(attribute);
    CanvasPrimitive primitive = CanvasPrimitive::Count;
    for (const CanvasRun& run : batch.runs()) {
        if (run.primitive != primitive) {
            const Program& program = m_programs[static_cast<u32>(run.primitive)];
            const bool sampled = run.primitive == CanvasPrimitive::Mask;
            glUseProgram(program.name);
            glUniform2f(program.surfaceScale, 2.0f / static_cast<float>(batch.width()), 2.0f / static_cast<float>(batch.height()));
            glUniform2f(program.atlasScale, sampled ? 1.0f / CanvasBatch::kAtlasWidth : 1, sampled ? 1.0f / static_cast<float>(batch.atlasHeight()) : 1);
            primitive = run.primitive;
        }
        glScissor(run.clip.left, run.clip.top, run.clip.right - run.clip.left, run.clip.bottom - run.clip.top);
        for (u32 done = 0; done < run.quads; done += kQuadsPerDraw) {
            const usize first = run.firstQuad + done;
            glVertexAttribPointer(Position, 2, GL_FLOAT, GL_FALSE, sizeof(CanvasVertex), vertexOffset(first, offsetof(CanvasVertex, x)));
            glVertexAttribPointer(Local, 2, GL_FLOAT, GL_FALSE, sizeof(CanvasVertex), vertexOffset(first, offsetof(CanvasVertex, localX)));
            glVertexAttribPointer(Extent, 2, GL_FLOAT, GL_FALSE, sizeof(CanvasVertex), vertexOffset(first, offsetof(CanvasVertex, extentX)));
            glVertexAttribPointer(Color, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(CanvasVertex), vertexOffset(first, offsetof(CanvasVertex, color)));
            glDrawElements(GL_TRIANGLES, static_cast<GLsizei>(min(run.quads - done, kQuadsPerDraw) * kIndicesPerQuad), GL_UNSIGNED_SHORT, nullptr);
        }
    }
}

}
