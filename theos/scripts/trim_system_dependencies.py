import argparse
import json
import os
from pathlib import Path
import re

SEPARATOR = re.compile(rb'(?<!\\) +')


def trim(contents, prefixes):
    lines = contents.split(b'\n')
    result = []
    index = 0
    while index < len(lines):
        group = [lines[index]]
        while group[-1].endswith(b'\\') and index + 1 < len(lines):
            index += 1
            group.append(lines[index])
        index += 1
        if len(group) == 1:
            line = group[0]
            if line.endswith(b':') and line.startswith(prefixes) and b' ' not in line:
                if index < len(lines) and not lines[index]:
                    index += 1
                continue
            result.append(line)
            continue
        kept = [group[0][:-1].rstrip(b' ')]
        for line in group[1:]:
            body = line[:-1] if line.endswith(b'\\') else line
            names = body.strip(b' ')
            if b' ' not in names:
                if names and not names.startswith(prefixes):
                    kept.append(body.rstrip(b' '))
                continue
            indentation = body[:len(body) - len(body.lstrip(b' '))]
            tokens = [token for token in SEPARATOR.split(names) if token and not token.startswith(prefixes)]
            if tokens:
                kept.append(indentation + b' '.join(tokens))
        result.extend(line + b' \\' for line in kept[:-1])
        result.append(kept[-1])
    return b'\n'.join(result)


def repair(sdk, objects):
    if not objects.is_dir():
        return
    prefixes = tuple({os.fsencode(os.path.join(path, '')) for path in (os.path.abspath(sdk), os.path.realpath(sdk))})
    stamp = objects / 'system-dependency-state.json'
    try:
        saved = json.loads(stamp.read_text())
    except (OSError, ValueError):
        saved = {}
    current = {}
    for path in objects.rglob('*.Td'):
        key = str(path.relative_to(objects))
        def identity():
            stat = path.stat()
            return [stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns]
        record = identity()
        if saved.get(key) != record:
            contents = path.read_bytes()
            trimmed = trim(contents, prefixes)
            if trimmed != contents:
                temporary = path.with_name(path.name + '.tmp')
                temporary.write_bytes(trimmed)
                temporary.replace(path)
                record = identity()
        current[key] = record
    if current != saved:
        temporary = stamp.with_suffix('.tmp')
        temporary.write_text(json.dumps(current, sort_keys=True) + '\n')
        temporary.replace(stamp)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--objects', required=True, type=Path)
    args = parser.parse_args()
    repair(args.sdk, args.objects)
