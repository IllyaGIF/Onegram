import concurrent.futures
import hashlib
import io
import logging
import queue
import threading
import time

from PIL import Image

from . import rutracker
from .artwork import ArtworkError, Deezer, matching_key
from .naming import COMPILATION_ARTISTS, album_title
from .peers import PeerError, TrackerError, announce, compact_peers, fetch_file, fetch_metadata, ranked_peers
from .reference import Reference
from .store import STATE_PENDING, STATE_UNPLAYABLE
from .torrent import TorrentError, parse_info

FORUM_SYNC_INTERVAL = 6 * 3600
TITLE_SYNC_INTERVAL = 3600
SOURCE_RETRY_INTERVAL = 300
TRACKER_RETRY_INTERVAL = 60
CRAWL_TIMEOUT = 40
LIVE_TIMEOUT = 25
COVER_TIMEOUT = 30
CLAIM_BATCH = 200
CLAIM_LEASE = 3 * 3600
MAXIMUM_RETRY_DELAY = 14 * 24 * 3600
LIVE_CONCURRENCY = 6
LIVE_WAIT = 3
PEER_LIST_AGE = 120
PEER_LIST_CONCURRENCY = 4
COVER_RETRY_INTERVAL = 6 * 3600
MAXIMUM_COVER_SPAN = 8 * 1024 * 1024
COVER_SIDES = (160, 640)
MAXIMUM_COVER_PIXELS = 40 * 1000 * 1000
COVER_QUALITY = 85
RENAME_BATCH = 500
ARTWORK_RETRY_INTERVAL = 30 * 24 * 3600
RESOLVE_RETRY_INTERVAL = 600
FAILURE_MEMORY = 100000
SEARCH_RESOLVE_LIMIT = 8
SEARCH_RESOLVE_WAIT = 1.5
SEARCH_RESOLVERS = 8
COVER_WARMERS = 6
TORRENT_WORKERS = 12
REFERENCE_WORKERS = 4
TORRENT_WAIT = 3
BACKGROUND_QUEUE_LIMIT = 256
WARM_RELEASES = 10
WARM_TRACKS = 10
WARM_SIDE = 160

log = logging.getLogger("onegram_music.catalog")


class Unavailable(Exception):
    pass


class Busy(Exception):
    pass


def render_covers(data):
    Image.MAX_IMAGE_PIXELS = MAXIMUM_COVER_PIXELS
    try:
        with Image.open(io.BytesIO(data)) as source:
            source.load()
            image = source.convert("RGB")
    except (OSError, ValueError, Image.DecompressionBombError) as error:
        raise TorrentError("cover is not a usable image: %s" % error)
    renditions = {}
    for side in COVER_SIDES:
        copy = image.copy()
        copy.thumbnail((side, side), Image.LANCZOS)
        output = io.BytesIO()
        copy.save(output, "JPEG", quality=COVER_QUALITY, optimize=True, progressive=False)
        renditions[side] = output.getvalue()
    return renditions


class Catalog:
    def __init__(self, store, info_cache, cover_cache):
        self.store = store
        self._info_cache = info_cache
        self._cover_cache = cover_cache
        self._live = threading.BoundedSemaphore(LIVE_CONCURRENCY)
        self._peer_probes = threading.BoundedSemaphore(PEER_LIST_CONCURRENCY)
        self._peer_lists = {}
        self._announced = {}
        self._guard = threading.Lock()
        self._inflight = {}
        self._failures = {}
        self._background = set()
        self._resolvers = concurrent.futures.ThreadPoolExecutor(SEARCH_RESOLVERS, thread_name_prefix="search-resolve")
        self._warmers = concurrent.futures.ThreadPoolExecutor(COVER_WARMERS, thread_name_prefix="cover-warm")
        self._torrents = concurrent.futures.ThreadPoolExecutor(TORRENT_WORKERS, thread_name_prefix="cover-torrent")
        self._references = concurrent.futures.ThreadPoolExecutor(REFERENCE_WORKERS, thread_name_prefix="reference")
        self._torrent_jobs = {}
        self._deezer = Deezer()
        self.reference = Reference(store, self._deezer, self._reference_source)

    def close(self):
        self._resolvers.shutdown(wait=False, cancel_futures=True)
        self._warmers.shutdown(wait=False, cancel_futures=True)
        self._torrents.shutdown(wait=False, cancel_futures=True)
        self._references.shutdown(wait=False, cancel_futures=True)

    def _failed(self, key):
        with self._guard:
            return self._failures.get(key, 0) > time.monotonic()

    def _remember_failure(self, key, interval):
        with self._guard:
            now = time.monotonic()
            self._failures[key] = now + interval
            if len(self._failures) > FAILURE_MEMORY:
                self._failures = {name: until for name, until in self._failures.items() if until > now}

    def _claim_background(self, key):
        with self._guard:
            if key in self._background or len(self._background) >= BACKGROUND_QUEUE_LIMIT:
                return False
            self._background.add(key)
            return True

    def _finish_background(self, key):
        with self._guard:
            self._background.discard(key)

    def _submit(self, executor, key, work):
        if self._failed(key) or not self._claim_background(key):
            return None

        def task():
            try:
                return work()
            finally:
                self._finish_background(key)
        future = executor.submit(task)
        future.add_done_callback(self._report)
        return future

    @staticmethod
    def _report(future):
        if future.cancelled():
            return
        error = future.exception()
        if error is not None and not isinstance(error, (Busy, Unavailable)):
            log.error("background task failed", exc_info=error)

    def _within(self, key, work):
        with self._guard:
            future = self._torrent_jobs.get(key)
            started = future is None
            if started:
                if len(self._torrent_jobs) >= BACKGROUND_QUEUE_LIMIT:
                    raise Busy()
                future = self._torrent_jobs[key] = self._torrents.submit(work)
        if started:
            future.add_done_callback(lambda done: self._forget_torrent_job(key, done))
            future.add_done_callback(self._report)
        try:
            return future.result(timeout=TORRENT_WAIT)
        except concurrent.futures.TimeoutError:
            raise Unavailable()

    def _forget_torrent_job(self, key, future):
        with self._guard:
            if self._torrent_jobs.get(key) is future:
                del self._torrent_jobs[key]

    def _cover_info(self, release):
        info = self.cached_info(release.info_hash)
        if info is not None:
            return info
        if self._failed(("info", release.info_hash)):
            raise Unavailable()

        def work():
            try:
                return self.resolve(release.topic_id, release.info_hash, LIVE_TIMEOUT)
            except TrackerError as error:
                log.warning("cover metadata of %d is delayed: %s", release.topic_id, error)
                raise Busy()
            except (PeerError, TorrentError) as error:
                log.info("cover metadata of %d failed: %s", release.topic_id, error)
                raise Unavailable()
        return self._within(("info", release.info_hash), work)

    def _exclusive(self, key):
        with self._guard:
            lock = self._inflight.get(key)
            if lock is None:
                lock = self._inflight[key] = [threading.Lock(), 0]
            lock[1] += 1
        return lock

    def _release_exclusive(self, key, lock):
        with self._guard:
            lock[1] -= 1
            if not lock[1]:
                del self._inflight[key]

    def _locked(self, key, work):
        lock = self._exclusive(key)
        try:
            with lock[0]:
                return work()
        finally:
            self._release_exclusive(key, lock)

    def cached_info(self, info_hash):
        data = self._info_cache.read(info_hash.hex())
        if data is None:
            return None
        try:
            return parse_info(data, info_hash)
        except TorrentError:
            return None

    def _addresses(self, info_hash):
        def work():
            now = time.monotonic()
            with self._guard:
                known = self._announced.get(info_hash)
            if known is not None and known[0] > now:
                return known[1]
            addresses = announce(info_hash)
            now = time.monotonic()
            with self._guard:
                self._announced = {key: value for key, value in self._announced.items() if value[0] > now}
                self._announced[info_hash] = (now + PEER_LIST_AGE, addresses)
            return addresses
        return self._locked(("announce", info_hash), work)

    def resolve(self, topic_id, info_hash, timeout, requested=True):
        def work():
            info = self.cached_info(info_hash)
            if info is None:
                if self._failed(("info", info_hash)):
                    raise PeerError("metadata was unavailable moments ago")
                try:
                    data = fetch_metadata(info_hash, self._addresses(info_hash), timeout)
                except TrackerError:
                    raise
                except PeerError:
                    self._remember_failure(("info", info_hash), RESOLVE_RETRY_INTERVAL)
                    raise
                try:
                    info = parse_info(data, info_hash)
                except TorrentError:
                    self.store.mark_unplayable(topic_id, info_hash)
                    raise
                if requested or self._info_cache.has_room(len(data)):
                    self._info_cache.write(info_hash.hex(), data)
            self.store.store_contents(topic_id, info_hash, info)
            return info
        return self._locked(("info", info_hash), work)

    def _live_resolve(self, release):
        if self._failed(("info", release.info_hash)):
            raise Unavailable()
        if not self._live.acquire(timeout=LIVE_WAIT):
            raise Busy()
        try:
            return self.resolve(release.topic_id, release.info_hash, LIVE_TIMEOUT)
        except TrackerError as error:
            log.warning("live resolve of %d is delayed: %s", release.topic_id, error)
            raise Busy()
        except (PeerError, TorrentError) as error:
            log.info("live resolve of %d failed: %s", release.topic_id, error)
            raise Unavailable()
        finally:
            self._live.release()

    def peers(self, topic_id):
        release = self.store.release(topic_id)
        if release is None or release.state == STATE_UNPLAYABLE:
            raise Unavailable()
        info_hash = release.info_hash

        def work():
            now = time.monotonic()
            with self._guard:
                cached = self._peer_lists.get(info_hash)
            if cached is not None and cached[0] > now:
                return cached[1]
            try:
                addresses = self._addresses(info_hash)
            except TrackerError as error:
                log.warning("peer list of %d is delayed: %s", topic_id, error)
                raise Busy()
            except PeerError as error:
                log.info("peer list of %d failed: %s", topic_id, error)
                raise Unavailable()
            if not self._peer_probes.acquire(timeout=LIVE_WAIT):
                raise Busy()
            try:
                data = compact_peers(ranked_peers(addresses))
            finally:
                self._peer_probes.release()
            now = time.monotonic()
            with self._guard:
                self._peer_lists = {key: value for key, value in self._peer_lists.items() if value[0] > now}
                self._peer_lists[info_hash] = (now + PEER_LIST_AGE, data)
            return data
        return self._locked(("peers", info_hash), work)

    def _reference_source(self, release):
        try:
            self._live_resolve(release)
        except (Busy, Unavailable):
            return None
        resolved = self.store.release(release.topic_id)
        return resolved if resolved is not None and resolved.state != STATE_UNPLAYABLE and resolved.state != STATE_PENDING else None

    def reference_art(self, kind, identifier, side):
        if side not in COVER_SIDES:
            raise Unavailable()
        field = "cover_xl" if kind == "album" else "picture_xl"
        data = self._artwork("deezer-%s:%d" % (kind, identifier), side,
                             lambda: Deezer.image_url(self._deezer.entity("%s/%d" % (kind, identifier)), field))
        if data is None:
            raise Unavailable()
        return data

    def search_reference(self, query):
        return self._references.submit(self.reference.search, query)

    def search(self, query, limit):
        releases = self.store.search_releases(query, limit)
        pending = [future for future in (self._submit(self._resolvers, ("info", release.info_hash), self._resolver_for(release))
                                         for release in releases[:SEARCH_RESOLVE_LIMIT] if release.state == STATE_PENDING)
                   if future is not None]
        if pending:
            done, _ = concurrent.futures.wait(pending, timeout=SEARCH_RESOLVE_WAIT)
            if any(future.result() for future in done):
                releases = self.store.search_releases(query, limit)
        with self._guard:
            resolving = any(release.state == STATE_PENDING and ("info", release.info_hash) in self._background
                            for release in releases[:SEARCH_RESOLVE_LIMIT])
        for release in releases[:WARM_RELEASES]:
            self._submit(self._warmers, ("warm", release.topic_id), self._warmer(lambda release=release: self.cover(release.topic_id, WARM_SIDE)))
        return releases, resolving

    def search_tracks(self, query, limit):
        tracks = self.store.search_tracks(query, limit)
        for track in tracks[:WARM_TRACKS]:
            self._submit(self._warmers, ("warm", track.release.topic_id, track.file_index),
                         self._warmer(lambda track=track: self.track_cover(track.release.topic_id, track.file_index, WARM_SIDE)))
        return tracks

    def _resolver_for(self, release):
        def work():
            try:
                self.resolve(release.topic_id, release.info_hash, LIVE_TIMEOUT)
            except (PeerError, TorrentError) as error:
                log.info("search resolve of %d failed: %s", release.topic_id, error)
                return False
            return True
        return work

    @staticmethod
    def _warmer(cover):
        def work():
            try:
                cover()
            except (Busy, Unavailable):
                return False
            return True
        return work

    def release(self, topic_id):
        release = self.store.release(topic_id)
        if release is None or release.state == STATE_UNPLAYABLE:
            raise Unavailable()
        if release.state == STATE_PENDING:
            self._live_resolve(release)
            release = self.store.release(topic_id)
            if release is None or release.state == STATE_UNPLAYABLE:
                raise Unavailable()
        return release, self.store.tracks(release)

    def info(self, topic_id):
        release = self.store.release(topic_id)
        if release is None or release.state == STATE_UNPLAYABLE:
            raise Unavailable()
        data = self._info_cache.read(release.info_hash.hex())
        if data is None:
            self._live_resolve(release)
            data = self._info_cache.read(release.info_hash.hex())
        if data is None:
            raise Unavailable()
        return data

    def cover(self, topic_id, side):
        release = self.store.release(topic_id)
        if release is None or side not in COVER_SIDES:
            raise Unavailable()
        name = release.display_name
        artist = None if name.compilation else name.artist or (name.album if name.artist is None else None)
        album_cover = name.artist is not None and name.album is not None and not name.collection and not name.compilation
        sources = []
        if album_cover:
            sources.append(lambda: self._album_artwork(name.artist, name.album, side))
        if artist is not None and not album_cover:
            sources.append(lambda: self._artist_artwork(artist, side))
        if release.cover_file is not None:
            sources.append(lambda: self._torrent_cover(release, release.cover_file, side))
        if artist is not None and album_cover:
            sources.append(lambda: self._artist_artwork(artist, side))
        return self._first_cover(sources)

    def track_cover(self, topic_id, file_index, side):
        release = self.store.release(topic_id)
        if release is None or side not in COVER_SIDES:
            raise Unavailable()
        track = self.store.track(release, file_index)
        if track is None:
            raise Unavailable()
        performer = track.credited_performer
        performer = performer if performer and performer.casefold() not in COMPILATION_ARTISTS else None
        album = album_title(track.album, performer) if track.album else None
        name = release.display_name
        release_album = name.artist is not None and name.album is not None and not name.collection and not name.compilation
        sources = []
        if performer is not None and album is not None:
            sources.append(lambda: self._album_artwork(performer, album, side))
        elif track.album is None and release_album:
            sources.append(lambda: self._album_artwork(name.artist, name.album, side))
        if performer is not None:
            sources.append(lambda: self._track_artwork(performer, track.title, side))
        if track.album is not None:
            sources.append(lambda: self._folder_cover(release, file_index, side))
        elif release_album and release.cover_file is not None:
            sources.append(lambda: self._torrent_cover(release, release.cover_file, side))
        sources.append(lambda: self.cover(topic_id, side))
        return self._first_cover(sources)

    @staticmethod
    def _first_cover(sources):
        busy = False
        for source in sources:
            try:
                data = source()
            except Busy:
                busy = True
                continue
            except Unavailable:
                continue
            if data is not None:
                return data
        if busy:
            raise Busy()
        raise Unavailable()

    def _folder_cover(self, release, file_index, side):
        info = self._cover_info(release)
        if file_index >= len(info.files):
            raise Unavailable()
        image = info.folder_cover(info.files[file_index])
        if image is None:
            raise Unavailable()
        return self._torrent_cover(release, image.index, side)

    def _track_artwork(self, artist, title, side):
        key = "track:%s:%s" % (matching_key(artist), matching_key(title))
        return self._artwork(key, side, lambda: self._deezer.track_cover(artist, title))

    def _album_artwork(self, artist, album, side):
        key = "album:%s:%s" % (matching_key(artist), matching_key(album))
        return self._artwork(key, side, lambda: self._deezer.album_cover(artist, album))

    def _artist_artwork(self, artist, side):
        return self._artwork("artist:%s" % matching_key(artist), side, lambda: self._deezer.artist_picture(artist))

    def _artwork(self, key, side, lookup):
        def work():
            url = self.store.artwork(key, ARTWORK_RETRY_INTERVAL)
            if url is None:
                try:
                    url = lookup()
                except ArtworkError as error:
                    log.info("artwork lookup %s failed: %s", key, error)
                    return None
                self.store.save_artwork(key, url)
            if not url:
                return None
            image_key = "art-%s" % hashlib.sha1(url.encode("utf-8")).hexdigest()
            data = self._cover_cache.read("%s-%d" % (image_key, side))
            if data is not None:
                return data
            try:
                renditions = render_covers(self._deezer.image(url))
            except (ArtworkError, TorrentError) as error:
                log.info("artwork image %s failed: %s", url, error)
                return None
            for size, rendition in renditions.items():
                self._cover_cache.write("%s-%d" % (image_key, size), rendition)
            return renditions[side]
        return self._locked(("artwork", key), work)

    def _torrent_cover(self, release, cover_file, side):
        key = "%s-%d" % (release.info_hash.hex(), cover_file)
        data = self._cover_cache.read("%s-%d" % (key, side))
        if data is not None:
            return data
        if self._failed(("cover", key)):
            raise Unavailable()
        return self._within(("cover", key), lambda: self._fetch_cover(release, cover_file, key))[side]

    def _fetch_cover(self, release, cover_file, key):
        cached = {side: self._cover_cache.read("%s-%d" % (key, side)) for side in COVER_SIDES}
        if all(data is not None for data in cached.values()):
            return cached
        try:
            info = self.cached_info(release.info_hash) or self.resolve(release.topic_id, release.info_hash, LIVE_TIMEOUT)
            file = info.files[cover_file]
            first, last = info.piece_range(file)
            if (last - first + 1) * info.piece_length > MAXIMUM_COVER_SPAN:
                raise TorrentError("cover spans too much data")
            renditions = render_covers(fetch_file(info, file, self._addresses(release.info_hash), COVER_TIMEOUT))
        except TrackerError as error:
            log.warning("cover of %d is delayed: %s", release.topic_id, error)
            raise Busy()
        except (PeerError, TorrentError, IndexError) as error:
            log.info("cover of %d failed: %s", release.topic_id, error)
            self._remember_failure(("cover", key), COVER_RETRY_INTERVAL)
            raise Unavailable()
        for side, data in renditions.items():
            self._cover_cache.write("%s-%d" % (key, side), data)
        return renditions


class Crawler:
    def __init__(self, catalog, workers, stop):
        self._catalog = catalog
        self._store = catalog.store
        self._workers = workers
        self._stop = stop
        self._queue = queue.Queue()
        self._claiming = threading.Lock()

    def threads(self):
        threads = [threading.Thread(target=self._sync_forums, name="forums", daemon=True),
                   threading.Thread(target=self._sync_titles, name="titles", daemon=True)]
        if not self._store.schema_current():
            threads.append(threading.Thread(target=self._rename_tracks, name="track-names", daemon=True))
        threads += [threading.Thread(target=self._resolve_pending, name="metadata-%d" % index, daemon=True) for index in range(self._workers)]
        return threads

    def _sync_forums(self):
        while not self._stop.is_set():
            try:
                forums = rutracker.music_forums()
            except rutracker.SourceError as error:
                log.warning("forum tree failed: %s", error)
                self._stop.wait(SOURCE_RETRY_INTERVAL)
                continue
            self._store.replace_forums(forums)
            total = 0
            for forum in forums:
                if self._stop.is_set():
                    return
                try:
                    listings = rutracker.forum_listings(forum.id)
                except rutracker.SourceError as error:
                    log.warning("listings of forum %d failed: %s", forum.id, error)
                    continue
                self._store.apply_listings(forum.id, listings, int(time.time()))
                total += len(listings)
            log.info("synced %d forums with %d releases; states %s", len(forums), total, self._store.statistics())
            self._stop.wait(FORUM_SYNC_INTERVAL)

    def _sync_titles(self):
        while not self._stop.is_set():
            forum_ids = self._store.forum_ids()
            if not forum_ids:
                self._stop.wait(SOURCE_RETRY_INTERVAL)
                continue
            changed = 0
            for forum_id in forum_ids:
                if self._stop.is_set():
                    return
                try:
                    changed += self._store.apply_titles(rutracker.forum_titles(forum_id))
                except rutracker.SourceError as error:
                    log.warning("titles of forum %d failed: %s", forum_id, error)
            log.info("titles updated for %d releases", changed)
            self._stop.wait(TITLE_SYNC_INTERVAL)

    def _rename_tracks(self):
        cursor = 0
        renamed = 0
        uncached = 0
        while not self._stop.is_set():
            batch = self._store.playable_after(cursor, RENAME_BATCH)
            if not batch:
                self._store.mark_schema_current()
                log.info("track names rebuilt for %d releases, %d keep their names until metadata is fetched again", renamed, uncached)
                return
            for topic_id, info_hash in batch:
                if self._stop.is_set():
                    return
                cursor = topic_id
                info = self._catalog.cached_info(info_hash)
                if info is None:
                    uncached += 1
                elif self._store.store_contents(topic_id, info_hash, info):
                    renamed += 1

    def _next(self):
        with self._claiming:
            if self._queue.empty():
                for item in self._store.claim_pending(CLAIM_BATCH, CLAIM_LEASE):
                    self._queue.put(item)
        try:
            return self._queue.get_nowait()
        except queue.Empty:
            return None

    def _resolve_pending(self):
        while not self._stop.is_set():
            item = self._next()
            if item is None:
                self._stop.wait(60)
                continue
            topic_id, info_hash = item
            try:
                self._catalog.resolve(topic_id, info_hash, CRAWL_TIMEOUT, requested=False)
            except TorrentError as error:
                log.info("release %d is unusable: %s", topic_id, error)
            except TrackerError as error:
                log.warning("release %d waits for the trackers: %s", topic_id, error)
                self._stop.wait(TRACKER_RETRY_INTERVAL)
            except PeerError:
                self._store.postpone(topic_id, info_hash, MAXIMUM_RETRY_DELAY)
            except Exception:
                log.exception("release %d crashed the resolver", topic_id)
                self._store.postpone(topic_id, info_hash, MAXIMUM_RETRY_DELAY)
