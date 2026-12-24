#!/usr/bin/env python3
import argparse
import io
import multiprocessing
import os
import plistlib
import re
import struct
import sys
import zlib

import imagequant
import zopfli.zlib
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import generate_emoji_pack_index_table


def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)


def encode(indices, palette, width, height):
    colors = [tuple(palette[index * 4:index * 4 + 4]) for index in range(len(palette) // 4)]
    order = sorted(set(indices), key=lambda index: (colors[index][3] == 255, colors[index][3], index))
    remap = {old: new for new, old in enumerate(order)}
    data = indices.translate(bytes(remap.get(index, 0) for index in range(256)))
    alphas = [colors[index][3] for index in order]
    while alphas and alphas[-1] == 255:
        alphas.pop()
    rows = b''.join(b'\0' + data[row * width:(row + 1) * width] for row in range(height))
    result = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 3, 0, 0, 0))
    result += chunk(b'PLTE', b''.join(bytes(colors[index][:3]) for index in order))
    if alphas:
        result += chunk(b'tRNS', bytes(alphas))
    return result + chunk(b'IDAT', zopfli.zlib.compress(rows, numiterations=15)) + chunk(b'IEND', b'')


def convert(job):
    blob, factor, colors = job
    image = Image.open(io.BytesIO(blob)).convert('RGBA')
    if factor < 1.0:
        size = (max(1, round(image.width * factor)), max(1, round(image.height * factor)))
        image = image.convert('RGBa').resize(size, Image.LANCZOS).convert('RGBA')
    indices, palette = imagequant.quantize_raw_rgba_bytes(image.tobytes(), image.width, image.height, dithering_level=0.0,
                                                          max_colors=colors, min_quality=0, max_quality=100)
    return encode(bytes(indices), list(palette), image.width, image.height)


def read_table(path):
    with open(path) as handle:
        text = handle.read()
    codepoints = [int(value, 16) for value in re.findall(r'0x([0-9a-f]+)', text[text.index('TGEmojiPackIndexTableCodepoints[]'):text.index('TGEmojiPackIndexTableEntries[]')])]
    rows = re.findall(r'\{(\d+), (\d+), (\d+), (\d+)\}', text[text.index('TGEmojiPackIndexTableEntries[]'):])
    return [(tuple(codepoints[int(start):int(start) + int(count)]), int(offset), int(length)) for start, count, offset, length in rows]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('table')
    parser.add_argument('pack')
    parser.add_argument('--index')
    parser.add_argument('--size', type=int, default=80)
    parser.add_argument('--colors', type=int, default=128)
    args = parser.parse_args()
    with open(args.pack, 'rb') as handle:
        pack = handle.read()
    entries = read_table(args.table)
    spans = sorted(set((offset, length) for _, offset, length in entries))
    extent = 0
    for offset, _ in spans:
        width, height = struct.unpack('>II', pack[offset + 16:offset + 24])
        extent = max(extent, width, height)
    factor = min(1.0, args.size / float(extent))
    with multiprocessing.Pool() as pool:
        images = pool.map(convert, [(pack[offset:offset + length], factor, args.colors) for offset, length in spans], chunksize=16)
    placed = {}
    output = bytearray()
    for span, image in zip(spans, images):
        placed[span] = (len(output), len(image))
        output += image
    relocated = [(codepoints,) + placed[(offset, length)] for codepoints, offset, length in entries]
    temporary = args.pack + '.tmp'
    with open(temporary, 'wb') as handle:
        handle.write(output)
    os.replace(temporary, args.pack)
    with open(args.table, 'w') as handle:
        handle.write(generate_emoji_pack_index_table.render(relocated, len(output), max(len(entry[0]) for entry in relocated)))
    if args.index:
        with open(args.index, 'rb') as handle:
            binary = handle.read(6) == b'bplist'
        index = {'-'.join('%x' % codepoint for codepoint in codepoints): struct.pack('>II', offset, length) for codepoints, offset, length in relocated}
        with open(args.index, 'wb') as handle:
            plistlib.dump(index, handle, fmt=plistlib.FMT_BINARY if binary else plistlib.FMT_XML, sort_keys=True)
    print('%d images, %d -> %d bytes' % (len(spans), len(pack), len(output)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
