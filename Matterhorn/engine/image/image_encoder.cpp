#include "image/image_encoder.h"

#include <setjmp.h>
#include <stdio.h>
#include <jpeglib.h>

namespace mh::image {

namespace {

struct EncoderError {
    jpeg_error_mgr manager;
    jmp_buf jump;
};

struct Destination {
    jpeg_destination_mgr manager;
    Vector<u8, Pool::Image>* output;
    JOCTET buffer[4096];
};

struct Encoder {
    jpeg_compress_struct jpeg {};
    EncoderError error;
    Destination destination;
    Vector<JSAMPLE, Pool::Image> row;
};

void encoderFailed(j_common_ptr jpeg)
{
    longjmp(reinterpret_cast<EncoderError*>(jpeg->err)->jump, 1);
}

void initializeDestination(j_compress_ptr jpeg)
{
    auto& destination = *reinterpret_cast<Destination*>(jpeg->dest);
    destination.manager.next_output_byte = destination.buffer;
    destination.manager.free_in_buffer = sizeof(destination.buffer);
}

boolean appendDestination(j_compress_ptr jpeg)
{
    auto& destination = *reinterpret_cast<Destination*>(jpeg->dest);
    destination.output->append(destination.buffer, sizeof(destination.buffer));
    initializeDestination(jpeg);
    return TRUE;
}

void finalizeDestination(j_compress_ptr jpeg)
{
    auto& destination = *reinterpret_cast<Destination*>(jpeg->dest);
    destination.output->append(destination.buffer, sizeof(destination.buffer) - destination.manager.free_in_buffer);
}

void writeJpeg(Encoder& encoder, const u8* rgba, u32 width, u32 height, int quality)
{
    auto& jpeg = encoder.jpeg;
    jpeg_create_compress(&jpeg);
    jpeg.dest = &encoder.destination.manager;
    jpeg.image_width = width;
    jpeg.image_height = height;
    jpeg.input_components = 3;
    jpeg.in_color_space = JCS_RGB;
    jpeg_set_defaults(&jpeg);
    jpeg_set_quality(&jpeg, quality, TRUE);
    jpeg.optimize_coding = TRUE;
    jpeg.density_unit = 1;
    jpeg.X_density = jpeg.Y_density = 96;
    if (quality == 100) {
        jpeg.comp_info[0].h_samp_factor = 1;
        jpeg.comp_info[0].v_samp_factor = 1;
    }
    jpeg_start_compress(&jpeg, TRUE);
    while (jpeg.next_scanline < height) {
        const u8* source = rgba + static_cast<usize>(jpeg.next_scanline) * width * 4;
        JSAMPLE* row = encoder.row.data();
        for (u32 x = 0; x < width; ++x, source += 4, row += 3) {
            const u32 alpha = source[3];
            for (unsigned channel = 0; channel < 3; ++channel)
                row[channel] = static_cast<JSAMPLE>((source[channel] * alpha + 127) / 255);
        }
        JSAMPROW scanline = encoder.row.data();
        jpeg_write_scanlines(&jpeg, &scanline, 1);
    }
    jpeg_finish_compress(&jpeg);
}

}

bool encodeCanvasJpeg(const u8* rgba, u32 width, u32 height, int quality, Vector<u8, Pool::Image>& output)
{
    if (!rgba || !width || !height || width > JPEG_MAX_DIMENSION || height > JPEG_MAX_DIMENSION)
        return false;
    void* storage = memory::tryAllocate(Pool::Image, sizeof(Encoder));
    if (!storage)
        return false;
    auto* encoder = constructAt<Encoder>(storage);
    encoder->jpeg.err = jpeg_std_error(&encoder->error.manager);
    encoder->error.manager.error_exit = &encoderFailed;
    encoder->destination.manager.init_destination = &initializeDestination;
    encoder->destination.manager.empty_output_buffer = &appendDestination;
    encoder->destination.manager.term_destination = &finalizeDestination;
    encoder->destination.output = &output;
    encoder->row.resize(static_cast<usize>(width) * 3);
    output.clear();
    const bool success = setjmp(encoder->error.jump) == 0;
    if (success)
        writeJpeg(*encoder, rgba, width, height, quality);
    jpeg_destroy_compress(&encoder->jpeg);
    destroyAt(encoder);
    memory::deallocate(Pool::Image, storage, sizeof(Encoder));
    if (!success)
        output.clear();
    return success;
}

}
