import json
import re
import urllib.error
import urllib.request
import xml.etree.ElementTree as ElementTree
from dataclasses import dataclass

API = "https://api.rutracker.cc/v1/"
FEED = "https://feed.rutracker.cc/atom/f/%d.atom"
MUSIC_CATEGORIES = frozenset((8, 22, 23, 31, 35, 37))
ATOM = "{http://www.w3.org/2005/Atom}"
TOPIC_LINK = re.compile(r"viewtopic\.php\?t=(\d+)$")
TITLE_MARKERS = re.compile(r"^(?:\s*\[(?:Обновлено|Updated|Обновлён|Обновлена)\]\s*)+", re.IGNORECASE)
REQUEST_TIMEOUT = 60
RESPONSE_LIMIT = 64 * 1024 * 1024


class SourceError(Exception):
    pass


@dataclass(frozen=True)
class Forum:
    id: int
    title: str
    category: str


@dataclass(frozen=True)
class Listing:
    topic_id: int
    status: int
    seeders: int
    leechers: int
    registered: int
    size: int
    info_hash: bytes


def _get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "OnegramMusic/1"})
    try:
        with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT) as response:
            data = response.read(RESPONSE_LIMIT + 1)
    except (OSError, urllib.error.URLError) as error:
        raise SourceError("%s: %s" % (url, error))
    if len(data) > RESPONSE_LIMIT:
        raise SourceError("%s: response is too large" % url)
    return data


def _document(path):
    try:
        document = json.loads(_get(API + path).decode("utf-8"))
    except ValueError as error:
        raise SourceError("%s: %s" % (path, error))
    if not isinstance(document, dict) or "error" in document or not isinstance(document.get("result"), dict):
        raise SourceError("%s: %s" % (path, document.get("error") if isinstance(document, dict) else "malformed answer"))
    return document["result"]


def music_forums():
    tree = _document("static/cat_forum_tree")
    sizes = _document("static/forum_size")
    categories, names, layout = tree.get("c", {}), tree.get("f", {}), tree.get("tree", {})
    forums = []
    for category in MUSIC_CATEGORIES:
        for parent, children in layout.get(str(category), {}).items():
            for forum in [parent] + list(children):
                title = names.get(str(forum))
                size = sizes.get(str(forum))
                if title and isinstance(size, list) and size and isinstance(size[0], int) and size[0] > 0:
                    forums.append(Forum(int(forum), title, categories.get(str(category), "")))
    return forums


def forum_listings(forum_id):
    result = _document("static/pvc/f/%d" % forum_id)
    listings = []
    for topic, row in result.items():
        if not isinstance(row, list) or len(row) < 10:
            continue
        status, seeders, registered, size, info_hash, leechers = row[0], row[1], row[2], row[3], row[7], row[9]
        try:
            digest = bytes.fromhex(info_hash)
            listing = Listing(int(topic), int(status), int(seeders), int(leechers), int(registered), int(size), digest)
        except (TypeError, ValueError):
            continue
        if len(digest) == 20 and listing.size > 0:
            listings.append(listing)
    return listings


def clean_title(title):
    return TITLE_MARKERS.sub("", " ".join(title.split()))


def forum_titles(forum_id):
    try:
        root = ElementTree.fromstring(_get(FEED % forum_id))
    except ElementTree.ParseError as error:
        raise SourceError("feed %d: %s" % (forum_id, error))
    titles = {}
    for entry in root.iter(ATOM + "entry"):
        title = entry.findtext(ATOM + "title") or ""
        for link in entry.iter(ATOM + "link"):
            match = TOPIC_LINK.search(link.get("href", ""))
            if match and title.strip():
                titles[int(match.group(1))] = clean_title(title)
    return titles
