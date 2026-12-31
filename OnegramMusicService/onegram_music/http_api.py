import base64
import collections
import json
import logging
import re
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from .catalog import Busy, Unavailable
from .reference import ReferenceUnavailable

SEARCH_LIMIT = 50
QUERY_LIMIT = 200
REQUESTS_PER_MINUTE = 300
RELEASE_PATH = re.compile(r"^/v1/music/releases/([1-9][0-9]{0,9})"
                          r"(?:/(info)|/(peers)|/cover/([1-9][0-9]{0,3})|/files/(0|[1-9][0-9]{0,3})/cover/([1-9][0-9]{0,3}))?$")
REFERENCE_PATH = re.compile(r"^/v1/music/(artists|albums)/([1-9][0-9]{0,11})$")
ART_PATH = re.compile(r"^/v1/music/art/(album|artist)/([1-9][0-9]{0,11})/([1-9][0-9]{0,3})$")

log = logging.getLogger("onegram_music.http")


def reference_track(entry, track):
    return {"file": track.file_index, "title": entry["title"], "length": track.length, "performer": entry["artist"]["name"],
            "album": entry["album"]["title"], "release": track.release.document(), "catalog_album": entry["album"]["id"]}


def reference_album(entry, release, count=None):
    document = release.document()
    document.update({"title": "%s - %s" % (entry["artist"]["name"], entry["title"]), "artist": entry["artist"]["name"],
                     "album": entry["title"], "year": entry["year"], "collection": False, "cover": True,
                     "count": count if count is not None else entry["count"] or document["count"],
                     "catalog": entry["id"]})
    return document


def reference_artist(artist):
    return {"id": artist["id"], "name": artist["name"], "fans": artist["fans"]}


class RateLimiter:
    def __init__(self, limit, window, clock=time.monotonic):
        self._limit = limit
        self._window = window
        self._clock = clock
        self._lock = threading.Lock()
        self._events = collections.defaultdict(collections.deque)

    def allow(self, key):
        now = self._clock()
        with self._lock:
            events = self._events[key]
            while events and now - events[0] > self._window:
                events.popleft()
            if len(events) >= self._limit:
                return False
            events.append(now)
            if len(self._events) > 10000:
                for stale in [name for name, queue in self._events.items() if not queue or now - queue[-1] > self._window]:
                    del self._events[stale]
            return True


class Handler(BaseHTTPRequestHandler):
    server_version = "OnegramMusic/1"
    sys_version = ""
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        log.info("%s %s", self.address_string(), format % args)

    def _client_address(self):
        forwarded = self.headers.get("X-Real-IP")
        return forwarded.strip() if forwarded and self.client_address[0] in ("127.0.0.1", "::1") else self.client_address[0]

    def _reply(self, status, body, content_type, cache_control):
        signature = self.server.signing_key.sign_response(self.path, body)
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache_control)
        self.send_header("X-Onegram-Signature", base64.b64encode(signature).decode("ascii"))
        self.send_header("Connection", "close")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)
        self.close_connection = True

    def _json(self, status, document, cache_control="no-cache"):
        self._reply(status, json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode("utf-8"), "application/json", cache_control)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        if not self.server.limiter.allow(self._client_address()):
            self._json(429, {"error": "rate_limited"})
            return
        try:
            self._route()
        except (Unavailable, ReferenceUnavailable):
            self._json(404, {"error": "unavailable"})
        except Busy:
            self._json(503, {"error": "busy"})

    def _route(self):
        address = urllib.parse.urlsplit(self.path)
        catalog = self.server.catalog
        if address.path == "/v1/music/versions":
            fields = urllib.parse.parse_qs(address.query)
            artist = fields.get("artist", [""])[0].strip()
            album = fields.get("album", [""])[0].strip()
            title = fields.get("title", [""])[0].strip()
            if artist and album and max(len(artist), len(album)) <= QUERY_LIMIT:
                releases = catalog.reference.album_versions(artist, album)
                self._json(200, {"tracks": [], "releases": releases})
                return
            if not artist or not title or max(len(artist), len(title)) > QUERY_LIMIT:
                self._json(400, {"error": "bad_query"})
                return
            tracks = catalog.reference.versions(artist, title)
            self._json(200, {"tracks": [track.document(True) for track in tracks], "releases": []})
            return
        if address.path == "/v1/music/search":
            values = urllib.parse.parse_qs(address.query).get("q", [])
            query = values[0].strip() if len(values) == 1 else ""
            if not query or len(query) > QUERY_LIMIT:
                self._json(400, {"error": "bad_query"})
                return
            known = catalog.search_reference(query)
            releases, resolving = catalog.search(query, SEARCH_LIMIT)
            try:
                artists, known_tracks, known_albums = known.result()
            except ReferenceUnavailable:
                artists, known_tracks, known_albums = [], [], []
            document = {"artists": [reference_artist(artist) for artist in artists], "resolving": resolving}
            if known_tracks or known_albums:
                document.update({"tracks": [reference_track(entry, track) for entry, track in known_tracks],
                                 "releases": [reference_album(entry, release) for entry, release in known_albums],
                                 "sources": [release.document() for release in releases]})
            else:
                tracks = catalog.search_tracks(query, SEARCH_LIMIT)
                document.update({"tracks": [track.document(True) for track in tracks],
                                 "releases": [release.document() for release in releases], "sources": []})
            self._json(200, document)
            return
        match = REFERENCE_PATH.match(address.path)
        if match:
            identifier = int(match.group(2))
            if match.group(1) == "artists":
                artist, known_tracks, known_albums = catalog.reference.artist(identifier)
                self._json(200, {"artist": reference_artist(artist),
                                 "tracks": [reference_track(entry, track) for entry, track in known_tracks],
                                 "releases": [reference_album(entry, release) for entry, release in known_albums]})
            else:
                entry, release, mapping = catalog.reference.album(identifier)
                document = reference_album(entry, release, len(mapping))
                document["size"] = sum(track.length for _, track in mapping)
                document["tracks"] = [{"file": track.file_index, "title": item["title"], "length": track.length,
                                       "performer": item["artist"]["name"], "album": entry["title"],
                                       "catalog_album": entry["id"]} for item, track in mapping]
                self._json(200, document)
            return
        match = ART_PATH.match(address.path)
        if match:
            self._reply(200, catalog.reference_art(match.group(1), int(match.group(2)), int(match.group(3))), "image/jpeg", "public, max-age=86400")
            return
        match = RELEASE_PATH.match(self.path)
        if not match:
            self._json(404, {"error": "not_found"})
            return
        topic_id = int(match.group(1))
        if match.group(2):
            self._reply(200, catalog.info(topic_id), "application/x-bittorrent", "public, max-age=86400")
        elif match.group(3):
            self._reply(200, catalog.peers(topic_id), "text/plain", "no-cache")
        elif match.group(4):
            self._reply(200, catalog.cover(topic_id, int(match.group(4))), "image/jpeg", "public, max-age=86400")
        elif match.group(5):
            self._reply(200, catalog.track_cover(topic_id, int(match.group(5)), int(match.group(6))), "image/jpeg", "public, max-age=86400")
        else:
            release, tracks = catalog.release(topic_id)
            document = release.document()
            document["tracks"] = [track.document(False) for track in tracks]
            self._json(200, document)


class MusicHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, address, catalog, signing_key):
        super().__init__(address, Handler)
        self.catalog = catalog
        self.signing_key = signing_key
        self.limiter = RateLimiter(REQUESTS_PER_MINUTE, 60)
