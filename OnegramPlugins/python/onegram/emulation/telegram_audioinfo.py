import os

from onegram.jvm import JavaObject, java_class, signature


@java_class('org.telegram.messenger.audioinfo.AudioInfo')
class AudioInfo(JavaObject):
    def __init__(self, title=None, artist=None, duration=0, metadata=None):
        values = dict(metadata or ())
        self.brand = values.get('brand')
        self.version = values.get('version')
        self.duration = int(round(float(duration) * 1000))
        self.title = title
        self.artist = artist
        self.albumArtist = values.get('album_artist')
        self.album = values.get('album')
        self.year = int(values.get('year') or 0)
        self.genre = values.get('genre')
        self.comment = values.get('comment')
        self.track = int(values.get('track') or 0)
        self.tracks = int(values.get('tracks') or 0)
        self.disc = int(values.get('disc') or 0)
        self.discs = int(values.get('discs') or 0)
        self.copyright = values.get('copyright')
        self.composer = values.get('composer')
        self.grouping = values.get('grouping')
        self.compilation = bool(values.get('compilation'))
        self.lyrics = values.get('lyrics')
        self.cover = values.get('cover')
        self.coverFile = values.get('cover_file')

    @staticmethod
    @signature('java.io.File', returns='org.telegram.messenger.audioinfo.AudioInfo')
    def getAudioInfo(file):
        from onegram.emulation import media_probe
        from onegram.native import native_views
        from onegram.emulation.java_lang import UnsupportedOperationException
        path = file.getPath() if hasattr(file, 'getPath') else os.fspath(file)
        if not os.path.isfile(path):
            return None
        if not native_views.available():
            raise UnsupportedOperationException('Local audio metadata extraction requires iOS AVFoundation')
        info = media_probe.probe(path)
        if not info:
            return None
        return AudioInfo(info.get('title'), info.get('performer'), info.get('duration') or 0, info)

    def getBrand(self):
        return self.brand

    def getVersion(self):
        return self.version

    def getDuration(self):
        return self.duration

    def getTitle(self):
        return self.title

    def getArtist(self):
        return self.artist

    def getAlbumArtist(self):
        return self.albumArtist

    def getAlbum(self):
        return self.album

    def getYear(self):
        return self.year

    def getGenre(self):
        return self.genre

    def getComment(self):
        return self.comment

    def getTrack(self):
        return self.track

    def getTracks(self):
        return self.tracks

    def getDisc(self):
        return self.disc

    def getDiscs(self):
        return self.discs

    def getCopyright(self):
        return self.copyright

    def getComposer(self):
        return self.composer

    def getGrouping(self):
        return self.grouping

    def isCompilation(self):
        return self.compilation

    def getLyrics(self):
        return self.lyrics

    def getCover(self):
        return self.cover

    def getSmallCover(self):
        return self.cover

    def getCoverFile(self):
        return self.coverFile

    def setCoverFile(self, file):
        self.coverFile = file
