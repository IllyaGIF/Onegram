import hashlib
from dataclasses import dataclass

from .bencode import BencodeError, decode
from .naming import DISC_FOLDER

MAXIMUM_INFO_LENGTH = 8 * 1024 * 1024
MAXIMUM_FILES = 4096
MAXIMUM_NAME_LENGTH = 1024
MAXIMUM_PIECE_LENGTH = 16 * 1024 * 1024
AUDIO_FORMATS = {
    "mp3": "MP3", "m4a": "AAC", "aac": "AAC", "flac": "FLAC", "wav": "WAV",
    "aif": "AIFF", "aiff": "AIFF", "caf": "CAF", "opus": "Opus",
}
IMAGE_EXTENSIONS = ("jpg", "jpeg", "png")
COVER_NAMES = ("cover", "folder", "front", "obl", "album")
MINIMUM_COVER_LENGTH = 8 * 1024
MAXIMUM_COVER_LENGTH = 4 * 1024 * 1024


class TorrentError(ValueError):
    pass


@dataclass(frozen=True)
class TorrentFile:
    index: int
    path: tuple
    offset: int
    length: int

    @property
    def name(self):
        return self.path[-1]

    @property
    def extension(self):
        stem, dot, extension = self.name.rpartition(".")
        return extension.lower() if dot and stem else ""

    @property
    def title(self):
        stem, dot, extension = self.name.rpartition(".")
        return stem if dot and stem else self.name


@dataclass(frozen=True)
class TorrentInfo:
    info_hash: bytes
    name: str
    piece_length: int
    pieces: bytes
    files: tuple

    @property
    def audio(self):
        return tuple(file for file in self.files if file.length and file.extension in AUDIO_FORMATS)

    @property
    def formats(self):
        return " / ".join(sorted({AUDIO_FORMATS[file.extension] for file in self.audio}))

    def _images(self):
        return (file for file in self.files
                if file.extension in IMAGE_EXTENSIONS and MINIMUM_COVER_LENGTH <= file.length <= MAXIMUM_COVER_LENGTH)

    @staticmethod
    def _named_cover(file):
        lowered = file.name.lower()
        return any(name in lowered for name in COVER_NAMES)

    def cover(self):
        best = None
        for file in self._images():
            rank = (self._named_cover(file), -len(file.path), -abs(file.length - 300 * 1024))
            if best is None or rank > best[0]:
                best = (rank, file)
        return best[1] if best else None

    def folder_cover(self, track):
        folder = track.path[:-1]
        folders = (folder, folder[:-1]) if folder and DISC_FOLDER.match(folder[-1]) else (folder,)
        best = None
        for file in self._images():
            if file.path[:-1] not in folders:
                continue
            rank = (file.path[:-1] == folder, self._named_cover(file), -abs(file.length - 300 * 1024))
            if best is None or rank > best[0]:
                best = (rank, file)
        return best[1] if best else None

    def piece_range(self, file):
        first = file.offset // self.piece_length
        last = (file.offset + file.length - 1) // self.piece_length
        return first, last

    def piece_size(self, index):
        total = sum(file.length for file in self.files)
        return min(self.piece_length, total - index * self.piece_length)

    def piece_digest(self, index):
        return self.pieces[index * 20:index * 20 + 20]


def _text(value):
    if not isinstance(value, bytes) or not value or len(value) > MAXIMUM_NAME_LENGTH or b"\0" in value:
        raise TorrentError("invalid name")
    try:
        return value.decode("utf-8")
    except UnicodeDecodeError:
        return value.decode("cp1251")


def _preferred(entry, key):
    value = entry.get(key + b".utf-8")
    return value if value is not None else entry.get(key)


def parse_info(data, expected_hash=None):
    if len(data) > MAXIMUM_INFO_LENGTH:
        raise TorrentError("info dictionary is too large")
    info_hash = hashlib.sha1(data).digest()
    if expected_hash is not None and info_hash != expected_hash:
        raise TorrentError("info hash mismatch")
    try:
        info = decode(data)
    except BencodeError as error:
        raise TorrentError(str(error))
    if not isinstance(info, dict):
        raise TorrentError("info is not a dictionary")
    piece_length = info.get(b"piece length")
    pieces = info.get(b"pieces")
    if not isinstance(piece_length, int) or not 0 < piece_length <= MAXIMUM_PIECE_LENGTH or not isinstance(pieces, bytes) or len(pieces) % 20:
        raise TorrentError("invalid pieces")
    name = _text(_preferred(info, b"name"))
    entries = info.get(b"files")
    if entries is not None and b"length" in info:
        raise TorrentError("ambiguous layout")
    if entries is None:
        entries = [{b"length": info.get(b"length"), b"path": [_preferred(info, b"name")]}]
        single = True
    else:
        single = False
    if not isinstance(entries, list) or not entries or len(entries) > MAXIMUM_FILES:
        raise TorrentError("invalid file list")
    files = []
    offset = 0
    for index, entry in enumerate(entries):
        if not isinstance(entry, dict):
            raise TorrentError("invalid file entry")
        length = entry.get(b"length")
        path = entry.get(b"path") if single else _preferred(entry, b"path")
        if not isinstance(length, int) or length < 0 or not isinstance(path, list) or not path:
            raise TorrentError("invalid file entry")
        files.append(TorrentFile(index, tuple(_text(part) for part in path), offset, length))
        offset += length
    if offset <= 0 or (offset - 1) // piece_length + 1 != len(pieces) // 20:
        raise TorrentError("piece count does not match length")
    return TorrentInfo(info_hash, name, piece_length, pieces, tuple(files))
