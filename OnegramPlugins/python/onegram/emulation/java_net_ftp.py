import re

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang, java_net
from onegram.emulation.java_io import IOException
from onegram.emulation.java_net import InetSocketAddress, Proxy, Socket
from onegram.emulation.java_net_url import MessageHeader, URLConnection, _PropertiesConnection, parse_util_decode, select_proxies
from onegram.jvm import java_class

_ASCII = 1
_BINARY = 2
_DIRECTORY = 3
_TRANSFER_SIZE = re.compile(r'\((\d+) bytes\)')
_PASSIVE = re.compile(r'(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)')
_EXTENDED = re.compile(r'\(([^\d\s])\1\1(\d+)\1\)')


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_class('sun.net.ftp.FtpProtocolException')
class FtpProtocolException(java_lang.Exception):
    java_name = 'sun.net.ftp.FtpProtocolException'

    def __init__(self, message, code=-1):
        java_lang.Exception.__init__(self, message)
        self._code = int(code)

    def getReplyCode(self):
        return self._code


FtpLoginException = jvm.register(type('FtpLoginException', (IOException,), {'java_name': 'sun.net.ftp.FtpLoginException', '__module__': __name__}),
                                 'sun.net.ftp.FtpLoginException')


class _Client(object):
    def __init__(self, connect_timeout, read_timeout, proxy):
        self._connect_timeout = connect_timeout
        self._read_timeout = read_timeout
        self._proxy = proxy
        self._control = None
        self._buffer = bytearray()
        self.last_code = -1
        self.last_reply = ''
        self.transfer_size = -1

    def _socket(self):
        if self._proxy is not None and self._proxy.type() is Proxy.Type.SOCKS:
            return Socket(self._proxy)
        return Socket()

    def connect(self, address):
        control = self._socket()
        control.setSoTimeout(self._read_timeout)
        control.connect(address, self._connect_timeout)
        self._control = control
        self._input = control.getInputStream()
        self._output = control.getOutputStream()
        if not self._read_reply() or self.last_code != 220:
            raise FtpProtocolException('Welcome message: ' + self.last_reply, self.last_code)

    def _line(self):
        while True:
            index = self._buffer.find(b'\n')
            if index != -1:
                line = bytes(self._buffer[:index]).rstrip(b'\r')
                del self._buffer[:index + 1]
                return line.decode('utf-8', 'replace')
            chunk = java_io._chunk(self._input, 4096)
            if chunk is None:
                continue
            if not chunk:
                raise FtpProtocolException('No response', -1)
            self._buffer += chunk

    def _read_reply(self):
        lines = [self._line()]
        first = lines[0]
        if len(first) >= 4 and first[3] == '-':
            code = first[:3]
            while True:
                line = self._line()
                lines.append(line)
                if line.startswith(code + ' '):
                    break
        try:
            self.last_code = int(first[:3])
        except ValueError:
            raise FtpProtocolException('Bad response: ' + first, -1)
        self.last_reply = '\n'.join(lines) + '\n'
        return 100 <= self.last_code < 400

    def command(self, text):
        data = (text + '\r\n').encode('utf-8')
        self._output.write(java_io._byte_array(data), 0, len(data))
        self._output.flush()
        return self._read_reply()

    def check(self, text):
        if not self.command(text):
            raise FtpProtocolException(text + ':' + self.last_reply, self.last_code)

    def login(self, user, password):
        if not self.command('USER ' + user):
            raise FtpProtocolException('USER:' + self.last_reply, self.last_code)
        if self.last_code == 331:
            if password is None or not self.command('PASS ' + password):
                raise FtpProtocolException('PASS:' + self.last_reply, self.last_code)

    def _passive(self):
        remote = self._control.getInetAddress()
        if self.command('EPSV ALL') or self.command('EPSV'):
            match = _EXTENDED.search(self.last_reply)
            if match is None:
                raise FtpProtocolException('EPSV failed : ' + self.last_reply, self.last_code)
            return InetSocketAddress(remote, int(match.group(2)))
        self.check('PASV')
        match = _PASSIVE.search(self.last_reply)
        if match is None:
            raise FtpProtocolException('PASV failed : ' + self.last_reply, self.last_code)
        values = [int(value) for value in match.groups()]
        return InetSocketAddress(remote, values[4] * 256 + values[5])

    def open_data(self, text):
        address = self._passive()
        data = self._socket()
        data.setSoTimeout(self._read_timeout)
        data.connect(address, self._connect_timeout)
        if not self.command(text):
            data.close()
            if self.last_code == 550:
                raise java_io.FileNotFoundException(text)
            raise FtpProtocolException(text + ':' + self.last_reply, self.last_code)
        match = _TRANSFER_SIZE.search(self.last_reply)
        self.transfer_size = int(match.group(1)) if match else -1
        return data

    def complete(self):
        try:
            self._read_reply()
        except (FtpProtocolException, IOException):
            pass

    def close(self):
        if self._control is None:
            return
        try:
            self.command('QUIT')
        except (FtpProtocolException, IOException):
            pass
        try:
            self._control.close()
        except IOException:
            pass
        self._control = None


class _FtpInputStream(java_io.FilterInputStream):
    def __init__(self, client, data):
        java_io.FilterInputStream.__init__(self, data.getInputStream())
        self._client = client
        self._data = data
        self._finished = False

    def close(self):
        if self._finished:
            return
        self._finished = True
        self._data.close()
        self._client.complete()
        self._client.close()


class _FtpOutputStream(java_io.FilterOutputStream):
    def __init__(self, client, data):
        java_io.FilterOutputStream.__init__(self, data.getOutputStream())
        self._client = client
        self._data = data
        self._finished = False

    def write(self, *arguments):
        self.out.write(*arguments)

    def close(self):
        if self._finished:
            return
        self._finished = True
        self._data.close()
        self._client.complete()
        self._client.close()


@java_class('sun.net.www.protocol.ftp.FtpURLConnection')
class FtpURLConnection(_PropertiesConnection):
    def __init__(self, url, proxy=None):
        _PropertiesConnection.__init__(self, url)
        self._proxy = proxy
        self._host = url.getHost()
        self._port = url.getPort()
        self._user = None
        self._password = None
        info = url.getUserInfo()
        if info is not None:
            colon = info.find(':')
            if colon == -1:
                self._user = parse_util_decode(info)
            else:
                self._user = parse_util_decode(info[:colon])
                self._password = parse_util_decode(info[colon + 1:])
        self._client = None
        self._input = None
        self._output = None
        self._type = _BINARY
        self._filename = None
        self._pathname = None
        self._fullpath = None

    def connect(self):
        if self.connected:
            return
        proxy = self._proxy
        if proxy is None:
            from onegram.emulation.java_net_uri import URI
            for candidate in select_proxies(URI('ftp', None, self._host, self._port, None, None, None)):
                if candidate.type() is not Proxy.Type.HTTP:
                    proxy = candidate
                    break
        if self._user is None:
            from onegram.emulation.java_lang_core import System
            self._user = 'anonymous'
            self._password = System.getProperty('ftp.protocol.user', 'Java' + (System.getProperty('java.version') or '') + '@')
        client = _Client(self.getConnectTimeout(), self.getReadTimeout(), proxy)
        address = InetSocketAddress(self._host, self._port if self._port != -1 else 21)
        if address.isUnresolved() and (proxy is None or proxy.type() is Proxy.Type.DIRECT):
            raise java_net.UnknownHostException(self._host)
        try:
            client.connect(address)
        except FtpProtocolException as error:
            client.close()
            raise IOException(error)
        try:
            client.login(self._user, self._password)
        except FtpProtocolException:
            client.close()
            raise FtpLoginException('Invalid username/password')
        self._client = client
        self.connected = True

    def _decode_path(self, path):
        index = path.find(';type=')
        if index >= 0:
            kind = path[index + 6:].lower()
            if kind == 'i':
                self._type = _BINARY
            elif kind == 'a':
                self._type = _ASCII
            elif kind == 'd':
                self._type = _DIRECTORY
            path = path[:index]
        if len(path) > 1 and path[0] == '/':
            path = path[1:]
        if not path:
            path = './'
        if not path.endswith('/'):
            slash = path.rfind('/')
            if slash > 0:
                self._filename = parse_util_decode(path[slash + 1:])
                self._pathname = path[:slash]
            else:
                self._filename = parse_util_decode(path)
                self._pathname = None
        else:
            self._pathname = path[:-1]
            self._filename = None
        if self._pathname is not None:
            self._fullpath = self._pathname + '/' + (self._filename or '')
        else:
            self._fullpath = self._filename

    def _cd(self, path):
        if not path:
            return
        for part in ([path] if '/' not in path else [part for part in path.split('/') if part]):
            self._client.check('CWD ' + parse_util_decode(part))

    def getInputStream(self):
        if not self.connected:
            self.connect()
        if self._output is not None:
            raise IOException('Already opened for output')
        if self._input is not None:
            return self._input
        headers = MessageHeader()
        client = self._client
        try:
            self._decode_path(self.url.getPath())
            if self._filename is None or self._type == _DIRECTORY:
                client.check('TYPE A')
                self._cd(self._pathname)
                data = client.open_data('LIST' if self._filename is None else 'NLST ' + self._filename)
            else:
                client.check('TYPE A' if self._type == _ASCII else 'TYPE I')
                self._cd(self._pathname)
                data = client.open_data('RETR ' + self._filename)
            self._input = _FtpInputStream(client, data)
            headers.add('content-length', str(client.transfer_size))
            headers.add('access-type', 'file')
            content_type = URLConnection.guessContentTypeFromName(self._fullpath)
            if content_type is not None:
                headers.add('content-type', content_type)
        except java_io.FileNotFoundException:
            try:
                self._cd(self._fullpath)
                client.check('TYPE A')
                self._input = _FtpInputStream(client, client.open_data('LIST'))
                headers.add('content-type', 'text/plain')
                headers.add('access-type', 'directory')
            except (IOException, FtpProtocolException):
                client.close()
                raise java_io.FileNotFoundException(self._fullpath)
        except FtpProtocolException as error:
            client.close()
            raise IOException(error)
        self._properties = headers
        return self._input

    def getOutputStream(self):
        if not self.connected:
            self.connect()
        if self._input is not None:
            raise java_net.ProtocolException('Cannot write output after reading input.')
        if self._output is not None:
            return self._output
        self._decode_path(self.url.getPath())
        if not self._filename:
            raise IOException('illegal filename for a PUT')
        try:
            if self._pathname is not None:
                self._cd(self._pathname)
            self._client.check('TYPE A' if self._type == _ASCII else 'TYPE I')
            self._output = _FtpOutputStream(self._client, self._client.open_data('STOR ' + self._filename))
        except FtpProtocolException as error:
            raise IOException(error)
        return self._output

    def setRequestProperty(self, key, value):
        _PropertiesConnection.setRequestProperty(self, key, value)
        if key == 'type':
            lowered = (value or '').lower()
            if lowered == 'i':
                self._type = _BINARY
            elif lowered == 'a':
                self._type = _ASCII
            elif lowered == 'd':
                self._type = _DIRECTORY
            else:
                raise _exc('java.lang.IllegalArgumentException', "Value of '%s' request property was '%s' when it must be either 'i', 'a' or 'd'" % (key, value))

    def getRequestProperty(self, key):
        value = _PropertiesConnection.getRequestProperty(self, key)
        if value is None and key == 'type':
            value = 'a' if self._type == _ASCII else 'd' if self._type == _DIRECTORY else 'i'
        return value

    def getPermission(self):
        from onegram.emulation import java_security_legacy
        return java_security_legacy.SocketPermission('%s:%d' % (self._host, self._port if self._port != -1 else 21), 'connect')
