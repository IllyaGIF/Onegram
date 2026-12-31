#include "image/avif.h"

#include "image/avif_container.h"
#include "image/bitmap_writer.h"

#include <dav1d/include/dav1d/dav1d.h>
#include <errno.h>

namespace mh::image {

namespace {

constexpr u32 kPictureAlignment = 128;

struct PictureMemory {
    void* block;
    usize size;
};

struct PictureBudget {
    usize remaining;
};

int allocatePicture(Dav1dPicture* picture, void* cookie)
{
    auto& budget = *static_cast<PictureBudget*>(cookie);
    const usize sampleSize = picture->p.bpc > 8 ? 2 : 1;
    const u64 width = (static_cast<u64>(picture->p.w) + kPictureAlignment - 1) & ~static_cast<u64>(kPictureAlignment - 1);
    const u64 height = (static_cast<u64>(picture->p.h) + kPictureAlignment - 1) & ~static_cast<u64>(kPictureAlignment - 1);
    const bool hasChroma = picture->p.layout != DAV1D_PIXEL_LAYOUT_I400;
    const bool halfWidth = picture->p.layout != DAV1D_PIXEL_LAYOUT_I444;
    const bool halfHeight = picture->p.layout == DAV1D_PIXEL_LAYOUT_I420;
    const auto rowSize = [](u64 bytes) { return bytes & 1023 ? bytes : bytes + DAV1D_PICTURE_ALIGNMENT; };
    const u64 lumaStride = rowSize(width * sampleSize);
    const u64 chromaStride = hasChroma ? rowSize((width >> halfWidth) * sampleSize) : 0;
    const u64 lumaSize = lumaStride * height;
    const u64 chromaSize = chromaStride * (height >> halfHeight);
    const u64 total = lumaSize + chromaSize * 2 + DAV1D_PICTURE_ALIGNMENT * 2;
    if (total > budget.remaining)
        return DAV1D_ERR(ENOMEM);
    auto* memory = static_cast<PictureMemory*>(memory::tryAllocate(Pool::Image, sizeof(PictureMemory)));
    void* block = memory ? memory::tryAllocate(Pool::Image, static_cast<usize>(total)) : nullptr;
    if (!block) {
        if (memory)
            memory::deallocate(Pool::Image, memory, sizeof(PictureMemory));
        return DAV1D_ERR(ENOMEM);
    }
    *memory = { block, static_cast<usize>(total) };
    budget.remaining -= memory->size;
    const uptr aligned = (reinterpret_cast<uptr>(block) + DAV1D_PICTURE_ALIGNMENT - 1) & ~static_cast<uptr>(DAV1D_PICTURE_ALIGNMENT - 1);
    auto* pixels = reinterpret_cast<u8*>(aligned);
    picture->data[0] = pixels;
    picture->data[1] = hasChroma ? pixels + lumaSize : nullptr;
    picture->data[2] = hasChroma ? pixels + lumaSize + chromaSize : nullptr;
    picture->stride[0] = static_cast<ptrdiff_t>(lumaStride);
    picture->stride[1] = static_cast<ptrdiff_t>(chromaStride);
    picture->allocator_data = memory;
    return 0;
}

void releasePicture(Dav1dPicture* picture, void* cookie)
{
    auto* memory = static_cast<PictureMemory*>(picture->allocator_data);
    static_cast<PictureBudget*>(cookie)->remaining += memory->size;
    memory::deallocate(Pool::Image, memory->block, memory->size);
    memory::deallocate(Pool::Image, memory, sizeof(PictureMemory));
}

class Frame {
public:
    explicit Frame(PictureBudget& budget)
        : m_budget(budget)
    {
    }

    ~Frame()
    {
        if (m_picture.data[0])
            dav1d_picture_unref(&m_picture);
    }

    Frame(const Frame&) = delete;
    Frame& operator=(const Frame&) = delete;

    bool decode(const u8* bytes, usize size, u32 width, u32 height, u8 operatingPoint)
    {
        Dav1dSettings settings;
        dav1d_default_settings(&settings);
        settings.n_threads = 1;
        settings.max_frame_delay = 1;
        settings.all_layers = 0;
        settings.operating_point = operatingPoint;
        settings.frame_size_limit = width * height;
        settings.allocator = { &m_budget, &allocatePicture, &releasePicture };
        settings.logger = {};
        Dav1dContext* context = nullptr;
        if (dav1d_open(&context, &settings) < 0)
            return false;
        Dav1dData input {};
        bool valid = dav1d_data_wrap(&input, bytes, size, [](const uint8_t*, void*) { }, nullptr) >= 0;
        while (valid) {
            if (input.sz) {
                const int sent = dav1d_send_data(context, &input);
                valid = sent >= 0 || sent == DAV1D_ERR(EAGAIN);
            }
            Dav1dPicture next {};
            const int received = valid ? dav1d_get_picture(context, &next) : 0;
            if (received >= 0 && next.data[0]) {
                if (m_picture.data[0])
                    dav1d_picture_unref(&m_picture);
                m_picture = next;
            } else if (received == DAV1D_ERR(EAGAIN) && !input.sz) {
                break;
            } else if (received != DAV1D_ERR(EAGAIN)) {
                valid = false;
            }
        }
        if (input.sz)
            dav1d_data_unref(&input);
        dav1d_close(&context);
        return valid && m_picture.data[0] && static_cast<u32>(m_picture.p.w) == width && static_cast<u32>(m_picture.p.h) == height;
    }

    const Dav1dPicture& picture() const { return m_picture; }

private:
    PictureBudget& m_budget;
    Dav1dPicture m_picture {};
};

void widenRow(const Dav1dPicture& picture, u32 plane, u32 row, u32 count, u16* output)
{
    const u8* source = static_cast<const u8*>(picture.data[plane]) + static_cast<ptrdiff_t>(row) * picture.stride[plane ? 1 : 0];
    if (picture.p.bpc > 8) {
        memcpy(output, source, count * sizeof(u16));
        return;
    }
    for (u32 x = 0; x < count; ++x)
        output[x] = source[x];
}

MH_ALWAYS_INLINE u32 clampByte(i32 value)
{
    return static_cast<u32>(value < 0 ? 0 : value > 255 ? 255 : value);
}

class ColorConverter {
public:
    bool initialize(const Dav1dPicture& picture, const AvifColor& description)
    {
        const Dav1dSequenceHeader& sequence = *picture.seq_hdr;
        const u32 matrix = description.isPresent ? description.matrix : static_cast<u32>(sequence.mtrx);
        const u32 primaries = description.isPresent ? description.primaries : static_cast<u32>(sequence.pri);
        const bool fullRange = description.isPresent ? description.fullRange : sequence.color_range != 0;
        const u32 depth = static_cast<u32>(picture.p.bpc);
        double red, blue;
        switch (matrix) {
        case 0:
            m_isIdentity = picture.p.layout == DAV1D_PIXEL_LAYOUT_I444;
            red = 0.299, blue = 0.114;
            break;
        case 1:
            red = 0.2126, blue = 0.0722;
            break;
        case 2:
        case 5:
        case 6:
            red = 0.299, blue = 0.114;
            break;
        case 4:
            red = 0.30, blue = 0.11;
            break;
        case 7:
            red = 0.212, blue = 0.087;
            break;
        case 9:
            red = 0.2627, blue = 0.0593;
            break;
        case 12:
            red = primaries == 9 ? 0.2627 : 0.2126, blue = primaries == 9 ? 0.0593 : 0.0722;
            break;
        default:
            return false;
        }
        m_shift = depth + 6;
        const double unit = static_cast<double>(1u << m_shift);
        const u32 extra = depth - 8;
        const double maximum = static_cast<double>((1u << depth) - 1);
        const double luma = 255 * unit / (fullRange ? maximum : static_cast<double>(219u << extra));
        const double chroma = 255 * unit / (fullRange ? maximum : static_cast<double>(224u << extra));
        const double green = 1 - red - blue;
        m_blackLevel = fullRange ? 0 : 16 << extra;
        m_middle = 1 << (depth - 1);
        m_luma = rounded(luma);
        m_redFromV = rounded(chroma * 2 * (1 - red));
        m_blueFromU = rounded(chroma * 2 * (1 - blue));
        m_greenFromU = rounded(chroma * 2 * (1 - blue) * blue / green);
        m_greenFromV = rounded(chroma * 2 * (1 - red) * red / green);
        const usize width = static_cast<usize>(picture.p.w) + 2;
        m_rows.resize(width * 4);
        m_y = m_rows.data();
        m_u = m_y + width;
        m_v = m_u + width;
        m_blend = m_v + width;
        return true;
    }

    void convert(const Dav1dPicture& picture, u32 row, u32* output)
    {
        const u32 width = static_cast<u32>(picture.p.w);
        widenRow(picture, 0, row, width, m_y);
        const i32 bias = 1 << (m_shift - 1);
        if (picture.p.layout == DAV1D_PIXEL_LAYOUT_I400) {
            for (u32 x = 0; x < width; ++x)
                output[x] = 0xff000000u | clampByte(((m_y[x] - m_blackLevel) * m_luma + bias) >> m_shift) * 0x010101u;
            return;
        }
        readChroma(picture, 1, row, m_u);
        readChroma(picture, 2, row, m_v);
        if (m_isIdentity) {
            for (u32 x = 0; x < width; ++x) {
                const auto channel = [&](u32 value) { return clampByte(((static_cast<i32>(value) - m_blackLevel) * m_luma + bias) >> m_shift); };
                output[x] = 0xff000000u | (channel(m_v[x]) << 16) | (channel(m_y[x]) << 8) | channel(m_u[x]);
            }
            return;
        }
        const i32 blackLevel = m_blackLevel, middle = m_middle, luma = m_luma, shift = m_shift;
        const i32 redFromV = m_redFromV, blueFromU = m_blueFromU, greenFromU = m_greenFromU, greenFromV = m_greenFromV;
        const u16* __restrict y = m_y;
        const u16* __restrict u = m_u;
        const u16* __restrict v = m_v;
        u32* __restrict target = output;
        for (u32 x = 0; x < width; ++x) {
            const i32 light = (y[x] - blackLevel) * luma + bias;
            const i32 blueSide = u[x] - middle;
            const i32 redSide = v[x] - middle;
            const u32 red = clampByte((light + redSide * redFromV) >> shift);
            const u32 green = clampByte((light - blueSide * greenFromU - redSide * greenFromV) >> shift);
            const u32 blue = clampByte((light + blueSide * blueFromU) >> shift);
            target[x] = 0xff000000u | (red << 16) | (green << 8) | blue;
        }
    }

private:
    static i32 rounded(double value) { return static_cast<i32>(value + 0.5); }

    void readChroma(const Dav1dPicture& picture, u32 plane, u32 row, u16* output)
    {
        const u32 width = static_cast<u32>(picture.p.w);
        if (picture.p.layout == DAV1D_PIXEL_LAYOUT_I444) {
            widenRow(picture, plane, row, width, output);
            return;
        }
        const u32 count = (width + 1) / 2;
        u16* __restrict blend = m_blend;
        if (picture.p.layout == DAV1D_PIXEL_LAYOUT_I420) {
            const u32 last = (static_cast<u32>(picture.p.h) + 1) / 2 - 1;
            const u32 near = row / 2;
            const u32 far = row & 1 ? min(near + 1, last) : near ? near - 1 : 0;
            widenRow(picture, plane, near, count, blend);
            const ptrdiff_t offset = static_cast<ptrdiff_t>(far) * picture.stride[1];
            if (picture.p.bpc > 8) {
                const u16* other = reinterpret_cast<const u16*>(static_cast<const u8*>(picture.data[plane]) + offset);
                for (u32 x = 0; x < count; ++x)
                    blend[x] = static_cast<u16>(blend[x] * 3 + other[x]);
            } else {
                const u8* other = static_cast<const u8*>(picture.data[plane]) + offset;
                for (u32 x = 0; x < count; ++x)
                    blend[x] = static_cast<u16>(blend[x] * 3 + other[x]);
            }
        } else {
            widenRow(picture, plane, row, count, blend);
            for (u32 x = 0; x < count; ++x)
                blend[x] = static_cast<u16>(blend[x] * 4);
        }
        output[0] = static_cast<u16>((blend[0] + 2) >> 2);
        for (u32 x = 0; x + 1 < count; ++x) {
            const u32 left = blend[x], right = blend[x + 1];
            output[x * 2 + 1] = static_cast<u16>((left * 3 + right + 8) >> 4);
            output[x * 2 + 2] = static_cast<u16>((left + right * 3 + 8) >> 4);
        }
        if (!(width & 1))
            output[width - 1] = static_cast<u16>((blend[count - 1] + 2) >> 2);
    }

    Vector<u16, Pool::Image> m_rows;
    u16* m_y { nullptr };
    u16* m_u { nullptr };
    u16* m_v { nullptr };
    u16* m_blend { nullptr };
    i32 m_luma { 0 };
    i32 m_redFromV { 0 };
    i32 m_blueFromU { 0 };
    i32 m_greenFromU { 0 };
    i32 m_greenFromV { 0 };
    i32 m_blackLevel { 0 };
    i32 m_middle { 0 };
    u32 m_shift { 0 };
    bool m_isIdentity { false };
};

class AlphaConverter {
public:
    void initialize(const Dav1dPicture& picture)
    {
        const u32 depth = static_cast<u32>(picture.p.bpc);
        const bool fullRange = picture.seq_hdr->color_range != 0;
        const i32 black = fullRange ? 0 : 16 << (depth - 8);
        const i32 range = fullRange ? (1 << depth) - 1 : 219 << (depth - 8);
        m_levels.resize(1u << depth);
        for (i32 value = 0; value < 1 << depth; ++value)
            m_levels[static_cast<usize>(value)] = clampByte(((value - black) * 255 + range / 2) / range) << 24;
        m_samples.resize(static_cast<usize>(picture.p.w));
    }

    void apply(const Dav1dPicture& picture, u32 row, u32 count, u32* pixels)
    {
        widenRow(picture, 0, row, count, m_samples.data());
        const u16* samples = m_samples.data();
        const u32* levels = m_levels.data();
        for (u32 x = 0; x < count; ++x)
            pixels[x] = (pixels[x] & 0xffffffu) | levels[samples[x]];
    }

private:
    Vector<u32, Pool::Image> m_levels;
    Vector<u16, Pool::Image> m_samples;
};

void premultiplyRow(u32* pixels, u32 count)
{
    for (u32 x = 0; x < count; ++x) {
        const u32 pixel = pixels[x];
        const u32 alpha = pixel >> 24;
        u32 sides = (pixel & 0xff00ffu) * alpha + 0x800080u;
        u32 middle = ((pixel >> 8) & 0xffu) * alpha + 0x80u;
        sides = ((sides + ((sides >> 8) & 0xff00ffu)) >> 8) & 0xff00ffu;
        middle = (middle + (middle >> 8)) & 0xff00u;
        pixels[x] = (pixel & 0xff000000u) | sides | middle;
    }
}

void unpremultiplyRow(u32* pixels, u32 count)
{
    for (u32 x = 0; x < count; ++x) {
        const u32 pixel = pixels[x];
        const u32 alpha = pixel >> 24;
        if (alpha == 255)
            continue;
        const auto channel = [&](u32 shift) {
            return (alpha ? min((((pixel >> shift) & 0xff) * 255 + alpha / 2) / alpha, 255u) : 0) << shift;
        };
        pixels[x] = (alpha << 24) | channel(16) | channel(8) | channel(0);
    }
}

void finishRow(u32* pixels, u32 count, bool isPremultiplied, AlphaMode mode)
{
    if (mode == AlphaMode::Premultiplied && !isPremultiplied)
        premultiplyRow(pixels, count);
    else if (mode == AlphaMode::Straight && isPremultiplied)
        unpremultiplyRow(pixels, count);
}

class AvifDecoder {
public:
    AvifDecoder(const AvifContainer& container, AlphaMode mode)
        : m_container(container)
        , m_mode(mode)
        , m_color(container.color())
        , m_alpha(container.alpha())
    {
    }

    ~AvifDecoder()
    {
        if (m_canvas)
            memory::deallocate(Pool::Image, m_canvas, canvasSize());
    }

    AvifDecoder(const AvifDecoder&) = delete;
    AvifDecoder& operator=(const AvifDecoder&) = delete;

    bool decode(u32 level, Bitmap& bitmap)
    {
        if (!m_container.resolveGrid(m_color) || (m_container.hasAlpha() && !m_container.resolveGrid(m_alpha)))
            return false;
        const bool valid = needsCanvas() ? decodeCanvas(level, bitmap) : decodeRows(level, bitmap);
        if (!valid)
            releaseBitmap(bitmap);
        return valid;
    }

private:
    usize canvasSize() const { return static_cast<usize>(m_color.width) * m_color.height * sizeof(u32); }

    bool needsCanvas() const
    {
        const AvifRegion& region = m_container.region();
        return m_color.isGrid || m_alpha.isGrid || m_container.quarterTurns() || m_container.isMirrored() || region.width != m_color.width || region.height != m_color.height;
    }

    bool decodeTile(const AvifPicture& picture, u32 index, Frame& frame)
    {
        Vector<u8, Pool::Image> storage;
        const u8* bytes;
        usize size;
        return m_container.payload(m_container.tileItem(picture, index), storage, bytes, size)
            && frame.decode(bytes, size, picture.tileWidth, picture.tileHeight, picture.operatingPoint);
    }

    bool decodeRows(u32 level, Bitmap& bitmap)
    {
        Frame color(m_budget), alpha(m_budget);
        if (!decodeTile(m_color, 0, color) || (m_container.hasAlpha() && !decodeTile(m_alpha, 0, alpha))
            || !allocateBitmap(bitmap, scaledDimension(m_color.width, level), scaledDimension(m_color.height, level)))
            return false;
        ColorConverter converter;
        Downscaler downscaler(bitmap, m_color.width, level);
        downscaler.setSourceHeight(m_color.height);
        if (!converter.initialize(color.picture(), m_container.colorDescription()) || !downscaler.initialize())
            return false;
        Vector<u32, Pool::Image> row;
        AlphaConverter blender;
        row.resize(m_color.width);
        if (m_container.hasAlpha())
            blender.initialize(alpha.picture());
        for (u32 y = 0; y < m_color.height; ++y) {
            converter.convert(color.picture(), y, row.data());
            if (m_container.hasAlpha()) {
                blender.apply(alpha.picture(), y, m_color.width, row.data());
                finishRow(row.data(), m_color.width, m_container.isPremultiplied(), m_mode);
            }
            downscaler.addRow(row.data(), y);
        }
        return true;
    }

    template <typename Paint> bool forEachTile(const AvifPicture& picture, Paint&& paint)
    {
        for (u32 index = 0; index < picture.rows * picture.columns; ++index) {
            Frame frame(m_budget);
            if (!decodeTile(picture, index, frame))
                return false;
            const u32 left = index % picture.columns * picture.tileWidth;
            const u32 top = index / picture.columns * picture.tileHeight;
            const u32 columns = min(picture.tileWidth, picture.width - left);
            const u32 rows = min(picture.tileHeight, picture.height - top);
            if (!paint(frame.picture(), m_canvas + static_cast<usize>(top) * m_color.width + left, columns, rows))
                return false;
        }
        return true;
    }

    bool decodeCanvas(u32 level, Bitmap& bitmap)
    {
        if (static_cast<u64>(m_color.width) * m_color.height * sizeof(u32) > m_budget.remaining)
            return false;
        m_canvas = static_cast<u32*>(memory::tryAllocate(Pool::Image, canvasSize()));
        if (!m_canvas)
            return false;
        m_budget.remaining -= canvasSize();
        Vector<u32, Pool::Image> row;
        row.resize(max(max(m_color.tileWidth, m_container.width()), m_container.height()));
        const usize pitch = m_color.width;
        const bool painted = forEachTile(m_color, [&](const Dav1dPicture& picture, u32* target, u32 columns, u32 rows) {
            ColorConverter converter;
            if (!converter.initialize(picture, m_container.colorDescription()))
                return false;
            for (u32 y = 0; y < rows; ++y) {
                converter.convert(picture, y, row.data());
                memcpy(target + y * pitch, row.data(), columns * sizeof(u32));
            }
            return true;
        });
        if (!painted)
            return false;
        if (m_container.hasAlpha()) {
            const bool blended = forEachTile(m_alpha, [&](const Dav1dPicture& picture, u32* target, u32 columns, u32 rows) {
                AlphaConverter blender;
                blender.initialize(picture);
                for (u32 y = 0; y < rows; ++y)
                    blender.apply(picture, y, columns, target + y * pitch);
                return true;
            });
            if (!blended)
                return false;
        }
        const u32 width = m_container.width(), height = m_container.height();
        if (!allocateBitmap(bitmap, scaledDimension(width, level), scaledDimension(height, level)))
            return false;
        Downscaler downscaler(bitmap, width, level);
        downscaler.setSourceHeight(height);
        if (!downscaler.initialize())
            return false;
        for (u32 y = 0; y < height; ++y) {
            for (u32 x = 0; x < width; ++x)
                row[x] = orientedPixel(x, y);
            if (m_container.hasAlpha())
                finishRow(row.data(), width, m_container.isPremultiplied(), m_mode);
            downscaler.addRow(row.data(), y);
        }
        return true;
    }

    u32 orientedPixel(u32 x, u32 y) const
    {
        const AvifRegion& region = m_container.region();
        if (m_container.isMirrored()) {
            if (m_container.mirrorAxis())
                x = m_container.width() - 1 - x;
            else
                y = m_container.height() - 1 - y;
        }
        u32 column = x, row = y;
        switch (m_container.quarterTurns()) {
        case 1:
            column = region.width - 1 - y, row = x;
            break;
        case 2:
            column = region.width - 1 - x, row = region.height - 1 - y;
            break;
        case 3:
            column = y, row = region.height - 1 - x;
            break;
        }
        return m_canvas[static_cast<usize>(region.top + row) * m_color.width + region.left + column];
    }

    const AvifContainer& m_container;
    AlphaMode m_mode;
    AvifPicture m_color;
    AvifPicture m_alpha;
    PictureBudget m_budget { kMaximumWorkingMemory };
    u32* m_canvas { nullptr };
};

}

bool isAvif(const u8* data, usize length)
{
    return AvifContainer::isAvif(data, length);
}

bool readAvifInfo(const u8* data, usize length, ImageInfo& info)
{
    AvifContainer container;
    if (!container.parse(data, length))
        return false;
    info.width = container.width();
    info.height = container.height();
    return true;
}

bool decodeAvif(const u8* data, usize length, u32 level, AlphaMode alpha, Bitmap& bitmap)
{
    AvifContainer container;
    return container.parse(data, length) && AvifDecoder(container, alpha).decode(level, bitmap);
}

}
