import argparse
import os
from pathlib import Path
import struct
import subprocess

COMPILER_FOLDERS = ('/objects/src/compiler/', '/objects/src/maglev/')
MAGIC = 0xfeedface
SYMBOL_TABLE = 2
EXTERNAL = 0x01
TYPE = 0x0e
HIDDEN = 0x10
DEBUGGING = 0xe0
MARK = b'_mh'
CXX_NAMESPACE = b'St3__1'


def symbols(path):
    data = path.read_bytes()
    magic, _, _, _, commands = struct.unpack_from('<5I', data)
    if magic != MAGIC:
        raise SystemExit(str(path) + ' is not a 32-bit Mach-O object')
    offset = 28
    for _ in range(commands):
        command, size = struct.unpack_from('<2I', data, offset)
        if command == SYMBOL_TABLE:
            return data, offset, struct.unpack_from('<4I', data, offset + 8)
        offset += size
    raise SystemExit(str(path) + ' has no symbol table')


def names(path):
    data, _, (table, count, strings, _) = symbols(path)
    defined, needed = set(), set()
    for index in range(count):
        position, kind = struct.unpack_from('<IB', data, table + index * 12)
        if kind & DEBUGGING or not kind & EXTERNAL:
            continue
        start = strings + position
        (defined if kind & TYPE else needed).add(data[start:data.index(b'\0', start)])
    return defined, needed


def reveal(path, shown):
    data, _, (table, count, strings, _) = symbols(path)
    output = bytearray(data)
    for index in range(count):
        entry = table + index * 12
        position, kind = struct.unpack_from('<IB', data, entry)
        start = strings + position
        if not kind & DEBUGGING and kind & HIDDEN and data[start:data.index(b'\0', start)] in shown:
            output[entry + 4] = kind & ~HIDDEN
    path.write_bytes(output)


def rename(path, shared):
    data, command, (table, count, strings, size) = symbols(path)
    if strings + size < len(data):
        raise SystemExit(str(path) + ' has data after its symbol names')
    output = bytearray(data)
    added = {}
    for index in range(count):
        entry = table + index * 12
        position, kind = struct.unpack_from('<IB', data, entry)
        if kind & DEBUGGING or not kind & EXTERNAL:
            continue
        start = strings + position
        name = data[start:data.index(b'\0', start)]
        if name not in shared:
            continue
        if name not in added:
            added[name] = len(output) - strings
            output += MARK + name + b'\0'
        struct.pack_into('<I', output, entry, added[name])
        if kind & TYPE:
            output[entry + 4] = kind | HIDDEN
    output += bytes(-len(output) % 4)
    struct.pack_into('<I', output, command + 20, len(output) - strings)
    path.write_bytes(output)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--linker', required=True)
    parser.add_argument('--libtool', required=True)
    parser.add_argument('--sdk', required=True)
    parser.add_argument('--engine', required=True, type=Path)
    parser.add_argument('--v8', required=True, type=Path)
    parser.add_argument('--exports', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    work = args.output.parent
    listed = args.v8.read_text().split()
    objects = [name for name in listed if name.endswith('.o')]
    libraries = [name for name in listed if name.endswith('.a')]
    groups = {
        'compiler': [name for name in objects if any(folder in name for folder in COMPILER_FOLDERS)],
        'runtime': [name for name in objects if not any(folder in name for folder in COMPILER_FOLDERS)],
    }

    def join(inputs, output, *options):
        subprocess.run([args.linker, '-r', '-arch', 'armv7', '-syslibroot', args.sdk] + inputs + list(options) + ['-o', str(output)], check=True)

    engine = work / 'engine_code.o'
    join(['-filelist', str(args.engine)], engine, '-exported_symbols_list', str(args.exports))
    engine_needs = names(engine)[1]
    joined = {}
    for name, members in groups.items():
        listing = work / ('v8_' + name + '.list')
        listing.write_text('\n'.join(members) + '\n')
        joined[name] = work / ('v8_' + name + '_joined.o')
    join(['-filelist', str(work / 'v8_compiler.list')], joined['compiler'], '-keep_private_externs')
    outside = engine_needs | names(joined['compiler'])[1]
    wanted = [part for name in sorted(outside) if CXX_NAMESPACE in name for part in ('-u', name.decode())]
    join(['-filelist', str(work / 'v8_runtime.list')] + libraries, joined['runtime'], '-keep_private_externs', *wanted)

    found = {name: names(path) for name, path in joined.items()}
    parts = [engine]
    shared = set()
    for name, other in (('compiler', 'runtime'), ('runtime', 'compiler')):
        exported = found[name][0] & (engine_needs | found[other][1])
        shared |= exported
        listing = work / ('v8_' + name + '.exports')
        listing.write_bytes(b'\n'.join(sorted(exported)) + b'\n')
        part = work / ('v8_' + name + '.o')
        reveal(joined[name], exported)
        join([str(joined[name])], part, '-exported_symbols_list', str(listing))
        joined[name].unlink()
        parts.append(part)
    for part in parts:
        rename(part, shared)
    if args.output.exists():
        os.unlink(args.output)
    subprocess.run([args.libtool, '-static', '-o', str(args.output)] + [str(part) for part in parts], check=True)


if __name__ == '__main__':
    main()
