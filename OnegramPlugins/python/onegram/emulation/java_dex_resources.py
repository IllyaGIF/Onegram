import threading

from onegram.emulation import java_io
from onegram.emulation.java_net_url import URL, JarURLConnection, URLConnection, _JarHandler, parse_util_encode_path
from onegram.jvm import java_class


@java_class('libcore.io.ClassPathURLStreamHandler')
class ClassPathURLStreamHandler(_JarHandler):
    def __init__(self, path):
        self._path = path
        self._jar = None
        self._lock = threading.Lock()
        from onegram.emulation.java_io import File
        self._file_uri = File(path).toURI().toString()

    def jar_file(self):
        with self._lock:
            if self._jar is None or self._jar._closed:
                from onegram.emulation.java_util_jar import JarFile
                self._jar = JarFile(self._path)
            return self._jar

    def entry_url(self, name):
        return URL('jar', None, -1, self._file_uri + '!/' + parse_util_encode_path(name), self)

    def openConnection(self, url, *proxy):
        return ClassPathURLConnection(url, self)


class _EntryStream(java_io.FilterInputStream):
    def __init__(self, stream, jar, shared):
        java_io.FilterInputStream.__init__(self, stream)
        self._jar = jar
        self._shared = shared

    def close(self):
        java_io.FilterInputStream.close(self)
        if not self._shared:
            self._jar.close()


@java_class('libcore.io.ClassPathURLStreamHandler$ClassPathURLConnection')
class ClassPathURLConnection(JarURLConnection):
    def __init__(self, url, handler):
        JarURLConnection.__init__(self, url)
        self._handler = handler
        self._jar = None
        self._entry = None
        self._shared = True

    def connect(self):
        if self.connected:
            return
        self._shared = self.getUseCaches()
        if self._shared:
            self._jar = self._handler.jar_file()
        else:
            from onegram.emulation.java_util_jar import JarFile
            self._jar = JarFile(self._handler._path)
        self._entry = self._jar.getJarEntry(self.getEntryName())
        if self._entry is None:
            raise java_io.FileNotFoundException('URL does not correspond to an entry in the zip file. URL=%s, zipfile=%s' % (self.url.toString(), self._jar.getName()))
        self.connected = True

    def getJarFile(self):
        self.connect()
        return self._jar

    def getInputStream(self):
        self.connect()
        return _EntryStream(self._jar.getInputStream(self._entry), self._jar, self._shared)

    def getContentType(self):
        content_type = URLConnection.guessContentTypeFromName(self.getEntryName())
        return 'content/unknown' if content_type is None else content_type

    def getContentLength(self):
        try:
            self.connect()
            return int(self.getJarEntry().getSize())
        except java_io.IOException:
            return -1
