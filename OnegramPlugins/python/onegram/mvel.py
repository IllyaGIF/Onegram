import re

_TOKEN = re.compile(r'''
    (?P<space>\s+|//[^\n]*|/\*.*?\*/)
  | (?P<number>\d+\.\d*(?:[eE][+-]?\d+)?[fFdD]?|\.\d+(?:[eE][+-]?\d+)?[fFdD]?|\d+(?:[eE][+-]?\d+)[fFdD]?|0[xX][0-9a-fA-F]+[lL]?|\d+[lLfFdDbBiI]?)
  | (?P<string>"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
  | (?P<name>[A-Za-z_$][A-Za-z0-9_$]*)
  | (?P<operator>>>>=|<<=|>>=|>>>|===|!==|==|!=|<=|>=|&&|\|\||\+\+|--|\+=|-=|\*=|/=|%=|&=|\|=|\^=|<<|>>|[-+*/%<>!?:.,()\[\]{};=&|^~@#])
''', re.VERBOSE | re.DOTALL)

_KEYWORDS = {'true': True, 'false': False, 'null': None, 'nil': None}
_PRIMITIVE_TYPES = {'int', 'long', 'short', 'byte', 'char', 'boolean', 'float', 'double', 'void', 'var', 'def'}
_STATEMENT_KEYWORDS = {'if', 'else', 'while', 'for', 'foreach', 'do', 'return', 'break', 'continue', 'def', 'function', 'new'}


class MvelError(ValueError):
    pass


def _tokens(text):
    position = 0
    result = []
    while position < len(text):
        match = _TOKEN.match(text, position)
        if match is None:
            raise MvelError('Unexpected character %r at %d in %r' % (text[position], position, text))
        position = match.end()
        kind = match.lastgroup
        if kind == 'space':
            continue
        result.append((kind, match.group(kind)))
    result.append(('end', None))
    return result


def _number(text):
    lowered = text.lower()
    if lowered.startswith('0x'):
        return int(lowered.rstrip('l'), 16)
    if lowered[-1:] in ('b', 'i'):
        lowered = lowered[:-1]
    if lowered[-1:] in ('f', 'd') or '.' in lowered or 'e' in lowered:
        return float(lowered.rstrip('fd'))
    return int(lowered.rstrip('l'))


_ESCAPES = {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b', 'f': '\f', '0': '\0', '\\': '\\', '"': '"', "'": "'"}


def _unescape(text):
    body = text[1:-1]
    if '\\' not in body:
        return body
    result = []
    index = 0
    while index < len(body):
        character = body[index]
        if character == '\\' and index + 1 < len(body):
            following = body[index + 1]
            if following == 'u' and index + 5 < len(body):
                result.append(chr(int(body[index + 2:index + 6], 16)))
                index += 6
                continue
            result.append(_ESCAPES.get(following, following))
            index += 2
            continue
        result.append(character)
        index += 1
    return ''.join(result)


class _Parser(object):
    def __init__(self, text):
        self.text = text
        self.tokens = _tokens(text)
        self.index = 0

    def kind(self, offset=0):
        return self.tokens[min(self.index + offset, len(self.tokens) - 1)][0]

    def peek(self, value=None, offset=0):
        kind, token = self.tokens[min(self.index + offset, len(self.tokens) - 1)]
        if value is None:
            return token
        return token == value and kind in ('operator', 'name')

    def take(self, value=None):
        kind, token = self.tokens[self.index]
        if value is not None and (token != value or kind not in ('operator', 'name')):
            raise MvelError('Expected %r but found %r in %r' % (value, token, self.text))
        self.index += 1
        return kind, token

    def accept(self, value):
        if self.peek(value):
            self.index += 1
            return True
        return False

    def at_end(self):
        return self.kind() == 'end'

    def program(self):
        statements = []
        while not self.at_end():
            if self.accept(';'):
                continue
            statements.append(self.statement())
        return ('block', statements)

    def expression_only(self):
        node = self.expression()
        self.accept(';')
        if not self.at_end():
            raise MvelError('Unexpected token %r in %r' % (self.peek(), self.text))
        return node

    def block(self):
        self.take('{')
        statements = []
        while not self.peek('}'):
            if self.at_end():
                raise MvelError('Unterminated block in %r' % self.text)
            if self.accept(';'):
                continue
            statements.append(self.statement())
        self.take('}')
        return ('block', statements)

    def body(self):
        if self.peek('{'):
            return self.block()
        return self.statement()

    def _type_end(self, offset):
        while self.peek('.', offset) and self.kind(offset + 1) == 'name':
            offset += 2
        if self.peek('<', offset):
            depth = 0
            while True:
                if self.kind(offset) == 'end':
                    return None
                if self.peek('<', offset):
                    depth += 1
                elif self.peek('>', offset):
                    depth -= 1
                elif self.peek('>>', offset):
                    depth -= 2
                offset += 1
                if depth <= 0:
                    break
        while self.peek('[', offset) and self.peek(']', offset + 1):
            offset += 2
        return offset

    def _declaration_ahead(self):
        if self.kind() != 'name' or self.peek() in _STATEMENT_KEYWORDS or self.peek() in _KEYWORDS:
            return False
        offset = self._type_end(1)
        if offset is None:
            return False
        return self.kind(offset) == 'name' and (self.peek('=', offset + 1) or self.peek(';', offset + 1) or self.kind(offset + 1) == 'end' or self.peek(':', offset + 1))

    def _skip_type(self):
        self.take()
        while self.peek('.') and self.kind(1) == 'name':
            self.take('.')
            self.take()
        if self.peek('<'):
            depth = 0
            while True:
                kind, token = self.take()
                if token == '<':
                    depth += 1
                elif token == '>':
                    depth -= 1
                elif token == '>>':
                    depth -= 2
                if depth <= 0:
                    break
        while self.peek('[') and self.peek(']', 1):
            self.take('[')
            self.take(']')

    def statement(self):
        token = self.peek()
        if self.kind() == 'name':
            if token == 'if':
                self.take()
                self.take('(')
                condition = self.expression()
                self.take(')')
                positive = self.body()
                negative = None
                if self.accept('else'):
                    negative = self.body()
                return ('if', condition, positive, negative)
            if token == 'while':
                self.take()
                self.take('(')
                condition = self.expression()
                self.take(')')
                return ('while', condition, self.body())
            if token == 'do':
                self.take()
                body = self.body()
                self.take('while')
                self.take('(')
                condition = self.expression()
                self.take(')')
                self.accept(';')
                return ('do', body, condition)
            if token in ('for', 'foreach'):
                return self.for_statement()
            if token == 'return':
                self.take()
                value = None
                if not self.peek(';') and not self.peek('}') and not self.at_end():
                    value = self.expression()
                self.accept(';')
                return ('return', value)
            if token == 'break':
                self.take()
                self.accept(';')
                return ('break',)
            if token == 'continue':
                self.take()
                self.accept(';')
                return ('continue',)
            if token in ('def', 'function') and self.kind(1) == 'name' and self.peek('(', 2):
                self.take()
                name = self.take()[1]
                self.take('(')
                parameters = []
                while not self.peek(')'):
                    if self.kind(1) == 'name' and not self.peek(',', 1) and not self.peek(')', 1):
                        self._skip_type()
                    parameters.append(self.take()[1])
                    if not self.accept(','):
                        break
                self.take(')')
                return ('def', name, parameters, self.block())
            if self._declaration_ahead():
                self._skip_type()
                name = self.take()[1]
                value = None
                if self.accept('='):
                    value = self.expression()
                self.accept(';')
                return ('declare', name, value)
        if token == '{' and self.kind() == 'operator':
            return self.block()
        node = self.expression()
        self.accept(';')
        return ('expression', node)

    def for_statement(self):
        keyword = self.take()[1]
        self.take('(')
        saved = self.index
        if self.kind() == 'name':
            if self._declaration_ahead():
                self._skip_type()
            if self.kind() == 'name' and (self.peek(':', 1) or self.peek('in', 1)):
                name = self.take()[1]
                self.take()
                iterable = self.expression()
                self.take(')')
                return ('foreach', name, iterable, self.body())
            self.index = saved
        if keyword == 'foreach':
            raise MvelError('Malformed foreach in %r' % self.text)
        initial = None
        if not self.peek(';'):
            if self._declaration_ahead():
                initial = self.statement()
            else:
                initial = ('expression', self.expression())
                self.take(';')
        else:
            self.take(';')
        condition = None
        if not self.peek(';'):
            condition = self.expression()
        self.take(';')
        updates = []
        while not self.peek(')'):
            updates.append(self.expression())
            if not self.accept(','):
                break
        self.take(')')
        return ('for', initial, condition, updates, self.body())

    def expression(self):
        return self.assignment()

    def assignment(self):
        node = self.ternary()
        token = self.peek()
        if self.kind() == 'operator' and token in ('=', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '<<=', '>>=', '>>>='):
            if node[0] not in ('name', 'member', 'index'):
                raise MvelError('Invalid assignment target in %r' % self.text)
            self.take()
            return ('assign', token, node, self.assignment())
        return node

    def ternary(self):
        condition = self.logical_or()
        if self.peek('?') and not self.peek('.', 1):
            self.take('?')
            positive = self.assignment()
            self.take(':')
            negative = self.assignment()
            return ('ternary', condition, positive, negative)
        return condition

    def logical_or(self):
        node = self.logical_and()
        while self.peek('||') or self.peek('or'):
            self.take()
            node = ('or', node, self.logical_and())
        return node

    def logical_and(self):
        node = self.bitwise_or()
        while self.peek('&&') or self.peek('and'):
            self.take()
            node = ('and', node, self.bitwise_or())
        return node

    def bitwise_or(self):
        node = self.bitwise_xor()
        while self.peek('|') and self.kind() == 'operator':
            self.take()
            node = ('arithmetic', '|', node, self.bitwise_xor())
        return node

    def bitwise_xor(self):
        node = self.bitwise_and()
        while self.peek('^'):
            self.take()
            node = ('arithmetic', '^', node, self.bitwise_and())
        return node

    def bitwise_and(self):
        node = self.equality()
        while self.peek('&') and self.kind() == 'operator':
            self.take()
            node = ('arithmetic', '&', node, self.equality())
        return node

    def equality(self):
        node = self.relational()
        while self.peek() in ('==', '!=', '===', '!==') and self.kind() == 'operator':
            operator = self.take()[1]
            node = ('compare', operator, node, self.relational())
        return node

    def relational(self):
        node = self.shift()
        while True:
            token = self.peek()
            if token in ('<', '>', '<=', '>=') and self.kind() == 'operator':
                operator = self.take()[1]
                node = ('compare', operator, node, self.shift())
            elif token in ('instanceof', 'is') and self.kind() == 'name':
                self.take()
                node = ('instanceof', node, self.qualified_name())
            elif token == 'contains' and self.kind() == 'name':
                self.take()
                node = ('contains', node, self.shift())
            else:
                return node

    def qualified_name(self):
        parts = [self.take()[1]]
        while self.peek('.'):
            self.take('.')
            parts.append(self.take()[1])
        return '.'.join(parts)

    def shift(self):
        node = self.additive()
        while self.peek() in ('<<', '>>', '>>>') and self.kind() == 'operator':
            operator = self.take()[1]
            node = ('arithmetic', operator, node, self.additive())
        return node

    def additive(self):
        node = self.multiplicative()
        while self.peek() in ('+', '-') and self.kind() == 'operator':
            operator = self.take()[1]
            node = ('arithmetic', operator, node, self.multiplicative())
        return node

    def multiplicative(self):
        node = self.unary()
        while self.peek() in ('*', '/', '%') and self.kind() == 'operator':
            operator = self.take()[1]
            node = ('arithmetic', operator, node, self.unary())
        return node

    def _cast_ahead(self):
        if not self.peek('(') or self.kind(1) != 'name':
            return False
        offset = self._type_end(2)
        if offset is None or not self.peek(')', offset):
            return False
        name = self.peek(offset=1)
        if name not in _PRIMITIVE_TYPES and not name[:1].isupper() and offset == 2:
            return False
        following_kind = self.kind(offset + 1)
        following = self.peek(offset=offset + 1)
        if following_kind in ('number', 'string', 'name'):
            return following not in ('instanceof', 'is', 'contains', 'and', 'or')
        return following in ('(', '!', '~')

    def unary(self):
        if self.kind() == 'operator':
            if self.peek('!'):
                self.take()
                return ('not', self.unary())
            if self.peek('-'):
                self.take()
                return ('negate', self.unary())
            if self.peek('+'):
                self.take()
                return self.unary()
            if self.peek('~'):
                self.take()
                return ('invert', self.unary())
            if self.peek('++') or self.peek('--'):
                operator = self.take()[1]
                return ('increment', operator, self.unary(), True)
            if self._cast_ahead():
                self.take('(')
                type_name = self.qualified_name()
                while self.accept('['):
                    self.take(']')
                    type_name += '[]'
                self.take(')')
                return ('cast', type_name, self.unary())
        elif self.peek('not') and self.kind() == 'name':
            self.take()
            return ('not', self.unary())
        node = self.postfix(self.primary())
        if self.kind() == 'operator' and (self.peek('++') or self.peek('--')):
            operator = self.take()[1]
            return ('increment', operator, node, False)
        return node

    def _skip_generics(self):
        if not self.peek('<'):
            return
        depth = 0
        while True:
            _, value = self.take()
            if value == '<':
                depth += 1
            elif value == '>':
                depth -= 1
            elif value == '>>':
                depth -= 2
            if depth <= 0:
                break

    def primary(self):
        kind, token = self.take()
        if kind == 'number':
            return ('literal', _number(token))
        if kind == 'string':
            return ('literal', _unescape(token))
        if kind == 'name':
            if token in _KEYWORDS:
                return ('literal', _KEYWORDS[token])
            if token == 'new':
                type_name = self.qualified_name()
                self._skip_generics()
                if self.peek('['):
                    dimensions = []
                    while self.accept('['):
                        dimensions.append(None if self.peek(']') else self.expression())
                        self.take(']')
                    initial = None
                    if self.peek('{'):
                        initial = self.array_initializer()
                    return ('new_array', type_name, dimensions, initial)
                return ('new', type_name, self.arguments())
            return ('name', token)
        if token == '(':
            node = self.expression()
            self.take(')')
            return node
        if token == '[':
            items = []
            is_map = False
            if self.peek(':') and self.peek(']', 1):
                self.take(':')
                self.take(']')
                return ('map', [])
            while not self.peek(']'):
                key = self.expression()
                if self.accept(':'):
                    is_map = True
                    items.append((key, self.expression()))
                else:
                    items.append(key)
                if not self.accept(','):
                    break
            self.take(']')
            return ('map', items) if is_map else ('list', items)
        if token == '{':
            items = []
            while not self.peek('}'):
                items.append(self.expression())
                if not self.accept(','):
                    break
            self.take('}')
            return ('list', items)
        raise MvelError('Unexpected token %r in %r' % (token, self.text))

    def array_initializer(self):
        self.take('{')
        items = []
        while not self.peek('}'):
            items.append(self.array_initializer() if self.peek('{') else self.expression())
            if not self.accept(','):
                break
        self.take('}')
        return ('list', items)

    def arguments(self):
        self.take('(')
        values = []
        while not self.peek(')'):
            values.append(self.expression())
            if not self.accept(','):
                break
        self.take(')')
        return values

    def postfix(self, node):
        while True:
            if self.peek('.') or (self.peek('?') and self.peek('.', 1)):
                safe = False
                if self.peek('?'):
                    self.take('?')
                    safe = True
                self.take('.')
                name = self.take()[1]
                if self.peek('('):
                    node = ('call', node, name, self.arguments(), safe)
                else:
                    node = ('member', node, name, safe)
            elif self.peek('[') and self.kind() == 'operator':
                self.take('[')
                index = self.expression()
                self.take(']')
                node = ('index', node, index)
            elif self.peek('(') and node[0] == 'name':
                node = ('function', node[1], self.arguments())
            else:
                return node


class _Return(Exception):
    def __init__(self, value):
        self.value = value


class _Break(Exception):
    pass


class _Continue(Exception):
    pass


class _Function(object):
    def __init__(self, name, parameters, body, interpreter, scope):
        self.name = name
        self.parameters = parameters
        self.body = body
        self.interpreter = interpreter
        self.scope = scope

    def __call__(self, *arguments):
        local = _Scope(self.scope)
        for name, value in zip(self.parameters, arguments):
            local.declare(name, value)
        try:
            self.interpreter.run(self.body, local)
        except _Return as result:
            return result.value
        return None


class _Scope(object):
    __slots__ = ('values', 'parent')

    def __init__(self, parent=None, values=None):
        self.values = values if values is not None else {}
        self.parent = parent

    def lookup(self, name):
        scope = self
        while scope is not None:
            if name in scope.values:
                return True, scope.values[name]
            scope = scope.parent
        return False, None

    def owner(self, name):
        scope = self
        while scope is not None:
            if name in scope.values:
                return scope
            scope = scope.parent
        return None

    def declare(self, name, value):
        self.values[name] = value


def _member(value, name, safe=False):
    if value is None:
        if safe:
            return None
        raise MvelError('Null value has no property %r' % name)
    if isinstance(value, dict) and name in value:
        return value[name]
    try:
        return getattr(value, name)
    except AttributeError:
        pass
    capital = name[:1].upper() + name[1:]
    for prefix in ('get', 'is'):
        getter = getattr(value, prefix + capital, None)
        if callable(getter):
            return getter()
    if name in ('length', 'size') and hasattr(value, '__len__'):
        return len(value)
    if name == 'empty' and hasattr(value, '__len__'):
        return len(value) == 0
    if safe:
        return None
    raise MvelError('%s has no property %r' % (type(value).__name__, name))


def _set_member(target, name, value):
    if isinstance(target, dict):
        target[name] = value
        return
    if not hasattr(target, name):
        setter = getattr(target, 'set' + name[:1].upper() + name[1:], None)
        if callable(setter):
            setter(value)
            return
    setattr(target, name, value)


def _equal(left, right):
    if left is None or right is None:
        return left is right
    if hasattr(left, 'equals') and not isinstance(left, (int, float, str, bool)):
        try:
            return bool(left.equals(right))
        except TypeError:
            pass
    return left == right


def _instance_of(value, class_name, resolver):
    if value is None:
        return False
    target = resolver(class_name) if resolver is not None else None
    if target is None:
        names = {cls.__name__ for cls in type(value).__mro__}
        qualified = {('%s.%s' % (getattr(cls, '__module__', ''), cls.__name__)) for cls in type(value).__mro__}
        return class_name in names or class_name in qualified or class_name.rsplit('.', 1)[-1] in names
    python_class = getattr(target, '_python_class', target)
    if isinstance(python_class, type):
        if isinstance(value, python_class):
            return True
        adapter = python_class.__dict__.get('__java_isinstance__')
        return bool(adapter(value)) if adapter is not None else False
    checker = getattr(target, 'isInstance', None)
    return bool(checker(value)) if checker is not None else False


def _text(value):
    if value is None:
        return 'null'
    if value is True:
        return 'true'
    if value is False:
        return 'false'
    if isinstance(value, (str, int, float)):
        return str(value)
    to_string = getattr(value, 'toString', None)
    if callable(to_string):
        try:
            return str(to_string())
        except TypeError:
            pass
    return str(value)


def _truth(value):
    if value is None:
        return False
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value != 0
    if isinstance(value, str):
        return value != '' and value.lower() != 'false'
    return True


def _arithmetic(operator, left, right):
    if operator == '+':
        if isinstance(left, str) or isinstance(right, str):
            return _text(left) + _text(right)
        return left + right
    if operator == '-':
        return left - right
    if operator == '*':
        return left * right
    if operator == '/':
        if isinstance(left, int) and isinstance(right, int) and not isinstance(left, bool):
            if right == 0:
                raise MvelError('Division by zero')
            return int(left / right)
        return left / right
    if operator == '%':
        if isinstance(left, int) and isinstance(right, int):
            return int(left - right * int(left / right))
        return left % right
    if operator == '&':
        return left & right
    if operator == '|':
        return left | right
    if operator == '^':
        return left ^ right
    if operator == '<<':
        return left << right
    if operator == '>>':
        return left >> right
    if operator == '>>>':
        if -0x80000000 <= left <= 0x7fffffff:
            return (left & 0xffffffff) >> right
        return (left & 0xffffffffffffffff) >> right
    raise MvelError('Unsupported operator %r' % operator)


def _cast(type_name, value):
    if type_name in ('int', 'short', 'byte', 'long'):
        bits = {'int': 32, 'short': 16, 'byte': 8, 'long': 64}[type_name]
        if isinstance(value, str) and len(value) == 1:
            value = ord(value)
        value = int(value) & ((1 << bits) - 1)
        return value - (1 << bits) if value >> (bits - 1) else value
    if type_name in ('float', 'double'):
        return float(value)
    if type_name == 'char':
        return chr(value) if isinstance(value, int) else value
    if type_name == 'boolean':
        return bool(value)
    return value


class _PackagePath(object):
    def __init__(self, path, resolver):
        self.path = path
        self.resolver = resolver

    def child(self, name):
        qualified = self.path + '.' + name
        resolved = self.resolver(qualified)
        if resolved is not None:
            return resolved
        return _PackagePath(qualified, self.resolver)

    def resolve_required(self):
        resolved = self.resolver(self.path)
        if resolved is None:
            raise MvelError('Unknown class %r' % self.path)
        return resolved


class _Interpreter(object):
    def __init__(self, resolver, root):
        self.resolver = resolver
        self.root = root

    def _root_member(self, name):
        root = self.root
        if root is None:
            return False, None
        try:
            return True, _member(root, name)
        except MvelError:
            return False, None

    def resolve_name(self, name, scope):
        found, value = scope.lookup(name)
        if found:
            return value
        found, value = self._root_member(name)
        if found:
            return value
        if self.resolver is not None:
            resolved = self.resolver(name)
            if resolved is not None:
                return resolved
            return _PackagePath(name, self.resolver)
        raise MvelError('Unknown variable %r' % name)

    def run(self, node, scope):
        kind = node[0]
        if kind == 'block':
            result = None
            for statement in node[1]:
                result = self.run(statement, scope)
            return result
        if kind == 'expression':
            return self.value(self.evaluate(node[1], scope))
        if kind == 'declare':
            scope.declare(node[1], self.value(self.evaluate(node[2], scope)) if node[2] is not None else None)
            return None
        if kind == 'if':
            if _truth(self.value(self.evaluate(node[1], scope))):
                return self.run(node[2], _Scope(scope))
            if node[3] is not None:
                return self.run(node[3], _Scope(scope))
            return None
        if kind == 'while':
            while _truth(self.value(self.evaluate(node[1], scope))):
                try:
                    self.run(node[2], _Scope(scope))
                except _Break:
                    break
                except _Continue:
                    continue
            return None
        if kind == 'do':
            while True:
                try:
                    self.run(node[1], _Scope(scope))
                except _Break:
                    break
                except _Continue:
                    pass
                if not _truth(self.value(self.evaluate(node[2], scope))):
                    break
            return None
        if kind == 'for':
            local = _Scope(scope)
            if node[1] is not None:
                self.run(node[1], local)
            while node[2] is None or _truth(self.value(self.evaluate(node[2], local))):
                try:
                    self.run(node[4], _Scope(local))
                except _Break:
                    break
                except _Continue:
                    pass
                for update in node[3]:
                    self.evaluate(update, local)
            return None
        if kind == 'foreach':
            iterable = self.value(self.evaluate(node[2], scope))
            if iterable is None:
                return None
            if isinstance(iterable, int):
                iterable = range(1, iterable + 1)
            elif not hasattr(iterable, '__iter__') and hasattr(iterable, 'iterator'):
                iterator = iterable.iterator()
                values = []
                while iterator.hasNext():
                    values.append(iterator.next())
                iterable = values
            for item in list(iterable):
                local = _Scope(scope)
                local.declare(node[1], item)
                try:
                    self.run(node[3], local)
                except _Break:
                    break
                except _Continue:
                    continue
            return None
        if kind == 'return':
            raise _Return(self.value(self.evaluate(node[1], scope)) if node[1] is not None else None)
        if kind == 'break':
            raise _Break()
        if kind == 'continue':
            raise _Continue()
        if kind == 'def':
            scope.declare(node[1], _Function(node[1], node[2], node[3], self, scope))
            return None
        return self.value(self.evaluate(node, scope))

    def value(self, result):
        if isinstance(result, _PackagePath):
            raise MvelError('Unknown variable or class %r' % result.path)
        return result

    def evaluate(self, node, scope):
        kind = node[0]
        if kind == 'literal':
            return node[1]
        if kind == 'name':
            return self.resolve_name(node[1], scope)
        if kind == 'list':
            return [self.value(self.evaluate(item, scope)) for item in node[1]]
        if kind == 'map':
            return {self.value(self.evaluate(key, scope)): self.value(self.evaluate(item, scope)) for key, item in node[1]}
        if kind == 'member':
            target = self.evaluate(node[1], scope)
            if isinstance(target, _PackagePath):
                return target.child(node[2])
            return _member(target, node[2], node[3])
        if kind == 'index':
            container = self.value(self.evaluate(node[1], scope))
            index = self.value(self.evaluate(node[2], scope))
            if container is None:
                raise MvelError('Cannot index null')
            if isinstance(container, (list, tuple, dict, str)):
                return container[index]
            getter = getattr(container, 'get', None)
            if callable(getter):
                return getter(index)
            return container[index]
        if kind == 'call':
            target = self.evaluate(node[1], scope)
            if isinstance(target, _PackagePath):
                target = target.resolve_required()
            arguments = [self.value(self.evaluate(item, scope)) for item in node[3]]
            if target is None:
                if node[4]:
                    return None
                raise MvelError('Cannot call %s on null' % node[2])
            return _call_method(target, node[2], arguments)
        if kind == 'function':
            name = node[1]
            arguments = [self.value(self.evaluate(item, scope)) for item in node[2]]
            found, function = scope.lookup(name)
            if not found:
                found, function = self._root_member(name)
            if not found and self.resolver is not None:
                function = self.resolver(name)
            if not callable(function):
                raise MvelError('Unknown function %r' % name)
            return function(*arguments)
        if kind == 'new':
            cls = self._class(node[1])
            return cls(*[self.value(self.evaluate(item, scope)) for item in node[2]])
        if kind == 'new_array':
            from onegram import jvm
            if node[3] is not None:
                values = self.value(self.evaluate(node[3], scope))
            else:
                values = int(self.value(self.evaluate(node[2][0], scope))) if node[2] and node[2][0] is not None else 0
            try:
                return jvm.array_type(node[1])(values)
            except Exception:
                return list(values) if not isinstance(values, int) else [None] * values
        if kind == 'assign':
            return self.assign(node, scope)
        if kind == 'increment':
            operator, target, prefix = node[1], node[2], node[3]
            current = self.value(self.evaluate(target, scope))
            updated = current + (1 if operator == '++' else -1)
            self.store(target, updated, scope)
            return updated if prefix else current
        if kind == 'cast':
            return _cast(node[1], self.value(self.evaluate(node[2], scope)))
        if kind == 'not':
            return not _truth(self.value(self.evaluate(node[1], scope)))
        if kind == 'negate':
            return -self.value(self.evaluate(node[1], scope))
        if kind == 'invert':
            return ~self.value(self.evaluate(node[1], scope))
        if kind == 'and':
            return _truth(self.value(self.evaluate(node[1], scope))) and _truth(self.value(self.evaluate(node[2], scope)))
        if kind == 'or':
            return _truth(self.value(self.evaluate(node[1], scope))) or _truth(self.value(self.evaluate(node[2], scope)))
        if kind == 'ternary':
            return self.evaluate(node[2] if _truth(self.value(self.evaluate(node[1], scope))) else node[3], scope)
        if kind == 'compare':
            operator = node[1]
            left = self.value(self.evaluate(node[2], scope))
            right = self.value(self.evaluate(node[3], scope))
            if operator in ('==', '==='):
                return _equal(left, right)
            if operator in ('!=', '!=='):
                return not _equal(left, right)
            if left is None or right is None:
                return False
            if operator == '<':
                return left < right
            if operator == '>':
                return left > right
            if operator == '<=':
                return left <= right
            return left >= right
        if kind == 'contains':
            container = self.value(self.evaluate(node[1], scope))
            item = self.value(self.evaluate(node[2], scope))
            if container is None:
                return False
            if isinstance(container, str):
                return _text(item) in container
            contains = getattr(container, 'contains', None)
            if callable(contains) and not isinstance(container, (list, tuple, set, dict)):
                return bool(contains(item))
            return item in container
        if kind == 'instanceof':
            return _instance_of(self.value(self.evaluate(node[1], scope)), node[2], self.resolver)
        if kind == 'arithmetic':
            return _arithmetic(node[1], self.value(self.evaluate(node[2], scope)), self.value(self.evaluate(node[3], scope)))
        raise MvelError('Unsupported expression node %r' % (kind,))

    def _class(self, name):
        resolved = self.resolver(name) if self.resolver is not None else None
        if resolved is None:
            raise MvelError('Unknown class %r' % name)
        return getattr(resolved, '_python_class', None) or resolved

    def assign(self, node, scope):
        operator, target, value_node = node[1], node[2], node[3]
        result = self.value(self.evaluate(value_node, scope))
        if operator != '=':
            result = _arithmetic(operator[:-1], self.value(self.evaluate(target, scope)), result)
        self.store(target, result, scope)
        return result

    def store(self, target, result, scope):
        if target[0] == 'name':
            name = target[1]
            owner = scope.owner(name)
            if owner is not None:
                owner.values[name] = result
                return
            root = self.root
            if root is not None and (hasattr(root, name) or hasattr(root, 'set' + name[:1].upper() + name[1:])):
                _set_member(root, name, result)
                return
            global_scope = scope
            while global_scope.parent is not None:
                global_scope = global_scope.parent
            global_scope.declare(name, result)
            return
        if target[0] == 'member':
            _set_member(self.value(self.evaluate(target[1], scope)), target[2], result)
            return
        if target[0] == 'index':
            container = self.value(self.evaluate(target[1], scope))
            index = self.value(self.evaluate(target[2], scope))
            if isinstance(container, (list, dict)):
                container[index] = result
            elif hasattr(container, 'put'):
                container.put(index, result)
            elif hasattr(container, 'set'):
                container.set(index, result)
            else:
                container[index] = result
            return
        raise MvelError('Invalid assignment target')


def _call_method(target, name, arguments):
    method = getattr(target, name, None)
    if method is not None and callable(method):
        return method(*arguments)
    if name == 'size' and hasattr(target, '__len__'):
        return len(target)
    if name == 'length' and isinstance(target, str):
        return len(target)
    if name == 'isEmpty' and hasattr(target, '__len__'):
        return len(target) == 0
    if name == 'equals' and len(arguments) == 1:
        return _equal(target, arguments[0])
    if name == 'hashCode':
        return hash(target) & 0x7fffffff
    if name == 'toString':
        return _text(target)
    if isinstance(target, str):
        string_methods = {
            'contains': lambda item: _text(item) in target,
            'startsWith': lambda item, offset=0: target.startswith(item, offset),
            'endsWith': lambda item: target.endswith(item),
            'toLowerCase': lambda: target.lower(),
            'toUpperCase': lambda: target.upper(),
            'trim': lambda: target.strip(),
            'isEmpty': lambda: not target,
            'indexOf': lambda item, start=0: target.find(_text(item), start),
            'lastIndexOf': lambda item: target.rfind(_text(item)),
            'substring': lambda start, end=None: target[start:end] if end is not None else target[start:],
            'charAt': lambda index: target[index],
            'replace': lambda old, new: target.replace(_text(old), _text(new)),
            'split': lambda separator: re.split(separator, target),
            'matches': lambda pattern: re.fullmatch(pattern, target) is not None,
            'equalsIgnoreCase': lambda other: other is not None and target.lower() == _text(other).lower(),
        }
        if name in string_methods:
            return string_methods[name](*arguments)
    if isinstance(target, (list, tuple)):
        list_methods = {
            'get': lambda index: target[index],
            'contains': lambda item: item in target,
            'indexOf': lambda item: target.index(item) if item in target else -1,
        }
        if name in list_methods:
            return list_methods[name](*arguments)
    if isinstance(target, dict):
        dict_methods = {
            'get': lambda key: target.get(key),
            'containsKey': lambda key: key in target,
            'put': lambda key, item: target.__setitem__(key, item),
        }
        if name in dict_methods:
            return dict_methods[name](*arguments)
    raise MvelError('%s has no method %r' % (type(target).__name__, name))


_cache = {}
_script_cache = {}


def compile_expression(expression):
    tree = _cache.get(expression)
    if tree is None:
        tree = _Parser(expression).expression_only()
        if len(_cache) > 512:
            _cache.clear()
        _cache[expression] = tree
    return tree


def compile_script(script):
    tree = _script_cache.get(script)
    if tree is None:
        tree = _Parser(script).program()
        if len(_script_cache) > 512:
            _script_cache.clear()
        _script_cache[script] = tree
    return tree


def evaluate(expression, variables=None, resolver=None, root=None):
    try:
        tree = compile_expression(expression)
    except MvelError:
        return execute(expression, variables, resolver, root)
    interpreter = _Interpreter(resolver, root)
    return interpreter.value(interpreter.evaluate(tree, _Scope(None, dict(variables or {}))))


def execute(script, variables=None, resolver=None, root=None):
    tree = compile_script(script)
    interpreter = _Interpreter(resolver, root)
    scope = _Scope(None, variables if isinstance(variables, dict) else dict(variables or {}))
    try:
        return interpreter.run(tree, scope)
    except _Return as result:
        return result.value
    except (_Break, _Continue):
        raise MvelError('break/continue outside of a loop')
