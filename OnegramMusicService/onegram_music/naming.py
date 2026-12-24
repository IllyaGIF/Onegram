import re
from dataclasses import dataclass

SEPARATOR = re.compile(r"\s+[-–—]\s+")
SPACES = re.compile(r"\s+")
TRACK_NUMBERS = (
    re.compile(r"^[\[(]\d{1,3}[\])]\s*"),
    re.compile(r"^[1-9]\d?[-.]\d{2,3}(?:\s*[-.)])?\s+"),
    re.compile(r"^\d{1,3}\s*[.)](?!\d)\s*"),
    re.compile(r"^\d{1,3}\s+[-–—]\s*"),
    re.compile(r"^\d{1,3}-(?=[^\W\d])"),
    re.compile(r"^0\d{1,2}\s+"),
    re.compile(r"^0\d{1,2}[-_.](?=\S)"),
)
FOLDER_NUMBER = re.compile(r"^(\d{1,3})(?:\s+|_\s*)(?=\w)")
SCENE_NAME = re.compile(r"^(?:\d{1,3}-)?([^\s\d-][^\s-]*)-([^\s]+)$")
SPLIT_SHARE = 0.6
SCENE_GROUP = re.compile(r"-[a-z0-9]{2,5}$")
DISC_FOLDER = re.compile(r"^(?:cd|disc|disk|диск)\s*[-_.]?\s*\d{1,2}\b", re.IGNORECASE)
YEAR = re.compile(r"^[\[(]?(?:19|20)\d{2}[\])]?$")
TRAILING_TAGS = re.compile(r"\s*[\[(][^\[\]()]*[\])]\s*$")
ANY_YEAR = re.compile(r"(?<!\d)(19[0-9]{2}|20[0-9]{2})(?!\d)")
LEADING_GROUPS = re.compile(r"^(?:\s*[\[({][^\])}]*[\])}])+\s*")
BRACKET_GROUP = re.compile(r"\s*(\[[^\[\]]*\]|\{[^{}]*\}|\([^()]*\))")
RELEASE_TAG = re.compile(
    r"(?<![^\W_])(?:flac|mp3|aac|alac|ape|wav|dsd|wv|lossless|\d+\s*-?\s*bit|\d+(?:[.,]\d+)?\s*khz|\d+\s*kbps|hi-?res|web(?:-?dl|rip)?|"
    r"cd(?:-?rip|-?flac)?|lp|vinyl|atmos|japan(?:ese)?|press(?:ing)?|cue|image|tracks|mono|stereo|remaster(?:ed)?|scans?|"
    r"cbr|vbr|abr|японские издания|издание)(?![^\W_])", re.IGNORECASE)
CATALOG_NUMBER = re.compile(r"[A-Za-z]{2,}[\s.-]?\d{2,}")
COLLECTION = re.compile(r"(?<![^\W_])(?:discography|discograf[ií]a|diskografi[ea]|дискография|lps|коллекция|collection|anthology|антология|избранное|albums?|альбомы|каталог|catalog(?:ue)?)(?![^\W_])",
                        re.IGNORECASE)
SAMPLE_RATES = r"(44[.,]1|48|88[.,]2|96|176[.,]4|192|352[.,]8|384)"
QUALITY_PATTERNS = (
    (re.compile(r"(?<![\d.,])(16|24|32)\s*-?\s*(?:bits?|b|бит)\W{0,3}" + SAMPLE_RATES + r"(?![\d.,])", re.IGNORECASE), "{0}/{1}"),
    (re.compile(r"(?<![\d.,])(16|24|32)\s*[/_]\s*" + SAMPLE_RATES + r"(?![\d.,])"), "{0}/{1}"),
    (re.compile(r"(?<![\d.,])" + SAMPLE_RATES + r"\s*(?:khz|кгц)\W{0,3}(16|24|32)\s*-?\s*(?:bits?|бит)", re.IGNORECASE), "{1}/{0}"),
    (re.compile(r"(?<![\w.])(DSD)\s*(64|128|256|512)(?!\d)", re.IGNORECASE), "DSD{1}"),
    (re.compile(r"(?<![\d.,])(320|256|224|192|160|128)\s*(?:kbps|kbit|кбит)", re.IGNORECASE), "{0} kbps"),
)
FORUM_SOURCES = (("(hi-res)", "hires"), ("(оцифровки)", "digitization"), ("(lossless)", "lossless"), ("(lossy)", "lossy"))
DOMINANT_SHARE = 0.6
COMPILATION_ARTISTS = {"va", "v.a.", "v/a", "vv.aa.", "various", "various artists", "сборник", "разные исполнители"}


@dataclass(frozen=True)
class ReleaseName:
    artist: object
    album: object
    year: object
    collection: bool

    @property
    def compilation(self):
        return self.artist is not None and self.artist.casefold() in COMPILATION_ARTISTS


@dataclass(frozen=True)
class TrackName:
    title: str
    performer: object
    album: object


def _readable(text):
    if "_" in text and " " not in text:
        text = text.replace("_", " ")
    return SPACES.sub(" ", text).strip()


def _without_number(text):
    for pattern in TRACK_NUMBERS:
        stripped = pattern.sub("", text, count=1)
        if stripped != text:
            return stripped if stripped.strip() else text
    return text


def _stem(name):
    stem, dot, extension = name.rpartition(".")
    return stem if dot and stem else name


def release_artist(title):
    if not title:
        return None
    segments = [segment for segment in SEPARATOR.split(_readable(title)) if not YEAR.match(segment)]
    if len(segments) < 2:
        return None
    artist = segments[0]
    while True:
        trimmed = TRAILING_TAGS.sub("", artist)
        if trimmed == artist:
            break
        artist = trimmed
    return artist or None


def _technical(group):
    inner = group.strip()[1:-1]
    return (inner.strip() == "" or group.lstrip()[0] in "[{" or ANY_YEAR.search(inner) or RELEASE_TAG.search(inner) or CATALOG_NUMBER.search(inner)
            or release_quality([inner]) is not None)


def _without_technical_groups(text):
    return SPACES.sub(" ", BRACKET_GROUP.sub(lambda match: " " if _technical(match.group(1)) else " " + match.group(1), text)).strip()


def _clean_segment(text):
    for pattern, _ in QUALITY_PATTERNS:
        text = pattern.sub(" ", text)
    words = text.split()
    while words and (not words[-1].strip(",.") or ANY_YEAR.fullmatch(words[-1].strip(",.")) or RELEASE_TAG.fullmatch(words[-1].strip(",."))):
        words.pop()
    return " ".join(words).strip(" ,.-–—") or None


def release_name(title):
    readable = LEADING_GROUPS.sub("", _readable(title or ""))
    text = _without_technical_groups(readable)
    segments = [segment for segment in SEPARATOR.split(text) if segment]
    years = [segment for segment in segments if YEAR.match(segment)]
    found = ANY_YEAR.findall(readable)
    year = ANY_YEAR.search(years[0]).group(1) if years else (min(found) if found else None)
    parts = [_clean_segment(segment) for segment in segments if not YEAR.match(segment)]
    parts = [part for part in parts if part]
    if not parts:
        return ReleaseName(None, None, year, False)
    if len(parts) == 1:
        return ReleaseName(None, parts[0], year, bool(COLLECTION.search(parts[0])))
    album = " - ".join(parts[1:])
    return ReleaseName(parts[0], album, year, bool(COLLECTION.search(album)))


def album_title(folder, performer):
    name = release_name(folder)
    if name.album is None:
        return None
    if name.artist is None or _same(name.artist, performer):
        title = name.album
    else:
        title = "%s - %s" % (name.artist, name.album)
    return None if COLLECTION.search(title) else title


def _same(left, right):
    return left is not None and right is not None and left.casefold() == right.casefold()


def _album(folders, performer):
    for folder in reversed(folders):
        name = _readable(folder)
        if not name or DISC_FOLDER.match(name):
            continue
        segments = SEPARATOR.split(name)
        if len(segments) > 1 and _same(segments[0], performer):
            name = " - ".join(segments[1:])
        return name
    return None


def release_quality(texts):
    for text in texts:
        if not text:
            continue
        for pattern, form in QUALITY_PATTERNS:
            match = pattern.search(text)
            if match:
                return form.format(*(group.replace(",", ".") if group[0].isdigit() else group.upper() for group in match.groups()))
    return None


def forum_source(forum_title):
    lowered = (forum_title or "").casefold()
    for marker, source in FORUM_SOURCES:
        if lowered.endswith(marker):
            return source
    return None


def dominant_performer(names):
    counts = {}
    for name in names:
        if name.performer and name.performer.casefold() not in COMPILATION_ARTISTS:
            key = name.performer.casefold()
            performer, count = counts.get(key, (name.performer, 0))
            counts[key] = (performer, count + 1)
    if not counts:
        return None
    performer, count = max(counts.values(), key=lambda item: item[1])
    return performer if count >= DOMINANT_SHARE * len(names) else None


def _numbered(stems):
    numbers = [FOLDER_NUMBER.match(stem) for stem in stems]
    if len(stems) < 2 or not all(numbers):
        return False
    values = [int(number.group(1)) for number in numbers]
    return len(set(values)) == len(values) and max(values) <= 2 * len(values)


def _root_artist(files, release_title):
    name = release_name(release_title)
    root = _clean_segment(COLLECTION.sub(" ", name.album)) if name.artist is None and name.album else None
    if root is None or any(word.casefold() in COMPILATION_ARTISTS for word in re.split(r"[\s._]+", root)):
        return None
    albums = set()
    for file in files:
        folder = next((part for part in file.path[:-1] if not DISC_FOLDER.match(_readable(part))), None)
        if folder is None:
            return None
        album = release_name(folder)
        if album.year is None or album.album is None or (album.artist is not None and not _same(album.artist, root)):
            return None
        key = album.album.casefold()
        if key != root.casefold() and root.casefold() in key:
            return None
        albums.add(key)
    return root if len(albums) > 1 or (albums and root.casefold() not in albums) else None


def _scene_words(text):
    words = text.replace("_", " ").split()
    if any(character.isupper() for character in text):
        return " ".join(words)
    return " ".join(word[:1].upper() + word[1:] for word in words)


def _scene_folders(files):
    folders = {}
    for file in files:
        folders.setdefault(file.path[:-1], []).append(_stem(file.path[-1]))
    return {folder for folder, members in folders.items()
            if all(SCENE_NAME.match(stem) for stem in members) and sum("_" in stem for stem in members) >= SPLIT_SHARE * len(members)}


def track_names(files, release_title):
    artist = release_artist(release_title) or _root_artist(files, release_title)
    if artist is not None and artist.casefold() in COMPILATION_ARTISTS:
        artist = None
    scene = _scene_folders(files)
    readable = [_readable(_stem(file.path[-1])) for file in files]
    folders = {}
    for file, stem in zip(files, readable):
        folders.setdefault(file.path[:-1], []).append(stem)
    numbered = {folder for folder, members in folders.items() if _numbered(members)}
    stems = [FOLDER_NUMBER.sub("", stem, count=1) if file.path[:-1] in numbered else _without_number(stem)
             for file, stem in zip(files, readable)]
    folders = {}
    for file, stem in zip(files, stems):
        folders.setdefault(file.path[:-1], []).append(stem)
    share = 1 if artist is not None else SPLIT_SHARE
    split = {folder: sum(bool(SEPARATOR.search(stem)) for stem in members) >= share * len(members) for folder, members in folders.items()}
    names = []
    for file, stem in zip(files, stems):
        folder = file.path[:-1]
        performer = artist
        title = stem
        if folder in scene:
            performer, title = SCENE_NAME.match(_stem(file.path[-1])).groups()
            title = (SCENE_GROUP.sub("", title) if "-" in title else title).lstrip("-")
            performer, title = _scene_words(performer), _scene_words(title)
            if performer.casefold() in COMPILATION_ARTISTS:
                performer = artist
            names.append(TrackName(title, performer, _album(folder, performer)))
            continue
        if split[folder] and SEPARATOR.search(stem):
            left, right = SEPARATOR.split(stem, maxsplit=1)
            right = _without_number(right)
            if left and right:
                performer, title = left, right
        names.append(TrackName(title, performer, _album(folder, performer or artist)))
    return names
