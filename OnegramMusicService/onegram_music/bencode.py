MAXIMUM_DEPTH = 32


class BencodeError(ValueError):
    pass


def _integer(data, start, delimiter):
    end = data.find(delimiter, start)
    if end < 0 or end == start:
        raise BencodeError("unterminated integer")
    digits = data[start:end]
    negative = digits.startswith(b"-")
    body = digits[1:] if negative else digits
    if not body.isdigit() or (body.startswith(b"0") and len(body) > 1) or (negative and body == b"0"):
        raise BencodeError("malformed integer")
    return (-int(body) if negative else int(body)), end + 1


def _decode(data, position, depth):
    if depth > MAXIMUM_DEPTH or position >= len(data):
        raise BencodeError("truncated value")
    kind = data[position:position + 1]
    if kind == b"i":
        return _integer(data, position + 1, b"e")
    if kind == b"l":
        position += 1
        items = []
        while data[position:position + 1] != b"e":
            item, position = _decode(data, position, depth + 1)
            items.append(item)
        return items, position + 1
    if kind == b"d":
        position += 1
        items = {}
        while data[position:position + 1] != b"e":
            key, position = _decode(data, position, depth + 1)
            if not isinstance(key, bytes) or key in items:
                raise BencodeError("invalid dictionary key")
            items[key], position = _decode(data, position, depth + 1)
        return items, position + 1
    length, position = _integer(data, position, b":")
    if length < 0 or position + length > len(data):
        raise BencodeError("truncated string")
    return bytes(data[position:position + length]), position + length


def decode_prefix(data):
    return _decode(data, 0, 0)


def decode(data):
    value, end = _decode(data, 0, 0)
    if end != len(data):
        raise BencodeError("trailing data")
    return value


def encode(value):
    if isinstance(value, bool):
        raise BencodeError("booleans are not bencodable")
    if isinstance(value, int):
        return b"i%de" % value
    if isinstance(value, str):
        value = value.encode("utf-8")
    if isinstance(value, bytes):
        return b"%d:%s" % (len(value), value)
    if isinstance(value, (list, tuple)):
        return b"l" + b"".join(encode(item) for item in value) + b"e"
    if isinstance(value, dict):
        keys = sorted((key.encode("utf-8") if isinstance(key, str) else key, item) for key, item in value.items())
        return b"d" + b"".join(encode(key) + encode(item) for key, item in keys) + b"e"
    raise BencodeError("cannot bencode %r" % type(value))
