import struct

from onegram import jvm
from onegram.dex import opcodes

try:
    import _onegram_dex
except ImportError:
    _onegram_dex = None

_BINARY = ('add', 'sub', 'mul', 'div', 'rem', 'and', 'or', 'xor', 'shl', 'shr', 'ushr')
_COMPARE = ('eq', 'ne', 'lt', 'ge', 'gt', 'le')
_UNARY = {'neg-int': 39, 'not-int': 40, 'int-to-byte': 41, 'int-to-char': 42, 'int-to-short': 43}
_INT_PARAMETERS = frozenset(('I', 'Z', 'B', 'S', 'C'))


def compile_method(method):
    if _onegram_dex is None or method.code is None or method.code.tries or method.proto.return_type != 'I':
        return None
    if any(parameter not in _INT_PARAMETERS for parameter in method.proto.parameters):
        return None
    code = method.code
    if code.registers > 256 or len(code.insns) > 8192:
        return None
    instructions = opcodes.decode(code.insns)
    if not instructions or len(instructions) > 4096:
        return None
    positions = {instruction.pc: index for index, instruction in enumerate(instructions)}
    program = []
    reads = []
    writes = []
    successors = []
    backward = False
    for index, instruction in enumerate(instructions):
        name = instruction.name
        a, b, c = instruction.a, instruction.b, instruction.c
        incoming = ()
        destination = None
        targets = (index + 1,)
        if name in ('const/4', 'const/16', 'const'):
            operation, b, c = 0, b, 0
            destination = a
        elif name == 'const/high16':
            operation, b, c = 0, opcodes._s32(b << 16), 0
            destination = a
        elif name in ('move', 'move/from16', 'move/16'):
            operation, c = 1, 0
            incoming, destination = (b,), a
        elif name == 'return':
            operation, b, c = 2, 0, 0
            incoming, targets = (a,), ()
        elif name.startswith('goto'):
            target = positions.get(instruction.pc + a)
            if target is None:
                return None
            operation, a, b, c = 3, 0, 0, target
            targets = (target,)
        elif name.startswith('if-'):
            zero = name.endswith('z')
            comparison = name[3:-1] if zero else name[3:]
            if comparison not in _COMPARE:
                return None
            target = positions.get(instruction.pc + (b if zero else c))
            if target is None:
                return None
            operation = (10 if zero else 4) + _COMPARE.index(comparison)
            incoming = (a,) if zero else (a, b)
            b, c = 0 if zero else b, target
            targets = (index + 1, target)
        elif name in _UNARY:
            operation, c = _UNARY[name], 0
            incoming, destination = (b,), a
        else:
            kind = name.split('-', 1)
            if len(kind) != 2 or not kind[1].startswith('int'):
                return None
            binary, suffix = kind
            if binary == 'rsub' and suffix in ('int', 'int/lit8', 'int/lit16'):
                operation = 38
                incoming, destination = (b,), a
            elif binary in _BINARY and suffix in ('int', 'int/2addr', 'int/lit8', 'int/lit16'):
                if suffix == 'int/2addr':
                    b, c = a, b
                literal = suffix in ('int/lit8', 'int/lit16')
                operation = (27 if literal else 16) + _BINARY.index(binary)
                incoming, destination = (b,) if literal else (b, c), a
            else:
                return None
        used = incoming + (() if destination is None else (destination,))
        if any(register < 0 or register >= code.registers for register in used):
            return None
        program.append((operation, a, b, c))
        reads.append(sum(1 << register for register in set(incoming)))
        writes.append(0 if destination is None else 1 << destination)
        successors.append(targets)
        backward = backward or any(target <= index for target in targets)
    if not backward and len(program) < 24:
        return None
    if program[-1][0] not in (2, 3):
        return None
    reachable = set()
    pending = [0]
    predecessors = [set() for _ in program]
    while pending:
        node = pending.pop()
        if node in reachable:
            continue
        if node < 0 or node >= len(program):
            return None
        reachable.add(node)
        for target in successors[node]:
            if target < 0 or target >= len(program):
                return None
            predecessors[target].add(node)
            pending.append(target)
    first = code.registers - code.ins + (not method.static)
    parameters = len(method.proto.parameters)
    if first < 0 or first + parameters > code.registers:
        return None
    initial = ((1 << parameters) - 1) << first
    full = (1 << code.registers) - 1
    assigned = [full] * len(program)
    available = [full] * len(program)
    changed = True
    ordered = sorted(reachable)
    while changed:
        changed = False
        for node in ordered:
            before = initial if node == 0 else full
            if node != 0:
                for parent in predecessors[node]:
                    before &= assigned[parent]
            after = before | writes[node]
            available[node] = before
            if after != assigned[node]:
                assigned[node] = after
                changed = True
    if any(reads[node] & ~available[node] for node in reachable):
        return None
    exception = jvm.find_class('java.lang.ArithmeticException')._python_class
    payload = b''.join(struct.pack('<iiii', *instruction) for instruction in program)
    return _onegram_dex.compile(payload, code.registers, first, parameters, not method.static, exception)
