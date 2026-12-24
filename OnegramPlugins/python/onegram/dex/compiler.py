import keyword

from onegram.dex import flow, opcodes
from onegram.dex.opcodes import payload

_INT_MASK = 0xffffffff
_LONG_MASK = 0xffffffffffffffff
_TERMINATORS = ('goto', 'goto/16', 'goto/32', 'return-void', 'return', 'return-wide', 'return-object', 'throw', 'packed-switch', 'sparse-switch')
_BRANCHES = ('if-eq', 'if-ne', 'if-lt', 'if-ge', 'if-gt', 'if-le', 'if-eqz', 'if-nez', 'if-ltz', 'if-gez', 'if-gtz', 'if-lez')
_COMPARE = {'eq': '==', 'ne': '!=', 'lt': '<', 'ge': '>=', 'gt': '>', 'le': '<='}


class CompileError(Exception):
    pass


def wrap32(expression):
    return '((((%s) + 2147483648) & 4294967295) - 2147483648)' % expression


def wrap64(expression):
    return '((((%s) + 9223372036854775808) & 18446744073709551615) - 9223372036854775808)' % expression


def safe_identifier(name):
    return name.isidentifier() and not keyword.iskeyword(name) and not name.startswith('__')


def rebuild_environment(method, recipe):
    from onegram import execution
    linker = method.owner.linker
    dex = method.code.dex
    env = {'_BUDGET': execution.check_budget}
    for name, spec in recipe:
        operation, *arguments = spec
        index = arguments[0]
        if operation == 'literal':
            value = index
        elif operation == 'exception_dispatcher':
            value = linker.exception_dispatcher(method, index)
        elif operation == 'class_constant':
            value = linker.class_constant(dex.type(index))
        elif operation == 'method_handle_constant':
            value = linker.method_handle_constant(dex, index)
        elif operation == 'method_type_constant':
            value = linker.method_type_constant(dex.proto(index))
        elif operation == 'check_cast':
            value = linker.check_cast(dex.type(index))
        elif operation == 'instance_of':
            value = linker.instance_of(dex.type(index))
        elif operation == 'new_instance':
            value = linker.new_instance(dex.type(index))
        elif operation == 'new_array':
            value = linker.new_array(dex.type(index))
        elif operation == 'filled_array':
            value = linker.filled_array(dex.type(index))
        elif operation in ('instance_getter', 'instance_setter', 'static_getter', 'static_setter'):
            value = getattr(linker, operation)(dex.field(index))
        elif operation == 'invoke_polymorphic':
            value = linker.invoke_polymorphic(dex.method(index), dex.proto(arguments[1]))
        elif operation == 'invoke_custom':
            value = linker.invoke_custom(dex, index, dex.call_site(index))
        elif operation == 'constructor':
            value = linker.constructor(dex.method(index))
        elif operation == 'invoke':
            value = linker.invoke(index, dex.method(arguments[1]), method)
        else:
            raise CompileError('Unrecognized cached DEX helper: %s' % operation)
        env[name] = value
    return env


class _Emitter(object):
    def __init__(self):
        self.lines = []

    def emit(self, indent, text):
        self.lines.append('    ' * indent + text)


class MethodCompiler(object):
    def __init__(self, linker, method):
        self.linker = linker
        self.method = method
        self.code = method.code
        self.dex = self.code.dex
        self.env = {}
        self.recipe = []
        self.counter = 0
        self.instructions = opcodes.decode(self.code.insns)
        self.by_pc = {instruction.pc: instruction for instruction in self.instructions}
        self.order = [instruction.pc for instruction in self.instructions]
        self.position = {pc: index for index, pc in enumerate(self.order)}

    def helper(self, value, prefix='h', recipe=None):
        self.counter += 1
        name = '_%s%d' % (prefix, self.counter)
        self.env[name] = value
        if recipe is None:
            raise CompileError('Missing reconstruction recipe for %s' % name)
        self.recipe.append((name, recipe))
        return name

    def next_pc(self, instruction):
        index = self.position[instruction.pc] + 1
        return self.order[index] if index < len(self.order) else None

    def leaders(self):
        leaders = {0}
        for instruction in self.instructions:
            name = instruction.name
            following = self.next_pc(instruction)
            if name in _BRANCHES:
                leaders.add(instruction.pc + instruction.b if name.endswith('z') else instruction.pc + instruction.c)
                if following is not None:
                    leaders.add(following)
            elif name.startswith('goto'):
                leaders.add(instruction.pc + instruction.a)
                if following is not None:
                    leaders.add(following)
            elif name in ('packed-switch', 'sparse-switch'):
                data = payload(self.code.insns, instruction.pc + instruction.b)
                targets = data.values[1] if data.kind == 'packed' else [target for _key, target in data.values]
                for target in targets:
                    leaders.add(instruction.pc + target)
                if following is not None:
                    leaders.add(following)
            elif name in _TERMINATORS and following is not None:
                leaders.add(following)
        for block in self.code.tries:
            leaders.add(block.start)
            if block.end in self.position:
                leaders.add(block.end)
            for _type, address in block.handlers:
                leaders.add(address)
            if block.catch_all is not None:
                leaders.add(block.catch_all)
        return sorted(pc for pc in leaders if pc in self.position)

    def blocks(self):
        leaders = self.leaders()
        result = []
        for index, start in enumerate(leaders):
            end = leaders[index + 1] if index + 1 < len(leaders) else None
            instructions = []
            position = self.position[start]
            while position < len(self.order):
                pc = self.order[position]
                if end is not None and pc >= end:
                    break
                instructions.append(self.by_pc[pc])
                position += 1
            result.append((start, instructions))
        return result

    def try_for(self, pc):
        for block in self.code.tries:
            if block.start <= pc < block.end:
                return block
        return None

    def register(self, number):
        return 'r%d' % number

    def call_registers(self, instruction, proto, instance):
        registers = list(instruction.registers)
        values = []
        index = 0
        if instance:
            values.append(self.register(registers[0]))
            index = 1
        for wide in proto.wide:
            if index >= len(registers):
                raise CompileError('Not enough registers for call at %04x' % instruction.pc)
            values.append(self.register(registers[index]))
            index += 2 if wide else 1
        return values

    def compile(self):
        from onegram import execution
        self.env['_BUDGET'] = execution.check_budget
        method = self.method
        proto = method.ref.proto
        static = bool(method.access & 0x8)
        registers = self.code.registers
        ins = self.code.ins
        first_parameter = registers - ins
        parameters = []
        number = first_parameter
        if not static:
            parameters.append(self.register(number))
            number += 1
        for wide in proto.wide:
            parameters.append(self.register(number))
            number += 2 if wide else 1
        self.return_kind = proto.return_type
        blocks = self.blocks()
        has_tries = bool(self.code.tries)
        emitter = _Emitter()
        emitter.emit(0, 'def _dex_method(%s):' % ', '.join(parameters))
        parameter_set = set(parameters)
        locals_ = [self.register(number) for number in range(registers) if self.register(number) not in parameter_set]
        if locals_:
            emitter.emit(1, '%s = None' % ' = '.join(locals_))
        emitter.emit(1, '_R = None')
        emitter.emit(1, '_X = None')
        emitter.emit(1, '_BUDGET()')
        single = len(blocks) == 1 and not has_tries and not any(instruction.name in _BRANCHES or instruction.name.startswith('goto') or instruction.name.endswith('switch') for instruction in blocks[0][1])
        if single:
            start, instructions = blocks[0]
            self.emit_block(emitter, 1, start, instructions, None, linear=True)
            if not instructions or instructions[-1].name not in _TERMINATORS:
                emitter.emit(1, 'raise _VerifyError(%r)' % 'fell off end of method')
        elif self.emit_structured(emitter, blocks):
            pass
        else:
            emitter.emit(1, 'pc = 0')
            emitter.emit(1, 'while True:')
            emitter.emit(2, '_BUDGET()')
            body_indent = 2
            if has_tries:
                emitter.emit(2, 'try:')
                body_indent = 3
            block_map = {start: instructions for start, instructions in blocks}
            follow = {}
            starts = [start for start, _ in blocks]
            for index, start in enumerate(starts):
                follow[start] = starts[index + 1] if index + 1 < len(starts) else None
            self.emit_dispatch(emitter, body_indent, starts, block_map, follow)
            if has_tries:
                handler_map = {}
                for start in starts:
                    block = self.try_for(start)
                    if block is not None:
                        handler_map[start] = (block.handlers, block.catch_all)
                emitter.emit(2, 'except _Exception as _e:')
                emitter.emit(3, 'pc, _X = %s(pc, _e)' % self.helper(self.linker.exception_dispatcher(self.method, handler_map), 'x', ('exception_dispatcher', handler_map)))
        source = '\n'.join(emitter.lines) + '\n'
        return source, self.env

    def emit_structured(self, emitter, blocks):
        lines = len(emitter.lines)
        counter = self.counter
        env = dict(self.env)
        recipe = list(self.recipe)
        try:
            flow.StructuredFlow(self, blocks).emit(emitter)
        except (flow.UnsupportedFlow, RecursionError):
            del emitter.lines[lines:]
            self.counter = counter
            self.env = env
            self.recipe = recipe
            return False
        return True

    def branch_expression(self, instruction):
        name = instruction.name
        left = self.register(instruction.a)
        condition = name[3:]
        if name.endswith('z'):
            test = condition[:-1]
            if test == 'eq':
                return '_ISZERO(%s)' % left
            if test == 'ne':
                return 'not _ISZERO(%s)' % left
            return '%s %s 0' % (left, _COMPARE[test])
        right = self.register(instruction.b)
        if condition == 'eq':
            return '_EQ(%s, %s)' % (left, right)
        if condition == 'ne':
            return 'not _EQ(%s, %s)' % (left, right)
        return '%s %s %s' % (left, _COMPARE[condition], right)

    def emit_dispatch(self, emitter, indent, starts, block_map, follow):
        if len(starts) <= 3:
            for index, start in enumerate(starts):
                keyword_ = 'if' if index == 0 else 'elif'
                emitter.emit(indent, '%s pc == %d:' % (keyword_, start))
                self.emit_block(emitter, indent + 1, start, block_map[start], follow[start])
            emitter.emit(indent, 'else:')
            emitter.emit(indent + 1, 'raise _VerifyError("invalid branch target %d" % pc)')
            return
        middle = len(starts) // 2
        emitter.emit(indent, 'if pc < %d:' % starts[middle])
        self.emit_dispatch(emitter, indent + 1, starts[:middle], block_map, follow)
        emitter.emit(indent, 'else:')
        self.emit_dispatch(emitter, indent + 1, starts[middle:], block_map, follow)

    def emit_block(self, emitter, indent, start, instructions, following, linear=False):
        terminated = False
        if not instructions:
            emitter.emit(indent, 'pc = %d' % following)
            emitter.emit(indent, 'continue')
            return
        for index, instruction in enumerate(instructions):
            self.emit_instruction(emitter, indent, instruction, instructions, index)
            if instruction.name in _TERMINATORS:
                terminated = True
                break
        if not terminated and not linear:
            if following is None:
                emitter.emit(indent, 'raise _VerifyError("fell off end of method")')
            else:
                emitter.emit(indent, 'pc = %d' % following)
                emitter.emit(indent, 'continue')

    def jump(self, emitter, indent, target):
        emitter.emit(indent, 'pc = %d' % target)
        emitter.emit(indent, 'continue')

    def emit_return(self, emitter, indent, register):
        kind = self.return_kind
        value = self.register(register)
        if kind in ('F',):
            emitter.emit(indent, 'return _FV(%s)' % value)
        elif kind == 'D':
            emitter.emit(indent, 'return _DV(%s)' % value)
        elif kind[0] in ('L', '['):
            emitter.emit(indent, 'return _REF(%s)' % value)
        else:
            emitter.emit(indent, 'return %s' % value)

    def emit_instruction(self, emitter, indent, instruction, block, index):
        if index and index % 64 == 0:
            emitter.emit(indent, '_BUDGET()')
        name = instruction.name
        r = self.register
        a, b, c = instruction.a, instruction.b, instruction.c
        e = lambda text: emitter.emit(indent, text)
        if name == 'nop':
            e('pass')
        elif name.startswith('move-result'):
            e('%s = _R' % r(a))
        elif name == 'move-exception':
            e('%s = _X' % r(a))
        elif name.startswith('move'):
            e('%s = %s' % (r(a), r(b)))
        elif name == 'return-void':
            e('return None')
        elif name in ('return', 'return-wide', 'return-object'):
            self.emit_return(emitter, indent, a)
        elif name in ('const/4', 'const/16', 'const'):
            e('%s = %d' % (r(a), b))
        elif name == 'const/high16':
            e('%s = %d' % (r(a), opcodes._s32(b << 16)))
        elif name in ('const-wide/16', 'const-wide/32', 'const-wide'):
            e('%s = %d' % (r(a), b))
        elif name == 'const-wide/high16':
            e('%s = %d' % (r(a), opcodes._s64(b << 48)))
        elif name in ('const-string', 'const-string/jumbo'):
            e('%s = %r' % (r(a), self.dex.string(b)))
        elif name == 'const-class':
            e('%s = %s()' % (r(a), self.helper(self.linker.class_constant(self.dex.type(b)), 'c', ('class_constant', b))))
        elif name == 'const-method-handle':
            e('%s = %s()' % (r(a), self.helper(self.linker.method_handle_constant(self.dex, b), 'mh', ('method_handle_constant', b))))
        elif name == 'const-method-type':
            e('%s = %s()' % (r(a), self.helper(self.linker.method_type_constant(self.dex.proto(b)), 'mt', ('method_type_constant', b))))
        elif name == 'monitor-enter':
            e('_MONITOR_ENTER(%s)' % r(a))
        elif name == 'monitor-exit':
            e('_MONITOR_EXIT(%s)' % r(a))
        elif name == 'check-cast':
            e('%s(%s)' % (self.helper(self.linker.check_cast(self.dex.type(b)), 'cc', ('check_cast', b)), r(a)))
        elif name == 'instance-of':
            e('%s = %s(%s)' % (r(a), self.helper(self.linker.instance_of(self.dex.type(c)), 'io', ('instance_of', c)), r(b)))
        elif name == 'array-length':
            e('%s = _ALEN(%s)' % (r(a), r(b)))
        elif name == 'new-instance':
            e('%s = %s()' % (r(a), self.helper(self.linker.new_instance(self.dex.type(b)), 'n', ('new_instance', b))))
        elif name == 'new-array':
            e('%s = %s(%s)' % (r(a), self.helper(self.linker.new_array(self.dex.type(c)), 'na', ('new_array', c)), r(b)))
        elif name in ('filled-new-array', 'filled-new-array/range'):
            values = ', '.join(r(number) for number in instruction.registers)
            e('_R = %s(%s)' % (self.helper(self.linker.filled_array(self.dex.type(b)), 'fa', ('filled_array', b)), values))
        elif name == 'fill-array-data':
            data = payload(self.code.insns, instruction.pc + b)
            e('_FILL(%s, %s)' % (r(a), self.helper(tuple(data.values), 'd', ('literal', tuple(data.values)))))
        elif name == 'throw':
            e('raise _THROW(%s)' % r(a))
        elif name.startswith('goto'):
            self.jump(emitter, indent, instruction.pc + a)
        elif name == 'packed-switch':
            data = payload(self.code.insns, instruction.pc + b)
            first, targets = data.values
            table = {first + offset: instruction.pc + target for offset, target in enumerate(targets)}
            following = self.next_pc(instruction)
            e('pc = %s.get(%s, %d)' % (self.helper(table, 'sw', ('literal', table)), r(a), following))
            e('continue')
        elif name == 'sparse-switch':
            data = payload(self.code.insns, instruction.pc + b)
            table = {key: instruction.pc + target for key, target in data.values}
            following = self.next_pc(instruction)
            e('pc = %s.get(%s, %d)' % (self.helper(table, 'sw', ('literal', table)), r(a), following))
            e('continue')
        elif name in ('cmpl-float', 'cmpg-float'):
            e('%s = _FCMP(_FV(%s), _FV(%s), %d)' % (r(a), r(b), r(c), -1 if name == 'cmpl-float' else 1))
        elif name in ('cmpl-double', 'cmpg-double'):
            e('%s = _FCMP(_DV(%s), _DV(%s), %d)' % (r(a), r(b), r(c), -1 if name == 'cmpl-double' else 1))
        elif name == 'cmp-long':
            e('%s = (%s > %s) - (%s < %s)' % (r(a), r(b), r(c), r(b), r(c)))
        elif name in _BRANCHES:
            target = instruction.pc + (b if name.endswith('z') else c)
            expression = self.branch_expression(instruction)
            e('if %s:' % expression)
            self.jump(emitter, indent + 1, target)
        elif name.startswith('aget'):
            suffix = name[4:] or '-int'
            e('%s = _AGET%s(%s, %s)' % (r(a), suffix.replace('-', '_').upper(), r(b), r(c)))
        elif name.startswith('aput'):
            suffix = name[4:] or '-int'
            e('_APUT%s(%s, %s, %s)' % (suffix.replace('-', '_').upper(), r(b), r(c), r(a)))
        elif name.startswith('iget'):
            field = self.dex.field(c)
            e('%s = %s(%s)' % (r(a), self.helper(self.linker.instance_getter(field), 'ig', ('instance_getter', c)), r(b)))
        elif name.startswith('iput'):
            field = self.dex.field(c)
            e('%s(%s, %s)' % (self.helper(self.linker.instance_setter(field), 'ip', ('instance_setter', c)), r(b), r(a)))
        elif name.startswith('sget'):
            field = self.dex.field(b)
            e('%s = %s()' % (r(a), self.helper(self.linker.static_getter(field), 'sg', ('static_getter', b))))
        elif name.startswith('sput'):
            field = self.dex.field(b)
            e('%s(%s)' % (self.helper(self.linker.static_setter(field), 'sp', ('static_setter', b)), r(a)))
        elif name.startswith('invoke-polymorphic'):
            method_ref = self.dex.method(b)
            proto = self.dex.proto(instruction.index2)
            values = self.call_registers(instruction, proto, True)
            e('_R = %s(%s)' % (self.helper(self.linker.invoke_polymorphic(method_ref, proto), 'ip', ('invoke_polymorphic', b, instruction.index2)), ', '.join(values)))
        elif name.startswith('invoke-custom'):
            site = self.dex.call_site(b)
            proto = site[2].value
            values = self.call_registers(instruction, proto, False)
            e('_R = %s(%s)' % (self.helper(self.linker.invoke_custom(self.dex, b, site), 'ic', ('invoke_custom', b)), ', '.join(values)))
        elif name.startswith('invoke'):
            kind = name[7:].split('/')[0]
            method_ref = self.dex.method(b)
            instance = kind != 'static'
            values = self.call_registers(instruction, method_ref.proto, instance)
            if kind == 'direct' and method_ref.name == '<init>':
                target = values[0]
                helper = self.helper(self.linker.constructor(method_ref), 'ct', ('constructor', b))
                e('_N = %s(%s)' % (helper, ', '.join(values)))
                aliases = self.constructor_aliases(block, index, instruction.registers[0])
                for alias in aliases:
                    e('if %s is %s: %s = _N' % (r(alias), target, r(alias)))
                e('%s = _N' % target)
            else:
                helper = self.helper(self.linker.invoke(kind, method_ref, self.method), 'iv', ('invoke', kind, b))
                e('_R = %s(%s)' % (helper, ', '.join(values)))
        elif name in ('neg-int', 'not-int', 'neg-long', 'not-long', 'neg-float', 'neg-double', 'int-to-long', 'int-to-float', 'int-to-double',
                      'long-to-int', 'long-to-float', 'long-to-double', 'float-to-int', 'float-to-long', 'float-to-double', 'double-to-int',
                      'double-to-long', 'double-to-float', 'int-to-byte', 'int-to-char', 'int-to-short'):
            e('%s = %s' % (r(a), self.unary(name, r(b))))
        elif name.endswith('/lit16') or name.endswith('/lit8'):
            operation = name.split('-')[0]
            e('%s = %s' % (r(a), self.binary(operation, 'int', r(b), str(c), literal=True)))
        elif name.endswith('/2addr'):
            operation, kind = name[:-6].split('-')
            e('%s = %s' % (r(a), self.binary(operation, kind, r(a), r(b))))
        elif '-' in name and name.split('-')[1] in ('int', 'long', 'float', 'double') and name.split('-')[0] in opcodes.BINARY:
            operation, kind = name.split('-')
            e('%s = %s' % (r(a), self.binary(operation, kind, r(b), r(c))))
        else:
            raise CompileError('Unsupported instruction %s' % name)

    def constructor_aliases(self, block, index, register):
        origin = None
        for position in range(index - 1, -1, -1):
            previous = block[position]
            if previous.name == 'new-instance' and previous.a == register:
                origin = position
                break
        if origin is None:
            return [number for number in range(self.code.registers) if number != register]
        holders = {register}
        for previous in block[origin + 1:index]:
            if previous.name.startswith('move-object'):
                if previous.b in holders:
                    holders.add(previous.a)
                else:
                    holders.discard(previous.a)
            elif previous.a in holders and previous.name not in ('check-cast', 'monitor-enter', 'monitor-exit', 'throw') and not previous.name.startswith(('invoke', 'iput', 'sput', 'aput', 'if-', 'fill-array', 'filled-new')):
                holders.discard(previous.a)
        holders.discard(register)
        return sorted(holders)

    def unary(self, name, value):
        if name == 'neg-int':
            return wrap32('-' + value)
        if name == 'not-int':
            return '~' + value
        if name == 'neg-long':
            return wrap64('-' + value)
        if name == 'not-long':
            return '~' + value
        if name == 'neg-float':
            return '-_FV(%s)' % value
        if name == 'neg-double':
            return '-_DV(%s)' % value
        if name == 'int-to-long':
            return value
        if name in ('int-to-float', 'long-to-float'):
            return '_F32(float(%s))' % value
        if name in ('int-to-double', 'long-to-double'):
            return 'float(%s)' % value
        if name == 'long-to-int':
            return wrap32(value)
        if name == 'float-to-int':
            return '_F2I(_FV(%s))' % value
        if name == 'float-to-long':
            return '_F2L(_FV(%s))' % value
        if name == 'float-to-double':
            return '_FV(%s)' % value
        if name == 'double-to-int':
            return '_F2I(_DV(%s))' % value
        if name == 'double-to-long':
            return '_F2L(_DV(%s))' % value
        if name == 'double-to-float':
            return '_F32(_DV(%s))' % value
        if name == 'int-to-byte':
            return '((((%s) + 128) & 255) - 128)' % value
        if name == 'int-to-char':
            return '((%s) & 65535)' % value
        if name == 'int-to-short':
            return '((((%s) + 32768) & 65535) - 32768)' % value
        raise CompileError(name)

    def binary(self, operation, kind, left, right, literal=False):
        if operation == 'rsub':
            return wrap32('%s - %s' % (right, left))
        if kind in ('float', 'double'):
            convert = '_FV' if kind == 'float' else '_DV'
            left = '%s(%s)' % (convert, left)
            right = '%s(%s)' % (convert, right)
            if operation == 'div':
                expression = '_FDIV(%s, %s)' % (left, right)
            elif operation == 'rem':
                expression = '_FREM(%s, %s)' % (left, right)
            else:
                expression = '%s %s %s' % (left, {'add': '+', 'sub': '-', 'mul': '*'}[operation], right)
            return '_F32(%s)' % expression if kind == 'float' else '(%s)' % expression
        wrap = wrap32 if kind == 'int' else wrap64
        bits = 31 if kind == 'int' else 63
        mask = _INT_MASK if kind == 'int' else _LONG_MASK
        if operation == 'add':
            return wrap('%s + %s' % (left, right))
        if operation == 'sub':
            return wrap('%s - %s' % (left, right))
        if operation == 'mul':
            return wrap('%s * %s' % (left, right))
        if operation == 'div':
            return '_%sDIV(%s, %s)' % ('I' if kind == 'int' else 'L', left, right)
        if operation == 'rem':
            return '_%sREM(%s, %s)' % ('I' if kind == 'int' else 'L', left, right)
        if operation == 'and':
            return '(%s & %s)' % (left, right)
        if operation == 'or':
            return '(%s | %s)' % (left, right)
        if operation == 'xor':
            return '(%s ^ %s)' % (left, right)
        if operation == 'shl':
            return wrap('%s << (%s & %d)' % (left, right, bits))
        if operation == 'shr':
            return '(%s >> (%s & %d))' % (left, right, bits)
        if operation == 'ushr':
            return wrap('(%s & %d) >> (%s & %d)' % (left, mask, right, bits))
        raise CompileError('%s-%s' % (operation, kind))
