import logging
import math
import re

from .artwork import ArtworkError, Deezer, matching_key
from .naming import SEPARATOR, album_title, forum_source, release_quality
from .store import STATE_PENDING, STATE_PLAYABLE, STATE_UNPLAYABLE

SEARCH_AGE = 3 * 24 * 3600
ARTIST_AGE = 7 * 24 * 3600
ALBUM_AGE = 30 * 24 * 3600
SEARCH_ARTISTS = 3
SEARCH_ALBUMS = 12
SEARCH_TRACKS = 25
ARTIST_TOP = 40
ARTIST_ALBUMS = 100
TRACK_CANDIDATES = 400
RELEASE_CANDIDATES = 100
ALBUM_TRACK_CANDIDATES = 2000
ALBUM_SOURCE_TRIES = 4
SOURCE_AGE = 12 * 3600
SIGNIFICANT_LENGTH = 4
COMPLETE_COVERAGE = 0.9
HIRES_PENALTY = 0.7
BRACKETS = re.compile(r"\s*(\[[^\[\]]*\]|\{[^{}]*\}|\([^()]*\))")
VERSION = re.compile(r"(?i)\b(?:remaster(?:ed)?|version|edit|mono|stereo|bonus)\b")
VARIANT = re.compile(r"(?i)(?:mix|\blive\b|acoustic|instrumental|\bdemo\b|karaoke|\bcover\b|unplugged|rehearsal|a\s?cappella|"
                     r"концерт|живой|акустик|инструментал|ремикс)")
FEATURING = re.compile(r"(?i)\s+(?:feat\.?|ft\.?|featuring|with|vs\.?|x)\s+|\s*[&,]\s*")
WORD = re.compile(r"\w+")

log = logging.getLogger("onegram_music.reference")


class ReferenceUnavailable(Exception):
    pass


def _plain_bracket(match):
    return match.group(0) if VARIANT.search(match.group(1)) else ""


def core_key(title):
    text = BRACKETS.sub(_plain_bracket, title or "")
    parts = SEPARATOR.split(text)
    if len(parts) > 1 and VERSION.search(parts[-1]) and not VARIANT.search(parts[-1]):
        text = " - ".join(parts[:-1])
    return matching_key(text) or matching_key(title)


def same_album(title, other):
    return bool(other) and (core_key(title) == core_key(other) or matching_key(title) == matching_key(other))


def lookup_text(*parts):
    words = []
    for part in parts:
        found = WORD.findall(BRACKETS.sub(" ", part))
        words.extend([word for word in found if len(word) >= SIGNIFICANT_LENGTH] or found)
    return " ".join(words)


def query_key(query):
    return " ".join(matching_key(word) for word in WORD.findall(query or "") if matching_key(word))


def performed_by(performer, artist):
    key = matching_key(artist)
    if not performer or not key:
        return False
    return any(matching_key(part) == key for part in [performer] + FEATURING.split(performer))


def source_score(release):
    quality = release.quality or ""
    hires = quality.startswith(("24/", "32/", "DSD")) or forum_source(release.forum) == "hires"
    return math.log1p(max(0, release.seeders)) - (HIRES_PENALTY if hires else 0)


def _artist_entry(item):
    if not isinstance(item.get("id"), int) or not isinstance(item.get("name"), str):
        return None
    fans = item.get("nb_fan")
    return {"id": item["id"], "name": item["name"], "fans": fans if isinstance(fans, int) else 0,
            "picture": Deezer.image_url(item, "picture_xl")}


def _album_entry(item, artist=None):
    artist = item.get("artist") if isinstance(item.get("artist"), dict) else artist
    if (not isinstance(item.get("id"), int) or not isinstance(item.get("title"), str) or not isinstance(artist, dict)
            or not isinstance(artist.get("id"), int) or not isinstance(artist.get("name"), str)):
        return None
    released = item.get("release_date")
    count = item.get("nb_tracks")
    return {"id": item["id"], "title": item["title"], "artist": {"id": artist["id"], "name": artist["name"]},
            "cover": Deezer.image_url(item, "cover_xl"), "year": released[:4] if isinstance(released, str) and len(released) >= 4 else None,
            "type": item.get("record_type") if isinstance(item.get("record_type"), str) else None,
            "count": count if isinstance(count, int) else None}


def _track_entry(item, album=None):
    artist = item.get("artist")
    album = item.get("album") if isinstance(item.get("album"), dict) else album
    title = item.get("title_short") if isinstance(item.get("title_short"), str) and item["title_short"] else item.get("title")
    version = item.get("title_version") if isinstance(item.get("title_version"), str) else ""
    if (not isinstance(item.get("id"), int) or not isinstance(title, str) or not isinstance(artist, dict) or not isinstance(album, dict)
            or not isinstance(artist.get("id"), int) or not isinstance(artist.get("name"), str)
            or not isinstance(album.get("id"), int) or not isinstance(album.get("title"), str)):
        return None
    duration = item.get("duration")
    key = core_key("%s %s" % (title, version))
    if VARIANT.search(version):
        title = "%s %s" % (title, version.strip())
    return {"id": item["id"], "title": title, "key": key, "duration": duration if isinstance(duration, int) else 0,
            "artist": {"id": artist["id"], "name": artist["name"]},
            "album": {"id": album["id"], "title": album["title"], "cover": Deezer.image_url(album, "cover_xl") or Deezer.image_url(album, "cover")}}


def _entries(items, convert, *context):
    return [entry for entry in (convert(item, *context) for item in items) if entry is not None]


def _artworks(value, urls):
    if isinstance(value, dict):
        if isinstance(value.get("id"), int) and value.get("picture"):
            urls["deezer-artist:%d" % value["id"]] = value["picture"]
        if isinstance(value.get("id"), int) and value.get("cover") and "title" in value:
            urls["deezer-album:%d" % value["id"]] = value["cover"]
        for item in value.values():
            _artworks(item, urls)
    elif isinstance(value, list):
        for item in value:
            _artworks(item, urls)
    return urls


class Reference:
    def __init__(self, store, deezer, resolve):
        self._store = store
        self._deezer = deezer
        self._resolve = resolve

    def _cached(self, key, max_age, fetch):
        stored = self._store.references([key], max_age)
        if key in stored:
            return stored[key]
        try:
            document = fetch()
        except ArtworkError as error:
            log.info("reference %s failed: %s", key, error)
            raise ReferenceUnavailable()
        self._store.save_references({key: document})
        urls = _artworks(document, {})
        if urls:
            self._store.save_artworks(urls)
        return document

    def search(self, query):
        key = query_key(query)
        if not key:
            return [], [], []
        document = self._cached("search:%s" % key, SEARCH_AGE, lambda: {
            "artists": _entries(self._deezer.search("artist", query, SEARCH_ARTISTS), _artist_entry),
            "albums": _entries(self._deezer.search("album", query, SEARCH_ALBUMS), _album_entry),
            "tracks": _entries(self._deezer.search("track", query, SEARCH_TRACKS), _track_entry)})
        tracks = self.available_tracks(document["tracks"])
        albums = self.available_albums(document["albums"])
        present = {entry["artist"]["id"] for entry, _ in tracks} | {entry["artist"]["id"] for entry, _ in albums}
        artists = [artist for artist in document["artists"] if artist["id"] in present]
        return artists, tracks, albums

    def artist(self, artist_id):
        def fetch():
            artist = _artist_entry(self._deezer.entity("artist/%d" % artist_id))
            if artist is None:
                raise ArtworkError("artist %d is malformed" % artist_id)
            reference = {"id": artist["id"], "name": artist["name"]}
            return {"artist": artist,
                    "top": _entries(self._deezer.listing("artist/%d/top" % artist_id, ARTIST_TOP), _track_entry),
                    "albums": _entries(self._deezer.listing("artist/%d/albums" % artist_id, ARTIST_ALBUMS), _album_entry, reference)}
        document = self._cached("artist:%d" % artist_id, ARTIST_AGE, fetch)
        return document["artist"], self.available_tracks(document["top"]), self.available_albums(document["albums"])

    def album(self, album_id):
        def fetch():
            item = self._deezer.entity("album/%d" % album_id)
            entry = _album_entry(item)
            tracks = item.get("tracks", {}).get("data") if isinstance(item.get("tracks"), dict) else None
            if entry is None or not isinstance(tracks, list):
                raise ArtworkError("album %d is malformed" % album_id)
            entry["tracks"] = _entries([track for track in tracks if isinstance(track, dict)], _track_entry,
                                       {"id": entry["id"], "title": entry["title"], "cover": entry["cover"]})
            return entry
        entry = self._cached("album:%d" % album_id, ALBUM_AGE, fetch)
        best = None
        candidates = sorted(self.album_sources(entry), key=lambda release: release.state == STATE_PENDING)
        for release in candidates[:ALBUM_SOURCE_TRIES]:
            if release.state == STATE_PENDING:
                release = self._resolve(release)
                if release is None:
                    continue
            mapping = self._map_album(entry, release)
            rank = (len(mapping), source_score(release))
            if mapping and (best is None or rank > best[0]):
                best = (rank, release, mapping)
            if len(mapping) >= COMPLETE_COVERAGE * len(entry["tracks"]):
                break
        if best is None:
            raise ReferenceUnavailable()
        return entry, best[1], best[2]

    def available_tracks(self, entries):
        seen = set()
        distinct = []
        for entry in entries:
            identity = (matching_key(entry["artist"]["name"]), entry["key"])
            if identity not in seen:
                seen.add(identity)
                distinct.append(entry)
        sources = self._sources("track", distinct, self._find_track, self._load_track)
        return [(entry, sources[entry["id"]]) for entry in distinct if sources.get(entry["id"]) is not None]

    def available_albums(self, entries):
        seen = set()
        distinct = []
        for entry in entries:
            identity = (entry["artist"]["id"], core_key(entry["title"]))
            if identity not in seen:
                seen.add(identity)
                distinct.append(entry)
        sources = self._sources("album", distinct, self._find_album, self._load_album)
        return [(entry, sources[entry["id"]][0]) for entry in distinct if sources.get(entry["id"])]

    def album_sources(self, entry):
        return self._sources("album", [entry], self._find_album, self._load_album).get(entry["id"]) or []

    def _sources(self, kind, entries, find, load):
        keys = {"%s-source:%d" % (kind, entry["id"]): entry for entry in entries}
        stored = self._store.references(list(keys), SOURCE_AGE)
        sources = {}
        found = {}
        for key, entry in keys.items():
            if key in stored:
                source = load(stored[key])
                if source is not None or stored[key] is None:
                    sources[entry["id"]] = source
                    continue
            source, document = find(entry)
            sources[entry["id"]] = source
            found[key] = document
        if found:
            self._store.save_references(found)
        return sources

    def _load_track(self, document):
        if document is None:
            return None
        release = self._store.release(document[0])
        if release is None or release.seeders <= 0 or release.state != STATE_PLAYABLE:
            return None
        return self._store.track(release, document[1])

    def _load_album(self, document):
        releases = [self._store.release(topic_id) for topic_id in document]
        usable = [release for release in releases if release is not None and release.seeders > 0 and release.state != STATE_UNPLAYABLE]
        return sorted(usable, key=source_score, reverse=True) if usable or not document else None

    def versions(self, artist, title):
        key = core_key(title)
        if not key or not matching_key(artist):
            return []
        tracks = self._store.track_candidates(lookup_text(artist, title), TRACK_CANDIDATES)
        matches = {}
        for track in tracks:
            release = track.release
            if not performed_by(track.credited_performer, artist) or core_key(track.title) != key:
                continue
            if release.seeders <= 0 or track.length <= 0:
                continue
            matches.setdefault((release.info_hash, track.file_index), track)
        return sorted(matches.values(), key=lambda track: (
            matching_key(track.title) == matching_key(title),
            matching_key(track.credited_performer) == matching_key(artist),
            source_score(track.release)), reverse=True)

    def _find_track(self, entry):
        artist = entry["artist"]["name"]
        album = entry["album"]["title"]
        if not entry["key"]:
            return None, None
        best = None
        for track in self._store.track_candidates(lookup_text(artist, entry["title"]), TRACK_CANDIDATES):
            performer = track.credited_performer
            if core_key(track.title) != entry["key"] or not performed_by(performer, artist):
                continue
            folder = album_title(track.album, performer) if track.album else track.release.display_name.album
            rank = (same_album(album, folder), source_score(track.release))
            if best is None or rank > best[0]:
                best = (rank, track)
        if best is None:
            return None, None
        return best[1], [best[1].release.topic_id, best[1].file_index]

    def album_versions(self, artist, album):
        releases, _ = self._find_album({"artist": {"name": artist}, "title": album})
        versions = []
        for release in releases:
            if release.state != STATE_PLAYABLE or release.seeders <= 0:
                continue
            groups = {}
            tracks = self._store.tracks(release)
            for track in tracks:
                folder = album_title(track.album, track.credited_performer) if track.album else None
                if same_album(album, folder) and performed_by(track.credited_performer, artist):
                    groups.setdefault(track.album, []).append(track)
            if same_album(album, release.display_name.album) and not release.display_name.collection and len(groups) < 2:
                groups = {None: tracks}
            for folder, group in groups.items():
                if not group:
                    continue
                document = release.document()
                document.update(artist=artist, album=album, collection=False, count=len(group),
                                size=sum(track.length for track in group),
                                quality=release_quality([folder]) or release.quality,
                                edition=[track.file_index for track in group])
                if folder:
                    document["title"] = folder
                versions.append(document)
        return versions

    def _find_album(self, entry):
        artist = entry["artist"]["name"]
        album = entry["title"]
        if not core_key(album):
            return [], []
        text = lookup_text(artist, entry["title"])
        found = {}
        for release in self._store.release_candidates(text, RELEASE_CANDIDATES):
            name = release.display_name
            if same_album(album, name.album) and performed_by(name.artist, artist):
                found[release.topic_id] = release
        for track in self._store.track_candidates(text, ALBUM_TRACK_CANDIDATES):
            performer = track.credited_performer
            folder = album_title(track.album, performer) if track.album else None
            if same_album(album, folder) and performed_by(performer, artist):
                found.setdefault(track.release.topic_id, track.release)
        releases = sorted(found.values(), key=source_score, reverse=True)
        return releases, [release.topic_id for release in releases]

    def _map_album(self, entry, release):
        album = entry["title"]
        whole = same_album(album, release.display_name.album)
        files = {}
        for track in self._store.tracks(release):
            folder = album_title(track.album, track.credited_performer) if track.album else None
            if whole or same_album(album, folder):
                files.setdefault(core_key(track.title), []).append(track)
        mapping = []
        for item in entry["tracks"]:
            matches = files.get(item["key"])
            if matches:
                mapping.append((item, matches.pop(0)))
        return mapping
