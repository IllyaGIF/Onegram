import calendar
import re
import threading
import time

from onegram import jcollections, jvm
from onegram.emulation.java_lang_core import Cloneable, String
from onegram.jvm import JavaObject, java_class, java_interface

MAX_AGE_UNSPECIFIED = -1
_TSPECIALS = ',; '
_RESERVED = frozenset(('comment', 'commenturl', 'discard', 'domain', 'expires', 'httponly', 'max-age', 'path', 'port', 'secure', 'version'))
_DAYS = ('monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday')
_MONTHS = ('january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december')
_DAY = r'(?P<weekday>[A-Za-z]+)'
_COOKIE_FORMATS = (
    (re.compile(_DAY + r', (?P<day>\d{1,2})-(?P<month>[A-Za-z]+)-(?P<year>\d{4,}) (?P<hour>\d{1,2}):(?P<minute>\d{1,2}):(?P<second>\d{1,2}) GMT$'), True, False),
    (re.compile(_DAY + r', (?P<day>\d{1,2}) (?P<month>[A-Za-z]+) (?P<year>\d{4,}) (?P<hour>\d{1,2}):(?P<minute>\d{1,2}):(?P<second>\d{1,2}) GMT$'), True, False),
    (re.compile(_DAY + r' (?P<month>[A-Za-z]+) (?P<day>\d{1,2}) (?P<year>\d{4,}) (?P<hour>\d{1,2}):(?P<minute>\d{1,2}):(?P<second>\d{1,2}) GMT(?P<zone>[+-]\d{4})$'), True, True),
    (re.compile(_DAY + r', (?P<day>\d{1,2})-(?P<month>[A-Za-z]+)-(?P<year>\d{1,2}) (?P<hour>\d{1,2}):(?P<minute>\d{1,2}):(?P<second>\d{1,2}) GMT$'), False, False),
    (re.compile(_DAY + r', (?P<day>\d{1,2}) (?P<month>[A-Za-z]+) (?P<year>\d{1,2}) (?P<hour>\d{1,2}):(?P<minute>\d{1,2}):(?P<second>\d{1,2}) GMT$'), False, False),
    (re.compile(_DAY + r' (?P<month>[A-Za-z]+) (?P<day>\d{1,2}) (?P<year>\d{1,2}) (?P<hour>\d{1,2}):(?P<minute>\d{1,2}):(?P<second>\d{1,2}) GMT(?P<zone>[+-]\d{4})$'), False, True),
)


def _exc(name, message=None):
    return jcollections._exc(name, message)


_IllegalArgument = jvm.require_class('java.lang.IllegalArgumentException')._python_class


def _now():
    return int(time.time() * 1000)


def _name_index(text, names):
    lowered = text.lower()
    for index, name in enumerate(names):
        if lowered == name or lowered == name[:3]:
            return index
    return None


def _cookie_date_millis(text):
    for pattern, four_digit, zoned in _COOKIE_FORMATS:
        match = pattern.match(text)
        if match is None:
            continue
        weekday = _name_index(match.group('weekday'), _DAYS)
        month = _name_index(match.group('month'), _MONTHS)
        if weekday is None or month is None:
            continue
        year = int(match.group('year'))
        if not four_digit:
            year %= 100
            year += 2000 if year < 70 else 1900
        day, hour, minute, second = (int(match.group(name)) for name in ('day', 'hour', 'minute', 'second'))
        if not (1 <= day <= calendar.monthrange(year, month + 1)[1]) or hour > 23 or minute > 59 or second > 59:
            continue
        if four_digit and calendar.weekday(year, month + 1, day) != weekday:
            continue
        offset = 0
        if zoned:
            zone = match.group('zone')
            offset = (int(zone[1:3]) * 60 + int(zone[3:5])) * (1 if zone[0] == '+' else -1)
            if int(zone[3:5]) > 59:
                continue
        return (calendar.timegm((year, month + 1, day, hour, minute, second)) - offset * 60) * 1000
    return None


def _strip_quotes(text):
    if text is not None and len(text) > 2 and ((text[0] == '"' and text[-1] == '"') or (text[0] == "'" and text[-1] == "'")):
        return text[1:-1]
    return text


def _is_token(text):
    return all(not (character < ' ' or character >= '\x7f' or character in _TSPECIALS) for character in text)


def _equals_ignore_case(left, right):
    if left is right:
        return True
    if left is None or right is None:
        return False
    return left.lower() == right.lower()


def _qualified(text, first):
    dot = text.find('.', first + 1)
    return dot != -1 and dot < len(text) - 1


@java_class('java.net.HttpCookie')
class HttpCookie(Cloneable):
    def __init__(self, name, value, header=None):
        name = name.strip() if name is not None else name
        if name is None:
            raise _exc('java.lang.NullPointerException')
        if not name or not _is_token(name) or name[0] == '$' or name.lower() in _RESERVED:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal cookie name')
        self._name = name
        self._value = value
        self._comment = None
        self._comment_url = None
        self._discard = False
        self._domain = None
        self._max_age = MAX_AGE_UNSPECIFIED
        self._path = None
        self._portlist = None
        self._secure = False
        self._http_only = False
        self._version = 1
        self._created = _now()
        self._header = header

    @staticmethod
    def parse(header):
        return jcollections.ArrayList(_parse(header, False))

    def hasExpired(self):
        if self._max_age == 0:
            return True
        if self._max_age < 0:
            return False
        return (_now() - self._created) // 1000 > self._max_age

    def setComment(self, value):
        self._comment = value

    def getComment(self):
        return self._comment

    def setCommentURL(self, value):
        self._comment_url = value

    def getCommentURL(self):
        return self._comment_url

    def setDiscard(self, value):
        self._discard = bool(value)

    def getDiscard(self):
        return self._discard

    def setPortlist(self, value):
        self._portlist = value

    def getPortlist(self):
        return self._portlist

    def setDomain(self, value):
        self._domain = value.lower() if value is not None else None

    def getDomain(self):
        return self._domain

    def setMaxAge(self, value):
        self._max_age = int(value)

    def getMaxAge(self):
        return self._max_age

    def setPath(self, value):
        self._path = value

    def getPath(self):
        return self._path

    def setSecure(self, value):
        self._secure = bool(value)

    def getSecure(self):
        return self._secure

    def getName(self):
        return self._name

    def setValue(self, value):
        self._value = value

    def getValue(self):
        return self._value

    def getVersion(self):
        return self._version

    def setVersion(self, value):
        if int(value) not in (0, 1):
            raise _exc('java.lang.IllegalArgumentException', 'cookie version should be 0 or 1')
        self._version = int(value)

    def isHttpOnly(self):
        return self._http_only

    def setHttpOnly(self, value):
        self._http_only = bool(value)

    @staticmethod
    def domainMatches(domain, host):
        if domain is None or host is None:
            return False
        local = domain.lower() == '.local'
        embedded = domain.find('.')
        if embedded == 0:
            embedded = domain.find('.', 1)
        if not local and (embedded == -1 or embedded == len(domain) - 1):
            return False
        if host.find('.') == -1 and (local or domain.lower() == (host + '.local').lower()):
            return True
        difference = len(host) - len(domain)
        if difference == 0:
            return host.lower() == domain.lower()
        if difference > 0:
            suffix = host[difference:]
            return suffix.lower() == domain.lower() and ((domain.startswith('.') and _qualified(domain, 1)) or local)
        if difference == -1:
            return domain[0] == '.' and host.lower() == domain[1:].lower()
        return False

    def toString(self):
        if self._version > 0:
            text = '%s="%s"' % (self._name, jcollections.jstr(self._value))
            if self._path is not None:
                text += ';$Path="%s"' % self._path
            if self._domain is not None:
                text += ';$Domain="%s"' % self._domain
            if self._portlist is not None:
                text += ';$Port="%s"' % self._portlist
            return text
        return self._name + '=' + jcollections.jstr(self._value)

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, HttpCookie):
            return False
        return _equals_ignore_case(self._name, other._name) and _equals_ignore_case(self._domain, other._domain) and self._path == other._path

    def hashCode(self):
        first = String.hashCode(self._name.lower())
        second = String.hashCode(self._domain.lower()) if self._domain is not None else 0
        third = String.hashCode(self._path) if self._path is not None else 0
        return jcollections._int32(first + second + third)

    def clone(self):
        copy = HttpCookie.__new__(HttpCookie)
        copy.__dict__.update(self.__dict__)
        return copy

    def _expiry_seconds(self, text):
        moment = _cookie_date_millis(text)
        if moment is None:
            return 0
        return int((moment - self._created) / 1000)


def _version_of(header):
    lowered = header.lower()
    if 'expires=' in lowered:
        return 0
    if 'version=' in lowered:
        return 1
    if 'max-age' in lowered:
        return 1
    if lowered.startswith('set-cookie2:'):
        return 1
    return 0


def _split(header):
    pieces = []
    quotes = 0
    start = 0
    for index, character in enumerate(header):
        if character == '"':
            quotes += 1
        if character == ',' and quotes % 2 == 0:
            pieces.append(header[start:index])
            start = index + 1
    pieces.append(header[start:])
    return pieces


def _parse(header, retain):
    if header is None:
        raise _exc('java.lang.NullPointerException')
    version = _version_of(header)
    if header.lower().startswith('set-cookie2:'):
        header = header[12:]
    elif header.lower().startswith('set-cookie:'):
        header = header[11:]
    cookies = []
    if version == 0:
        cookie = _parse_one(header, retain)
        cookie.setVersion(0)
        cookies.append(cookie)
    else:
        for piece in _split(header):
            cookie = _parse_one(piece, retain)
            cookie.setVersion(1)
            cookies.append(cookie)
    return cookies


def _parse_one(header, retain):
    tokens = [token for token in header.split(';') if token]
    if not tokens:
        raise _exc('java.lang.IllegalArgumentException', 'Empty cookie header string')
    pair = tokens[0]
    index = pair.find('=')
    if index == -1:
        raise _exc('java.lang.IllegalArgumentException', 'Invalid cookie name-value pair')
    cookie = HttpCookie(pair[:index].strip(), _strip_quotes(pair[index + 1:].strip()), header if retain else None)
    for token in tokens[1:]:
        index = token.find('=')
        if index != -1:
            name = token[:index].strip()
            value = token[index + 1:].strip()
        else:
            name = token.strip()
            value = None
        _assign(cookie, name, _strip_quotes(value))
    return cookie


def _assign(cookie, name, value):
    key = name.lower()
    if key == 'comment':
        if cookie.getComment() is None:
            cookie.setComment(value)
    elif key == 'commenturl':
        if cookie.getCommentURL() is None:
            cookie.setCommentURL(value)
    elif key == 'discard':
        cookie.setDiscard(True)
    elif key == 'domain':
        if cookie.getDomain() is None:
            cookie.setDomain(value)
    elif key == 'max-age':
        try:
            age = _parse_long(value)
        except ValueError:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal cookie max-age attribute')
        if cookie.getMaxAge() == MAX_AGE_UNSPECIFIED:
            cookie.setMaxAge(age)
    elif key == 'path':
        if cookie.getPath() is None:
            cookie.setPath(value)
    elif key == 'port':
        if cookie.getPortlist() is None:
            cookie.setPortlist('' if value is None else value)
    elif key == 'secure':
        cookie.setSecure(True)
    elif key == 'httponly':
        cookie.setHttpOnly(True)
    elif key == 'version':
        try:
            version = _parse_long(value, 0x7fffffff)
        except ValueError:
            return
        cookie.setVersion(version)
    elif key == 'expires':
        if cookie.getMaxAge() == MAX_AGE_UNSPECIFIED:
            cookie.setMaxAge(cookie._expiry_seconds(value or ''))


def _parse_long(value, limit=0x7fffffffffffffff):
    if value is None:
        raise ValueError('null')
    digits = value[1:] if value[:1] in '+-' and len(value) > 1 else value
    if not digits or not all('0' <= character <= '9' for character in digits):
        raise ValueError(value)
    number = int(value)
    if number > limit or number < -limit - 1:
        raise ValueError(value)
    return number


@java_interface('java.net.CookieStore')
class CookieStore(JavaObject):
    pass


@java_interface('java.net.CookiePolicy')
class CookiePolicy(JavaObject):
    pass


class _AcceptAll(CookiePolicy):
    def shouldAccept(self, uri, cookie):
        return True


class _AcceptNone(CookiePolicy):
    def shouldAccept(self, uri, cookie):
        return False


class _AcceptOriginal(CookiePolicy):
    def shouldAccept(self, uri, cookie):
        if uri is None or cookie is None:
            return False
        return HttpCookie.domainMatches(cookie.getDomain(), uri.getHost())


CookiePolicy.ACCEPT_ALL = _AcceptAll()
CookiePolicy.ACCEPT_NONE = _AcceptNone()
CookiePolicy.ACCEPT_ORIGINAL_SERVER = _AcceptOriginal()


def _netscape_domain_matches(domain, host):
    if domain is None or host is None:
        return False
    local = domain.lower() == '.local'
    embedded = domain.find('.')
    if embedded == 0:
        embedded = domain.find('.', 1)
    if not local and (embedded == -1 or embedded == len(domain) - 1):
        return False
    if host.find('.') == -1 and local:
        return True
    difference = len(host) - len(domain)
    if difference == 0:
        return host.lower() == domain.lower()
    if difference > 0:
        return host[difference:].lower() == domain.lower()
    if difference == -1:
        return domain[0] == '.' and host.lower() == domain[1:].lower()
    return False


@java_class('java.net.InMemoryCookieStore')
class InMemoryCookieStore(CookieStore):
    def __init__(self, *arguments):
        self._index = {}
        self._lock = threading.RLock()

    @staticmethod
    def _effective(uri):
        if uri is None:
            return None
        from onegram.emulation.java_net_uri import URI, URISyntaxException
        try:
            return URI(uri.getScheme(), uri.getHost(), None, None, None)
        except URISyntaxException:
            return uri

    def _key(self, uri):
        effective = self._effective(uri)
        return None if effective is None else effective.toString()

    def add(self, uri, cookie):
        if cookie is None:
            raise _exc('java.lang.NullPointerException', 'cookie is null')
        with self._lock:
            key = self._key(uri)
            entry = self._index.get(key)
            if entry is None:
                entry = (self._effective(uri), [])
                self._index[key] = entry
            else:
                entry[1][:] = [existing for existing in entry[1] if not existing.equals(cookie)]
            entry[1].append(cookie)

    def get(self, uri):
        if uri is None:
            raise _exc('java.lang.NullPointerException', 'uri is null')
        result = []
        with self._lock:
            host = uri.getHost()
            for _key, (_uri, cookies) in self._index.items():
                expired = []
                for cookie in cookies:
                    domain = cookie.getDomain()
                    if (cookie.getVersion() == 0 and _netscape_domain_matches(domain, host)) or (cookie.getVersion() == 1 and HttpCookie.domainMatches(domain, host)):
                        if not cookie.hasExpired():
                            if not any(existing.equals(cookie) for existing in result):
                                result.append(cookie)
                        else:
                            expired.append(cookie)
                for cookie in expired:
                    cookies.remove(cookie)
            entry = self._index.get(self._key(uri))
            if entry is not None:
                for cookie in list(entry[1]):
                    if not cookie.hasExpired():
                        if not any(existing.equals(cookie) for existing in result):
                            result.append(cookie)
                    else:
                        entry[1].remove(cookie)
        return jcollections.ArrayList(result)

    def getCookies(self):
        result = []
        with self._lock:
            for _key, (_uri, cookies) in self._index.items():
                for cookie in list(cookies):
                    if cookie.hasExpired():
                        cookies.remove(cookie)
                    elif not any(existing.equals(cookie) for existing in result):
                        result.append(cookie)
        return jcollections.UnmodifiableList(jcollections.ArrayList(result))

    def getURIs(self):
        with self._lock:
            uris = [uri for key, (uri, _cookies) in self._index.items() if key is not None]
        return jcollections.UnmodifiableList(jcollections.ArrayList(uris))

    def remove(self, uri, cookie):
        if cookie is None:
            raise _exc('java.lang.NullPointerException', 'cookie is null')
        with self._lock:
            entry = self._index.get(self._key(uri))
            if entry is None:
                return False
            for existing in entry[1]:
                if existing.equals(cookie):
                    entry[1].remove(existing)
                    return True
            return False

    def removeAll(self):
        with self._lock:
            result = bool(self._index)
            self._index.clear()
            return result


@java_class('java.net.CookieHandler')
class CookieHandler(JavaObject):
    _default = [None]

    @staticmethod
    def getDefault():
        return CookieHandler._default[0]

    @staticmethod
    def setDefault(handler):
        CookieHandler._default[0] = handler


def _normalize_path(path):
    path = path or ''
    return path if path.endswith('/') else path + '/'


def _path_matches(uri, cookie):
    return _normalize_path(uri.getPath()).startswith(_normalize_path(cookie.getPath()))


def _in_port_list(ports, port):
    for item in ports.split(','):
        item = item.strip()
        if not item:
            continue
        try:
            if int(item) == port:
                return True
        except ValueError:
            continue
    return False


def _path_order(left, right):
    if left is right:
        return 0
    if left.getName() != right.getName():
        return 0
    left_path = left.getPath() or ''
    right_path = right.getPath() or ''
    if left_path.startswith(right_path) and left_path != right_path:
        return -1
    if right_path.startswith(left_path) and left_path != right_path:
        return 1
    return 0


@java_class('java.net.CookieManager')
class CookieManager(CookieHandler):
    def __init__(self, store=None, policy=None):
        self._policy = policy if policy is not None else CookiePolicy.ACCEPT_ORIGINAL_SERVER
        self._store = store if store is not None else InMemoryCookieStore()

    def setCookiePolicy(self, policy):
        if policy is not None:
            self._policy = policy

    def getCookieStore(self):
        return self._store

    def get(self, uri, headers):
        if uri is None or headers is None:
            raise _exc('java.lang.IllegalArgumentException', 'Argument is null')
        if self._store is None:
            return jcollections.UnmodifiableMap(jcollections.HashMap())
        secure = (uri.getScheme() or '').lower() == 'https'
        selected = []
        for cookie in jcollections._source_items(self._store.get(uri)):
            if not _path_matches(uri, cookie) or (not secure and cookie.getSecure()):
                continue
            if cookie.isHttpOnly() and (uri.getScheme() or '').lower() not in ('http', 'https'):
                continue
            ports = cookie.getPortlist()
            if ports:
                port = uri.getPort()
                if port == -1:
                    port = 443 if uri.getScheme() == 'https' else 80
                if _in_port_list(ports, port):
                    selected.append(cookie)
            else:
                selected.append(cookie)
        if not selected:
            return jcollections.UnmodifiableMap(jcollections.HashMap())
        import functools
        selected.sort(key=functools.cmp_to_key(_path_order))
        prefix = '$Version="1"; ' if min(cookie.getVersion() for cookie in selected) == 1 else ''
        result = jcollections.HashMap()
        result.put('Cookie', jcollections.ArrayList([prefix + '; '.join(cookie.toString() for cookie in selected)]))
        return jcollections.UnmodifiableMap(result)

    def put(self, uri, headers):
        if uri is None or headers is None:
            raise _exc('java.lang.IllegalArgumentException', 'Argument is null')
        if self._store is None:
            return
        for key in list(jcollections._source_items(headers.keySet())):
            if key is None or key.lower() not in ('set-cookie2', 'set-cookie'):
                continue
            for value in jcollections._source_items(headers.get(key)):
                try:
                    cookies = _parse(value, False)
                except _IllegalArgument:
                    from onegram.emulation import android_util
                    android_util.Log.e('CookieManager', 'Invalid cookie for %s: %s' % (uri.toString(), value))
                    continue
                for cookie in cookies:
                    if cookie.getPath() is None:
                        path = uri.getPath() or ''
                        if not path.endswith('/'):
                            index = path.rfind('/')
                            path = path[:index + 1] if index > 0 else '/'
                        cookie.setPath(path)
                    elif not _path_matches(uri, cookie):
                        continue
                    if cookie.getDomain() is None:
                        host = uri.getHost()
                        if host is not None and '.' not in host:
                            host += '.local'
                        cookie.setDomain(host)
                    ports = cookie.getPortlist()
                    if ports is not None:
                        port = uri.getPort()
                        if port == -1:
                            port = 443 if uri.getScheme() == 'https' else 80
                        if not ports:
                            cookie.setPortlist(str(port))
                            if self._accept(uri, cookie):
                                self._store.add(uri, cookie)
                        elif _in_port_list(ports, port) and self._accept(uri, cookie):
                            self._store.add(uri, cookie)
                    elif self._accept(uri, cookie):
                        self._store.add(uri, cookie)

    def _accept(self, uri, cookie):
        try:
            return bool(self._policy.shouldAccept(uri, cookie))
        except Exception:
            return False

