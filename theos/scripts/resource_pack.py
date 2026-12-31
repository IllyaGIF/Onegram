import shutil
import struct
import zlib

PACK_NAME = 'Resources.ogpack'
PACKED_DIRECTORIES = ('AppIcons', 'ClassicIOS6', 'Flags', 'LegacyComponentsResources.bundle', 'ios6style')

def pack_resources(app):
    files = sorted((str(path.relative_to(app)).encode('utf-8'), path.read_bytes())
                   for name in PACKED_DIRECTORIES for path in (app / name).rglob('*') if path.is_file())
    if not files:
        raise ValueError('No small resources to pack')
    names = b''.join(name for name, _ in files)
    offset = 12 + 16 * len(files)
    name_offset, data_offset = offset, offset + len(names)
    index = bytearray()
    for name, data in files:
        index += struct.pack('<IIII', name_offset, len(name), data_offset, len(data))
        name_offset += len(name)
        data_offset += len(data)
    content = bytes(index) + names + b''.join(data for _, data in files)
    (app / PACK_NAME).write_bytes(b'OGRP' + struct.pack('<II', len(files), zlib.crc32(content)) + content)
    for name in PACKED_DIRECTORIES:
        shutil.rmtree(app / name)
