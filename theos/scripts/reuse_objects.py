import hashlib
import json
import os
import re
import signal
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))) + os.sep
STORE = os.path.join(ROOT, 'theos', '.theos', 'declarations')
CLOCK_MARGIN_NANOSECONDS = 50000000
HEADER_SUFFIXES = ('.h', '.hpp', '.pch')
EXPORT_MACROS = {'FOUNDATION_EXPORT', 'FOUNDATION_EXTERN', 'UIKIT_EXTERN', 'CF_EXPORT'}
NO_NAMES = frozenset()
NO_EFFECT = (NO_NAMES, NO_NAMES, None)

COMMENT_OR_LITERAL = re.compile(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'', re.S)
TOKEN = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|[(){};]|[^(){};"\']+|["\']')
CONTAINER_START = re.compile(r'\s*@(?:interface|protocol)\b')
CONTAINER = re.compile(r'@(interface|protocol)\s+(\w+)(?!.*;$)')
LINKAGE_BLOCK = re.compile(r'extern\s*"C(?:\+\+)?"\s*\{')
SELF_CONTAINED_BODY = re.compile(r'\{|(?:@interface|static|inline|NS_INLINE|CG_INLINE|extern\s+inline)\b')
MACRO_NAME = re.compile(r'\b[A-Z][A-Z0-9]*_[A-Z0-9_]+\b')
LONE_MACRO = re.compile(r'\s*[A-Z][A-Z0-9]*_[A-Z0-9_]+\s*')
IMPLICIT_SELECTOR = re.compile(r'Subscript|^(?:countByEnumeratingWithState|retain|release|autorelease|dealloc|copy|alloc|arrayWithObjects|dictionaryWithObjects|numberWith\w+|stringWithUTF8String|valueWithBytes)$')
UNSUPPORTED_FILE_DECLARATION = re.compile(r'[@="]|\b(?:typedef|struct|union|enum|class|template|using|namespace|static|inline|friend|constexpr|operator|virtual)\b')
ATTRIBUTE = re.compile(r'__attribute__\s*\(\((?:[^()]|\([^()]*\))*\)\)')
PARENTHESES = re.compile(r'\([^()]*\)')
FUNCTION = re.compile(r'[\w\s*<>]*[\w*>]\s*[\s*](\w+)\s*\x01\s*;')
EXTERNAL_VARIABLE = re.compile(r'(?:extern|' + '|'.join(sorted(EXPORT_MACROS)) + r')\s[\w\s*<>]*?(\w+)\s*(?:\[\w*\]\s*)?;')
PROPERTY = re.compile(r'@property\s*(?:\(([^()]*)\))?\s*(.+?)\s*;')
BLOCK_NAME = re.compile(r'\(\s*[\^*]\s*(?:\w+\s+)*(\w+)\s*\)')
ACCESSOR = re.compile(r'\b[gs]etter\s*=\s*(\w+)')
IMPLEMENTATION = re.compile(r'@implementation\s+(\w+)')
INLINE_START = re.compile(r'(?:static\s+(?:inline|__inline__|__inline)|inline\s+static|CG_INLINE|NS_INLINE)\s')
INLINE_SIGNATURE = re.compile(INLINE_START.pattern + r'[\w\s*<>]*?[\s*>](\w+)\s*\x01\s*')
INLINE_MACROS = EXPORT_MACROS | {'CG_INLINE', 'NS_INLINE'}
EMITTED_WITHOUT_USE = re.compile(r'\b_*(?:used|constructor|destructor)_*\b')
BODY_TOKEN = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|#\s*\w*|[{}]')


def read_bytes(path):
    with open(path, 'rb') as file:
        return file.read()


def read_text(path):
    return read_bytes(path).decode('utf-8', 'replace')


def write_atomically(path, contents):
    temporary = '%s.%d' % (path, os.getpid())
    with open(temporary, 'wb') as file:
        file.write(contents)
    os.replace(temporary, path)


def digest(contents):
    return hashlib.blake2b(contents, digest_size=8).hexdigest()


def stored_path(key):
    return os.path.join(STORE, key)


def remember(path):
    contents = read_bytes(path)
    key = digest(contents)
    if not os.path.exists(stored_path(key)):
        os.makedirs(STORE, exist_ok=True)
        write_atomically(stored_path(key), contents)
    return key


def declarations(text):
    text = text.replace('\r\n', '\n').replace('\\\n', ' ')
    text = COMMENT_OR_LITERAL.sub(lambda match: ' ' if match[0][0] == '/' else match[0], text)
    items = []
    scope = None
    pending = ''
    depth = 0

    def flush():
        nonlocal pending, scope
        body = ' '.join(pending.split())
        pending = ''
        if body:
            items.append((scope, body))
            container = CONTAINER.match(body)
            if container:
                scope = (container[1], container[2])

    for line in text.split('\n'):
        bare = line.strip()
        if depth == 0:
            if LONE_MACRO.fullmatch(pending):
                flush()
            if CONTAINER_START.match(pending) and (not bare or bare[0] in '-+{#@}'):
                flush()
            if bare.startswith('@end'):
                flush()
                items.append((scope, '@end'))
                scope = None
                continue
        if bare.startswith('#'):
            pending += ' ' + bare + ' '
            if depth == 0 and pending.strip() == bare:
                flush()
            continue
        for token in TOKEN.findall(line):
            pending += token
            if token in ('(', '{'):
                if token == '{' and depth == 0 and LINKAGE_BLOCK.fullmatch(' '.join(pending.split())):
                    flush()
                else:
                    depth += 1
            elif token in (')', '}'):
                if depth == 0:
                    flush()
                    continue
                depth -= 1
                if token == '}' and depth == 0 and SELF_CONTAINED_BODY.match(pending.lstrip()):
                    flush()
            elif token == ';' and depth == 0:
                flush()
        pending += '\n'
    if depth != 0:
        return None
    flush()
    return items


def without_parentheses(text, replacement):
    while True:
        reduced = PARENTHESES.sub(replacement, text)
        if reduced == text:
            return text
        text = reduced


def has_complete_body(body):
    depth = 0
    branches = []
    closed = False
    for token in BODY_TOKEN.findall(body):
        if closed:
            return False
        if token == '{':
            depth += 1
        elif token == '}':
            depth -= 1
            closed = depth == 0
        elif token[0] == '#':
            directive = token[1:].strip()
            if directive in ('if', 'ifdef', 'ifndef'):
                branches.append(depth)
            elif directive in ('else', 'elif', 'endif'):
                if not branches or branches[-1] != depth:
                    return False
                if directive == 'endif':
                    branches.pop()
            else:
                return False
    return closed and not branches and body.endswith('}')


def inline_function_name(body):
    if not INLINE_START.match(body):
        return None
    signature = body.partition('{')[0]
    if EMITTED_WITHOUT_USE.search(signature) or any(name not in INLINE_MACROS for name in MACRO_NAME.findall(signature)):
        return None
    match = INLINE_SIGNATURE.fullmatch(without_parentheses(ATTRIBUTE.sub(' ', signature), '\x01'))
    return match[1] if match is not None and has_complete_body(body) else None


def file_effect(body, added):
    if body.startswith('@class '):
        return NO_EFFECT if added else None
    if UNSUPPORTED_FILE_DECLARATION.search(body):
        return None
    flat = without_parentheses(ATTRIBUTE.sub(' ', body), '\x01')
    match = (FUNCTION if '\x01' in flat else EXTERNAL_VARIABLE).fullmatch(flat)
    return None if match is None else (frozenset((match[1],)), NO_NAMES, None)


def property_effect(body, owner):
    match = PROPERTY.fullmatch(body)
    if match is None:
        return None
    declaration = match[2]
    if '(' in declaration:
        if '<' in declaration:
            return None
        name = BLOCK_NAME.search(declaration)
    else:
        if ',' in re.sub(r'<.*>', '', declaration):
            return None
        name = re.search(r'(\w+)$', declaration)
    if name is None:
        return None
    name = name[1]
    names = {name, '_' + name, 'set' + name[0].upper() + name[1:]}
    names.update(ACCESSOR.findall(match[1] or ''))
    return frozenset(names), NO_NAMES, owner


def method_effect(body):
    flat = without_parentheses(body, ' ')
    parts = re.findall(r'(\w+)\s*:', flat) or re.findall(r'\w+', flat)[:1]
    if not parts or any(IMPLICIT_SELECTOR.search(part) for part in parts):
        return None
    return NO_NAMES, frozenset(parts), None


def effect(item, added):
    scope, body = item
    inline_name = inline_function_name(body) if scope is None else None
    if inline_name is not None:
        return frozenset((inline_name,)), NO_NAMES, None
    if '{' in body or '#' in body or any(name not in EXPORT_MACROS for name in MACRO_NAME.findall(body)):
        return None
    if scope is None:
        return file_effect(body, added)
    kind, owner = scope
    if kind == 'protocol':
        return None
    if body.startswith('@property'):
        return property_effect(body, owner)
    if body[0] in '-+':
        return method_effect(body)
    return None


def header_effects(previous, current):
    from difflib import SequenceMatcher
    before = declarations(previous)
    after = declarations(current)
    if before is None or after is None:
        return None
    start = 0
    while start < min(len(before), len(after)) and before[start] == after[start]:
        start += 1
    end = 0
    while end < min(len(before), len(after)) - start and before[-1 - end] == after[-1 - end]:
        end += 1
    before = before[start:len(before) - end]
    after = after[start:len(after) - end]
    effects = []
    for operation, first, last, new_first, new_last in SequenceMatcher(None, before, after, autojunk=False).get_opcodes():
        if operation == 'equal':
            continue
        effects += [effect(item, False) for item in before[first:last]]
        effects += [effect(item, True) for item in after[new_first:new_last]]
    return None if None in effects else effects


def header_code(key):
    path = stored_path(key) + '.definitions'
    try:
        return read_text(path)
    except FileNotFoundError:
        text = read_text(stored_path(key))
        items = declarations(text)
        if items is None:
            text = ' '.join(text.split())
        else:
            text = '\n'.join(body for _, body in items if any(mark in body for mark in '{#=') or body.startswith('@interface'))
        write_atomically(path, text.encode('utf-8'))
        return text


def mentioned_names(text, names):
    return {name for name in names if name in text and re.search(r'\b%s\b' % re.escape(name), text)}


def uses_changes(effects, names, keys):
    sources = [read_text(stored_path(key)) for name, key in zip(names, keys) if not name.endswith(HEADER_SUFFIXES)]
    implemented = {name for source in sources for name in IMPLEMENTATION.findall(source)}
    if any(owner in implemented for _, _, owner in effects):
        return True
    changes_properties = any(owner is not None for _, _, owner in effects)
    interface = re.compile(r'@interface\s+(?:%s)\b' % '|'.join(map(re.escape, sorted(implemented)))) if implemented and changes_properties else None
    definitions = []
    for name, key in zip(names, keys):
        if name.endswith(HEADER_SUFFIXES):
            code = header_code(key)
            if interface is not None and interface.search(code):
                code = ' '.join(read_text(stored_path(key)).split())
            definitions.append(code)
    wanted = [(alternatives, parts) for alternatives, parts, _ in effects]
    pending = {name for alternatives, parts in wanted for name in alternatives | parts}
    known = {name for alternatives, _ in wanted for name in alternatives}
    found = set()
    inline_uses = []

    def is_used(present):
        return any(alternatives & present or (parts and parts <= present) for alternatives, parts in wanted)

    while pending:
        for source in sources:
            found |= mentioned_names(source, pending)
        for code in definitions:
            matches = mentioned_names(code, pending)
            for line in code.split('\n') if matches else ():
                present = mentioned_names(line, matches)
                if present:
                    caller = inline_function_name(line)
                    if caller is None:
                        found |= present
                    else:
                        inline_uses.append((caller, present))
        if is_used(found):
            return True
        pending = {caller for caller, present in inline_uses if caller not in known and is_used(present | found)}
        known |= pending
        wanted += [(frozenset((caller,)), NO_NAMES) for caller in pending]
    return False


def dependencies(path):
    rule = read_text(path).replace('\\\r\n', ' ').replace('\\\n', ' ').split('\n', 1)[0]
    names = re.split(r'(?<!\\)\s+', rule.partition(': ')[2])
    return list(dict.fromkeys(name.replace('\\ ', ' ').replace('\\#', '#').replace('$$', '$') for name in names if name))


def is_project_file(path):
    return os.path.abspath(path).startswith(ROOT)


def changed_since(path, moment):
    status = os.stat(path)
    return max(status.st_mtime_ns, status.st_ctime_ns) >= moment


def object_identity(path):
    status = os.stat(path)
    return [status.st_size, status.st_mtime_ns]


def current_moment():
    return time.time_ns() - CLOCK_MARGIN_NANOSECONDS


def write_record(path, command, output, names, keys, moment):
    record = {
        'command': command,
        'object': object_identity(output),
        'dependencies': digest('\n'.join(names).encode('utf-8')),
        'moment': moment,
        'keys': keys
    }
    write_atomically(path, json.dumps(record).encode('utf-8'))


def record_compilation(path, command, output, dependency_file, moment):
    names = dependencies(dependency_file)
    if not names or any(changed_since(name, moment) for name in names):
        return
    keys = [remember(name) for name in names if is_project_file(name)]
    write_record(path, command, output, names, keys, moment)


def reuse_object(path, command, output, dependency_file):
    moment = current_moment()
    try:
        record = json.loads(read_text(path))
        if record['command'] != command or record['object'] != object_identity(output):
            return False
        names = dependencies(dependency_file)
        if record['dependencies'] != digest('\n'.join(names).encode('utf-8')):
            return False
        project_names = [name for name in names if is_project_file(name)]
        if len(project_names) != len(record['keys']):
            return False
        keys = dict(zip(project_names, record['keys']))
        effects = []
        for name in names:
            if not changed_since(name, record['moment']):
                continue
            if name not in keys:
                return False
            key = remember(name)
            if key == keys[name]:
                continue
            if not name.endswith(HEADER_SUFFIXES):
                return False
            changes = header_effects(read_text(stored_path(keys[name])), read_text(stored_path(key)))
            if changes is None:
                return False
            effects += changes
            keys[name] = key
        if effects and uses_changes(effects, project_names, list(keys.values())):
            return False
    except (FileNotFoundError, ValueError):
        return False
    os.utime(output)
    write_record(path, command, output, names, list(keys.values()), moment)
    return True


def command_identity(arguments):
    tools = []
    for tool in arguments[:2]:
        if os.path.isabs(tool):
            status = os.stat(tool)
            tools.append([tool, status.st_size, status.st_mtime_ns])
    environment = os.environ.get('IPHONEOS_DEPLOYMENT_TARGET', '')
    return digest(json.dumps([os.getcwd(), environment, tools, arguments]).encode('utf-8'))


def compilation_outputs(arguments):
    if not {'-c', '-o', '-MF'}.issubset(arguments[:-1]):
        return None
    return arguments[arguments.index('-o') + 1], arguments[arguments.index('-MF') + 1]


def report(outcome, output):
    log = os.environ.get('ONEGRAM_REUSE_LOG')
    if log:
        with open(log, 'a') as file:
            file.write('%s %s\n' % (outcome, output))


def main():
    arguments = sys.argv[1:]
    outputs = compilation_outputs(arguments)
    if outputs is None:
        os.execvp(arguments[0], arguments)
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    output, dependency_file = outputs
    record = output + '.declarations'
    command = command_identity(arguments)
    if reuse_object(record, command, output, dependency_file):
        report('reused', output)
        return 0
    if os.path.exists(record):
        report('rebuilt', output)
        os.unlink(record)
    moment = current_moment()
    status = os.spawnvp(os.P_WAIT, arguments[0], arguments)
    if status == 0:
        record_compilation(record, command, output, dependency_file, moment)
    return status if status >= 0 else 128 - status


if __name__ == '__main__':
    sys.exit(main())
