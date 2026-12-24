#include "base/memory.h"
#include "image/image.h"
#include "image/svg_image.h"
#include "platform/trace.h"

#include <setjmp.h>
#include <spng/spng.h>
#include <src/webp/decode.h>
#include <stdio.h>
#include <string.h>

#include <jpeglib.h>

extern "C" {
#include <nsgif.h>
}

namespace mh::image {

namespace {

MH_ALWAYS_INLINE u32 multiplyAlpha(u32 channel, u32 alpha)
{
    u32 value = channel * alpha + 128;
    return (value + (value >> 8)) >> 8;
}

MH_ALWAYS_INLINE u32 premultipliedFromRgba(const u8* pixel)
{
    u32 alpha = pixel[3];
    if (alpha == 255)
        return 0xff000000u | (static_cast<u32>(pixel[0]) << 16) | (static_cast<u32>(pixel[1]) << 8) | pixel[2];
    if (!alpha)
        return 0;
    return (alpha << 24) | (multiplyAlpha(pixel[0], alpha) << 16) | (multiplyAlpha(pixel[1], alpha) << 8) | multiplyAlpha(pixel[2], alpha);
}

MH_ALWAYS_INLINE u32 premultipliedFromBgra(const u8* pixel)
{
    u32 alpha = pixel[3];
    if (alpha == 255)
        return 0xff000000u | (static_cast<u32>(pixel[2]) << 16) | (static_cast<u32>(pixel[1]) << 8) | pixel[0];
    if (!alpha)
        return 0;
    return (alpha << 24) | (multiplyAlpha(pixel[2], alpha) << 16) | (multiplyAlpha(pixel[1], alpha) << 8) | multiplyAlpha(pixel[0], alpha);
}

bool allocateBitmap(Bitmap& bitmap, u32 width, u32 height)
{
    bitmap.width = width;
    bitmap.height = height;
    bitmap.pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(width) * height * sizeof(u32)));
    if (!bitmap.pixels)
        bitmap = {};
    return bitmap.pixels != nullptr;
}

class Downscaler {
public:
    Downscaler(Bitmap& target, u32 sourceWidth, u32 level)
        : m_target(target)
        , m_sourceWidth(sourceWidth)
        , m_level(level)
    {
    }

    ~Downscaler()
    {
        if (m_sums)
            memory::deallocate(Pool::Image, m_sums, static_cast<usize>(m_target.width) * 4 * sizeof(u32));
    }

    bool initialize()
    {
        if (!m_level)
            return true;
        m_sums = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(m_target.width) * 4 * sizeof(u32)));
        if (m_sums)
            memset(m_sums, 0, static_cast<usize>(m_target.width) * 4 * sizeof(u32));
        return m_sums != nullptr;
    }

    void addRow(const u32* row, u32 sourceRow)
    {
        if (!m_level) {
            memcpy(m_target.pixels + static_cast<usize>(sourceRow) * m_target.width, row, static_cast<usize>(m_target.width) * sizeof(u32));
            return;
        }
        for (u32 x = 0; x < m_sourceWidth; ++x) {
            u32 pixel = row[x];
            u32* sum = m_sums + (x >> m_level) * 4;
            sum[0] += pixel >> 24;
            sum[1] += (pixel >> 16) & 0xff;
            sum[2] += (pixel >> 8) & 0xff;
            sum[3] += pixel & 0xff;
        }
        u32 factor = 1u << m_level;
        u32 targetRow = sourceRow >> m_level;
        bool lastInBand = ((sourceRow + 1) & (factor - 1)) == 0 || sourceRow + 1 == m_sourceHeight;
        if (lastInBand)
            flush(targetRow, sourceRow + 1 - (targetRow << m_level));
    }

    void setSourceHeight(u32 height) { m_sourceHeight = height; }

private:
    void flush(u32 targetRow, u32 rows)
    {
        u32* output = m_target.pixels + static_cast<usize>(targetRow) * m_target.width;
        u32 factor = 1u << m_level;
        for (u32 x = 0; x < m_target.width; ++x) {
            u32 columns = (x + 1) * factor <= m_sourceWidth ? factor : m_sourceWidth - x * factor;
            u32 count = columns * rows;
            u32* sum = m_sums + x * 4;
            u32 half = count / 2;
            output[x] = (((sum[0] + half) / count) << 24) | (((sum[1] + half) / count) << 16) | (((sum[2] + half) / count) << 8) | ((sum[3] + half) / count);
            sum[0] = sum[1] = sum[2] = sum[3] = 0;
        }
    }

    Bitmap& m_target;
    u32* m_sums { nullptr };
    u32 m_sourceWidth;
    u32 m_sourceHeight { 0 };
    u32 m_level;
};

struct JpegError {
    jpeg_error_mgr manager;
    jmp_buf jump;
};

void jpegErrorExit(j_common_ptr info)
{
    longjmp(reinterpret_cast<JpegError*>(info->err)->jump, 1);
}

void jpegSilence(j_common_ptr, int)
{
}

void convertCmykRow(const u8* source, u32* output, u32 width, bool inverted)
{
    for (u32 x = 0; x < width; ++x) {
        u32 c = source[x * 4];
        u32 m = source[x * 4 + 1];
        u32 y = source[x * 4 + 2];
        u32 k = source[x * 4 + 3];
        if (!inverted) {
            c = 255 - c;
            m = 255 - m;
            y = 255 - y;
            k = 255 - k;
        }
        output[x] = 0xff000000u | (multiplyAlpha(c, k) << 16) | (multiplyAlpha(m, k) << 8) | multiplyAlpha(y, k);
    }
}

bool decodeJpeg(const u8* data, usize length, u32 level, Bitmap& bitmap)
{
    jpeg_decompress_struct decoder;
    JpegError error;
    u8* volatile scratch = nullptr;
    volatile usize scratchSize = 0;
    decoder.err = jpeg_std_error(&error.manager);
    error.manager.error_exit = &jpegErrorExit;
    error.manager.emit_message = &jpegSilence;
    if (setjmp(error.jump)) {
        jpeg_destroy_decompress(&decoder);
        if (scratch)
            memory::deallocate(Pool::Image, scratch, scratchSize);
        releaseBitmap(bitmap);
        return false;
    }
    jpeg_create_decompress(&decoder);
    jpeg_mem_src(&decoder, data, static_cast<unsigned long>(length));
    jpeg_read_header(&decoder, TRUE);
    bool cmyk = decoder.jpeg_color_space == JCS_CMYK || decoder.jpeg_color_space == JCS_YCCK;
    decoder.out_color_space = cmyk ? JCS_CMYK : JCS_EXT_BGRA;
    decoder.scale_num = 1;
    decoder.scale_denom = 1u << level;
    decoder.dct_method = JDCT_ISLOW;
    jpeg_start_decompress(&decoder);
    if (!allocateBitmap(bitmap, decoder.output_width, decoder.output_height)) {
        jpeg_destroy_decompress(&decoder);
        return false;
    }
    if (cmyk) {
        scratchSize = static_cast<usize>(decoder.output_width) * 4;
        scratch = static_cast<u8*>(memory::allocate(Pool::Image, scratchSize));
    }
    bool inverted = decoder.saw_Adobe_marker;
    while (decoder.output_scanline < decoder.output_height) {
        u32* row = bitmap.pixels + static_cast<usize>(decoder.output_scanline) * bitmap.width;
        JSAMPROW target = cmyk ? scratch : reinterpret_cast<JSAMPROW>(row);
        if (jpeg_read_scanlines(&decoder, &target, 1) != 1)
            break;
        if (cmyk)
            convertCmykRow(scratch, row, bitmap.width, inverted);
    }
    jpeg_finish_decompress(&decoder);
    jpeg_destroy_decompress(&decoder);
    if (scratch)
        memory::deallocate(Pool::Image, scratch, scratchSize);
    return true;
}

void* spngMalloc(size_t size)
{
    return memory::tryAllocateSized(Pool::Image, size);
}

void* spngRealloc(void* pointer, size_t size)
{
    return memory::tryReallocateSized(Pool::Image, pointer, size);
}

void* spngCalloc(size_t count, size_t size)
{
    return memory::tryAllocateSizedZeroed(Pool::Image, count, size);
}

void spngFree(void* pointer)
{
    if (pointer)
        memory::deallocateSized(Pool::Image, pointer);
}

class PngDecoder {
public:
    PngDecoder()
    {
        spng_alloc allocator { &spngMalloc, &spngRealloc, &spngCalloc, &spngFree };
        m_context = spng_ctx_new2(&allocator, 0);
    }

    ~PngDecoder()
    {
        if (m_context)
            spng_ctx_free(m_context);
        if (m_row)
            memory::deallocate(Pool::Image, m_row, m_rowSize);
    }

    bool decode(const u8* data, usize length, u32 level, Bitmap& bitmap)
    {
        if (!m_context)
            return false;
        spng_set_crc_action(m_context, SPNG_CRC_USE, SPNG_CRC_USE);
        spng_set_image_limits(m_context, kMaximumDimension, kMaximumDimension);
        spng_set_chunk_limits(m_context, kMaximumEncodedSize, kMaximumEncodedSize);
        if (spng_set_png_buffer(m_context, data, length))
            return false;
        spng_ihdr header;
        if (spng_get_ihdr(m_context, &header))
            return false;
        if (!allocateBitmap(bitmap, scaledDimension(header.width, level), scaledDimension(header.height, level)))
            return false;
        if (header.interlace_method)
            return decodeInterlaced(header, level, bitmap);
        m_rowSize = static_cast<usize>(header.width) * 4;
        m_row = static_cast<u8*>(memory::tryAllocate(Pool::Image, m_rowSize));
        Downscaler downscaler(bitmap, header.width, level);
        downscaler.setSourceHeight(header.height);
        if (!m_row || !downscaler.initialize() || spng_decode_image(m_context, nullptr, 0, SPNG_FMT_RGBA8, SPNG_DECODE_TRNS | SPNG_DECODE_PROGRESSIVE)) {
            releaseBitmap(bitmap);
            return false;
        }
        u32* converted = reinterpret_cast<u32*>(m_row);
        for (u32 row = 0; row < header.height; ++row) {
            int status = spng_decode_row(m_context, m_row, m_rowSize);
            if (status && status != SPNG_EOI) {
                fillRemaining(downscaler, converted, row, header);
                return true;
            }
            for (u32 x = 0; x < header.width; ++x)
                converted[x] = premultipliedFromRgba(m_row + x * 4);
            downscaler.addRow(converted, row);
            if (status == SPNG_EOI)
                break;
        }
        return true;
    }

private:
    void fillRemaining(Downscaler& downscaler, u32* row, u32 first, const spng_ihdr& header)
    {
        memset(row, 0, static_cast<usize>(header.width) * sizeof(u32));
        for (u32 index = first; index < header.height; ++index)
            downscaler.addRow(row, index);
    }

    bool decodeInterlaced(const spng_ihdr& header, u32 level, Bitmap& bitmap)
    {
        usize size = 0;
        if (spng_decoded_image_size(m_context, SPNG_FMT_RGBA8, &size)) {
            releaseBitmap(bitmap);
            return false;
        }
        u8* image = static_cast<u8*>(memory::tryAllocate(Pool::Image, size));
        if (!image || spng_decode_image(m_context, image, size, SPNG_FMT_RGBA8, SPNG_DECODE_TRNS)) {
            if (image)
                memory::deallocate(Pool::Image, image, size);
            releaseBitmap(bitmap);
            return false;
        }
        m_rowSize = static_cast<usize>(header.width) * 4;
        m_row = static_cast<u8*>(memory::tryAllocate(Pool::Image, m_rowSize));
        Downscaler downscaler(bitmap, header.width, level);
        downscaler.setSourceHeight(header.height);
        bool ok = m_row && downscaler.initialize();
        u32* converted = reinterpret_cast<u32*>(m_row);
        for (u32 row = 0; ok && row < header.height; ++row) {
            const u8* source = image + static_cast<usize>(row) * header.width * 4;
            for (u32 x = 0; x < header.width; ++x)
                converted[x] = premultipliedFromRgba(source + x * 4);
            downscaler.addRow(converted, row);
        }
        memory::deallocate(Pool::Image, image, size);
        if (!ok)
            releaseBitmap(bitmap);
        return ok;
    }

    spng_ctx* m_context { nullptr };
    u8* m_row { nullptr };
    usize m_rowSize { 0 };
};

bool decodeWebp(const u8* data, usize length, u32 level, Bitmap& bitmap)
{
    WebPDecoderConfig config;
    if (!WebPInitDecoderConfig(&config) || WebPGetFeatures(data, length, &config.input) != VP8_STATUS_OK)
        return false;
    u32 width = scaledDimension(static_cast<u32>(config.input.width), level);
    u32 height = scaledDimension(static_cast<u32>(config.input.height), level);
    if (!allocateBitmap(bitmap, width, height))
        return false;
    if (level) {
        config.options.use_scaling = 1;
        config.options.scaled_width = static_cast<int>(width);
        config.options.scaled_height = static_cast<int>(height);
    }
    config.output.colorspace = MODE_bgrA;
    config.output.is_external_memory = 1;
    config.output.u.RGBA.rgba = reinterpret_cast<uint8_t*>(bitmap.pixels);
    config.output.u.RGBA.stride = static_cast<int>(width * sizeof(u32));
    config.output.u.RGBA.size = static_cast<usize>(width) * height * sizeof(u32);
    VP8StatusCode status = WebPDecode(data, length, &config);
    WebPFreeDecBuffer(&config.output);
    if (status != VP8_STATUS_OK && status != VP8_STATUS_SUSPENDED && status != VP8_STATUS_NOT_ENOUGH_DATA) {
        releaseBitmap(bitmap);
        return false;
    }
    return true;
}

struct GifFrame {
    u32 width;
    u32 height;
    u8* pixels;
};

nsgif_bitmap_t* createGifFrame(int width, int height)
{
    usize size = static_cast<usize>(width) * static_cast<usize>(height) * 4;
    GifFrame* frame = static_cast<GifFrame*>(memory::tryAllocate(Pool::Image, sizeof(GifFrame)));
    if (!frame)
        return nullptr;
    frame->width = static_cast<u32>(width);
    frame->height = static_cast<u32>(height);
    frame->pixels = static_cast<u8*>(memory::tryAllocate(Pool::Image, size));
    if (!frame->pixels) {
        memory::deallocate(Pool::Image, frame, sizeof(GifFrame));
        return nullptr;
    }
    memset(frame->pixels, 0, size);
    return frame;
}

void destroyGifFrame(nsgif_bitmap_t* bitmap)
{
    GifFrame* frame = static_cast<GifFrame*>(bitmap);
    memory::deallocate(Pool::Image, frame->pixels, static_cast<usize>(frame->width) * frame->height * 4);
    memory::deallocate(Pool::Image, frame, sizeof(GifFrame));
}

uint8_t* gifFrameBuffer(nsgif_bitmap_t* bitmap)
{
    return static_cast<GifFrame*>(bitmap)->pixels;
}

bool decodeGif(const u8* data, usize length, u32 level, Bitmap& bitmap)
{
    nsgif_bitmap_cb_vt callbacks {};
    callbacks.create = &createGifFrame;
    callbacks.destroy = &destroyGifFrame;
    callbacks.get_buffer = &gifFrameBuffer;
    nsgif_t* gif = nullptr;
    if (nsgif_create(&callbacks, NSGIF_BITMAP_FMT_B8G8R8A8, &gif) != NSGIF_OK)
        return false;
    nsgif_error scanned = nsgif_data_scan(gif, length, data);
    nsgif_data_complete(gif);
    nsgif_bitmap_t* decoded = nullptr;
    if ((scanned != NSGIF_OK && scanned != NSGIF_ERR_END_OF_DATA) || nsgif_frame_decode(gif, 0, &decoded) != NSGIF_OK || !decoded) {
        nsgif_destroy(gif);
        return false;
    }
    const GifFrame& frame = *static_cast<GifFrame*>(decoded);
    bool ok = allocateBitmap(bitmap, scaledDimension(frame.width, level), scaledDimension(frame.height, level));
    if (ok) {
        Downscaler downscaler(bitmap, frame.width, level);
        downscaler.setSourceHeight(frame.height);
        u32* row = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(frame.width) * sizeof(u32)));
        ok = row && downscaler.initialize();
        for (u32 y = 0; ok && y < frame.height; ++y) {
            const u8* source = frame.pixels + static_cast<usize>(y) * frame.width * 4;
            for (u32 x = 0; x < frame.width; ++x)
                row[x] = premultipliedFromBgra(source + x * 4);
            downscaler.addRow(row, y);
        }
        if (row)
            memory::deallocate(Pool::Image, row, static_cast<usize>(frame.width) * sizeof(u32));
        if (!ok)
            releaseBitmap(bitmap);
    }
    nsgif_destroy(gif);
    return ok;
}

}

bool decodeImage(const u8* data, usize length, const ImageInfo& info, u32 level, Bitmap& bitmap)
{
    char label[96];
    snprintf(label, sizeof(label), "%ux%u bytes=%llu level=%u", info.width, info.height, static_cast<unsigned long long>(length), level);
    platform::trace::Scope timing("image.decode", 0, StringView::fromCString(label));
    bitmap = {};
    if (level > kMaximumLevel)
        level = kMaximumLevel;
    switch (info.format) {
    case ImageFormat::Jpeg:
        return decodeJpeg(data, length, level, bitmap);
    case ImageFormat::Png: {
        PngDecoder decoder;
        return decoder.decode(data, length, level, bitmap);
    }
    case ImageFormat::Webp:
        return decodeWebp(data, length, level, bitmap);
    case ImageFormat::Gif:
        return decodeGif(data, length, level, bitmap);
    case ImageFormat::Svg:
        return decodeSvg(data, length, info, level, bitmap);
    case ImageFormat::Unknown:
        break;
    }
    return false;
}

}
