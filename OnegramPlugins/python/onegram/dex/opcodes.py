FORMAT_SIZES = {'10x': 1, '12x': 1, '11n': 1, '11x': 1, '10t': 1, '20t': 2, '22x': 2, '21t': 2, '21s': 2, '21h': 2, '21c': 2, '23x': 2,
                '22b': 2, '22t': 2, '22s': 2, '22c': 2, '30t': 3, '32x': 3, '31i': 3, '31t': 3, '31c': 3, '35c': 3, '3rc': 3,
                '45cc': 4, '4rcc': 4, '51l': 5}

_TABLE = [
    (0x00, 'nop', '10x'), (0x01, 'move', '12x'), (0x02, 'move/from16', '22x'), (0x03, 'move/16', '32x'),
    (0x04, 'move-wide', '12x'), (0x05, 'move-wide/from16', '22x'), (0x06, 'move-wide/16', '32x'),
    (0x07, 'move-object', '12x'), (0x08, 'move-object/from16', '22x'), (0x09, 'move-object/16', '32x'),
    (0x0a, 'move-result', '11x'), (0x0b, 'move-result-wide', '11x'), (0x0c, 'move-result-object', '11x'), (0x0d, 'move-exception', '11x'),
    (0x0e, 'return-void', '10x'), (0x0f, 'return', '11x'), (0x10, 'return-wide', '11x'), (0x11, 'return-object', '11x'),
    (0x12, 'const/4', '11n'), (0x13, 'const/16', '21s'), (0x14, 'const', '31i'), (0x15, 'const/high16', '21h'),
    (0x16, 'const-wide/16', '21s'), (0x17, 'const-wide/32', '31i'), (0x18, 'const-wide', '51l'), (0x19, 'const-wide/high16', '21h'),
    (0x1a, 'const-string', '21c'), (0x1b, 'const-string/jumbo', '31c'), (0x1c, 'const-class', '21c'),
    (0x1d, 'monitor-enter', '11x'), (0x1e, 'monitor-exit', '11x'), (0x1f, 'check-cast', '21c'), (0x20, 'instance-of', '22c'),
    (0x21, 'array-length', '12x'), (0x22, 'new-instance', '21c'), (0x23, 'new-array', '22c'), (0x24, 'filled-new-array', '35c'),
    (0x25, 'filled-new-array/range', '3rc'), (0x26, 'fill-array-data', '31t'), (0x27, 'throw', '11x'),
    (0x28, 'goto', '10t'), (0x29, 'goto/16', '20t'), (0x2a, 'goto/32', '30t'), (0x2b, 'packed-switch', '31t'), (0x2c, 'sparse-switch', '31t'),
    (0x2d, 'cmpl-float', '23x'), (0x2e, 'cmpg-float', '23x'), (0x2f, 'cmpl-double', '23x'), (0x30, 'cmpg-double', '23x'), (0x31, 'cmp-long', '23x'),
    (0x32, 'if-eq', '22t'), (0x33, 'if-ne', '22t'), (0x34, 'if-lt', '22t'), (0x35, 'if-ge', '22t'), (0x36, 'if-gt', '22t'), (0x37, 'if-le', '22t'),
    (0x38, 'if-eqz', '21t'), (0x39, 'if-nez', '21t'), (0x3a, 'if-ltz', '21t'), (0x3b, 'if-gez', '21t'), (0x3c, 'if-gtz', '21t'), (0x3d, 'if-lez', '21t'),
    (0x44, 'aget', '23x'), (0x45, 'aget-wide', '23x'), (0x46, 'aget-object', '23x'), (0x47, 'aget-boolean', '23x'), (0x48, 'aget-byte', '23x'),
    (0x49, 'aget-char', '23x'), (0x4a, 'aget-short', '23x'), (0x4b, 'aput', '23x'), (0x4c, 'aput-wide', '23x'), (0x4d, 'aput-object', '23x'),
    (0x4e, 'aput-boolean', '23x'), (0x4f, 'aput-byte', '23x'), (0x50, 'aput-char', '23x'), (0x51, 'aput-short', '23x'),
    (0x52, 'iget', '22c'), (0x53, 'iget-wide', '22c'), (0x54, 'iget-object', '22c'), (0x55, 'iget-boolean', '22c'), (0x56, 'iget-byte', '22c'),
    (0x57, 'iget-char', '22c'), (0x58, 'iget-short', '22c'), (0x59, 'iput', '22c'), (0x5a, 'iput-wide', '22c'), (0x5b, 'iput-object', '22c'),
    (0x5c, 'iput-boolean', '22c'), (0x5d, 'iput-byte', '22c'), (0x5e, 'iput-char', '22c'), (0x5f, 'iput-short', '22c'),
    (0x60, 'sget', '21c'), (0x61, 'sget-wide', '21c'), (0x62, 'sget-object', '21c'), (0x63, 'sget-boolean', '21c'), (0x64, 'sget-byte', '21c'),
    (0x65, 'sget-char', '21c'), (0x66, 'sget-short', '21c'), (0x67, 'sput', '21c'), (0x68, 'sput-wide', '21c'), (0x69, 'sput-object', '21c'),
    (0x6a, 'sput-boolean', '21c'), (0x6b, 'sput-byte', '21c'), (0x6c, 'sput-char', '21c'), (0x6d, 'sput-short', '21c'),
    (0x6e, 'invoke-virtual', '35c'), (0x6f, 'invoke-super', '35c'), (0x70, 'invoke-direct', '35c'), (0x71, 'invoke-static', '35c'),
    (0x72, 'invoke-interface', '35c'), (0x74, 'invoke-virtual/range', '3rc'), (0x75, 'invoke-super/range', '3rc'),
    (0x76, 'invoke-direct/range', '3rc'), (0x77, 'invoke-static/range', '3rc'), (0x78, 'invoke-interface/range', '3rc'),
    (0x7b, 'neg-int', '12x'), (0x7c, 'not-int', '12x'), (0x7d, 'neg-long', '12x'), (0x7e, 'not-long', '12x'), (0x7f, 'neg-float', '12x'),
    (0x80, 'neg-double', '12x'), (0x81, 'int-to-long', '12x'), (0x82, 'int-to-float', '12x'), (0x83, 'int-to-double', '12x'),
    (0x84, 'long-to-int', '12x'), (0x85, 'long-to-float', '12x'), (0x86, 'long-to-double', '12x'), (0x87, 'float-to-int', '12x'),
    (0x88, 'float-to-long', '12x'), (0x89, 'float-to-double', '12x'), (0x8a, 'double-to-int', '12x'), (0x8b, 'double-to-long', '12x'),
    (0x8c, 'double-to-float', '12x'), (0x8d, 'int-to-byte', '12x'), (0x8e, 'int-to-char', '12x'), (0x8f, 'int-to-short', '12x'),
    (0xfa, 'invoke-polymorphic', '45cc'), (0xfb, 'invoke-polymorphic/range', '4rcc'), (0xfc, 'invoke-custom', '35c'),
    (0xfd, 'invoke-custom/range', '3rc'), (0xfe, 'const-method-handle', '21c'), (0xff, 'const-method-type', '21c'),
]

BINARY = ['add', 'sub', 'mul', 'div', 'rem', 'and', 'or', 'xor', 'shl', 'shr', 'ushr']
FLOAT_BINARY = ['add', 'sub', 'mul', 'div', 'rem']
LIT16 = ['add', 'rsub', 'mul', 'div', 'rem', 'and', 'or', 'xor']
LIT8 = ['add', 'rsub', 'mul', 'div', 'rem', 'and', 'or', 'xor', 'shl', 'shr', 'ushr']


def _build():
    table = {}
    for opcode, name, form in _TABLE:
        table[opcode] = (name, form)
    for index, operation in enumerate(BINARY):
        table[0x90 + index] = ('%s-int' % operation, '23x')
        table[0x9b + index] = ('%s-long' % operation, '23x')
        table[0xb0 + index] = ('%s-int/2addr' % operation, '12x')
        table[0xbb + index] = ('%s-long/2addr' % operation, '12x')
    for index, operation in enumerate(FLOAT_BINARY):
        table[0xa6 + index] = ('%s-float' % operation, '23x')
        table[0xab + index] = ('%s-double' % operation, '23x')
        table[0xc6 + index] = ('%s-float/2addr' % operation, '12x')
        table[0xcb + index] = ('%s-double/2addr' % operation, '12x')
    for index, operation in enumerate(LIT16):
        table[0xd0 + index] = ('%s-int/lit16' % operation, '22s')
    for index, operation in enumerate(LIT8):
        table[0xd8 + index] = ('%s-int/lit8' % operation, '22b')
    return table


OPCODES = _build()


def _s4(value):
    value &= 0xf
    return value - 16 if value & 0x8 else value


def _s8(value):
    value &= 0xff
    return value - 256 if value & 0x80 else value


def _s16(value):
    value &= 0xffff
    return value - 65536 if value & 0x8000 else value


def _s32(value):
    value &= 0xffffffff
    return value - (1 << 32) if value & 0x80000000 else value


def _s64(value):
    value &= 0xffffffffffffffff
    return value - (1 << 64) if value & 0x8000000000000000 else value


class Instruction(object):
    __slots__ = ('pc', 'op', 'name', 'size', 'a', 'b', 'c', 'registers', 'index2')

    def __init__(self, pc, op, name, size, a=None, b=None, c=None, registers=None, index2=None):
        self.pc = pc
        self.op = op
        self.name = name
        self.size = size
        self.a = a
        self.b = b
        self.c = c
        self.registers = registers
        self.index2 = index2

    def __repr__(self):
        return '%04x: %s a=%r b=%r c=%r regs=%r' % (self.pc, self.name, self.a, self.b, self.c, self.registers)


class Payload(object):
    __slots__ = ('kind', 'values', 'size', 'width')

    def __init__(self, kind, values, size, width=0):
        self.kind = kind
        self.values = values
        self.size = size
        self.width = width


class DecodeError(Exception):
    pass


def payload(insns, pc):
    ident = insns[pc]
    if ident == 0x0100:
        count = insns[pc + 1]
        first = _s32(insns[pc + 2] | (insns[pc + 3] << 16))
        targets = [_s32(insns[pc + 4 + 2 * index] | (insns[pc + 5 + 2 * index] << 16)) for index in range(count)]
        return Payload('packed', (first, targets), 4 + 2 * count)
    if ident == 0x0200:
        count = insns[pc + 1]
        keys = [_s32(insns[pc + 2 + 2 * index] | (insns[pc + 3 + 2 * index] << 16)) for index in range(count)]
        base = pc + 2 + 2 * count
        targets = [_s32(insns[base + 2 * index] | (insns[base + 1 + 2 * index] << 16)) for index in range(count)]
        return Payload('sparse', list(zip(keys, targets)), 2 + 4 * count)
    if ident == 0x0300:
        width = insns[pc + 1]
        count = insns[pc + 2] | (insns[pc + 3] << 16)
        total = (count * width + 1) // 2
        raw = bytearray()
        for unit in insns[pc + 4:pc + 4 + total]:
            raw.append(unit & 0xff)
            raw.append(unit >> 8)
        values = [int.from_bytes(raw[index * width:(index + 1) * width], 'little', signed=True) for index in range(count)]
        return Payload('array', values, 4 + total, width)
    raise DecodeError('Not a payload at %04x' % pc)


def decode(insns):
    result = []
    pc = 0
    total = len(insns)
    while pc < total:
        unit = insns[pc]
        op = unit & 0xff
        if op == 0 and unit != 0:
            pc += payload(insns, pc).size
            continue
        entry = OPCODES.get(op)
        if entry is None:
            raise DecodeError('Unknown opcode 0x%02x at %04x' % (op, pc))
        name, form = entry
        size = FORMAT_SIZES[form]
        high = unit >> 8
        if form == '10x':
            instruction = Instruction(pc, op, name, size)
        elif form == '12x':
            instruction = Instruction(pc, op, name, size, high & 0xf, high >> 4)
        elif form == '11n':
            instruction = Instruction(pc, op, name, size, high & 0xf, _s4(high >> 4))
        elif form == '11x':
            instruction = Instruction(pc, op, name, size, high)
        elif form == '10t':
            instruction = Instruction(pc, op, name, size, _s8(high))
        elif form == '20t':
            instruction = Instruction(pc, op, name, size, _s16(insns[pc + 1]))
        elif form == '22x':
            instruction = Instruction(pc, op, name, size, high, insns[pc + 1])
        elif form in ('21t', '21s'):
            instruction = Instruction(pc, op, name, size, high, _s16(insns[pc + 1]))
        elif form == '21h':
            instruction = Instruction(pc, op, name, size, high, _s16(insns[pc + 1]))
        elif form == '21c':
            instruction = Instruction(pc, op, name, size, high, insns[pc + 1])
        elif form == '23x':
            second = insns[pc + 1]
            instruction = Instruction(pc, op, name, size, high, second & 0xff, second >> 8)
        elif form == '22b':
            second = insns[pc + 1]
            instruction = Instruction(pc, op, name, size, high, second & 0xff, _s8(second >> 8))
        elif form in ('22t', '22s'):
            instruction = Instruction(pc, op, name, size, high & 0xf, high >> 4, _s16(insns[pc + 1]))
        elif form == '22c':
            instruction = Instruction(pc, op, name, size, high & 0xf, high >> 4, insns[pc + 1])
        elif form == '30t':
            instruction = Instruction(pc, op, name, size, _s32(insns[pc + 1] | (insns[pc + 2] << 16)))
        elif form == '32x':
            instruction = Instruction(pc, op, name, size, insns[pc + 1], insns[pc + 2])
        elif form in ('31i', '31t'):
            instruction = Instruction(pc, op, name, size, high, _s32(insns[pc + 1] | (insns[pc + 2] << 16)))
        elif form == '31c':
            instruction = Instruction(pc, op, name, size, high, insns[pc + 1] | (insns[pc + 2] << 16))
        elif form in ('35c', '45cc'):
            count = high >> 4
            g = high & 0xf
            third = insns[pc + 2]
            registers = [third & 0xf, (third >> 4) & 0xf, (third >> 8) & 0xf, third >> 12, g][:count]
            instruction = Instruction(pc, op, name, size, count, insns[pc + 1], registers=registers,
                                      index2=insns[pc + 3] if form == '45cc' else None)
        elif form in ('3rc', '4rcc'):
            first = insns[pc + 2]
            instruction = Instruction(pc, op, name, size, high, insns[pc + 1], registers=list(range(first, first + high)),
                                      index2=insns[pc + 3] if form == '4rcc' else None)
        elif form == '51l':
            value = insns[pc + 1] | (insns[pc + 2] << 16) | (insns[pc + 3] << 32) | (insns[pc + 4] << 48)
            instruction = Instruction(pc, op, name, size, high, _s64(value))
        else:
            raise DecodeError('Unsupported format %s' % form)
        result.append(instruction)
        pc += size
    return result
