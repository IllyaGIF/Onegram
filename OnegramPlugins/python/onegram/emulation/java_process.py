import os
import subprocess
import threading

from onegram import jcollections
from onegram.emulation import java_io, java_lang
from onegram.emulation.android_system import linux_errno, Os
from onegram.emulation.java_io import FileDescriptor, FileInputStream, FileOutputStream
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, java_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_class('java.lang.ProcessBuilder$Redirect$Type')
class RedirectType(Enum):
    pass


define_enum(RedirectType, ('PIPE', 'INHERIT', 'READ', 'WRITE', 'APPEND'))


@java_class('java.lang.ProcessBuilder$Redirect')
class Redirect(JavaObject):
    Type = RedirectType

    def __init__(self, kind, file):
        self._type = kind
        self._file = file

    def type(self):
        return self._type

    def file(self):
        return self._file

    @staticmethod
    def to(file):
        if file is None:
            raise _exc('java.lang.NullPointerException')
        return Redirect(RedirectType.WRITE, file)

    @staticmethod
    def appendTo(file):
        if file is None:
            raise _exc('java.lang.NullPointerException')
        return Redirect(RedirectType.APPEND, file)

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, Redirect) or other._type is not self._type:
            return False
        return self._file is not None and self._file.equals(other._file)

    def hashCode(self):
        return self._file.hashCode() if self._file is not None else jcollections.jhash(self._type.name())

    def toString(self):
        if self._type is RedirectType.READ:
            return 'redirect to read from file "%s"' % self._file.toString()
        if self._type is RedirectType.WRITE:
            return 'redirect to write to file "%s"' % self._file.toString()
        if self._type is RedirectType.APPEND:
            return 'redirect to append to file "%s"' % self._file.toString()
        return self._type.toString()


def _redirect_from(file):
    if file is None:
        raise _exc('java.lang.NullPointerException')
    return Redirect(RedirectType.READ, file)


setattr(Redirect, 'from', staticmethod(_redirect_from))
Redirect.PIPE = Redirect(RedirectType.PIPE, None)
Redirect.INHERIT = Redirect(RedirectType.INHERIT, None)


@java_class('java.lang.Process')
class Process(JavaObject):
    def getOutputStream(self):
        raise _exc('java.lang.AbstractMethodError', 'java.lang.Process.getOutputStream')

    def getInputStream(self):
        raise _exc('java.lang.AbstractMethodError', 'java.lang.Process.getInputStream')

    def getErrorStream(self):
        raise _exc('java.lang.AbstractMethodError', 'java.lang.Process.getErrorStream')

    def waitFor(self, *arguments):
        raise _exc('java.lang.AbstractMethodError', 'java.lang.Process.waitFor')

    def exitValue(self):
        raise _exc('java.lang.AbstractMethodError', 'java.lang.Process.exitValue')

    def destroy(self):
        raise _exc('java.lang.AbstractMethodError', 'java.lang.Process.destroy')

    def destroyForcibly(self):
        self.destroy()
        return self

    def isAlive(self):
        try:
            self.exitValue()
            return False
        except java_lang.IllegalThreadStateException:
            return True


class _NullInputStream(java_io.InputStream):
    def read(self, *arguments):
        return -1

    def available(self):
        return 0


class _NullOutputStream(java_io.OutputStream):
    def write(self, *arguments):
        raise java_io.IOException('Stream closed')


def _input(pipe):
    if pipe is None:
        return _NullInputStream()
    stream = FileInputStream(FileDescriptor(pipe.fileno()))
    pipe.close()
    return java_io.BufferedInputStream(stream)


def _output(pipe):
    if pipe is None:
        return _NullOutputStream()
    stream = FileOutputStream(FileDescriptor(pipe.fileno()))
    pipe.close()
    return java_io.BufferedOutputStream(stream)


@java_class('java.lang.UNIXProcess')
class UNIXProcess(Process):
    def __init__(self, popen):
        self._popen = popen
        self._stdin = _output(popen.stdin)
        self._stdout = _input(popen.stdout)
        self._stderr = _input(popen.stderr)
        self._lock = threading.Lock()

    def getOutputStream(self):
        return self._stdin

    def getInputStream(self):
        return self._stdout

    def getErrorStream(self):
        return self._stderr

    def _status(self, code):
        return code if code >= 0 else 0x80 + (-code)

    def waitFor(self, *arguments):
        if not arguments:
            try:
                return self._status(self._popen.wait())
            except KeyboardInterrupt:
                raise java_lang.InterruptedException()
        timeout, unit = arguments
        seconds = unit.toNanos(int(timeout)) / 1e9
        try:
            self._popen.wait(timeout=max(0.0, seconds))
            return True
        except subprocess.TimeoutExpired:
            return False

    def exitValue(self):
        code = self._popen.poll()
        if code is None:
            raise java_lang.IllegalThreadStateException("process hasn't exited")
        return self._status(code)

    def destroy(self):
        with self._lock:
            if self._popen.poll() is None:
                try:
                    self._popen.terminate()
                except OSError:
                    pass
        for stream in (self._stdin, self._stdout, self._stderr):
            try:
                stream.close()
            except java_io.IOException:
                pass

    def destroyForcibly(self):
        with self._lock:
            if self._popen.poll() is None:
                try:
                    self._popen.kill()
                except OSError:
                    pass
        return self

    def isAlive(self):
        return self._popen.poll() is None

    def pid(self):
        return self._popen.pid

    def toString(self):
        code = self._popen.poll()
        return 'Process[pid=%d, hasExited=%s%s]' % (self._popen.pid, 'true' if code is not None else 'false',
                                                  (', exitcode=%d' % self._status(code)) if code is not None else '')


def _environment():
    return jcollections.HashMap(dict(os.environ))


def _target(redirect):
    kind = redirect.type()
    if kind is RedirectType.PIPE:
        return subprocess.PIPE
    if kind is RedirectType.INHERIT:
        return None
    path = redirect.file().getPath()
    if kind is RedirectType.READ:
        return open(path, 'rb')
    return open(path, 'ab' if kind is RedirectType.APPEND else 'wb')


@java_class('java.lang.ProcessBuilder')
class ProcessBuilder(JavaObject):
    Redirect = Redirect

    def __init__(self, *command):
        if len(command) == 1 and not isinstance(command[0], str):
            if command[0] is None:
                raise _exc('java.lang.NullPointerException')
            self._command = command[0] if isinstance(command[0], jcollections.ArrayList) else jcollections.ArrayList(list(command[0]))
        else:
            self._command = jcollections.ArrayList(list(command))
        self._directory = None
        self._environment = None
        self._redirect_error = False
        self._redirects = [Redirect.PIPE, Redirect.PIPE, Redirect.PIPE]

    def command(self, *command):
        if not command:
            return self._command
        if len(command) == 1 and not isinstance(command[0], str):
            if command[0] is None:
                raise _exc('java.lang.NullPointerException')
            self._command = command[0] if isinstance(command[0], jcollections.ArrayList) else jcollections.ArrayList(list(command[0]))
        else:
            self._command = jcollections.ArrayList(list(command))
        return self

    def environment(self):
        if self._environment is None:
            self._environment = _environment()
        return self._environment

    def set_environment(self, entries):
        self._environment = jcollections.HashMap()
        for entry in entries:
            entry = jcollections.jstr(entry).split('\x00', 1)[0]
            separator = entry.find('=')
            if separator != -1:
                self._environment.put(entry[:separator], entry[separator + 1:])

    def directory(self, *directory):
        if not directory:
            return self._directory
        self._directory = directory[0]
        return self

    def redirectErrorStream(self, *flag):
        if not flag:
            return self._redirect_error
        self._redirect_error = bool(flag[0])
        return self

    def _redirect(self, index, value):
        if value is None:
            return self._redirects[index]
        if not isinstance(value, Redirect):
            value = _redirect_from(value) if index == 0 else Redirect.to(value)
        if index == 0 and value.type() in (RedirectType.WRITE, RedirectType.APPEND):
            raise _exc('java.lang.IllegalArgumentException', 'Redirect invalid for reading: ' + value.toString())
        if index > 0 and value.type() is RedirectType.READ:
            raise _exc('java.lang.IllegalArgumentException', 'Redirect invalid for writing: ' + value.toString())
        self._redirects[index] = value
        return self

    def redirectInput(self, *value):
        return self._redirect(0, value[0] if value else None)

    def redirectOutput(self, *value):
        return self._redirect(1, value[0] if value else None)

    def redirectError(self, *value):
        return self._redirect(2, value[0] if value else None)

    def inheritIO(self):
        self._redirects = [Redirect.INHERIT, Redirect.INHERIT, Redirect.INHERIT]
        return self

    def start(self):
        command = list(self._command)
        for item in command:
            if item is None:
                raise _exc('java.lang.NullPointerException')
        if not command:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index: 0, Size: 0')
        program = command[0]
        directory = self._directory.getPath() if self._directory is not None else None
        environment = None if self._environment is None else {jcollections.jstr(key): jcollections.jstr(value) for key, value in self._environment.items()}
        handles = []
        try:
            stdin = _target(self._redirects[0])
            stdout = _target(self._redirects[1])
            stderr = subprocess.STDOUT if self._redirect_error else _target(self._redirects[2])
            handles = [handle for handle in (stdin, stdout, stderr) if hasattr(handle, 'close')]
            popen = subprocess.Popen([jcollections.jstr(item) for item in command], stdin=stdin, stdout=stdout, stderr=stderr, cwd=directory,
                                     env=environment, close_fds=True)
        except OSError as error:
            number = linux_errno(error.errno) if error.errno is not None else 1
            detail = 'error=%d, %s' % (number, Os.strerror(number))
            where = '' if directory is None else ' (in directory "%s")' % directory
            raise java_io.IOException('Cannot run program "%s"%s: %s' % (program, where, detail), java_io.IOException(detail))
        finally:
            for handle in handles:
                handle.close()
        return UNIXProcess(popen)


def _tokenize(command):
    from onegram.emulation.java_util_collections import StringTokenizer
    tokenizer = StringTokenizer(command)
    result = []
    while tokenizer.hasMoreTokens():
        result.append(tokenizer.nextToken())
    return result


def runtime_exec(command, environment=None, directory=None):
    if command is None:
        raise _exc('java.lang.NullPointerException')
    if isinstance(command, str):
        if not command:
            raise _exc('java.lang.IllegalArgumentException', 'Empty command')
        command = _tokenize(command)
    else:
        command = list(command)
    builder = ProcessBuilder(command)
    if environment is not None:
        builder.set_environment(list(environment))
    builder.directory(directory)
    return builder.start()
