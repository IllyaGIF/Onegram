import re

APP_VERSION = '12.10.6'
APP_VERSION_CODE = 66999
SDK_VERSION = '1.4.6.5'

_CONSTRAINT = re.compile(r'^\s*(>=|<=|==|!=|>|<|=)?\s*([0-9][0-9A-Za-z.+-]*)\s*$')
_NUMBER = re.compile(r'\d+')


def version_key(text):
    numbers = [int(part) for part in _NUMBER.findall(str(text).split('-', 1)[0].split('+', 1)[0])]
    while numbers and numbers[-1] == 0:
        numbers.pop()
    return tuple(numbers)


def compare(left, right):
    a = version_key(left)
    b = version_key(right)
    return (a > b) - (a < b)


def satisfies(version, expression):
    if expression is None:
        return True
    expression = str(expression).strip()
    if not expression:
        return True
    for clause in expression.split(','):
        clause = clause.strip()
        if not clause:
            continue
        match = _CONSTRAINT.match(clause)
        if match is None:
            raise ValueError('Invalid version constraint: %r' % clause)
        operator, target = match.groups()
        result = compare(version, target)
        operator = operator or '>='
        if operator == '>=' and result < 0:
            return False
        if operator == '<=' and result > 0:
            return False
        if operator == '>' and result <= 0:
            return False
        if operator == '<' and result >= 0:
            return False
        if operator in ('==', '=') and result != 0:
            return False
        if operator == '!=' and result == 0:
            return False
    return True
