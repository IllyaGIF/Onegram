import os
import re
import threading
import time

from onegram import jcollections, jvm, sink
from onegram.emulation import java_io
from onegram.emulation.android_content_resolver import ClosingParcelFileDescriptor, ContentProvider, ContentResolver, ContentUris
from onegram.emulation.android_os import Bundle
from onegram.emulation.android_os_extra import ParcelFileDescriptor
from onegram.emulation.android_provider import BaseColumns
from onegram.jvm import JavaObject, java_class, java_interface

_TAG = 'MediaStore'
_PENDING_EXPIRY_SECONDS = 7 * 24 * 60 * 60
_INCLUDE_PENDING = 'includePending'
_REQUIRE_ORIGINAL = 'requireOriginal'
_PERMISSION_COMPONENT = ('com.google.android.providers.media.module', 'com.android.providers.media.PermissionActivity')


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _uri(text):
    from onegram.emulation.android_net import Uri
    return Uri.parse(text)


def _string_array(values):
    return jvm.array_type('java.lang.String')(list(values))


def _iterate(values):
    from onegram.emulation.android_content_resolver import _is_collection, _iterate as iterate
    if _is_collection(values):
        return iterate(values)
    return list(values)


@java_class('android.provider.MediaStore')
class MediaStore(JavaObject):
    AUTHORITY = 'media'
    VOLUME_INTERNAL = 'internal'
    VOLUME_EXTERNAL = 'external'
    VOLUME_EXTERNAL_PRIMARY = 'external_primary'
    INTENT_ACTION_MUSIC_PLAYER = 'android.intent.action.MUSIC_PLAYER'
    INTENT_ACTION_MEDIA_SEARCH = 'android.intent.action.MEDIA_SEARCH'
    INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH = 'android.media.action.MEDIA_PLAY_FROM_SEARCH'
    INTENT_ACTION_TEXT_OPEN_FROM_SEARCH = 'android.media.action.TEXT_OPEN_FROM_SEARCH'
    INTENT_ACTION_VIDEO_PLAY_FROM_SEARCH = 'android.media.action.VIDEO_PLAY_FROM_SEARCH'
    EXTRA_MEDIA_ARTIST = 'android.intent.extra.artist'
    EXTRA_MEDIA_ALBUM = 'android.intent.extra.album'
    EXTRA_MEDIA_TITLE = 'android.intent.extra.title'
    EXTRA_MEDIA_GENRE = 'android.intent.extra.genre'
    EXTRA_MEDIA_PLAYLIST = 'android.intent.extra.playlist'
    EXTRA_MEDIA_RADIO_CHANNEL = 'android.intent.extra.radio_channel'
    EXTRA_MEDIA_FOCUS = 'android.intent.extra.focus'
    EXTRA_SCREEN_ORIENTATION = 'android.intent.extra.screenOrientation'
    EXTRA_FULL_SCREEN = 'android.intent.extra.fullScreen'
    EXTRA_SHOW_ACTION_ICONS = 'android.intent.extra.showActionIcons'
    EXTRA_FINISH_ON_COMPLETION = 'android.intent.extra.finishOnCompletion'
    INTENT_ACTION_STILL_IMAGE_CAMERA = 'android.media.action.STILL_IMAGE_CAMERA'
    META_DATA_STILL_IMAGE_CAMERA_PREWARM_SERVICE = 'android.media.still_image_camera_preview_service'
    META_DATA_REVIEW_GALLERY_PREWARM_SERVICE = 'android.media.review_gallery_prewarm_service'
    INTENT_ACTION_STILL_IMAGE_CAMERA_SECURE = 'android.media.action.STILL_IMAGE_CAMERA_SECURE'
    INTENT_ACTION_VIDEO_CAMERA = 'android.media.action.VIDEO_CAMERA'
    ACTION_IMAGE_CAPTURE = 'android.media.action.IMAGE_CAPTURE'
    ACTION_IMAGE_CAPTURE_SECURE = 'android.media.action.IMAGE_CAPTURE_SECURE'
    ACTION_VIDEO_CAPTURE = 'android.media.action.VIDEO_CAPTURE'
    ACTION_REVIEW = 'android.provider.action.REVIEW'
    ACTION_REVIEW_SECURE = 'android.provider.action.REVIEW_SECURE'
    EXTRA_BRIGHTNESS = 'android.provider.extra.BRIGHTNESS'
    EXTRA_VIDEO_QUALITY = 'android.intent.extra.videoQuality'
    EXTRA_SIZE_LIMIT = 'android.intent.extra.sizeLimit'
    EXTRA_DURATION_LIMIT = 'android.intent.extra.durationLimit'
    EXTRA_OUTPUT = 'output'
    ACTION_PICK_IMAGES = 'android.provider.action.PICK_IMAGES'
    ACTION_PICK_IMAGES_SETTINGS = 'android.provider.action.PICK_IMAGES_SETTINGS'
    EXTRA_PICK_IMAGES_MAX = 'android.provider.extra.PICK_IMAGES_MAX'
    EXTRA_ACCEPT_ORIGINAL_MEDIA_FORMAT = 'android.provider.extra.ACCEPT_ORIGINAL_MEDIA_FORMAT'
    EXTRA_MEDIA_CAPABILITIES = 'android.provider.extra.MEDIA_CAPABILITIES'
    EXTRA_MEDIA_CAPABILITIES_UID = 'android.provider.extra.MEDIA_CAPABILITIES_UID'
    UNKNOWN_STRING = '<unknown>'
    QUERY_ARG_RELATED_URI = 'android:query-arg-related-uri'
    QUERY_ARG_INCLUDE_RECENTLY_UNMOUNTED_VOLUMES = 'android:query-arg-recently-unmounted-volumes'
    QUERY_ARG_MATCH_PENDING = 'android:query-arg-match-pending'
    QUERY_ARG_MATCH_TRASHED = 'android:query-arg-match-trashed'
    QUERY_ARG_MATCH_FAVORITE = 'android:query-arg-match-favorite'
    MATCH_DEFAULT = 0
    MATCH_INCLUDE = 1
    MATCH_EXCLUDE = 2
    MATCH_ONLY = 3
    MEDIA_SCANNER_VOLUME = 'volume'
    MEDIA_IGNORE_FILENAME = '.nomedia'
    AUTHORITY_URI = None
    RESOLVE_PLAYLIST_MEMBERS_CALL = 'resolve_playlist_members'
    SCAN_FILE_CALL = 'scan_file'
    SCAN_VOLUME_CALL = 'scan_volume'
    CREATE_WRITE_REQUEST_CALL = 'create_write_request'
    CREATE_TRASH_REQUEST_CALL = 'create_trash_request'
    CREATE_FAVORITE_REQUEST_CALL = 'create_favorite_request'
    CREATE_DELETE_REQUEST_CALL = 'create_delete_request'
    GET_VERSION_CALL = 'get_version'
    GET_GENERATION_CALL = 'get_generation'
    GET_DOCUMENT_URI_CALL = 'get_document_uri'
    GET_MEDIA_URI_CALL = 'get_media_uri'
    EXTRA_URI = 'uri'
    EXTRA_CLIP_DATA = 'clip_data'
    EXTRA_CONTENT_VALUES = 'content_values'
    EXTRA_RESULT = 'result'

    @staticmethod
    def getPickImagesMaxLimit():
        return 100

    @staticmethod
    def setIncludePending(uri):
        return uri.buildUpon().appendQueryParameter(_INCLUDE_PENDING, '1').build()

    @staticmethod
    def getIncludePending(uri):
        return uri.getBooleanQueryParameter(_INCLUDE_PENDING, False)

    @staticmethod
    def setRequireOriginal(uri):
        return uri.buildUpon().appendQueryParameter(_REQUIRE_ORIGINAL, '1').build()

    @staticmethod
    def getRequireOriginal(uri):
        return uri.getBooleanQueryParameter(_REQUIRE_ORIGINAL, False)

    @staticmethod
    def _create_request(resolver, method, uris, values):
        _require(resolver, 'resolver')
        _require(uris, 'uris')
        clip_class = jvm.python_class('android.content.ClipData')
        items = _iterate(uris)
        if not items:
            raise _exc('java.util.NoSuchElementException')
        clip = clip_class.newRawUri(None, items[0])
        for uri in items[1:]:
            clip.addItem(clip_class.newRawUri(None, uri).getItemAt(0))
        extras = Bundle()
        extras.putParcelable(MediaStore.EXTRA_CLIP_DATA, clip)
        if values is not None:
            extras.putParcelable(MediaStore.EXTRA_CONTENT_VALUES, values)
        return resolver.call(MediaStore.AUTHORITY, method, None, extras).getParcelable(MediaStore.EXTRA_RESULT)

    @staticmethod
    def createWriteRequest(resolver, uris):
        return MediaStore._create_request(resolver, MediaStore.CREATE_WRITE_REQUEST_CALL, uris, None)

    @staticmethod
    def createTrashRequest(resolver, uris, value):
        from onegram.emulation.android_database import ContentValues
        values = ContentValues()
        values.put(MediaStore.MediaColumns.IS_TRASHED, 1 if value else 0)
        return MediaStore._create_request(resolver, MediaStore.CREATE_TRASH_REQUEST_CALL, uris, values)

    @staticmethod
    def createFavoriteRequest(resolver, uris, value):
        from onegram.emulation.android_database import ContentValues
        values = ContentValues()
        values.put(MediaStore.MediaColumns.IS_FAVORITE, 1 if value else 0)
        return MediaStore._create_request(resolver, MediaStore.CREATE_FAVORITE_REQUEST_CALL, uris, values)

    @staticmethod
    def createDeleteRequest(resolver, uris):
        return MediaStore._create_request(resolver, MediaStore.CREATE_DELETE_REQUEST_CALL, uris, None)

    @staticmethod
    def getExternalVolumeNames(context):
        from onegram.emulation.java_util_collections import Collections
        from onegram.jcollections import LinkedHashSet
        return Collections.unmodifiableSet(LinkedHashSet([MediaStore.VOLUME_EXTERNAL_PRIMARY]))

    @staticmethod
    def getRecentExternalVolumeNames(context):
        return MediaStore.getExternalVolumeNames(context)

    @staticmethod
    def getVolumeName(target):
        if isinstance(target, java_io.File):
            path = os.path.abspath(target.getPath())
            root = _external_root()
            if path == root or path.startswith(root.rstrip(os.sep) + os.sep):
                return MediaStore.VOLUME_EXTERNAL_PRIMARY
            match = re.search(r'/storage/([^/]+)', path)
            if match:
                name = match.group(1)
                return MediaStore.VOLUME_EXTERNAL_PRIMARY if name == 'emulated' else name.lower()
            return MediaStore.VOLUME_INTERNAL
        uri = target
        if uri.getAuthority() == MediaStore.AUTHORITY:
            segments = uri.getPathSegments()
            if segments is not None and segments.size() > 0:
                return segments.get(0)
        raise _exc('java.lang.IllegalArgumentException', 'Missing volume name: ' + uri.toString())

    @staticmethod
    def getVersion(context, volume_name=None):
        from onegram.emulation.android_content import Intent
        resolver = context.getContentResolver()
        client = resolver.acquireContentProviderClient(MediaStore.AUTHORITY)
        try:
            arguments = Bundle()
            arguments.putString(Intent.EXTRA_TEXT, MediaStore.VOLUME_EXTERNAL_PRIMARY if volume_name is None else volume_name)
            result = client.call(MediaStore.GET_VERSION_CALL, None, arguments)
            return result.getString(Intent.EXTRA_TEXT)
        finally:
            client.close()

    @staticmethod
    def getGeneration(target, volume_name):
        from onegram.emulation.android_content import Intent
        resolver = target if isinstance(target, ContentResolver) else target.getContentResolver()
        arguments = Bundle()
        arguments.putString(Intent.EXTRA_TEXT, volume_name)
        result = resolver.call(MediaStore.AUTHORITY, MediaStore.GET_GENERATION_CALL, None, arguments)
        return result.getLong(Intent.EXTRA_INDEX)

    @staticmethod
    def getMediaUri(context, document_uri):
        _require(document_uri, 'documentUri')
        if document_uri.getAuthority() == MediaStore.AUTHORITY:
            return document_uri
        path = None
        from onegram.emulation import android_content_resolver
        path = android_content_resolver.local_file(document_uri)
        if path is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown document URI: ' + document_uri.toString())
        provider = _media_provider()
        identifier = provider.id_for_path(path)
        if identifier is None:
            return None
        return MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY, identifier)

    @staticmethod
    def scanFile(resolver, file):
        result = resolver.call(MediaStore.AUTHORITY, MediaStore.SCAN_FILE_CALL, file.getAbsolutePath(), None)
        return result.getParcelable(MediaStore.EXTRA_URI)

    @staticmethod
    def canManageMedia(context):
        return False

    @staticmethod
    def isCurrentSystemGallery(resolver, uid, package_name):
        return False

    @staticmethod
    def getRedactedUri(resolver, uri):
        return None

    @staticmethod
    def getOriginalMediaFormatFileDescriptor(context, descriptor):
        return ParcelFileDescriptor.dup(descriptor) if hasattr(descriptor, 'dup') else descriptor

    @java_interface('android.provider.MediaStore$MediaColumns')
    class MediaColumns(BaseColumns):
        DATA = '_data'
        SIZE = '_size'
        DISPLAY_NAME = '_display_name'
        DATE_ADDED = 'date_added'
        DATE_MODIFIED = 'date_modified'
        DATE_TAKEN = 'datetaken'
        MIME_TYPE = 'mime_type'
        IS_DRM = 'is_drm'
        IS_PENDING = 'is_pending'
        IS_TRASHED = 'is_trashed'
        DATE_EXPIRES = 'date_expires'
        WIDTH = 'width'
        HEIGHT = 'height'
        RESOLUTION = 'resolution'
        OWNER_PACKAGE_NAME = 'owner_package_name'
        VOLUME_NAME = 'volume_name'
        RELATIVE_PATH = 'relative_path'
        BUCKET_ID = 'bucket_id'
        BUCKET_DISPLAY_NAME = 'bucket_display_name'
        DOCUMENT_ID = 'document_id'
        INSTANCE_ID = 'instance_id'
        ORIGINAL_DOCUMENT_ID = 'original_document_id'
        ORIENTATION = 'orientation'
        IS_FAVORITE = 'is_favorite'
        IS_DOWNLOAD = 'is_download'
        GENERATION_ADDED = 'generation_added'
        GENERATION_MODIFIED = 'generation_modified'
        XMP = 'xmp'
        CD_TRACK_NUMBER = 'cd_track_number'
        ALBUM = 'album'
        ARTIST = 'artist'
        AUTHOR = 'author'
        COMPOSER = 'composer'
        GENRE = 'genre'
        TITLE = 'title'
        YEAR = 'year'
        DURATION = 'duration'
        NUM_TRACKS = 'num_tracks'
        WRITER = 'writer'
        ALBUM_ARTIST = 'album_artist'
        DISC_NUMBER = 'disc_number'
        COMPILATION = 'compilation'
        BITRATE = 'bitrate'
        CAPTURE_FRAMERATE = 'capture_framerate'

    @java_interface('android.provider.MediaStore$PickerMediaColumns')
    class PickerMediaColumns(JavaObject):
        DATA = '_data'
        SIZE = '_size'
        DISPLAY_NAME = '_display_name'
        DATE_TAKEN = 'datetaken'
        MIME_TYPE = 'mime_type'
        DURATION_MILLIS = 'duration'
        WIDTH = 'width'
        HEIGHT = 'height'
        ORIENTATION = 'orientation'

    @java_class('android.provider.MediaStore$Files')
    class Files(JavaObject):
        @java_interface('android.provider.MediaStore$Files$FileColumns')
        class FileColumns(JavaObject):
            PARENT = 'parent'
            MIME_TYPE = 'mime_type'
            MEDIA_TYPE = 'media_type'
            MEDIA_TYPE_NONE = 0
            MEDIA_TYPE_IMAGE = 1
            MEDIA_TYPE_AUDIO = 2
            MEDIA_TYPE_VIDEO = 3
            MEDIA_TYPE_PLAYLIST = 4
            MEDIA_TYPE_SUBTITLE = 5
            MEDIA_TYPE_DOCUMENT = 6

        @staticmethod
        def getContentUri(volume_name, *row_id):
            uri = MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('file').build()
            return ContentUris.withAppendedId(uri, row_id[0]) if row_id else uri

    @java_interface('android.provider.MediaStore$DownloadColumns')
    class DownloadColumns(JavaObject):
        DOWNLOAD_URI = 'download_uri'
        REFERER_URI = 'referer_uri'

    @java_class('android.provider.MediaStore$Downloads')
    class Downloads(JavaObject):
        CONTENT_TYPE = 'vnd.android.cursor.dir/download'

        @staticmethod
        def getContentUri(volume_name, *identifier):
            uri = MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('downloads').build()
            return ContentUris.withAppendedId(uri, identifier[0]) if identifier else uri

        @staticmethod
        def getContentUriForPath(path):
            return MediaStore.Downloads.getContentUri(MediaStore.getVolumeName(java_io.File(path)))

    @java_class('android.provider.MediaStore$Images')
    class Images(JavaObject):
        @java_interface('android.provider.MediaStore$Images$ImageColumns')
        class ImageColumns(JavaObject):
            PICASA_ID = 'picasa_id'
            IS_PRIVATE = 'isprivate'
            LATITUDE = 'latitude'
            LONGITUDE = 'longitude'
            MINI_THUMB_MAGIC = 'mini_thumb_magic'
            DESCRIPTION = 'description'
            EXPOSURE_TIME = 'exposure_time'
            F_NUMBER = 'f_number'
            ISO = 'iso'
            SCENE_CAPTURE_TYPE = 'scene_capture_type'

        @java_class('android.provider.MediaStore$Images$Media')
        class Media(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/image'
            DEFAULT_SORT_ORDER = 'bucket_display_name'

            @staticmethod
            def query(resolver, uri, projection, *arguments):
                if not arguments:
                    return resolver.query(uri, projection, None, None, MediaStore.Images.Media.DEFAULT_SORT_ORDER)
                if len(arguments) == 2:
                    return resolver.query(uri, projection, arguments[0], None, arguments[1] or MediaStore.Images.Media.DEFAULT_SORT_ORDER)
                return resolver.query(uri, projection, arguments[0], arguments[1], arguments[2] or MediaStore.Images.Media.DEFAULT_SORT_ORDER)

            @staticmethod
            def getBitmap(resolver, url):
                stream = resolver.openInputStream(url)
                bitmap = jvm.python_class('android.graphics.BitmapFactory').decodeStream(stream)
                stream.close()
                return bitmap

            @staticmethod
            def insertImage(resolver, source, title, description):
                if isinstance(source, str):
                    bitmap = jvm.python_class('android.graphics.BitmapFactory').decodeFile(source)
                    if bitmap is None:
                        raise java_io.FileNotFoundException('Failed to decode ' + source)
                    source = bitmap
                from onegram.emulation.android_database import ContentValues
                if not title:
                    title = 'Image'
                now = int(time.time() * 1000)
                values = ContentValues()
                values.put(MediaStore.MediaColumns.DISPLAY_NAME, title)
                values.put(MediaStore.MediaColumns.MIME_TYPE, 'image/jpeg')
                values.put(MediaStore.MediaColumns.DATE_ADDED, now // 1000)
                values.put(MediaStore.MediaColumns.DATE_MODIFIED, now // 1000)
                values.put(MediaStore.MediaColumns.IS_PENDING, 1)
                uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                try:
                    stream = resolver.openOutputStream(uri)
                    try:
                        source.compress(jvm.python_class('android.graphics.Bitmap$CompressFormat').JPEG, 90, stream)
                    finally:
                        stream.close()
                    values.clear()
                    values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                    resolver.update(uri, values, None, None)
                    return uri.toString()
                except Exception:
                    sink.write(5, _TAG, 'Failed to insert image')
                    resolver.delete(uri, None, None)
                    return None

            @staticmethod
            def getContentUri(volume_name, *identifier):
                uri = MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('images').appendPath('media').build()
                return ContentUris.withAppendedId(uri, identifier[0]) if identifier else uri

        @java_class('android.provider.MediaStore$Images$Thumbnails')
        class Thumbnails(BaseColumns):
            DEFAULT_SORT_ORDER = 'image_id ASC'
            DATA = '_data'
            IMAGE_ID = 'image_id'
            KIND = 'kind'
            THUMB_DATA = 'thumb_data'
            WIDTH = 'width'
            HEIGHT = 'height'
            MINI_KIND = 1
            FULL_SCREEN_KIND = 2
            MICRO_KIND = 3

            @staticmethod
            def query(resolver, uri, projection):
                return resolver.query(uri, projection, None, None, MediaStore.Images.Thumbnails.DEFAULT_SORT_ORDER)

            @staticmethod
            def queryMiniThumbnails(resolver, uri, kind, projection):
                return resolver.query(uri, projection, 'kind = ' + str(int(kind)), None, MediaStore.Images.Thumbnails.DEFAULT_SORT_ORDER)

            @staticmethod
            def queryMiniThumbnail(resolver, original_id, kind, projection):
                return resolver.query(MediaStore.Images.Thumbnails.EXTERNAL_CONTENT_URI, projection,
                                      'image_id = %d AND kind = %d' % (int(original_id), int(kind)), None, None)

            @staticmethod
            def cancelThumbnailRequest(resolver, original_id, *group_id):
                _cancel_thumbnail(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, original_id)

            @staticmethod
            def getThumbnail(resolver, image_id, *arguments):
                kind, options = arguments[-2], arguments[-1]
                uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, image_id)
                return _thumbnail(resolver, uri, kind, options)

            @staticmethod
            def getContentUri(volume_name):
                return MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('images').appendPath('thumbnails').build()

            @staticmethod
            def getKindSize(kind):
                return _kind_size(kind)

    @java_class('android.provider.MediaStore$Audio')
    class Audio(JavaObject):
        _TRIM_BEFORE = re.compile(r'(?i)(^(the|an|a) |,\s*(the|an|a)$|[^\w\s]|^\s+|\s+$)')
        _TRIM_AFTER = re.compile(r'(^(00)+|(00)+$)')

        @java_interface('android.provider.MediaStore$Audio$AudioColumns')
        class AudioColumns(JavaObject):
            TITLE_KEY = 'title_key'
            BOOKMARK = 'bookmark'
            ARTIST_ID = 'artist_id'
            ARTIST_KEY = 'artist_key'
            ALBUM_ID = 'album_id'
            ALBUM_KEY = 'album_key'
            TRACK = 'track'
            YEAR = 'year'
            IS_MUSIC = 'is_music'
            IS_PODCAST = 'is_podcast'
            IS_RINGTONE = 'is_ringtone'
            IS_ALARM = 'is_alarm'
            IS_NOTIFICATION = 'is_notification'
            IS_AUDIOBOOK = 'is_audiobook'
            IS_RECORDING = 'is_recording'
            GENRE_ID = 'genre_id'
            GENRE = 'genre'
            GENRE_KEY = 'genre_key'
            TITLE_RESOURCE_URI = 'title_resource_uri'

        @staticmethod
        def keyFor(name):
            if not name:
                return ''
            if name == MediaStore.UNKNOWN_STRING:
                return '01'
            sort_first = name.startswith('\001')
            name = MediaStore.Audio._TRIM_BEFORE.sub('', name)
            if not name:
                return ''
            from onegram.emulation.java_locale import Locale
            from onegram.emulation.java_text_collator import Collator
            collator = Collator.getInstance(Locale.ROOT)
            collator.setStrength(Collator.PRIMARY)
            name = ''.join('%02x' % (int(value) & 0xff) for value in collator.getCollationKey(name).toByteArray())
            name = MediaStore.Audio._TRIM_AFTER.sub('', name)
            if sort_first:
                name = '01' + name
            return name

        @java_class('android.provider.MediaStore$Audio$Media')
        class Media(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/audio'
            ENTRY_CONTENT_TYPE = 'vnd.android.cursor.item/audio'
            RECORD_SOUND_ACTION = 'android.provider.MediaStore.RECORD_SOUND'
            EXTRA_MAX_BYTES = 'android.provider.MediaStore.extra.MAX_BYTES'
            DEFAULT_SORT_ORDER = 'title_key'

            @staticmethod
            def getContentUri(volume_name, *identifier):
                uri = MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('audio').appendPath('media').build()
                return ContentUris.withAppendedId(uri, identifier[0]) if identifier else uri

            @staticmethod
            def getContentUriForPath(path):
                return MediaStore.Audio.Media.getContentUri(MediaStore.getVolumeName(java_io.File(path)))

        @java_interface('android.provider.MediaStore$Audio$GenresColumns')
        class GenresColumns(JavaObject):
            NAME = 'name'

        @java_class('android.provider.MediaStore$Audio$Genres')
        class Genres(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/genre'
            ENTRY_CONTENT_TYPE = 'vnd.android.cursor.item/genre'
            DEFAULT_SORT_ORDER = 'name'

            @staticmethod
            def getContentUri(volume_name):
                return MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('audio').appendPath('genres').build()

            @staticmethod
            def getContentUriForAudioId(volume_name, audio_id):
                return ContentUris.withAppendedId(MediaStore.Audio.Media.getContentUri(volume_name), audio_id).buildUpon().appendPath('genres').build()

            @java_class('android.provider.MediaStore$Audio$Genres$Members')
            class Members(JavaObject):
                CONTENT_DIRECTORY = 'members'
                AUDIO_ID = 'audio_id'
                GENRE_ID = 'genre_id'
                DEFAULT_SORT_ORDER = 'title_key'

                @staticmethod
                def getContentUri(volume_name, genre_id):
                    return ContentUris.withAppendedId(MediaStore.Audio.Genres.getContentUri(volume_name), genre_id).buildUpon().appendPath('members').build()

        @java_interface('android.provider.MediaStore$Audio$PlaylistsColumns')
        class PlaylistsColumns(JavaObject):
            NAME = 'name'
            DATA = '_data'
            DATE_ADDED = 'date_added'
            DATE_MODIFIED = 'date_modified'

        @java_class('android.provider.MediaStore$Audio$Playlists')
        class Playlists(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/playlist'
            ENTRY_CONTENT_TYPE = 'vnd.android.cursor.item/playlist'
            DEFAULT_SORT_ORDER = 'name'

            @staticmethod
            def getContentUri(volume_name):
                return MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('audio').appendPath('playlists').build()

            @java_class('android.provider.MediaStore$Audio$Playlists$Members')
            class Members(JavaObject):
                _ID = '_id'
                CONTENT_DIRECTORY = 'members'
                AUDIO_ID = 'audio_id'
                PLAYLIST_ID = 'playlist_id'
                PLAY_ORDER = 'play_order'
                DEFAULT_SORT_ORDER = 'play_order'

                @staticmethod
                def getContentUri(volume_name, playlist_id):
                    return ContentUris.withAppendedId(MediaStore.Audio.Playlists.getContentUri(volume_name), playlist_id).buildUpon().appendPath('members').build()

                @staticmethod
                def moveItem(resolver, playlist_id, start, end):
                    uri = MediaStore.Audio.Playlists.Members.getContentUri(MediaStore.VOLUME_EXTERNAL, playlist_id).buildUpon() \
                        .appendEncodedPath(str(int(start))).appendQueryParameter('move', 'true').build()
                    from onegram.emulation.android_database import ContentValues
                    values = ContentValues()
                    values.put(MediaStore.Audio.Playlists.Members.PLAY_ORDER, int(end))
                    return resolver.update(uri, values, None, None) != 0

        @java_interface('android.provider.MediaStore$Audio$ArtistColumns')
        class ArtistColumns(JavaObject):
            ARTIST = 'artist'
            ARTIST_KEY = 'artist_key'
            NUMBER_OF_ALBUMS = 'number_of_albums'
            NUMBER_OF_TRACKS = 'number_of_tracks'

        @java_class('android.provider.MediaStore$Audio$Artists')
        class Artists(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/artists'
            ENTRY_CONTENT_TYPE = 'vnd.android.cursor.item/artist'
            DEFAULT_SORT_ORDER = 'artist_key'

            @staticmethod
            def getContentUri(volume_name):
                return MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('audio').appendPath('artists').build()

            @java_class('android.provider.MediaStore$Audio$Artists$Albums')
            class Albums(JavaObject):
                @staticmethod
                def getContentUri(volume_name, artist_id):
                    return ContentUris.withAppendedId(MediaStore.Audio.Artists.getContentUri(volume_name), artist_id).buildUpon().appendPath('albums').build()

        @java_interface('android.provider.MediaStore$Audio$AlbumColumns')
        class AlbumColumns(JavaObject):
            ALBUM_ID = 'album_id'
            ALBUM = 'album'
            ARTIST_ID = 'artist_id'
            ARTIST = 'artist'
            ARTIST_KEY = 'artist_key'
            NUMBER_OF_SONGS = 'numsongs'
            NUMBER_OF_SONGS_FOR_ARTIST = 'numsongs_by_artist'
            FIRST_YEAR = 'minyear'
            LAST_YEAR = 'maxyear'
            ALBUM_KEY = 'album_key'
            ALBUM_ART = 'album_art'

        @java_class('android.provider.MediaStore$Audio$Albums')
        class Albums(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/albums'
            ENTRY_CONTENT_TYPE = 'vnd.android.cursor.item/album'
            DEFAULT_SORT_ORDER = 'album_key'

            @staticmethod
            def getContentUri(volume_name):
                return MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('audio').appendPath('albums').build()

        @java_class('android.provider.MediaStore$Audio$Radio')
        class Radio(JavaObject):
            ENTRY_CONTENT_TYPE = 'vnd.android.cursor.item/radio'

    @java_class('android.provider.MediaStore$Video')
    class Video(JavaObject):
        DEFAULT_SORT_ORDER = '_display_name'

        @staticmethod
        def query(resolver, uri, projection):
            return resolver.query(uri, projection, None, None, MediaStore.Video.DEFAULT_SORT_ORDER)

        @java_interface('android.provider.MediaStore$Video$VideoColumns')
        class VideoColumns(JavaObject):
            DESCRIPTION = 'description'
            IS_PRIVATE = 'isprivate'
            TAGS = 'tags'
            CATEGORY = 'category'
            LANGUAGE = 'language'
            LATITUDE = 'latitude'
            LONGITUDE = 'longitude'
            MINI_THUMB_MAGIC = 'mini_thumb_magic'
            BOOKMARK = 'bookmark'
            COLOR_STANDARD = 'color_standard'
            COLOR_TRANSFER = 'color_transfer'
            COLOR_RANGE = 'color_range'

        @java_class('android.provider.MediaStore$Video$Media')
        class Media(JavaObject):
            CONTENT_TYPE = 'vnd.android.cursor.dir/video'
            DEFAULT_SORT_ORDER = 'title'

            @staticmethod
            def getContentUri(volume_name, *identifier):
                uri = MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('video').appendPath('media').build()
                return ContentUris.withAppendedId(uri, identifier[0]) if identifier else uri

        @java_class('android.provider.MediaStore$Video$Thumbnails')
        class Thumbnails(BaseColumns):
            DEFAULT_SORT_ORDER = 'video_id ASC'
            DATA = '_data'
            VIDEO_ID = 'video_id'
            KIND = 'kind'
            WIDTH = 'width'
            HEIGHT = 'height'
            MINI_KIND = 1
            FULL_SCREEN_KIND = 2
            MICRO_KIND = 3

            @staticmethod
            def cancelThumbnailRequest(resolver, original_id, *group_id):
                _cancel_thumbnail(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, original_id)

            @staticmethod
            def getThumbnail(resolver, original_id, *arguments):
                kind, options = arguments[-2], arguments[-1]
                uri = ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, original_id)
                return _thumbnail(resolver, uri, kind, options)

            @staticmethod
            def getContentUri(volume_name):
                return MediaStore.AUTHORITY_URI.buildUpon().appendPath(volume_name).appendPath('video').appendPath('thumbnails').build()

            @staticmethod
            def getKindSize(kind):
                return _kind_size(kind)


def _require(value, name):
    if value is None:
        raise _exc('java.lang.NullPointerException', name)
    return value


_COLUMN_INTERFACES = (MediaStore.MediaColumns, MediaStore.Files.FileColumns, MediaStore.DownloadColumns, MediaStore.Images.ImageColumns,
                      MediaStore.Video.VideoColumns, MediaStore.Audio.AudioColumns)


def _bind_columns():
    for owner, interfaces in ((MediaStore.Files.FileColumns, (MediaStore.MediaColumns,)),
                              (MediaStore.DownloadColumns, (MediaStore.MediaColumns,)),
                              (MediaStore.Images.ImageColumns, (MediaStore.MediaColumns,)),
                              (MediaStore.Images.Media, (MediaStore.Images.ImageColumns,)),
                              (MediaStore.Downloads, (MediaStore.DownloadColumns,)),
                              (MediaStore.Video.VideoColumns, (MediaStore.MediaColumns,)),
                              (MediaStore.Video.Media, (MediaStore.Video.VideoColumns,)),
                              (MediaStore.Audio.AudioColumns, (MediaStore.MediaColumns,)),
                              (MediaStore.Audio.Media, (MediaStore.Audio.AudioColumns,)),
                              (MediaStore.Audio.Genres, (BaseColumns, MediaStore.Audio.GenresColumns)),
                              (MediaStore.Audio.Genres.Members, (MediaStore.Audio.AudioColumns,)),
                              (MediaStore.Audio.PlaylistsColumns, (MediaStore.MediaColumns,)),
                              (MediaStore.Audio.Playlists, (BaseColumns, MediaStore.Audio.PlaylistsColumns)),
                              (MediaStore.Audio.Playlists.Members, (MediaStore.Audio.AudioColumns,)),
                              (MediaStore.Audio.Artists, (BaseColumns, MediaStore.Audio.ArtistColumns)),
                              (MediaStore.Audio.Artists.Albums, (MediaStore.Audio.AlbumColumns,)),
                              (MediaStore.Audio.Albums, (BaseColumns, MediaStore.Audio.AlbumColumns))):
        for interface in interfaces:
            for klass in reversed(interface.__mro__):
                for name, value in klass.__dict__.items():
                    if name.isupper() or name.startswith('_ID') or name == '_COUNT':
                        if isinstance(value, (str, int)) and name not in owner.__dict__:
                            setattr(owner, name, value)


_bind_columns()

MediaStore.AUTHORITY_URI = _uri('content://' + MediaStore.AUTHORITY)
for _owner in (MediaStore.Downloads, MediaStore.Images.Media, MediaStore.Images.Thumbnails, MediaStore.Audio.Media, MediaStore.Audio.Genres,
               MediaStore.Audio.Playlists, MediaStore.Audio.Artists, MediaStore.Audio.Albums, MediaStore.Video.Media, MediaStore.Video.Thumbnails):
    _owner.INTERNAL_CONTENT_URI = _owner.getContentUri(MediaStore.VOLUME_INTERNAL)
    _owner.EXTERNAL_CONTENT_URI = _owner.getContentUri(MediaStore.VOLUME_EXTERNAL)
del _owner


def _kind_size(kind):
    from onegram.emulation.android_util_values import Size
    kind = int(kind)
    if kind == MediaStore.Images.Thumbnails.MICRO_KIND:
        return Size(96, 96)
    if kind == MediaStore.Images.Thumbnails.MINI_KIND:
        return Size(512, 384)
    if kind == MediaStore.Images.Thumbnails.FULL_SCREEN_KIND:
        return Size(1024, 786)
    raise _exc('java.lang.IllegalArgumentException', 'Unsupported kind: ' + str(kind))


_thumbnail_lock = threading.Lock()
_thumbnail_pending = {}


def _thumbnail(resolver, uri, kind, options):
    from onegram.emulation.android_os import CancellationSignal
    size = _kind_size(kind)
    signal = CancellationSignal()
    key = uri.toString()
    with _thumbnail_lock:
        _thumbnail_pending[key] = signal
    try:
        return resolver.loadThumbnail(uri, size, signal)
    except java_io.IOException:
        sink.write(5, _TAG, 'Failed to obtain thumbnail for ' + key)
        return None
    finally:
        with _thumbnail_lock:
            _thumbnail_pending.pop(key, None)


def _cancel_thumbnail(base, original_id):
    key = ContentUris.withAppendedId(base, original_id).toString()
    with _thumbnail_lock:
        signal = _thumbnail_pending.get(key)
    if signal is not None:
        signal.cancel()


def _external_root():
    from onegram.emulation.android_os import Environment
    return os.path.abspath(Environment.getExternalStorageDirectory().getPath())


def _media_provider():
    from onegram.emulation import android_content_resolver
    return android_content_resolver.provider_for(MediaStore.AUTHORITY)


_IMAGES = 'images'
_VIDEO = 'video'
_AUDIO = 'audio'
_DOWNLOADS = 'downloads'
_FILES = 'file'
_IMAGE_THUMBNAILS = 'images_thumbnails'
_VIDEO_THUMBNAILS = 'video_thumbnails'
_UNSUPPORTED = 'unsupported'

_MEDIA_TYPE = {_IMAGES: 1, _AUDIO: 2, _VIDEO: 3}
_TOP_LEVEL = {_IMAGES: 'image', _VIDEO: 'video', _AUDIO: 'audio'}
_DIR_TYPES = {_IMAGES: 'vnd.android.cursor.dir/image', _VIDEO: 'vnd.android.cursor.dir/video', _AUDIO: 'vnd.android.cursor.dir/audio',
              _DOWNLOADS: 'vnd.android.cursor.dir/download', _FILES: 'vnd.android.cursor.dir/file'}
_ALLOWED = {_IMAGES: ('DCIM', 'Pictures'), _VIDEO: ('DCIM', 'Movies', 'Pictures'),
            _AUDIO: ('Alarms', 'Audiobooks', 'Music', 'Notifications', 'Podcasts', 'Recordings', 'Ringtones'), _DOWNLOADS: ('Download',)}
_STANDARD = ('Alarms', 'Audiobooks', 'DCIM', 'Documents', 'Download', 'Movies', 'Music', 'Notifications', 'Pictures', 'Podcasts', 'Recordings',
             'Ringtones')
_DEFAULT_DIRECTORY = {_IMAGES: 'Pictures', _VIDEO: 'Movies', _AUDIO: 'Music', _DOWNLOADS: 'Download'}
_INTEGER_COLUMNS = frozenset(('_id', '_size', 'date_added', 'date_modified', 'datetaken', 'is_drm', 'is_pending', 'is_trashed', 'date_expires',
                              'width', 'height', 'orientation', 'is_favorite', 'generation_added', 'generation_modified', 'duration', 'media_type',
                              'format', 'parent', 'is_download', 'track', 'year', 'is_music', 'is_alarm', 'is_ringtone', 'is_notification',
                              'is_podcast', 'is_audiobook', 'is_recording', 'bookmark', 'bitrate', 'num_tracks', 'artist_id', 'album_id',
                              'genre_id', 'bucket_id', 'group_id', 'isprivate', 'mini_thumb_magic', 'disc_number', 'cd_track_number', 'iso',
                              'special_format'))
_REAL_COLUMNS = frozenset(('latitude', 'longitude', 'capture_framerate'))
_BLOB_COLUMNS = frozenset(('xmp',))
_PROTECTED_COLUMNS = frozenset(('_id', 'owner_package_name', 'volume_name', 'generation_added', 'generation_modified', 'media_type',
                                'is_download', 'bucket_id', 'bucket_display_name', 'primary_directory', 'secondary_directory'))
_SYSTEM_SOUND_DIRECTORIES = (('/System/Library/Audio/UISounds', 'Notifications', 'is_notification'), ('/Library/Ringtones', 'Ringtones', 'is_ringtone'))


def _columns():
    names = []
    for interface in _COLUMN_INTERFACES:
        for klass in reversed(interface.__mro__):
            for name, value in klass.__dict__.items():
                if isinstance(value, str) and name.isupper() and value not in names and value != '_count' and re.match(r'^[a-z_][a-z0-9_]*$', value):
                    names.append(value)
    for name in ('primary_directory', 'secondary_directory', 'is_download', 'format', 'parent'):
        if name not in names:
            names.append(name)
    if '_id' in names:
        names.remove('_id')
    return ['_id'] + names


def _column_type(name):
    if name in _INTEGER_COLUMNS:
        return 'INTEGER'
    if name in _REAL_COLUMNS:
        return 'REAL'
    if name in _BLOB_COLUMNS:
        return 'BLOB'
    return 'TEXT'


def _mime_for_name(name):
    from onegram.emulation.android_webkit_mime import MimeTypeMap
    index = name.rfind('.')
    if index < 0:
        return 'application/octet-stream'
    mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(name[index + 1:].lower())
    return mime if mime is not None else 'application/octet-stream'


def _extension_for_mime(mime):
    from onegram.emulation.android_webkit_mime import MimeTypeMap
    return MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)


def _media_type_for_mime(mime):
    if mime is None:
        return 0
    top = mime.split('/', 1)[0]
    if top == 'image':
        return 1
    if top == 'audio':
        return 4 if mime in ('audio/x-mpegurl', 'audio/mpegurl', 'audio/x-scpls') else 2
    if top == 'video':
        return 3
    if mime in ('application/x-subrip', 'text/vtt', 'application/ttml+xml'):
        return 5
    if top == 'text' or mime in ('application/pdf', 'application/msword', 'application/rtf', 'application/epub+zip') \
            or mime.startswith('application/vnd.openxmlformats-officedocument') or mime.startswith('application/vnd.ms-') \
            or mime.startswith('application/vnd.oasis.opendocument'):
        return 6
    return 0


def _split_name(mime, display_name):
    if mime == 'vnd.android.document/directory':
        return display_name, None
    index = display_name.rfind('.')
    if index > 0:
        name, extension = display_name[:index], display_name[index + 1:]
        known = _mime_for_name(display_name)
        if known == mime or mime == 'application/octet-stream':
            return name, extension
        wanted = _extension_for_mime(mime)
        if wanted is None:
            return name, extension
        return display_name, wanted
    return display_name, _extension_for_mime(mime) if mime != 'application/octet-stream' else None


def _sanitize_name(name):
    name = re.sub(r'[\x00-\x1f"*/:<>?\\|\x7f]', '_', name)
    return name if name not in ('', '.', '..') else '(invalid)'


def _unique_name(directory, mime, display_name, reserved):
    name, extension = _split_name(mime, _sanitize_name(display_name))
    candidate = name + ('.' + extension if extension else '')
    count = 0
    while os.path.exists(os.path.join(directory, candidate)) or candidate in reserved:
        count += 1
        if count > 32:
            raise java_io.FileNotFoundException('Failed to create unique file')
        candidate = '%s (%d)%s' % (name, count, '.' + extension if extension else '')
    return candidate


def _hash_code(text):
    encoded = text.encode('utf-16-be')
    units = [(encoded[index] << 8) | encoded[index + 1] for index in range(0, len(encoded), 2)]
    value = 0
    for unit in units:
        value = (31 * value + unit) & 0xffffffff
    return value - (1 << 32) if value >= 1 << 31 else value


class _Match(object):
    __slots__ = ('volume', 'collection', 'identifier')

    def __init__(self, volume, collection, identifier):
        self.volume = volume
        self.collection = collection
        self.identifier = identifier


def _publish_to_library(path, mime):
    from onegram.native import native_views
    if not native_views.available():
        return False
    top = (mime or '').split('/', 1)[0]
    if top not in ('image', 'video'):
        return False
    from onegram import objc
    from onegram.native import uikit
    import ctypes
    library = uikit.uikit_library()

    def apply():
        try:
            if top == 'image':
                image = uikit.cls('UIImage').send('imageWithContentsOfFile:', path)
                if image is None:
                    return
                function = library.UIImageWriteToSavedPhotosAlbum
                function.restype = None
                function.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
                function(image.pointer, None, None, None)
                return
            try:
                compatible = library.UIVideoAtPathIsCompatibleWithSavedPhotosAlbum
                save = library.UISaveVideoAtPathToSavedPhotosAlbum
            except AttributeError:
                return
            compatible.restype = ctypes.c_bool
            compatible.argtypes = [ctypes.c_void_p]
            save.restype = None
            save.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
            text = objc.ns_string(path)
            if compatible(text.pointer):
                save(text.pointer, None, None, None)
        except Exception:
            sink.report_exception('MediaProvider publish')
    native_views.post(apply)
    return True


@java_class('com.android.providers.media.MediaProvider')
class MediaProvider(ContentProvider):
    def __init__(self):
        ContentProvider.__init__(self)
        self._lock = threading.RLock()
        self._database = None
        self._columns = _columns()
        self._version = None

    def onCreate(self):
        return True

    def _db(self):
        with self._lock:
            if self._database is None:
                from onegram import paths
                from onegram.emulation.android_database import SQLiteDatabase
                directory = os.path.join(paths.get('data'), 'databases')
                os.makedirs(directory, exist_ok=True)
                database = SQLiteDatabase.openOrCreateDatabase(os.path.join(directory, 'external.db'), None)
                definition = ', '.join('%s %s' % (name, 'INTEGER PRIMARY KEY AUTOINCREMENT' if name == '_id' else _column_type(name))
                                       for name in self._columns)
                database.execSQL('CREATE TABLE IF NOT EXISTS files (%s)' % definition)
                existing = set()
                cursor = database.rawQuery('PRAGMA table_info(files)', None)
                try:
                    while cursor.moveToNext():
                        existing.add(cursor.getString(1))
                finally:
                    cursor.close()
                for name in self._columns:
                    if name not in existing:
                        database.execSQL('ALTER TABLE files ADD COLUMN %s %s' % (name, _column_type(name)))
                database.execSQL('CREATE TABLE IF NOT EXISTS published (_id INTEGER PRIMARY KEY)')
                database.execSQL('CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)')
                self._database = database
                self._scan_internal()
            return self._database

    def _meta(self, key, default=None):
        cursor = self._db().rawQuery('SELECT value FROM meta WHERE key = ?', _string_array([key]))
        try:
            return cursor.getString(0) if cursor.moveToFirst() else default
        finally:
            cursor.close()

    def _set_meta(self, key, value):
        self._db().execSQL('INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)', jvm.array_type('java.lang.Object')([key, str(value)]))

    def _next_generation(self):
        with self._lock:
            value = int(self._meta('generation', '0')) + 1
            self._set_meta('generation', value)
            return value

    def _caller(self):
        package = self.getCallingPackage()
        return package if package is not None else self.getContext().getPackageName()

    def _match(self, uri):
        if uri.getAuthority() != MediaStore.AUTHORITY:
            raise _exc('java.lang.UnsupportedOperationException', 'Unknown or unsupported URL: ' + uri.toString())
        segments = [uri.getPathSegments().get(index) for index in range(uri.getPathSegments().size())]
        if not segments:
            raise _exc('java.lang.UnsupportedOperationException', 'Unknown or unsupported URL: ' + uri.toString())
        volume = segments[0]
        if volume not in (MediaStore.VOLUME_EXTERNAL, MediaStore.VOLUME_EXTERNAL_PRIMARY, MediaStore.VOLUME_INTERNAL):
            raise _exc('java.lang.IllegalArgumentException', 'Volume %s not found' % volume)
        rest = segments[1:]
        collection = _UNSUPPORTED
        identifier = None
        if len(rest) >= 2 and rest[0] in (_IMAGES, _VIDEO, _AUDIO) and rest[1] == 'media':
            collection = rest[0]
            tail = rest[2:]
        elif len(rest) >= 2 and rest[0] in (_IMAGES, _VIDEO) and rest[1] == 'thumbnails':
            collection = _IMAGE_THUMBNAILS if rest[0] == _IMAGES else _VIDEO_THUMBNAILS
            tail = rest[2:]
        elif rest and rest[0] in (_DOWNLOADS, _FILES):
            collection = rest[0]
            tail = rest[1:]
        else:
            tail = []
        if collection != _UNSUPPORTED:
            if len(tail) == 1 and tail[0].isdigit():
                identifier = int(tail[0])
            elif tail:
                collection = _UNSUPPORTED
        if collection == _UNSUPPORTED:
            raise _exc('java.lang.UnsupportedOperationException', 'Unknown or unsupported URL: ' + uri.toString())
        if volume == MediaStore.VOLUME_EXTERNAL:
            volume = MediaStore.VOLUME_EXTERNAL_PRIMARY
        return _Match(volume, collection, identifier)

    def _item_uri(self, collection, volume, identifier):
        if collection == _IMAGES:
            return MediaStore.Images.Media.getContentUri(volume, identifier)
        if collection == _VIDEO:
            return MediaStore.Video.Media.getContentUri(volume, identifier)
        if collection == _AUDIO:
            return MediaStore.Audio.Media.getContentUri(volume, identifier)
        if collection == _DOWNLOADS:
            return MediaStore.Downloads.getContentUri(volume, identifier)
        return MediaStore.Files.getContentUri(volume, identifier)

    def _collection_for_row(self, media_type, is_download):
        if media_type == 1:
            return _IMAGES
        if media_type == 3:
            return _VIDEO
        if media_type == 2:
            return _AUDIO
        if is_download:
            return _DOWNLOADS
        return _FILES

    def _where(self, match, extras, uri):
        clauses = []
        arguments = []
        clauses.append('volume_name = ?')
        arguments.append(MediaStore.VOLUME_INTERNAL if match.volume == MediaStore.VOLUME_INTERNAL else MediaStore.VOLUME_EXTERNAL_PRIMARY)
        if match.collection in _MEDIA_TYPE:
            clauses.append('media_type = %d' % _MEDIA_TYPE[match.collection])
        elif match.collection == _DOWNLOADS:
            clauses.append('is_download = 1')
        if match.identifier is not None:
            clauses.append('_id = %d' % match.identifier)
        pending = extras.getInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_DEFAULT) if extras is not None else MediaStore.MATCH_DEFAULT
        if uri is not None and MediaStore.getIncludePending(uri):
            pending = MediaStore.MATCH_INCLUDE
        trashed = extras.getInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_DEFAULT) if extras is not None else MediaStore.MATCH_DEFAULT
        favorite = extras.getInt(MediaStore.QUERY_ARG_MATCH_FAVORITE, MediaStore.MATCH_DEFAULT) if extras is not None else MediaStore.MATCH_DEFAULT
        if pending == MediaStore.MATCH_DEFAULT:
            clauses.append('(is_pending = 0 OR owner_package_name = ?)')
            arguments.append(self._caller())
        elif pending == MediaStore.MATCH_EXCLUDE:
            clauses.append('is_pending = 0')
        elif pending == MediaStore.MATCH_ONLY:
            clauses.append('is_pending = 1')
        if trashed in (MediaStore.MATCH_DEFAULT, MediaStore.MATCH_EXCLUDE):
            clauses.append('is_trashed = 0')
        elif trashed == MediaStore.MATCH_ONLY:
            clauses.append('is_trashed = 1')
        if favorite == MediaStore.MATCH_EXCLUDE:
            clauses.append('is_favorite = 0')
        elif favorite == MediaStore.MATCH_ONLY:
            clauses.append('is_favorite = 1')
        if extras is not None:
            selection = extras.getString(ContentResolver.QUERY_ARG_SQL_SELECTION)
            if selection:
                clauses.append('(' + selection + ')')
                selection_arguments = extras.getStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS)
                if selection_arguments is not None:
                    arguments.extend(selection_arguments)
        return ' AND '.join(clauses), arguments

    def query(self, uri, projection, *arguments):
        if len(arguments) != 2:
            return ContentProvider.query(self, uri, projection, *arguments)
        extras, signal = arguments
        match = self._match(uri)
        if match.collection in (_IMAGE_THUMBNAILS, _VIDEO_THUMBNAILS):
            from onegram.emulation.android_database import MatrixCursor
            columns = list(projection) if projection is not None else ['_id', '_data', 'image_id' if match.collection == _IMAGE_THUMBNAILS else 'video_id',
                                                                        'kind', 'width', 'height']
            return MatrixCursor(_string_array(columns), 0)
        where, where_arguments = self._where(match, extras, uri)
        sort = None
        limit = None
        if extras is not None:
            sort = extras.getString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER)
            if sort is None and extras.containsKey(ContentResolver.QUERY_ARG_SORT_COLUMNS):
                sort = ContentResolver.createSqlSortClause(extras)
            limit = extras.getString(ContentResolver.QUERY_ARG_SQL_LIMIT)
            if limit is None and extras.containsKey(ContentResolver.QUERY_ARG_LIMIT):
                limit = str(extras.getInt(ContentResolver.QUERY_ARG_LIMIT, 0))
                if extras.containsKey(ContentResolver.QUERY_ARG_OFFSET):
                    limit = '%s OFFSET %d' % (limit, extras.getInt(ContentResolver.QUERY_ARG_OFFSET, 0))
        if signal is not None:
            signal.throwIfCanceled()
        group_by = extras.getString(ContentResolver.QUERY_ARG_SQL_GROUP_BY) if extras is not None else None
        having = extras.getString(ContentResolver.QUERY_ARG_SQL_HAVING) if extras is not None else None
        cursor = self._db().query('files', projection, where, _string_array(str(value) for value in where_arguments), group_by, having, sort, limit)
        if hasattr(cursor, 'setNotificationUri'):
            cursor.setNotificationUri(self.getContext().getContentResolver(), uri)
        return cursor

    def _rows(self, match, extras, uri, columns):
        where, where_arguments = self._where(match, extras, uri)
        cursor = self._db().query('files', _string_array(columns), where, _string_array(str(value) for value in where_arguments), None, None, None)
        rows = []
        try:
            while cursor.moveToNext():
                rows.append({column: (cursor.getLong(index) if column in _INTEGER_COLUMNS and not cursor.isNull(index) else
                                      cursor.getString(index)) for index, column in enumerate(columns)})
        finally:
            cursor.close()
        return rows

    def getType(self, uri):
        match = self._match(uri)
        if match.identifier is None:
            if match.collection in _DIR_TYPES:
                return _DIR_TYPES[match.collection]
            return 'vnd.android.cursor.dir/image' if match.collection == _IMAGE_THUMBNAILS else 'vnd.android.cursor.dir/video'
        extras = Bundle()
        extras.putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE)
        extras.putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
        rows = self._rows(match, extras, uri, ['mime_type'])
        return rows[0]['mime_type'] if rows else None

    def _validate_directory(self, match, mime, relative_path, uri):
        primary = relative_path.split('/', 1)[0]
        canonical = next((name for name in _STANDARD if name.lower() == primary.lower()), None)
        collection = match.collection
        if collection == _FILES:
            media = _media_type_for_mime(mime)
            collection = {1: _IMAGES, 2: _AUDIO, 3: _VIDEO}.get(media, _FILES)
            allowed = _ALLOWED.get(collection, _STANDARD) if collection != _FILES else ('Download', 'Documents')
        else:
            allowed = _ALLOWED.get(collection, _STANDARD)
        if canonical is None or canonical not in allowed:
            raise _exc('java.lang.IllegalArgumentException', 'Primary directory %s not allowed for %s; allowed directories are [%s]'
                       % (primary, uri.toString(), ', '.join(allowed)))
        return canonical + relative_path[len(primary):]

    def _default_directory(self, collection, mime):
        if collection in _DEFAULT_DIRECTORY:
            return _DEFAULT_DIRECTORY[collection] + '/'
        media = _media_type_for_mime(mime)
        return {1: 'Pictures/', 2: 'Music/', 3: 'Movies/'}.get(media, 'Download/')

    @staticmethod
    def _sanitize_relative_path(path):
        parts = [part for part in str(path).replace('\\', '/').split('/') if part not in ('', '.')]
        if any(part == '..' for part in parts):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid path: ' + str(path))
        return '/'.join(_sanitize_name(part) for part in parts) + '/'

    def _directory_columns(self, relative_path, values):
        parts = [part for part in relative_path.split('/') if part]
        values['primary_directory'] = parts[0] if parts else None
        values['secondary_directory'] = parts[1] if len(parts) > 1 else None
        values['bucket_id'] = _hash_code(os.path.join(_external_root(), relative_path).rstrip('/').lower())
        values['bucket_display_name'] = parts[-1] if parts else None

    def insert(self, uri, values, *extras):
        match = self._match(uri)
        if match.identifier is not None or match.collection in (_IMAGE_THUMBNAILS, _VIDEO_THUMBNAILS):
            raise _exc('java.lang.UnsupportedOperationException', 'Unknown or unsupported URL: ' + uri.toString())
        if match.volume == MediaStore.VOLUME_INTERNAL:
            raise _exc('java.lang.UnsupportedOperationException', 'Writing to internal storage is not supported.')
        incoming = {}
        if values is not None:
            for key in values.keySet():
                incoming[str(key)] = values.get(key)
        unknown = [key for key in incoming if key not in self._columns]
        if unknown:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid column ' + unknown[0])
        now = int(time.time())
        mime = incoming.get('mime_type')
        display_name = incoming.get('_display_name')
        data_path = incoming.get('_data')
        if display_name is None and data_path is not None:
            display_name = os.path.basename(str(data_path))
        if display_name is None:
            display_name = str(int(time.time() * 1000))
        display_name = str(display_name)
        if mime is None:
            mime = _mime_for_name(display_name)
        mime = str(mime)
        top = _TOP_LEVEL.get(match.collection)
        if top is not None and not mime.startswith(top + '/'):
            raise _exc('java.lang.IllegalArgumentException', 'MIME type %s cannot be inserted into %s; expected MIME type under %s/*'
                       % (mime, uri.toString(), top))
        if data_path is not None:
            path = os.path.abspath(str(data_path))
            root = _external_root()
            if not path.startswith(root.rstrip(os.sep) + os.sep):
                raise _exc('java.lang.IllegalArgumentException', 'Requested path %s doesn\'t appear under [%s]' % (path, root))
            relative_path = self._sanitize_relative_path(os.path.relpath(os.path.dirname(path), root))
        elif incoming.get('relative_path') is not None:
            relative_path = self._sanitize_relative_path(incoming['relative_path'])
        else:
            relative_path = self._default_directory(match.collection, mime)
        relative_path = self._validate_directory(match, mime, relative_path, uri)
        directory = os.path.join(_external_root(), relative_path)
        os.makedirs(directory, exist_ok=True)
        pending = int(incoming.get('is_pending') or 0) != 0
        with self._lock:
            if data_path is not None and not os.path.exists(str(data_path)):
                final_name = _sanitize_name(display_name)
            else:
                final_name = _unique_name(directory, mime, display_name, self._reserved_names(relative_path))
            expires = now + _PENDING_EXPIRY_SECONDS if pending else None
            on_disk = '.pending-%d-%s' % (expires, final_name) if pending else final_name
            path = os.path.join(directory, on_disk)
            open(path, 'ab').close()
            row = {key: value for key, value in incoming.items() if key not in _PROTECTED_COLUMNS}
            media_type = _media_type_for_mime(mime) if match.collection not in _MEDIA_TYPE else _MEDIA_TYPE[match.collection]
            generation = self._next_generation()
            row.update({'_data': path, '_display_name': final_name, 'mime_type': mime, 'relative_path': relative_path,
                        'media_type': media_type, 'is_pending': 1 if pending else 0, 'date_expires': expires, 'is_trashed': 0,
                        'is_favorite': int(incoming.get('is_favorite') or 0), 'is_drm': 0,
                        'date_added': int(incoming.get('date_added') or now), 'date_modified': int(incoming.get('date_modified') or now),
                        'owner_package_name': self._caller(), 'volume_name': MediaStore.VOLUME_EXTERNAL_PRIMARY, '_size': 0,
                        'is_download': 1 if match.collection == _DOWNLOADS or relative_path.lower().startswith('download/') else 0,
                        'generation_added': generation, 'generation_modified': generation})
            row.setdefault('title', os.path.splitext(final_name)[0])
            self._directory_columns(relative_path, row)
            identifier = self._db().insertOrThrow('files', None, _content_values(row))
        item = self._item_uri(match.collection if match.collection != _FILES else _FILES, match.volume, identifier)
        self._notify(item, ContentResolver.NOTIFY_INSERT)
        return item

    def _reserved_names(self, relative_path):
        cursor = self._db().query('files', _string_array(['_display_name']), 'relative_path = ? AND volume_name = ?',
                                  _string_array([relative_path, MediaStore.VOLUME_EXTERNAL_PRIMARY]), None, None, None)
        names = set()
        try:
            while cursor.moveToNext():
                names.add(cursor.getString(0))
        finally:
            cursor.close()
        return names

    def _notify(self, uri, flags):
        resolver = self.getContext().getContentResolver()
        resolver.notifyChange(uri, None, flags)

    def update(self, uri, values, *arguments):
        if len(arguments) != 1:
            return ContentProvider.update(self, uri, values, *arguments)
        extras = arguments[0]
        match = self._match(uri)
        if match.volume == MediaStore.VOLUME_INTERNAL:
            raise _exc('java.lang.UnsupportedOperationException', 'Writing to internal storage is not supported.')
        incoming = {str(key): values.get(key) for key in values.keySet()} if values is not None else {}
        unknown = [key for key in incoming if key not in self._columns]
        if unknown:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid column ' + unknown[0])
        query_extras = Bundle(extras) if extras is not None else Bundle()
        if match.identifier is not None:
            query_extras.putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE)
            query_extras.putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
        rows = self._rows(match, query_extras, uri, ['_id', '_data', '_display_name', 'relative_path', 'mime_type', 'is_pending', 'is_trashed',
                                                     'media_type', 'is_download'])
        count = 0
        for row in rows:
            self._update_row(row, incoming, uri)
            count += 1
            self._notify(self._item_uri(self._collection_for_row(row['media_type'], row['is_download']), MediaStore.VOLUME_EXTERNAL_PRIMARY,
                                        row['_id']), ContentResolver.NOTIFY_UPDATE)
        return count

    def _update_row(self, row, incoming, uri):
        now = int(time.time())
        changes = {key: value for key, value in incoming.items() if key not in _PROTECTED_COLUMNS and key != '_data'}
        mime = str(changes.get('mime_type') or row['mime_type'])
        display_name = str(changes.get('_display_name') or row['_display_name'])
        relative_path = row['relative_path']
        if changes.get('relative_path') is not None:
            relative_path = self._sanitize_relative_path(changes['relative_path'])
            collection = self._collection_for_row(row['media_type'], row['is_download'])
            relative_path = self._validate_directory(_Match(MediaStore.VOLUME_EXTERNAL_PRIMARY, collection, None), mime, relative_path, uri)
        pending = int(changes['is_pending']) != 0 if changes.get('is_pending') is not None else bool(row['is_pending'])
        trashed = int(changes['is_trashed']) != 0 if changes.get('is_trashed') is not None else bool(row['is_trashed'])
        was_pending = bool(row['is_pending'])
        directory = os.path.join(_external_root(), relative_path)
        os.makedirs(directory, exist_ok=True)
        old_path = row['_data']
        with self._lock:
            final_name = display_name
            if display_name != row['_display_name'] or relative_path != row['relative_path']:
                final_name = _unique_name(directory, mime, display_name, self._reserved_names(relative_path) - {row['_display_name']})
            expires = None
            if pending or trashed:
                expires = now + _PENDING_EXPIRY_SECONDS
            on_disk = ('.pending-%d-%s' % (expires, final_name)) if pending else (('.trashed-%d-%s' % (expires, final_name)) if trashed else final_name)
            new_path = os.path.join(directory, on_disk)
            if old_path != new_path:
                if os.path.exists(new_path) and new_path != old_path:
                    raise java_io.FileNotFoundException('Destination already exists: ' + new_path)
                if os.path.exists(old_path):
                    os.replace(old_path, new_path)
            changes.update({'_data': new_path, '_display_name': final_name, 'relative_path': relative_path, 'is_pending': 1 if pending else 0,
                            'is_trashed': 1 if trashed else 0, 'date_expires': expires, 'generation_modified': self._next_generation()})
            if 'date_modified' not in incoming:
                changes['date_modified'] = now
            self._directory_columns(relative_path, changes)
            self._db().update('files', _content_values(changes), '_id = ?', _string_array([str(row['_id'])]))
        if (was_pending and not pending) or old_path != new_path:
            self._scan_row(row['_id'], new_path, mime)
        if was_pending and not pending and not trashed:
            self._publish(row['_id'], new_path, mime)

    def delete(self, uri, *arguments):
        if len(arguments) != 1:
            return ContentProvider.delete(self, uri, *arguments)
        extras = arguments[0]
        match = self._match(uri)
        if match.volume == MediaStore.VOLUME_INTERNAL:
            raise _exc('java.lang.UnsupportedOperationException', 'Writing to internal storage is not supported.')
        query_extras = Bundle(extras) if extras is not None else Bundle()
        if match.identifier is not None:
            query_extras.putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE)
            query_extras.putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
        rows = self._rows(match, query_extras, uri, ['_id', '_data', 'media_type', 'is_download'])
        for row in rows:
            with self._lock:
                if row['_data'] and os.path.isfile(row['_data']):
                    os.remove(row['_data'])
                self._db().delete('files', '_id = ?', _string_array([str(row['_id'])]))
                self._db().delete('published', '_id = ?', _string_array([str(row['_id'])]))
            self._notify(self._item_uri(self._collection_for_row(row['media_type'], row['is_download']), MediaStore.VOLUME_EXTERNAL_PRIMARY,
                                        row['_id']), ContentResolver.NOTIFY_DELETE)
        return len(rows)

    def _item_row(self, uri):
        match = self._match(uri)
        if match.identifier is None:
            raise java_io.FileNotFoundException('Unknown or unsupported URL: ' + uri.toString())
        extras = Bundle()
        extras.putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_DEFAULT)
        extras.putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
        rows = self._rows(match, extras, uri, ['_id', '_data', 'mime_type', 'is_pending', 'is_trashed', 'media_type'])
        if not rows:
            raise java_io.FileNotFoundException('No item at ' + uri.toString())
        return rows[0]

    def openFile(self, uri, mode, *signal):
        row = self._item_row(uri)
        path = row['_data']
        flags = ParcelFileDescriptor.parseMode(mode)
        writable = bool(flags & (ParcelFileDescriptor.MODE_WRITE_ONLY | ParcelFileDescriptor.MODE_READ_WRITE))
        root = _external_root()
        if writable and not os.path.abspath(path).startswith(root.rstrip(os.sep) + os.sep):
            raise java_io.FileNotFoundException('Writing to internal storage is not supported.')
        descriptor = ParcelFileDescriptor.open(java_io.File(path), flags)
        if not writable:
            return descriptor
        identifier = row['_id']

        def closed(error):
            self._file_closed(identifier)
        return ClosingParcelFileDescriptor(descriptor, closed)

    def _file_closed(self, identifier):
        cursor = self._db().query('files', _string_array(['_data', 'mime_type', 'is_pending', 'is_trashed']), '_id = ?',
                                  _string_array([str(identifier)]), None, None, None)
        try:
            if not cursor.moveToFirst():
                return
            path, mime, pending, trashed = cursor.getString(0), cursor.getString(1), cursor.getInt(2), cursor.getInt(3)
        finally:
            cursor.close()
        self._scan_row(identifier, path, mime)
        if not pending and not trashed:
            self._publish(identifier, path, mime)

    def openTypedAssetFile(self, uri, mime_type_filter, options, *signal):
        from onegram.emulation.android_content_resolver import AssetFileDescriptor, compare_mime_types
        size = options.getParcelable(ContentResolver.EXTRA_SIZE) if options is not None else None
        if size is not None and str(mime_type_filter).startswith('image/'):
            row = self._item_row(uri)
            if compare_mime_types(row['mime_type'], 'image/*') or compare_mime_types(row['mime_type'], 'video/*'):
                thumbnail = self._thumbnail_file(row, size)
                descriptor = ParcelFileDescriptor.open(java_io.File(thumbnail), ParcelFileDescriptor.MODE_READ_ONLY)
                return AssetFileDescriptor(descriptor, 0, -1)
        return ContentProvider.openTypedAssetFile(self, uri, mime_type_filter, options)

    def _thumbnail_file(self, row, size):
        from onegram import paths
        from onegram.emulation import android_media
        from onegram.emulation.android_util_values import Size
        directory = os.path.join(paths.get('cache'), 'thumbnails')
        os.makedirs(directory, exist_ok=True)
        target = os.path.join(directory, '%d_%dx%d.jpg' % (row['_id'], size.x, size.y))
        source = row['_data']
        if os.path.exists(target) and os.path.getmtime(target) >= os.path.getmtime(source):
            return target
        dimension = Size(int(size.x), int(size.y))
        if str(row['mime_type']).startswith('video/'):
            bitmap = android_media.ThumbnailUtils.createVideoThumbnail(java_io.File(source), dimension, None)
        else:
            bitmap = android_media.ThumbnailUtils.createImageThumbnail(java_io.File(source), dimension, None)
        stream = java_io.FileOutputStream(target)
        try:
            bitmap.compress(jvm.python_class('android.graphics.Bitmap$CompressFormat').JPEG, 90, stream)
        finally:
            stream.close()
        return target

    def _scan_row(self, identifier, path, mime):
        from onegram.emulation import android_media_metadata
        values = {}
        try:
            values['_size'] = os.path.getsize(path)
            values['date_modified'] = int(os.path.getmtime(path))
        except OSError:
            return
        metadata = android_media_metadata.probe_file(path, mime)
        for column in ('width', 'height', 'duration', 'orientation', 'artist', 'album', 'album_artist', 'composer', 'genre', 'year', 'track',
                       'bitrate', 'num_tracks', 'author', 'writer', 'compilation', 'cd_track_number', 'disc_number', 'datetaken', 'resolution',
                       'capture_framerate', 'is_recording'):
            if metadata.get(column) is not None:
                values[column] = metadata[column]
        if metadata.get('title'):
            values['title'] = metadata['title']
        self._db().update('files', _content_values(values), '_id = ?', _string_array([str(identifier)]))

    def _publish(self, identifier, path, mime):
        cursor = self._db().rawQuery('SELECT _id FROM published WHERE _id = ?', _string_array([str(identifier)]))
        try:
            if cursor.moveToFirst():
                return
        finally:
            cursor.close()
        if _publish_to_library(path, mime):
            self._db().execSQL('INSERT OR IGNORE INTO published (_id) VALUES (?)', jvm.array_type('java.lang.Object')([int(identifier)]))

    def scan_file(self, path):
        path = os.path.abspath(str(path))
        root = _external_root()
        if not path.startswith(root.rstrip(os.sep) + os.sep) or not os.path.isfile(path):
            return None
        identifier = self.id_for_path(path)
        mime = _mime_for_name(path)
        media_type = _media_type_for_mime(mime)
        relative_path = self._sanitize_relative_path(os.path.relpath(os.path.dirname(path), root))
        if identifier is None:
            now = int(time.time())
            generation = self._next_generation()
            row = {'_data': path, '_display_name': os.path.basename(path), 'mime_type': mime, 'relative_path': relative_path,
                   'media_type': media_type, 'is_pending': 0, 'is_trashed': 0, 'is_favorite': 0, 'is_drm': 0, 'date_added': now,
                   'date_modified': now, 'owner_package_name': None, 'volume_name': MediaStore.VOLUME_EXTERNAL_PRIMARY, '_size': 0,
                   'is_download': 1 if relative_path.lower().startswith('download/') else 0, 'generation_added': generation,
                   'generation_modified': generation, 'title': os.path.splitext(os.path.basename(path))[0]}
            self._directory_columns(relative_path, row)
            with self._lock:
                identifier = self._db().insertOrThrow('files', None, _content_values(row))
        self._scan_row(identifier, path, mime)
        collection = self._collection_for_row(media_type, relative_path.lower().startswith('download/'))
        item = self._item_uri(collection, MediaStore.VOLUME_EXTERNAL_PRIMARY, identifier)
        self._notify(item, ContentResolver.NOTIFY_INSERT)
        return item

    def id_for_path(self, path):
        cursor = self._db().query('files', _string_array(['_id']), '_data = ?', _string_array([os.path.abspath(str(path))]), None, None, None)
        try:
            return cursor.getLong(0) if cursor.moveToFirst() else None
        finally:
            cursor.close()

    def _local_file(self, uri):
        try:
            return self._item_row(uri)['_data']
        except java_io.FileNotFoundException:
            return None

    def _scan_internal(self):
        database = self._database
        cursor = database.rawQuery('SELECT COUNT(*) FROM files WHERE volume_name = ?', _string_array([MediaStore.VOLUME_INTERNAL]))
        try:
            populated = cursor.moveToFirst() and cursor.getInt(0) > 0
        finally:
            cursor.close()
        if populated:
            return
        defaults = {}
        for directory, relative, flag in _SYSTEM_SOUND_DIRECTORIES:
            if not os.path.isdir(directory):
                continue
            for name in sorted(os.listdir(directory)):
                path = os.path.join(directory, name)
                if not os.path.isfile(path):
                    continue
                mime = _mime_for_name(name)
                if not mime.startswith('audio/'):
                    mime = 'audio/x-caf' if name.lower().endswith('.caf') else mime
                row = {'_data': path, '_display_name': name, 'mime_type': mime, 'relative_path': relative + '/', 'media_type': 2, 'is_pending': 0,
                       'is_trashed': 0, 'is_favorite': 0, 'is_drm': 0, 'date_added': int(os.path.getmtime(path)), 'date_modified': int(os.path.getmtime(path)),
                       'volume_name': MediaStore.VOLUME_INTERNAL, '_size': os.path.getsize(path), 'title': os.path.splitext(name)[0], flag: 1,
                       'is_alarm': 1 if flag == 'is_ringtone' else 0, 'is_music': 0, 'is_download': 0}
                identifier = database.insert('files', None, _content_values(row))
                defaults.setdefault((flag, name.lower()), identifier)
        self._ensure_default_sounds(defaults)

    def _ensure_default_sounds(self, defaults):
        from onegram.emulation import android_content_resolver
        choices = (('notification_sound', 'is_notification', ('sms-received1.caf', 'new-mail.caf')),
                   ('ringtone', 'is_ringtone', ('marimba.m4r', 'opening.m4r')),
                   ('alarm_alert', 'is_ringtone', ('alarm.m4r', 'marimba.m4r', 'opening.m4r')))
        settings = android_content_resolver.provider_for('settings')
        for key, flag, names in choices:
            identifier = next((defaults[(flag, name)] for name in names if (flag, name) in defaults), None)
            if identifier is None:
                identifier = next((value for (kind, _name), value in sorted(defaults.items()) if kind == flag), None)
            if identifier is None or settings.get_setting('system', key) is not None:
                continue
            settings.put_setting('system', key, MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_INTERNAL, identifier).toString(), False)

    def call(self, *arguments):
        if len(arguments) == 4:
            arguments = arguments[1:]
        method, arg, extras = arguments
        from onegram.emulation.android_content import Intent
        if method == MediaStore.GET_VERSION_CALL:
            with self._lock:
                version = self._meta('version')
                if version is None:
                    import secrets
                    version = secrets.token_hex(8)
                    self._set_meta('version', version)
            result = Bundle()
            result.putString(Intent.EXTRA_TEXT, version)
            return result
        if method == MediaStore.GET_GENERATION_CALL:
            result = Bundle()
            result.putLong(Intent.EXTRA_INDEX, int(self._meta('generation', '0')))
            return result
        if method == MediaStore.SCAN_FILE_CALL:
            result = Bundle()
            result.putParcelable(MediaStore.EXTRA_URI, self.scan_file(arg))
            return result
        if method in (MediaStore.CREATE_WRITE_REQUEST_CALL, MediaStore.CREATE_TRASH_REQUEST_CALL, MediaStore.CREATE_FAVORITE_REQUEST_CALL,
                      MediaStore.CREATE_DELETE_REQUEST_CALL):
            from onegram.emulation.android_app import PendingIntent
            from onegram.emulation.android_content import ComponentName
            clip = extras.get(MediaStore.EXTRA_CLIP_DATA)
            for index in range(clip.getItemCount()):
                self._match(clip.getItemAt(index).getUri())
            intent = Intent(method)
            intent.setComponent(ComponentName(*_PERMISSION_COMPONENT))
            intent.putExtras(extras)
            return _bundle_with_result(PendingIntent.getActivity(self.getContext(), 42, intent,
                                                                 PendingIntent.FLAG_ONE_SHOT | PendingIntent.FLAG_CANCEL_CURRENT | PendingIntent.FLAG_IMMUTABLE))
        raise _exc('java.lang.UnsupportedOperationException', 'Unsupported call: ' + str(method))

    def apply_request(self, intent):
        method = intent.getAction()
        extras = intent.getExtras()
        clip = extras.get(MediaStore.EXTRA_CLIP_DATA)
        values = extras.get(MediaStore.EXTRA_CONTENT_VALUES)
        uris = [clip.getItemAt(index).getUri() for index in range(clip.getItemCount())]
        for uri in uris:
            if method == MediaStore.CREATE_DELETE_REQUEST_CALL:
                self.delete(uri, None)
            elif method in (MediaStore.CREATE_TRASH_REQUEST_CALL, MediaStore.CREATE_FAVORITE_REQUEST_CALL) and values is not None:
                self.update(uri, values, None)
        return uris


def _bundle_with_result(value):
    result = Bundle()
    result.putParcelable(MediaStore.EXTRA_RESULT, value)
    return result


def _content_values(values):
    from onegram.emulation.android_database import ContentValues
    result = ContentValues()
    for key, value in values.items():
        if value is None:
            result.putNull(key)
        else:
            result.put(key, value)
    return result


def is_permission_request(intent):
    component = intent.getComponent()
    return component is not None and (component.getPackageName(), component.getClassName()) == _PERMISSION_COMPONENT


def _request_message(method, count, package):
    noun = 'item' if count == 1 else '%d items' % count
    if method == MediaStore.CREATE_DELETE_REQUEST_CALL:
        return 'Allow %s to delete %s?' % (package, 'this item' if count == 1 else 'these %d items' % count)
    if method == MediaStore.CREATE_TRASH_REQUEST_CALL:
        return 'Allow %s to move %s to trash?' % (package, 'this item' if count == 1 else 'these %d items' % count)
    if method == MediaStore.CREATE_FAVORITE_REQUEST_CALL:
        return 'Allow %s to add %s to Favorites?' % (package, 'this item' if count == 1 else 'these %d items' % count)
    return 'Allow %s to modify %s?' % (package, 'this ' + noun if count == 1 else 'these ' + noun)


def start_permission_request(intent, context, on_result):
    from onegram.emulation.telegram_alert import AlertDialog
    provider = _media_provider()
    clip = intent.getExtras().get(MediaStore.EXTRA_CLIP_DATA)
    count = clip.getItemCount() if clip is not None else 0
    label = context.getPackageName()
    dialog = AlertDialog(context, 0)
    dialog.setMessage(_request_message(intent.getAction(), count, label))
    decided = []

    def allow(*_arguments):
        if decided:
            return
        decided.append(True)
        try:
            provider.apply_request(intent)
            on_result(-1)
        except Exception:
            sink.report_exception('MediaStore permission request')
            on_result(0)

    def deny(*_arguments):
        if decided:
            return
        decided.append(False)
        on_result(0)
    dialog.setPositiveButton('Allow', _listener(allow))
    dialog.setNegativeButton('Deny', _listener(deny))
    if hasattr(dialog, 'setOnCancelListener'):
        dialog.setOnCancelListener(_cancel_listener(deny))
    dialog.show()
    return dialog


def _listener(function):
    interface = jvm.python_class('android.content.DialogInterface$OnClickListener')

    class _Listener(interface):
        def onClick(self, dialog, which):
            function(dialog, which)
    return _Listener()


def _cancel_listener(function):
    interface = jvm.python_class('android.content.DialogInterface$OnCancelListener')

    class _Listener(interface):
        def onCancel(self, dialog):
            function(dialog)
    return _Listener()

