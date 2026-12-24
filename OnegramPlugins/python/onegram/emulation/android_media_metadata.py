import base64
import datetime
import os
import struct

_ID3V1_GENRES = (
    'Blues', 'Classic Rock', 'Country', 'Dance', 'Disco', 'Funk', 'Grunge', 'Hip-Hop', 'Jazz', 'Metal', 'New Age', 'Oldies', 'Other', 'Pop', 'R&B',
    'Rap', 'Reggae', 'Rock', 'Techno', 'Industrial', 'Alternative', 'Ska', 'Death Metal', 'Pranks', 'Soundtrack', 'Euro-Techno', 'Ambient',
    'Trip-Hop', 'Vocal', 'Jazz+Funk', 'Fusion', 'Trance', 'Classical', 'Instrumental', 'Acid', 'House', 'Game', 'Sound Clip', 'Gospel', 'Noise',
    'AlternRock', 'Bass', 'Soul', 'Punk', 'Space', 'Meditative', 'Instrumental Pop', 'Instrumental Rock', 'Ethnic', 'Gothic', 'Darkwave',
    'Techno-Industrial', 'Electronic', 'Pop-Folk', 'Eurodance', 'Dream', 'Southern Rock', 'Comedy', 'Cult', 'Gangsta', 'Top 40', 'Christian Rap',
    'Pop/Funk', 'Jungle', 'Native American', 'Cabaret', 'New Wave', 'Psychadelic', 'Rave', 'Showtunes', 'Trailer', 'Lo-Fi', 'Tribal', 'Acid Punk',
    'Acid Jazz', 'Polka', 'Retro', 'Musical', 'Rock & Roll', 'Hard Rock', 'Folk', 'Folk-Rock', 'National Folk', 'Swing', 'Fast Fusion', 'Bebob',
    'Latin', 'Revival', 'Celtic', 'Bluegrass', 'Avantgarde', 'Gothic Rock', 'Progressive Rock', 'Psychedelic Rock', 'Symphonic Rock', 'Slow Rock',
    'Big Band', 'Chorus', 'Easy Listening', 'Acoustic', 'Humour', 'Speech', 'Chanson', 'Opera', 'Chamber Music', 'Sonata', 'Symphony', 'Booty Bass',
    'Primus', 'Porn Groove', 'Satire', 'Slow Jam', 'Club', 'Tango', 'Samba', 'Folklore', 'Ballad', 'Power Ballad', 'Rhythmic Soul', 'Freestyle',
    'Duet', 'Punk Rock', 'Drum Solo', 'A capella', 'Euro-House', 'Dance Hall')
_MPEG_BITRATES = {
    (1, 1): (0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448),
    (1, 2): (0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384),
    (1, 3): (0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320),
    (2, 1): (0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256),
    (2, 2): (0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160),
}
_MPEG_RATES = {3: (44100, 48000, 32000), 2: (22050, 24000, 16000), 0: (11025, 12000, 8000)}
_AAC_RATES = (96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350)
_AMR_NB_SIZES = (13, 14, 16, 18, 20, 21, 27, 32, 6, 1, 1, 1, 1, 1, 1, 1)
_AMR_WB_SIZES = (18, 24, 33, 37, 41, 47, 51, 59, 61, 6, 1, 1, 1, 1, 1, 1)
_MP4_EPOCH = datetime.datetime(1904, 1, 1, tzinfo=datetime.timezone.utc)
SAMPLE_FLAG_SYNC = 1


class Sample(object):
    __slots__ = ('offset', 'size', 'time_us', 'flags', 'data')

    def __init__(self, offset, size, time_us, flags, data=None):
        self.offset = offset
        self.size = size
        self.time_us = time_us
        self.flags = flags
        self.data = data


class Track(object):
    def __init__(self, mime):
        self.mime = mime
        self.format = {'mime': mime}
        self.samples = []
        self.nal_length_size = 0
        self.handler = None

    def set(self, key, value):
        if value is not None:
            self.format[key] = value


class MediaInfo(object):
    def __init__(self, mime):
        self.mime = mime
        self.duration_us = None
        self.tags = {}
        self.picture = None
        self.tracks = []
        self.location = None
        self.date = None
        self.bitrate = None
        self.capture_framerate = None
        self.image = None

    def video_track(self):
        return next((track for track in self.tracks if track.mime.startswith('video/')), None)

    def audio_track(self):
        return next((track for track in self.tracks if track.mime.startswith('audio/')), None)


class _Reader(object):
    def __init__(self, handle, start, length):
        self.handle = handle
        self.start = start
        handle.seek(0, os.SEEK_END)
        total = handle.tell()
        self.size = max(0, min(total - start, length)) if length is not None and length >= 0 else max(0, total - start)

    def read(self, offset, count):
        if offset < 0 or offset >= self.size or count <= 0:
            return b''
        self.handle.seek(self.start + offset)
        return self.handle.read(min(count, self.size - offset))


def parse(path, offset=0, length=None):
    with open(path, 'rb') as handle:
        return parse_handle(handle, offset, length)


def parse_handle(handle, offset=0, length=None):
    reader = _Reader(handle, offset, length)
    head = reader.read(0, 64)
    for detector in (_parse_mp4, _parse_matroska, _parse_wav, _parse_ogg, _parse_flac, _parse_amr, _parse_mp3, _parse_adts, _parse_image):
        info = detector(reader, head)
        if info is not None:
            return info
    return None


def _ascii(data):
    return data.decode('latin-1')


def _boxes(reader, start, end):
    position = start
    while position + 8 <= end:
        header = reader.read(position, 16)
        if len(header) < 8:
            return
        size, kind = struct.unpack('>I4s', header[:8])
        header_size = 8
        if size == 1:
            if len(header) < 16:
                return
            size = struct.unpack('>Q', header[8:16])[0]
            header_size = 16
        elif size == 0:
            size = end - position
        if size < header_size or position + size > end:
            size = end - position
            if size < header_size:
                return
        yield _ascii(kind), position + header_size, position + size
        position += size


def _children(reader, start, end):
    return {kind: (body, stop) for kind, body, stop in _boxes(reader, start, end)}


def _parse_mp4(reader, head):
    if len(head) < 12 or head[4:8] not in (b'ftyp', b'moov', b'mdat', b'wide', b'free', b'skip'):
        return None
    brand = head[8:12] if head[4:8] == b'ftyp' else b''
    top = list(_boxes(reader, 0, reader.size))
    moov = next(((body, stop) for kind, body, stop in top if kind == 'moov'), None)
    if moov is None:
        return None
    if brand in (b'3gp4', b'3gp5', b'3gp6', b'3gs6', b'3g2a', b'3gp7'):
        container = 'video/3gpp'
    elif brand in (b'heic', b'heix', b'mif1', b'msf1', b'avif'):
        container = 'image/heif'
    elif brand in (b'qt  ',):
        container = 'video/quicktime'
    else:
        container = 'video/mp4'
    info = MediaInfo(container)
    timescale = 1000
    for kind, body, stop in _boxes(reader, *moov):
        if kind == 'mvhd':
            data = reader.read(body, 32)
            version = data[0]
            if version == 1:
                creation, _modification, timescale, duration = struct.unpack('>QQIQ', data[4:32])
            else:
                creation, _modification, timescale, duration = struct.unpack('>IIII', data[4:20])
            if timescale:
                info.duration_us = duration * 1000000 // timescale
            if creation:
                stamp = _MP4_EPOCH + datetime.timedelta(seconds=creation)
                info.date = stamp.strftime('%Y%m%dT%H%M%S.000Z')
        elif kind == 'trak':
            track = _parse_trak(reader, body, stop)
            if track is not None:
                info.tracks.append(track)
        elif kind == 'udta':
            _parse_udta(reader, body, stop, info)
        elif kind == 'meta':
            _parse_meta(reader, body, stop, info, True)
    if info.tracks and not any(track.mime.startswith('video/') for track in info.tracks):
        if container == 'video/mp4':
            info.mime = 'audio/mp4'
        elif container == 'video/3gpp':
            info.mime = 'audio/3gpp'
    durations = [track.format.get('durationUs') for track in info.tracks if track.format.get('durationUs')]
    if info.duration_us is None and durations:
        info.duration_us = max(durations)
    return info


def _full_box(reader, start, count):
    data = reader.read(start, 4 + count)
    return data[0], data[4:]


def _parse_trak(reader, start, end):
    children = _children(reader, start, end)
    if 'mdia' not in children:
        return None
    mdia = _children(reader, *children['mdia'])
    handler = None
    if 'hdlr' in mdia:
        handler = _ascii(reader.read(mdia['hdlr'][0] + 8, 4))
    media_timescale = 0
    media_duration = 0
    language = None
    if 'mdhd' in mdia:
        version, data = _full_box(reader, mdia['mdhd'][0], 32)
        if version == 1:
            _creation, _modification, media_timescale, media_duration, packed = struct.unpack('>QQIQH', data[:30])
        else:
            _creation, _modification, media_timescale, media_duration, packed = struct.unpack('>IIIIH', data[:18])
        if packed:
            language = ''.join(chr(((packed >> shift) & 0x1f) + 0x60) for shift in (10, 5, 0))
    rotation = 0
    width = height = None
    track_id = None
    if 'tkhd' in children:
        version, data = _full_box(reader, children['tkhd'][0], 92)
        if version == 1:
            track_id = struct.unpack('>I', data[16:20])[0]
            matrix_offset = 48
        else:
            track_id = struct.unpack('>I', data[8:12])[0]
            matrix_offset = 36
        matrix = struct.unpack('>9i', data[matrix_offset:matrix_offset + 36])
        a, b, c, d = matrix[0], matrix[1], matrix[3], matrix[4]
        if a == 0 and b == 65536 and c == -65536 and d == 0:
            rotation = 90
        elif a == -65536 and b == 0 and c == 0 and d == -65536:
            rotation = 180
        elif a == 0 and b == -65536 and c == 65536 and d == 0:
            rotation = 270
        width, height = struct.unpack('>II', data[matrix_offset + 36:matrix_offset + 44])
        width, height = width >> 16, height >> 16
    if 'minf' not in mdia:
        return None
    minf = _children(reader, *mdia['minf'])
    if 'stbl' not in minf:
        return None
    stbl = _children(reader, *minf['stbl'])
    if 'stsd' not in stbl:
        return None
    track = _parse_stsd(reader, stbl['stsd'][0], stbl['stsd'][1], handler)
    if track is None:
        return None
    track.handler = handler
    track.set('track-id', track_id)
    if language and language != 'und':
        track.set('language', language)
    if media_timescale:
        track.set('durationUs', media_duration * 1000000 // media_timescale)
    if track.mime.startswith('video/'):
        if rotation:
            track.set('rotation-degrees', rotation)
        if 'width' not in track.format and width:
            track.set('width', width)
            track.set('height', height)
    track.samples = _sample_table(reader, stbl, media_timescale or 1)
    if track.samples:
        track.set('max-input-size', max(sample.size for sample in track.samples) + (track.nal_length_size and 64 or 0))
        if track.mime.startswith('video/') and media_duration and media_timescale:
            track.set('frame-rate', int(round(len(track.samples) * media_timescale / float(media_duration))))
    return track


_VIDEO_ENTRIES = {'avc1': 'video/avc', 'avc3': 'video/avc', 'hvc1': 'video/hevc', 'hev1': 'video/hevc', 'mp4v': 'video/mp4v-es',
                  'av01': 'video/av01', 'vp09': 'video/x-vnd.on2.vp9', 'vp08': 'video/x-vnd.on2.vp8', 's263': 'video/3gpp',
                  'h263': 'video/3gpp', 'dvh1': 'video/dolby-vision', 'dvhe': 'video/dolby-vision', 'jpeg': 'image/jpeg', 'mjpa': 'image/jpeg'}
_AUDIO_ENTRIES = {'mp4a': 'audio/mp4a-latm', '.mp3': 'audio/mpeg', 'Opus': 'audio/opus', 'samr': 'audio/3gpp', 'sawb': 'audio/amr-wb',
                  'fLaC': 'audio/flac', 'alac': 'audio/alac', 'ac-3': 'audio/ac3', 'ec-3': 'audio/eac3', 'ac-4': 'audio/ac4',
                  'lpcm': 'audio/raw', 'sowt': 'audio/raw', 'twos': 'audio/raw', 'ulaw': 'audio/g711-mlaw', 'alaw': 'audio/g711-alaw'}


def _parse_stsd(reader, start, end, handler):
    data = reader.read(start, 8)
    count = struct.unpack('>I', data[4:8])[0]
    if count < 1:
        return None
    entry = next(_boxes(reader, start + 8, end), None)
    if entry is None:
        return None
    kind, body, stop = entry
    if kind == 'encv' or kind == 'enca':
        children = _children(reader, body + (78 if kind == 'encv' else 28), stop)
        if 'sinf' in children:
            sinf = _children(reader, *children['sinf'])
            if 'frma' in sinf:
                kind = _ascii(reader.read(sinf['frma'][0], 4))
    if kind in _VIDEO_ENTRIES:
        track = Track(_VIDEO_ENTRIES[kind])
        header = reader.read(body, 78)
        width, height = struct.unpack('>HH', header[24:28])
        track.set('width', width)
        track.set('height', height)
        for child, child_body, child_stop in _boxes(reader, body + 78, stop):
            payload = reader.read(child_body, child_stop - child_body)
            if child == 'avcC':
                _apply_avcc(track, payload)
            elif child == 'hvcC':
                _apply_hvcc(track, payload)
            elif child == 'esds':
                _apply_esds(track, payload[4:])
            elif child == 'av1C':
                track.set('csd-0', payload)
            elif child == 'vpcC':
                track.set('csd-0', payload[4:])
            elif child == 'colr' and payload[:4] == b'nclx' and len(payload) >= 11:
                primaries, transfer, matrix = struct.unpack('>HHH', payload[4:10])
                track.set('color-range', 1 if payload[10] & 0x80 else 2)
                track.set('color-standard', {1: 1, 9: 6, 5: 2, 6: 4}.get(primaries))
                track.set('color-transfer', {1: 3, 6: 3, 16: 6, 18: 7, 8: 1}.get(transfer))
        return track
    if kind in _AUDIO_ENTRIES:
        track = Track(_AUDIO_ENTRIES[kind])
        header = reader.read(body, 28)
        version = struct.unpack('>H', header[8:10])[0]
        channels, sample_size = struct.unpack('>HH', header[16:20])
        rate = struct.unpack('>I', header[24:28])[0] >> 16
        extra = 28 + (16 if version == 1 else 36 if version == 2 else 0)
        track.set('channel-count', channels)
        track.set('sample-rate', rate)
        if track.mime == 'audio/raw':
            track.set('pcm-encoding', 2 if sample_size == 16 else 3 if sample_size == 8 else 21 if sample_size == 24 else 22)
        if track.mime == 'audio/3gpp':
            track.set('sample-rate', 8000)
            track.set('channel-count', 1)
        if track.mime == 'audio/amr-wb':
            track.set('sample-rate', 16000)
            track.set('channel-count', 1)
        for child, child_body, child_stop in _boxes(reader, body + extra, stop):
            payload = reader.read(child_body, child_stop - child_body)
            if child == 'esds':
                _apply_esds(track, payload[4:])
            elif child == 'dOps' and len(payload) >= 11:
                pre_skip = struct.unpack('>H', payload[2:4])[0]
                head = b'OpusHead' + bytes([1, payload[1]]) + struct.pack('<HIhB', pre_skip, struct.unpack('>I', payload[4:8])[0],
                                                                           struct.unpack('>h', payload[8:10])[0], payload[10]) + payload[11:]
                track.set('csd-0', head)
                track.set('csd-1', struct.pack('<q', pre_skip * 1000000000 // 48000))
                track.set('csd-2', struct.pack('<q', 80000000))
                track.set('sample-rate', 48000)
            elif child == 'dfLa':
                track.set('csd-0', b'fLaC' + payload[4:])
            elif child == 'alac':
                track.set('csd-0', payload[4:])
        return track
    if kind in ('tx3g', 'wvtt', 'stpp', 'c608'):
        return Track({'tx3g': 'text/3gpp-tt', 'wvtt': 'text/vtt', 'stpp': 'application/ttml+xml', 'c608': 'text/cea-608'}[kind])
    if kind == 'mett' or handler == 'meta':
        return Track('application/octet-stream')
    return None


def _apply_avcc(track, payload):
    if len(payload) < 7:
        return
    track.nal_length_size = (payload[4] & 3) + 1
    track.set('profile', {66: 1, 77: 2, 88: 4, 100: 8, 110: 16, 122: 32, 244: 64}.get(payload[1]))
    position = 6
    sps = []
    for _index in range(payload[5] & 0x1f):
        length = struct.unpack('>H', payload[position:position + 2])[0]
        sps.append(b'\x00\x00\x00\x01' + payload[position + 2:position + 2 + length])
        position += 2 + length
    pps = []
    count = payload[position] if position < len(payload) else 0
    position += 1
    for _index in range(count):
        length = struct.unpack('>H', payload[position:position + 2])[0]
        pps.append(b'\x00\x00\x00\x01' + payload[position + 2:position + 2 + length])
        position += 2 + length
    track.set('csd-0', b''.join(sps))
    track.set('csd-1', b''.join(pps))


def _apply_hvcc(track, payload):
    if len(payload) < 23:
        return
    track.nal_length_size = (payload[21] & 3) + 1
    position = 23
    units = []
    for _array in range(payload[22]):
        position += 1
        count = struct.unpack('>H', payload[position:position + 2])[0]
        position += 2
        for _index in range(count):
            length = struct.unpack('>H', payload[position:position + 2])[0]
            units.append(b'\x00\x00\x00\x01' + payload[position + 2:position + 2 + length])
            position += 2 + length
    track.set('csd-0', b''.join(units))


def _descriptor_length(payload, position):
    length = 0
    for _index in range(4):
        if position >= len(payload):
            break
        value = payload[position]
        position += 1
        length = (length << 7) | (value & 0x7f)
        if not value & 0x80:
            break
    return length, position


def _apply_esds(track, payload):
    position = 0
    if position >= len(payload) or payload[position] != 3:
        return
    _length, position = _descriptor_length(payload, position + 1)
    flags = payload[position + 2] if position + 2 < len(payload) else 0
    position += 3
    if flags & 0x80:
        position += 2
    if flags & 0x40:
        position += 1 + payload[position]
    if flags & 0x20:
        position += 2
    if position >= len(payload) or payload[position] != 4:
        return
    _length, position = _descriptor_length(payload, position + 1)
    object_type = payload[position]
    average = struct.unpack('>I', payload[position + 9:position + 13])[0] if position + 13 <= len(payload) else 0
    position += 13
    if object_type in (0x69, 0x6b):
        track.mime = 'audio/mpeg'
        track.format['mime'] = 'audio/mpeg'
    elif object_type == 0x20 and track.mime.startswith('video/'):
        track.mime = 'video/mp4v-es'
        track.format['mime'] = track.mime
    if average:
        track.set('bitrate', average)
    if position < len(payload) and payload[position] == 5:
        length, position = _descriptor_length(payload, position + 1)
        config = payload[position:position + length]
        track.set('csd-0', config)
        if track.mime == 'audio/mp4a-latm' and len(config) >= 2:
            audio_object = config[0] >> 3
            track.set('aac-profile', audio_object)
            index = ((config[0] & 7) << 1) | (config[1] >> 7)
            if index < len(_AAC_RATES):
                track.set('sample-rate', _AAC_RATES[index])
            channels = (config[1] >> 3) & 0xf
            if channels:
                track.set('channel-count', channels)


def _table(reader, box, entry_format, entry_size, header=8):
    if box is None:
        return []
    data = reader.read(box[0], box[1] - box[0])
    count = struct.unpack('>I', data[4:8])[0]
    available = (len(data) - header) // entry_size
    count = min(count, available)
    return [struct.unpack(entry_format, data[header + index * entry_size:header + (index + 1) * entry_size]) for index in range(count)]


def _sample_table(reader, stbl, timescale):
    sizes = []
    if 'stsz' in stbl:
        data = reader.read(*_range(stbl['stsz']))
        uniform, count = struct.unpack('>II', data[4:12])
        if uniform:
            sizes = [uniform] * count
        else:
            sizes = list(struct.unpack('>%dI' % count, data[12:12 + count * 4]))
    elif 'stz2' in stbl:
        data = reader.read(*_range(stbl['stz2']))
        field = data[7]
        count = struct.unpack('>I', data[8:12])[0]
        if field == 16:
            sizes = list(struct.unpack('>%dH' % count, data[12:12 + count * 2]))
        elif field == 8:
            sizes = list(data[12:12 + count])
        else:
            sizes = []
            for index in range(count):
                byte = data[12 + index // 2]
                sizes.append(byte >> 4 if index % 2 == 0 else byte & 0xf)
    if 'stco' in stbl:
        offsets = [entry[0] for entry in _table(reader, stbl['stco'], '>I', 4)]
    elif 'co64' in stbl:
        offsets = [entry[0] for entry in _table(reader, stbl['co64'], '>Q', 8)]
    else:
        offsets = []
    chunks = _table(reader, stbl.get('stsc'), '>III', 12)
    deltas = _table(reader, stbl.get('stts'), '>II', 8)
    composition = _table(reader, stbl.get('ctts'), '>Ii', 8)
    sync = None
    if 'stss' in stbl:
        sync = set(entry[0] - 1 for entry in _table(reader, stbl['stss'], '>I', 4))
    samples = []
    sample_index = 0
    for chunk_index, offset in enumerate(offsets):
        per_chunk = 0
        for position, (first, count, _description) in enumerate(chunks):
            following = chunks[position + 1][0] if position + 1 < len(chunks) else None
            if first - 1 <= chunk_index and (following is None or chunk_index < following - 1):
                per_chunk = count
                break
        for _index in range(per_chunk):
            if sample_index >= len(sizes):
                break
            size = sizes[sample_index]
            samples.append(Sample(offset, size, 0, SAMPLE_FLAG_SYNC if sync is None or sample_index in sync else 0))
            offset += size
            sample_index += 1
    decode = 0
    index = 0
    for count, delta in deltas:
        for _repeat in range(count):
            if index >= len(samples):
                break
            samples[index].time_us = decode
            decode += delta
            index += 1
    index = 0
    for count, offset in composition:
        for _repeat in range(count):
            if index >= len(samples):
                break
            samples[index].time_us += offset
            index += 1
    for sample in samples:
        sample.time_us = sample.time_us * 1000000 // timescale
    return samples


def _range(box):
    return box[0], box[1] - box[0]


_ILST_KEYS = {'\xa9nam': 'title', '\xa9ART': 'artist', '\xa9alb': 'album', 'aART': 'albumartist', '\xa9wrt': 'composer', '\xa9gen': 'genre',
              '\xa9day': 'year', '\xa9aut': 'author', '\xa9too': 'encoder', 'cpil': 'compilation', 'trkn': 'tracknumber', 'disk': 'discnumber',
              'gnre': 'genre', 'covr': 'picture', '\xa9lyr': 'lyrics', '\xa9cmt': 'comment'}


def _parse_udta(reader, start, end, info):
    for kind, body, stop in _boxes(reader, start, end):
        if kind == 'meta':
            _parse_meta(reader, body, stop, info, False)
        elif kind == '\xa9xyz':
            data = reader.read(body, stop - body)
            if len(data) > 4:
                info.location = data[4:4 + struct.unpack('>H', data[:2])[0]].decode('utf-8', 'replace')
        elif kind == '\xa9fps' or kind == 'capt':
            data = reader.read(body, stop - body)
            if len(data) >= 4:
                info.capture_framerate = struct.unpack('>f', data[-4:])[0]
        elif kind in ('titl', 'auth', 'perf', 'gnre', 'albm', 'yrrc'):
            data = reader.read(body, stop - body)
            if kind == 'yrrc' and len(data) >= 6:
                info.tags.setdefault('year', str(struct.unpack('>H', data[4:6])[0]))
            elif len(data) > 6:
                text = data[6:].split(b'\x00', 1)[0].decode('utf-8', 'replace')
                key = {'titl': 'title', 'auth': 'author', 'perf': 'artist', 'gnre': 'genre', 'albm': 'album'}[kind]
                info.tags.setdefault(key, text)


def _parse_meta(reader, start, end, info, quicktime):
    offset = start
    header = reader.read(start, 8)
    if header[4:8] != b'hdlr':
        offset += 4
    keys = []
    for kind, body, stop in _boxes(reader, offset, end):
        if kind == 'keys':
            data = reader.read(body, stop - body)
            count = struct.unpack('>I', data[4:8])[0]
            position = 8
            for _index in range(count):
                size = struct.unpack('>I', data[position:position + 4])[0]
                keys.append(data[position + 8:position + size].decode('utf-8', 'replace'))
                position += size
        elif kind == 'ilst':
            for item, item_body, item_stop in _boxes(reader, body, stop):
                for child, child_body, child_stop in _boxes(reader, item_body, item_stop):
                    if child != 'data':
                        continue
                    payload = reader.read(child_body, child_stop - child_body)
                    data_type = struct.unpack('>I', payload[:4])[0] & 0xffffff
                    value = payload[8:]
                    if keys and len(item) == 4 and struct.unpack('>I', item.encode('latin-1'))[0] - 1 < len(keys):
                        name = keys[struct.unpack('>I', item.encode('latin-1'))[0] - 1]
                        if name == 'com.apple.quicktime.location.ISO6709':
                            info.location = value.decode('utf-8', 'replace')
                        elif name == 'com.android.capture.fps' and data_type == 23 and len(value) >= 4:
                            info.capture_framerate = struct.unpack('>f', value[:4])[0]
                        continue
                    key = _ILST_KEYS.get(item)
                    if key is None:
                        continue
                    if key == 'picture':
                        info.picture = info.picture or bytes(value)
                    elif key in ('tracknumber', 'discnumber') and len(value) >= 6:
                        number, total = struct.unpack('>HH', value[2:6])
                        info.tags[key] = '%d/%d' % (number, total) if total else str(number)
                    elif key == 'compilation':
                        info.tags[key] = '1' if value[:1] == b'\x01' else '0'
                    elif key == 'genre' and item == 'gnre' and len(value) >= 2:
                        code = struct.unpack('>H', value[:2])[0] - 1
                        if 0 <= code < len(_ID3V1_GENRES):
                            info.tags.setdefault('genre', _ID3V1_GENRES[code])
                    else:
                        info.tags[key] = value.decode('utf-8', 'replace')


def _syncsafe(data):
    return (data[0] << 21) | (data[1] << 14) | (data[2] << 7) | data[3]


def _decode_text(encoding, data):
    if encoding == 0:
        return data.split(b'\x00', 1)[0].decode('latin-1')
    if encoding == 3:
        return data.split(b'\x00', 1)[0].decode('utf-8', 'replace')
    codec = 'utf-16' if encoding == 1 else 'utf-16-be'
    end = 0
    while end + 1 < len(data) and data[end:end + 2] != b'\x00\x00':
        end += 2
    return data[:end].decode(codec, 'replace')


def _split_terminated(encoding, data):
    if encoding in (1, 2):
        index = 0
        while index + 1 < len(data):
            if data[index:index + 2] == b'\x00\x00':
                return data[:index], data[index + 2:]
            index += 2
        return data, b''
    head, _separator, tail = data.partition(b'\x00')
    return head, tail


_ID3_FRAMES = {'TIT2': 'title', 'TT2': 'title', 'TPE1': 'artist', 'TP1': 'artist', 'TALB': 'album', 'TAL': 'album', 'TPE2': 'albumartist',
               'TP2': 'albumartist', 'TCOM': 'composer', 'TCM': 'composer', 'TCON': 'genre', 'TCO': 'genre', 'TYER': 'year', 'TYE': 'year',
               'TDRC': 'year', 'TRCK': 'tracknumber', 'TRK': 'tracknumber', 'TPOS': 'discnumber', 'TPA': 'discnumber', 'TCMP': 'compilation',
               'TCP': 'compilation', 'TEXT': 'writer', 'TXT': 'writer', 'TOLY': 'author', 'TOL': 'author', 'TPE3': 'conductor'}


def _parse_id3v2(data, info):
    if len(data) < 10 or data[:3] != b'ID3':
        return 0
    major = data[3]
    flags = data[5]
    size = _syncsafe(data[6:10])
    body = data[10:10 + size]
    if flags & 0x80 and major < 4:
        body = body.replace(b'\xff\x00', b'\xff')
    position = 0
    if flags & 0x40 and major >= 3:
        extended = _syncsafe(body[:4]) if major == 4 else struct.unpack('>I', body[:4])[0] + 4
        position = extended
    id_length = 3 if major == 2 else 4
    header_length = 6 if major == 2 else 10
    while position + header_length <= len(body):
        frame_id = body[position:position + id_length]
        if not frame_id.strip(b'\x00'):
            break
        if major == 2:
            frame_size = int.from_bytes(body[position + 3:position + 6], 'big')
        elif major == 4:
            frame_size = _syncsafe(body[position + 4:position + 8])
        else:
            frame_size = struct.unpack('>I', body[position + 4:position + 8])[0]
        frame_flags = body[position + 8:position + 10] if major > 2 else b'\x00\x00'
        payload = body[position + header_length:position + header_length + frame_size]
        position += header_length + frame_size
        if major == 4 and frame_flags[1] & 0x02:
            payload = payload.replace(b'\xff\x00', b'\xff')
        name = frame_id.decode('latin-1', 'replace')
        if not payload:
            continue
        if name in _ID3_FRAMES:
            text = _decode_text(payload[0], payload[1:])
            key = _ID3_FRAMES[name]
            if key == 'genre':
                text = _genre(text)
            if key == 'year' and len(text) > 4:
                text = text[:4]
            info.tags.setdefault(key, text)
        elif name in ('APIC', 'PIC') and info.picture is None:
            encoding = payload[0]
            if name == 'APIC':
                _mime, rest = payload[1:].split(b'\x00', 1) if b'\x00' in payload[1:] else (payload[1:], b'')
            else:
                rest = payload[4:]
            rest = rest[1:]
            _description, picture = _split_terminated(encoding, rest)
            info.picture = bytes(picture)
    return 10 + size + (10 if flags & 0x10 else 0)


def _genre(text):
    if text.startswith('(') and ')' in text:
        code = text[1:text.index(')')]
        if code.isdigit() and int(code) < len(_ID3V1_GENRES):
            remainder = text[text.index(')') + 1:]
            return remainder if remainder else _ID3V1_GENRES[int(code)]
    if text.isdigit() and int(text) < len(_ID3V1_GENRES):
        return _ID3V1_GENRES[int(text)]
    return text


def _parse_id3v1(reader, info):
    if reader.size < 128:
        return
    tail = reader.read(reader.size - 128, 128)
    if tail[:3] != b'TAG':
        return

    def text(data):
        return data.split(b'\x00', 1)[0].decode('latin-1').strip()
    for key, value in (('title', text(tail[3:33])), ('artist', text(tail[33:63])), ('album', text(tail[63:93])), ('year', text(tail[93:97]))):
        if value:
            info.tags.setdefault(key, value)
    if tail[125] == 0 and tail[126]:
        info.tags.setdefault('tracknumber', str(tail[126]))
    if tail[127] < len(_ID3V1_GENRES):
        info.tags.setdefault('genre', _ID3V1_GENRES[tail[127]])


def _mpeg_header(word):
    if (word >> 21) & 0x7ff != 0x7ff:
        return None
    version_bits = (word >> 19) & 3
    layer_bits = (word >> 17) & 3
    bitrate_index = (word >> 12) & 0xf
    rate_index = (word >> 10) & 3
    if version_bits == 1 or layer_bits == 0 or bitrate_index in (0, 15) or rate_index == 3:
        return None
    layer = 4 - layer_bits
    version = 1 if version_bits == 3 else 2
    padding = (word >> 9) & 1
    channels = 1 if (word >> 6) & 3 == 3 else 2
    table = _MPEG_BITRATES[(1, layer)] if version == 1 else _MPEG_BITRATES[(2, 1 if layer == 1 else 2)]
    bitrate = table[bitrate_index] * 1000
    rate = _MPEG_RATES[version_bits][rate_index]
    if layer == 1:
        samples = 384
        length = (12 * bitrate // rate + padding) * 4
    else:
        samples = 1152 if version == 1 or layer != 3 else 576
        length = (samples // 8) * bitrate // rate + padding
    return {'layer': layer, 'version': version, 'bitrate': bitrate, 'rate': rate, 'channels': channels, 'length': length, 'samples': samples,
            'mode': (word >> 6) & 3}


def _parse_mp3(reader, head):
    info = MediaInfo('audio/mpeg')
    prefix = reader.read(0, 10)
    start = 0
    if prefix[:3] == b'ID3':
        size = _syncsafe(prefix[6:10])
        start = _parse_id3v2(reader.read(0, 10 + size + 10), info)
    elif len(head) < 4 or _mpeg_header(struct.unpack('>I', head[:4])[0]) is None:
        return None
    search = reader.read(start, 65536)
    first = None
    for index in range(max(0, len(search) - 4)):
        if search[index] != 0xFF:
            continue
        header = _mpeg_header(struct.unpack('>I', search[index:index + 4])[0])
        if header is None:
            continue
        following = start + index + header['length']
        check = reader.read(following, 4)
        if len(check) == 4 and _mpeg_header(struct.unpack('>I', check)[0]) is None:
            continue
        first = (start + index, header)
        break
    if first is None:
        return None if start == 0 else _with_tags_only(reader, info)
    offset, header = first
    frame = reader.read(offset, header['length'])
    side = (17 if header['mode'] == 3 else 32) if header['version'] == 1 else (9 if header['mode'] == 3 else 17)
    frames = None
    marker = frame[4 + side:8 + side]
    if marker in (b'Xing', b'Info'):
        flags = struct.unpack('>I', frame[8 + side:12 + side])[0]
        if flags & 1:
            frames = struct.unpack('>I', frame[12 + side:16 + side])[0]
    elif frame[36:40] == b'VBRI':
        frames = struct.unpack('>I', frame[50:54])[0]
    end = reader.size
    if reader.size >= 128 and reader.read(reader.size - 128, 3) == b'TAG':
        end -= 128
    track = Track('audio/mpeg')
    track.set('sample-rate', header['rate'])
    track.set('channel-count', header['channels'])
    if frames:
        duration = frames * header['samples'] * 1000000 // header['rate']
        bitrate = int((end - offset) * 8 * 1000000 // duration) if duration else header['bitrate']
    else:
        bitrate = header['bitrate']
        duration = (end - offset) * 8 * 1000000 // bitrate
    track.set('durationUs', duration)
    track.set('bitrate', bitrate)
    track.set('encoder-delay', 0)
    track.samples = _MpegFrames(reader, offset, end, header['samples'])
    track.set('max-input-size', 8192)
    info.tracks.append(track)
    info.duration_us = duration
    info.bitrate = bitrate
    _parse_id3v1(reader, info)
    return info


class _MpegFrames(object):
    def __init__(self, reader, start, end, samples_per_frame):
        self._reader = reader
        self._start = start
        self._end = end
        self._samples = samples_per_frame
        self._items = None

    def _load(self):
        if self._items is not None:
            return self._items
        items = []
        position = self._start
        elapsed = 0
        buffer_start = position
        buffer = self._reader.read(position, 1 << 20)
        while position + 4 <= self._end:
            local = position - buffer_start
            if local + 4 > len(buffer):
                buffer_start = position
                buffer = self._reader.read(position, 1 << 20)
                local = 0
                if len(buffer) < 4:
                    break
            header = _mpeg_header(struct.unpack('>I', buffer[local:local + 4])[0])
            if header is None or header['length'] <= 4:
                position += 1
                continue
            if position + header['length'] > self._end:
                break
            items.append(Sample(position, header['length'], elapsed * 1000000 // header['rate'], SAMPLE_FLAG_SYNC))
            elapsed += header['samples']
            position += header['length']
        self._items = items
        return items

    def __len__(self):
        return len(self._load())

    def __getitem__(self, index):
        return self._load()[index]

    def __iter__(self):
        return iter(self._load())

    def __bool__(self):
        return bool(self._load())


def _with_tags_only(reader, info):
    _parse_id3v1(reader, info)
    return info


def _parse_adts(reader, head):
    if len(head) < 7 or head[0] != 0xFF or head[1] & 0xF6 != 0xF0:
        return None
    profile = (head[2] >> 6) + 1
    rate_index = (head[2] >> 2) & 0xf
    if rate_index >= len(_AAC_RATES):
        return None
    channels = ((head[2] & 1) << 2) | (head[3] >> 6)
    rate = _AAC_RATES[rate_index]
    info = MediaInfo('audio/aac-adts')
    track = Track('audio/mp4a-latm')
    track.set('sample-rate', rate)
    track.set('channel-count', channels)
    track.set('aac-profile', profile)
    track.set('csd-0', bytes([(profile << 3) | (rate_index >> 1), ((rate_index & 1) << 7) | (channels << 3)]))
    position = 0
    index = 0
    data = reader.read(0, reader.size)
    while position + 7 <= len(data):
        if data[position] != 0xFF or data[position + 1] & 0xF6 != 0xF0:
            break
        length = ((data[position + 3] & 3) << 11) | (data[position + 4] << 3) | (data[position + 5] >> 5)
        header = 7 if data[position + 1] & 1 else 9
        if length < header:
            break
        track.samples.append(Sample(position + header, length - header, index * 1024 * 1000000 // rate, SAMPLE_FLAG_SYNC))
        index += 1
        position += length
    duration = index * 1024 * 1000000 // rate
    track.set('durationUs', duration)
    track.set('max-input-size', 8192)
    info.tracks.append(track)
    info.duration_us = duration
    return info


def _parse_wav(reader, head):
    if len(head) < 12 or head[:4] not in (b'RIFF', b'RF64') or head[8:12] != b'WAVE':
        return None
    info = MediaInfo('audio/x-wav')
    position = 12
    fmt = None
    data_chunk = None
    while position + 8 <= reader.size:
        header = reader.read(position, 8)
        kind, size = header[:4], struct.unpack('<I', header[4:8])[0]
        body = position + 8
        if kind == b'fmt ':
            fmt = reader.read(body, min(size, 40))
        elif kind == b'data':
            data_chunk = (body, min(size, reader.size - body))
        elif kind == b'LIST' and reader.read(body, 4) == b'INFO':
            _parse_riff_info(reader.read(body + 4, size - 4), info)
        position = body + size + (size & 1)
    if fmt is None or data_chunk is None:
        return None
    format_tag, channels, rate, byte_rate, block_align, bits = struct.unpack('<HHIIHH', fmt[:16])
    if format_tag == 0xFFFE and len(fmt) >= 26:
        format_tag = struct.unpack('<H', fmt[24:26])[0]
    mime = {1: 'audio/raw', 3: 'audio/raw', 6: 'audio/g711-alaw', 7: 'audio/g711-mlaw', 0x11: 'audio/x-ima', 0x55: 'audio/mpeg'}.get(format_tag)
    if mime is None:
        return None
    track = Track(mime)
    track.set('sample-rate', rate)
    track.set('channel-count', channels)
    if mime == 'audio/raw':
        track.set('pcm-encoding', 4 if format_tag == 3 else {8: 3, 16: 2, 24: 21, 32: 22}.get(bits, 2))
    track.set('bits-per-sample', bits)
    duration = data_chunk[1] * 1000000 // byte_rate if byte_rate else 0
    track.set('durationUs', duration)
    chunk = max(block_align, (4096 // max(1, block_align)) * block_align)
    position, end = data_chunk[0], data_chunk[0] + data_chunk[1]
    while position < end:
        size = min(chunk, end - position)
        track.samples.append(Sample(position, size, (position - data_chunk[0]) * 1000000 // byte_rate if byte_rate else 0, SAMPLE_FLAG_SYNC))
        position += size
    track.set('max-input-size', chunk)
    info.tracks.append(track)
    info.duration_us = duration
    info.bitrate = byte_rate * 8
    return info


def _parse_riff_info(data, info):
    keys = {b'INAM': 'title', b'IART': 'artist', b'IPRD': 'album', b'IGNR': 'genre', b'ICRD': 'year', b'ITRK': 'tracknumber', b'IPRT': 'tracknumber'}
    position = 0
    while position + 8 <= len(data):
        kind, size = data[position:position + 4], struct.unpack('<I', data[position + 4:position + 8])[0]
        value = data[position + 8:position + 8 + size].split(b'\x00', 1)[0].decode('utf-8', 'replace')
        if kind in keys and value:
            info.tags.setdefault(keys[kind], value)
        position += 8 + size + (size & 1)


def _parse_vorbis_comments(data, info):
    if len(data) < 8:
        return
    vendor = struct.unpack('<I', data[:4])[0]
    position = 4 + vendor
    if position + 4 > len(data):
        return
    count = struct.unpack('<I', data[position:position + 4])[0]
    position += 4
    keys = {'TITLE': 'title', 'ARTIST': 'artist', 'ALBUM': 'album', 'ALBUMARTIST': 'albumartist', 'ALBUM ARTIST': 'albumartist',
            'GENRE': 'genre', 'DATE': 'year', 'TRACKNUMBER': 'tracknumber', 'DISCNUMBER': 'discnumber', 'COMPOSER': 'composer',
            'COMPILATION': 'compilation', 'AUTHOR': 'author', 'WRITER': 'writer', 'LYRICIST': 'writer'}
    for _index in range(count):
        if position + 4 > len(data):
            break
        length = struct.unpack('<I', data[position:position + 4])[0]
        entry = data[position + 4:position + 4 + length].decode('utf-8', 'replace')
        position += 4 + length
        name, _separator, value = entry.partition('=')
        name = name.upper()
        if name in keys:
            info.tags.setdefault(keys[name], value[:4] if keys[name] == 'year' and len(value) > 4 and value[:4].isdigit() else value)
        elif name == 'METADATA_BLOCK_PICTURE' and info.picture is None:
            try:
                info.picture = _flac_picture(base64.b64decode(value))
            except ValueError:
                pass
        elif name == 'COVERART' and info.picture is None:
            try:
                info.picture = base64.b64decode(value)
            except ValueError:
                pass


def _flac_picture(block):
    position = 4
    mime_length = struct.unpack('>I', block[position:position + 4])[0]
    position += 4 + mime_length
    description_length = struct.unpack('>I', block[position:position + 4])[0]
    position += 4 + description_length + 16
    length = struct.unpack('>I', block[position:position + 4])[0]
    return bytes(block[position + 4:position + 4 + length])


def _ogg_pages(reader):
    position = 0
    while position + 27 <= reader.size:
        header = reader.read(position, 27)
        if header[:4] != b'OggS':
            return
        granule = struct.unpack('<q', header[6:14])[0]
        serial = struct.unpack('<I', header[14:18])[0]
        segments = header[26]
        table = reader.read(position + 27, segments)
        body = position + 27 + segments
        yield position, header[5], granule, serial, list(table), body
        position = body + sum(table)


def _ogg_packets(reader):
    pending = b''
    for _position, flags, granule, serial, table, body in _ogg_pages(reader):
        offset = body
        page_packets = []
        for lace in table:
            pending += reader.read(offset, lace)
            offset += lace
            if lace < 255:
                page_packets.append(pending)
                pending = b''
        yield granule, serial, page_packets, flags


def _opus_packet_samples(packet):
    if not packet:
        return 0
    toc = packet[0]
    config = toc >> 3
    if config < 12:
        size = (10, 20, 40, 60)[config & 3] * 48
    elif config < 16:
        size = (10, 20)[config & 1] * 48
    else:
        size = (2.5, 5, 10, 20)[config & 3] * 48
    code = toc & 3
    if code == 0:
        frames = 1
    elif code in (1, 2):
        frames = 2
    else:
        frames = packet[1] & 0x3f if len(packet) > 1 else 0
    return int(size * frames)


def _parse_ogg(reader, head):
    if head[:4] != b'OggS':
        return None
    packets = _ogg_packets(reader)
    first = next(packets, None)
    if first is None or not first[2]:
        return None
    identification = first[2][0]
    serial = first[1]
    info = MediaInfo('audio/ogg')
    if identification[:8] == b'OpusHead':
        track = Track('audio/opus')
        channels = identification[9]
        pre_skip = struct.unpack('<H', identification[10:12])[0]
        track.set('sample-rate', 48000)
        track.set('channel-count', channels)
        track.set('csd-0', bytes(identification))
        track.set('csd-1', struct.pack('<q', pre_skip * 1000000000 // 48000))
        track.set('csd-2', struct.pack('<q', 80000000))
        headers, rate, offset = 2, 48000, pre_skip
    elif identification[:7] == b'\x01vorbis':
        track = Track('audio/vorbis')
        channels = identification[11]
        rate = struct.unpack('<I', identification[12:16])[0]
        track.set('sample-rate', rate)
        track.set('channel-count', channels)
        track.set('csd-0', bytes(identification))
        headers, offset = 3, 0
    elif identification[:5] == b'\x7fFLAC':
        track = Track('audio/flac')
        streaminfo = identification[13:13 + 34]
        rate = (streaminfo[10] << 12) | (streaminfo[11] << 4) | (streaminfo[12] >> 4)
        track.set('sample-rate', rate)
        track.set('channel-count', ((streaminfo[12] >> 1) & 7) + 1)
        headers, offset = 1, 0
    else:
        return None
    collected = list(first[2][1:])
    header_packets = [identification]
    elapsed = 0
    last_granule = None
    remaining_headers = headers - 1
    for granule, page_serial, page_packets, _flags in packets:
        if page_serial != serial:
            continue
        for packet in page_packets:
            if remaining_headers > 0:
                header_packets.append(packet)
                remaining_headers -= 1
                continue
            collected.append(packet)
        if granule >= 0:
            last_granule = granule
    for packet in list(collected):
        if remaining_headers > 0:
            header_packets.append(packet)
            collected.remove(packet)
            remaining_headers -= 1
    if track.mime == 'audio/opus' and len(header_packets) > 1 and header_packets[1][:8] == b'OpusTags':
        _parse_vorbis_comments(header_packets[1][8:], info)
    elif track.mime == 'audio/vorbis' and len(header_packets) > 1 and header_packets[1][:7] == b'\x03vorbis':
        _parse_vorbis_comments(header_packets[1][7:], info)
        if len(header_packets) > 2:
            track.set('csd-1', bytes(header_packets[2]))
    for packet in collected:
        time_us = max(0, elapsed - offset) * 1000000 // rate
        track.samples.append(Sample(None, len(packet), time_us, SAMPLE_FLAG_SYNC, bytes(packet)))
        if track.mime == 'audio/opus':
            elapsed += _opus_packet_samples(packet)
    if track.mime != 'audio/opus' and track.samples and last_granule:
        step = last_granule * 1000000 // rate // max(1, len(track.samples))
        for index, sample in enumerate(track.samples):
            sample.time_us = index * step
    if last_granule is not None and last_granule > 0:
        info.duration_us = max(0, last_granule - offset) * 1000000 // rate
    track.set('durationUs', info.duration_us)
    if track.samples:
        track.set('max-input-size', max(sample.size for sample in track.samples))
    info.tracks.append(track)
    return info


def _parse_flac(reader, head):
    if head[:4] != b'fLaC':
        return None
    info = MediaInfo('audio/flac')
    track = Track('audio/flac')
    position = 4
    blocks = b'fLaC'
    while position + 4 <= reader.size:
        header = reader.read(position, 4)
        last = header[0] & 0x80
        kind = header[0] & 0x7f
        size = int.from_bytes(header[1:4], 'big')
        body = reader.read(position + 4, size)
        if kind == 0:
            rate = (body[10] << 12) | (body[11] << 4) | (body[12] >> 4)
            channels = ((body[12] >> 1) & 7) + 1
            bits = (((body[12] & 1) << 4) | (body[13] >> 4)) + 1
            total = ((body[13] & 0xf) << 32) | struct.unpack('>I', body[14:18])[0]
            track.set('sample-rate', rate)
            track.set('channel-count', channels)
            track.set('bits-per-sample', bits)
            if rate:
                info.duration_us = total * 1000000 // rate
                track.set('durationUs', info.duration_us)
            blocks += header + body
        elif kind == 4:
            _parse_vorbis_comments(body, info)
        elif kind == 6 and info.picture is None:
            info.picture = _flac_picture(body)
        position += 4 + size
        if last:
            break
    track.set('csd-0', blocks)
    info.tracks.append(track)
    return info


def _parse_amr(reader, head):
    if head.startswith(b'#!AMR-WB\n'):
        mime, sizes, rate, start = 'audio/amr-wb', _AMR_WB_SIZES, 16000, 9
    elif head.startswith(b'#!AMR\n'):
        mime, sizes, rate, start = 'audio/3gpp', _AMR_NB_SIZES, 8000, 6
    else:
        return None
    info = MediaInfo('audio/amr-wb' if mime == 'audio/amr-wb' else 'audio/amr')
    track = Track(mime)
    track.set('sample-rate', rate)
    track.set('channel-count', 1)
    data = reader.read(start, reader.size - start)
    position = 0
    index = 0
    while position < len(data):
        size = sizes[(data[position] >> 3) & 0xf]
        track.samples.append(Sample(start + position, size, index * 20000, SAMPLE_FLAG_SYNC))
        position += size
        index += 1
    info.duration_us = index * 20000
    track.set('durationUs', info.duration_us)
    track.set('max-input-size', max(sizes))
    info.tracks.append(track)
    return info


def _ebml_id(data, position):
    first = data[position]
    length = 1
    mask = 0x80
    while length <= 4 and not first & mask:
        mask >>= 1
        length += 1
    if length > 4:
        raise ValueError('bad EBML id')
    return int.from_bytes(data[position:position + length], 'big'), position + length


def _ebml_size(data, position):
    first = data[position]
    length = 1
    mask = 0x80
    while length <= 8 and not first & mask:
        mask >>= 1
        length += 1
    if length > 8:
        raise ValueError('bad EBML size')
    value = first & (mask - 1)
    for index in range(1, length):
        value = (value << 8) | data[position + index]
    unknown = value == (1 << (7 * length)) - 1
    return (None if unknown else value), position + length


def _ebml_elements(reader, start, end):
    position = start
    while position < end:
        header = reader.read(position, 12)
        if len(header) < 2:
            return
        try:
            element, offset = _ebml_id(header, 0)
            size, offset = _ebml_size(header, offset)
        except (ValueError, IndexError):
            return
        body = position + offset
        stop = end if size is None else min(end, body + size)
        yield element, body, stop
        position = stop


def _ebml_uint(reader, start, end):
    return int.from_bytes(reader.read(start, end - start), 'big')


def _ebml_float(reader, start, end):
    data = reader.read(start, end - start)
    return struct.unpack('>f', data)[0] if len(data) == 4 else struct.unpack('>d', data)[0] if len(data) == 8 else 0.0


_MATROSKA_CODECS = {'V_VP8': 'video/x-vnd.on2.vp8', 'V_VP9': 'video/x-vnd.on2.vp9', 'V_AV1': 'video/av01', 'V_MPEG4/ISO/AVC': 'video/avc',
                    'V_MPEGH/ISO/HEVC': 'video/hevc', 'A_OPUS': 'audio/opus', 'A_VORBIS': 'audio/vorbis', 'A_AAC': 'audio/mp4a-latm',
                    'A_MPEG/L3': 'audio/mpeg', 'A_FLAC': 'audio/flac', 'A_PCM/INT/LIT': 'audio/raw', 'S_TEXT/UTF8': 'application/x-subrip',
                    'S_TEXT/WEBVTT': 'text/vtt'}


def _parse_matroska(reader, head):
    if head[:4] != b'\x1a\x45\xdf\xa3':
        return None
    doc_type = 'webm'
    info = None
    for element, body, stop in _ebml_elements(reader, 0, reader.size):
        if element == 0x1A45DFA3:
            for child, child_body, child_stop in _ebml_elements(reader, body, stop):
                if child == 0x4282:
                    doc_type = reader.read(child_body, child_stop - child_body).decode('latin-1')
        elif element == 0x18538067:
            info = MediaInfo('video/webm' if doc_type == 'webm' else 'video/x-matroska')
            _parse_segment(reader, body, stop, info)
            break
    if info is None:
        return None
    if info.tracks and not any(track.mime.startswith('video/') for track in info.tracks):
        info.mime = 'audio/webm' if doc_type == 'webm' else 'audio/x-matroska'
    return info


def _parse_segment(reader, start, end, info):
    scale = 1000000
    tracks = {}
    duration = None
    clusters = []
    for element, body, stop in _ebml_elements(reader, start, end):
        if element == 0x1549A966:
            for child, child_body, child_stop in _ebml_elements(reader, body, stop):
                if child == 0x2AD7B1:
                    scale = _ebml_uint(reader, child_body, child_stop)
                elif child == 0x4489:
                    duration = _ebml_float(reader, child_body, child_stop)
                elif child == 0x7BA9:
                    info.tags['title'] = reader.read(child_body, child_stop - child_body).decode('utf-8', 'replace')
                elif child == 0x4461:
                    stamp = datetime.datetime(2001, 1, 1, tzinfo=datetime.timezone.utc) + datetime.timedelta(
                        microseconds=struct.unpack('>q', reader.read(child_body, 8))[0] // 1000)
                    info.date = stamp.strftime('%Y%m%dT%H%M%S.000Z')
        elif element == 0x1654AE6B:
            for child, child_body, child_stop in _ebml_elements(reader, body, stop):
                if child == 0xAE:
                    number, track = _parse_mkv_track(reader, child_body, child_stop)
                    if track is not None:
                        tracks[number] = track
                        info.tracks.append(track)
        elif element == 0x1F43B675:
            clusters.append((body, stop))
        elif element == 0x1254C367:
            _parse_mkv_tags(reader, body, stop, info)
    if duration is not None:
        info.duration_us = int(duration * scale / 1000)
        for track in info.tracks:
            track.set('durationUs', info.duration_us)
    for body, stop in clusters:
        _parse_cluster(reader, body, stop, tracks, scale)
    for track in info.tracks:
        if track.samples:
            track.set('max-input-size', max(sample.size for sample in track.samples))


def _parse_mkv_track(reader, start, end):
    number = None
    codec = None
    private = None
    track_format = {}
    for element, body, stop in _ebml_elements(reader, start, end):
        if element == 0xD7:
            number = _ebml_uint(reader, body, stop)
        elif element == 0x86:
            codec = reader.read(body, stop - body).decode('latin-1').rstrip('\x00')
        elif element == 0x63A2:
            private = reader.read(body, stop - body)
        elif element == 0x22B59C:
            track_format['language'] = reader.read(body, stop - body).decode('latin-1').rstrip('\x00')
        elif element == 0xE0:
            for child, child_body, child_stop in _ebml_elements(reader, body, stop):
                if child == 0xB0:
                    track_format['width'] = _ebml_uint(reader, child_body, child_stop)
                elif child == 0xBA:
                    track_format['height'] = _ebml_uint(reader, child_body, child_stop)
        elif element == 0xE1:
            for child, child_body, child_stop in _ebml_elements(reader, body, stop):
                if child == 0xB5:
                    track_format['sample-rate'] = int(_ebml_float(reader, child_body, child_stop))
                elif child == 0x9F:
                    track_format['channel-count'] = _ebml_uint(reader, child_body, child_stop)
                elif child == 0x6264:
                    track_format['bits-per-sample'] = _ebml_uint(reader, child_body, child_stop)
        elif element == 0x56AA:
            track_format['codec-delay'] = _ebml_uint(reader, body, stop)
        elif element == 0x56BB:
            track_format['seek-preroll'] = _ebml_uint(reader, body, stop)
    mime = _MATROSKA_CODECS.get(codec)
    if mime is None or number is None:
        return number, None
    track = Track(mime)
    for key in ('width', 'height', 'sample-rate', 'channel-count', 'language'):
        if key in track_format:
            track.set(key, track_format[key])
    if mime == 'audio/opus':
        track.set('sample-rate', 48000)
        if private:
            track.set('csd-0', private)
        track.set('csd-1', struct.pack('<q', track_format.get('codec-delay', 0)))
        track.set('csd-2', struct.pack('<q', track_format.get('seek-preroll', 80000000)))
    elif mime == 'video/avc' and private:
        _apply_avcc(track, private)
    elif mime == 'video/hevc' and private:
        _apply_hvcc(track, private)
    elif mime == 'audio/vorbis' and private:
        count = private[0]
        position = 1
        lengths = []
        for _index in range(count):
            length = 0
            while private[position] == 255:
                length += 255
                position += 1
            length += private[position]
            position += 1
            lengths.append(length)
        first = private[position:position + lengths[0]]
        third = private[position + sum(lengths):]
        track.set('csd-0', first)
        track.set('csd-1', third)
    elif private:
        track.set('csd-0', private)
    return number, track


def _parse_mkv_tags(reader, start, end, info):
    names = {'TITLE': 'title', 'ARTIST': 'artist', 'ALBUM': 'album', 'GENRE': 'genre', 'DATE_RELEASED': 'year', 'COMPOSER': 'composer'}
    for _tag, body, stop in _ebml_elements(reader, start, end):
        for child, child_body, child_stop in _ebml_elements(reader, body, stop):
            if child != 0x67C8:
                continue
            name = value = None
            for leaf, leaf_body, leaf_stop in _ebml_elements(reader, child_body, child_stop):
                if leaf == 0x45A3:
                    name = reader.read(leaf_body, leaf_stop - leaf_body).decode('utf-8', 'replace').upper()
                elif leaf == 0x4487:
                    value = reader.read(leaf_body, leaf_stop - leaf_body).decode('utf-8', 'replace')
            if name in names and value:
                info.tags.setdefault(names[name], value)


def _parse_cluster(reader, start, end, tracks, scale):
    timecode = 0
    for element, body, stop in _ebml_elements(reader, start, end):
        if element == 0xE7:
            timecode = _ebml_uint(reader, body, stop)
        elif element == 0xA3:
            _parse_block(reader, body, stop, tracks, scale, timecode, True)
        elif element == 0xA0:
            reference = False
            block = None
            for child, child_body, child_stop in _ebml_elements(reader, body, stop):
                if child == 0xA1:
                    block = (child_body, child_stop)
                elif child == 0xFB:
                    reference = True
            if block is not None:
                _parse_block(reader, block[0], block[1], tracks, scale, timecode, not reference, simple=False)


def _parse_block(reader, start, end, tracks, scale, cluster_time, key, simple=True):
    header = reader.read(start, min(16, end - start))
    try:
        number, position = _ebml_size(header, 0)
    except (ValueError, IndexError):
        return
    track = tracks.get(number)
    if track is None:
        return
    relative = struct.unpack('>h', header[position:position + 2])[0]
    flags = header[position + 2]
    position += 3
    if simple:
        key = bool(flags & 0x80)
    time_us = (cluster_time + relative) * scale // 1000
    lacing = (flags >> 1) & 3
    payload_start = start + position
    if lacing == 0:
        track.samples.append(Sample(payload_start, end - payload_start, time_us, SAMPLE_FLAG_SYNC if key else 0))
        return
    data = reader.read(payload_start, end - payload_start)
    count = data[0] + 1
    position = 1
    sizes = []
    if lacing == 1:
        for _index in range(count - 1):
            size = 0
            while data[position] == 255:
                size += 255
                position += 1
            size += data[position]
            position += 1
            sizes.append(size)
    elif lacing == 3:
        first, position = _ebml_size(data, position)
        sizes.append(first)
        for _index in range(count - 2):
            raw_start = position
            value, position = _ebml_size(data, position)
            length = position - raw_start
            sizes.append(sizes[-1] + value - ((1 << (7 * length - 1)) - 1))
    remaining = len(data) - position
    if lacing == 2:
        sizes = [remaining // count] * (count - 1)
    sizes.append(remaining - sum(sizes))
    offset = payload_start + position
    for size in sizes:
        track.samples.append(Sample(offset, size, time_us, SAMPLE_FLAG_SYNC if key else 0))
        offset += size


def _parse_image(reader, head):
    width = height = None
    mime = None
    if head[:8] == b'\x89PNG\r\n\x1a\n' and head[12:16] == b'IHDR':
        width, height = struct.unpack('>II', head[16:24])
        mime = 'image/png'
    elif head[:6] in (b'GIF87a', b'GIF89a'):
        width, height = struct.unpack('<HH', head[6:10])
        mime = 'image/gif'
    elif head[:4] == b'RIFF' and head[8:12] == b'WEBP':
        mime = 'image/webp'
        chunk = head[12:16]
        if chunk == b'VP8X':
            width = int.from_bytes(head[24:27], 'little') + 1
            height = int.from_bytes(head[27:30], 'little') + 1
        elif chunk == b'VP8 ':
            width, height = struct.unpack('<HH', head[26:30])
            width &= 0x3fff
            height &= 0x3fff
        elif chunk == b'VP8L':
            bits = int.from_bytes(head[21:25], 'little')
            width = (bits & 0x3fff) + 1
            height = ((bits >> 14) & 0x3fff) + 1
    elif head[:2] == b'\xff\xd8':
        mime = 'image/jpeg'
        data = reader.read(0, min(reader.size, 1 << 20))
        position = 2
        while position + 9 < len(data):
            if data[position] != 0xFF:
                position += 1
                continue
            marker = data[position + 1]
            if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
                position += 2
                continue
            length = struct.unpack('>H', data[position + 2:position + 4])[0]
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                height, width = struct.unpack('>HH', data[position + 5:position + 9])
                break
            position += 2 + length
    if mime is None:
        return None
    info = MediaInfo(mime)
    info.image = (width, height)
    return info


def tag(info, key):
    return info.tags.get(key)


def _iso6709(location):
    if not location:
        return None
    import re
    match = re.match(r'([+-]\d+(?:\.\d+)?)([+-]\d+(?:\.\d+)?)', location)
    if match is None:
        return None
    return float(match.group(1)), float(match.group(2))


def probe_file(path, mime=None):
    values = {}
    try:
        info = parse(path)
    except (OSError, ValueError, struct.error, IndexError):
        info = None
    if info is None:
        return values
    if info.image is not None:
        values['width'], values['height'] = info.image
        if info.mime == 'image/jpeg':
            try:
                from onegram.emulation.android_media_exif import ExifInterface
                exif = ExifInterface(path)
                values['orientation'] = exif.getRotationDegrees()
                if exif.getRotationDegrees() in (90, 270):
                    values['width'], values['height'] = info.image[1], info.image[0]
                taken = exif.getDateTimeOriginal() if hasattr(exif, 'getDateTimeOriginal') else None
                if taken is not None and taken > 0:
                    values['datetaken'] = taken
            except Exception:
                pass
        return values
    video = info.video_track()
    if video is not None:
        width, height = video.format.get('width'), video.format.get('height')
        rotation = video.format.get('rotation-degrees', 0)
        if rotation in (90, 270):
            width, height = height, width
        values['width'], values['height'] = width, height
        values['orientation'] = rotation
        if width and height:
            values['resolution'] = '%d×%d' % (width, height)
    if info.duration_us is not None:
        values['duration'] = info.duration_us // 1000
    if info.bitrate:
        values['bitrate'] = info.bitrate
    for column, key in (('title', 'title'), ('artist', 'artist'), ('album', 'album'), ('album_artist', 'albumartist'), ('composer', 'composer'),
                        ('genre', 'genre'), ('author', 'author'), ('writer', 'writer'), ('compilation', 'compilation')):
        if info.tags.get(key):
            values[column] = info.tags[key]
    year = info.tags.get('year')
    if year and year[:4].isdigit() and int(year[:4]) != 0:
        values['year'] = int(year[:4])
    track_number = info.tags.get('tracknumber')
    if track_number:
        values['cd_track_number'] = track_number
        head = track_number.split('/', 1)[0]
        if head.isdigit():
            values['track'] = int(head)
    if info.tags.get('discnumber'):
        values['disc_number'] = info.tags['discnumber']
    if info.capture_framerate:
        values['capture_framerate'] = info.capture_framerate
    return values
