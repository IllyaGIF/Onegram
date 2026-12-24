import hashlib
import ipaddress
import os
import socket
import struct
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait

from .bencode import BencodeError, decode, decode_prefix, encode
from .torrent import MAXIMUM_INFO_LENGTH

TRACKERS = (
    "http://bt.t-ru.org/ann?magnet",
    "http://bt2.t-ru.org/ann?magnet",
    "http://bt3.t-ru.org/ann?magnet",
    "http://bt4.t-ru.org/ann?magnet",
)
PROTOCOL = b"\x13BitTorrent protocol"
EXTENSION_BIT = 0x10
LOCAL_METADATA_ID = 1
METADATA_BLOCK = 16 * 1024
PIECE_BLOCK = 16 * 1024
MAXIMUM_MESSAGE = PIECE_BLOCK + 64 * 1024
CONNECT_TIMEOUT = 5
READ_TIMEOUT = 8
ANNOUNCE_TIMEOUT = 30
MAXIMUM_PEERS = 50
PARALLEL_PEERS = 4
PEER_BUDGET = 15
PROBE_TIMEOUT = 2.5


class PeerError(Exception):
    pass


class TrackerError(PeerError):
    pass


def peer_identifier():
    return b"-OM0100-" + os.urandom(12)


def _public(address):
    try:
        parsed = ipaddress.ip_address(address)
    except ValueError:
        return False
    return parsed.is_global and not parsed.is_multicast


def _compact_peers(data, size):
    peers = []
    for offset in range(0, len(data) - len(data) % (size + 2), size + 2):
        host = socket.inet_ntop(socket.AF_INET if size == 4 else socket.AF_INET6, data[offset:offset + size])
        port = struct.unpack(">H", data[offset + size:offset + size + 2])[0]
        if 1024 <= port and _public(host):
            peers.append((host, port))
    return peers


def announce(info_hash):
    deadline = time.monotonic() + ANNOUNCE_TIMEOUT
    query = urllib.parse.urlencode({
        "info_hash": info_hash, "peer_id": peer_identifier(), "port": 6881, "uploaded": 0,
        "downloaded": 0, "left": 1, "compact": 1, "numwant": MAXIMUM_PEERS, "event": "started",
    })
    first = info_hash[0] % len(TRACKERS)
    failure = None
    rejection = None
    for tracker in TRACKERS[first:] + TRACKERS[:first]:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        request = urllib.request.Request(tracker + "&" + query, headers={"User-Agent": "OnegramMusic/1"})
        try:
            with urllib.request.urlopen(request, timeout=remaining) as response:
                document = decode(response.read(256 * 1024))
        except (OSError, urllib.error.URLError, BencodeError) as error:
            failure = error
            continue
        if not isinstance(document, dict):
            failure = "tracker answered with a non-dictionary"
            continue
        if b"failure reason" in document:
            rejection = document[b"failure reason"].decode("utf-8", "replace")
            continue
        peers = []
        for key, size in ((b"peers", 4), (b"peers6", 16)):
            if isinstance(document.get(key), bytes):
                peers.extend(_compact_peers(document[key], size))
        return peers
    if rejection is not None:
        raise PeerError("tracker rejected the release: %s" % rejection)
    raise TrackerError("all trackers failed: %s" % failure)


class PeerConnection:
    def __init__(self, address, info_hash, identifier, deadline):
        self.info_hash = info_hash
        self.deadline = deadline
        self.choked = True
        self.bitfield = None
        self.metadata_id = None
        self.metadata_size = None
        try:
            self.socket = socket.create_connection(address, timeout=min(CONNECT_TIMEOUT, self._remaining()))
        except OSError as error:
            raise PeerError("connect: %s" % error)
        try:
            self._handshake(identifier)
        except BaseException:
            self.close()
            raise

    def close(self):
        try:
            self.socket.close()
        except OSError:
            pass

    def __enter__(self):
        return self

    def __exit__(self, *details):
        self.close()

    def _remaining(self):
        remaining = self.deadline - time.monotonic()
        if remaining <= 0:
            raise PeerError("deadline exceeded")
        return remaining

    def _receive(self, length):
        chunks = []
        while length:
            self.socket.settimeout(min(READ_TIMEOUT, self._remaining()))
            try:
                chunk = self.socket.recv(min(length, 65536))
            except OSError as error:
                raise PeerError("receive: %s" % error)
            if not chunk:
                raise PeerError("peer closed the connection")
            chunks.append(chunk)
            length -= len(chunk)
        return b"".join(chunks)

    def _send(self, data):
        self.socket.settimeout(min(READ_TIMEOUT, self._remaining()))
        try:
            self.socket.sendall(data)
        except OSError as error:
            raise PeerError("send: %s" % error)

    def _message(self, kind, payload=b""):
        self._send(struct.pack(">IB", len(payload) + 1, kind) + payload)

    def _extended(self, identifier, document, tail=b""):
        self._message(20, bytes([identifier]) + encode(document) + tail)

    def _handshake(self, identifier):
        reserved = bytearray(8)
        reserved[5] |= EXTENSION_BIT
        self._send(PROTOCOL + bytes(reserved) + self.info_hash + identifier)
        answer = self._receive(68)
        if answer[:20] != PROTOCOL or answer[28:48] != self.info_hash:
            raise PeerError("handshake mismatch")
        self.extensions = bool(answer[25] & EXTENSION_BIT)
        if self.extensions:
            self._extended(0, {"m": {"ut_metadata": LOCAL_METADATA_ID}, "v": "OnegramMusic"})

    def read(self):
        length = struct.unpack(">I", self._receive(4))[0]
        if length == 0:
            return None, b""
        if length > MAXIMUM_MESSAGE:
            raise PeerError("message too large")
        body = self._receive(length)
        kind, payload = body[0], body[1:]
        if kind == 0:
            self.choked = True
        elif kind == 1:
            self.choked = False
        elif kind == 4 and len(payload) == 4 and self.bitfield is not None:
            index = struct.unpack(">I", payload)[0]
            if index // 8 < len(self.bitfield):
                self.bitfield[index // 8] |= 0x80 >> (index % 8)
        elif kind == 5:
            self.bitfield = bytearray(payload)
        elif kind == 20 and payload[:1] == b"\0":
            self._peer_extensions(payload[1:])
        return kind, payload

    def _peer_extensions(self, payload):
        try:
            document = decode(payload)
        except BencodeError:
            raise PeerError("invalid extension handshake")
        extensions = document.get(b"m") if isinstance(document, dict) else None
        identifier = extensions.get(b"ut_metadata") if isinstance(extensions, dict) else None
        size = document.get(b"metadata_size")
        if isinstance(identifier, int) and 0 < identifier < 256 and isinstance(size, int) and 0 < size <= MAXIMUM_INFO_LENGTH:
            self.metadata_id = identifier
            self.metadata_size = size

    def metadata(self):
        if not self.extensions:
            raise PeerError("peer has no extension protocol")
        while self.metadata_id is None:
            self.read()
        blocks = [None] * ((self.metadata_size + METADATA_BLOCK - 1) // METADATA_BLOCK)
        for index in range(len(blocks)):
            self._extended(self.metadata_id, {"msg_type": 0, "piece": index})
        while None in blocks:
            kind, payload = self.read()
            if kind != 20 or payload[:1] != bytes([LOCAL_METADATA_ID]):
                continue
            try:
                header, end = decode_prefix(payload[1:])
            except BencodeError:
                raise PeerError("invalid metadata message")
            if not isinstance(header, dict) or header.get(b"msg_type") != 1:
                raise PeerError("peer rejected the metadata request")
            index = header.get(b"piece")
            if not isinstance(index, int) or not 0 <= index < len(blocks):
                raise PeerError("unexpected metadata block")
            block = payload[1 + end:]
            expected = min(METADATA_BLOCK, self.metadata_size - index * METADATA_BLOCK)
            if len(block) != expected:
                raise PeerError("metadata block has a wrong length")
            blocks[index] = block
        data = b"".join(blocks)
        if hashlib.sha1(data).digest() != self.info_hash:
            raise PeerError("metadata does not match the info hash")
        return data

    def _has(self, index):
        return self.bitfield is not None and index // 8 < len(self.bitfield) and bool(self.bitfield[index // 8] & (0x80 >> (index % 8)))

    def piece(self, index, length, digest):
        self._message(2)
        while self.choked or self.bitfield is None:
            self.read()
        if not self._has(index):
            raise PeerError("peer does not have the piece")
        data = bytearray(length)
        received = set()
        blocks = (length + PIECE_BLOCK - 1) // PIECE_BLOCK
        requested = 0
        pending = 0
        while len(received) < blocks:
            while requested < length and pending < 8:
                size = min(PIECE_BLOCK, length - requested)
                self._message(6, struct.pack(">III", index, requested, size))
                requested += size
                pending += 1
            kind, payload = self.read()
            if kind == 0:
                raise PeerError("peer choked the transfer")
            if kind != 7 or len(payload) < 8:
                continue
            piece, start = struct.unpack(">II", payload[:8])
            block = payload[8:]
            if piece != index or start % PIECE_BLOCK or start >= length or len(block) != min(PIECE_BLOCK, length - start) or start in received:
                raise PeerError("unexpected piece block")
            data[start:start + len(block)] = block
            received.add(start)
            pending -= 1
        if hashlib.sha1(data).digest() != digest:
            raise PeerError("piece does not match its hash")
        return bytes(data)


def _first_success(addresses, deadline, attempt):
    failures = []
    pending = set()
    queue = list(addresses)
    pool = ThreadPoolExecutor(max_workers=PARALLEL_PEERS)
    try:
        while queue or pending:
            while queue and len(pending) < PARALLEL_PEERS and time.monotonic() < deadline:
                address = queue.pop(0)
                pending.add(pool.submit(attempt, address, min(deadline, time.monotonic() + PEER_BUDGET)))
            if not pending:
                break
            done, pending = wait(pending, timeout=max(0.1, deadline - time.monotonic()), return_when=FIRST_COMPLETED)
            if not done:
                break
            for future in done:
                try:
                    return future.result()
                except PeerError as error:
                    failures.append(str(error))
    finally:
        pool.shutdown(wait=False, cancel_futures=True)
    raise PeerError("no peer delivered (%d tried): %s" % (len(failures), "; ".join(failures[-3:]) or "deadline exceeded"))


def _accepts(address):
    try:
        with socket.create_connection(address, timeout=PROBE_TIMEOUT):
            return True
    except OSError:
        return False


def ranked_peers(addresses):
    if not addresses:
        return []
    with ThreadPoolExecutor(max_workers=len(addresses)) as pool:
        accepted = list(pool.map(_accepts, addresses))
    return [address for address, ok in zip(addresses, accepted) if ok] + [address for address, ok in zip(addresses, accepted) if not ok]


def compact_peers(addresses):
    lists = {b"peers": [], b"peers6": []}
    for host, port in addresses:
        family = socket.AF_INET6 if ":" in host else socket.AF_INET
        lists[b"peers6" if family == socket.AF_INET6 else b"peers"].append(socket.inet_pton(family, host) + struct.pack(">H", port))
    return encode({key: b"".join(value) for key, value in lists.items()})


def fetch_metadata(info_hash, addresses, timeout):
    deadline = time.monotonic() + timeout
    identifier = peer_identifier()
    if not addresses:
        raise PeerError("tracker returned no peers")

    def attempt(address, limit):
        with PeerConnection(address, info_hash, identifier, limit) as peer:
            return peer.metadata()

    return _first_success(addresses, deadline, attempt)


def fetch_file(info, file, addresses, timeout):
    deadline = time.monotonic() + timeout
    identifier = peer_identifier()
    if not addresses:
        raise PeerError("tracker returned no peers")
    first, last = info.piece_range(file)

    def attempt(address, limit):
        with PeerConnection(address, info.info_hash, identifier, limit) as peer:
            return b"".join(peer.piece(index, info.piece_size(index), info.piece_digest(index)) for index in range(first, last + 1))

    data = _first_success(addresses, deadline, attempt)
    start = file.offset - first * info.piece_length
    return data[start:start + file.length]
