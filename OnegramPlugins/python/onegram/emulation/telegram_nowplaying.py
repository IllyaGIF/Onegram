from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, java_class


@java_class('com.exteragram.messenger.api.model.NowPlayingServiceType')
class NowPlayingServiceType(Enum):
    pass


define_enum(NowPlayingServiceType, ('NONE', 'LAST_FM'))


@java_class('com.exteragram.messenger.api.dto.NowPlayingInfoDTO')
class NowPlayingInfoDTO(JavaObject):
    def __init__(self, username=None, service_type=None):
        self.username = username
        self.serviceType = service_type if service_type is not None else NowPlayingServiceType.NONE


@java_class('com.exteragram.messenger.api.dto.NowPlayingDTO')
class NowPlayingDTO(JavaObject):
    def __init__(self, artist=None, title=None, album=None):
        self.artist = artist
        self.title = title
        self.album = album
