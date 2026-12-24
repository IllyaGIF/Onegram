import re

from onegram import jvm
from onegram.emulation import android_mime_data, java_lang
from onegram.emulation.java_lang_core import String
from onegram.jcollections import _exc
from onegram.jvm import JavaObject, java_class

_FILENAME_PATTERN = re.compile(r'[a-zA-Z_0-9\.\-\(\)\%]+')
_JAVA_DOT = '[^\n\r\u0085  ]'
_CONTENT_DISPOSITION_PATTERN = re.compile(
    r'attachment;\s*filename\s*=\s*("?)([^"]*)\1\s*(?=(?:\r\n|[\n\r\u0085  ])?\Z)',
    re.ASCII | re.IGNORECASE)
_DISPOSITION_PATTERN = re.compile(
    r'''
    \s*(\S+?)
    \s*=\s*
    (?:
      '( (?: [^'\\] | \\''' + _JAVA_DOT + r''' )* )'
    | "( (?: [^"\\] | \\''' + _JAVA_DOT + r''' )* )"
    | ( [^'"][^;\s]* )
    )\s*;?''',
    re.ASCII | re.VERBOSE)
_SLASH_ESCAPE = re.compile(r'\\(' + _JAVA_DOT + ')')
_PLUS = re.compile(r'\+')
_ASSET_BASE = 'file:///android_asset/'
_RESOURCE_BASE = 'file:///android_res/'
_FILE_BASE = 'file:'
_PROXY_BASE = 'file:///cookieless_proxy/'
_CONTENT_BASE = 'content:'


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _guess_mime_type_from_extension(extension):
    if extension is None:
        return None
    return android_mime_data.EXTENSION_TO_MIME.get(extension.lower())


def _guess_extension_from_mime_type(mime_type):
    if mime_type is None:
        return None
    return android_mime_data.MIME_TO_EXTENSION.get(mime_type.lower())


@java_class('android.webkit.MimeTypeMap')
class MimeTypeMap(JavaObject):
    @staticmethod
    def getFileExtensionFromUrl(url):
        if url is not None and len(url) != 0:
            fragment = url.rfind('#')
            if fragment > 0:
                url = url[:fragment]
            query = url.rfind('?')
            if query > 0:
                url = url[:query]
            filename_position = url.rfind('/')
            filename = url[filename_position + 1:] if 0 <= filename_position else url
            if filename and _FILENAME_PATTERN.fullmatch(filename):
                dot_position = filename.rfind('.')
                if 0 <= dot_position:
                    return filename[dot_position + 1:]
        return ''

    def hasMimeType(self, mimeType):
        return _guess_extension_from_mime_type(mimeType) is not None

    def getMimeTypeFromExtension(self, extension):
        return _guess_mime_type_from_extension(extension)

    def hasExtension(self, extension):
        return _guess_mime_type_from_extension(extension) is not None

    def getExtensionFromMimeType(self, mimeType):
        return _guess_extension_from_mime_type(mimeType)

    @staticmethod
    def getSingleton():
        return _SINGLETON


_SINGLETON = MimeTypeMap()


def _rfc6266_enabled():
    from onegram.emulation import telegram_core
    from onegram.emulation.android_os import Build
    if Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM:
        return False
    return telegram_core.application_context().getApplicationInfo().targetSdkVersion >= Build.VERSION_CODES.VANILLA_ICE_CREAM


def _parse_content_disposition_rfc2616(content_disposition):
    match = _CONTENT_DISPOSITION_PATTERN.search(_require(content_disposition))
    return match.group(2) if match is not None else None


def _filename_from_content_disposition_rfc6266(content_disposition):
    parts = String.trim(content_disposition).split(';', 1)
    if len(parts) < 2:
        return None
    if String.equalsIgnoreCase('inline', String.trim(parts[0])):
        return None
    filename = None
    filename_ext = None
    for match in _DISPOSITION_PATTERN.finditer(parts[1]):
        parameter = match.group(1)
        if match.group(2) is not None:
            value = _remove_slash_escapes(match.group(2))
        elif match.group(3) is not None:
            value = _remove_slash_escapes(match.group(3))
        else:
            value = match.group(4)
        if parameter is None or value is None:
            continue
        if String.equalsIgnoreCase('filename*', parameter):
            filename_ext = _parse_ext_value_string(value)
        elif String.equalsIgnoreCase('filename', parameter):
            filename = value
    if filename_ext is not None:
        return filename_ext
    return filename


def _remove_slash_escapes(raw):
    if raw is None:
        return None
    return _SLASH_ESCAPE.sub(r'\1', raw)


def _parse_ext_value_string(raw):
    parts = raw.split("'", 2)
    if len(parts) < 3:
        return None
    from onegram.emulation.java_net_uri import URLDecoder
    from onegram.emulation.java_nio import Charset
    try:
        charset = Charset.forName(parts[0])
        return URLDecoder.decode(_encode_plus_characters(parts[2], charset), charset)
    except java_lang.RuntimeException:
        return None


def _encode_plus_characters(value, charset):
    replacement = ''.join('%02x' % (octet & 0xff) for octet in charset.encode('+').array())
    return _PLUS.sub(lambda match: replacement, value)


def _guess_file_name_rfc2616(url, content_disposition, mime_type):
    filename = None
    extension = None
    if content_disposition is not None:
        filename = _parse_content_disposition_rfc2616(content_disposition)
        if filename is not None:
            index = filename.rfind('/') + 1
            if index > 0:
                filename = filename[index:]
    if filename is None:
        from onegram.emulation.android_net import Uri
        decoded_url = Uri.decode(url)
        if decoded_url is not None:
            query_index = decoded_url.find('?')
            if query_index > 0:
                decoded_url = decoded_url[:query_index]
            if not decoded_url.endswith('/'):
                index = decoded_url.rfind('/') + 1
                if index > 0:
                    filename = decoded_url[index:]
    if filename is None:
        filename = 'downloadfile'
    dot_index = filename.find('.')
    if dot_index < 0:
        if mime_type is not None:
            extension = _SINGLETON.getExtensionFromMimeType(mime_type)
            if extension is not None:
                extension = '.' + extension
        if extension is None:
            if mime_type is not None and mime_type.lower().startswith('text/'):
                extension = '.html' if String.equalsIgnoreCase(mime_type, 'text/html') else '.txt'
            else:
                extension = '.bin'
    else:
        if mime_type is not None:
            last_dot_index = filename.rfind('.')
            type_from_extension = _SINGLETON.getMimeTypeFromExtension(filename[last_dot_index + 1:])
            if type_from_extension is not None and not String.equalsIgnoreCase(type_from_extension, mime_type):
                extension = _SINGLETON.getExtensionFromMimeType(mime_type)
                if extension is not None:
                    extension = '.' + extension
        if extension is None:
            extension = filename[dot_index:]
        filename = filename[:dot_index]
    return filename + extension


def _guess_file_name_rfc6266(url, content_disposition, mime_type):
    filename = _filename_suggestion(url, content_disposition)
    extension = _suggest_extension_from_mime_type(mime_type)
    if filename.find('.') < 0:
        return filename + extension
    if mime_type is not None and _extension_different_from_mime_type(filename, mime_type):
        return filename + extension
    return filename


def _filename_suggestion(url, content_disposition):
    if content_disposition is not None:
        filename = _filename_from_content_disposition_rfc6266(content_disposition)
        if filename is not None:
            return filename.replace('/', '_')
    if url is not None:
        from onegram.emulation.android_net import Uri
        segment = Uri.parse(url).getLastPathSegment()
        if segment is not None:
            return segment.replace('/', '_')
    return 'downloadfile'


def _extension_different_from_mime_type(filename, mime_type):
    type_from_extension = _SINGLETON.getMimeTypeFromExtension(filename[filename.rfind('.') + 1:])
    return type_from_extension is not None and not String.equalsIgnoreCase(type_from_extension, mime_type)


def _suggest_extension_from_mime_type(mime_type):
    if mime_type is None:
        return '.bin'
    extension = _SINGLETON.getExtensionFromMimeType(mime_type)
    if extension is not None:
        return '.' + extension
    if String.equalsIgnoreCase(mime_type, 'text/html'):
        return '.html'
    if mime_type.lower().startswith('text/'):
        return '.txt'
    return '.bin'


def _parse_hex(octet):
    if 48 <= octet <= 57:
        return octet - 48
    if 65 <= octet <= 70:
        return octet - 55
    if 97 <= octet <= 102:
        return octet - 87
    raise _exc('java.lang.IllegalArgumentException', "Invalid hex char '%d'" % octet)


@java_class('android.webkit.URLUtil')
class URLUtil(JavaObject):
    @staticmethod
    def guessUrl(inUrl):
        result = _require(inUrl)
        if len(inUrl) == 0:
            return inUrl
        if inUrl.startswith('about:') or inUrl.startswith('data:') or inUrl.startswith('file:') or inUrl.startswith('javascript:'):
            return inUrl
        if inUrl.endswith('.'):
            inUrl = inUrl[:-1]
        from onegram.emulation.android_net import ParseException, WebAddress
        try:
            address = WebAddress(inUrl)
        except ParseException:
            return result
        if address.getHost().find('.') == -1:
            address.setHost('www.' + address.getHost() + '.com')
        return address.toString()

    @staticmethod
    def composeSearchUrl(inQuery, template, queryPlaceHolder):
        index = _require(template).find(_require(queryPlaceHolder))
        if index < 0:
            return None
        from onegram.emulation.java_net_uri import URLEncoder
        return template[:index] + URLEncoder.encode(inQuery, 'utf-8') + template[index + len(queryPlaceHolder):]

    @staticmethod
    def decode(url):
        if len(_require(url)) == 0:
            return jvm.array_type('byte')([])
        data = []
        length = len(url)
        index = 0
        while index < length:
            octet = url[index]
            if octet == 37:
                if length - index > 2:
                    octet = (_parse_hex(url[index + 1]) * 16 + _parse_hex(url[index + 2])) & 0xff
                    octet = octet - 256 if octet > 127 else octet
                    index += 2
                else:
                    raise _exc('java.lang.IllegalArgumentException', 'Invalid format')
            data.append(octet)
            index += 1
        return jvm.array_type('byte')(data)

    @staticmethod
    def isAssetUrl(url):
        return url is not None and url.startswith(_ASSET_BASE)

    @staticmethod
    def isResourceUrl(url):
        return url is not None and url.startswith(_RESOURCE_BASE)

    @staticmethod
    def isCookielessProxyUrl(url):
        return url is not None and url.startswith(_PROXY_BASE)

    @staticmethod
    def isFileUrl(url):
        return url is not None and url.startswith(_FILE_BASE) and not url.startswith(_ASSET_BASE) and not url.startswith(_PROXY_BASE)

    @staticmethod
    def isAboutUrl(url):
        return url is not None and url.startswith('about:')

    @staticmethod
    def isDataUrl(url):
        return url is not None and url.startswith('data:')

    @staticmethod
    def isJavaScriptUrl(url):
        return url is not None and url.startswith('javascript:')

    @staticmethod
    def isHttpUrl(url):
        return url is not None and len(url) > 6 and String.equalsIgnoreCase(url[:7], 'http://')

    @staticmethod
    def isHttpsUrl(url):
        return url is not None and len(url) > 7 and String.equalsIgnoreCase(url[:8], 'https://')

    @staticmethod
    def isNetworkUrl(url):
        if url is None or len(url) == 0:
            return False
        return URLUtil.isHttpUrl(url) or URLUtil.isHttpsUrl(url)

    @staticmethod
    def isContentUrl(url):
        return url is not None and url.startswith(_CONTENT_BASE)

    @staticmethod
    def isValidUrl(url):
        if url is None or len(url) == 0:
            return False
        return (URLUtil.isAssetUrl(url) or URLUtil.isResourceUrl(url) or URLUtil.isFileUrl(url) or URLUtil.isAboutUrl(url)
                or URLUtil.isHttpUrl(url) or URLUtil.isHttpsUrl(url) or URLUtil.isJavaScriptUrl(url) or URLUtil.isContentUrl(url))

    @staticmethod
    def stripAnchor(url):
        index = _require(url).find('#')
        if index != -1:
            return url[:index]
        return url

    @staticmethod
    def guessFileName(url, contentDisposition, mimeType):
        if _rfc6266_enabled():
            return _guess_file_name_rfc6266(url, contentDisposition, mimeType)
        return _guess_file_name_rfc2616(url, contentDisposition, mimeType)
