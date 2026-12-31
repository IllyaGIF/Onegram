#include "webgl/renderer.h"

#include "base/utility.h"

namespace mh::webgl {

namespace {

class DecodedImage {
public:
    DecodedImage(const image::Image* image, bool premultiplied)
    {
        if (!image)
            return;
        const image::ImageInfo& info = image->info();
        if (info.format == image::ImageFormat::Unknown) {
            image::ImageCache unused(0);
            if (const image::Bitmap* bitmap = image->decoded(0, unused))
                m_source = { reinterpret_cast<const u8*>(bitmap->pixels), bitmap->width, bitmap->height, SourceAlpha::Premultiplied, true };
            return;
        }
        const bool straight = !premultiplied && info.format != image::ImageFormat::Jpeg && info.format != image::ImageFormat::Gif;
        const SourceAlpha alpha = info.format == image::ImageFormat::Jpeg ? SourceAlpha::Opaque : straight ? SourceAlpha::Straight : SourceAlpha::Premultiplied;
        if (image::decodeImage(image->data(), image->size(), info, 0, m_bitmap, straight ? image::AlphaMode::Straight : image::AlphaMode::Premultiplied))
            m_source = { reinterpret_cast<const u8*>(m_bitmap.pixels), m_bitmap.width, m_bitmap.height, alpha, true };
    }
    ~DecodedImage()
    {
        if (m_bitmap.pixels)
            image::releaseBitmap(m_bitmap);
    }
    DecodedImage(const DecodedImage&) = delete;
    DecodedImage& operator=(const DecodedImage&) = delete;

    const PixelSource& source() const { return m_source; }

private:
    image::Bitmap m_bitmap {};
    PixelSource m_source {};
};

constexpr usize kZeroBatch = 256u << 10;
constexpr i32 kFromSource = -1;

struct CompressedFormat {
    GLenum format;
    u32 blockWidth;
    u32 blockHeight;
    u32 blockBytes;
    u32 minimumBlocks;
    Extension extension;
};

constexpr CompressedFormat kCompressedFormats[] = {
    { 0x83f0, 4, 4, 8, 0, Extension::CompressedS3tc },
    { 0x83f1, 4, 4, 8, 0, Extension::CompressedS3tc },
    { 0x83f2, 4, 4, 16, 0, Extension::CompressedS3tc },
    { 0x83f3, 4, 4, 16, 0, Extension::CompressedS3tc },
    { 0x8c00, 4, 4, 8, 2, Extension::CompressedPvrtc },
    { 0x8c01, 8, 4, 8, 2, Extension::CompressedPvrtc },
    { 0x8c02, 4, 4, 8, 2, Extension::CompressedPvrtc },
    { 0x8c03, 8, 4, 8, 2, Extension::CompressedPvrtc },
};

const CompressedFormat* compressedFormat(GLenum format)
{
    for (const CompressedFormat& candidate : kCompressedFormats) {
        if (candidate.format == format)
            return &candidate;
    }
    return nullptr;
}

bool isFace(GLenum target) { return target >= GL_TEXTURE_CUBE_MAP_POSITIVE_X && target <= GL_TEXTURE_CUBE_MAP_NEGATIVE_Z; }

bool isDepth(GLenum format) { return format == GL_DEPTH_COMPONENT || format == kDepthStencil; }

bool isPacked(GLenum type) { return type == GL_UNSIGNED_SHORT_5_6_5 || type == GL_UNSIGNED_SHORT_4_4_4_4 || type == GL_UNSIGNED_SHORT_5_5_5_1; }

u32 channelMask(GLenum format)
{
    switch (format) {
    case GL_ALPHA: return 8;
    case GL_LUMINANCE: return 1;
    case GL_LUMINANCE_ALPHA: return 9;
    case GL_RGB: return 7;
    default: return 15;
    }
}

}

void Renderer::activateUnit(u32 unit)
{
    if (m_driverUnit == unit)
        return;
    m_driverUnit = unit;
    glActiveTexture(GL_TEXTURE0 + unit);
}

void Renderer::bindDriverTexture(u32 unit, bool cube, GLuint name)
{
    if (m_driverTextures[unit][cube] == name)
        return;
    activateUnit(unit);
    m_driverTextures[unit][cube] = name;
    glBindTexture(cube ? GL_TEXTURE_CUBE_MAP : GL_TEXTURE_2D, name);
}

Texture* Renderer::boundTexture(GLenum target)
{
    if (target != GL_TEXTURE_2D && target != GL_TEXTURE_CUBE_MAP) {
        fail(GL_INVALID_ENUM);
        return nullptr;
    }
    const bool cube = target == GL_TEXTURE_CUBE_MAP;
    Texture* const texture = cube ? m_units[m_unit].cube.get() : m_units[m_unit].flat.get();
    if (!texture) {
        fail(GL_INVALID_OPERATION);
        return nullptr;
    }
    bindDriverTexture(m_unit, cube, texture->name);
    activateUnit(m_unit);
    return texture;
}

Texture* Renderer::textureForUpload(GLenum target, u32& face)
{
    face = isFace(target) ? target - GL_TEXTURE_CUBE_MAP_POSITIVE_X : 0;
    if (!isFace(target) && target != GL_TEXTURE_2D) {
        fail(GL_INVALID_ENUM);
        return nullptr;
    }
    return boundTexture(isFace(target) ? GL_TEXTURE_CUBE_MAP : GL_TEXTURE_2D);
}

bool Renderer::checkLevel(GLenum target, i32 level, i32 width, i32 height)
{
    const u32 levels = isFace(target) ? m_limits.cubeLevels : m_limits.levels;
    const i32 size = isFace(target) ? m_limits.cubeSize : m_limits.textureSize;
    if (level < 0 || static_cast<u32>(level) >= levels || width < 0 || height < 0 || width > size >> level || height > size >> level
        || (isFace(target) && width != height) || (level && ((width && !isPowerOfTwo(static_cast<u32>(width))) || (height && !isPowerOfTwo(static_cast<u32>(height)))))) {
        fail(GL_INVALID_VALUE);
        return false;
    }
    return true;
}

bool Renderer::checkFormat(GLenum format, GLenum type)
{
    const bool color = format == GL_ALPHA || format == GL_LUMINANCE || format == GL_LUMINANCE_ALPHA || format == GL_RGB || format == GL_RGBA
        || ((format == kSrgb || format == kSrgbAlpha) && hasExtension(Extension::Srgb));
    const bool depth = isDepth(format) && hasExtension(Extension::DepthTexture);
    const bool floating = (type == GL_FLOAT && hasExtension(Extension::TextureFloat)) || (type == kHalfFloat && hasExtension(Extension::TextureHalfFloat));
    const bool integral = hasExtension(Extension::DepthTexture) && (type == GL_UNSIGNED_SHORT || type == GL_UNSIGNED_INT || type == kUnsignedInt248);
    if ((!color && !depth) || (type != GL_UNSIGNED_BYTE && !isPacked(type) && !floating && !integral)) {
        fail(GL_INVALID_ENUM);
        return false;
    }
    bool matches = false;
    if (format == GL_DEPTH_COMPONENT)
        matches = type == GL_UNSIGNED_SHORT || type == GL_UNSIGNED_INT;
    else if (format == kDepthStencil)
        matches = type == kUnsignedInt248;
    else if (type == GL_UNSIGNED_SHORT_5_6_5)
        matches = format == GL_RGB;
    else if (isPacked(type))
        matches = format == GL_RGBA;
    else if (format == kSrgb || format == kSrgbAlpha)
        matches = type == GL_UNSIGNED_BYTE;
    else
        matches = type == GL_UNSIGNED_BYTE || floating;
    if (!matches)
        fail(GL_INVALID_OPERATION);
    return matches;
}

void Renderer::levelChanged(Texture& texture)
{
    texture.completenessKnown = false;
    m_texturesDirty = true;
    ++m_storageVersion;
}

bool Renderer::payloadDimensions(Payload& payload, i32& width, i32& height)
{
    if (!payload.image && !payload.width)
        return false;
    width = static_cast<i32>(payload.width ? payload.width : payload.image->info().width);
    height = static_cast<i32>(payload.height ? payload.height : payload.image->info().height);
    return true;
}

const u8* Renderer::prepareUpload(Payload& payload, u32 width, u32 height, GLenum format, GLenum type, bool& valid)
{
    valid = false;
    usize stride = 0, length = 0;
    if (!imageByteLength(width, height, format, type, m_state.unpack.alignment, stride, length)) {
        fail(GL_INVALID_VALUE);
        return nullptr;
    }
    if (payload.image || payload.width) {
        PixelRules rules = m_state.unpack;
        if (payload.bitmapAlpha != BitmapAlpha::Unpacked) {
            rules.flipY = false;
            rules.premultiplyAlpha = payload.bitmapAlpha == BitmapAlpha::Premultiplied;
        }
        DecodedImage decoded(payload.image.get(), rules.premultiplyAlpha);
        const PixelSource source = payload.image ? decoded.source() : PixelSource { payload.bytes, width, height, SourceAlpha::Straight, false };
        if (!source.bytes || source.width != width || source.height != height) {
            fail(GL_INVALID_VALUE);
            return nullptr;
        }
        m_scratch.resize(length + 8);
        convertPixels(source, format, type, rules, m_scratch.data());
        valid = true;
        return m_scratch.data();
    }
    if (payload.size < length) {
        fail(GL_INVALID_OPERATION);
        return nullptr;
    }
    valid = true;
    if ((!m_state.unpack.flipY && !m_state.unpack.premultiplyAlpha) || !length)
        return payload.bytes;
    m_scratch.resize(length + 8);
    adjustPixels(payload.bytes, width, height, format, type, m_state.unpack, m_scratch.data());
    return m_scratch.data();
}

void Renderer::uploadZeros(GLenum target, u32 level, u32 width, u32 height, GLenum format, GLenum type)
{
    const usize stride = static_cast<usize>(width) * bytesPerPixel(format, type);
    const u32 rows = clamp<u32>(static_cast<u32>(kZeroBatch / stride), 1, height);
    m_scratch.resize(stride * rows);
    memset(m_scratch.data(), 0, m_scratch.size());
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    for (u32 y = 0; y < height; y += rows)
        glTexSubImage2D(target, static_cast<GLint>(level), 0, static_cast<GLint>(y), static_cast<GLsizei>(width), static_cast<GLsizei>(min(rows, height - y)), format, type, m_scratch.data());
    glPixelStorei(GL_UNPACK_ALIGNMENT, static_cast<GLint>(m_state.unpack.alignment));
}

void Renderer::texImage(const u32* words, Payload* payload)
{
    const GLenum target = words[1], internalFormat = words[3], format = words[7], type = words[8];
    const i32 level = static_cast<i32>(words[2]);
    i32 width = static_cast<i32>(words[4]), height = static_cast<i32>(words[5]);
    if (width == kFromSource && (!payload || !payloadDimensions(*payload, width, height)))
        return fail(GL_INVALID_VALUE);
    if (!isFace(target) && target != GL_TEXTURE_2D)
        return fail(GL_INVALID_ENUM);
    if (!checkFormat(format, type) || !checkLevel(target, level, width, height))
        return;
    if (words[6])
        return fail(GL_INVALID_VALUE);
    if (internalFormat != format)
        return fail(GL_INVALID_OPERATION);
    if (isDepth(format) && (target != GL_TEXTURE_2D || level || payload))
        return fail(GL_INVALID_OPERATION);
    u32 face = 0;
    Texture* const texture = textureForUpload(target, face);
    if (!texture)
        return;
    bool valid = true;
    const u32 columns = static_cast<u32>(width), rows = static_cast<u32>(height);
    const u8* const bytes = payload ? prepareUpload(*payload, columns, rows, format, type, valid) : nullptr;
    if (!valid)
        return;
    TextureLevel& info = texture->level(face, static_cast<u32>(level));
    const usize size = static_cast<usize>(columns) * rows * bytesPerPixel(format, type);
    if (!reserveMemory(size, info.bytes))
        return;
    glTexImage2D(target, level, static_cast<GLint>(format), width, height, 0, format, type, bytes);
    info = {};
    if (allocationFailed()) {
        m_usedMemory.remove(size);
    } else {
        info = { columns, rows, format, type, static_cast<u32>(size), false };
        if (!payload && size && !isDepth(format))
            uploadZeros(target, static_cast<u32>(level), columns, rows, format, type);
    }
    levelChanged(*texture);
}

void Renderer::texSubImage(const u32* words, Payload* payload)
{
    const GLenum target = words[1], format = words[7], type = words[8];
    const i32 level = static_cast<i32>(words[2]), x = static_cast<i32>(words[3]), y = static_cast<i32>(words[4]);
    i32 width = static_cast<i32>(words[5]), height = static_cast<i32>(words[6]);
    if (width == kFromSource && (!payload || !payloadDimensions(*payload, width, height)))
        return fail(GL_INVALID_VALUE);
    if (!isFace(target) && target != GL_TEXTURE_2D)
        return fail(GL_INVALID_ENUM);
    if (!checkFormat(format, type))
        return;
    u32 face = 0;
    Texture* const texture = textureForUpload(target, face);
    if (!texture)
        return;
    if (level < 0 || static_cast<u32>(level) >= kMaximumLevels || x < 0 || y < 0 || width < 0 || height < 0)
        return fail(GL_INVALID_VALUE);
    const TextureLevel& info = texture->level(face, static_cast<u32>(level));
    if (!info.isDefined())
        return fail(GL_INVALID_OPERATION);
    if (static_cast<i64>(x) + width > info.width || static_cast<i64>(y) + height > info.height)
        return fail(GL_INVALID_VALUE);
    if (info.format != format || info.type != type || info.compressed || isDepth(format))
        return fail(GL_INVALID_OPERATION);
    if (!payload)
        return fail(GL_INVALID_VALUE);
    bool valid = true;
    const u8* const bytes = prepareUpload(*payload, static_cast<u32>(width), static_cast<u32>(height), format, type, valid);
    if (!valid || !width || !height)
        return;
    glTexSubImage2D(target, level, x, y, width, height, format, type, bytes);
}

bool Renderer::compressedFormatAllowed(GLenum format) const
{
    const CompressedFormat* const known = compressedFormat(format);
    return known && hasExtension(known->extension);
}

usize Renderer::compressedBytes(GLenum format, u32 width, u32 height) const
{
    const CompressedFormat& known = *compressedFormat(format);
    const u32 columns = max((width + known.blockWidth - 1) / known.blockWidth, known.minimumBlocks);
    const u32 rows = max((height + known.blockHeight - 1) / known.blockHeight, known.minimumBlocks);
    return static_cast<usize>(columns) * rows * known.blockBytes;
}

void Renderer::compressedTexImage(const u32* words, const Payload& payload)
{
    const GLenum target = words[1], format = words[3];
    const i32 level = static_cast<i32>(words[2]), width = static_cast<i32>(words[4]), height = static_cast<i32>(words[5]);
    if ((!isFace(target) && target != GL_TEXTURE_2D) || !compressedFormatAllowed(format))
        return fail(GL_INVALID_ENUM);
    if (!checkLevel(target, level, width, height))
        return;
    if (words[6])
        return fail(GL_INVALID_VALUE);
    u32 face = 0;
    Texture* const texture = textureForUpload(target, face);
    if (!texture)
        return;
    const CompressedFormat& known = *compressedFormat(format);
    const u32 columns = static_cast<u32>(width), rows = static_cast<u32>(height);
    if (known.minimumBlocks) {
        if (!isPowerOfTwo(columns) || !isPowerOfTwo(rows))
            return fail(GL_INVALID_VALUE);
    } else {
        const auto valid = [&](u32 size, u32 block) { return !(size % block) || (level && size < block); };
        if (!valid(columns, known.blockWidth) || !valid(rows, known.blockHeight))
            return fail(GL_INVALID_OPERATION);
    }
    const usize size = compressedBytes(format, columns, rows);
    if (payload.size != size)
        return fail(GL_INVALID_VALUE);
    TextureLevel& info = texture->level(face, static_cast<u32>(level));
    if (!reserveMemory(size, info.bytes))
        return;
    glCompressedTexImage2D(target, level, format, width, height, 0, static_cast<GLsizei>(size), payload.bytes);
    info = {};
    if (allocationFailed())
        m_usedMemory.remove(size);
    else
        info = { columns, rows, format, GL_UNSIGNED_BYTE, static_cast<u32>(size), true };
    levelChanged(*texture);
}

void Renderer::compressedTexSubImage(const u32* words, const Payload& payload)
{
    const GLenum target = words[1], format = words[7];
    const i32 level = static_cast<i32>(words[2]), x = static_cast<i32>(words[3]), y = static_cast<i32>(words[4]);
    const i32 width = static_cast<i32>(words[5]), height = static_cast<i32>(words[6]);
    if ((!isFace(target) && target != GL_TEXTURE_2D) || !compressedFormatAllowed(format))
        return fail(GL_INVALID_ENUM);
    u32 face = 0;
    Texture* const texture = textureForUpload(target, face);
    if (!texture)
        return;
    if (level < 0 || static_cast<u32>(level) >= kMaximumLevels || x < 0 || y < 0 || width < 0 || height < 0)
        return fail(GL_INVALID_VALUE);
    const TextureLevel& info = texture->level(face, static_cast<u32>(level));
    if (!info.isDefined() || info.format != format)
        return fail(GL_INVALID_OPERATION);
    if (static_cast<i64>(x) + width > info.width || static_cast<i64>(y) + height > info.height)
        return fail(GL_INVALID_VALUE);
    if (payload.size != compressedBytes(format, static_cast<u32>(width), static_cast<u32>(height)))
        return fail(GL_INVALID_VALUE);
    const CompressedFormat& known = *compressedFormat(format);
    const bool whole = !x && !y && static_cast<u32>(width) == info.width && static_cast<u32>(height) == info.height;
    const auto aligned = [](i32 offset, i32 size, u32 limit, u32 block) {
        return !(static_cast<u32>(offset) % block) && (!(static_cast<u32>(size) % block) || static_cast<u32>(offset + size) == limit);
    };
    if (known.minimumBlocks ? !whole : !aligned(x, width, info.width, known.blockWidth) || !aligned(y, height, info.height, known.blockHeight))
        return fail(GL_INVALID_OPERATION);
    if (!width || !height)
        return;
    glCompressedTexSubImage2D(target, level, x, y, width, height, format, static_cast<GLsizei>(payload.size), payload.bytes);
    allocationFailed();
}

void Renderer::copyTexImage(const u32* words)
{
    const GLenum target = words[1], format = words[3];
    const i32 level = static_cast<i32>(words[2]), x = static_cast<i32>(words[4]), y = static_cast<i32>(words[5]);
    const i32 width = static_cast<i32>(words[6]), height = static_cast<i32>(words[7]);
    if ((!isFace(target) && target != GL_TEXTURE_2D) || (format != GL_ALPHA && format != GL_LUMINANCE && format != GL_LUMINANCE_ALPHA && format != GL_RGB && format != GL_RGBA))
        return fail(GL_INVALID_ENUM);
    if (!checkLevel(target, level, width, height))
        return;
    if (words[8])
        return fail(GL_INVALID_VALUE);
    u32 face = 0;
    Texture* const texture = textureForUpload(target, face);
    ReadTarget source {};
    if (!texture || !readTarget(source))
        return;
    if (channelMask(format) & ~channelMask(source.format))
        return fail(GL_INVALID_OPERATION);
    if (m_framebuffer && m_framebuffer->color.texture.get() == texture && m_framebuffer->color.face == face && m_framebuffer->color.level == static_cast<u32>(level))
        return fail(GL_INVALID_OPERATION);
    const GLenum type = source.type == GL_FLOAT || source.type == kHalfFloat ? source.type : GL_UNSIGNED_BYTE;
    const u32 columns = static_cast<u32>(width), rows = static_cast<u32>(height);
    TextureLevel& info = texture->level(face, static_cast<u32>(level));
    const usize size = static_cast<usize>(columns) * rows * bytesPerPixel(format, type);
    if (!reserveMemory(size, info.bytes))
        return;
    glTexImage2D(target, level, static_cast<GLint>(format), width, height, 0, format, type, nullptr);
    info = {};
    if (allocationFailed()) {
        m_usedMemory.remove(size);
        return levelChanged(*texture);
    }
    info = { columns, rows, format, type, static_cast<u32>(size), false };
    levelChanged(*texture);
    if (!size)
        return;
    const i64 left = max<i64>(x, 0), top = max<i64>(y, 0);
    const i64 right = min<i64>(static_cast<i64>(x) + width, source.width), bottom = min<i64>(static_cast<i64>(y) + height, source.height);
    if (right - left != width || bottom - top != height)
        uploadZeros(target, static_cast<u32>(level), columns, rows, format, type);
    if (right > left && bottom > top) {
        bindForReading();
        glCopyTexSubImage2D(target, level, static_cast<GLint>(left - x), static_cast<GLint>(top - y), static_cast<GLint>(left), static_cast<GLint>(top),
            static_cast<GLsizei>(right - left), static_cast<GLsizei>(bottom - top));
        bindForDrawing();
        allocationFailed();
    }
}

void Renderer::copyTexSubImage(const u32* words)
{
    const GLenum target = words[1];
    const i32 level = static_cast<i32>(words[2]), offsetX = static_cast<i32>(words[3]), offsetY = static_cast<i32>(words[4]);
    const i32 x = static_cast<i32>(words[5]), y = static_cast<i32>(words[6]), width = static_cast<i32>(words[7]), height = static_cast<i32>(words[8]);
    if (!isFace(target) && target != GL_TEXTURE_2D)
        return fail(GL_INVALID_ENUM);
    u32 face = 0;
    Texture* const texture = textureForUpload(target, face);
    if (!texture)
        return;
    if (level < 0 || static_cast<u32>(level) >= kMaximumLevels || offsetX < 0 || offsetY < 0 || width < 0 || height < 0)
        return fail(GL_INVALID_VALUE);
    const TextureLevel& info = texture->level(face, static_cast<u32>(level));
    if (!info.isDefined())
        return fail(GL_INVALID_OPERATION);
    if (static_cast<i64>(offsetX) + width > info.width || static_cast<i64>(offsetY) + height > info.height)
        return fail(GL_INVALID_VALUE);
    ReadTarget source {};
    if (!readTarget(source))
        return;
    if (info.compressed || isDepth(info.format) || channelMask(info.format) & ~channelMask(source.format))
        return fail(GL_INVALID_OPERATION);
    if (m_framebuffer && m_framebuffer->color.texture.get() == texture && m_framebuffer->color.face == face && m_framebuffer->color.level == static_cast<u32>(level))
        return fail(GL_INVALID_OPERATION);
    const i64 left = max<i64>(x, 0), top = max<i64>(y, 0);
    const i64 right = min<i64>(static_cast<i64>(x) + width, source.width), bottom = min<i64>(static_cast<i64>(y) + height, source.height);
    if (right <= left || bottom <= top)
        return;
    bindForReading();
    glCopyTexSubImage2D(target, level, static_cast<GLint>(offsetX + left - x), static_cast<GLint>(offsetY + top - y), static_cast<GLint>(left), static_cast<GLint>(top),
        static_cast<GLsizei>(right - left), static_cast<GLsizei>(bottom - top));
    bindForDrawing();
    allocationFailed();
}

void Renderer::generateMipmap(GLenum target)
{
    Texture* const texture = boundTexture(target);
    if (!texture)
        return;
    const TextureLevel base = texture->levels[0][0];
    if (!texture->hasCompleteFaces() || !isPowerOfTwo(base.width) || !isPowerOfTwo(base.height) || base.compressed || isDepth(base.format) || base.format == kSrgb || base.format == kSrgbAlpha)
        return fail(GL_INVALID_OPERATION);
    const u32 count = mipmapLevels(base.width, base.height);
    usize added = 0, replaced = 0;
    for (u32 index = 1; index < count; ++index) {
        added += static_cast<usize>(max(base.width >> index, 1u)) * max(base.height >> index, 1u) * bytesPerPixel(base.format, base.type) * texture->faces();
        for (u32 face = 0; face < texture->faces(); ++face)
            replaced += texture->levels[face][index].bytes;
    }
    if (!reserveMemory(added, replaced))
        return;
    glGenerateMipmap(target);
    if (allocationFailed()) {
        m_usedMemory.remove(added);
        return;
    }
    for (u32 face = 0; face < texture->faces(); ++face) {
        for (u32 index = 1; index < count; ++index) {
            const u32 width = max(base.width >> index, 1u), height = max(base.height >> index, 1u);
            texture->levels[face][index] = { width, height, base.format, base.type, width * height * bytesPerPixel(base.format, base.type), false };
        }
    }
    levelChanged(*texture);
}

void Renderer::texParameter(GLenum target, GLenum name, float value)
{
    Texture* const texture = boundTexture(target);
    if (!texture)
        return;
    const GLint choice = static_cast<GLint>(value);
    switch (name) {
    case GL_TEXTURE_MIN_FILTER:
        if (choice != GL_NEAREST && choice != GL_LINEAR && (choice < GL_NEAREST_MIPMAP_NEAREST || choice > GL_LINEAR_MIPMAP_LINEAR))
            return fail(GL_INVALID_ENUM);
        texture->minimumFilter = choice;
        break;
    case GL_TEXTURE_MAG_FILTER:
        if (choice != GL_NEAREST && choice != GL_LINEAR)
            return fail(GL_INVALID_ENUM);
        texture->magnificationFilter = choice;
        break;
    case GL_TEXTURE_WRAP_S:
    case GL_TEXTURE_WRAP_T:
        if (choice != GL_REPEAT && choice != GL_CLAMP_TO_EDGE && choice != GL_MIRRORED_REPEAT)
            return fail(GL_INVALID_ENUM);
        (name == GL_TEXTURE_WRAP_S ? texture->wrapS : texture->wrapT) = choice;
        break;
    case kTextureAnisotropy:
        if (!hasExtension(Extension::Anisotropy))
            return fail(GL_INVALID_ENUM);
        if (!(value >= 1))
            return fail(GL_INVALID_VALUE);
        texture->anisotropy = min(value, m_limits.anisotropy);
        glTexParameterf(target, name, texture->anisotropy);
        return;
    default:
        return fail(GL_INVALID_ENUM);
    }
    glTexParameteri(target, name, choice);
    texture->completenessKnown = false;
    m_texturesDirty = true;
}

void Renderer::getTexParameter(GLenum target, GLenum name)
{
    const Texture* const texture = boundTexture(target);
    if (!texture)
        return;
    switch (name) {
    case GL_TEXTURE_MIN_FILTER: return m_result.set(static_cast<double>(texture->minimumFilter));
    case GL_TEXTURE_MAG_FILTER: return m_result.set(static_cast<double>(texture->magnificationFilter));
    case GL_TEXTURE_WRAP_S: return m_result.set(static_cast<double>(texture->wrapS));
    case GL_TEXTURE_WRAP_T: return m_result.set(static_cast<double>(texture->wrapT));
    case kTextureAnisotropy:
        if (hasExtension(Extension::Anisotropy))
            return m_result.set(static_cast<double>(texture->anisotropy));
        break;
    default:
        break;
    }
    fail(GL_INVALID_ENUM);
}

void Renderer::deleteTexture(u32 id)
{
    Texture* const texture = m_textures.get(id);
    if (!texture)
        return;
    const u32 units = static_cast<u32>(m_limits.shader.combinedTextureUnits);
    for (u32 unit = 0; unit < units; ++unit) {
        if (m_units[unit].flat.get() == texture)
            m_units[unit].flat.reset();
        if (m_units[unit].cube.get() == texture)
            m_units[unit].cube.reset();
        for (u32 cube = 0; cube < 2; ++cube) {
            if (m_driverTextures[unit][cube] == texture->name)
                bindDriverTexture(unit, cube != 0, 0);
        }
    }
    if (m_framebuffer) {
        constexpr GLenum points[] = { GL_COLOR_ATTACHMENT0, GL_DEPTH_ATTACHMENT, GL_STENCIL_ATTACHMENT, kDepthStencilAttachment };
        for (const GLenum point : points) {
            Attachment& attachment = *m_framebuffer->attachment(point);
            if (attachment.texture.get() == texture) {
                attachment = {};
                applyAttachment(point, attachment);
            }
        }
    }
    usize bytes = 0;
    for (const auto& face : texture->levels) {
        for (const TextureLevel& level : face)
            bytes += level.bytes;
    }
    m_usedMemory.remove(bytes);
    m_texturesDirty = true;
    m_textures.remove(id);
}

GLuint Renderer::blackTexture(bool cube)
{
    GLuint& name = m_blackTextures[cube];
    if (name)
        return name;
    constexpr u8 black[] = { 0, 0, 0, 255 };
    glGenTextures(1, &name);
    bindDriverTexture(m_driverUnit, cube, name);
    const GLenum target = cube ? GL_TEXTURE_CUBE_MAP : GL_TEXTURE_2D;
    glTexParameteri(target, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(target, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(target, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(target, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    for (u32 face = 0; face < (cube ? kCubeFaces : 1); ++face)
        glTexImage2D(cube ? GL_TEXTURE_CUBE_MAP_POSITIVE_X + face : GL_TEXTURE_2D, 0, GL_RGBA, 1, 1, 0, GL_RGBA, GL_UNSIGNED_BYTE, black);
    return name;
}

}
