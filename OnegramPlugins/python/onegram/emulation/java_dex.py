import io
import os
import threading
import zipfile

from onegram import jvm
from onegram.dex import format as dexformat
from onegram.dex import runtime
from onegram.emulation import java_lang
from onegram.emulation.java_lang import ClassLoader
from onegram.jvm import JavaObject, java_class

APPLICATION_PATH = java_lang.APPLICATION_PATH


def _io_exception(message, cause=None):
    error = jvm.require_class('java.io.IOException')._python_class(message)
    if cause is not None:
        error.__cause__ = cause
    return error


def _read_file(path):
    try:
        with open(path, 'rb') as handle:
            return handle.read()
    except FileNotFoundError as error:
        raise _io_exception('No such file or directory: %s' % path, error)
    except OSError as error:
        raise _io_exception('%s: %s' % (path, error), error)


def _open_container(data, name):
    try:
        return dexformat.load_container(data, name)
    except dexformat.DexFormatError as error:
        raise _io_exception('Failed to open dex file %s: %s' % (name, error), error)
    except zipfile.BadZipFile as error:
        raise _io_exception('Failed to open zip archive %s: %s' % (name, error), error)


class _Element(object):
    __slots__ = ('name', 'dex_files', 'archive', 'handler')

    def __init__(self, name, dex_files, archive=None):
        self.name = name
        self.dex_files = dex_files
        self.archive = archive
        self.handler = None

    def resource_url(self, name):
        if self.resource(name) is None:
            return None
        if self.handler is None:
            from onegram.emulation import java_dex_resources
            self.handler = java_dex_resources.ClassPathURLStreamHandler(self.name)
        return self.handler.entry_url(name)

    def describe(self):
        return '%s "%s"' % ('zip file' if self.archive is not None else 'dex file', self.name)

    def resource(self, name):
        if self.archive is None:
            return None
        try:
            return self.archive.read(name)
        except KeyError:
            return None


def _path_elements(dex_path):
    elements = []
    for entry in str(dex_path).split(os.pathsep):
        if not entry:
            continue
        data = _read_file(entry)
        archive = zipfile.ZipFile(io.BytesIO(data)) if data[:2] == b'PK' else None
        elements.append(_Element(entry, _open_container(data, entry), archive))
    if not elements:
        raise _io_exception('No dex files found in path: %s' % dex_path)
    return elements


def _buffer_bytes(buffer):
    from onegram.emulation import java_nio
    return java_nio.remaining_bytes(buffer)


@java_class('dalvik.system.BaseDexClassLoader')
class BaseDexClassLoader(ClassLoader):
    def __init__(self, dex_path, optimized_directory=None, library_search_path=None, parent=None, *extra):
        ClassLoader.__init__(self, parent)
        self._setup(_path_elements(dex_path), library_search_path)

    def _setup(self, elements, library_search_path):
        self._elements = list(elements)
        self._library_search_path = library_search_path
        self._linker = runtime.Linker(self, [dex for element in self._elements for dex in element.dex_files])
        self._lock = threading.RLock()
        self._parent_misses = {}
        self._parent_generation = jvm._loader_generation

    def _define(self, name):
        if not name or name.startswith('[') or '/' in name:
            return None
        defined = self._linker.define(runtime.name_to_descriptor(name))
        return defined.java if defined is not None else None

    def findClass(self, name):
        name = str(name)
        found = self._define(name)
        if found is None:
            raise jvm.ClassNotFoundException('Didn\'t find class "%s" on path: %s' % (name, self._path_list()))
        return found

    def loadClass(self, name, resolve=False):
        name = str(name)
        with self._lock:
            found = self._find_optional(name)
            if found is not None:
                return found
            found = self.findClass(name)
            self._loaded[name] = found
            return found

    def _find_optional(self, name):
        with self._lock:
            loaded = self._loaded.get(name)
            if loaded is not None:
                return loaded
            if self._parent_generation != jvm._loader_generation:
                self._parent_misses.clear()
                self._parent_generation = jvm._loader_generation
            if self._parent is not None and name not in self._parent_misses:
                found = self._parent._find_optional(name)
                if found is not None:
                    return found
                self._parent_misses[name] = True
            found = self._define(name)
            if found is not None:
                self._loaded[name] = found
            return found

    def _path_list(self):
        directories = [entry for entry in (self._library_search_path or '').split(os.pathsep) if entry]
        return 'DexPathList[[%s],nativeLibraryDirectories=[%s]]' % (', '.join(element.describe() for element in self._elements),
                                                                      ', '.join(directories))

    def addDexPath(self, dex_path, *extra):
        with self._lock:
            elements = _path_elements(dex_path)
            self._elements.extend(elements)
            for element in elements:
                self._linker.dex_files.extend(element.dex_files)
            jvm._invalidate_loader_cache()

    def findLibrary(self, name):
        filename = 'lib%s.so' % name
        for directory in (self._library_search_path or '').split(os.pathsep):
            if directory and os.path.isfile(os.path.join(directory, filename)):
                return os.path.join(directory, filename)
        return None

    def getLdLibraryPath(self):
        return self._library_search_path or ''

    def findResource(self, name):
        for element in self._elements:
            url = element.resource_url(str(name))
            if url is not None:
                return url
        return None

    def findResources(self, name):
        from onegram import jcollections
        return jcollections.Enumeration([url for url in (element.resource_url(str(name)) for element in self._elements) if url is not None])

    def getPackage(self, name):
        return None

    def toString(self):
        return '%s[%s]' % (type(self).__javaclass__.getName(), self._path_list())


@java_class('dalvik.system.PathClassLoader')
class PathClassLoader(BaseDexClassLoader):
    def __init__(self, dex_path, *arguments):
        parent = arguments[-1] if arguments else None
        library_search_path = arguments[0] if len(arguments) >= 2 else None
        BaseDexClassLoader.__init__(self, dex_path, None, library_search_path, parent)


@java_class('dalvik.system.DexClassLoader')
class DexClassLoader(BaseDexClassLoader):
    def __init__(self, dex_path, optimized_directory, library_search_path, parent):
        BaseDexClassLoader.__init__(self, dex_path, optimized_directory, library_search_path, parent)


@java_class('dalvik.system.DelegateLastClassLoader')
class DelegateLastClassLoader(PathClassLoader):
    def __init__(self, dex_path, *arguments):
        delegate_resources = True
        if len(arguments) == 3:
            delegate_resources = bool(arguments[2])
            arguments = arguments[:2]
        PathClassLoader.__init__(self, dex_path, *arguments)
        self._delegate_resources = delegate_resources

    def loadClass(self, name, resolve=False):
        name = str(name)
        with self._lock:
            loaded = self._loaded.get(name)
            if loaded is not None:
                return loaded
            boot = java_lang.BootClassLoader.getInstance()
            found = boot._find_optional(name)
            if found is not None:
                return found
            found = self._define(name)
            if found is None:
                if self._parent is None:
                    raise jvm.ClassNotFoundException(name)
                return self._parent.loadClass(name)
            self._loaded[name] = found
            return found

    def _find_optional(self, name):
        with self._lock:
            loaded = self._loaded.get(name)
            if loaded is not None:
                return loaded
            boot = java_lang.BootClassLoader.getInstance()._find_optional(name)
            if boot is not None:
                return boot
            found = self._define(name)
            if found is not None:
                self._loaded[name] = found
                return found
            if self._parent_generation != jvm._loader_generation:
                self._parent_misses.clear()
                self._parent_generation = jvm._loader_generation
            if self._parent is None or name in self._parent_misses:
                return None
            found = self._parent._find_optional(name)
            if found is None:
                self._parent_misses[name] = True
            return found


@java_class('dalvik.system.InMemoryDexClassLoader')
class InMemoryDexClassLoader(BaseDexClassLoader):
    def __init__(self, buffers, *arguments):
        parent = arguments[-1] if arguments else None
        library_search_path = arguments[0] if len(arguments) >= 2 else None
        ClassLoader.__init__(self, parent)
        if buffers is None:
            raise jvm.require_class('java.lang.NullPointerException')._python_class('dexBuffers == null')
        sources = list(buffers) if isinstance(buffers, (list, tuple)) else [buffers]
        elements = []
        for index, buffer in enumerate(sources):
            if buffer is None:
                raise jvm.require_class('java.lang.NullPointerException')._python_class('dexBuffers[%d] == null' % index)
            name = '<memory %d>' % index
            data = _buffer_bytes(buffer)
            archive = zipfile.ZipFile(io.BytesIO(data)) if data[:2] == b'PK' else None
            elements.append(_Element(name, _open_container(data, name), archive))
        self._setup(elements, library_search_path)


ApplicationClassLoader = java_lang.ApplicationClassLoader


@java_class('dalvik.system.DexFile')
class DexFile(JavaObject):
    def __init__(self, source, *extra):
        path = source.getPath() if hasattr(source, 'getPath') else str(source)
        self._name = path
        self._data = _read_file(path)
        self._dex_files = _open_container(self._data, path)
        self._linkers = {}
        self._lock = threading.Lock()
        self._closed = False

    @staticmethod
    def loadDex(source_path, output_path, flags, *extra):
        return DexFile(source_path)

    @staticmethod
    def isDexOptNeeded(path):
        return False

    def getName(self):
        return self._name

    def entries(self):
        from onegram.emulation.java_util_collections import Collections
        from onegram.jcollections import ArrayList
        names = [runtime.descriptor_to_name(descriptor) for dex in self._dex_files for descriptor in dex.class_types()]
        return Collections.enumeration(ArrayList(names))

    def loadClass(self, name, loader):
        if self._closed:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('DexFile is closed')
        descriptor = runtime.name_to_descriptor(str(name).replace('/', '.'))
        if loader is None:
            loader = java_lang.BootClassLoader.getInstance()
        with self._lock:
            linker = self._linkers.get(loader)
            if linker is None:
                linker = runtime.Linker(loader, self._dex_files)
                self._linkers[loader] = linker
        defined = linker.define(descriptor)
        return defined.java if defined is not None else None

    def close(self):
        self._closed = True

    def toString(self):
        return self._name


def application_loader():
    return java_lang.application_class_loader()


def _system_annotation(name):
    annotation = jvm.require_class('java.lang.annotation.Annotation')._python_class
    return jvm.register(type(name.rsplit('.', 1)[-1], (annotation,), {'__module__': __name__}), name, True)


for _annotation_name in ('AnnotationDefault', 'EnclosingClass', 'EnclosingMethod', 'InnerClass', 'MemberClasses', 'MethodParameters', 'Signature',
                         'Throws', 'SourceDebugExtension', 'NestHost', 'NestMembers', 'PermittedSubclasses', 'Record', 'optimization.FastNative',
                         'optimization.CriticalNative', 'optimization.NeverCompile', 'optimization.NeverInline'):
    _system_annotation('dalvik.annotation.' + _annotation_name)
