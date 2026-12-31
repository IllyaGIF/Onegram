import json
import math
import os
import queue
import re
import sqlite3
import threading
import time
from dataclasses import dataclass

from .artwork import BRACKETS, matching_key
from .naming import ReleaseName, dominant_performer, forum_source, release_name, release_quality, track_names

TRACK_SHIFT = 13
SCHEMA_VERSION = 4
STATE_PENDING = 0
STATE_PLAYABLE = 1
STATE_UNPLAYABLE = 2
SEARCH_CANDIDATES = 300
TRACK_CANDIDATES = 3000
POPULARITY_WEIGHT = 3.0
SEEDERS_WEIGHT = 0.35
QUERY_TOKENS = 8
REFERENCE_BATCH = 500
PREFIX_LENGTH = 2
ARTIST_QUERY_RELEASES = 2
READERS = 6
READER_CACHE_KILOBYTES = 8192
RANKING_SECONDS = 1.5
PROGRESS_INSTRUCTIONS = 10000
WORD = re.compile(r"\w+", re.UNICODE)

SCHEMA = """
CREATE TABLE IF NOT EXISTS forums (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    category TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS releases (
    topic_id INTEGER PRIMARY KEY,
    forum_id INTEGER NOT NULL,
    info_hash BLOB NOT NULL,
    status INTEGER NOT NULL,
    seeders INTEGER NOT NULL,
    leechers INTEGER NOT NULL,
    registered INTEGER NOT NULL,
    size INTEGER NOT NULL,
    listed_at INTEGER NOT NULL,
    title TEXT,
    name TEXT,
    formats TEXT NOT NULL DEFAULT '',
    audio_count INTEGER NOT NULL DEFAULT 0,
    cover_file INTEGER,
    performer TEXT,
    album_count INTEGER NOT NULL DEFAULT 0,
    quality TEXT,
    indexed_text TEXT,
    state INTEGER NOT NULL DEFAULT 0,
    attempts INTEGER NOT NULL DEFAULT 0,
    retry_at INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS releases_queue ON releases(state, seeders DESC);
CREATE INDEX IF NOT EXISTS releases_forum ON releases(forum_id, listed_at);
CREATE TABLE IF NOT EXISTS tracks (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    length INTEGER NOT NULL,
    performer TEXT,
    album TEXT
);
CREATE VIRTUAL TABLE IF NOT EXISTS release_index USING fts5(text, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
CREATE VIRTUAL TABLE IF NOT EXISTS track_index USING fts5(text, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
CREATE TABLE IF NOT EXISTS cache (
    kind TEXT NOT NULL,
    key TEXT NOT NULL,
    size INTEGER NOT NULL,
    used_at INTEGER NOT NULL,
    PRIMARY KEY (kind, key)
) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS cache_age ON cache(kind, used_at);
CREATE TABLE IF NOT EXISTS reference (
    key TEXT PRIMARY KEY,
    document TEXT NOT NULL,
    checked_at INTEGER NOT NULL
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS artwork (
    key TEXT PRIMARY KEY,
    url TEXT NOT NULL,
    checked_at INTEGER NOT NULL
) WITHOUT ROWID;
"""

RELEASE_COLUMNS = ("r.topic_id, r.info_hash, r.title, r.name, r.size, r.seeders, r.leechers, r.audio_count, r.formats, r.cover_file, r.state,"
                   " r.registered, r.performer, r.album_count, r.quality, (SELECT f.title FROM forums f WHERE f.id = r.forum_id)")
RELEASE_ADDED_COLUMNS = (("performer", "TEXT"), ("album_count", "INTEGER NOT NULL DEFAULT 0"), ("quality", "TEXT"))


@dataclass(frozen=True)
class Release:
    topic_id: int
    info_hash: bytes
    title: str
    name: str
    size: int
    seeders: int
    leechers: int
    audio_count: int
    formats: str
    cover_file: object
    state: int
    registered: int
    performer: object
    album_count: int
    folder_quality: object
    forum: object

    @property
    def display_title(self):
        return self.title or self.name or ""

    @property
    def display_name(self):
        name = release_name(self.display_title)
        if name.artist is not None or self.performer is None:
            return name
        if name.album is not None and matching_key(name.album) == matching_key(self.performer):
            return ReleaseName(self.performer, None, name.year, True)
        return ReleaseName(self.performer, name.album, name.year, name.collection or self.album_count > 1)

    @property
    def quality(self):
        return release_quality((self.title, self.name)) or self.folder_quality

    def document(self):
        name = self.display_name
        return {
            "id": self.topic_id,
            "hash": self.info_hash.hex(),
            "title": self.display_title,
            "size": self.size,
            "seeders": self.seeders,
            "leechers": self.leechers,
            "count": self.audio_count,
            "formats": self.formats,
            "cover": self.cover_file is not None or name.artist is not None or name.album is not None,
            "artist": name.artist,
            "album": name.album,
            "year": name.year,
            "collection": name.collection,
            "quality": self.quality,
            "source": forum_source(self.forum),
        }


@dataclass(frozen=True)
class Track:
    release: Release
    file_index: int
    title: str
    length: int
    performer: object
    album: object

    @property
    def credited_performer(self):
        if self.performer:
            return self.performer
        name = self.release.display_name
        return None if name.compilation else name.artist

    @property
    def identity(self):
        return (matching_key(self.credited_performer), matching_key(self.title))

    def document(self, with_release):
        document = {"file": self.file_index, "title": self.title, "length": self.length, "performer": self.credited_performer, "album": self.album}
        if with_release:
            document["release"] = self.release.document()
        return document


def match_expression(query, prefix=True):
    tokens = WORD.findall(query.lower())[:QUERY_TOKENS]
    if not tokens:
        return None
    quoted = ['"%s"' % token.replace('"', "") for token in tokens]
    if prefix and len(tokens[-1]) >= PREFIX_LENGTH:
        quoted[-1] += "*"
    return " ".join(quoted)


def _words(text):
    return [matching_key(word) for word in WORD.findall(text or "")]


def _covers(words, tokens):
    if not tokens:
        return False
    present = set(words)
    return all(token in present for token in tokens[:-1]) and any(word.startswith(tokens[-1]) for word in words)


def _track_relevance(track, tokens):
    title = _words(BRACKETS.sub("", track.title)) or _words(track.title)
    if title == tokens:
        return 0
    if _covers(title, tokens):
        return 1
    if _covers(title + _words(track.credited_performer), tokens):
        return 2
    return 3


def _artist_track_relevance(track, tokens):
    performer = _words(track.credited_performer)
    if performer == tokens:
        return 0
    if _covers(performer, tokens):
        return 1
    return 2 + _track_relevance(track, tokens)


def _release_relevance(release, tokens):
    name = release.display_name
    album = _words(name.album)
    artist = _words(name.artist)
    if tokens in (album, artist):
        return 0
    if _covers(album, tokens) or _covers(artist, tokens):
        return 1
    if _covers(album + artist, tokens):
        return 2
    return 3


def _release(row):
    return Release(row[0], bytes(row[1]), *row[2:])


def _ranked(scored, seeders, limit, identity, relevance):
    popularity = {}
    for _, item in scored:
        key = identity(item)
        popularity[key] = popularity.get(key, 0) + 1
    ordered = sorted(scored, key=lambda item: (relevance(item[1]), item[0] - SEEDERS_WEIGHT * math.log1p(max(0, seeders(item[1])))
                     - POPULARITY_WEIGHT * math.log(popularity[identity(item[1])])))
    seen = set()
    ranked = []
    for _, item in ordered:
        key = identity(item)
        if key in seen:
            continue
        seen.add(key)
        ranked.append(item)
        if len(ranked) == limit:
            break
    return ranked


class QueryTimeout(Exception):
    pass


class Readers:
    def __init__(self, path, count):
        self._path = path
        self._idle = queue.LifoQueue()
        for _ in range(count):
            self._idle.put(None)

    def _open(self):
        connection = sqlite3.connect(str(self._path), check_same_thread=False, isolation_level=None)
        connection.execute("PRAGMA query_only = 1")
        connection.execute("PRAGMA cache_size = -%d" % READER_CACHE_KILOBYTES)
        return connection

    def fetch(self, sql, parameters, seconds):
        connection = self._idle.get()
        try:
            if connection is None:
                connection = self._open()
            if seconds is None:
                return connection.execute(sql, parameters).fetchall()
            deadline = time.monotonic() + seconds
            connection.set_progress_handler(lambda: time.monotonic() > deadline, PROGRESS_INSTRUCTIONS)
            try:
                return connection.execute(sql, parameters).fetchall()
            except sqlite3.OperationalError as error:
                if error.sqlite_errorcode == sqlite3.SQLITE_INTERRUPT:
                    raise QueryTimeout()
                raise
            finally:
                connection.set_progress_handler(None, 0)
        finally:
            self._idle.put(connection)

    def close(self):
        while True:
            try:
                connection = self._idle.get_nowait()
            except queue.Empty:
                return
            if connection is not None:
                connection.close()


class Store:
    def __init__(self, path):
        self._readers = Readers(path, READERS)
        self._connection = sqlite3.connect(str(path), check_same_thread=False, isolation_level=None)
        self._lock = threading.RLock()
        with self._lock:
            self._connection.execute("PRAGMA journal_mode=WAL")
            self._connection.execute("PRAGMA synchronous=NORMAL")
            self._connection.executescript(SCHEMA)
            columns = {row[1] for row in self._connection.execute("PRAGMA table_info(tracks)")}
            for column in ("performer", "album"):
                if column not in columns:
                    self._connection.execute("ALTER TABLE tracks ADD COLUMN %s TEXT" % column)
            columns = {row[1] for row in self._connection.execute("PRAGMA table_info(releases)")}
            for column, definition in RELEASE_ADDED_COLUMNS:
                if column not in columns:
                    self._connection.execute("ALTER TABLE releases ADD COLUMN %s %s" % (column, definition))
            if not self._connection.execute("SELECT EXISTS(SELECT 1 FROM tracks)").fetchone()[0]:
                self._connection.execute("PRAGMA user_version = %d" % SCHEMA_VERSION)

    def close(self):
        self._readers.close()
        with self._lock:
            self._connection.close()

    def _transaction(self, work):
        with self._lock:
            self._connection.execute("BEGIN IMMEDIATE")
            try:
                result = work(self._connection)
            except BaseException:
                self._connection.execute("ROLLBACK")
                raise
            self._connection.execute("COMMIT")
            return result

    def _query(self, sql, parameters=(), seconds=None):
        return self._readers.fetch(sql, parameters, seconds)

    def replace_forums(self, forums):
        def work(connection):
            connection.execute("DELETE FROM forums")
            connection.executemany("INSERT INTO forums(id, title, category) VALUES (?, ?, ?)",
                                   [(forum.id, forum.title, forum.category) for forum in forums])
        self._transaction(work)

    def forum_ids(self):
        return [row[0] for row in self._query("SELECT id FROM forums ORDER BY id")]

    @staticmethod
    def _forget_contents(connection, topic_id):
        first = topic_id << TRACK_SHIFT
        last = first | ((1 << TRACK_SHIFT) - 1)
        connection.execute("DELETE FROM track_index WHERE rowid BETWEEN ? AND ?", (first, last))
        connection.execute("DELETE FROM tracks WHERE id BETWEEN ? AND ?", (first, last))

    @staticmethod
    def _reindex(connection, topic_id):
        row = connection.execute("SELECT title, name, indexed_text FROM releases WHERE topic_id = ?", (topic_id,)).fetchone()
        if row is None:
            return
        title, name, indexed = row
        parts = [part for part in (title, name) if part]
        text = "\n".join(dict.fromkeys(parts)) or None
        if text == indexed:
            return
        if indexed is not None:
            connection.execute("DELETE FROM release_index WHERE rowid = ?", (topic_id,))
        if text is not None:
            connection.execute("INSERT INTO release_index(rowid, text) VALUES (?, ?)", (topic_id, text))
        connection.execute("UPDATE releases SET indexed_text = ? WHERE topic_id = ?", (text, topic_id))

    def apply_listings(self, forum_id, listings, listed_at):
        def work(connection):
            for listing in listings:
                row = connection.execute("SELECT info_hash FROM releases WHERE topic_id = ?", (listing.topic_id,)).fetchone()
                if row is None:
                    connection.execute(
                        "INSERT INTO releases(topic_id, forum_id, info_hash, status, seeders, leechers, registered, size, listed_at)"
                        " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                        (listing.topic_id, forum_id, listing.info_hash, listing.status, listing.seeders, listing.leechers,
                         listing.registered, listing.size, listed_at))
                    continue
                if bytes(row[0]) != listing.info_hash:
                    self._forget_contents(connection, listing.topic_id)
                    connection.execute(
                        "UPDATE releases SET info_hash = ?, name = NULL, formats = '', audio_count = 0, cover_file = NULL,"
                        " state = 0, attempts = 0, retry_at = 0 WHERE topic_id = ?", (listing.info_hash, listing.topic_id))
                    self._reindex(connection, listing.topic_id)
                connection.execute(
                    "UPDATE releases SET forum_id = ?, status = ?, seeders = ?, leechers = ?, registered = ?, size = ?, listed_at = ?"
                    " WHERE topic_id = ?",
                    (forum_id, listing.status, listing.seeders, listing.leechers, listing.registered, listing.size, listed_at, listing.topic_id))
            connection.execute("UPDATE releases SET seeders = 0, leechers = 0 WHERE forum_id = ? AND listed_at < ?", (forum_id, listed_at))
        self._transaction(work)

    def apply_titles(self, titles):
        def work(connection):
            changed = 0
            for topic_id, title in titles.items():
                cursor = connection.execute("UPDATE releases SET title = ? WHERE topic_id = ? AND title IS NOT ?", (title, topic_id, title))
                if cursor.rowcount:
                    self._reindex(connection, topic_id)
                    changed += 1
            return changed
        return self._transaction(work)

    def claim_pending(self, limit, lease):
        now = int(time.time())

        def work(connection):
            rows = connection.execute(
                "SELECT topic_id, info_hash FROM releases WHERE state = 0 AND seeders > 0 AND retry_at <= ?"
                " ORDER BY seeders DESC LIMIT ?", (now, limit)).fetchall()
            connection.executemany("UPDATE releases SET retry_at = ? WHERE topic_id = ?", [(now + lease, row[0]) for row in rows])
            return [(row[0], bytes(row[1])) for row in rows]
        return self._transaction(work)

    def store_contents(self, topic_id, info_hash, info):
        audio = info.audio
        cover = info.cover()
        state = STATE_PLAYABLE if audio else STATE_UNPLAYABLE

        def work(connection):
            row = connection.execute("SELECT info_hash, title FROM releases WHERE topic_id = ?", (topic_id,)).fetchone()
            if row is None or bytes(row[0]) != info_hash:
                return False
            self._forget_contents(connection, topic_id)
            context = row[1] or info.name
            names = track_names(audio, context) if state == STATE_PLAYABLE else []
            folders = dict.fromkeys(part for file in audio for part in file.path[:-1])
            connection.execute(
                "UPDATE releases SET name = ?, formats = ?, audio_count = ?, cover_file = ?, state = ?, attempts = 0, retry_at = 0,"
                " performer = ?, album_count = ?, quality = ? WHERE topic_id = ?",
                (info.name, info.formats, len(audio), cover.index if cover else None, state, dominant_performer(names),
                 len({name.album.casefold() for name in names if name.album}), release_quality([info.name, *folders]), topic_id))
            if state == STATE_PLAYABLE:
                for file, name in zip(audio, names):
                    identifier = (topic_id << TRACK_SHIFT) | file.index
                    connection.execute("INSERT INTO tracks(id, title, length, performer, album) VALUES (?, ?, ?, ?, ?)",
                                       (identifier, name.title, file.length, name.performer, name.album))
                    text = "\n".join(dict.fromkeys(part for part in (name.title, name.performer, name.album, context) if part))
                    connection.execute("INSERT INTO track_index(rowid, text) VALUES (?, ?)", (identifier, text))
            self._reindex(connection, topic_id)
            return True
        return self._transaction(work)

    def schema_current(self):
        return self._query("PRAGMA user_version")[0][0] >= SCHEMA_VERSION

    def mark_schema_current(self):
        with self._lock:
            self._connection.execute("PRAGMA user_version = %d" % SCHEMA_VERSION)

    def playable_after(self, topic_id, limit):
        return [(row[0], bytes(row[1])) for row in self._query(
            "SELECT topic_id, info_hash FROM releases WHERE state = 1 AND topic_id > ? ORDER BY topic_id LIMIT ?", (topic_id, limit))]

    def mark_unplayable(self, topic_id, info_hash):
        def work(connection):
            self._forget_contents(connection, topic_id)
            connection.execute("UPDATE releases SET state = 2, audio_count = 0, cover_file = NULL WHERE topic_id = ? AND info_hash = ?",
                               (topic_id, info_hash))
        self._transaction(work)

    def postpone(self, topic_id, info_hash, maximum_delay):
        def work(connection):
            row = connection.execute("SELECT attempts FROM releases WHERE topic_id = ? AND info_hash = ?", (topic_id, info_hash)).fetchone()
            if row is None:
                return
            attempts = row[0] + 1
            delay = min(maximum_delay, 3600 * (2 ** min(attempts - 1, 16)))
            connection.execute("UPDATE releases SET attempts = ?, retry_at = ? WHERE topic_id = ?", (attempts, int(time.time()) + delay, topic_id))
        self._transaction(work)

    def release(self, topic_id):
        rows = self._query("SELECT %s FROM releases r WHERE r.topic_id = ?" % RELEASE_COLUMNS, (topic_id,))
        return _release(rows[0]) if rows else None

    def tracks(self, release):
        first = release.topic_id << TRACK_SHIFT
        rows = self._query("SELECT id, title, length, performer, album FROM tracks WHERE id BETWEEN ? AND ? ORDER BY id",
                           (first, first | ((1 << TRACK_SHIFT) - 1)))
        return [Track(release, row[0] & ((1 << TRACK_SHIFT) - 1), *row[1:]) for row in rows]

    def track(self, release, file_index):
        if not 0 <= file_index < 1 << TRACK_SHIFT:
            return None
        rows = self._query("SELECT title, length, performer, album FROM tracks WHERE id = ?", ((release.topic_id << TRACK_SHIFT) | file_index,))
        return Track(release, file_index, *rows[0]) if rows else None

    def search_releases(self, query, limit):
        expression = match_expression(query)
        if expression is None:
            return []
        release_rows = self._query(
            "SELECT bm25(release_index), %s FROM release_index JOIN releases r ON r.topic_id = release_index.rowid"
            " WHERE release_index MATCH ? AND r.seeders > 0 AND r.state != 2 ORDER BY rank LIMIT ?" % RELEASE_COLUMNS,
            (expression, SEARCH_CANDIDATES))
        releases = [(row[0], _release(row[1:])) for row in release_rows]
        tokens = _words(query)[:QUERY_TOKENS]
        return _ranked(releases, lambda release: release.seeders, limit, lambda release: release.topic_id,
                       lambda release: _release_relevance(release, tokens))

    def _track_rows(self, expression):
        try:
            return self._query(
                "SELECT bm25(track_index), t.id, t.title, t.length, t.performer, t.album, %s FROM track_index JOIN tracks t ON t.id = track_index.rowid"
                " JOIN releases r ON r.topic_id = (t.id >> %d) WHERE track_index MATCH ? AND r.seeders > 0 AND r.state = 1"
                " ORDER BY rank LIMIT ?" % (RELEASE_COLUMNS, TRACK_SHIFT), (expression, TRACK_CANDIDATES), RANKING_SECONDS)
        except QueryTimeout:
            return self._query(
                "SELECT 0.0, t.id, t.title, t.length, t.performer, t.album, %s FROM"
                " (SELECT rowid AS id FROM track_index WHERE track_index MATCH ? ORDER BY rowid DESC LIMIT ?) newest"
                " JOIN tracks t ON t.id = newest.id JOIN releases r ON r.topic_id = (t.id >> %d) WHERE r.seeders > 0 AND r.state = 1"
                % (RELEASE_COLUMNS, TRACK_SHIFT), (expression, TRACK_CANDIDATES))

    def search_tracks(self, query, limit):
        expression = match_expression(query)
        if expression is None:
            return []
        track_rows = self._track_rows(expression)
        tracks = []
        for row in track_rows:
            release = _release(row[6:])
            tracks.append((row[0], Track(release, row[1] & ((1 << TRACK_SHIFT) - 1), *row[2:6])))
        tokens = _words(query)[:QUERY_TOKENS]
        artist_releases = {track.release.topic_id for _, track in tracks if _words(track.credited_performer) == tokens}
        title_releases = {track.release.topic_id for _, track in tracks if _track_relevance(track, tokens) == 0}
        artist_query = len(artist_releases) >= ARTIST_QUERY_RELEASES and len(artist_releases) > len(title_releases)
        relevance = _artist_track_relevance if artist_query else _track_relevance
        return _ranked(tracks, lambda track: track.release.seeders, limit, lambda track: track.identity,
                       lambda track: relevance(track, tokens))

    def track_candidates(self, text, limit):
        expression = match_expression(text, False)
        if expression is None:
            return []
        rows = self._query(
            "SELECT t.id, t.title, t.length, t.performer, t.album, %s FROM track_index JOIN tracks t ON t.id = track_index.rowid"
            " JOIN releases r ON r.topic_id = (t.id >> %d) WHERE track_index MATCH ? AND r.seeders > 0 AND r.state = 1"
            " ORDER BY rank LIMIT ?" % (RELEASE_COLUMNS, TRACK_SHIFT), (expression, limit))
        return [Track(_release(row[5:]), row[0] & ((1 << TRACK_SHIFT) - 1), *row[1:5]) for row in rows]

    def release_candidates(self, text, limit):
        expression = match_expression(text, False)
        if expression is None:
            return []
        rows = self._query(
            "SELECT %s FROM release_index JOIN releases r ON r.topic_id = release_index.rowid"
            " WHERE release_index MATCH ? AND r.seeders > 0 AND r.state != 2 ORDER BY rank LIMIT ?" % RELEASE_COLUMNS, (expression, limit))
        return [_release(row) for row in rows]

    def references(self, keys, max_age):
        found = {}
        oldest = time.time() - max_age
        for start in range(0, len(keys), REFERENCE_BATCH):
            batch = keys[start:start + REFERENCE_BATCH]
            rows = self._query("SELECT key, document, checked_at FROM reference WHERE key IN (%s)" % ",".join("?" * len(batch)), batch)
            found.update((key, json.loads(document)) for key, document, checked_at in rows if checked_at >= oldest)
        return found

    def save_references(self, documents):
        now = int(time.time())
        self._transaction(lambda connection: connection.executemany(
            "INSERT INTO reference(key, document, checked_at) VALUES (?, ?, ?)"
            " ON CONFLICT(key) DO UPDATE SET document = excluded.document, checked_at = excluded.checked_at",
            [(key, json.dumps(document, ensure_ascii=False, separators=(",", ":")), now) for key, document in documents.items()]))

    def save_artworks(self, urls):
        now = int(time.time())
        self._transaction(lambda connection: connection.executemany(
            "INSERT INTO artwork(key, url, checked_at) VALUES (?, ?, ?)"
            " ON CONFLICT(key) DO UPDATE SET url = excluded.url, checked_at = excluded.checked_at",
            [(key, url, now) for key, url in urls.items()]))

    def statistics(self):
        rows = self._query("SELECT state, COUNT(*), SUM(seeders > 0) FROM releases GROUP BY state")
        return {row[0]: (row[1], row[2] or 0) for row in rows}

    def artwork(self, key, retry_after):
        rows = self._query("SELECT url, checked_at FROM artwork WHERE key = ?", (key,))
        if not rows or (not rows[0][0] and rows[0][1] + retry_after < time.time()):
            return None
        return rows[0][0]

    def save_artwork(self, key, url):
        self._transaction(lambda connection: connection.execute(
            "INSERT INTO artwork(key, url, checked_at) VALUES (?, ?, ?)"
            " ON CONFLICT(key) DO UPDATE SET url = excluded.url, checked_at = excluded.checked_at",
            (key, url or "", int(time.time()))))

    def touch_cache(self, kind, key, size):
        self._transaction(lambda connection: connection.execute(
            "INSERT INTO cache(kind, key, size, used_at) VALUES (?, ?, ?, ?)"
            " ON CONFLICT(kind, key) DO UPDATE SET size = excluded.size, used_at = excluded.used_at",
            (kind, key, size, int(time.time()))))

    def forget_cache(self, kind, key):
        self._transaction(lambda connection: connection.execute("DELETE FROM cache WHERE kind = ? AND key = ?", (kind, key)))

    def cache_size(self, kind):
        return self._query("SELECT COALESCE(SUM(size), 0) FROM cache WHERE kind = ?", (kind,))[0][0]

    def cache_overflow(self, kind, budget):
        def work(connection):
            total = connection.execute("SELECT COALESCE(SUM(size), 0) FROM cache WHERE kind = ?", (kind,)).fetchone()[0]
            victims = []
            for key, size in connection.execute("SELECT key, size FROM cache WHERE kind = ? ORDER BY used_at", (kind,)):
                if total <= budget * 9 // 10:
                    break
                victims.append(key)
                total -= size
            connection.executemany("DELETE FROM cache WHERE kind = ? AND key = ?", [(kind, key) for key in victims])
            return victims
        return self._transaction(work)


class BlobCache:
    def __init__(self, store, directory, kind, budget):
        self._store = store
        self._directory = directory
        self._kind = kind
        self._budget = budget
        directory.mkdir(parents=True, exist_ok=True)

    def _path(self, key):
        return self._directory / key[:2] / key

    def read(self, key):
        try:
            data = self._path(key).read_bytes()
        except FileNotFoundError:
            self._store.forget_cache(self._kind, key)
            return None
        self._store.touch_cache(self._kind, key, len(data))
        return data

    def has_room(self, size):
        return self._store.cache_size(self._kind) + size <= self._budget

    def write(self, key, data):
        path = self._path(key)
        path.parent.mkdir(exist_ok=True)
        temporary = path.with_name(path.name + ".partial")
        temporary.write_bytes(data)
        os.replace(temporary, path)
        self._store.touch_cache(self._kind, key, len(data))
        for victim in self._store.cache_overflow(self._kind, self._budget):
            try:
                self._path(victim).unlink()
            except FileNotFoundError:
                pass
