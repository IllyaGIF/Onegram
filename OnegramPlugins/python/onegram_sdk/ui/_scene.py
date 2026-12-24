import hashlib
import json
import math
import os
import re
import threading
from collections import OrderedDict

from onegram import sdk_ui
from onegram_sdk import _core


class SceneError(ValueError):
    pass


_KINDS = frozenset(('group', 'image', 'video', 'mesh_image', 'gradient', 'shape', 'text', 'particles', 'spectrum', 'backdrop'))
_BLENDS = frozenset(('normal', 'multiply', 'screen', 'add', 'darken', 'lighten', 'overlay'))
_FILTERS = {'blur': (0, 32), 'brightness': (0, 4), 'contrast': (0, 4),
            'saturate': (0, 4), 'grayscale': (0, 1), 'hue-rotate': (-360, 360),
            'invert': (0, 1), 'opacity': (0, 1), 'sepia': (0, 1)}
_ANIMATIONS = frozenset(('position', 'scale', 'rotation', 'opacity', 'color', 'frame',
                         'stroke_width', 'corner_radius', 'birth_rate', 'velocity', 'gravity',
                         'scatter', 'swirl', 'chaos', 'particle_scale', 'particle_spin'))
_FORMATS = frozenset(('png', 'jpg', 'jpeg', 'webp', 'apng', 'gif', 'tgs', 'webm'))


def _error(path, message):
    raise SceneError('%s: %s' % (path, message))


def _number(value, path, minimum=None, maximum=None):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        _error(path, 'expected a finite number')
    try:
        result = float(value)
    except (OverflowError, ValueError):
        _error(path, 'expected a finite number')
    if not math.isfinite(result):
        _error(path, 'expected a finite number')
    if minimum is not None and result < minimum or maximum is not None and result > maximum:
        _error(path, 'number out of range')
    return result


def _vector(value, length, path, minimum=None, maximum=None):
    if not isinstance(value, (list, tuple)) or len(value) != length:
        _error(path, 'expected %d numbers' % length)
    return [_number(item, '%s[%d]' % (path, index), minimum, maximum)
            for index, item in enumerate(value)]


def _color(value, path):
    if not isinstance(value, str) or len(value) not in (7, 9) or not value.startswith('#'):
        _error(path, 'expected #RRGGBB or #RRGGBBAA')
    try:
        int(value[1:], 16)
    except ValueError:
        _error(path, 'invalid hexadecimal color')
    return value.upper()


def _string(value, path, maximum=256):
    if not isinstance(value, str) or len(value) > maximum or '\0' in value:
        _error(path, 'invalid string')
    return value


def _keys(value, allowed, required, path):
    if not isinstance(value, dict):
        _error(path, 'expected an object')
    extra = set(value) - set(allowed)
    missing = set(required) - set(value)
    if extra:
        _error(path, 'unknown fields: %s' % ', '.join(sorted(map(str, extra))))
    if missing:
        _error(path, 'missing fields: %s' % ', '.join(sorted(missing)))


def _animation(value, path):
    _keys(value, ('property', 'times', 'values', 'duration', 'repeat', 'autoreverse', 'offset'),
          ('property', 'times', 'values', 'duration'), path)
    prop = value['property']
    if prop not in _ANIMATIONS:
        _error(path + '.property', 'unsupported animation property')
    times = value['times']
    values = value['values']
    if not isinstance(times, (list, tuple)) or not 2 <= len(times) <= 32:
        _error(path + '.times', 'expected 2–32 key times')
    if not isinstance(values, (list, tuple)) or len(values) != len(times):
        _error(path + '.values', 'keyframe count mismatch')
    times = [_number(x, path + '.times', 0, 1) for x in times]
    if times[0] != 0 or times[-1] != 1 or any(a >= b for a, b in zip(times, times[1:])):
        _error(path + '.times', 'key times must increase from 0 to 1')
    if prop == 'position':
        converted = [_vector(v, 2, path + '.values', -4096, 4096) for v in values]
    elif prop == 'frame':
        converted = [_vector(v, 4, path + '.values', -4096, 4096) for v in values]
        if any(v[2] <= 0 or v[3] <= 0 or v[2] > 2048 or v[3] > 2048 for v in converted):
            _error(path + '.values', 'frame dimensions out of range')
    elif prop == 'color':
        converted = [_color(v, path + '.values') for v in values]
    else:
        ranges = {'opacity': (0, 1), 'scale': (-32, 32), 'stroke_width': (0, 256),
                  'corner_radius': (0, 1024), 'birth_rate': (0, 50), 'velocity': (-400, 400),
                  'gravity': (-400, 400), 'scatter': (0, 180), 'swirl': (-10, 10),
                  'chaos': (0, 1), 'particle_scale': (.01, 4), 'particle_spin': (-15, 15)}
        bounds = ranges.get(prop, (-10000, 10000))
        converted = [_number(v, path + '.values', *bounds) for v in values]
    repeat = value.get('repeat', 1)
    if repeat != 'forever':
        repeat = _number(repeat, path + '.repeat', 1, 10000)
    if not isinstance(value.get('autoreverse', False), bool):
        _error(path + '.autoreverse', 'expected boolean')
    result = {'property': prop, 'times': times, 'values': converted,
              'duration': _number(value['duration'], path + '.duration', 0.01, 3600),
              'repeat': repeat, 'autoreverse': value.get('autoreverse', False)}
    offset = _number(value.get('offset', 0), path + '.offset', 0, 86400)
    if offset > 0:
        result['offset'] = offset
    return result


def _filters(value, path):
    if isinstance(value, str):
        if len(value) > 4096:
            _error(path, 'CSS filter description exceeds 4096 characters')
        entries = []
        remaining = value.strip()
        while remaining:
            match = re.match(r'^([a-z-]+)\(([^()]*)\)\s*', remaining, re.I)
            if match is None:
                _error(path, 'invalid CSS filter syntax')
            name, arguments = match.group(1).lower(), match.group(2).strip()
            if name == 'drop-shadow':
                tokens = arguments.split()
                if len(tokens) not in (3, 4):
                    _error(path, 'drop-shadow requires dx dy blur and optional color')
                try:
                    numbers = [float(token[:-2] if token.endswith('px') else token) for token in tokens[:3]]
                except ValueError:
                    _error(path, 'invalid drop-shadow dimensions')
                entry = {'type': name, 'x': numbers[0], 'y': numbers[1], 'radius': numbers[2],
                         'color': tokens[3] if len(tokens) == 4 else '#000000'}
            else:
                if name not in _FILTERS:
                    _error(path, 'unsupported CSS filter')
                if name == 'hue-rotate':
                    arguments = arguments[:-3] if arguments.endswith('deg') else arguments
                elif name == 'blur':
                    arguments = arguments[:-2] if arguments.endswith('px') else arguments
                elif arguments.endswith('%'):
                    try:
                        arguments = str(float(arguments[:-1]) / 100)
                    except ValueError:
                        _error(path, 'invalid CSS percentage')
                try:
                    entry = {'type': name, 'amount': float(arguments)}
                except ValueError:
                    _error(path, 'invalid CSS filter amount')
            entries.append(entry)
            remaining = remaining[match.end():]
        value = entries
    if not isinstance(value, (list, tuple)) or len(value) > 8:
        _error(path, 'expected up to eight CSS filters')
    result = []
    for index, entry in enumerate(value):
        at = '%s[%d]' % (path, index)
        if not isinstance(entry, dict):
            _error(at, 'expected a filter object')
        name = entry.get('type')
        if name == 'drop-shadow':
            _keys(entry, ('type', 'x', 'y', 'radius', 'color'), ('type', 'x', 'y', 'radius'), at)
            result.append({'type': name,
                           'x': _number(entry['x'], at + '.x', -64, 64),
                           'y': _number(entry['y'], at + '.y', -64, 64),
                           'radius': _number(entry['radius'], at + '.radius', 0, 32),
                           'color': _color(entry.get('color', '#000000'), at + '.color')})
        elif name == 'tint':
            _keys(entry, ('type', 'color'), ('type', 'color'), at)
            result.append({'type': name, 'color': _color(entry['color'], at + '.color')})
        elif name in _FILTERS:
            _keys(entry, ('type', 'amount'), ('type', 'amount'), at)
            low, high = _FILTERS[name]
            result.append({'type': name, 'amount': _number(entry['amount'], at + '.amount', low, high)})
        else:
            _error(at + '.type', 'unsupported CSS filter')
    return result


def _transform(value, path):
    if not isinstance(value, dict):
        _error(path, 'expected a transform')
    _keys(value, ('rotation', 'scale', 'anchor'), (), path)
    result = {'rotation': _number(value.get('rotation', 0), path + '.rotation', -3600, 3600),
              'scale': _vector(value.get('scale', [1, 1]), 2, path + '.scale', -16, 16),
              'anchor': _vector(value.get('anchor', [.5, .5]), 2, path + '.anchor', 0, 1)}
    if abs(result['scale'][0]) < 1e-4 or abs(result['scale'][1]) < 1e-4:
        _error(path + '.scale', 'scale must not collapse the layer')
    return result


def _node(value, path, depth, counter):
    if depth > 8:
        _error(path, 'scene nesting exceeds 8 levels')
    counter[0] += 1
    if counter[0] > 64:
        _error(path, 'scene contains more than 64 layers')
    base = ('kind', 'frame', 'opacity', 'blend', 'animations', 'mask', 'filters', 'transform')
    allowed = {
        'group': ('children',),
        'backdrop': ('radius',),
        'image': ('path', 'format', 'fit', 'pixelated'),
        'video': ('path', 'format', 'fit'),
        'mesh_image': ('path', 'format', 'vertices', 'uvs', 'triangles', 'glow', 'glow_radius', 'glow_color'),
        'gradient': ('mode', 'colors', 'locations', 'start', 'end', 'center', 'radius', 'angle'),
        'shape': ('shape', 'fill', 'stroke', 'stroke_width', 'corner_radius', 'corner_radii',
                  'stroke_colors', 'stroke_start', 'stroke_end', 'points', 'closed'),
        'text': ('text', 'font_size', 'color', 'align', 'font', 'weight', 'truncate', 'wrap',
                 'letter_spacing', 'line_height', 'italic', 'underline', 'strikethrough', 'family'),
        'spectrum': ('color', 'bars'),
        'particles': ('image', 'birth_rate', 'lifetime', 'velocity', 'scale', 'spin', 'color',
                      'gravity', 'scatter', 'swirl', 'chaos', 'course', 'flow', 'twinkle', 'field',
                      'physics', 'frame_params'),
    }
    if not isinstance(value, dict) or value.get('kind') not in _KINDS:
        _error(path + '.kind', 'unsupported layer kind')
    kind = value['kind']
    _keys(value, base + allowed[kind], ('kind', 'frame'), path)
    result = {'kind': kind, 'frame': _vector(value['frame'], 4, path + '.frame')}
    for coordinate in result['frame'][:2]:
        if not -4096 <= coordinate <= 4096:
            _error(path + '.frame', 'position out of range')
    for dimension in result['frame'][2:]:
        if dimension > 2048:
            _error(path + '.frame', 'dimension exceeds 2048')
    if result['frame'][2] <= 0 or result['frame'][3] <= 0:
        _error(path + '.frame', 'width and height must be positive')
    if 'opacity' in value:
        result['opacity'] = _number(value['opacity'], path + '.opacity', 0, 1)
    if 'blend' in value:
        if value['blend'] not in _BLENDS:
            _error(path + '.blend', 'unsupported blend mode')
        result['blend'] = value['blend']
    if 'filters' in value:
        result['filters'] = _filters(value['filters'], path + '.filters')
    if 'transform' in value:
        result['transform'] = _transform(value['transform'], path + '.transform')
    if 'animations' in value:
        if not isinstance(value['animations'], (tuple, list)) or len(value['animations']) > 8:
            _error(path + '.animations', 'expected up to 8 animations')
        props = set()
        result['animations'] = []
        for index, animation in enumerate(value['animations']):
            converted = _animation(animation, '%s.animations[%d]' % (path, index))
            if converted['property'] == 'color' and kind not in ('shape', 'text', 'group'):
                _error(path + '.animations', 'color animation requires a shape, text, or group')
            if converted['property'] in ('stroke_width', 'corner_radius') and kind != 'shape':
                _error(path + '.animations', 'geometry animation requires a shape')
            if converted['property'] == 'corner_radius' and value.get('shape', 'rect') != 'roundrect':
                _error(path + '.animations', 'corner radius animation requires a roundrect')
            if converted['property'] == 'frame' and kind == 'shape':
                _error(path + '.animations', 'animated shape frame requires a stable shape path')
            if converted['property'] in ('birth_rate', 'velocity', 'gravity', 'scatter', 'swirl', 'chaos',
                                         'particle_scale', 'particle_spin') and kind != 'particles':
                _error(path + '.animations', 'emission animation requires particles')
            if converted['property'] in props:
                _error(path + '.animations', 'duplicate property')
            props.add(converted['property'])
            result['animations'].append(converted)
    if 'mask' in value:
        mask = value['mask']
        _keys(mask, ('shape', 'corner_radius', 'corner_radii', 'points'), ('shape',), path + '.mask')
        if mask['shape'] not in ('rect', 'ellipse', 'roundrect', 'polygon'):
            _error(path + '.mask.shape', 'unsupported mask')
        result['mask'] = {'shape': mask['shape']}
        if mask['shape'] == 'roundrect':
            result['mask']['corner_radius'] = _number(mask.get('corner_radius', 0), path + '.mask.corner_radius', 0, 1024)
            if 'corner_radii' in mask:
                result['mask']['corner_radii'] = _vector(mask['corner_radii'], 4, path + '.mask.corner_radii', 0, 1024)
        if mask['shape'] == 'polygon':
            result['mask']['points'] = _points(mask.get('points'), path + '.mask.points')
    if kind == 'group':
        children = value.get('children', ())
        if not isinstance(children, (list, tuple)):
            _error(path + '.children', 'expected layers')
        result['children'] = [_node(child, '%s.children[%d]' % (path, i), depth + 1, counter)
                              for i, child in enumerate(children)]
    elif kind == 'backdrop':
        result['radius'] = _number(value.get('radius', 8), path + '.radius', 0, 32)
    elif kind in ('image', 'mesh_image', 'video'):
        image_path = _string(value.get('path'), path + '.path', 4096)
        image_format = value.get('format', os.path.splitext(image_path)[1][1:].lower())
        if (image_format not in ('mp4', 'mov', 'm4v') if kind == 'video' else image_format not in _FORMATS):
            _error(path + '.format', 'unsupported image format')
        if kind == 'mesh_image' and image_format not in ('png', 'jpg', 'jpeg', 'webp'):
            _error(path + '.format', 'mesh textures require PNG, JPEG, or WebP')
        if not os.path.isabs(image_path) or '..' in image_path.split(os.sep):
            _error(path + '.path', 'expected a normalized absolute local path')
        result.update(path=image_path, format=image_format)
        if kind == 'mesh_image':
            vertices = value.get('vertices')
            uvs = value.get('uvs')
            triangles = value.get('triangles')
            if not isinstance(vertices, (tuple, list)) or not 3 <= len(vertices) <= 768:
                _error(path + '.vertices', 'expected 3–768 vertices')
            if not isinstance(uvs, (tuple, list)) or len(uvs) != len(vertices):
                _error(path + '.uvs', 'texture coordinate count mismatch')
            result['vertices'] = [_vector(item, 2, path + '.vertices', -3, 4) for item in vertices]
            result['uvs'] = [_vector(item, 2, path + '.uvs', 0, 1) for item in uvs]
            if not isinstance(triangles, (list, tuple)) or not 1 <= len(triangles) <= 1024:
                _error(path + '.triangles', 'expected 1–1024 triangles')
            result['triangles'] = []
            visible = 0
            for index, tri in enumerate(triangles):
                if not isinstance(tri, (list, tuple)) or len(tri) != 3 or any(
                        isinstance(i, bool) or not isinstance(i, int) or i < 0 or i >= len(vertices) for i in tri):
                    _error(path + '.triangles[%d]' % index, 'invalid vertex indices')
                a, b, c = [result['vertices'][i] for i in tri]
                u, v, w = [result['uvs'][i] for i in tri]
                area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
                uv_area = (v[0] - u[0]) * (w[1] - u[1]) - (w[0] - u[0]) * (v[1] - u[1])
                if abs(uv_area) < 1e-8:
                    _error(path + '.triangles[%d]' % index, 'degenerate mesh triangle')
                if abs(area) >= 1e-8:
                    visible += 1
                result['triangles'].append(list(tri))
            if visible == 0:
                _error(path + '.triangles', 'degenerate mesh geometry')
            result['glow'] = _number(value.get('glow', 0), path + '.glow', 0, 1)
            result['glow_radius'] = _number(value.get('glow_radius', 4), path + '.glow_radius', 0, 64)
            result['glow_color'] = _color(value.get('glow_color', '#FFFFFF'), path + '.glow_color')
        else:
            fit = value.get('fit', 'contain')
            if fit not in ('contain', 'cover', 'stretch'):
                _error(path + '.fit', 'unsupported image fit')
            result['fit'] = fit
            if 'pixelated' in value:
                if not isinstance(value['pixelated'], bool):
                    _error(path + '.pixelated', 'expected a boolean')
                result['pixelated'] = value['pixelated']
    elif kind == 'gradient':
        mode = value.get('mode', 'linear')
        if mode not in ('linear', 'radial', 'conic'):
            _error(path + '.mode', 'unsupported gradient')
        colors = value.get('colors')
        if not isinstance(colors, (list, tuple)) or not 2 <= len(colors) <= 8:
            _error(path + '.colors', 'expected 2–8 colors')
        result.update(mode=mode, colors=[_color(c, path + '.colors') for c in colors],
                      start=_vector(value.get('start', [0, 0]), 2, path + '.start', 0, 1),
                      end=_vector(value.get('end', [1, 1]), 2, path + '.end', 0, 1),
                      center=_vector(value.get('center', [.5, .5]), 2, path + '.center', 0, 1),
                      radius=_number(value.get('radius', .75), path + '.radius', .001, 4))
        if mode == 'conic':
            result['angle'] = _number(value.get('angle', 0), path + '.angle', -360, 360)
        if 'locations' in value:
            loc = _vector(value['locations'], len(colors), path + '.locations', 0, 1)
            if any(a > b for a, b in zip(loc, loc[1:])):
                _error(path + '.locations', 'locations must be sorted')
            result['locations'] = loc
    elif kind == 'shape':
        shape = value.get('shape', 'rect')
        if shape not in ('rect', 'roundrect', 'ellipse', 'polygon'):
            _error(path + '.shape', 'unsupported shape')
        result['shape'] = shape
        if 'fill' in value:
            result['fill'] = _color(value['fill'], path + '.fill')
        if 'stroke' in value:
            result['stroke'] = _color(value['stroke'], path + '.stroke')
        result['stroke_width'] = _number(value.get('stroke_width', 0), path + '.stroke_width', 0, 256)
        result['corner_radius'] = _number(value.get('corner_radius', 0), path + '.corner_radius', 0, 1024)
        if 'corner_radii' in value:
            if shape != 'roundrect':
                _error(path + '.corner_radii', 'individual corners require a roundrect')
            result['corner_radii'] = _vector(value['corner_radii'], 4, path + '.corner_radii', 0, 1024)
        if 'stroke_colors' in value:
            colors = value['stroke_colors']
            if not isinstance(colors, (list, tuple)) or not 2 <= len(colors) <= 8:
                _error(path + '.stroke_colors', 'expected 2–8 colors')
            result['stroke_colors'] = [_color(item, path + '.stroke_colors') for item in colors]
            result['stroke_start'] = _vector(value.get('stroke_start', [0, 0]), 2, path + '.stroke_start', 0, 1)
            result['stroke_end'] = _vector(value.get('stroke_end', [1, 1]), 2, path + '.stroke_end', 0, 1)
        elif 'stroke_start' in value or 'stroke_end' in value:
            _error(path + '.stroke_colors', 'stroke direction requires gradient colors')
        if shape == 'polygon':
            result['points'] = _points(value.get('points'), path + '.points')
            if 'closed' in value:
                if not isinstance(value['closed'], bool):
                    _error(path + '.closed', 'expected a boolean')
                result['closed'] = value['closed']
        elif 'closed' in value:
            _error(path + '.closed', 'only polygons can be open')
    elif kind == 'text':
        result['text'] = _string(value.get('text'), path + '.text', 2048)
        result['font_size'] = _number(value.get('font_size', 14), path + '.font_size', 4, 144)
        result['color'] = _color(value.get('color', '#FFFFFF'), path + '.color')
        if 'font' in value:
            font_path = _string(value['font'], path + '.font', 4096)
            if not os.path.isabs(font_path) or '..' in font_path.split(os.sep) or os.path.splitext(font_path)[1].lower() not in ('.ttf', '.otf'):
                _error(path + '.font', 'expected a normalized absolute TTF or OTF path')
            result['font'] = font_path
        if value.get('align', 'left') not in ('left', 'center', 'right'):
            _error(path + '.align', 'unsupported text alignment')
        result['align'] = value.get('align', 'left')
        if 'weight' in value:
            result['weight'] = _number(value['weight'], path + '.weight', 100, 900)
        if 'truncate' in value:
            if not isinstance(value['truncate'], bool):
                _error(path + '.truncate', 'expected a boolean')
            result['truncate'] = value['truncate']
        if 'wrap' in value:
            if not isinstance(value['wrap'], bool):
                _error(path + '.wrap', 'expected a boolean')
            result['wrap'] = value['wrap']
        if 'letter_spacing' in value:
            result['letter_spacing'] = _number(value['letter_spacing'], path + '.letter_spacing', -64, 64)
        if 'line_height' in value:
            result['line_height'] = _number(value['line_height'], path + '.line_height', 0, 512)
        for flag in ('italic', 'underline', 'strikethrough'):
            if flag in value:
                if not isinstance(value[flag], bool):
                    _error(path + '.' + flag, 'expected a boolean')
                result[flag] = value[flag]
        if 'family' in value:
            if value['family'] not in ('sans-serif', 'serif', 'monospace'):
                _error(path + '.family', 'unsupported font family')
            result['family'] = value['family']
    elif kind == 'spectrum':
        result['color'] = _color(value.get('color', '#FFFFFF'), path + '.color')
        bars = value.get('bars', 16)
        if isinstance(bars, bool) or not isinstance(bars, int) or not 4 <= bars <= 16:
            _error(path + '.bars', 'expected 4–16 bands')
        result['bars'] = bars
    elif kind == 'particles':
        if 'image' in value:
            image_path = _string(value['image'], path + '.image', 4096)
            if not os.path.isabs(image_path) or '..' in image_path.split(os.sep):
                _error(path + '.image', 'expected a normalized absolute local path')
            result['image'] = image_path
        for field, low, high, default in [('birth_rate', 0, 50, 3), ('lifetime', .05, 30, 4),
                                          ('velocity', -400, 400, 25), ('scale', .01, 4, .4),
                                          ('spin', -15, 15, 0), ('gravity', -400, 400, 0),
                                          ('scatter', 0, 180, 0), ('swirl', -10, 10, 0),
                                          ('chaos', 0, 1, 0), ('course', -180, 180, 0),
                                          ('twinkle', 0, 1, 0), ('field', 0, 1, 1)]:
            result[field] = _number(value.get(field, default), path + '.' + field, low, high)
        if value.get('flow', 'course') not in ('course', 'out', 'in'):
            _error(path + '.flow', 'unsupported particle flow')
        result['flow'] = value.get('flow', 'course')
        result['color'] = _color(value.get('color', '#FFFFFF'), path + '.color')
        if 'physics' in value:
            if value['physics'] != 'frame':
                _error(path + '.physics', 'unsupported particle physics')
            if 'image' not in result:
                _error(path + '.image', 'frame particles require a source image')
            parameters = value.get('frame_params')
            limits = {'repeat': (1, 64), 'speed': (10, 400), 'field': (0, 200),
                      'spread': (2, 400), 'width': (1, 200), 'scale': (10, 2000),
                      'course': (0, 359), 'scatter': (0, 180), 'flow': (0, 2),
                      'swirl': (0, 100), 'chaos': (0, 100), 'gravity': (-100, 100),
                      'twinkle': (0, 100), 'turn': (-719, 719), 'twist': (-720, 720),
                      'orbit': (-719, 719), 'at': (0, 1), 'x': (-.5, 1.5),
                      'y': (-.5, 1.5), 'opacity': (0, 1)}
            _keys(parameters, limits, ('repeat', 'speed', 'field', 'spread', 'width', 'scale'),
                  path + '.frame_params')
            result['physics'] = 'frame'
            result['frame_params'] = {key: _number(number, path + '.frame_params.' + key, *limits[key])
                                      for key, number in parameters.items()}
        elif 'frame_params' in value:
            _error(path + '.frame_params', 'frame parameters require frame physics')
    if result.get('blend', 'normal') != 'normal' and (
            result.get('animations') or kind in ('particles', 'spectrum') or
            kind == 'image' and result.get('format') not in ('png', 'jpg', 'jpeg', 'webp') or
            kind == 'group' and any(_has_motion(child) for child in result['children'])):
        _error(path + '.blend', 'blend composition requires a static subtree')
    if result.get('filters') and (kind in ('group', 'particles', 'spectrum', 'video', 'backdrop') or
                                  kind == 'image' and result.get('format') not in ('png', 'jpg', 'jpeg', 'webp') or
                                  kind == 'shape' and result.get('stroke_colors')):
        _error(path + '.filters', 'pixel filters require a static rasterizable layer')
    if result.get('filters') and any(animation['property'] not in ('position', 'scale', 'rotation', 'opacity')
                                     for animation in result.get('animations', ())):
        _error(path + '.filters', 'filtered content animations require explicit scene updates')
    return result


def _has_motion(node):
    return bool(node.get('animations')) or node['kind'] in ('particles', 'spectrum', 'backdrop', 'video') or (
        node['kind'] == 'image' and node['format'] not in ('png', 'jpg', 'jpeg')) or (
        node['kind'] == 'group' and any(_has_motion(child) for child in node['children']))


def _has_blend(node):
    return node.get('blend', 'normal') != 'normal' or (
        node['kind'] == 'group' and any(_has_blend(child) for child in node['children']))


def _points(value, path):
    if not isinstance(value, (tuple, list)) or not 3 <= len(value) <= 64:
        _error(path, 'expected 3–64 points')
    return [_vector(point, 2, path, 0, 1) for point in value]


class Scene:
    __slots__ = ('_source', '_digest')

    def __init__(self, description):
        _keys(description, ('size', 'layers'), ('size', 'layers'), 'scene')
        size = _vector(description['size'], 2, 'scene.size', 1, 2048)
        layers = description['layers']
        if not isinstance(layers, (list, tuple)):
            _error('scene.layers', 'expected layers')
        counter = [0]
        parsed = {'size': size, 'layers': [_node(node, 'scene.layers[%d]' % index, 0, counter)
                                             for index, node in enumerate(layers)]}
        if any(_has_blend(node) for node in parsed['layers']) and any(
                _has_motion(node) for node in parsed['layers']):
            _error('scene.layers', 'static blend composition cannot contain animated layers')
        self._source = json.dumps(parsed, separators=(',', ':'), sort_keys=True, ensure_ascii=False)
        self._digest = hashlib.sha256(self._source.encode('utf-8')).hexdigest()

    @property
    def digest(self):
        return self._digest

    @property
    def description(self):
        return json.loads(self._source)

    def mount(self, parent):
        handle = SceneMount(self)
        handle._start(parent)
        try:
            _core.add_cleanup(handle.remove)
        except _core.PluginContextError:
            pass
        return handle


class SceneMount:
    def __init__(self, scene):
        self._scene = scene
        self._lock = threading.Lock()
        self._active = True
        self._native = None
        self._update_pending = False

    def _start(self, parent):
        from onegram import objc

        def add():
            with self._lock:
                if not self._active:
                    return
                value = self._scene.description
                value['digest'] = self._scene.digest
                description = objc.to_foundation(value)
                cls = objc.ObjCClass('OGPluginSDKDecoration')
                view = cls.send('sceneViewWithDescription:', description)
                if view is None:
                    return
                view.send('setFrame:', parent.send('bounds'))
                view.send('setAutoresizingMask:', 18)
                parent.send('addSubview:', view)
                self._native = view

        sdk_ui.port().post_to_main(add)

    @staticmethod
    def _structure(nodes):
        return tuple((node['kind'], node.get('shape'), node.get('mode'), node.get('format'),
                      node.get('path'), node.get('image'), node.get('physics'),
                      node.get('frame_params', {}).get('repeat'), bool(node.get('filters')),
                      repr(node.get('transform')),
                      SceneMount._structure(node.get('children', ()))) for node in nodes)

    def update(self, scene):
        from onegram import objc
        if not isinstance(scene, Scene):
            scene = Scene(scene)
        with self._lock:
            if not self._active:
                raise SceneError('cannot update a removed scene')
            before = self._scene.description
            after = scene.description
            if before['size'] != after['size'] or self._structure(before['layers']) != self._structure(after['layers']):
                raise SceneError('in-place scene updates require unchanged layer structure and assets')
            if any(_has_blend(node) for node in before['layers']) != any(
                    _has_blend(node) for node in after['layers']):
                raise SceneError('in-place scene updates cannot switch compositing pipelines')
            self._scene = scene
            if self._update_pending:
                return self
            self._update_pending = True
        def apply():
            with self._lock:
                self._update_pending = False
                if not self._active or self._native is None:
                    return
                value = self._scene.description
                value['digest'] = self._scene.digest
                self._native.send('updateDescription:', objc.to_foundation(value))
        sdk_ui.port().post_to_main(apply)
        return self

    def set_layer(self, index, **fields):
        if isinstance(index, bool) or not isinstance(index, int):
            raise SceneError('layer index must be an integer')
        with self._lock:
            description = self._scene.description
        if index < 0 or index >= len(description['layers']):
            raise SceneError('layer index is out of range')
        if set(fields) - {'frame', 'opacity', 'text', 'fill', 'stroke', 'stroke_width', 'corner_radius',
                          'corner_radii', 'stroke_colors', 'stroke_start', 'stroke_end',
                          'colors', 'locations', 'center', 'radius', 'angle', 'filters', 'animations'}:
            raise SceneError('unsupported dynamic layer field')
        description['layers'][index].update(fields)
        return self.update(Scene(description))

    def remove(self):
        with self._lock:
            if not self._active:
                return
            self._active = False

        def detach():
            with self._lock:
                if self._native is not None:
                    self._native.send('stop')
                    self._native = None

        sdk_ui.port().post_to_main(detach)


_HOST_ADVANCE = {'sans-serif': .55, 'serif': .52, 'monospace': .6}
_measured = OrderedDict()
_measured_lock = threading.Lock()


def measure_text(text, font_size=14, weight=400, family='sans-serif', font=None, letter_spacing=0, italic=False):
    layer = {'kind': 'text', 'frame': [0, 0, 1, 1], 'text': text, 'font_size': font_size, 'weight': weight,
             'family': family, 'letter_spacing': letter_spacing, 'italic': italic}
    if font is not None:
        layer['font'] = font
    description = Scene({'size': [1, 1], 'layers': [layer]}).description['layers'][0]
    key = json.dumps(description, sort_keys=True)
    with _measured_lock:
        if key in _measured:
            _measured.move_to_end(key)
            return _measured[key]
    from onegram import objc
    if objc.available():
        measured = objc.to_python(objc.ObjCClass('OGPluginSceneView').send(
            'textWidthForDescription:', objc.to_foundation(description)))
        width = float(measured or 0)
    else:
        advance = _HOST_ADVANCE[description['family']] * (1.06 if description['weight'] >= 600 else 1)
        width = sum(description['font_size'] * (advance * (.35 if character == ' ' else 1))
                    + description['letter_spacing'] for character in description['text'])
    with _measured_lock:
        _measured[key] = width
        while len(_measured) > 512:
            _measured.popitem(last=False)
    return width

