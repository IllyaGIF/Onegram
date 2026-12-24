import struct
import threading

TAG_TTCF = b'ttcf'
SFNT_VERSIONS = (b'\x00\x01\x00\x00', b'OTTO', b'true')
USE_TYPO_METRICS = 1 << 7
HEAD_INTEGER_PPEM = 1 << 3
MVAR_TAGS = ('hasc', 'hdsc', 'hlgp', 'undo', 'unds', 'stro', 'strs', 'xhgt', 'cpht')


def _u16(data, offset):
    return struct.unpack_from('>H', data, offset)[0]


def _s16(data, offset):
    return struct.unpack_from('>h', data, offset)[0]


def _u32(data, offset):
    return struct.unpack_from('>I', data, offset)[0]


def _fixed(data, offset):
    return struct.unpack_from('>i', data, offset)[0] / 65536.0


def _f2dot14(data, offset):
    return struct.unpack_from('>h', data, offset)[0] / 16384.0


def font_count(data):
    if len(data) < 12:
        return 0
    if data[:4] == TAG_TTCF:
        return _u32(data, 8)
    return 1 if data[:4] in SFNT_VERSIONS else 0


def table_directory(data, index):
    if len(data) < 12:
        raise ValueError('font data is too short')
    base = 0
    if data[:4] == TAG_TTCF:
        count = _u32(data, 8)
        if not 0 <= index < count:
            raise ValueError('ttc index %d out of range' % index)
        base = _u32(data, 12 + 4 * index)
    elif index != 0:
        raise ValueError('ttc index %d out of range' % index)
    if data[base:base + 4] not in SFNT_VERSIONS:
        raise ValueError('unknown sfnt version')
    tables = {}
    for position in range(_u16(data, base + 4)):
        record = base + 12 + 16 * position
        tag = data[record:record + 4].decode('latin-1')
        offset, length = _u32(data, record + 8), _u32(data, record + 12)
        if offset + length > len(data):
            raise ValueError('table %s exceeds font data' % tag)
        tables[tag] = (offset, length)
    return tables


def tag_value(tag):
    return struct.unpack('>I', tag.encode('latin-1'))[0]


def tag_string(value):
    return struct.pack('>I', value & 0xffffffff).decode('latin-1')


class Axis(object):
    __slots__ = ('tag', 'minimum', 'default', 'maximum', 'name_id', 'name')

    def __init__(self, tag, minimum, default, maximum, name_id, name):
        self.tag = tag
        self.minimum = minimum
        self.default = default
        self.maximum = maximum
        self.name_id = name_id
        self.name = name


class Metrics(object):
    __slots__ = ('top', 'ascent', 'descent', 'bottom', 'leading', 'x_min', 'x_max', 'underline_thickness', 'underline_position',
                 'strikeout_thickness', 'strikeout_position', 'underline_valid', 'strikeout_valid')

    def __init__(self, **values):
        for key in self.__slots__:
            setattr(self, key, values[key])


class SfntFont(object):
    def __init__(self, reader):
        self._reader = reader
        self._lock = threading.Lock()
        self._cache = {}

    @staticmethod
    def from_data(data, index):
        directory = table_directory(data, index)
        view = memoryview(data)

        def reader(tag):
            entry = directory.get(tag)
            if entry is None:
                return None
            return bytes(view[entry[0]:entry[0] + entry[1]])
        font = SfntFont(reader)
        font._cache['__tags__'] = frozenset(directory)
        return font

    def table(self, tag):
        key = 'table:' + tag
        if key in self._cache:
            return self._cache[key]
        data = self._reader(tag)
        with self._lock:
            self._cache[key] = data
        return data

    def has_table(self, tag):
        tags = self._cache.get('__tags__')
        if tags is not None:
            return tag in tags
        return self.table(tag) is not None

    def _memo(self, key, compute):
        if key in self._cache:
            return self._cache[key]
        value = compute()
        with self._lock:
            self._cache[key] = value
        return value

    @property
    def head(self):
        def compute():
            data = self.table('head')
            if data is None or len(data) < 54:
                return {'upem': 1000, 'flags': 0, 'bbox': (0, 0, 0, 0)}
            return {'upem': _u16(data, 18) or 1000, 'flags': _u16(data, 16),
                    'bbox': (_s16(data, 36), _s16(data, 38), _s16(data, 40), _s16(data, 42))}
        return self._memo('head', compute)

    @property
    def upem(self):
        return self.head['upem']

    @property
    def hhea(self):
        def compute():
            data = self.table('hhea')
            if data is None or len(data) < 36:
                return {'ascender': 0, 'descender': 0, 'line_gap': 0}
            return {'ascender': _s16(data, 4), 'descender': _s16(data, 6), 'line_gap': _s16(data, 8)}
        return self._memo('hhea', compute)

    @property
    def os2(self):
        def compute():
            data = self.table('OS/2')
            if data is None or len(data) < 68:
                return None
            values = {'version': _u16(data, 0), 'weight': _u16(data, 4), 'strikeout_size': _s16(data, 26), 'strikeout_position': _s16(data, 28),
                      'fs_selection': _u16(data, 62), 'typo_ascender': 0, 'typo_descender': 0, 'typo_line_gap': 0, 'win_ascent': 0,
                      'win_descent': 0}
            if len(data) >= 78:
                values.update(typo_ascender=_s16(data, 68), typo_descender=_s16(data, 70), typo_line_gap=_s16(data, 72),
                              win_ascent=_u16(data, 74), win_descent=_u16(data, 76))
            return values
        return self._memo('os2', compute)

    @property
    def post(self):
        def compute():
            data = self.table('post')
            if data is None or len(data) < 12:
                return {'underline_position': 0, 'underline_thickness': 0}
            return {'underline_position': _s16(data, 8), 'underline_thickness': _s16(data, 10)}
        return self._memo('post', compute)

    @property
    def glyph_count(self):
        def compute():
            data = self.table('maxp')
            return _u16(data, 4) if data is not None and len(data) >= 6 else 0
        return self._memo('glyph_count', compute)

    @property
    def has_outlines(self):
        return self.has_table('glyf') or self.has_table('CFF ') or self.has_table('CFF2')

    @property
    def is_color(self):
        return self.has_table('CBDT') or self.has_table('sbix') or self.has_table('COLR')

    @property
    def is_bitmap_only(self):
        return not self.has_outlines and (self.has_table('CBDT') or self.has_table('EBDT') or self.has_table('sbix'))

    def name(self, name_id):
        names = self._memo('names', self._parse_names)
        return names.get(name_id)

    def _parse_names(self):
        data = self.table('name')
        result = {}
        if data is None or len(data) < 6:
            return result
        count, storage = _u16(data, 2), _u16(data, 4)
        ranked = {}
        for position in range(count):
            record = 6 + 12 * position
            if record + 12 > len(data):
                break
            platform, encoding, language, name_id, length, offset = struct.unpack_from('>HHHHHH', data, record)
            raw = data[storage + offset:storage + offset + length]
            if platform == 3 and encoding in (0, 1, 10):
                rank = 0 if language == 0x409 else 1
                text = raw.decode('utf-16-be', 'replace')
            elif platform == 0:
                rank = 2
                text = raw.decode('utf-16-be', 'replace')
            elif platform == 1 and encoding == 0:
                rank = 3
                text = raw.decode('mac-roman', 'replace')
            else:
                continue
            if name_id not in ranked or rank < ranked[name_id]:
                ranked[name_id] = rank
                result[name_id] = text
        return result

    @property
    def postscript_name(self):
        return self.name(6)

    @property
    def family_name(self):
        return self.name(16) or self.name(1)

    @property
    def axes(self):
        return self._memo('axes', self._parse_axes)

    def _parse_axes(self):
        data = self.table('fvar')
        if data is None or len(data) < 16 or _u16(data, 0) != 1:
            return ()
        offset, count, size = _u16(data, 4), _u16(data, 8), _u16(data, 10)
        axes = []
        for position in range(count):
            record = offset + size * position
            if record + 20 > len(data):
                break
            name_id = _u16(data, record + 18)
            axes.append(Axis(data[record:record + 4].decode('latin-1'), _fixed(data, record + 4), _fixed(data, record + 8),
                             _fixed(data, record + 12), name_id, self.name(name_id)))
        return tuple(axes)

    def supported_axes(self):
        return frozenset(tag_value(axis.tag) for axis in self.axes)

    def _avar(self):
        data = self.table('avar')
        if data is None or len(data) < 8 or _u16(data, 0) != 1:
            return ()
        maps = []
        position = 8
        for _index in range(_u16(data, 6)):
            pairs = []
            for _pair in range(_u16(data, position)):
                pairs.append((_f2dot14(data, position + 2), _f2dot14(data, position + 4)))
                position += 4
            position += 2
            maps.append(tuple(pairs))
        return tuple(maps)

    def normalized_coordinates(self, variations):
        axes = self.axes
        if not axes:
            return ()
        avar = self._memo('avar', self._avar)
        result = []
        for index, axis in enumerate(axes):
            value = variations.get(axis.tag, axis.default)
            value = min(max(value, axis.minimum), axis.maximum)
            if value < axis.default:
                normalized = (value - axis.default) / (axis.default - axis.minimum) if axis.default != axis.minimum else 0.0
            elif value > axis.default:
                normalized = (value - axis.default) / (axis.maximum - axis.default) if axis.maximum != axis.default else 0.0
            else:
                normalized = 0.0
            if index < len(avar) and avar[index]:
                normalized = _segment_map(avar[index], normalized)
            result.append(round(normalized * 16384.0) / 16384.0)
        return tuple(result)

    def _mvar(self):
        data = self.table('MVAR')
        if data is None or len(data) < 12 or _u16(data, 0) != 1:
            return None
        record_size, record_count, store_offset = _u16(data, 6), _u16(data, 8), _u16(data, 10)
        records = {}
        for position in range(record_count):
            record = 12 + record_size * position
            records[data[record:record + 4].decode('latin-1')] = (_u16(data, record + 4), _u16(data, record + 6))
        return records, _VariationStore(data, store_offset) if store_offset else None

    def metric_deltas(self, coordinates):
        if not any(coordinates):
            return {}
        parsed = self._memo('mvar', self._mvar)
        if parsed is None or parsed[1] is None:
            return {}
        records, store = parsed
        return {tag: store.delta(outer, inner, coordinates) for tag, (outer, inner) in records.items() if tag in MVAR_TAGS}

    def cmap(self):
        return self._memo('cmap', self._parse_cmap)

    def variation_sequences(self):
        return self._memo('uvs', self._parse_uvs)

    def _cmap_subtables(self):
        data = self.table('cmap')
        if data is None or len(data) < 4:
            return data, []
        subtables = []
        for position in range(_u16(data, 2)):
            record = 4 + 8 * position
            if record + 8 > len(data):
                break
            platform, encoding, offset = _u16(data, record), _u16(data, record + 2), _u32(data, record + 4)
            if offset + 2 <= len(data):
                subtables.append((platform, encoding, offset, _u16(data, offset)))
        return data, subtables

    def _parse_cmap(self):
        data, subtables = self._cmap_subtables()
        ranking = {(3, 10, 12): 0, (0, 6, 12): 1, (0, 4, 12): 2, (3, 10, 13): 3, (0, 3, 4): 4, (3, 1, 4): 5, (0, 4, 4): 6, (0, 1, 4): 7,
                   (0, 0, 4): 8, (0, 2, 4): 9, (3, 0, 4): 10, (1, 0, 6): 11, (1, 0, 0): 12}
        best = None
        for platform, encoding, offset, form in subtables:
            rank = ranking.get((platform, encoding, form))
            if rank is not None and (best is None or rank < best[0]):
                best = (rank, offset, form, platform == 3 and encoding == 0)
        if best is None:
            return {}
        _rank, offset, form, symbol = best
        mapping = {}
        if form == 4:
            _cmap_format4(data, offset, mapping)
        elif form in (12, 13):
            _cmap_format12(data, offset, mapping, form == 13)
        elif form == 6:
            first, count = _u16(data, offset + 6), _u16(data, offset + 8)
            for position in range(count):
                glyph = _u16(data, offset + 10 + 2 * position)
                if glyph:
                    mapping[first + position] = glyph
        elif form == 0:
            for code in range(256):
                glyph = data[offset + 6 + code]
                if glyph:
                    mapping[code] = glyph
        if symbol:
            for code in [code for code in mapping if 0xf000 <= code <= 0xf0ff]:
                mapping.setdefault(code - 0xf000, mapping[code])
        return mapping

    def _parse_uvs(self):
        data, subtables = self._cmap_subtables()
        result = {}
        for platform, encoding, offset, form in subtables:
            if (platform, encoding, form) != (0, 5, 14):
                continue
            count = _u32(data, offset + 6)
            for position in range(count):
                record = offset + 10 + 11 * position
                selector = int.from_bytes(data[record:record + 3], 'big')
                default_offset, non_default_offset = _u32(data, record + 3), _u32(data, record + 7)
                defaults = []
                mapping = {}
                if default_offset:
                    base = offset + default_offset
                    for entry in range(_u32(data, base)):
                        start = int.from_bytes(data[base + 4 + 4 * entry:base + 7 + 4 * entry], 'big')
                        defaults.append((start, start + data[base + 7 + 4 * entry]))
                if non_default_offset:
                    base = offset + non_default_offset
                    for entry in range(_u32(data, base)):
                        item = base + 4 + 5 * entry
                        mapping[int.from_bytes(data[item:item + 3], 'big')] = _u16(data, item + 3)
                result[selector] = (tuple(defaults), mapping)
            break
        return result

    def glyph_for(self, code):
        return self.cmap().get(code, 0)

    def has_variation_glyph(self, code, selector):
        entry = self.variation_sequences().get(selector)
        if entry is None:
            return False
        defaults, mapping = entry
        if code in mapping:
            return mapping[code] != 0
        return any(start <= code <= end for start, end in defaults) and code in self.cmap()

    def variation_glyph(self, code, selector):
        entry = self.variation_sequences().get(selector)
        if entry is None:
            return 0
        defaults, mapping = entry
        if code in mapping:
            return mapping[code]
        if any(start <= code <= end for start, end in defaults):
            return self.glyph_for(code)
        return 0

    def analyze_style(self):
        os2 = self.os2
        if os2 is None:
            return 400, False
        return os2['weight'], bool(os2['fs_selection'] & 1)

    def bitmap_line_metrics(self):
        return self._memo('cblc', self._parse_cblc)

    def _parse_cblc(self):
        data = self.table('CBLC') or self.table('EBLC')
        if data is None or len(data) < 8:
            return None
        count = _u32(data, 4)
        best = None
        for position in range(count):
            record = 8 + 48 * position
            if record + 48 > len(data):
                break
            ascender, descender = struct.unpack_from('>bb', data, record + 16)
            ppem_y = data[record + 45]
            if best is None or ppem_y > best[0]:
                best = (ppem_y, ascender, descender)
        return best

    def strike_sizes(self):
        sizes = []
        cblc = self.table('CBLC') or self.table('EBLC')
        if cblc is not None and len(cblc) >= 8:
            for position in range(_u32(cblc, 4)):
                record = 8 + 48 * position
                if record + 48 <= len(cblc):
                    sizes.append(cblc[record + 45])
        sbix = self.table('sbix')
        if sbix is not None and len(sbix) >= 8:
            for position in range(_u32(sbix, 4)):
                offset = _u32(sbix, 8 + 4 * position)
                if offset + 2 <= len(sbix):
                    sizes.append(_u16(sbix, offset))
        return tuple(sorted(set(sizes)))

    def face_metrics(self, coordinates):
        upem = float(self.upem)
        deltas = self.metric_deltas(coordinates)
        hhea = self.hhea
        os2 = self.os2
        post = self.post
        ascender = hhea['ascender'] + round(deltas.get('hasc', 0.0))
        descender = hhea['descender'] + round(deltas.get('hdsc', 0.0))
        line_gap = hhea['line_gap'] + round(deltas.get('hlgp', 0.0))
        height = ascender - descender + line_gap
        if not (ascender or descender) and os2 is not None and os2['version'] != 0xffff:
            if os2['typo_ascender'] or os2['typo_descender']:
                ascender, descender = os2['typo_ascender'], os2['typo_descender']
                height = ascender - descender + os2['typo_line_gap']
            else:
                ascender, descender = os2['win_ascent'], -os2['win_descent']
                height = ascender - descender
        strikeout_valid = os2 is not None
        strikeout_thickness = (os2['strikeout_size'] + round(deltas.get('strs', 0.0))) / upem if os2 is not None else 0.0
        strikeout_position = -(os2['strikeout_position'] + round(deltas.get('stro', 0.0))) / upem if os2 is not None else 0.0
        x_min, y_min, x_max, y_max = self.head['bbox']
        if not self.is_bitmap_only:
            if os2 is not None and os2['version'] != 0xffff and os2['fs_selection'] & USE_TYPO_METRICS:
                ascent = -os2['typo_ascender'] / upem
                descent = -os2['typo_descender'] / upem
                leading = os2['typo_line_gap'] / upem
            else:
                ascent = -ascender / upem
                descent = -descender / upem
                leading = (height + (descender - ascender)) / upem
            underline_position = post['underline_position'] + round(deltas.get('undo', 0.0))
            underline_thickness = post['underline_thickness'] + round(deltas.get('unds', 0.0))
            underline_value = -(_ft_short(underline_position - _ft_div2(underline_thickness)) + _ft_div2(underline_thickness)) / upem
            return Metrics(top=-y_max / upem, ascent=ascent, descent=descent, bottom=-y_min / upem, leading=max(leading, 0.0), x_min=x_min / upem,
                           x_max=x_max / upem, underline_thickness=underline_thickness / upem, underline_position=underline_value,
                           strikeout_thickness=strikeout_thickness, strikeout_position=strikeout_position, underline_valid=True,
                           strikeout_valid=strikeout_valid)
        if self.has_table('sbix') or self.bitmap_line_metrics() is None:
            ascent = -ascender / upem
            descent = -descender / upem
            leading = height / upem + ascent - descent
        else:
            ppem, strike_ascender, strike_descender = self.bitmap_line_metrics()
            strike_descender = -abs(strike_descender)
            ascent = -strike_ascender / float(ppem)
            descent = -strike_descender / float(ppem)
            leading = 0.0
        return Metrics(top=ascent, ascent=ascent, descent=descent, bottom=descent, leading=max(leading, 0.0), x_min=0.0, x_max=x_max / upem,
                       underline_thickness=post['underline_thickness'] / upem, underline_position=-post['underline_position'] / upem,
                       strikeout_thickness=strikeout_thickness, strikeout_position=strikeout_position, underline_valid=self.table('post') is not None,
                       strikeout_valid=strikeout_valid)


def _ft_short(value):
    value &= 0xffff
    return value - 0x10000 if value & 0x8000 else value


def _ft_div2(value):
    return int(value / 2)


def _segment_map(pairs, value):
    if len(pairs) < 2:
        return value
    if value <= pairs[0][0]:
        return pairs[0][1] + (value - pairs[0][0])
    for index in range(1, len(pairs)):
        previous, current = pairs[index - 1], pairs[index]
        if value <= current[0]:
            span = current[0] - previous[0]
            if span == 0:
                return current[1]
            return previous[1] + (value - previous[0]) * (current[1] - previous[1]) / span
    return pairs[-1][1] + (value - pairs[-1][0])


def _cmap_format4(data, offset, mapping):
    segments = _u16(data, offset + 6) // 2
    ends = offset + 14
    starts = ends + 2 * segments + 2
    deltas = starts + 2 * segments
    ranges = deltas + 2 * segments
    for segment in range(segments):
        end = _u16(data, ends + 2 * segment)
        start = _u16(data, starts + 2 * segment)
        delta = _u16(data, deltas + 2 * segment)
        range_offset = _u16(data, ranges + 2 * segment)
        if start > end:
            continue
        for code in range(start, min(end, 0xfffe) + 1):
            if range_offset == 0:
                glyph = (code + delta) & 0xffff
            else:
                address = ranges + 2 * segment + range_offset + 2 * (code - start)
                if address + 2 > len(data):
                    continue
                glyph = _u16(data, address)
                if glyph:
                    glyph = (glyph + delta) & 0xffff
            if glyph:
                mapping[code] = glyph


def _cmap_format12(data, offset, mapping, constant):
    groups = _u32(data, offset + 12)
    for group in range(groups):
        record = offset + 16 + 12 * group
        start, end, glyph = _u32(data, record), _u32(data, record + 4), _u32(data, record + 8)
        end = min(end, 0x10ffff)
        for code in range(start, end + 1):
            value = glyph if constant else glyph + code - start
            if value:
                mapping[code] = value


class _VariationStore(object):
    def __init__(self, data, offset):
        self._data = data
        self._offset = offset
        region_offset = offset + _u32(data, offset + 2)
        axis_count, region_count = _u16(data, region_offset), _u16(data, region_offset + 2)
        regions = []
        for region in range(region_count):
            base = region_offset + 4 + region * axis_count * 6
            regions.append(tuple((_f2dot14(data, base + axis * 6), _f2dot14(data, base + axis * 6 + 2), _f2dot14(data, base + axis * 6 + 4))
                                 for axis in range(axis_count)))
        self._regions = tuple(regions)
        self._items = tuple(offset + _u32(data, offset + 8 + 4 * index) for index in range(_u16(data, offset + 6)))

    def _scalar(self, region, coordinates):
        scalar = 1.0
        for axis, (start, peak, end) in enumerate(region):
            coordinate = coordinates[axis] if axis < len(coordinates) else 0.0
            if start > peak or peak > end or (start < 0 < end and peak != 0) or peak == 0:
                continue
            if coordinate < start or coordinate > end:
                return 0.0
            if coordinate == peak:
                continue
            if coordinate < peak:
                scalar *= (coordinate - start) / (peak - start)
            else:
                scalar *= (end - coordinate) / (end - peak)
        return scalar

    def delta(self, outer, inner, coordinates):
        if outer >= len(self._items):
            return 0.0
        data = self._data
        base = self._items[outer]
        item_count, word_count, index_count = _u16(data, base), _u16(data, base + 2), _u16(data, base + 4)
        if inner >= item_count:
            return 0.0
        long_words = bool(word_count & 0x8000)
        word_count &= 0x7fff
        region_indices = [_u16(data, base + 6 + 2 * index) for index in range(index_count)]
        large, small = (4, 2) if long_words else (2, 1)
        row_size = word_count * large + (index_count - word_count) * small
        row = base + 6 + 2 * index_count + inner * row_size
        total = 0.0
        position = row
        for index, region_index in enumerate(region_indices):
            if index < word_count:
                value = struct.unpack_from('>i' if long_words else '>h', data, position)[0]
                position += large
            else:
                value = struct.unpack_from('>h' if long_words else '>b', data, position)[0]
                position += small
            if value and region_index < len(self._regions):
                total += value * self._scalar(self._regions[region_index], coordinates)
        return total
