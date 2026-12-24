#ifndef TGFlacDecoder_h
#define TGFlacDecoder_h

#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>


typedef struct TGFLACBitReader {
    FILE *file;
    uint8_t byte;
    int bitsLeft;
    int failed;
} TGFLACBitReader;

typedef struct TGFLACSeekPoint {
    uint64_t sample;
    uint64_t offset;
} TGFLACSeekPoint;

typedef struct TGFLACDecoder {
    FILE *file;
    long dataOffset;
    long fileSize;
    uint32_t sampleRate;
    uint32_t channels;
    uint32_t bitsPerSample;
    uint32_t minBlockSize;
    uint32_t maxBlockSize;
    TGFLACSeekPoint *seekPoints;
    uint32_t seekPointCount;
    uint64_t totalFrames;
    uint64_t decodedFramePosition;
    uint32_t frameBlockSize;
    uint32_t frameReadOffset;
    int32_t *sampleStorage;
    int32_t *samples[8];
    int failed;
    int needMoreData;
} TGFLACDecoder;

static uint16_t tgflac_be16(const uint8_t *p)
{
    return (uint16_t)(((uint16_t)p[0] << 8) | p[1]);
}

static uint32_t tgflac_be24(const uint8_t *p)
{
    return ((uint32_t)p[0] << 16) | ((uint32_t)p[1] << 8) | p[2];
}

static uint64_t tgflac_be64(const uint8_t *p)
{
    uint64_t v = 0;
    int i;
    for (i = 0; i < 8; i++)
        v = (v << 8) | p[i];
    return v;
}

static void tgflac_br_init(TGFLACBitReader *br, FILE *file)
{
    br->file = file;
    br->byte = 0;
    br->bitsLeft = 0;
    br->failed = 0;
}

static uint32_t tgflac_br_bits(TGFLACBitReader *br, int count)
{
    uint32_t value = 0;
    while (count > 0 && !br->failed)
    {
        int take;
        if (br->bitsLeft == 0)
        {
            int c = getc_unlocked(br->file);
            if (c == EOF)
            {
                br->failed = 1;
                return 0;
            }
            br->byte = (uint8_t)c;
            br->bitsLeft = 8;
        }
        take = count < br->bitsLeft ? count : br->bitsLeft;
        value = (value << take) | ((br->byte >> (br->bitsLeft - take)) & ((1u << take) - 1u));
        br->bitsLeft -= take;
        count -= take;
    }
    return value;
}

static int32_t tgflac_br_sbits(TGFLACBitReader *br, int count)
{
    uint32_t value;
    if (count <= 0)
        return 0;
    value = tgflac_br_bits(br, count);
    if (count < 32 && (value & (1u << (count - 1))))
        value |= ~((1u << count) - 1u);
    return (int32_t)value;
}

static void tgflac_br_align(TGFLACBitReader *br)
{
    br->bitsLeft = 0;
}

static int tgflac_br_unary(TGFLACBitReader *br)
{
    int value = 0;
    while (!br->failed)
    {
        if (tgflac_br_bits(br, 1) != 0)
            return value;
        value++;
        if (value > 0x7fffffff / 2)
        {
            br->failed = 1;
            return 0;
        }
    }
    return 0;
}

static uint64_t tgflac_read_utf8_uint(TGFLACBitReader *br)
{
    uint8_t first = (uint8_t)tgflac_br_bits(br, 8);
    int bytes = 0;
    uint64_t value;
    int i;
    if ((first & 0x80) == 0)
        return first;
    while (bytes < 7 && (first & (0x80 >> bytes)) != 0)
        bytes++;
    if (bytes < 2 || bytes > 7)
    {
        br->failed = 1;
        return 0;
    }
    value = first & ((1u << (7 - bytes)) - 1u);
    for (i = 1; i < bytes; i++)
    {
        uint8_t c = (uint8_t)tgflac_br_bits(br, 8);
        if ((c & 0xC0) != 0x80)
        {
            br->failed = 1;
            return 0;
        }
        value = (value << 6) | (c & 0x3F);
    }
    return value;
}

static int32_t tgflac_rice_signed(TGFLACBitReader *br, int parameter)
{
    uint64_t quotient = (uint64_t)tgflac_br_unary(br);
    uint64_t remainder = parameter == 0 ? 0 : tgflac_br_bits(br, parameter);
    uint64_t folded = (quotient << parameter) | remainder;
    return (int32_t)((folded >> 1) ^ (uint64_t)-(int64_t)(folded & 1));
}

static int tgflac_decode_residual(TGFLACBitReader *br, int32_t *samples, uint32_t blockSize, int predictorOrder)
{
    uint32_t method = tgflac_br_bits(br, 2);
    uint32_t partitionOrder;
    uint32_t partitions;
    uint32_t partition;
    int parameterBits;
    uint32_t out = (uint32_t)predictorOrder;
    if (method > 1)
        return 0;
    parameterBits = method == 0 ? 4 : 5;
    partitionOrder = tgflac_br_bits(br, 4);
    if (partitionOrder > 15 || (blockSize >> partitionOrder) == 0)
        return 0;
    partitions = 1u << partitionOrder;
    for (partition = 0; partition < partitions; partition++)
    {
        uint32_t count = blockSize >> partitionOrder;
        uint32_t parameter;
        uint32_t i;
        if (partition == 0)
        {
            if (count < (uint32_t)predictorOrder)
                return 0;
            count -= (uint32_t)predictorOrder;
        }
        parameter = tgflac_br_bits(br, parameterBits);
        if (parameter == ((1u << parameterBits) - 1u))
        {
            uint32_t rawBits = tgflac_br_bits(br, 5);
            for (i = 0; i < count; i++)
                samples[out++] = rawBits == 0 ? 0 : tgflac_br_sbits(br, (int)rawBits);
        }
        else
        {
            for (i = 0; i < count; i++)
                samples[out++] = tgflac_rice_signed(br, (int)parameter);
        }
        if (br->failed)
            return 0;
    }
    return out == blockSize;
}

static int tgflac_decode_subframe(TGFLACBitReader *br, int32_t *samples, uint32_t blockSize, int bps)
{
    uint32_t zero = tgflac_br_bits(br, 1);
    uint32_t type = tgflac_br_bits(br, 6);
    uint32_t wastedFlag = tgflac_br_bits(br, 1);
    int wasted = 0;
    uint32_t i;
    if (zero != 0)
        return 0;
    if (wastedFlag)
    {
        wasted = tgflac_br_unary(br) + 1;
        bps -= wasted;
    }
    if (bps <= 0 || bps > 32)
        return 0;

    if (type == 0)
    {
        int32_t value = tgflac_br_sbits(br, bps);
        for (i = 0; i < blockSize; i++)
            samples[i] = value;
    }
    else if (type == 1)
    {
        for (i = 0; i < blockSize; i++)
            samples[i] = tgflac_br_sbits(br, bps);
    }
    else if (type >= 8 && type <= 12)
    {
        int order = (int)type - 8;
        for (i = 0; i < (uint32_t)order; i++)
            samples[i] = tgflac_br_sbits(br, bps);
        if (!tgflac_decode_residual(br, samples, blockSize, order))
            return 0;
        for (i = (uint32_t)order; i < blockSize; i++)
        {
            int64_t prediction = 0;
            switch (order)
            {
                case 0: prediction = 0; break;
                case 1: prediction = samples[i - 1]; break;
                case 2: prediction = 2LL * samples[i - 1] - samples[i - 2]; break;
                case 3: prediction = 3LL * samples[i - 1] - 3LL * samples[i - 2] + samples[i - 3]; break;
                case 4: prediction = 4LL * samples[i - 1] - 6LL * samples[i - 2] + 4LL * samples[i - 3] - samples[i - 4]; break;
            }
            samples[i] = (int32_t)(prediction + samples[i]);
        }
    }
    else if (type >= 32)
    {
        int order = (int)(type & 31) + 1;
        uint32_t precision;
        int shift;
        int32_t coeffs[32];
        int j;
        if (order > 32 || (uint32_t)order > blockSize)
            return 0;
        for (i = 0; i < (uint32_t)order; i++)
            samples[i] = tgflac_br_sbits(br, bps);
        precision = tgflac_br_bits(br, 4);
        if (precision == 15)
            return 0;
        precision += 1;
        shift = tgflac_br_sbits(br, 5);
        for (j = 0; j < order; j++)
            coeffs[j] = tgflac_br_sbits(br, (int)precision);
        if (!tgflac_decode_residual(br, samples, blockSize, order))
            return 0;
        for (i = (uint32_t)order; i < blockSize; i++)
        {
            int64_t sum = 0;
            int64_t prediction;
            for (j = 0; j < order; j++)
                sum += (int64_t)coeffs[j] * samples[i - (uint32_t)j - 1];
            prediction = shift >= 0 ? (sum >> shift) : (sum << (-shift));
            samples[i] = (int32_t)(prediction + samples[i]);
        }
    }
    else
    {
        return 0;
    }

    if (wasted > 0)
    {
        for (i = 0; i < blockSize; i++)
            samples[i] <<= wasted;
    }
    return !br->failed;
}

static int tgflac_frame_block_size(TGFLACBitReader *br, uint32_t code)
{
    if (code == 0)
        return 0;
    if (code == 1)
        return 192;
    if (code >= 2 && code <= 5)
        return 576 << (code - 2);
    if (code == 6)
        return (int)tgflac_br_bits(br, 8) + 1;
    if (code == 7)
        return (int)tgflac_br_bits(br, 16) + 1;
    return 256 << (code - 8);
}

static void tgflac_consume_sample_rate_extra(TGFLACBitReader *br, uint32_t code)
{
    if (code == 12)
        (void)tgflac_br_bits(br, 8);
    else if (code == 13 || code == 14)
        (void)tgflac_br_bits(br, 16);
}

static int tgflac_decode_frame(TGFLACDecoder *d)
{
    TGFLACBitReader br;
    uint32_t sync;
    uint32_t reserved;
    uint32_t blockCode;
    uint32_t sampleRateCode;
    uint32_t channelAssignment;
    uint32_t sampleSizeCode;
    uint32_t blockSize;
    uint32_t channels;
    uint32_t channel;
    int bps;
    long frameStart = ftell(d->file);
    d->needMoreData = 0;

    tgflac_br_init(&br, d->file);
    sync = tgflac_br_bits(&br, 14);
    reserved = tgflac_br_bits(&br, 1);
    (void)tgflac_br_bits(&br, 1);
    blockCode = tgflac_br_bits(&br, 4);
    sampleRateCode = tgflac_br_bits(&br, 4);
    channelAssignment = tgflac_br_bits(&br, 4);
    sampleSizeCode = tgflac_br_bits(&br, 3);
    if (br.failed)
    {
        clearerr(d->file);
        fseek(d->file, frameStart, SEEK_SET);
        d->needMoreData = 1;
        return 0;
    }
    if (sync != 0x3FFE || reserved != 0 || tgflac_br_bits(&br, 1) != 0 || sampleRateCode == 15 || sampleSizeCode == 3 || sampleSizeCode == 7)
        return 0;

    (void)tgflac_read_utf8_uint(&br);
    blockSize = (uint32_t)tgflac_frame_block_size(&br, blockCode);
    tgflac_consume_sample_rate_extra(&br, sampleRateCode);
    (void)tgflac_br_bits(&br, 8);
    if (br.failed)
    {
        clearerr(d->file);
        fseek(d->file, frameStart, SEEK_SET);
        d->needMoreData = 1;
        return 0;
    }
    if (blockSize == 0 || blockSize > d->maxBlockSize)
        return 0;

    if (sampleSizeCode == 0)
        bps = (int)d->bitsPerSample;
    else if (sampleSizeCode == 1)
        bps = 8;
    else if (sampleSizeCode == 2)
        bps = 12;
    else if (sampleSizeCode == 4)
        bps = 16;
    else if (sampleSizeCode == 5)
        bps = 20;
    else
        bps = 24;

    channels = channelAssignment <= 7 ? channelAssignment + 1 : 2;
    if (channels != d->channels || channels > 8)
        return 0;

    for (channel = 0; channel < channels; channel++)
    {
        int channelBps = bps;
        if ((channelAssignment == 8 && channel == 1) ||
            (channelAssignment == 9 && channel == 0) ||
            (channelAssignment == 10 && channel == 1))
            channelBps++;
        if (!tgflac_decode_subframe(&br, d->samples[channel], blockSize, channelBps))
        {
            if (br.failed)
            {
                clearerr(d->file);
                fseek(d->file, frameStart, SEEK_SET);
                d->needMoreData = 1;
            }
            return 0;
        }
    }

    if (channelAssignment == 8)
    {
        uint32_t i;
        for (i = 0; i < blockSize; i++)
            d->samples[1][i] = d->samples[0][i] - d->samples[1][i];
    }
    else if (channelAssignment == 9)
    {
        uint32_t i;
        for (i = 0; i < blockSize; i++)
            d->samples[0][i] = d->samples[0][i] + d->samples[1][i];
    }
    else if (channelAssignment == 10)
    {
        uint32_t i;
        for (i = 0; i < blockSize; i++)
        {
            int64_t mid = d->samples[0][i];
            int64_t side = d->samples[1][i];
            mid = (mid << 1) | (side & 1);
            d->samples[0][i] = (int32_t)((mid + side) >> 1);
            d->samples[1][i] = (int32_t)((mid - side) >> 1);
        }
    }

    tgflac_br_align(&br);
    (void)tgflac_br_bits(&br, 16);
    if (br.failed)
    {
        clearerr(d->file);
        fseek(d->file, frameStart, SEEK_SET);
        d->needMoreData = 1;
        return 0;
    }

    d->needMoreData = 0;
    d->frameBlockSize = blockSize;
    d->frameReadOffset = 0;
    return 1;
}

static int16_t tgflac_to_s16(int32_t value, uint32_t bps)
{
    int64_t v = value;
    if (bps > 16)
        v >>= (bps - 16);
    else if (bps < 16)
        v <<= (16 - bps);
    if (v > 32767)
        v = 32767;
    if (v < -32768)
        v = -32768;
    return (int16_t)v;
}

static TGFLACDecoder *tgflac_open_file(FILE *file)
{
    TGFLACDecoder *d;
    uint8_t magic[4];
    int last = 0;
    uint32_t maxBlock = 0;
    if (file == NULL)
        return NULL;
    d = (TGFLACDecoder *)calloc(1, sizeof(TGFLACDecoder));
    if (d == NULL)
    {
        fclose(file);
        return NULL;
    }
    d->file = file;
    if (fread(magic, 1, 4, d->file) != 4 || memcmp(magic, "fLaC", 4) != 0)
        goto fail;

    while (!last)
    {
        uint8_t header[4];
        uint32_t type;
        uint32_t length;
        if (fread(header, 1, 4, d->file) != 4)
            goto fail;
        last = (header[0] & 0x80) != 0;
        type = header[0] & 0x7F;
        length = tgflac_be24(header + 1);
        if (type == 0)
        {
            uint8_t info[34];
            uint64_t packed;
            if (length != 34 || fread(info, 1, 34, d->file) != 34)
                goto fail;
            d->minBlockSize = tgflac_be16(info);
            maxBlock = tgflac_be16(info + 2);
            packed = tgflac_be64(info + 10);
            d->sampleRate = (uint32_t)((packed >> 44) & 0xFFFFF);
            d->channels = (uint32_t)(((packed >> 41) & 7) + 1);
            d->bitsPerSample = (uint32_t)(((packed >> 36) & 31) + 1);
            d->totalFrames = packed & UINT64_C(0xFFFFFFFFF);
        }
        else if (type == 3 && d->seekPoints == NULL && length >= 18)
        {
            uint32_t count = length / 18;
            uint32_t i;
            d->seekPoints = (TGFLACSeekPoint *)calloc(count, sizeof(TGFLACSeekPoint));
            if (d->seekPoints == NULL)
                goto fail;
            for (i = 0; i < count; i++)
            {
                uint8_t entry[18];
                uint64_t sample;
                if (fread(entry, 1, 18, d->file) != 18)
                    goto fail;
                sample = tgflac_be64(entry);
                if (sample == UINT64_MAX)
                    continue;
                d->seekPoints[d->seekPointCount].sample = sample;
                d->seekPoints[d->seekPointCount].offset = tgflac_be64(entry + 8);
                d->seekPointCount++;
            }
            if (fseek(d->file, (long)(length - count * 18), SEEK_CUR) != 0)
                goto fail;
        }
        else
        {
            if (fseek(d->file, (long)length, SEEK_CUR) != 0)
                goto fail;
        }
    }
    d->dataOffset = ftell(d->file);
    if (fseek(d->file, 0, SEEK_END) == 0)
        d->fileSize = ftell(d->file);
    if (d->fileSize <= d->dataOffset)
        d->fileSize = 0;
    if (fseek(d->file, d->dataOffset, SEEK_SET) != 0)
        goto fail;
    d->maxBlockSize = maxBlock != 0 ? maxBlock : 65535;
    if (d->sampleRate == 0 || d->channels == 0 || d->channels > 8 || d->bitsPerSample == 0 || d->bitsPerSample > 32)
        goto fail;
    d->sampleStorage = (int32_t *)calloc((size_t)d->maxBlockSize * d->channels, sizeof(int32_t));
    if (d->sampleStorage == NULL)
        goto fail;
    {
        uint32_t c;
        for (c = 0; c < d->channels; c++)
            d->samples[c] = d->sampleStorage + (size_t)c * d->maxBlockSize;
    }
    return d;

fail:
    if (d->file != NULL)
        fclose(d->file);
    free(d->seekPoints);
    free(d->sampleStorage);
    free(d);
    return NULL;
}

static TGFLACDecoder *tgflac_open(const char *path)
{
    if (path == NULL)
        return NULL;
    return tgflac_open_file(fopen(path, "rb"));
}

static void tgflac_close(TGFLACDecoder *d)
{
    if (d == NULL)
        return;
    if (d->file != NULL)
        fclose(d->file);
    free(d->seekPoints);
    free(d->sampleStorage);
    free(d);
}

static uint32_t tgflac_output_channels(TGFLACDecoder *d)
{
    if (d == NULL)
        return 0;
    return d->channels == 1 ? 1 : 2;
}

static uint64_t tgflac_read_s16(TGFLACDecoder *d, uint64_t requestedFrames, int16_t *output)
{
    uint64_t written = 0;
    uint32_t outputChannels;
    if (d == NULL || output == NULL || requestedFrames == 0 || d->failed)
        return 0;
    outputChannels = tgflac_output_channels(d);
    while (written < requestedFrames && (!d->totalFrames || d->decodedFramePosition < d->totalFrames))
    {
        uint32_t available;
        uint32_t take;
        uint32_t i;
        if (d->frameReadOffset >= d->frameBlockSize)
        {
            if (!tgflac_decode_frame(d))
                break;
        }
        available = d->frameBlockSize - d->frameReadOffset;
        take = (uint32_t)((requestedFrames - written) < available ? (requestedFrames - written) : available);
        for (i = 0; i < take; i++)
        {
            uint32_t sourceIndex = d->frameReadOffset + i;
            output[(written + i) * outputChannels] = tgflac_to_s16(d->samples[0][sourceIndex], d->bitsPerSample);
            if (outputChannels == 2)
                output[(written + i) * 2 + 1] = tgflac_to_s16(d->samples[1][sourceIndex], d->bitsPerSample);
        }
        d->frameReadOffset += take;
        d->decodedFramePosition += take;
        written += take;
    }
    return written;
}

static uint8_t tgflac_crc8(const uint8_t *p, size_t length)
{
    uint8_t crc = 0;
    size_t i;
    for (i = 0; i < length; i++)
    {
        int bit;
        crc ^= p[i];
        for (bit = 0; bit < 8; bit++)
            crc = (uint8_t)((crc & 0x80) ? ((crc << 1) ^ 0x07) : (crc << 1));
    }
    return crc;
}

static int tgflac_parse_frame_header(const TGFLACDecoder *d, const uint8_t *p, size_t available, uint64_t *sample)
{
    static const uint32_t rates[12] = { 0, 88200, 176400, 192000, 8000, 16000, 22050, 24000, 32000, 44100, 48000, 96000 };
    static const uint32_t sizes[8] = { 0, 8, 12, 0, 16, 20, 24, 0 };
    uint32_t blockCode;
    uint32_t rateCode;
    uint32_t channelCode;
    uint32_t sizeCode;
    uint8_t lead;
    int extra;
    int i;
    uint64_t value;
    size_t n = 4;
    if (available < 5)
        return -1;
    if (p[0] != 0xFF || (p[1] & 0xFE) != 0xF8)
        return 0;
    blockCode = p[2] >> 4;
    rateCode = p[2] & 15;
    channelCode = p[3] >> 4;
    sizeCode = (p[3] >> 1) & 7;
    if (blockCode == 0 || rateCode == 15 || channelCode > 10 || sizeCode == 3 || sizeCode == 7 || (p[3] & 1) != 0)
        return 0;
    if ((channelCode <= 7 ? channelCode + 1 : 2) != d->channels)
        return 0;
    if (rateCode >= 1 && rateCode <= 11 && rates[rateCode] != d->sampleRate)
        return 0;
    if (sizeCode != 0 && sizes[sizeCode] != d->bitsPerSample)
        return 0;
    lead = p[n++];
    if ((lead & 0x80) == 0) { extra = 0; value = lead; }
    else if ((lead & 0xE0) == 0xC0) { extra = 1; value = lead & 0x1F; }
    else if ((lead & 0xF0) == 0xE0) { extra = 2; value = lead & 0x0F; }
    else if ((lead & 0xF8) == 0xF0) { extra = 3; value = lead & 0x07; }
    else if ((lead & 0xFC) == 0xF8) { extra = 4; value = lead & 0x03; }
    else if ((lead & 0xFE) == 0xFC) { extra = 5; value = lead & 0x01; }
    else if (lead == 0xFE) { extra = 6; value = 0; }
    else return 0;
    if (available < n + (size_t)extra)
        return -1;
    for (i = 0; i < extra; i++)
    {
        uint8_t c = p[n++];
        if ((c & 0xC0) != 0x80)
            return 0;
        value = (value << 6) | (c & 0x3F);
    }
    n += blockCode == 6 ? 1 : (blockCode == 7 ? 2 : 0);
    n += rateCode == 12 ? 1 : ((rateCode == 13 || rateCode == 14) ? 2 : 0);
    if (available < n + 1)
        return -1;
    if (tgflac_crc8(p, n) != p[n])
        return 0;
    if ((p[1] & 1) == 0)
        value *= d->minBlockSize != 0 ? d->minBlockSize : d->maxBlockSize;
    if (d->totalFrames != 0 && value >= d->totalFrames)
        return 0;
    *sample = value;
    return (int)(n + 1);
}

static void tgflac_reset_position(TGFLACDecoder *d, uint64_t sample)
{
    d->decodedFramePosition = sample;
    d->frameBlockSize = 0;
    d->frameReadOffset = 0;
    d->failed = 0;
    d->needMoreData = 0;
}

static int tgflac_find_frame(TGFLACDecoder *d, long start, long end, long *frameOffset, uint64_t *frameSample)
{
    uint8_t buffer[8192];
    size_t filled = 0;
    long base = start;
    if (fseek(d->file, start, SEEK_SET) != 0)
        return -1;
    while (base < end)
    {
        size_t received = fread(buffer + filled, 1, sizeof(buffer) - filled, d->file);
        size_t i;
        int exhausted = received == 0;
        if (exhausted && ferror(d->file))
        {
            clearerr(d->file);
            return -1;
        }
        filled += received;
        for (i = 0; i + 1 < filled && base + (long)i < end; i++)
        {
            uint64_t sample = 0;
            int length;
            if (buffer[i] != 0xFF)
                continue;
            length = tgflac_parse_frame_header(d, buffer + i, filled - i, &sample);
            if (length < 0 && !exhausted)
                break;
            if (length <= 0)
                continue;
            if (fseek(d->file, base + (long)i, SEEK_SET) != 0)
                return -1;
            if (tgflac_decode_frame(d))
            {
                *frameOffset = base + (long)i;
                *frameSample = sample;
                return 1;
            }
            if (d->needMoreData)
                return -1;
            if (fseek(d->file, base + (long)filled, SEEK_SET) != 0)
                return -1;
        }
        if (exhausted)
            return 0;
        memmove(buffer, buffer + i, filled - i);
        base += (long)i;
        filled -= i;
    }
    return 0;
}

static int tgflac_seek(TGFLACDecoder *d, uint64_t targetFrame)
{
    int16_t *scratch;
    uint32_t outputChannels;
    const uint32_t chunk = 4096;
    long low;
    long high;
    uint64_t lowSample = 0;
    uint64_t highSample;
    uint64_t window;
    uint32_t i;
    int attempt;
    if (d == NULL)
        return 0;
    if (targetFrame > d->totalFrames && d->totalFrames != 0)
        targetFrame = d->totalFrames;
    low = d->dataOffset;
    high = d->fileSize;
    highSample = d->totalFrames;
    for (i = 0; i < d->seekPointCount; i++)
    {
        const TGFLACSeekPoint *point = &d->seekPoints[i];
        long offset = d->dataOffset + (long)point->offset;
        if (point->sample <= targetFrame && point->sample >= lowSample && (high == 0 || offset < high))
        {
            low = offset;
            lowSample = point->sample;
        }
        else if (point->sample > targetFrame && point->sample < highSample && offset > low)
        {
            high = offset;
            highSample = point->sample;
        }
    }
    window = (uint64_t)d->sampleRate * 2;
    for (attempt = 0; attempt < 16 && high > low && highSample > lowSample && targetFrame - lowSample > window; attempt++)
    {
        uint64_t aim = targetFrame - window / 2;
        long probe = low + (long)((double)(high - low) * (double)(aim - lowSample) / (double)(highSample - lowSample));
        long offset = 0;
        uint64_t sample = 0;
        int found;
        if (probe <= low)
            probe = low + 1;
        found = tgflac_find_frame(d, probe, high, &offset, &sample);
        if (found < 0)
        {
            if (fseek(d->file, low, SEEK_SET) == 0)
                tgflac_reset_position(d, lowSample);
            return 0;
        }
        if (found == 0)
        {
            high = probe;
            continue;
        }
        if (sample > targetFrame)
        {
            high = offset;
            highSample = sample;
        }
        else if (offset > low)
        {
            low = offset;
            lowSample = sample;
        }
        else
        {
            break;
        }
    }
    if (fseek(d->file, low, SEEK_SET) != 0)
        return 0;
    tgflac_reset_position(d, lowSample);
    if (targetFrame == lowSample)
        return 1;
    outputChannels = tgflac_output_channels(d);
    scratch = (int16_t *)malloc(sizeof(int16_t) * chunk * outputChannels);
    if (scratch == NULL)
        return 0;
    while (d->decodedFramePosition < targetFrame)
    {
        uint64_t remaining = targetFrame - d->decodedFramePosition;
        uint64_t request = remaining < chunk ? remaining : chunk;
        uint64_t got = tgflac_read_s16(d, request, scratch);
        if (got == 0)
            break;
    }
    free(scratch);
    return d->decodedFramePosition >= targetFrame;
}

static int tgflac_is_file(const char *path)
{
    FILE *f;
    uint8_t magic[4];
    int result = 0;
    if (path == NULL)
        return 0;
    f = fopen(path, "rb");
    if (f == NULL)
        return 0;
    if (fread(magic, 1, 4, f) == 4 && memcmp(magic, "fLaC", 4) == 0)
        result = 1;
    fclose(f);
    return result;
}

#endif
