from concurrent.futures import ThreadPoolExecutor
import os
import shutil
import zipfile
import zlib

LEVEL = 9
BLOCK = 4 * 1024 * 1024
WINDOW = 32 * 1024


def deflate_block(data, dictionary, final):
    if dictionary:
        compressor = zlib.compressobj(LEVEL, zlib.DEFLATED, -15, zdict=dictionary)
    else:
        compressor = zlib.compressobj(LEVEL, zlib.DEFLATED, -15)
    return compressor.compress(data) + compressor.flush(zlib.Z_FINISH if final else zlib.Z_SYNC_FLUSH)


class ParallelDeflate:
    def __init__(self, executor, workers):
        self.executor = executor
        self.batch = workers * BLOCK
        self.pending = bytearray()
        self.dictionary = b''

    def deflate(self, data, final):
        blocks = [bytes(data[offset:offset + BLOCK]) for offset in range(0, len(data), BLOCK)] or [b'']
        dictionaries = [self.dictionary] + [block[-WINDOW:] for block in blocks[:-1]]
        finals = [False] * (len(blocks) - 1) + [final]
        self.dictionary = (self.dictionary + blocks[-1])[-WINDOW:]
        return b''.join(self.executor.map(deflate_block, blocks, dictionaries, finals))

    def compress(self, data):
        self.pending += data
        if len(self.pending) < self.batch:
            return b''
        size = len(self.pending) - len(self.pending) % BLOCK
        data = self.pending[:size]
        del self.pending[:size]
        return self.deflate(data, False)

    def flush(self):
        data = self.pending
        self.pending = bytearray()
        return self.deflate(data, True)


def write_ipa(ipa, app, root):
    workers = os.cpu_count() or 4
    with ThreadPoolExecutor(workers) as executor, zipfile.ZipFile(ipa, 'w', zipfile.ZIP_DEFLATED, compresslevel=LEVEL) as package:
        for path in sorted(app.rglob('*')):
            if not path.is_file():
                continue
            if path.stat().st_size < 2 * BLOCK:
                package.write(path, path.relative_to(root))
                continue
            entry = zipfile.ZipInfo.from_file(path, path.relative_to(root))
            entry.compress_type = zipfile.ZIP_DEFLATED
            with path.open('rb') as source, package.open(entry, 'w') as target:
                if getattr(target, '_compressor', None) is None:
                    raise RuntimeError('zipfile entry writer does not expose its compressor')
                target._compressor = ParallelDeflate(executor, workers)
                shutil.copyfileobj(source, target, BLOCK)
