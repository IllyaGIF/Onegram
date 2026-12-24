import json
import re
import threading
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.deezer.com/search/%s?%s"
ENTITY = "https://api.deezer.com/%s?%s"
IMAGE_HOST_SUFFIX = ".dzcdn.net"
REQUEST_TIMEOUT = 10
DOCUMENT_LIMIT = 1024 * 1024
IMAGE_LIMIT = 4 * 1024 * 1024
REQUEST_SPACING = 0.12
RESULT_LIMIT = 10
BRACKETS = re.compile(r"\s*(\[[^\[\]]*\]|\{[^{}]*\}|\([^()]*\))")


class ArtworkError(Exception):
    pass


def matching_key(text):
    decomposed = unicodedata.normalize("NFKD", text or "")
    return "".join(character for character in decomposed.casefold() if character.isalnum())


def _quoted(text):
    return '"%s"' % text.replace('"', " ").strip()


class Deezer:
    def __init__(self):
        self._lock = threading.Lock()
        self._next_request = 0.0

    def _get(self, url, limit):
        request = urllib.request.Request(url, headers={"User-Agent": "OnegramMusic/1"})
        try:
            with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT) as response:
                data = response.read(limit + 1)
        except (OSError, urllib.error.URLError) as error:
            raise ArtworkError("%s: %s" % (url, error))
        if len(data) > limit:
            raise ArtworkError("%s: response is too large" % url)
        return data

    def _document(self, url):
        with self._lock:
            delay = self._next_request - time.monotonic()
            if delay > 0:
                time.sleep(delay)
            self._next_request = time.monotonic() + REQUEST_SPACING
        try:
            document = json.loads(self._get(url, DOCUMENT_LIMIT).decode("utf-8"))
        except ValueError as error:
            raise ArtworkError("%s: %s" % (url, error))
        if not isinstance(document, dict) or "error" in document:
            raise ArtworkError("%s: %s" % (url, document.get("error") if isinstance(document, dict) else "malformed answer"))
        return document

    @staticmethod
    def _items(url, document):
        if not isinstance(document.get("data"), list):
            raise ArtworkError("%s: malformed answer" % url)
        return [item for item in document["data"] if isinstance(item, dict)]

    def _search(self, kind, query, limit=RESULT_LIMIT):
        url = API % (kind, urllib.parse.urlencode({"q": query, "limit": limit}))
        return self._items(url, self._document(url))

    def search(self, kind, query, limit):
        return self._search(kind, query.replace('"', " ").strip(), limit)

    def entity(self, path):
        return self._document(ENTITY % (path, ""))

    def listing(self, path, limit):
        url = ENTITY % (path, urllib.parse.urlencode({"limit": limit}))
        return self._items(url, self._document(url))

    @staticmethod
    def image_url(item, field):
        url = item.get(field)
        if not isinstance(url, str):
            return None
        address = urllib.parse.urlsplit(url)
        if address.scheme != "https" or not (address.hostname or "").endswith(IMAGE_HOST_SUFFIX) or "//" in address.path:
            return None
        return url

    def album_cover(self, artist, album):
        core = BRACKETS.sub("", album).strip() or album
        artist_key = matching_key(artist)
        album_key = matching_key(core)
        if not artist_key or not album_key:
            return None
        candidates = [item for item in self._search("album", "artist:%s album:%s" % (_quoted(artist), _quoted(core)))
                      if isinstance(item.get("artist"), dict) and matching_key(item["artist"].get("name")) == artist_key]
        exact = [item for item in candidates if matching_key(BRACKETS.sub("", str(item.get("title", "")))) == album_key]
        prefixed = [item for item in candidates if matching_key(str(item.get("title", ""))).startswith(album_key)]
        for item in exact + prefixed:
            url = self.image_url(item, "cover_xl")
            if url:
                return url
        return None

    def track_cover(self, artist, title):
        core = BRACKETS.sub("", title).strip() or title
        artist_key = matching_key(artist)
        title_key = matching_key(core)
        if not artist_key or not title_key:
            return None
        for item in self._search("track", "artist:%s track:%s" % (_quoted(artist), _quoted(core))):
            performer = item.get("artist")
            album = item.get("album")
            if not isinstance(performer, dict) or not isinstance(album, dict) or matching_key(performer.get("name")) != artist_key:
                continue
            if matching_key(BRACKETS.sub("", str(item.get("title", "")))) != title_key:
                continue
            url = self.image_url(album, "cover_xl")
            if url:
                return url
        return None

    def artist_picture(self, artist):
        artist_key = matching_key(artist)
        if not artist_key:
            return None
        for item in self._search("artist", artist.replace('"', " ").strip()):
            if matching_key(item.get("name")) == artist_key:
                return self.image_url(item, "picture_xl")
        return None

    def image(self, url):
        address = urllib.parse.urlsplit(url)
        if address.scheme != "https" or not (address.hostname or "").endswith(IMAGE_HOST_SUFFIX):
            raise ArtworkError("%s: unexpected image host" % url)
        return self._get(url, IMAGE_LIMIT)
