import copy
import hashlib
import json
import os
import threading
import time
import uuid

from onegram import host, jcollections, jvm, runtime, scope, sink
from onegram.emulation.android_app import PendingIntent
from onegram.emulation.android_graphics_bitmap import Bitmap
from onegram.emulation.android_graphics_drawable_bitmap import Icon
from onegram.emulation.android_media import AudioAttributes
from onegram.emulation.android_net import Uri
from onegram.emulation.android_os import Bundle, Parcelable, Process, UserHandle
from onegram.emulation.java_lang_core import compose, utf16
from onegram.jvm import JavaObject, java_class, java_interface

_UNSET = object()


def _exception(name, message=None):
    return jcollections._exc('java.lang.' + name, message)


def _require(value, message=None):
    if value is None:
        raise _exception('NullPointerException', message)
    return value


def _limit(value, maximum=1024):
    if value is None:
        return None
    if isinstance(value, str):
        return compose(utf16(value)[:maximum])
    return value.subSequence(0, maximum) if value.length() > maximum else value


def _string(value):
    return '' if value is None else str(value)


def _array(name, values):
    return jvm.array_type(name)(list(values))


def _flag(notification, flag, enabled):
    notification.flags = notification.flags | flag if enabled else notification.flags & ~flag


class _Creator(Parcelable.Creator):
    def __init__(self, cls):
        self.cls = cls

    def createFromParcel(self, source):
        return self.cls._read_parcel(source)

    def newArray(self, size):
        return jvm.array_type(self.cls)(size)


class _Parcelable(Parcelable):
    _parcel_fields = ()

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        for name in self._parcel_fields:
            destination.writeValue(getattr(self, name))

    @classmethod
    def _read_parcel(cls, source):
        value = cls.__new__(cls)
        for name in cls._parcel_fields:
            setattr(value, name, source.readValue(None))
        return value


@java_class('android.app.Person')
class Person(_Parcelable):
    CREATOR = None
    _parcel_fields = ('_name', '_icon', '_uri', '_key', '_bot', '_important')

    def __init__(self, name=None, icon=None, uri=None, key=None, bot=False, important=False):
        self._name = name
        self._icon = icon
        self._uri = uri
        self._key = key
        self._bot = bot
        self._important = important

    def getName(self):
        return self._name

    def getIcon(self):
        return self._icon

    def getUri(self):
        return self._uri

    def getKey(self):
        return self._key

    def isBot(self):
        return self._bot

    def isImportant(self):
        return self._important

    def toBuilder(self):
        return Person.Builder(self)

    def resolveToLegacyUri(self):
        return self._uri or ('name:' + str(self._name) if self._name is not None else '')

    @java_class('android.app.Person$Builder')
    class Builder(JavaObject):
        def __init__(self, person=None):
            self._person = copy.copy(person) if person is not None else Person()

        def setName(self, name):
            self._person._name = name
            return self

        def setIcon(self, icon):
            self._person._icon = icon
            return self

        def setUri(self, uri):
            self._person._uri = uri
            return self

        def setKey(self, key):
            self._person._key = key
            return self

        def setBot(self, bot):
            self._person._bot = bool(bot)
            return self

        def setImportant(self, important):
            self._person._important = bool(important)
            return self

        def build(self):
            return copy.copy(self._person)


@java_class('android.app.Notification')
class Notification(_Parcelable):
    __java_instance_fields__ = {'actions': 'android.app.Notification$Action[]', 'audioAttributes': 'android.media.AudioAttributes', 'audioStreamType': 'int', 'bigContentView': 'android.widget.RemoteViews', 'category': 'String', 'color': 'int', 'contentIntent': 'android.app.PendingIntent', 'contentView': 'android.widget.RemoteViews', 'defaults': 'int', 'deleteIntent': 'android.app.PendingIntent', 'extras': 'android.os.Bundle', 'flags': 'int', 'fullScreenIntent': 'android.app.PendingIntent', 'headsUpContentView': 'android.widget.RemoteViews', 'icon': 'int', 'iconLevel': 'int', 'largeIcon': 'android.graphics.Bitmap', 'ledARGB': 'int', 'ledOffMS': 'int', 'ledOnMS': 'int', 'number': 'int', 'priority': 'int', 'publicVersion': 'android.app.Notification', 'sound': 'android.net.Uri', 'tickerText': 'CharSequence', 'tickerView': 'android.widget.RemoteViews', 'vibrate': 'long[]', 'visibility': 'int', 'when': 'long'}
    CREATOR = None
    BADGE_ICON_LARGE = 2
    BADGE_ICON_NONE = 0
    BADGE_ICON_SMALL = 1
    CATEGORY_ALARM = "alarm"
    CATEGORY_CALL = "call"
    CATEGORY_EMAIL = "email"
    CATEGORY_ERROR = "err"
    CATEGORY_EVENT = "event"
    CATEGORY_LOCATION_SHARING = "location_sharing"
    CATEGORY_MESSAGE = "msg"
    CATEGORY_MISSED_CALL = "missed_call"
    CATEGORY_NAVIGATION = "navigation"
    CATEGORY_PROGRESS = "progress"
    CATEGORY_PROMO = "promo"
    CATEGORY_RECOMMENDATION = "recommendation"
    CATEGORY_REMINDER = "reminder"
    CATEGORY_SERVICE = "service"
    CATEGORY_SOCIAL = "social"
    CATEGORY_STATUS = "status"
    CATEGORY_STOPWATCH = "stopwatch"
    CATEGORY_SYSTEM = "sys"
    CATEGORY_TRANSPORT = "transport"
    CATEGORY_WORKOUT = "workout"
    COLOR_DEFAULT = 0
    DEFAULT_ALL = -1
    DEFAULT_LIGHTS = 4
    DEFAULT_SOUND = 1
    DEFAULT_VIBRATE = 2
    EXTRA_ANSWER_COLOR = "android.answerColor"
    EXTRA_ANSWER_INTENT = "android.answerIntent"
    EXTRA_AUDIO_CONTENTS_URI = "android.audioContents"
    EXTRA_BACKGROUND_IMAGE_URI = "android.backgroundImageUri"
    EXTRA_BIG_TEXT = "android.bigText"
    EXTRA_CALL_IS_VIDEO = "android.callIsVideo"
    EXTRA_CALL_PERSON = "android.callPerson"
    EXTRA_CALL_TYPE = "android.callType"
    EXTRA_CHANNEL_GROUP_ID = "android.intent.extra.CHANNEL_GROUP_ID"
    EXTRA_CHANNEL_ID = "android.intent.extra.CHANNEL_ID"
    EXTRA_CHRONOMETER_COUNT_DOWN = "android.chronometerCountDown"
    EXTRA_COLORIZED = "android.colorized"
    EXTRA_COMPACT_ACTIONS = "android.compactActions"
    EXTRA_CONVERSATION_TITLE = "android.conversationTitle"
    EXTRA_DECLINE_COLOR = "android.declineColor"
    EXTRA_DECLINE_INTENT = "android.declineIntent"
    EXTRA_HANG_UP_INTENT = "android.hangUpIntent"
    EXTRA_HISTORIC_MESSAGES = "android.messages.historic"
    EXTRA_INFO_TEXT = "android.infoText"
    EXTRA_IS_GROUP_CONVERSATION = "android.isGroupConversation"
    EXTRA_LARGE_ICON = "android.largeIcon"
    EXTRA_LARGE_ICON_BIG = "android.largeIcon.big"
    EXTRA_MEDIA_SESSION = "android.mediaSession"
    EXTRA_MESSAGES = "android.messages"
    EXTRA_MESSAGING_PERSON = "android.messagingUser"
    EXTRA_NOTIFICATION_ID = "android.intent.extra.NOTIFICATION_ID"
    EXTRA_NOTIFICATION_TAG = "android.intent.extra.NOTIFICATION_TAG"
    EXTRA_PEOPLE = "android.people"
    EXTRA_PEOPLE_LIST = "android.people.list"
    EXTRA_PICTURE = "android.picture"
    EXTRA_PICTURE_CONTENT_DESCRIPTION = "android.pictureContentDescription"
    EXTRA_PICTURE_ICON = "android.pictureIcon"
    EXTRA_PROGRESS = "android.progress"
    EXTRA_PROGRESS_INDETERMINATE = "android.progressIndeterminate"
    EXTRA_PROGRESS_MAX = "android.progressMax"
    EXTRA_REMOTE_INPUT_DRAFT = "android.remoteInputDraft"
    EXTRA_REMOTE_INPUT_HISTORY = "android.remoteInputHistory"
    EXTRA_SELF_DISPLAY_NAME = "android.selfDisplayName"
    EXTRA_SHOW_BIG_PICTURE_WHEN_COLLAPSED = "android.showBigPictureWhenCollapsed"
    EXTRA_SHOW_CHRONOMETER = "android.showChronometer"
    EXTRA_SHOW_WHEN = "android.showWhen"
    EXTRA_SMALL_ICON = "android.icon"
    EXTRA_SUB_TEXT = "android.subText"
    EXTRA_SUMMARY_TEXT = "android.summaryText"
    EXTRA_TEMPLATE = "android.template"
    EXTRA_TEXT = "android.text"
    EXTRA_TEXT_LINES = "android.textLines"
    EXTRA_TITLE = "android.title"
    EXTRA_TITLE_BIG = "android.title.big"
    EXTRA_VERIFICATION_ICON = "android.verificationIcon"
    EXTRA_VERIFICATION_TEXT = "android.verificationText"
    FLAG_AUTO_CANCEL = 16
    FLAG_BUBBLE = 4096
    FLAG_FOREGROUND_SERVICE = 64
    FLAG_GROUP_SUMMARY = 512
    FLAG_HIGH_PRIORITY = 128
    FLAG_INSISTENT = 4
    FLAG_LOCAL_ONLY = 256
    FLAG_NO_CLEAR = 32
    FLAG_ONGOING_EVENT = 2
    FLAG_ONLY_ALERT_ONCE = 8
    FLAG_SHOW_LIGHTS = 1
    FOREGROUND_SERVICE_DEFAULT = 0
    FOREGROUND_SERVICE_DEFERRED = 2
    FOREGROUND_SERVICE_IMMEDIATE = 1
    GROUP_ALERT_ALL = 0
    GROUP_ALERT_CHILDREN = 2
    GROUP_ALERT_SUMMARY = 1
    INTENT_CATEGORY_NOTIFICATION_PREFERENCES = "android.intent.category.NOTIFICATION_PREFERENCES"
    PRIORITY_DEFAULT = 0
    PRIORITY_HIGH = 1
    PRIORITY_LOW = -1
    PRIORITY_MAX = 2
    PRIORITY_MIN = -2
    STREAM_DEFAULT = -1
    VISIBILITY_PRIVATE = 0
    VISIBILITY_PUBLIC = 1
    VISIBILITY_SECRET = -1
    AUDIO_ATTRIBUTES_DEFAULT = AudioAttributes.Builder().setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).setUsage(AudioAttributes.USAGE_NOTIFICATION).build()
    _parcel_fields = ('when', 'icon', 'iconLevel', 'number', 'flags', 'priority', 'category', 'visibility', 'color', 'extras',
                      'contentIntent', 'deleteIntent', 'fullScreenIntent', 'actions', 'contentView', 'bigContentView',
                      'headsUpContentView', 'tickerText', 'tickerView', 'largeIcon', 'sound', 'vibrate', 'defaults',
                      'audioAttributes', 'audioStreamType', 'ledARGB', 'ledOnMS', 'ledOffMS', 'publicVersion',
                      '_small_icon', '_large_icon', '_channel_id', '_group', '_sort_key', '_group_alert_behavior',
                      '_badge_icon_type', '_shortcut_id', '_settings_text', '_timeout_after', '_bubble_metadata',
                      '_locus_id', '_allow_contextual', '_foreground_service_behavior')

    def __init__(self, *arguments):
        self.when = int(time.time() * 1000)
        self.icon = self.iconLevel = self.number = self.flags = self.priority = self.visibility = self.color = 0
        self.category = None
        self.extras = Bundle()
        self.contentIntent = self.deleteIntent = self.fullScreenIntent = None
        self.actions = None
        self.contentView = self.bigContentView = self.headsUpContentView = None
        self.tickerText = self.tickerView = self.largeIcon = None
        self.sound = self.vibrate = None
        self.defaults = 0
        self.audioAttributes = Notification.AUDIO_ATTRIBUTES_DEFAULT
        self.audioStreamType = -1
        self.ledARGB = self.ledOnMS = self.ledOffMS = 0
        self.publicVersion = None
        self._small_icon = self._large_icon = None
        self._channel_id = self._group = self._sort_key = None
        self._group_alert_behavior = self._badge_icon_type = 0
        self._shortcut_id = self._settings_text = None
        self._timeout_after = 0
        self._bubble_metadata = self._locus_id = None
        self._allow_contextual = True
        self._foreground_service_behavior = 0
        if len(arguments) == 3:
            self.icon, self.tickerText, self.when = arguments
        elif len(arguments) == 1:
            self.__dict__.update(Notification._read_parcel(arguments[0]).__dict__)
        elif arguments:
            raise TypeError('Notification expects 0, 1 or 3 arguments')

    def clone(self):
        result = copy.copy(self)
        result.extras = Bundle(self.extras)
        result.actions = _array(Action, [action.clone() for action in self.actions]) if self.actions is not None else None
        result.vibrate = _array('long', self.vibrate) if self.vibrate is not None else None
        result.publicVersion = self.publicVersion.clone() if self.publicVersion is not None else None
        return result

    def getSmallIcon(self):
        return self._small_icon

    def getLargeIcon(self):
        return self._large_icon

    def getChannelId(self):
        return self._channel_id

    def getGroup(self):
        return self._group

    def getSortKey(self):
        return self._sort_key

    def getGroupAlertBehavior(self):
        return self._group_alert_behavior

    def getBadgeIconType(self):
        return self._badge_icon_type

    def getShortcutId(self):
        return self._shortcut_id

    def getSettingsText(self):
        return self._settings_text

    def getTimeoutAfter(self):
        return self._timeout_after

    def getBubbleMetadata(self):
        return self._bubble_metadata

    def getLocusId(self):
        return self._locus_id

    def getAllowSystemGeneratedContextualActions(self):
        return self._allow_contextual

    def getContextualActions(self):
        return jcollections.ArrayList([action for action in self.actions or () if action.isContextual()])

    def findRemoteInputActionPair(self, requiresFreeform):
        from onegram.emulation.android_util import Pair
        for action in self.actions or ():
            for remote_input in action.getRemoteInputs() or ():
                if not requiresFreeform or remote_input.getAllowFreeFormInput():
                    return Pair(remote_input, action)
        return None

    def hasImage(self):
        if self.extras.getString(self.EXTRA_TEMPLATE) == 'android.app.Notification$MessagingStyle':
            for message in Message.getMessagesFromBundleArray(self.extras.getParcelableArray(self.EXTRA_MESSAGES)):
                mime = message.getDataMimeType()
                if message.getDataUri() is not None and mime is not None and mime.startswith('image/'):
                    return True
            return False
        return self._large_icon is not None or self.largeIcon is not None or self.extras.containsKey(self.EXTRA_BACKGROUND_IMAGE_URI)

    def toString(self):
        content = 'null' if self.contentView is None else self.contentView.getPackage() + '/0x' + format(self.contentView.getLayoutId() & 0xffffffff, 'x')
        vibration = 'default' if self.defaults & self.DEFAULT_VIBRATE else '[' + ','.join(str(value) for value in self.vibrate) + ']' if self.vibrate is not None else 'null'
        sound = 'default' if self.defaults & self.DEFAULT_SOUND else self.sound.toString() if self.sound is not None else 'null'
        result = 'Notification(channel=' + ('null' if self._channel_id is None else self._channel_id)
        result += ' shortcut=' + ('null' if self._shortcut_id is None else self._shortcut_id)
        result += ' contentView=' + content + ' vibrate=' + vibration + ' sound=' + sound
        if self.tickerText is not None:
            result += ' tick'
        result += ' defaults=0x' + format(self.defaults & 0xffffffff, 'x') + ' flags=0x' + format(self.flags & 0xffffffff, 'x')
        result += ' color=0x' + format(self.color & 0xffffffff, '08x')
        if self.category is not None:
            result += ' category=' + self.category
        if self._group is not None:
            result += ' groupKey=' + self._group
        if self._sort_key is not None:
            result += ' sortKey=' + self._sort_key
        if self.actions is not None:
            result += ' actions=' + str(len(self.actions))
        result += ' vis=' + {0: 'PRIVATE', 1: 'PUBLIC', -1: 'SECRET'}.get(self.visibility, 'UNKNOWN(' + str(self.visibility) + ')')
        if self.publicVersion is not None:
            result += ' publicVersion=' + self.publicVersion.toString()
        if self._locus_id is not None:
            result += ' locusId=' + self._locus_id.toString()
        return result + ')'


@java_class('android.app.Notification$Action')
class Action(_Parcelable):
    __java_instance_fields__ = {'actionIntent': 'android.app.PendingIntent', 'icon': 'int', 'title': 'CharSequence'}
    CREATOR = None
    SEMANTIC_ACTION_ARCHIVE = 5
    SEMANTIC_ACTION_CALL = 10
    SEMANTIC_ACTION_DELETE = 4
    SEMANTIC_ACTION_MARK_AS_READ = 2
    SEMANTIC_ACTION_MARK_AS_UNREAD = 3
    SEMANTIC_ACTION_MUTE = 6
    SEMANTIC_ACTION_NONE = 0
    SEMANTIC_ACTION_REPLY = 1
    SEMANTIC_ACTION_THUMBS_DOWN = 9
    SEMANTIC_ACTION_THUMBS_UP = 8
    SEMANTIC_ACTION_UNMUTE = 7
    _parcel_fields = ('icon', 'title', 'actionIntent', '_icon', '_extras', '_remote_inputs', '_data_inputs',
                      '_allow_generated_replies', '_semantic_action', '_contextual', '_authentication_required')

    def __init__(self, icon, title, intent):
        self._icon = icon if isinstance(icon, Icon) else Icon.createWithResource('', int(icon)) if icon else None
        self.icon = self._icon.getResId() if self._icon is not None and self._icon.getType() == Icon.TYPE_RESOURCE else 0
        self.title = _limit(title)
        self.actionIntent = intent
        self._extras = Bundle()
        self._remote_inputs = self._data_inputs = None
        self._allow_generated_replies = True
        self._semantic_action = 0
        self._contextual = self._authentication_required = False

    def clone(self):
        result = copy.copy(self)
        result._extras = Bundle(self._extras)
        return result

    def getIcon(self):
        return self._icon

    def getExtras(self):
        return self._extras

    def getRemoteInputs(self):
        return self._remote_inputs

    def getDataOnlyRemoteInputs(self):
        return self._data_inputs

    def getAllowGeneratedReplies(self):
        return self._allow_generated_replies

    def getSemanticAction(self):
        return self._semantic_action

    def isContextual(self):
        return self._contextual

    def isAuthenticationRequired(self):
        return self._authentication_required

    @java_interface('android.app.Notification$Action$Extender')
    class Extender(JavaObject):
        def extend(self, builder):
            raise _exception('AbstractMethodError', 'Notification.Action.Extender.extend')


@java_class('android.app.Notification$Action$Builder')
class ActionBuilder(JavaObject):
    def __init__(self, icon, title=None, intent=None):
        self._action = icon.clone() if isinstance(icon, Action) else Action(icon, title, intent)
        self._inputs = list(self._action.getRemoteInputs() or ()) + list(self._action.getDataOnlyRemoteInputs() or ())

    def addExtras(self, extras):
        if extras is not None:
            self._action._extras.putAll(extras)
        return self

    def getExtras(self):
        return self._action._extras

    def addRemoteInput(self, remoteInput):
        self._inputs.append(_require(remoteInput))
        return self

    def setAllowGeneratedReplies(self, allowed):
        self._action._allow_generated_replies = bool(allowed)
        return self

    def setSemanticAction(self, semanticAction):
        self._action._semantic_action = int(semanticAction)
        return self

    def setContextual(self, contextual):
        self._action._contextual = bool(contextual)
        return self

    def setAuthenticationRequired(self, required):
        self._action._authentication_required = bool(required)
        return self

    def extend(self, extender):
        extender.extend(self)
        return self

    def build(self):
        if self._action._contextual:
            _require(self._action._icon, 'Contextual Actions must contain a valid icon')
            _require(self._action.actionIntent, 'Contextual Actions must contain a valid PendingIntent')
        result = self._action.clone()
        inputs = [item for item in self._inputs if not item.isDataOnly()]
        data_inputs = [item for item in self._inputs if item.isDataOnly()]
        result._remote_inputs = _array('android.app.RemoteInput', inputs) if inputs else None
        result._data_inputs = _array('android.app.RemoteInput', data_inputs) if data_inputs else None
        return result


@java_class('android.app.Notification$Style')
class Style(JavaObject):
    def __init__(self, builder=None):
        self._builder = None
        self._big_title = None
        self._summary = None
        self._summary_set = False
        if builder is not None:
            builder.setStyle(self)

    def setBuilder(self, builder):
        if self._builder is not builder:
            self._builder = builder
            if builder is not None:
                builder.setStyle(self)

    def setBigContentTitle(self, title):
        self._big_title = _limit(title)
        return self

    def setSummaryText(self, text):
        self._summary = _limit(text)
        self._summary_set = True
        return self

    def build(self):
        if self._builder is None:
            raise _exception('IllegalArgumentException', 'Style requires a valid Builder object')
        return self._builder.build()

    def _apply(self, notification):
        extras = notification.extras
        extras.putString(Notification.EXTRA_TEMPLATE, self.__javaclass__.getName())
        if self._big_title is not None:
            extras.putCharSequence(Notification.EXTRA_TITLE_BIG, self._big_title)
        if self._summary_set:
            extras.putCharSequence(Notification.EXTRA_SUMMARY_TEXT, self._summary)


@java_class('android.app.Notification$BigTextStyle')
class BigTextStyle(Style):
    def __init__(self, builder=None):
        self._text = None
        Style.__init__(self, builder)

    def bigText(self, text):
        self._text = _limit(text)
        return self

    def _apply(self, notification):
        Style._apply(self, notification)
        notification.extras.putCharSequence(Notification.EXTRA_BIG_TEXT, self._text)


@java_class('android.app.Notification$InboxStyle')
class InboxStyle(Style):
    def __init__(self, builder=None):
        self._lines = []
        Style.__init__(self, builder)

    def addLine(self, line):
        self._lines.append(_limit(line))
        return self

    def _apply(self, notification):
        Style._apply(self, notification)
        notification.extras.putCharSequenceArray(Notification.EXTRA_TEXT_LINES, _array('java.lang.CharSequence', self._lines))


@java_class('android.app.Notification$BigPictureStyle')
class BigPictureStyle(Style):
    def __init__(self, builder=None):
        self._picture = self._large_icon = None
        self._large_icon_set = False
        self._show_collapsed = False
        self._description = None
        Style.__init__(self, builder)

    def bigPicture(self, picture):
        self._picture = picture
        return self

    def bigLargeIcon(self, icon):
        self._large_icon = Icon.createWithBitmap(icon) if isinstance(icon, Bitmap) else icon
        self._large_icon_set = True
        return self

    def setContentDescription(self, description):
        self._description = _limit(description)
        return self

    def showBigPictureWhenCollapsed(self, show):
        self._show_collapsed = bool(show)
        return self

    def _apply(self, notification):
        Style._apply(self, notification)
        extras = notification.extras
        extras.putParcelable(Notification.EXTRA_PICTURE_ICON if isinstance(self._picture, Icon) else Notification.EXTRA_PICTURE, self._picture)
        if self._large_icon_set:
            extras.putParcelable(Notification.EXTRA_LARGE_ICON_BIG, self._large_icon)
        extras.putBoolean(Notification.EXTRA_SHOW_BIG_PICTURE_WHEN_COLLAPSED, self._show_collapsed)
        extras.putCharSequence(Notification.EXTRA_PICTURE_CONTENT_DESCRIPTION, self._description)


@java_class('android.app.Notification$MessagingStyle$Message')
class Message(JavaObject):
    def __init__(self, text, timestamp, sender):
        self._text = text
        self._timestamp = int(timestamp)
        self._person = sender if isinstance(sender, Person) else Person.Builder().setName(sender).build() if sender is not None else None
        self._mime_type = self._uri = None
        self._extras = Bundle()

    def getText(self):
        return self._text

    def getTimestamp(self):
        return self._timestamp

    def getSender(self):
        return self._person.getName() if self._person is not None else None

    def getSenderPerson(self):
        return self._person

    def getDataMimeType(self):
        return self._mime_type

    def getDataUri(self):
        return self._uri

    def getExtras(self):
        return self._extras

    def setData(self, dataMimeType, dataUri):
        self._mime_type, self._uri = dataMimeType, dataUri
        return self

    def _bundle(self):
        result = Bundle()
        if self._text is not None:
            result.putCharSequence('text', self._text)
        result.putLong('time', self._timestamp)
        if self._person is not None:
            result.putCharSequence('sender', self._person.getName())
            result.putParcelable('sender_person', self._person)
        if self._mime_type is not None:
            result.putString('type', self._mime_type)
        if self._uri is not None:
            result.putParcelable('uri', self._uri)
        result.putBundle('extras', self._extras)
        return result

    @staticmethod
    def getMessagesFromBundleArray(values):
        result = []
        for bundle in values or ():
            if not isinstance(bundle, Bundle) or not bundle.containsKey('text') or not bundle.containsKey('time'):
                continue
            person = bundle.getParcelable('sender_person')
            message = Message(bundle.getCharSequence('text'), bundle.getLong('time'), person if person is not None else bundle.getCharSequence('sender'))
            if bundle.containsKey('type') and bundle.containsKey('uri'):
                message.setData(bundle.getString('type'), bundle.getParcelable('uri'))
            extras = bundle.getBundle('extras')
            if extras is not None:
                message._extras.putAll(extras)
            result.append(message)
        return jcollections.ArrayList(result)


@java_class('android.app.Notification$MessagingStyle')
class MessagingStyle(Style):
    MAXIMUM_RETAINED_MESSAGES = 25
    Message = Message

    def __init__(self, user):
        self._user = user if user is None or isinstance(user, Person) else Person.Builder().setName(user).build()
        self._messages = []
        self._historic = []
        self._conversation_title = None
        self._group_conversation = None
        Style.__init__(self)

    def addMessage(self, text, timestamp=None, sender=None):
        message = text if isinstance(text, Message) else Message(text, timestamp, sender)
        if message is not None:
            self._messages.append(message)
            del self._messages[:-self.MAXIMUM_RETAINED_MESSAGES]
        return self

    def addHistoricMessage(self, message):
        if message is not None:
            self._historic.append(message)
            del self._historic[:-self.MAXIMUM_RETAINED_MESSAGES]
        return self

    def setConversationTitle(self, title):
        self._conversation_title = title
        return self

    def getConversationTitle(self):
        return self._conversation_title

    def setGroupConversation(self, group):
        self._group_conversation = bool(group)
        return self

    def isGroupConversation(self):
        return bool(self._group_conversation)

    def getUser(self):
        return self._user

    def getUserDisplayName(self):
        return self._user.getName()

    def getMessages(self):
        return jcollections.ArrayList(self._messages)

    def getHistoricMessages(self):
        return jcollections.ArrayList(self._historic)

    def _apply(self, notification):
        if self._builder._context.getApplicationInfo().targetSdkVersion >= 28 and (self._user is None or self._user.getName() is None):
            raise _exception('RuntimeException', 'User must be valid and have a name.')
        Style._apply(self, notification)
        extras = notification.extras
        extras.putCharSequence(Notification.EXTRA_SELF_DISPLAY_NAME, self._user.getName())
        extras.putParcelable(Notification.EXTRA_MESSAGING_PERSON, self._user)
        extras.putCharSequence(Notification.EXTRA_CONVERSATION_TITLE, self._conversation_title)
        extras.putParcelableArray(Notification.EXTRA_MESSAGES, _array('android.os.Parcelable', [message._bundle() for message in self._messages]))
        extras.putParcelableArray(Notification.EXTRA_HISTORIC_MESSAGES, _array('android.os.Parcelable', [message._bundle() for message in self._historic]))
        extras.putBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION, self.isGroupConversation())
        if self._messages:
            message = self._messages[-1]
            extras.putCharSequence(Notification.EXTRA_TEXT, message.getText())
            extras.putCharSequence(Notification.EXTRA_TITLE, self._conversation_title if self.isGroupConversation() else message.getSender() or self._user.getName())


@java_class('android.app.Notification$Builder')
class Builder(JavaObject):
    def __init__(self, context, channelId=None):
        self._context = _require(context)
        self._n = Notification()
        self._n._channel_id = channelId
        if context.getApplicationInfo().targetSdkVersion < 24:
            self._n.extras.putBoolean(Notification.EXTRA_SHOW_WHEN, True)
        self._user_extras = Bundle()
        self._actions = []
        self._people = []
        self._legacy_people = []
        self._style = None

    def setSmallIcon(self, icon, level=0):
        self._n._small_icon = icon if isinstance(icon, Icon) else Icon.createWithResource(self._context, icon) if icon else None
        self._n.icon = self._n._small_icon.getResId() if self._n._small_icon is not None and self._n._small_icon.getType() == Icon.TYPE_RESOURCE else 0
        self._n.iconLevel = int(level)
        self._n.extras.putInt(Notification.EXTRA_SMALL_ICON, self._n.icon)
        return self

    def setLargeIcon(self, icon):
        self._n.largeIcon = icon if isinstance(icon, Bitmap) else None
        self._n._large_icon = Icon.createWithBitmap(icon) if isinstance(icon, Bitmap) else icon
        self._n.extras.putParcelable(Notification.EXTRA_LARGE_ICON, self._n._large_icon)
        return self

    def setFlag(self, mask, value):
        _flag(self._n, int(mask), bool(value))
        return self

    def setFullScreenIntent(self, intent, highPriority):
        self._n.fullScreenIntent = intent
        _flag(self._n, Notification.FLAG_HIGH_PRIORITY, bool(highPriority))
        return self

    def setLights(self, argb, onMs, offMs):
        self._n.ledARGB = int(argb)
        self._n.ledOnMS = int(onMs)
        self._n.ledOffMS = int(offMs)
        if onMs != 0 or offMs != 0:
            self._n.flags |= Notification.FLAG_SHOW_LIGHTS
        return self

    def setDefaults(self, defaults):
        self._n.defaults = int(defaults)
        if defaults & Notification.DEFAULT_LIGHTS:
            self._n.flags |= Notification.FLAG_SHOW_LIGHTS
        return self

    def setSound(self, sound, attributes=_UNSET):
        self._n.sound = sound
        if attributes is _UNSET:
            self._n.audioAttributes = Notification.AUDIO_ATTRIBUTES_DEFAULT
        elif isinstance(attributes, int):
            self._n.audioStreamType = attributes
        else:
            self._n.audioAttributes = attributes
        return self

    def setTicker(self, text, views=None):
        self._n.tickerText = _limit(text)
        self._n.tickerView = views
        return self

    def setProgress(self, maximum, progress, indeterminate):
        self._n.extras.putInt(Notification.EXTRA_PROGRESS_MAX, int(maximum))
        self._n.extras.putInt(Notification.EXTRA_PROGRESS, int(progress))
        self._n.extras.putBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE, bool(indeterminate))
        return self

    def addAction(self, icon, title=None, intent=None):
        self._actions.append(icon if isinstance(icon, Action) else Action(icon, title, intent))
        return self

    def setActions(self, *actions):
        if len(actions) == 1 and isinstance(actions[0], (list, tuple, jvm.JavaArray)):
            actions = actions[0]
        self._actions = [action for action in actions if action is not None]
        return self

    def addPerson(self, person):
        (self._people if isinstance(person, Person) else self._legacy_people).append(person)
        return self

    def setExtras(self, extras):
        self._user_extras = extras if extras is not None else Bundle()
        return self

    def addExtras(self, extras):
        if extras is not None:
            self._user_extras.putAll(extras)
        return self

    def getExtras(self):
        return self._user_extras

    def setStyle(self, style):
        if self._style is not style:
            self._style = style
            if style is not None:
                style.setBuilder(self)
        return self

    def getStyle(self):
        return self._style

    def extend(self, extender):
        extender.extend(self)
        return self

    def build(self):
        extras = Bundle(self._user_extras)
        extras.putAll(self._n.extras)
        self._n.extras = extras
        self._n.actions = _array(Action, self._actions) if self._actions else None
        if self._people:
            extras.putParcelableArrayList(Notification.EXTRA_PEOPLE_LIST, jcollections.ArrayList(self._people))
        if self._legacy_people:
            extras.putStringArray(Notification.EXTRA_PEOPLE, _array('java.lang.String', self._legacy_people))
        if self._style is not None:
            self._style._apply(self._n)
        return self._n

    def getNotification(self):
        return self.build()

    @staticmethod
    def recoverBuilder(context, notification):
        result = Builder(context, notification.getChannelId())
        result._n = notification
        result._actions = list(notification.actions or ())
        result._style = _style_from_notification(notification)
        if result._style is not None:
            result._style.setBuilder(result)
        return result

    def createContentView(self):
        if self._n.contentView is None:
            raise _exception('UnsupportedOperationException', 'Android RemoteViews templates are not available in the iOS notification renderer')
        return self._n.contentView

    def createBigContentView(self):
        return self._n.bigContentView

    def createHeadsUpContentView(self):
        return self._n.headsUpContentView

    def setWhen(self, value):
        self._n.when = int(value)
        return self

    def setNumber(self, value):
        self._n.number = int(value)
        return self

    def setContentIntent(self, value):
        self._n.contentIntent = value
        return self

    def setDeleteIntent(self, value):
        self._n.deleteIntent = value
        return self

    def setCategory(self, value):
        self._n.category = value
        return self

    def setVisibility(self, value):
        self._n.visibility = int(value)
        return self

    def setColor(self, value):
        self._n.color = int(value)
        return self

    def setPriority(self, value):
        self._n.priority = int(value)
        return self

    def setVibrate(self, value):
        self._n.vibrate = value
        return self

    def setContent(self, value):
        self._n.contentView = value
        return self

    def setCustomContentView(self, value):
        self._n.contentView = value
        return self

    def setCustomBigContentView(self, value):
        self._n.bigContentView = value
        return self

    def setCustomHeadsUpContentView(self, value):
        self._n.headsUpContentView = value
        return self

    def setChannelId(self, value):
        self._n._channel_id = value
        return self

    def setGroup(self, value):
        self._n._group = value
        return self

    def setSortKey(self, value):
        self._n._sort_key = value
        return self

    def setGroupAlertBehavior(self, value):
        self._n._group_alert_behavior = int(value)
        return self

    def setBadgeIconType(self, value):
        self._n._badge_icon_type = int(value)
        return self

    def setShortcutId(self, value):
        self._n._shortcut_id = value
        return self

    def setSettingsText(self, value):
        self._n._settings_text = value
        return self

    def setTimeoutAfter(self, value):
        self._n._timeout_after = int(value)
        return self

    def setBubbleMetadata(self, value):
        self._n._bubble_metadata = value
        return self

    def setLocusId(self, value):
        self._n._locus_id = value
        return self

    def setAllowSystemGeneratedContextualActions(self, value):
        self._n._allow_contextual = bool(value)
        return self

    def setForegroundServiceBehavior(self, value):
        self._n._foreground_service_behavior = int(value)
        return self

    def setPublicVersion(self, value):
        self._n.publicVersion = value
        return self

    def setContentTitle(self, value):
        self._n.extras.putCharSequence(Notification.EXTRA_TITLE, _limit(value))
        return self

    def setContentText(self, value):
        self._n.extras.putCharSequence(Notification.EXTRA_TEXT, _limit(value))
        return self

    def setContentInfo(self, value):
        self._n.extras.putCharSequence(Notification.EXTRA_INFO_TEXT, _limit(value))
        return self

    def setSubText(self, value):
        self._n.extras.putCharSequence(Notification.EXTRA_SUB_TEXT, _limit(value))
        return self

    def setShowWhen(self, value):
        self._n.extras.putBoolean(Notification.EXTRA_SHOW_WHEN, bool(value))
        return self

    def setUsesChronometer(self, value):
        self._n.extras.putBoolean(Notification.EXTRA_SHOW_CHRONOMETER, bool(value))
        return self

    def setChronometerCountDown(self, value):
        self._n.extras.putBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN, bool(value))
        return self

    def setColorized(self, value):
        self._n.extras.putBoolean(Notification.EXTRA_COLORIZED, bool(value))
        return self

    def setRemoteInputHistory(self, value):
        self._n.extras.putCharSequenceArray(Notification.EXTRA_REMOTE_INPUT_HISTORY, _array('java.lang.CharSequence', [_limit(item) for item in value[:5]]) if value is not None else None)
        return self

    def setAutoCancel(self, value):
        _flag(self._n, Notification.FLAG_AUTO_CANCEL, bool(value))
        return self

    def setOngoing(self, value):
        _flag(self._n, Notification.FLAG_ONGOING_EVENT, bool(value))
        return self

    def setOnlyAlertOnce(self, value):
        _flag(self._n, Notification.FLAG_ONLY_ALERT_ONCE, bool(value))
        return self

    def setLocalOnly(self, value):
        _flag(self._n, Notification.FLAG_LOCAL_ONLY, bool(value))
        return self

    def setGroupSummary(self, value):
        _flag(self._n, Notification.FLAG_GROUP_SUMMARY, bool(value))
        return self


def _style_from_notification(notification):
    extras = notification.extras
    template = extras.getString(Notification.EXTRA_TEMPLATE)
    if template is None:
        return None
    if template.endswith('$BigTextStyle'):
        style = BigTextStyle().bigText(extras.getCharSequence(Notification.EXTRA_BIG_TEXT))
    elif template.endswith('$InboxStyle'):
        style = InboxStyle()
        for line in extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES) or ():
            style.addLine(line)
    elif template.endswith('$BigPictureStyle'):
        picture = extras.getParcelable(Notification.EXTRA_PICTURE_ICON)
        style = BigPictureStyle().bigPicture(picture if picture is not None else extras.getParcelable(Notification.EXTRA_PICTURE))
        if extras.containsKey(Notification.EXTRA_LARGE_ICON_BIG):
            style.bigLargeIcon(extras.getParcelable(Notification.EXTRA_LARGE_ICON_BIG))
        style.showBigPictureWhenCollapsed(extras.getBoolean(Notification.EXTRA_SHOW_BIG_PICTURE_WHEN_COLLAPSED))
        style.setContentDescription(extras.getCharSequence(Notification.EXTRA_PICTURE_CONTENT_DESCRIPTION))
    elif template.endswith('$MessagingStyle'):
        user = extras.getParcelable(Notification.EXTRA_MESSAGING_PERSON)
        style = MessagingStyle(user if user is not None else extras.getCharSequence(Notification.EXTRA_SELF_DISPLAY_NAME))
        style.setConversationTitle(extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE))
        style.setGroupConversation(extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION))
        style._messages = list(Message.getMessagesFromBundleArray(extras.getParcelableArray(Notification.EXTRA_MESSAGES)))
        style._historic = list(Message.getMessagesFromBundleArray(extras.getParcelableArray(Notification.EXTRA_HISTORIC_MESSAGES)))
    else:
        return None
    style.setBigContentTitle(extras.getCharSequence(Notification.EXTRA_TITLE_BIG))
    if extras.containsKey(Notification.EXTRA_SUMMARY_TEXT):
        style.setSummaryText(extras.getCharSequence(Notification.EXTRA_SUMMARY_TEXT))
    return style


@java_class('android.app.NotificationChannel')
class NotificationChannel(_Parcelable):
    CREATOR = None
    DEFAULT_CHANNEL_ID = 'miscellaneous'
    EDIT_CONVERSATION = 'conversation'
    EDIT_IMPORTANCE = 'importance'
    EDIT_LAUNCHER = 'launcher'
    EDIT_LOCKED_DEVICE = 'locked'
    EDIT_SOUND = 'sound'
    EDIT_VIBRATION = 'vibration'
    EDIT_ZEN = 'zen'
    _parcel_fields = ('_id', '_name', '_importance', '_description', '_group', '_sound', '_audio_attributes', '_lights',
                      '_light_color', '_vibration', '_vibrate', '_badge', '_bypass_dnd', '_visibility', '_bubbles',
                      '_parent', '_conversation', '_important_conversation', '_demoted', '_blockable', '_user_importance',
                      '_user_sound', '_deleted')

    def __init__(self, channelId, name, importance):
        self._id = _limit(channelId, 1000)
        self._name = _limit(str(name), 1000) if name is not None else None
        self._importance = int(importance)
        self._description = self._group = None
        from onegram.emulation.android_provider import Settings
        self._sound = Settings.System.DEFAULT_NOTIFICATION_URI
        self._audio_attributes = Notification.AUDIO_ATTRIBUTES_DEFAULT
        self._lights = False
        self._light_color = 0
        self._vibration = None
        self._vibrate = self._bypass_dnd = False
        self._badge = True
        self._visibility = -1000
        self._bubbles = False
        self._parent = self._conversation = None
        self._important_conversation = self._demoted = self._blockable = False
        self._user_importance = self._user_sound = self._deleted = False

    def _copy(self):
        result = copy.copy(self)
        result._vibration = _array('long', self._vibration) if self._vibration is not None else None
        return result

    def getId(self):
        return self._id

    def setName(self, name):
        self._name = _limit(str(name), 1000) if name is not None else None

    def getName(self):
        return self._name

    def setDescription(self, description):
        self._description = _limit(description, 1000)

    def getDescription(self):
        return self._description

    def setImportance(self, importance):
        self._importance = int(importance)

    def getImportance(self):
        return self._importance

    def setGroup(self, groupId):
        self._group = groupId

    def getGroup(self):
        return self._group

    def setSound(self, sound, audioAttributes):
        self._sound, self._audio_attributes = sound, audioAttributes

    def getSound(self):
        return self._sound

    def getAudioAttributes(self):
        return self._audio_attributes

    def enableLights(self, enabled):
        self._lights = bool(enabled)

    def shouldShowLights(self):
        return self._lights

    def setLightColor(self, color):
        self._light_color = int(color)

    def getLightColor(self):
        return self._light_color

    def enableVibration(self, enabled):
        self._vibrate = bool(enabled)

    def shouldVibrate(self):
        return self._vibrate

    def setVibrationPattern(self, pattern):
        self._vibration = _array('long', pattern) if pattern is not None else None
        self._vibrate = pattern is not None and len(pattern) > 0

    def getVibrationPattern(self):
        return self._vibration

    def setShowBadge(self, show):
        self._badge = bool(show)

    def canShowBadge(self):
        return self._badge

    def setBypassDnd(self, bypass):
        self._bypass_dnd = bool(bypass)

    def canBypassDnd(self):
        return self._bypass_dnd

    def setLockscreenVisibility(self, visibility):
        self._visibility = int(visibility)

    def getLockscreenVisibility(self):
        return self._visibility

    def setAllowBubbles(self, allow):
        self._bubbles = bool(allow)

    def canBubble(self):
        return self._bubbles

    def setConversationId(self, parentChannelId, conversationId):
        self._parent = parentChannelId
        self._conversation = conversationId

    def getParentChannelId(self):
        return self._parent

    def getConversationId(self):
        return self._conversation

    def isConversation(self):
        return bool(self._conversation)

    def isDemoted(self):
        return self._demoted

    def isImportantConversation(self):
        return self._important_conversation

    def setBlockable(self, blockable):
        self._blockable = bool(blockable)

    def isBlockable(self):
        return self._blockable

    def hasUserSetImportance(self):
        return self._user_importance

    def hasUserSetSound(self):
        return self._user_sound

    def equals(self, other):
        return isinstance(other, NotificationChannel) and all(getattr(self, name) == getattr(other, name) for name in self._parcel_fields)

    def hashCode(self):
        return jcollections.jhash(self._id)


@java_class('android.app.NotificationChannelGroup')
class NotificationChannelGroup(_Parcelable):
    CREATOR = None
    _parcel_fields = ('_id', '_name', '_description', '_blocked', '_channels')

    def __init__(self, groupId, name):
        self._id = _limit(groupId, 1000)
        self._name = _limit(str(name), 1000) if name is not None else None
        self._description = None
        self._blocked = False
        self._channels = jcollections.ArrayList()

    def getId(self):
        return self._id

    def getName(self):
        return self._name

    def setDescription(self, description):
        self._description = _limit(description, 1000)

    def getDescription(self):
        return self._description

    def getChannels(self):
        return self._channels

    def isBlocked(self):
        return self._blocked

    def clone(self):
        result = copy.copy(self)
        result._channels = jcollections.ArrayList([channel._copy() for channel in self._channels])
        return result


@java_class('android.service.notification.StatusBarNotification')
class StatusBarNotification(_Parcelable):
    CREATOR = None
    _parcel_fields = ('_package', '_op_package', '_id', '_tag', '_uid', '_pid', '_notification', '_user', '_post_time', '_override_group')

    def __init__(self, *arguments):
        if len(arguments) == 1:
            self.__dict__.update(self._read_parcel(arguments[0]).__dict__)
            return
        if len(arguments) == 10:
            package, opPackage, identifier, tag, uid, pid, _score, notification, user, postTime = arguments
        elif len(arguments) == 9:
            package, opPackage, identifier, tag, uid, pid, notification, user, postTime = arguments
        else:
            raise TypeError('StatusBarNotification expects a Parcel or notification fields')
        self._package = _require(package)
        self._op_package = opPackage
        self._id, self._tag = int(identifier), tag
        self._uid, self._pid = int(uid), int(pid)
        self._notification = _require(notification)
        self._user = _require(user)
        self._post_time = int(postTime)
        self._override_group = None

    def getPackageName(self):
        return self._package

    def getOpPkg(self):
        return self._op_package

    def getId(self):
        return self._id

    def getTag(self):
        return self._tag

    def getUid(self):
        return self._uid

    def getUser(self):
        return self._user

    def getUserId(self):
        return self._user.getIdentifier()

    def getNotification(self):
        return self._notification

    def getPostTime(self):
        return self._post_time

    def getKey(self):
        key = str(self.getUserId()) + '|' + self._package + '|' + str(self._id) + '|' + ('null' if self._tag is None else self._tag) + '|' + str(self._uid)
        if self._override_group is not None and self._notification.flags & Notification.FLAG_GROUP_SUMMARY:
            key += '|' + self._override_group
        return key

    def getGroupKey(self):
        prefix = str(self.getUserId()) + '|' + self._package + '|'
        if self._override_group is not None:
            return prefix + 'g:' + self._override_group
        if self._notification.getGroup() is not None:
            return prefix + 'g:' + self._notification.getGroup()
        if self._notification.getSortKey() is not None:
            channel_id = self._notification.getChannelId()
            return prefix + 'c:' + ('null' if channel_id is None else channel_id)
        return self.getKey()

    def isAppGroup(self):
        return self._notification.getGroup() is not None or self._notification.getSortKey() is not None

    def isGroup(self):
        return self._override_group is not None or self.isAppGroup()

    def isOngoing(self):
        return bool(self._notification.flags & Notification.FLAG_ONGOING_EVENT)

    def isClearable(self):
        return not bool(self._notification.flags & (Notification.FLAG_ONGOING_EVENT | Notification.FLAG_NO_CLEAR))

    def getOverrideGroupKey(self):
        return self._override_group

    def setOverrideGroupKey(self, key):
        self._override_group = key

    def clone(self):
        result = copy.copy(self)
        result._notification = self._notification.clone()
        return result


_backend_instance = None
_backend_lock = threading.RLock()
_services = {}
_deferred_native_events = []


def notification_backend():
    global _backend_instance
    with _backend_lock:
        if _backend_instance is None:
            if host.DARWIN:
                from onegram.emulation.android_notifications_backend_ios import Backend
            elif host.LINUX:
                from onegram.emulation.android_notifications_backend_host import Backend
            else:
                raise RuntimeError('Unsupported notification platform')
            _backend_instance = Backend(_dispatch_native_event)
        return _backend_instance


def _dispatch_native_event(identifier, event, payload):
    for service in tuple(_services.values()):
        if service.native_event(identifier, event, payload):
            return
    _deferred_native_events.append((identifier, event, payload))


def _service(context):
    key = runtime.config()['data'], context.getPackageName()
    with _backend_lock:
        service = _services.get(key)
        if service is None:
            service = _services[key] = _NotificationService(context)
            pending = list(_deferred_native_events)
            _deferred_native_events.clear()
            for identifier, event, payload in pending:
                _dispatch_native_event(identifier, event, payload)
        return service


def _identifier(package, tag, identifier):
    value = json.dumps([package, tag, identifier], ensure_ascii=True, separators=(',', ':')).encode('UTF-8')
    return 'onegram.plugin.notification.' + hashlib.sha256(value).hexdigest()


def _channel_data(channel):
    result = {}
    for name in channel._parcel_fields:
        value = getattr(channel, name)
        if name == '_sound':
            value = value.toString() if value is not None else None
        elif name == '_audio_attributes':
            value = [value.getUsage(), value.getContentType(), value.getFlags()] if value is not None else None
        elif name == '_vibration':
            value = list(value) if value is not None else None
        result[name] = value
    return result


def _channel_from_data(data):
    channel = NotificationChannel(data['_id'], data['_name'], data['_importance'])
    for name in channel._parcel_fields:
        if name not in data:
            continue
        value = data[name]
        if name == '_sound':
            value = Uri.parse(value) if value is not None else None
        elif name == '_audio_attributes' and value is not None:
            value = AudioAttributes.Builder().setUsage(value[0]).setContentType(value[1]).setFlags(value[2]).build()
        elif name == '_vibration' and value is not None:
            value = _array('long', value)
        setattr(channel, name, value)
    return channel


class _Posted:
    def __init__(self, status, token, owner):
        self.status = status
        self.token = token
        self.owner = owner
        self.identifier = _identifier(status.getPackageName(), status.getTag(), status.getId())
        timeout = status.getNotification().getTimeoutAfter()
        self.deadline = status.getPostTime() + timeout if timeout > 0 else 0


class _NotificationService:
    def __init__(self, context):
        self.context = context
        self.package = context.getPackageName()
        self.lock = threading.RLock()
        self.channels = {}
        self.groups = {}
        self.active = {}
        self.backend = notification_backend()
        self.delegate = None
        self.path = os.path.join(runtime.config()['data'], 'notifications', hashlib.sha256(self.package.encode()).hexdigest() + '.json')
        self._load()

    def _load(self):
        try:
            with open(self.path, encoding='UTF-8') as source:
                state = json.load(source)
        except FileNotFoundError:
            return
        for data in state['channels']:
            channel = _channel_from_data(data)
            self.channels[channel.getId()] = channel
        for data in state['groups']:
            group = NotificationChannelGroup(data['id'], data['name'])
            group._description = data['description']
            group._blocked = data['blocked']
            self.groups[group.getId()] = group
        self.delegate = state.get('delegate')

    def _save(self):
        state = {'channels': [_channel_data(channel) for channel in self.channels.values()],
                 'groups': [{'id': group.getId(), 'name': group.getName(), 'description': group.getDescription(), 'blocked': group.isBlocked()}
                            for group in self.groups.values()], 'delegate': self.delegate}
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        from onegram.settings_store import write_json_atomically
        write_json_atomically(self.path, state)

    def create_channel(self, incoming):
        incoming = _require(incoming)
        _require(incoming.getId())
        if not incoming.getName():
            raise _exception('IllegalArgumentException')
        if not 0 <= incoming.getImportance() <= 5:
            raise _exception('IllegalArgumentException', 'Invalid importance level')
        if incoming.getId() == NotificationChannel.DEFAULT_CHANNEL_ID:
            raise _exception('IllegalArgumentException', 'Reserved id')
        with self.lock:
            if incoming.getGroup() is not None and incoming.getGroup() not in self.groups:
                raise _exception('IllegalArgumentException', "NotificationChannelGroup doesn't exist")
            old = self.channels.get(incoming.getId())
            if old is None:
                if len(self.channels) >= 5000:
                    raise _exception('IllegalStateException', 'Limit exceed; cannot create more channels')
                if incoming.getParentChannelId() is not None and incoming.getParentChannelId() not in self.channels:
                    raise _exception('IllegalArgumentException', 'Tried to create a conversation channel without a preexisting parent')
                new = incoming._copy()
                new._bypass_dnd = False
                new._visibility = -1000
                new._bubbles = False
                new._important_conversation = False
                self.channels[new.getId()] = new
            else:
                old._deleted = False
                old.setName(incoming.getName())
                old.setDescription(incoming.getDescription())
                old.setBlockable(incoming.isBlockable())
                if old.getGroup() is None:
                    old.setGroup(incoming.getGroup())
                if not old.hasUserSetImportance() and incoming.getImportance() < old.getImportance():
                    old.setImportance(incoming.getImportance())
            self._save()

    def delete_channel(self, channel_id):
        if channel_id == NotificationChannel.DEFAULT_CHANNEL_ID:
            raise _exception('IllegalArgumentException', 'Cannot delete default channel')
        with self.lock:
            channel = self.channels.get(channel_id)
            if channel is not None:
                channel._deleted = True
                for key, posted in tuple(self.active.items()):
                    if posted.status.getNotification().getChannelId() == channel_id:
                        self._cancel(key)
                self._save()

    def _cancel(self, key):
        posted = self.active.pop(key, None)
        if posted is not None:
            self.backend.cancel(posted.identifier)

    def expire(self):
        now = int(time.time() * 1000)
        for key, posted in tuple(self.active.items()):
            if posted.deadline and posted.deadline <= now:
                self._cancel(key)

    def post(self, tag, identifier, notification):
        notification = _require(notification).clone()
        if notification.getSmallIcon() is None and notification.icon:
            notification._small_icon = Icon.createWithResource(self.context, notification.icon)
        if self.context.getApplicationInfo().targetSdkVersion > 22 and notification.getSmallIcon() is None:
            raise _exception('IllegalArgumentException', 'Invalid notification (no valid small icon): ' + notification.toString())
        from onegram.emulation import android_permissions
        if android_permissions.check('android.permission.POST_NOTIFICATIONS') != android_permissions.GRANTED:
            return
        with self.lock:
            self.expire()
            channel = self.channels.get(notification.getChannelId())
            if self.context.getApplicationInfo().targetSdkVersion >= 26 and (channel is None or channel._deleted):
                return
            importance = channel.getImportance() if channel is not None else max(1, min(5, notification.priority + 3))
            group = self.groups.get(channel.getGroup()) if channel is not None else None
            if importance == 0 or (group is not None and group.isBlocked()):
                return
            key = tag, int(identifier)
            previous = self.active.get(key)
            if previous is None and len(self.active) >= 50:
                return
            now = int(time.time() * 1000)
            status = StatusBarNotification(self.package, self.context.getOpPackageName(), identifier, tag, Process.myUid(), Process.myPid(), notification, UserHandle.of(0), now)
            posted = _Posted(status, uuid.uuid4().hex, scope.capture())
            payload = self._payload(posted, channel, importance, previous)
            self.backend.post(posted.identifier, payload)
            self.active[key] = posted

    def _payload(self, posted, channel, importance, previous):
        notification = posted.status.getNotification()
        extras = notification.extras
        title = extras.getCharSequence(Notification.EXTRA_TITLE_BIG) or extras.getCharSequence(Notification.EXTRA_TITLE)
        text = extras.getCharSequence(Notification.EXTRA_BIG_TEXT) or extras.getCharSequence(Notification.EXTRA_TEXT)
        lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
        if lines:
            text = '\n'.join(_string(line) for line in lines)
        alert = not (previous is not None and notification.flags & Notification.FLAG_ONLY_ALERT_ONCE)
        if notification.getGroup() is not None:
            summary = bool(notification.flags & Notification.FLAG_GROUP_SUMMARY)
            behavior = notification.getGroupAlertBehavior()
            if (summary and behavior == Notification.GROUP_ALERT_CHILDREN) or (not summary and behavior == Notification.GROUP_ALERT_SUMMARY):
                alert = False
        sound = channel.getSound() if channel is not None else notification.sound
        if extras.getBoolean('onegram.notification.silent', False):
            alert = False
        wants_sound = importance >= 3 and alert and (sound is not None or channel is None and bool(notification.defaults & Notification.DEFAULT_SOUND))
        payload = {'package': self.package, 'token': posted.token, 'title': _string(title), 'body': _string(text),
                   'subtitle': _string(extras.getCharSequence(Notification.EXTRA_SUB_TEXT)), 'importance': importance,
                   'heads_up': importance >= 4 and alert, 'sound': wants_sound,
                   'sound_uri': sound.toString() if sound is not None else None,
                   'vibrate': importance >= 3 and alert and (channel.shouldVibrate() if channel is not None else bool(notification.vibrate or notification.defaults & Notification.DEFAULT_VIBRATE)),
                   'group': notification.getGroup(), 'ongoing': bool(notification.flags & Notification.FLAG_ONGOING_EVENT),
                   'auto_cancel': bool(notification.flags & Notification.FLAG_AUTO_CANCEL), 'visibility': notification.visibility,
                   'deadline': posted.deadline, 'actions': [], 'content_intent': _pending_payload(notification.contentIntent),
                   'delete_intent': _pending_payload(notification.deleteIntent),
                   '_picture': extras.getParcelable(Notification.EXTRA_PICTURE_ICON) or extras.getParcelable(Notification.EXTRA_PICTURE)}
        for index, action in enumerate(notification.actions or ()):
            payload['actions'].append({'index': index, 'title': _string(action.title), 'authentication': action.isAuthenticationRequired(),
                                       'intent': _pending_payload(action.actionIntent)})
        return payload

    def native_event(self, identifier, event, payload):
        with self.lock:
            match = next(((key, posted) for key, posted in self.active.items() if posted.identifier == identifier), None)
            if match is None:
                if payload.get('package') != self.package:
                    return False
                return self._restored_event(event, payload)
            key, posted = match
            if payload.get('token') != posted.token:
                return True
            notification = posted.status.getNotification()
            if event == 'tap':
                pending = notification.contentIntent
                if notification.flags & Notification.FLAG_AUTO_CANCEL and not notification.flags & Notification.FLAG_FOREGROUND_SERVICE:
                    self._cancel(key)
            elif event == 'dismiss':
                if not posted.status.isClearable():
                    return True
                pending = notification.deleteIntent
                self._cancel(key)
            elif event.startswith('action:'):
                index = int(event.split(':', 1)[1])
                actions = notification.actions or ()
                pending = actions[index].actionIntent if 0 <= index < len(actions) else None
            elif event == 'timeout':
                self._cancel(key)
                return True
            else:
                return False
        if pending is not None:
            try:
                posted.owner.copy().run(pending.send)
            except PendingIntent.CanceledException:
                sink.write(5, 'notifications', 'Notification PendingIntent was canceled')
        return True

    def _restored_event(self, event, payload):
        if event == 'tap':
            data = payload.get('content_intent')
        elif event == 'dismiss':
            data = payload.get('delete_intent')
        elif event.startswith('action:'):
            index = int(event.split(':', 1)[1])
            actions = payload.get('actions', ())
            data = actions[index].get('intent') if 0 <= index < len(actions) else None
        else:
            return False
        pending = _restore_pending(self.context, data)
        if pending is not None:
            pending.send()
        return True


def _pending_payload(pending):
    if pending is None:
        return None
    return {'intent': pending.getIntent().toUri(1), 'kind': 'activity' if pending.isActivity() else 'broadcast' if pending.isBroadcast() else 'service',
            'request_code': pending._request, 'flags': pending._flags, 'package': pending.getCreatorPackage()}


def _restore_pending(context, data):
    if data is None or data.get('package') != context.getPackageName():
        return None
    from onegram.emulation.android_content import Intent
    intent = Intent.parseUri(data['intent'], 1)
    factory = {'activity': PendingIntent.getActivity, 'broadcast': PendingIntent.getBroadcast, 'service': PendingIntent.getService}[data['kind']]
    return factory(context, data['request_code'], intent, data['flags'])


@java_class('android.app.NotificationManager')
class NotificationManager(JavaObject):
    ACTION_APP_BLOCK_STATE_CHANGED = "android.app.action.APP_BLOCK_STATE_CHANGED"
    ACTION_AUTOMATIC_ZEN_RULE = "android.app.action.AUTOMATIC_ZEN_RULE"
    ACTION_AUTOMATIC_ZEN_RULE_STATUS_CHANGED = "android.app.action.AUTOMATIC_ZEN_RULE_STATUS_CHANGED"
    ACTION_INTERRUPTION_FILTER_CHANGED = "android.app.action.INTERRUPTION_FILTER_CHANGED"
    ACTION_NOTIFICATION_CHANNEL_BLOCK_STATE_CHANGED = "android.app.action.NOTIFICATION_CHANNEL_BLOCK_STATE_CHANGED"
    ACTION_NOTIFICATION_CHANNEL_GROUP_BLOCK_STATE_CHANGED = "android.app.action.NOTIFICATION_CHANNEL_GROUP_BLOCK_STATE_CHANGED"
    ACTION_NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED = "android.app.action.NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED"
    ACTION_NOTIFICATION_POLICY_CHANGED = "android.app.action.NOTIFICATION_POLICY_CHANGED"
    AUTOMATIC_RULE_STATUS_DISABLED = 2
    AUTOMATIC_RULE_STATUS_ENABLED = 1
    AUTOMATIC_RULE_STATUS_REMOVED = 3
    AUTOMATIC_RULE_STATUS_UNKNOWN = -1
    BUBBLE_PREFERENCE_ALL = 1
    BUBBLE_PREFERENCE_NONE = 0
    BUBBLE_PREFERENCE_SELECTED = 2
    EXTRA_AUTOMATIC_RULE_ID = "android.app.extra.AUTOMATIC_RULE_ID"
    EXTRA_AUTOMATIC_ZEN_RULE_ID = "android.app.extra.AUTOMATIC_ZEN_RULE_ID"
    EXTRA_AUTOMATIC_ZEN_RULE_STATUS = "android.app.extra.AUTOMATIC_ZEN_RULE_STATUS"
    EXTRA_BLOCKED_STATE = "android.app.extra.BLOCKED_STATE"
    EXTRA_NOTIFICATION_CHANNEL_GROUP_ID = "android.app.extra.NOTIFICATION_CHANNEL_GROUP_ID"
    EXTRA_NOTIFICATION_CHANNEL_ID = "android.app.extra.NOTIFICATION_CHANNEL_ID"
    IMPORTANCE_DEFAULT = 3
    IMPORTANCE_HIGH = 4
    IMPORTANCE_LOW = 2
    IMPORTANCE_MAX = 5
    IMPORTANCE_MIN = 1
    IMPORTANCE_NONE = 0
    IMPORTANCE_UNSPECIFIED = -1000
    INTERRUPTION_FILTER_ALARMS = 4
    INTERRUPTION_FILTER_ALL = 1
    INTERRUPTION_FILTER_NONE = 3
    INTERRUPTION_FILTER_PRIORITY = 2
    INTERRUPTION_FILTER_UNKNOWN = 0
    META_DATA_AUTOMATIC_RULE_TYPE = "android.service.zen.automatic.ruleType"
    META_DATA_RULE_INSTANCE_LIMIT = "android.service.zen.automatic.ruleInstanceLimit"
    def __init__(self, context):
        self._context = context
        self._service = _service(context)

    def notify(self, *arguments):
        if len(arguments) == 2:
            identifier, notification = arguments
            tag = None
        elif len(arguments) == 3:
            tag, identifier, notification = arguments
        else:
            raise TypeError('notify expects id, notification or tag, id, notification')
        self._service.post(tag, identifier, notification)

    def cancel(self, *arguments):
        if len(arguments) == 1:
            tag, identifier = None, arguments[0]
        elif len(arguments) == 2:
            tag, identifier = arguments
        else:
            raise TypeError('cancel expects id or tag, id')
        with self._service.lock:
            self._service._cancel((tag, int(identifier)))

    def cancelAll(self):
        with self._service.lock:
            for key in tuple(self._service.active):
                self._service._cancel(key)
            self._service.backend.cancel_package(self._context.getPackageName())

    def createNotificationChannel(self, channel):
        self._service.create_channel(channel)

    def createNotificationChannels(self, channels):
        for channel in _require(channels):
            self.createNotificationChannel(channel)

    def getNotificationChannel(self, channelId, conversationId=None):
        with self._service.lock:
            channel = next((item for item in self._service.channels.values() if not item._deleted and item.getParentChannelId() == channelId and
                            item.getConversationId() == conversationId), None) if conversationId is not None else None
            if channel is None:
                channel = self._service.channels.get(channelId)
            return channel._copy() if channel is not None and not channel._deleted else None

    def getNotificationChannels(self):
        with self._service.lock:
            return jcollections.ArrayList([channel._copy() for channel in self._service.channels.values() if not channel._deleted])

    def deleteNotificationChannel(self, channelId):
        self._service.delete_channel(channelId)

    def createNotificationChannelGroup(self, group):
        _require(group)
        _require(group.getId())
        if not group.getName():
            raise _exception('IllegalArgumentException', "group.getName() can't be empty")
        with self._service.lock:
            if len(self._service.groups) >= 6000:
                raise _exception('IllegalStateException', 'Limit exceed; cannot create more groups')
            old = self._service.groups.get(group.getId())
            new = group.clone()
            if old is not None:
                new._blocked = old._blocked
            self._service.groups[new.getId()] = new
            self._service._save()

    def createNotificationChannelGroups(self, groups):
        for group in _require(groups):
            self.createNotificationChannelGroup(group)

    def getNotificationChannelGroup(self, groupId):
        with self._service.lock:
            group = self._service.groups.get(groupId)
            if group is None:
                return None
            result = group.clone()
            result._channels = jcollections.ArrayList([channel._copy() for channel in self._service.channels.values()
                                                       if not channel._deleted and channel.getGroup() == groupId])
            return result

    def getNotificationChannelGroups(self):
        with self._service.lock:
            return jcollections.ArrayList([self.getNotificationChannelGroup(identifier) for identifier in self._service.groups])

    def deleteNotificationChannelGroup(self, groupId):
        with self._service.lock:
            if self._service.groups.pop(groupId, None) is not None:
                for channel in tuple(self._service.channels.values()):
                    if channel.getGroup() == groupId:
                        self._service.delete_channel(channel.getId())
                self._service._save()

    def getActiveNotifications(self):
        if not self.areNotificationsEnabled():
            self.cancelAll()
            return _array(StatusBarNotification, [])
        with self._service.lock:
            self._service.expire()
            return _array(StatusBarNotification, [posted.status.clone() for posted in self._service.active.values()])

    def areNotificationsEnabled(self):
        from onegram.emulation.android_permissions import GRANTED, check
        return check('android.permission.POST_NOTIFICATIONS') == GRANTED

    def getImportance(self):
        return self.IMPORTANCE_DEFAULT if self.areNotificationsEnabled() else self.IMPORTANCE_NONE

    def areNotificationsPaused(self):
        return False

    def areBubblesAllowed(self):
        return self.areBubblesEnabled()

    def areBubblesEnabled(self):
        return False

    def getBubblePreference(self):
        return self.BUBBLE_PREFERENCE_NONE

    def canUseFullScreenIntent(self):
        return False

    def shouldHideSilentStatusBarIcons(self):
        return False

    def getNotificationDelegate(self):
        return self._service.delegate

    def setNotificationDelegate(self, delegate):
        with self._service.lock:
            self._service.delegate = delegate
            self._service._save()

    def canNotifyAsPackage(self, package):
        if package == self._context.getPackageName():
            return True
        for service in _services.values():
            if service.package == package and service.delegate == self._context.getPackageName():
                return True
        return False

    def _package_manager(self, package):
        if not self.canNotifyAsPackage(package):
            raise _exception('SecurityException', 'Caller cannot notify as package ' + str(package))
        for service in _services.values():
            if service.package == package:
                return NotificationManager(service.context)
        raise _exception('SecurityException', 'Unknown notification package ' + str(package))

    def notifyAsPackage(self, package, tag, identifier, notification):
        self._package_manager(package).notify(tag, identifier, notification)

    def cancelAsPackage(self, package, tag, identifier):
        self._package_manager(package).cancel(tag, identifier)

    def isNotificationPolicyAccessGranted(self):
        return False

    def isNotificationListenerAccessGranted(self, listener):
        return False

    def _policy_access(self):
        raise _exception('SecurityException', 'Notification policy access denied')

    def getNotificationPolicy(self):
        return self._policy_access()

    def getConsolidatedNotificationPolicy(self):
        return self._policy_access()

    def setNotificationPolicy(self, policy):
        _require(policy)
        self._policy_access()

    def getCurrentInterruptionFilter(self):
        return self.INTERRUPTION_FILTER_ALL

    def setInterruptionFilter(self, interruptionFilter):
        self._policy_access()

    def getAutomaticZenRules(self):
        return self._policy_access()

    def getAutomaticZenRule(self, identifier):
        return self._policy_access()

    def addAutomaticZenRule(self, rule):
        return self._policy_access()

    def updateAutomaticZenRule(self, identifier, rule):
        return self._policy_access()

    def removeAutomaticZenRule(self, identifier):
        return self._policy_access()

    def setAutomaticZenRuleState(self, identifier, condition):
        self._policy_access()

    def matchesCallFilter(self, uri):
        return self._policy_access()


@java_interface('android.app.Notification$Extender')
class Extender(JavaObject):
    def extend(self, builder):
        raise _exception('AbstractMethodError', 'Notification.Extender.extend')


@java_class('android.app.RemoteInput')
class RemoteInput(_Parcelable):
    CREATOR = None
    SOURCE_FREE_FORM_INPUT = 0
    SOURCE_CHOICE = 1
    EDIT_CHOICES_BEFORE_SENDING_AUTO = 0
    EDIT_CHOICES_BEFORE_SENDING_DISABLED = 1
    EDIT_CHOICES_BEFORE_SENDING_ENABLED = 2
    _parcel_fields = ('_key', '_label', '_choices', '_free_form', '_edit_choices', '_extras', '_types')

    def __init__(self, key):
        self._key = _require(key, 'Result key must not be null')
        self._label = None
        self._choices = None
        self._free_form = True
        self._edit_choices = 0
        self._extras = Bundle()
        self._types = jcollections.HashSet()

    def getResultKey(self):
        return self._key

    def getLabel(self):
        return self._label

    def getChoices(self):
        return self._choices

    def getAllowFreeFormInput(self):
        return self._free_form

    def getEditChoicesBeforeSending(self):
        return self._edit_choices

    def getExtras(self):
        return self._extras

    def getAllowedDataTypes(self):
        return self._types

    def isDataOnly(self):
        return not self._free_form and not self._choices and bool(self._types)

    @java_class('android.app.RemoteInput$Builder')
    class Builder(JavaObject):
        def __init__(self, resultKey):
            self._input = RemoteInput(resultKey)

        def setLabel(self, label):
            self._input._label = label
            return self

        def setChoices(self, choices):
            self._input._choices = _array('java.lang.CharSequence', choices) if choices is not None else None
            return self

        def setAllowFreeFormInput(self, allow):
            self._input._free_form = bool(allow)
            return self

        def setEditChoicesBeforeSending(self, edit):
            self._input._edit_choices = int(edit)
            return self

        def addExtras(self, extras):
            if extras is not None:
                self._input._extras.putAll(extras)
            return self

        def getExtras(self):
            return self._input._extras

        def setAllowDataType(self, mimeType, allow):
            if allow:
                self._input._types.add(mimeType)
            else:
                self._input._types.remove(mimeType)
            return self

        def build(self):
            if self._input._edit_choices == RemoteInput.EDIT_CHOICES_BEFORE_SENDING_ENABLED and not self._input._free_form:
                raise _exception('IllegalArgumentException', 'setEditChoicesBeforeSending requires setAllowFreeFormInput')
            result = copy.copy(self._input)
            result._extras = Bundle(self._input._extras)
            result._types = jcollections.HashSet(self._input._types)
            return result


Notification.Builder = Builder
Notification.Action = Action
Notification.Style = Style
Notification.BigTextStyle = BigTextStyle
Notification.InboxStyle = InboxStyle
Notification.BigPictureStyle = BigPictureStyle
Notification.MessagingStyle = MessagingStyle
Notification.Extender = Extender
Action.Builder = ActionBuilder
for _class in (Person, Notification, Action, NotificationChannel, NotificationChannelGroup, StatusBarNotification, RemoteInput):
    _class.CREATOR = _Creator(_class)


_manager_lock = threading.RLock()
_managers = {}


def manager_for_context(context):
    with _manager_lock:
        manager = _managers.get(id(context))
        if manager is None:
            manager = _managers[id(context)] = NotificationManager(context)
        return manager


def handle_native_event(identifier, event, payload):
    from onegram.emulation import telegram_core
    context = telegram_core.application_context()
    service = _service(context)
    if payload.get('package') != context.getPackageName():
        return False
    return service.native_event(identifier, event, payload)
