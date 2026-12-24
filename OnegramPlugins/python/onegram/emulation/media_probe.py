import os


def _native(path):
    from onegram import objc
    from onegram.native import native_views, uikit
    if not native_views.available():
        return None
    result = {}
    url = uikit.cls('NSURL').send('fileURLWithPath:', path)
    if uikit.has_class('AVURLAsset'):
        asset = uikit.cls('AVURLAsset').send('URLAssetWithURL:options:', url, None)
        if asset is not None:
            duration = asset.send('duration')
            if getattr(duration, 'timescale', 0):
                result['duration'] = float(duration.value) / float(duration.timescale)
            tracks = asset.send('tracksWithMediaType:', objc.ns_string('vide'))
            if tracks is not None and tracks.send('count') > 0:
                track = tracks.send('objectAtIndex:', 0)
                size = track.send('naturalSize')
                transform = track.send('preferredTransform')
                width, height = abs(size.width), abs(size.height)
                if abs(transform.b) == 1.0 and abs(transform.c) == 1.0:
                    width, height = height, width
                result['width'], result['height'] = int(width), int(height)
            metadata = asset.send('commonMetadata')
            if metadata is not None:
                for index in range(metadata.send('count')):
                    item = metadata.send('objectAtIndex:', index)
                    key = objc.to_python(item.send('commonKey')) if item.responds('commonKey') else None
                    value = item.send('stringValue') if item.responds('stringValue') else None
                    if value is None:
                        continue
                    if key == 'title':
                        result['title'] = objc.to_python(value)
                    elif key == 'artist':
                        result['performer'] = objc.to_python(value)
    if 'width' not in result:
        image = uikit.image_from_file(path)
        if image is not None:
            result['width'], result['height'] = uikit.image_size_px(image)
    return result


def _png(data):
    if data[:8] == b'\x89PNG\r\n\x1a\n' and data[12:16] == b'IHDR':
        return int.from_bytes(data[16:20], 'big'), int.from_bytes(data[20:24], 'big')
    return None


def _jpeg(data):
    if data[:2] != b'\xff\xd8':
        return None
    index = 2
    while index + 9 < len(data):
        if data[index] != 0xFF:
            index += 1
            continue
        marker = data[index + 1]
        length = int.from_bytes(data[index + 2:index + 4], 'big')
        if marker in (0xC0, 0xC1, 0xC2):
            height = int.from_bytes(data[index + 5:index + 7], 'big')
            width = int.from_bytes(data[index + 7:index + 9], 'big')
            return width, height
        index += 2 + length
    return None


def probe(path):
    path = str(path)
    if not os.path.isfile(path):
        return {}
    native = _native(path)
    if native is not None:
        return native
    with open(path, 'rb') as handle:
        head = handle.read(262144)
    size = _png(head) or _jpeg(head)
    if size is not None:
        return {'width': size[0], 'height': size[1]}
    return {}
