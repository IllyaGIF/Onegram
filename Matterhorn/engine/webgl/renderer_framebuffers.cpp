#include "webgl/renderer.h"

#include "base/utility.h"

namespace mh::webgl {

namespace {

constexpr GLenum kFloatComponentType = 0x8211;
constexpr GLenum kAttachmentColorEncoding = 0x8210;

u32 renderbufferBytes(GLenum format)
{
    switch (format) {
    case GL_RGBA4:
    case GL_RGB5_A1:
    case GL_RGB565:
    case GL_DEPTH_COMPONENT16:
        return 2;
    case GL_STENCIL_INDEX8:
        return 1;
    case kRgba16f:
    case kRgb16f:
        return 8;
    case kRgba32f:
        return 16;
    default:
        return 4;
    }
}

}

class Renderer::InternalState {
public:
    explicit InternalState(Renderer& renderer)
        : m_renderer(renderer)
    {
        glDisable(GL_SCISSOR_TEST);
        glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
        glDepthMask(GL_TRUE);
        glStencilMaskSeparate(GL_FRONT_AND_BACK, ~0u);
        glClearDepthf(1);
        glClearStencil(0);
    }

    ~InternalState()
    {
        const State& state = m_renderer.m_state;
        if (state.capabilities & m_renderer.capabilityBit(GL_SCISSOR_TEST))
            glEnable(GL_SCISSOR_TEST);
        m_renderer.applyColorMask();
        glDepthMask(state.depthMask);
        glStencilMaskSeparate(GL_FRONT, state.stencil[0].writeMask);
        glStencilMaskSeparate(GL_BACK, state.stencil[1].writeMask);
        glClearColor(state.clearColor[0], state.clearColor[1], state.clearColor[2], state.clearColor[3]);
        glClearDepthf(state.clearDepth);
        glClearStencil(state.clearStencil);
    }

    InternalState(const InternalState&) = delete;
    InternalState& operator=(const InternalState&) = delete;

private:
    Renderer& m_renderer;
};

void Renderer::bindForDrawing()
{
    glBindFramebuffer(GL_FRAMEBUFFER, m_framebuffer ? m_framebuffer->name : m_drawing.framebuffer());
}

void Renderer::bindForReading()
{
    if (m_framebuffer)
        return;
    m_drawing.resolve();
    glBindFramebuffer(GL_FRAMEBUFFER, m_drawing.resolvedFramebuffer());
}

void Renderer::bindFramebuffer(u32 id)
{
    Ref<Framebuffer> framebuffer = m_framebuffers.find(id);
    if (framebuffer.get() == m_framebuffer.get())
        return;
    const bool switched = !framebuffer != !m_framebuffer;
    m_framebuffer = move(framebuffer);
    bindForDrawing();
    if (switched) {
        if (!m_options.alpha)
            applyColorMask();
        if (!m_options.depth || !m_options.stencil)
            applyDepthStencil();
    }
    m_texturesDirty = true;
}

void Renderer::deleteFramebuffer(u32 id)
{
    if (m_framebuffer && m_framebuffer.get() == m_framebuffers.get(id))
        bindFramebuffer(0);
    m_framebuffers.remove(id);
}

void Renderer::renderbufferStorage(GLenum format, i32 width, i32 height)
{
    GLenum driverFormat = format;
    switch (format) {
    case GL_RGBA4:
    case GL_RGB565:
    case GL_RGB5_A1:
    case GL_DEPTH_COMPONENT16:
    case GL_STENCIL_INDEX8:
        break;
    case kDepthStencil:
        driverFormat = kDepth24Stencil8;
        break;
    case kSrgb8Alpha8:
        if (!hasExtension(Extension::Srgb))
            return fail(GL_INVALID_ENUM);
        break;
    case kRgba16f:
    case kRgb16f:
        if (!hasExtension(Extension::ColorBufferHalfFloat))
            return fail(GL_INVALID_ENUM);
        break;
    case kRgba32f:
        if (!hasExtension(Extension::ColorBufferFloat))
            return fail(GL_INVALID_ENUM);
        break;
    default:
        return fail(GL_INVALID_ENUM);
    }
    if (width < 0 || height < 0 || width > m_limits.renderbufferSize || height > m_limits.renderbufferSize)
        return fail(GL_INVALID_VALUE);
    if (!m_renderbuffer)
        return fail(GL_INVALID_OPERATION);
    Renderbuffer& renderbuffer = *m_renderbuffer;
    const usize size = static_cast<usize>(width) * static_cast<usize>(height) * renderbufferBytes(format);
    if (!reserveMemory(size, renderbuffer.bytes))
        return;
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer.name);
    glRenderbufferStorage(GL_RENDERBUFFER, driverFormat, width, height);
    ++m_storageVersion;
    if (allocationFailed()) {
        m_usedMemory.remove(size);
        renderbuffer.bytes = renderbuffer.width = renderbuffer.height = 0;
        return;
    }
    renderbuffer.format = format;
    renderbuffer.width = static_cast<u32>(width);
    renderbuffer.height = static_cast<u32>(height);
    renderbuffer.bytes = static_cast<u32>(size);
    if (!size)
        return;
    GLuint framebuffer = 0;
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    GLbitfield mask = GL_COLOR_BUFFER_BIT;
    if (format == GL_DEPTH_COMPONENT16)
        mask = GL_DEPTH_BUFFER_BIT;
    else if (format == GL_STENCIL_INDEX8)
        mask = GL_STENCIL_BUFFER_BIT;
    else if (format == kDepthStencil)
        mask = GL_DEPTH_BUFFER_BIT | GL_STENCIL_BUFFER_BIT;
    if (mask & GL_COLOR_BUFFER_BIT)
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer.name);
    if (mask & GL_DEPTH_BUFFER_BIT)
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, renderbuffer.name);
    if (mask & GL_STENCIL_BUFFER_BIT)
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, renderbuffer.name);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE) {
        InternalState internal(*this);
        glClearColor(0, 0, 0, 0);
        glClear(mask);
    }
    glDeleteFramebuffers(1, &framebuffer);
    bindForDrawing();
}

void Renderer::deleteRenderbuffer(u32 id)
{
    Renderbuffer* const renderbuffer = m_renderbuffers.get(id);
    if (!renderbuffer)
        return;
    if (m_renderbuffer.get() == renderbuffer)
        m_renderbuffer.reset();
    if (m_framebuffer) {
        constexpr GLenum points[] = { GL_COLOR_ATTACHMENT0, GL_DEPTH_ATTACHMENT, GL_STENCIL_ATTACHMENT, kDepthStencilAttachment };
        for (const GLenum point : points) {
            Attachment& attachment = *m_framebuffer->attachment(point);
            if (attachment.renderbuffer.get() == renderbuffer) {
                attachment = {};
                applyAttachment(point, attachment);
            }
        }
    }
    m_usedMemory.remove(renderbuffer->bytes);
    m_renderbuffers.remove(id);
}

void Renderer::applyAttachment(GLenum point, const Attachment& attachment)
{
    const auto apply = [&](GLenum driverPoint) {
        if (attachment.texture) {
            const GLenum target = attachment.texture->isCube() ? GL_TEXTURE_CUBE_MAP_POSITIVE_X + attachment.face : GL_TEXTURE_2D;
            glFramebufferTexture2D(GL_FRAMEBUFFER, driverPoint, target, attachment.texture->name, static_cast<GLint>(attachment.level));
        } else {
            glFramebufferRenderbuffer(GL_FRAMEBUFFER, driverPoint, GL_RENDERBUFFER, attachment.renderbuffer ? attachment.renderbuffer->name : 0);
        }
    };
    if (point == kDepthStencilAttachment) {
        apply(GL_DEPTH_ATTACHMENT);
        apply(GL_STENCIL_ATTACHMENT);
        if (attachment.isEmpty()) {
            if (!m_framebuffer->depth.isEmpty())
                applyAttachment(GL_DEPTH_ATTACHMENT, m_framebuffer->depth);
            if (!m_framebuffer->stencil.isEmpty())
                applyAttachment(GL_STENCIL_ATTACHMENT, m_framebuffer->stencil);
        }
    } else {
        apply(point);
        if (attachment.isEmpty() && point != GL_COLOR_ATTACHMENT0 && !m_framebuffer->depthStencil.isEmpty())
            applyAttachment(kDepthStencilAttachment, m_framebuffer->depthStencil);
    }
    m_framebuffer->checkedVersion = 0;
    m_texturesDirty = true;
}

void Renderer::framebufferRenderbuffer(GLenum point, GLenum target, u32 id)
{
    if (!m_framebuffer)
        return fail(GL_INVALID_OPERATION);
    Attachment* const attachment = m_framebuffer->attachment(point);
    if (!attachment || target != GL_RENDERBUFFER)
        return fail(GL_INVALID_ENUM);
    Ref<Renderbuffer> renderbuffer = m_renderbuffers.find(id);
    if (renderbuffer && !renderbuffer->bound)
        return fail(GL_INVALID_OPERATION);
    *attachment = {};
    attachment->renderbuffer = move(renderbuffer);
    applyAttachment(point, *attachment);
}

void Renderer::framebufferTexture(GLenum point, GLenum target, u32 id, i32 level)
{
    if (!m_framebuffer)
        return fail(GL_INVALID_OPERATION);
    Attachment* const attachment = m_framebuffer->attachment(point);
    const bool cube = target >= GL_TEXTURE_CUBE_MAP_POSITIVE_X && target <= GL_TEXTURE_CUBE_MAP_NEGATIVE_Z;
    if (!attachment || (!cube && target != GL_TEXTURE_2D))
        return fail(GL_INVALID_ENUM);
    Ref<Texture> texture = m_textures.find(id);
    if (texture && (level < 0 || (level && !hasExtension(Extension::RenderMipmap)) || static_cast<u32>(level) >= (cube ? m_limits.cubeLevels : m_limits.levels)))
        return fail(GL_INVALID_VALUE);
    if (texture && texture->isCube() != cube)
        return fail(GL_INVALID_OPERATION);
    *attachment = {};
    if (texture) {
        attachment->texture = move(texture);
        attachment->face = cube ? target - GL_TEXTURE_CUBE_MAP_POSITIVE_X : 0;
        attachment->level = static_cast<u32>(level);
    }
    applyAttachment(point, *attachment);
}

GLenum Renderer::attachmentStatus(const Attachment& attachment, GLenum point) const
{
    if (!attachment.width() || !attachment.height())
        return GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT;
    bool valid = false;
    if (attachment.renderbuffer) {
        const GLenum format = attachment.renderbuffer->format;
        const bool depth = format == GL_DEPTH_COMPONENT16, stencil = format == GL_STENCIL_INDEX8, both = format == kDepthStencil;
        valid = point == GL_DEPTH_ATTACHMENT ? depth : point == GL_STENCIL_ATTACHMENT ? stencil : point == kDepthStencilAttachment ? both : !depth && !stencil && !both;
    } else {
        if (attachment.texture->isCube() && !attachment.texture->hasCompleteFaces())
            return GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT;
        const TextureLevel& level = attachment.texture->levels[attachment.face][attachment.level];
        if (point == GL_DEPTH_ATTACHMENT)
            valid = level.format == GL_DEPTH_COMPONENT;
        else if (point == kDepthStencilAttachment)
            valid = level.format == kDepthStencil;
        else if (point == GL_COLOR_ATTACHMENT0)
            valid = !level.compressed && (level.format == GL_RGB || level.format == GL_RGBA || level.format == kSrgbAlpha);
        if (valid && level.type == GL_FLOAT)
            valid = level.format == GL_RGBA && (hasExtension(Extension::ColorBufferFloat) || hasExtension(Extension::TextureFloat));
        if (valid && level.type == kHalfFloat)
            valid = hasExtension(Extension::ColorBufferHalfFloat) || hasExtension(Extension::TextureHalfFloat);
    }
    return valid ? GL_FRAMEBUFFER_COMPLETE : GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT;
}

GLenum Renderer::computeFramebufferStatus(Framebuffer& framebuffer)
{
    constexpr GLenum points[] = { GL_COLOR_ATTACHMENT0, GL_DEPTH_ATTACHMENT, GL_STENCIL_ATTACHMENT, kDepthStencilAttachment };
    u32 width = 0, height = 0, depthLike = 0;
    bool found = false;
    for (const GLenum point : points) {
        const Attachment& attachment = *framebuffer.attachment(point);
        if (attachment.isEmpty())
            continue;
        if (const GLenum status = attachmentStatus(attachment, point); status != GL_FRAMEBUFFER_COMPLETE)
            return status;
        if (found && (attachment.width() != width || attachment.height() != height))
            return GL_FRAMEBUFFER_INCOMPLETE_DIMENSIONS;
        width = attachment.width();
        height = attachment.height();
        found = true;
        depthLike += point != GL_COLOR_ATTACHMENT0;
    }
    if (!found)
        return GL_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT;
    if (depthLike > 1)
        return GL_FRAMEBUFFER_UNSUPPORTED;
    if (framebuffer.color.isEmpty())
        return GL_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT;
    return glCheckFramebufferStatus(GL_FRAMEBUFFER);
}

GLenum Renderer::framebufferStatus()
{
    if (!m_framebuffer)
        return GL_FRAMEBUFFER_COMPLETE;
    if (m_framebuffer->checkedVersion != m_storageVersion) {
        m_framebuffer->status = computeFramebufferStatus(*m_framebuffer);
        m_framebuffer->checkedVersion = m_storageVersion;
    }
    return m_framebuffer->status;
}

void Renderer::clearDrawingBufferIfNeeded(GLbitfield coveredByClear)
{
    if (!m_needsClear)
        return;
    m_needsClear = false;
    GLbitfield mask = GL_COLOR_BUFFER_BIT;
    if (m_options.depth)
        mask |= GL_DEPTH_BUFFER_BIT;
    if (m_options.stencil)
        mask |= GL_STENCIL_BUFFER_BIT;
    mask &= ~coveredByClear;
    if (!mask)
        return;
    glBindFramebuffer(GL_FRAMEBUFFER, m_drawing.framebuffer());
    InternalState internal(*this);
    glClearColor(0, 0, 0, m_options.alpha ? 0 : 1);
    glClear(mask);
}

bool Renderer::prepareTarget()
{
    if (m_framebuffer) {
        if (framebufferStatus() == GL_FRAMEBUFFER_COMPLETE)
            return true;
        fail(GL_INVALID_FRAMEBUFFER_OPERATION);
        return false;
    }
    clearDrawingBufferIfNeeded(0);
    m_frameDirty = true;
    return true;
}

void Renderer::clear(GLbitfield mask)
{
    if (mask & ~static_cast<GLbitfield>(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_STENCIL_BUFFER_BIT))
        return fail(GL_INVALID_VALUE);
    if (!m_framebuffer && m_needsClear && !(m_state.capabilities & capabilityBit(GL_SCISSOR_TEST))) {
        const bool* const color = m_state.colorMask;
        GLbitfield covered = mask;
        if (!m_options.alpha || !color[0] || !color[1] || !color[2] || !color[3])
            covered &= ~static_cast<GLbitfield>(GL_COLOR_BUFFER_BIT);
        if (!m_state.depthMask)
            covered &= ~static_cast<GLbitfield>(GL_DEPTH_BUFFER_BIT);
        if ((m_state.stencil[0].writeMask & 255) != 255)
            covered &= ~static_cast<GLbitfield>(GL_STENCIL_BUFFER_BIT);
        clearDrawingBufferIfNeeded(covered);
    }
    if (prepareTarget())
        glClear(mask);
}

bool Renderer::readTarget(ReadTarget& target)
{
    if (!m_framebuffer) {
        clearDrawingBufferIfNeeded(0);
        target = { m_drawing.width(), m_drawing.height(), static_cast<GLenum>(m_options.alpha ? GL_RGBA : GL_RGB), GL_UNSIGNED_BYTE };
        return true;
    }
    if (framebufferStatus() != GL_FRAMEBUFFER_COMPLETE) {
        fail(GL_INVALID_FRAMEBUFFER_OPERATION);
        return false;
    }
    const Attachment& color = m_framebuffer->color;
    target.width = color.width();
    target.height = color.height();
    if (color.texture) {
        const TextureLevel& level = color.texture->levels[color.face][color.level];
        target.format = level.format == kSrgbAlpha ? GL_RGBA : level.format;
        target.type = level.type;
    } else {
        const GLenum format = color.renderbuffer->format;
        target.format = format == GL_RGB565 || format == kRgb16f ? GL_RGB : GL_RGBA;
        target.type = format == kRgba16f || format == kRgb16f ? kHalfFloat : format == kRgba32f ? GL_FLOAT : GL_UNSIGNED_BYTE;
    }
    return true;
}

void Renderer::readPixels(const u32* words)
{
    const i32 x = static_cast<i32>(words[1]), y = static_cast<i32>(words[2]), width = static_cast<i32>(words[3]), height = static_cast<i32>(words[4]);
    const GLenum format = words[5], type = words[6];
    const bool knownFormat = format == GL_ALPHA || format == GL_RGB || format == GL_RGBA;
    if (!knownFormat || (type != GL_UNSIGNED_BYTE && type != GL_FLOAT && type != kHalfFloat && type != GL_UNSIGNED_SHORT_5_6_5 && type != GL_UNSIGNED_SHORT_4_4_4_4 && type != GL_UNSIGNED_SHORT_5_5_5_1))
        return fail(GL_INVALID_ENUM);
    if (width < 0 || height < 0)
        return fail(GL_INVALID_VALUE);
    ReadTarget source {};
    if (!readTarget(source))
        return;
    const bool floating = source.type == GL_FLOAT || source.type == kHalfFloat;
    if (format != GL_RGBA || (floating ? type != GL_FLOAT : type != GL_UNSIGNED_BYTE))
        return fail(GL_INVALID_OPERATION);
    usize stride = 0, length = 0;
    if (!imageByteLength(static_cast<u32>(width), static_cast<u32>(height), format, type, m_state.packAlignment, stride, length) || length > m_destinationSize)
        return fail(GL_INVALID_OPERATION);
    const i64 left = max<i64>(x, 0), top = max<i64>(y, 0);
    const i64 right = min<i64>(static_cast<i64>(x) + width, source.width), bottom = min<i64>(static_cast<i64>(y) + height, source.height);
    if (right <= left || bottom <= top || !m_destination)
        return;
    bindForReading();
    const bool whole = right - left == width && bottom - top == height;
    const GLsizei columns = static_cast<GLsizei>(right - left), rows = static_cast<GLsizei>(bottom - top);
    glPixelStorei(GL_PACK_ALIGNMENT, whole ? static_cast<GLint>(m_state.packAlignment) : 4);
    if (whole) {
        glReadPixels(x, y, width, height, format, type, m_destination);
    } else {
        const usize pixel = bytesPerPixel(format, type), rowBytes = static_cast<usize>(columns) * pixel;
        m_scratch.resize(rowBytes * static_cast<usize>(rows));
        glReadPixels(static_cast<GLint>(left), static_cast<GLint>(top), columns, rows, format, type, m_scratch.data());
        for (GLsizei row = 0; row < rows; ++row)
            memcpy(m_destination + stride * static_cast<usize>(top - y + row) + pixel * static_cast<usize>(left - x), m_scratch.data() + rowBytes * static_cast<usize>(row), rowBytes);
    }
    bindForDrawing();
    allocationFailed();
}

void Renderer::resize(u32 width, u32 height)
{
    width = max(width, 1u);
    height = max(height, 1u);
    if (width == m_drawing.width() && height == m_drawing.height())
        return;
    if (width > static_cast<u32>(m_limits.renderbufferSize) || height > static_cast<u32>(m_limits.renderbufferSize))
        return;
    if (!allocateDrawingBuffer(width, height)) {
        while (glGetError() != GL_NO_ERROR) { }
        fail(kContextLost);
        return lose();
    }
    m_needsClear = true;
    m_frameDirty = true;
    bindForDrawing();
}

void Renderer::readFrame(u8* output)
{
    clearDrawingBufferIfNeeded(0);
    m_drawing.resolve();
    readColor(output);
}

void Renderer::readColor(u8* output)
{
    const u32 width = m_drawing.width(), height = m_drawing.height();
    glBindFramebuffer(GL_FRAMEBUFFER, m_drawing.resolvedFramebuffer());
    glPixelStorei(GL_PACK_ALIGNMENT, 4);
    glReadPixels(0, 0, static_cast<GLsizei>(width), static_cast<GLsizei>(height), GL_RGBA, GL_UNSIGNED_BYTE, output);
    const usize stride = static_cast<usize>(width) * 4;
    m_scratch.resize(stride);
    for (u32 y = 0; y < height / 2; ++y) {
        u8* const upper = output + y * stride;
        u8* const lower = output + (height - 1 - y) * stride;
        memcpy(m_scratch.data(), upper, stride);
        memcpy(upper, lower, stride);
        memcpy(lower, m_scratch.data(), stride);
    }
}

void Renderer::capture()
{
    const usize count = static_cast<usize>(m_drawing.width()) * m_drawing.height();
    if (!m_display || m_destinationSize != count * 4)
        return;
    readFrame(m_destination);
    straightenFrame(m_destination, count, !m_options.alpha, m_options.premultipliedAlpha);
    bindForDrawing();
}

void Renderer::present(u32 serial, const Ref<image::LiveSurface>& surface)
{
    if (!m_display)
        return m_frames->publish(serial, 0, 0, {});
    const u32 width = m_drawing.width(), height = m_drawing.height();
    const usize count = static_cast<usize>(width) * height;
    clearDrawingBufferIfNeeded(0);
    m_drawing.resolve();
    if (!updateOutput(surface))
        surface->setReady(false);
    else if (surface->isAttached() || !surface->isReady())
        surface->setReady(showFrame(surface->backdrop()));
    const bool copies = !surface->isComposited();
    Vector<u32, Pool::Raster> pixels;
    if (copies) {
        pixels.resize(count);
        readColor(reinterpret_cast<u8*>(pixels.data()));
        premultiplyFrame(reinterpret_cast<u8*>(pixels.data()), count, !m_options.alpha, m_options.premultipliedAlpha);
    }
    if (m_frameDirty) {
        if (!m_options.preserveDrawingBuffer) {
            m_drawing.discard();
            m_needsClear = true;
        }
        glFlush();
        m_frameDirty = false;
    }
    bindForDrawing();
    if (copies)
        m_frames->publish(serial, width, height, move(pixels));
    else
        m_frames->announce(serial, width, height);
}

void Renderer::deliverFrame()
{
    if (!m_display)
        return m_frames->deliver(0, 0, {});
    const usize count = static_cast<usize>(m_drawing.width()) * m_drawing.height();
    Vector<u32, Pool::Raster> pixels;
    pixels.resize(count);
    readColor(reinterpret_cast<u8*>(pixels.data()));
    premultiplyFrame(reinterpret_cast<u8*>(pixels.data()), count, !m_options.alpha, m_options.premultipliedAlpha);
    bindForDrawing();
    m_frames->deliver(m_drawing.width(), m_drawing.height(), move(pixels));
}

void Renderer::refreshOutput()
{
    if (!m_display || !m_output.surface() || m_frameDirty)
        return;
    showFrame(m_output.surface()->backdrop());
    bindForDrawing();
}

void Renderer::releaseOutput()
{
    m_usedMemory.remove(m_output.bytes());
    m_output.release();
}

bool Renderer::updateOutput(const Ref<image::LiveSurface>& surface)
{
    if (m_output.surface() != surface.get() || surface->retire())
        releaseOutput();
    if (!surface->isWanted() || surface->width() != m_drawing.width() || surface->height() != m_drawing.height())
        return false;
    if (m_output.surface())
        return true;
    const usize bytes = LiveOutput::bytesFor(*surface);
    if (bytes > m_budget - min(MemoryMeter::total(), m_budget) || !m_output.allocate(*m_display, surface))
        return false;
    m_usedMemory.add(bytes);
    return true;
}

bool Renderer::showFrame(u32 backdrop)
{
    constexpr GLenum capabilities[] { GL_BLEND, GL_CULL_FACE, GL_POLYGON_OFFSET_FILL, GL_SAMPLE_ALPHA_TO_COVERAGE, GL_SAMPLE_COVERAGE };
    InternalState internal(*this);
    const auto active = [&](GLenum capability) { return (m_state.capabilities & capabilityBit(capability)) != 0; };
    for (const GLenum capability : capabilities) {
        if (active(capability))
            glDisable(capability);
    }
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_STENCIL_TEST);
    DriverAttribute& attribute = m_driverAttributes[LiveOutput::kPositionAttribute];
    if (attribute.divisor)
        m_vertexDivisor(LiveOutput::kPositionAttribute, 0);
    attribute = {};
    attribute.enabled = true;
    m_attributesDirty = m_texturesDirty = true;
    activateUnit(0);
    m_output.draw(m_drawing.colorTexture(), m_options.alpha && !m_options.premultipliedAlpha, backdrop);
    m_driverTextures[0][0] = m_driverArrayBuffer = 0;
    const bool shown = m_output.present(*m_display);
    glUseProgram(m_program ? m_program->name : 0);
    glViewport(m_state.viewport[0], m_state.viewport[1], m_state.viewport[2], m_state.viewport[3]);
    applyDepthStencil();
    for (const GLenum capability : capabilities) {
        if (active(capability))
            glEnable(capability);
    }
    return shown;
}

void Renderer::getRenderbufferParameter(GLenum name)
{
    if (!m_renderbuffer)
        return fail(GL_INVALID_OPERATION);
    const GLenum format = m_renderbuffer->format;
    const auto bits = [&](GLenum driverName) {
        GLint value = 0;
        glBindRenderbuffer(GL_RENDERBUFFER, m_renderbuffer->name);
        glGetRenderbufferParameteriv(GL_RENDERBUFFER, driverName, &value);
        return static_cast<double>(value);
    };
    switch (name) {
    case GL_RENDERBUFFER_WIDTH: return m_result.set(static_cast<double>(m_renderbuffer->width));
    case GL_RENDERBUFFER_HEIGHT: return m_result.set(static_cast<double>(m_renderbuffer->height));
    case GL_RENDERBUFFER_INTERNAL_FORMAT: return m_result.set(static_cast<double>(format));
    case GL_RENDERBUFFER_RED_SIZE:
    case GL_RENDERBUFFER_GREEN_SIZE:
    case GL_RENDERBUFFER_BLUE_SIZE:
    case GL_RENDERBUFFER_ALPHA_SIZE:
    case GL_RENDERBUFFER_DEPTH_SIZE:
    case GL_RENDERBUFFER_STENCIL_SIZE:
        return m_result.set(bits(name));
    default:
        return fail(GL_INVALID_ENUM);
    }
}

void Renderer::getFramebufferParameter(GLenum point, GLenum name)
{
    if (!m_framebuffer)
        return fail(GL_INVALID_OPERATION);
    const Attachment* const attachment = m_framebuffer->attachment(point);
    if (!attachment)
        return fail(GL_INVALID_ENUM);
    if (attachment->isEmpty()) {
        if (name == GL_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE)
            return m_result.set(static_cast<double>(GL_NONE));
        return fail(GL_INVALID_ENUM);
    }
    if (name == kFloatComponentType && (hasExtension(Extension::ColorBufferFloat) || hasExtension(Extension::ColorBufferHalfFloat))) {
        if (point == kDepthStencilAttachment)
            return fail(GL_INVALID_OPERATION);
        const GLenum type = attachment->texture ? attachment->texture->levels[attachment->face][attachment->level].type : 0;
        const GLenum format = attachment->renderbuffer ? attachment->renderbuffer->format : 0;
        const bool floating = type == GL_FLOAT || type == kHalfFloat || format == kRgba16f || format == kRgb16f || format == kRgba32f;
        return m_result.set(static_cast<double>(floating ? GL_FLOAT : 0x8c17));
    }
    if (name == kAttachmentColorEncoding && hasExtension(Extension::Srgb)) {
        const bool srgb = attachment->texture ? attachment->texture->levels[attachment->face][attachment->level].isSrgb() : attachment->renderbuffer->format == kSrgb8Alpha8;
        return m_result.set(static_cast<double>(srgb ? kSrgb : GL_LINEAR));
    }
    switch (name) {
    case GL_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE:
        return m_result.set(static_cast<double>(attachment->texture ? GL_TEXTURE : GL_RENDERBUFFER));
    case GL_FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL:
        if (attachment->texture)
            return m_result.set(static_cast<double>(attachment->level));
        break;
    case GL_FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE:
        if (attachment->texture)
            return m_result.set(static_cast<double>(attachment->texture->isCube() ? GL_TEXTURE_CUBE_MAP_POSITIVE_X + attachment->face : 0));
        break;
    default:
        break;
    }
    fail(GL_INVALID_ENUM);
}

}
