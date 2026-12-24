import argparse
import ast
import importlib
import pathlib
import pkgutil
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'python'
TARGET = SOURCE / 'onegram' / 'emulation' / 'class_index.py'
UNUSED_MODULES = frozenset((
    'android_view_animator', 'android_view_compositor_ios', 'android_view_config',
    'android_view_gesture', 'android_view_group', 'android_view_host_ios',
    'android_view_insets', 'android_view_observer', 'android_view_overlay',
    'android_view_renderer', 'android_view_root', 'android_view_view',
    'android_widget_frame',
))


def _check_imports(module, tree):
    for node in ast.walk(tree):
        imported = []
        if isinstance(node, ast.Import):
            imported = [entry.name for entry in node.names]
        elif isinstance(node, ast.ImportFrom):
            if node.level:
                prefix = importlib.util.resolve_name('.' * node.level + (node.module or ''), 'onegram.emulation')
            else:
                prefix = node.module or ''
            imported = [prefix] + [prefix + '.' + entry.name for entry in node.names]
        elif isinstance(node, ast.Call) and isinstance(node.func, (ast.Name, ast.Attribute)):
            target = node.func.id if isinstance(node.func, ast.Name) else node.func.attr
            if target in ('__import__', 'import_module') and node.args and isinstance(node.args[0], ast.Constant) and isinstance(node.args[0].value, str):
                name = node.args[0].value
                imported = [importlib.util.resolve_name(name, 'onegram.emulation') if name.startswith('.') else name]
        for name in imported:
            prefix = 'onegram.emulation.'
            relative = name[len(prefix):] if name.startswith(prefix) else name
            if relative.split('.')[0] in UNUSED_MODULES:
                raise RuntimeError('Indexed module %s imports unused module %s at line %d' % (module, name, node.lineno))


def collect():
    sys.path.insert(0, str(SOURCE))
    from onegram import emulation, jvm

    jvm.install_importer()
    emulation.install()
    registered = {}
    original_register = jvm.register
    original_bind = jvm.bind
    original_alias = jvm.alias

    def origin():
        frame = sys._getframe(2)
        while frame is not None:
            name = frame.f_globals.get('__name__', '')
            if name.startswith('onegram.emulation.') and name != 'onegram.emulation.class_index':
                return name.rsplit('.', 1)[-1]
            frame = frame.f_back
        return None

    def record(name, cls, module):
        if module is None:
            return
        previous = registered.get(name)
        if previous is not None and previous[0] is not cls:
            raise RuntimeError('Conflicting Java class %s: %s.%s and %s.%s' %
                               (name, previous[1], previous[0].__qualname__, module, cls.__qualname__))
        registered[name] = (cls, module)

    def register(cls, name=None, interface=False):
        module = origin()
        result = original_register(cls, name, interface)
        record(result.__javaname__, result, module)
        return result

    def bind(cls, name, interface=False):
        module = origin()
        result = original_bind(cls, name, interface)
        record(name, result, module)
        return result

    def alias(name, cls):
        module = origin()
        result = original_alias(name, cls)
        record(name, result, module)
        return result

    jvm.register = register
    jvm.bind = bind
    jvm.alias = alias
    all_names = {entry.name for entry in pkgutil.iter_modules(emulation.__path__)}
    if not UNUSED_MODULES <= all_names:
        raise RuntimeError('Unused module list contains missing modules: %s' % ', '.join(sorted(UNUSED_MODULES - all_names)))
    names = sorted(all_names - UNUSED_MODULES - {'class_index'})
    trees = {}
    for name in names:
        source = SOURCE / 'onegram' / 'emulation' / (name + '.py')
        tree = ast.parse(source.read_text(), filename=str(source))
        _check_imports(name, tree)
        trees[name] = tree
    try:
        for name in names:
            try:
                importlib.import_module('onegram.emulation.' + name)
            except Exception as error:
                raise RuntimeError('Unable to index onegram.emulation.%s' % name) from error
    finally:
        jvm.register = original_register
        jvm.bind = original_bind
        jvm.alias = original_alias
    if not registered:
        raise RuntimeError('No Java class registrations were discovered')
    canonical = set(registered)
    aliases = {name.replace('$', '.') for name in canonical}
    for name, java in jvm._classes.items():
        if name in canonical or name in aliases:
            continue
        if java._python_class is not None and java._python_class.__module__.startswith('onegram.emulation.'):
            raise RuntimeError('Unindexed Java class registration: %s' % name)
    deferred = {}
    for module in names:
        source = SOURCE / 'onegram' / 'emulation' / (module + '.py')
        tree = trees[module]

        def visit(node, functions=()):
            if isinstance(node, ast.ClassDef):
                for decorator in node.decorator_list:
                    if not isinstance(decorator, ast.Call) or not isinstance(decorator.func, ast.Name):
                        continue
                    if decorator.func.id not in ('java_class', 'java_interface'):
                        continue
                    if not decorator.args or not isinstance(decorator.args[0], ast.Constant) or not isinstance(decorator.args[0].value, str):
                        raise RuntimeError('Java class name cannot be indexed at %s:%d' % (source, node.lineno))
                    java_name = decorator.args[0].value
                    if java_name not in registered:
                        if len(functions) != 1 or not functions[0].startswith('_make_'):
                            raise RuntimeError('Unresolved Java class %s at %s:%d' % (java_name, source, node.lineno))
                        deferred[java_name] = (module, functions[0])
            for child in ast.iter_child_nodes(node):
                if isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    visit(child, functions + (child.name,))
                else:
                    visit(child, functions)

        visit(tree)
    modules = {name: [] for name in names}
    for name, (_, module) in registered.items():
        modules[module].append(name)
    return ({module: tuple(sorted(classes)) for module, classes in sorted(modules.items()) if classes},
            dict(sorted(deferred.items())))


def render(modules, deferred):
    lines = ['MODULE_CLASSES = {']
    for module, classes in modules.items():
        lines.append('    %r: (' % module)
        lines.extend('        %r,' % name for name in classes)
        lines.append('    ),')
    lines.append('}')
    lines.append('')
    lines.append('DEFERRED_CLASSES = {')
    lines.extend('    %r: %r,' % (name, target) for name, target in deferred.items())
    lines.append('}')
    lines.append('')
    return '\n'.join(lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    sys.path.insert(0, str(ROOT / 'tools'))
    from support import host_extensions
    with host_extensions() as extensions:
        sys.path.insert(0, extensions)
        source = render(*collect())
    if args.check:
        if not TARGET.is_file() or TARGET.read_text() != source:
            raise SystemExit('Java class index is stale; run tools/generate_class_index.py')
        print('Java class index is current')
    else:
        TARGET.write_text(source)
        print('Generated', TARGET)


if __name__ == '__main__':
    main()
