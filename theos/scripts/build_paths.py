import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
PLACEHOLDER = b'/build'


def build_directories():
    home = Path.home()
    theos = Path(os.environ.get('THEOS', str(home / 'theos')))
    directories = {ROOT, theos, theos.resolve()}
    if len(home.parts) > 2:
        directories.add(home)
    return sorted((os.fsencode(directory) for directory in directories), key=len, reverse=True)


def remove_build_paths(binary):
    content = Path(binary).read_bytes()
    for directory in build_directories():
        replacement = PLACEHOLDER.ljust(len(directory), b'_')[:len(directory)]
        content = content.replace(directory + b'/', replacement + b'/')
    with open(binary, 'r+b') as output:
        output.write(content)


if __name__ == '__main__':
    for binary in sys.argv[1:]:
        remove_build_paths(binary)
