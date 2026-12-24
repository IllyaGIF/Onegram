from onegram import jcollections, jvm
from onegram.emulation import android_notifications as framework
from onegram.emulation.android_os import Bundle
from onegram.jvm import JavaObject, java_class, java_interface


@java_class('androidx.core.graphics.drawable.IconCompat')
class IconCompat(JavaObject):
    TYPE_UNKNOWN = -1
    TYPE_BITMAP = 1
    TYPE_RESOURCE = 2
    TYPE_DATA = 3
    TYPE_URI = 4
    TYPE_ADAPTIVE_BITMAP = 5
    TYPE_URI_ADAPTIVE_BITMAP = 6

    def __init__(self, icon):
        self._icon = framework._require(icon)

    @staticmethod
    def createFromIcon(*arguments):
        return IconCompat(arguments[-1])

    @staticmethod
    def createWithBitmap(bitmap):
        return IconCompat(framework.Icon.createWithBitmap(bitmap))

    @staticmethod
    def createWithAdaptiveBitmap(bitmap):
        return IconCompat(framework.Icon.createWithAdaptiveBitmap(bitmap))

    @staticmethod
    def createWithResource(*arguments):
        if len(arguments) == 2:
            context, identifier = arguments
            icon = framework.Icon.createWithResource(context, identifier)
        else:
            _resources, package, identifier = arguments
            icon = framework.Icon.createWithResource(package, identifier)
        return IconCompat(icon)

    @staticmethod
    def createWithData(data, offset, length):
        return IconCompat(framework.Icon.createWithData(data, offset, length))

    @staticmethod
    def createWithContentUri(uri):
        return IconCompat(framework.Icon.createWithContentUri(uri))

    @staticmethod
    def createWithAdaptiveBitmapContentUri(uri):
        return IconCompat(framework.Icon.createWithAdaptiveBitmapContentUri(uri))

    def getType(self):
        return self._icon.getType()

    def getBitmap(self):
        return self._icon.getBitmap()

    def getResId(self):
        return self._icon.getResId()

    def getResPackage(self):
        return self._icon.getResPackage()

    def getUri(self):
        return self._icon.getUri()

    def toIcon(self, context=None):
        return self._icon

    def loadDrawable(self, context):
        return self._icon.loadDrawable(context)

    def setTint(self, color):
        self._icon.setTint(color)
        return self

    def setTintList(self, tint):
        self._icon.setTintList(tint)
        return self

    def setTintMode(self, mode):
        self._icon.setTintMode(mode)
        return self

    def toBundle(self):
        bundle = Bundle()
        kind = self.getType()
        bundle.putInt('type', kind)
        if kind in (self.TYPE_BITMAP, self.TYPE_ADAPTIVE_BITMAP):
            bundle.putParcelable('obj', self._icon.getBitmap())
        elif kind == self.TYPE_RESOURCE:
            bundle.putString('obj', self.getResPackage())
            bundle.putInt('int1', self.getResId())
        elif kind == self.TYPE_DATA:
            bundle.putByteArray('obj', self._icon.getDataBytes())
            bundle.putInt('int1', self._icon.getDataOffset())
            bundle.putInt('int2', self._icon.getDataLength())
        else:
            bundle.putString('obj', self._icon.getUriString())
        bundle.putParcelable('tint_list', self._icon.getTintList())
        from onegram.emulation.android_graphics_color import BlendMode
        mode = BlendMode.blendModeToPorterDuffMode(self._icon.getTintBlendMode())
        if mode is not None:
            bundle.putString('tint_mode', mode.name())
        return bundle

    @staticmethod
    def createFromBundle(bundle):
        kind = bundle.getInt('type')
        if kind in (IconCompat.TYPE_BITMAP, IconCompat.TYPE_ADAPTIVE_BITMAP):
            factory = IconCompat.createWithBitmap if kind == IconCompat.TYPE_BITMAP else IconCompat.createWithAdaptiveBitmap
            result = factory(bundle.getParcelable('obj'))
        elif kind == IconCompat.TYPE_RESOURCE:
            result = IconCompat.createWithResource(bundle.getString('obj').split(':', 1)[0], bundle.getInt('int1'))
        elif kind == IconCompat.TYPE_DATA:
            result = IconCompat.createWithData(bundle.getByteArray('obj'), bundle.getInt('int1'), bundle.getInt('int2'))
        elif kind in (IconCompat.TYPE_URI, IconCompat.TYPE_URI_ADAPTIVE_BITMAP):
            factory = IconCompat.createWithContentUri if kind == IconCompat.TYPE_URI else IconCompat.createWithAdaptiveBitmapContentUri
            result = factory(bundle.getString('obj'))
        else:
            return None
        tint = bundle.getParcelable('tint_list')
        if tint is not None:
            result.setTintList(tint)
        mode = bundle.getString('tint_mode')
        if mode is not None:
            from onegram.emulation.android_graphics_color import PorterDuff
            result.setTintMode(PorterDuff.Mode.valueOf(mode))
        return result

    def toString(self):
        return self._icon.toString()


@java_class('androidx.core.app.Person')
class Person(framework.Person):
    @staticmethod
    def fromAndroidPerson(person):
        icon = person.getIcon()
        return Person(person.getName(), icon if isinstance(icon, IconCompat) else IconCompat(icon) if icon is not None else None,
                      person.getUri(), person.getKey(), person.isBot(), person.isImportant())

    def toAndroidPerson(self):
        icon = self.getIcon()
        return framework.Person(self.getName(), icon.toIcon() if isinstance(icon, IconCompat) else icon,
                                self.getUri(), self.getKey(), self.isBot(), self.isImportant())

    def toBundle(self):
        bundle = Bundle()
        bundle.putCharSequence('name', self.getName())
        bundle.putBundle('icon', self.getIcon().toBundle() if self.getIcon() is not None else None)
        bundle.putString('uri', self.getUri())
        bundle.putString('key', self.getKey())
        bundle.putBoolean('isBot', self.isBot())
        bundle.putBoolean('isImportant', self.isImportant())
        return bundle

    @staticmethod
    def fromBundle(bundle):
        icon = bundle.getBundle('icon')
        return Person(bundle.getCharSequence('name'), IconCompat.createFromBundle(icon) if icon is not None else None,
                      bundle.getString('uri'), bundle.getString('key'), bundle.getBoolean('isBot'), bundle.getBoolean('isImportant'))

    def toBuilder(self):
        return Person.Builder(self)

    @java_class('androidx.core.app.Person$Builder')
    class Builder(framework.Person.Builder):
        def build(self):
            return Person.fromAndroidPerson(self._person)


@java_class('android.content.LocusId')
class LocusId(framework._Parcelable):
    CREATOR = None
    _parcel_fields = ('_id',)

    def __init__(self, identifier):
        if identifier is None or not str(identifier):
            raise framework._exception('IllegalArgumentException', 'id cannot be empty')
        self._id = identifier

    def getId(self):
        return self._id

    def equals(self, other):
        return isinstance(other, LocusId) and self._id == other._id

    def hashCode(self):
        return jcollections.jhash(self._id)


LocusId.CREATOR = framework._Creator(LocusId)


@java_class('androidx.core.content.LocusIdCompat')
class LocusIdCompat(LocusId):
    def toLocusId(self):
        return LocusId(self.getId())

    @staticmethod
    def toLocusIdCompat(locusId):
        return LocusIdCompat(locusId.getId())


@java_class('androidx.core.app.NotificationCompat$Action')
class Action(framework.Action):
    def __init__(self, icon, title, intent):
        framework.Action.__init__(self, icon.toIcon() if isinstance(icon, IconCompat) else icon, title, intent)

    def getActionIntent(self):
        return self.actionIntent

    def getTitle(self):
        return self.title

    def getIcon(self):
        return self.icon

    def getIconCompat(self):
        return IconCompat(self._icon) if self._icon is not None else None

    def getShowsUserInterface(self):
        return self._extras.getBoolean('android.support.action.showsUserInterface', True)


@java_class('androidx.core.app.NotificationCompat$Action$Builder')
class ActionBuilder(framework.ActionBuilder):
    def __init__(self, icon, title=None, intent=None):
        framework.ActionBuilder.__init__(self, icon.toIcon() if isinstance(icon, IconCompat) else icon, title, intent)
        self._shows_ui = icon.getShowsUserInterface() if isinstance(icon, Action) else True

    def setShowsUserInterface(self, shows):
        self._shows_ui = bool(shows)
        return self

    def build(self):
        native = framework.ActionBuilder.build(self)
        action = Action.__new__(Action)
        action.__dict__.update(native.__dict__)
        action._extras.putBoolean('android.support.action.showsUserInterface', self._shows_ui)
        action._extras.putBoolean('android.support.allowGeneratedReplies', action.getAllowGeneratedReplies())
        action._extras.putInt('android.support.action.semanticAction', action.getSemanticAction())
        return action


Action.Builder = ActionBuilder


@java_interface('androidx.core.app.NotificationCompat$Action$Extender')
class ActionExtender(JavaObject):
    def extend(self, builder):
        raise framework._exception('AbstractMethodError', 'NotificationCompat.Action.Extender.extend')


Action.Extender = ActionExtender


@java_interface('androidx.core.app.NotificationCompat$Extender')
class Extender(JavaObject):
    def extend(self, builder):
        raise framework._exception('AbstractMethodError', 'NotificationCompat.Extender.extend')


@java_class('androidx.core.app.NotificationCompat$Style')
class Style(framework.Style):
    def build(self):
        return self._builder.build() if self._builder is not None else None

    def _compat_extras(self, notification, name):
        notification.extras.putString(framework.Notification.EXTRA_TEMPLATE, 'android.app.Notification$' + name)
        notification.extras.putString('androidx.core.app.extra.COMPAT_TEMPLATE', 'androidx.core.app.NotificationCompat$' + name)

    def addCompatExtras(self, extras):
        if self._summary_set:
            extras.putCharSequence(framework.Notification.EXTRA_SUMMARY_TEXT, self._summary)
        if self._big_title is not None:
            extras.putCharSequence(framework.Notification.EXTRA_TITLE_BIG, self._big_title)


@java_class('androidx.core.app.NotificationCompat$BigTextStyle')
class BigTextStyle(framework.BigTextStyle, Style):
    def _apply(self, notification):
        framework.BigTextStyle._apply(self, notification)
        self._compat_extras(notification, 'BigTextStyle')


@java_class('androidx.core.app.NotificationCompat$InboxStyle')
class InboxStyle(framework.InboxStyle, Style):
    def _apply(self, notification):
        framework.InboxStyle._apply(self, notification)
        self._compat_extras(notification, 'InboxStyle')


@java_class('androidx.core.app.NotificationCompat$BigPictureStyle')
class BigPictureStyle(framework.BigPictureStyle, Style):
    def _apply(self, notification):
        framework.BigPictureStyle._apply(self, notification)
        self._compat_extras(notification, 'BigPictureStyle')


@java_class('androidx.core.app.NotificationCompat$MessagingStyle$Message')
class Message(framework.Message):
    def __init__(self, text, timestamp, sender):
        framework.Message.__init__(self, text, timestamp, sender.toAndroidPerson() if isinstance(sender, Person) else sender)

    def getPerson(self):
        person = self.getSenderPerson()
        return Person.fromAndroidPerson(person) if person is not None else None


@java_class('androidx.core.app.NotificationCompat$MessagingStyle')
class MessagingStyle(framework.MessagingStyle, Style):
    Message = Message

    def __init__(self, user):
        framework.MessagingStyle.__init__(self, user.toAndroidPerson() if isinstance(user, Person) else user)
        if self._user is None or self._user.getName() is None or not str(self._user.getName()):
            raise framework._exception('IllegalArgumentException', "User's name must not be empty.")

    def addMessage(self, text, timestamp=None, sender=None):
        if timestamp is not None:
            text = Message(text, timestamp, sender)
        if text is not None:
            framework.MessagingStyle.addMessage(self, text)
        return self

    def getUser(self):
        return Person.fromAndroidPerson(self._user)

    def addCompatExtras(self, extras):
        Style.addCompatExtras(self, extras)
        extras.putBundle('android.messagingStyleUser', self.getUser().toBundle())
        extras.putCharSequence('android.hiddenConversationTitle', self._conversation_title)

    @staticmethod
    def extractMessagingStyleFromNotification(notification):
        native = framework._style_from_notification(notification)
        if not isinstance(native, framework.MessagingStyle):
            return None
        result = MessagingStyle(native.getUser())
        for source, destination in ((native._messages, result._messages), (native._historic, result._historic)):
            for item in source:
                message = Message(item.getText(), item.getTimestamp(), item.getSenderPerson())
                message.setData(item.getDataMimeType(), item.getDataUri())
                message.getExtras().putAll(item.getExtras())
                destination.append(message)
        result._conversation_title = native._conversation_title
        result._group_conversation = native._group_conversation
        return result

    def _apply(self, notification):
        if self._group_conversation is None:
            target = self._builder._context.getApplicationInfo().targetSdkVersion if self._builder is not None else 34
            self._group_conversation = target < 28 and self._conversation_title is not None
        framework.MessagingStyle._apply(self, notification)
        self.addCompatExtras(notification.extras)
        self._compat_extras(notification, 'MessagingStyle')


@java_class('androidx.core.app.NotificationCompat$Builder')
class Builder(framework.Builder):
    __java_instance_fields__ = {'mPeople': 'java.util.ArrayList'}

    def __init__(self, context, channelId=None):
        notification = channelId if isinstance(channelId, framework.Notification) else None
        framework.Builder.__init__(self, context, notification.getChannelId() if notification is not None else channelId)
        self._n.extras.putBoolean(framework.Notification.EXTRA_SHOW_WHEN, True)
        if notification is not None:
            recovered = framework.Builder.recoverBuilder(context, notification.clone())
            self.__dict__.update(recovered.__dict__)
            if self._style is not None:
                self._style.setBuilder(self)
        self._silent = False
        self._invisible_actions = []
        self.mPeople = jcollections.ArrayList(self._legacy_people)

    def setSmallIcon(self, icon, level=0):
        return framework.Builder.setSmallIcon(self, icon.toIcon(self._context) if isinstance(icon, IconCompat) else icon, level)

    def setLights(self, argb, onMs, offMs):
        self._n.ledARGB, self._n.ledOnMS, self._n.ledOffMS = argb, onMs, offMs
        framework._flag(self._n, framework.Notification.FLAG_SHOW_LIGHTS, onMs != 0 and offMs != 0)
        return self

    def setSound(self, sound, streamType=framework._UNSET):
        self._n.sound = sound
        attributes = framework.AudioAttributes.Builder().setContentType(framework.AudioAttributes.CONTENT_TYPE_SONIFICATION)
        if streamType is framework._UNSET:
            self._n.audioStreamType = -1
            attributes.setUsage(framework.AudioAttributes.USAGE_NOTIFICATION)
        else:
            self._n.audioStreamType = streamType
            attributes.setLegacyStreamType(streamType)
        self._n.audioAttributes = attributes.build()
        return self

    def clearInvisibleActions(self):
        self._invisible_actions.clear()
        return self

    def clearPeople(self):
        self._people.clear()
        self._legacy_people.clear()
        self.mPeople.clear()
        return self

    def addPerson(self, person):
        if isinstance(person, Person):
            self._people.append(person.toAndroidPerson())
        elif isinstance(person, framework.Person):
            self._people.append(person)
        else:
            self.mPeople.add(person)
        return self

    def setShortcutInfo(self, shortcut):
        if shortcut is not None:
            self.setShortcutId(shortcut.getId())
            if self._n.getLocusId() is None:
                locus = shortcut.getLocusId()
                if locus is None and shortcut.getId() is not None:
                    locus = LocusIdCompat(shortcut.getId())
                self.setLocusId(locus)
            if self._n.extras.getCharSequence(framework.Notification.EXTRA_TITLE) is None:
                self.setContentTitle(shortcut.getShortLabel())
        return self

    def clearActions(self):
        self._actions.clear()
        return self

    def addInvisibleAction(self, icon, title=None, intent=None):
        self._invisible_actions.append(icon if isinstance(icon, framework.Action) else Action(icon, title, intent))
        return self

    def setSilent(self, silent):
        self._silent = bool(silent)
        return self

    def setNotificationSilent(self):
        return self.setSilent(True)

    def getContentView(self):
        return self._n.contentView

    def getBigContentView(self):
        return self._n.bigContentView

    def getHeadsUpContentView(self):
        return self._n.headsUpContentView

    def getColor(self):
        return self._n.color

    def getPriority(self):
        return self._n.priority

    def build(self):
        source = self._n
        self._n = source.clone()
        try:
            self._legacy_people = list(self.mPeople)
            result = framework.Builder.build(self)
            if self._silent:
                result.sound = None
                result.vibrate = None
                result.defaults &= ~(framework.Notification.DEFAULT_SOUND | framework.Notification.DEFAULT_VIBRATE)
                result.extras.putBoolean('onegram.notification.silent', True)
            if self._invisible_actions:
                extensions = Bundle()
                invisible = Bundle()
                for index, action in enumerate(self._invisible_actions):
                    bundle = Bundle()
                    bundle.putInt('icon', action.icon)
                    bundle.putCharSequence('title', action.title)
                    bundle.putParcelable('actionIntent', action.actionIntent)
                    bundle.putBundle('extras', action.getExtras())
                    invisible.putBundle(str(index), bundle)
                extensions.putBundle('invisible_actions', invisible)
                result.extras.putBundle('android.car.EXTENSIONS', extensions)
            return result
        finally:
            self._n = source


@java_class('androidx.core.app.NotificationCompat')
class NotificationCompat(JavaObject):
    Extender = Extender
    EXTRA_CALL_PERSON_COMPAT = 'android.callPersonCompat'
    EXTRA_HIDDEN_CONVERSATION_TITLE = 'android.hiddenConversationTitle'
    EXTRA_MESSAGING_STYLE_USER = 'android.messagingStyleUser'
    EXTRA_VERIFICATION_ICON_COMPAT = 'android.verificationIconCompat'
    GROUP_KEY_SILENT = 'silent'

    @staticmethod
    def getAutoCancel(notification):
        return bool(notification.flags & framework.Notification.FLAG_AUTO_CANCEL)

    @staticmethod
    def getPeople(notification):
        people = notification.extras.getParcelableArrayList(framework.Notification.EXTRA_PEOPLE_LIST)
        result = [Person.fromAndroidPerson(person) for person in people or ()]
        for uri in notification.extras.getStringArray(framework.Notification.EXTRA_PEOPLE) or ():
            result.append(Person.Builder().setUri(uri).build())
        return jcollections.ArrayList(result)

    @staticmethod
    def reduceLargeIconSize(context, icon):
        return icon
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
    Builder = Builder
    Action = Action
    Style = Style
    BigTextStyle = BigTextStyle
    InboxStyle = InboxStyle
    BigPictureStyle = BigPictureStyle
    MessagingStyle = MessagingStyle
    EXTRA_USE_SIDE_CHANNEL = 'android.support.useSideChannel'
    EXTRA_COMPAT_TEMPLATE = 'androidx.core.app.extra.COMPAT_TEMPLATE'

    @staticmethod
    def getExtras(notification):
        return notification.extras

    @staticmethod
    def getActionCount(notification):
        return len(notification.actions or ())

    @staticmethod
    def getAction(notification, index):
        if notification.actions is None:
            return None
        source = notification.actions[index]
        return ActionBuilder(source).build()

    @staticmethod
    def getInvisibleActions(notification):
        result = []
        extensions = notification.extras.getBundle('android.car.EXTENSIONS')
        invisible = extensions.getBundle('invisible_actions') if extensions is not None else None
        if invisible is not None:
            for index in range(invisible.size()):
                bundle = invisible.getBundle(str(index))
                action = Action(bundle.getInt('icon'), bundle.getCharSequence('title'), bundle.getParcelable('actionIntent'))
                action._extras = bundle.getBundle('extras') or Bundle()
                result.append(action)
        return jcollections.ArrayList(result)

    @staticmethod
    def getLocalOnly(notification):
        return bool(notification.flags & framework.Notification.FLAG_LOCAL_ONLY)

    @staticmethod
    def isGroupSummary(notification):
        return bool(notification.flags & framework.Notification.FLAG_GROUP_SUMMARY)

    @staticmethod
    def getOngoing(notification):
        return bool(notification.flags & framework.Notification.FLAG_ONGOING_EVENT)

    @staticmethod
    def getOnlyAlertOnce(notification):
        return bool(notification.flags & framework.Notification.FLAG_ONLY_ALERT_ONCE)

    @staticmethod
    def isSilent(notification):
        return notification.extras.getBoolean('onegram.notification.silent', False)

    @staticmethod
    def getContentTitle(notification):
        return notification.extras.getCharSequence(framework.Notification.EXTRA_TITLE)

    @staticmethod
    def getContentText(notification):
        return notification.extras.getCharSequence(framework.Notification.EXTRA_TEXT)

    @staticmethod
    def getContentInfo(notification):
        return notification.extras.getCharSequence(framework.Notification.EXTRA_INFO_TEXT)

    @staticmethod
    def getSubText(notification):
        return notification.extras.getCharSequence(framework.Notification.EXTRA_SUB_TEXT)

    @staticmethod
    def getShowWhen(notification):
        return notification.extras.getBoolean(framework.Notification.EXTRA_SHOW_WHEN)

    @staticmethod
    def getUsesChronometer(notification):
        return notification.extras.getBoolean(framework.Notification.EXTRA_SHOW_CHRONOMETER)

    @staticmethod
    def getProgress(notification):
        return notification.extras.getInt(framework.Notification.EXTRA_PROGRESS)

    @staticmethod
    def getProgressMax(notification):
        return notification.extras.getInt(framework.Notification.EXTRA_PROGRESS_MAX)

    @staticmethod
    def getProgressIndeterminate(notification):
        return notification.extras.getBoolean(framework.Notification.EXTRA_PROGRESS_INDETERMINATE)

    @staticmethod
    def getChannelId(notification):
        return notification.getChannelId()

    @staticmethod
    def getGroup(notification):
        return notification.getGroup()

    @staticmethod
    def getSortKey(notification):
        return notification.getSortKey()

    @staticmethod
    def getGroupAlertBehavior(notification):
        return notification.getGroupAlertBehavior()

    @staticmethod
    def getBadgeIconType(notification):
        return notification.getBadgeIconType()

    @staticmethod
    def getShortcutId(notification):
        return notification.getShortcutId()

    @staticmethod
    def getSettingsText(notification):
        return notification.getSettingsText()

    @staticmethod
    def getTimeoutAfter(notification):
        return notification.getTimeoutAfter()

    @staticmethod
    def getBubbleMetadata(notification):
        return notification.getBubbleMetadata()

    @staticmethod
    def getLocusId(notification):
        return notification.getLocusId()

    @staticmethod
    def getAllowSystemGeneratedContextualActions(notification):
        return notification.getAllowSystemGeneratedContextualActions()

    @staticmethod
    def getSmallIcon(notification):
        return notification.getSmallIcon()

    @staticmethod
    def getLargeIcon(notification):
        return notification.getLargeIcon()

    @staticmethod
    def getCategory(notification):
        return notification.category

    @staticmethod
    def getColor(notification):
        return notification.color

    @staticmethod
    def getPriority(notification):
        return notification.priority

    @staticmethod
    def getVisibility(notification):
        return notification.visibility

    @staticmethod
    def getNumber(notification):
        return notification.number

    @staticmethod
    def getContentIntent(notification):
        return notification.contentIntent

    @staticmethod
    def getPublicVersion(notification):
        return notification.publicVersion


@java_class('androidx.core.app.NotificationChannelCompat')
class NotificationChannelCompat(JavaObject):
    DEFAULT_CHANNEL_ID = framework.NotificationChannel.DEFAULT_CHANNEL_ID

    def __init__(self, channel):
        self._channel = channel._copy()

    def toBuilder(self):
        result = NotificationChannelCompat.Builder(self.getId(), self.getImportance())
        result._channel = self._channel._copy()
        return result

    def _native(self):
        return self._channel._copy()

    @java_class('androidx.core.app.NotificationChannelCompat$Builder')
    class Builder(JavaObject):
        def __init__(self, channelId, importance):
            self._channel = framework.NotificationChannel(framework._require(channelId), None, importance)

        def setName(self, name):
            self._channel.setName(name)
            return self

        def setDescription(self, description):
            self._channel.setDescription(description)
            return self

        def setGroup(self, groupId):
            self._channel.setGroup(groupId)
            return self

        def setImportance(self, importance):
            self._channel.setImportance(importance)
            return self

        def setShowBadge(self, show):
            self._channel.setShowBadge(show)
            return self

        def setSound(self, sound, audioAttributes):
            self._channel.setSound(sound, audioAttributes)
            return self

        def setLightsEnabled(self, enabled):
            self._channel.enableLights(enabled)
            return self

        def setLightColor(self, color):
            self._channel.setLightColor(color)
            return self

        def setVibrationEnabled(self, enabled):
            self._channel.enableVibration(enabled)
            return self

        def setVibrationPattern(self, pattern):
            self._channel.setVibrationPattern(pattern)
            return self

        def setConversationId(self, parentChannelId, conversationId):
            self._channel.setConversationId(parentChannelId, conversationId)
            return self

        def build(self):
            return NotificationChannelCompat(self._channel)

    def getId(self):
        return self._channel.getId()

    def getName(self):
        return self._channel.getName()

    def getDescription(self):
        return self._channel.getDescription()

    def getGroup(self):
        return self._channel.getGroup()

    def getImportance(self):
        return self._channel.getImportance()

    def getSound(self):
        return self._channel.getSound()

    def getAudioAttributes(self):
        return self._channel.getAudioAttributes()

    def getLightColor(self):
        return self._channel.getLightColor()

    def getVibrationPattern(self):
        return self._channel.getVibrationPattern()

    def getParentChannelId(self):
        return self._channel.getParentChannelId()

    def getConversationId(self):
        return self._channel.getConversationId()

    def getLockscreenVisibility(self):
        return self._channel.getLockscreenVisibility()

    def canShowBadge(self):
        return self._channel.canShowBadge()

    def shouldShowLights(self):
        return self._channel.shouldShowLights()

    def shouldVibrate(self):
        return self._channel.shouldVibrate()

    def canBypassDnd(self):
        return self._channel.canBypassDnd()

    def canBubble(self):
        return self._channel.canBubble()

    def isImportantConversation(self):
        return self._channel.isImportantConversation()


@java_class('androidx.core.app.NotificationManagerCompat')
class NotificationManagerCompat(JavaObject):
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
    ACTION_BIND_SIDE_CHANNEL = 'android.support.BIND_NOTIFICATION_SIDE_CHANNEL'
    EXTRA_USE_SIDE_CHANNEL = 'android.support.useSideChannel'

    def __init__(self, context):
        self._manager = framework.manager_for_context(context)

    @staticmethod
    @jvm.java_name('from')
    def from_(context):
        return NotificationManagerCompat(context)

    def notify(self, *arguments):
        if len(arguments) == 1:
            for item in arguments[0]:
                self._manager.notify(item.tag, item.id, item.notification)
            return
        self._manager.notify(*arguments)

    def cancel(self, *arguments):
        self._manager.cancel(*arguments)

    def cancelAll(self):
        self._manager.cancelAll()

    def areNotificationsEnabled(self):
        return self._manager.areNotificationsEnabled()

    def getImportance(self):
        return self._manager.getImportance()

    def canUseFullScreenIntent(self):
        return self._manager.canUseFullScreenIntent()

    def getCurrentInterruptionFilter(self):
        return self._manager.getCurrentInterruptionFilter()

    def createNotificationChannel(self, channel):
        self._manager.createNotificationChannel(channel._native() if isinstance(channel, NotificationChannelCompat) else channel)

    def createNotificationChannels(self, channels):
        for channel in channels:
            self.createNotificationChannel(channel)

    def createNotificationChannelsCompat(self, channels):
        self.createNotificationChannels(channels)

    def createNotificationChannelGroup(self, group):
        self._manager.createNotificationChannelGroup(group._native() if isinstance(group, NotificationChannelGroupCompat) else group)

    def createNotificationChannelGroups(self, groups):
        for group in groups:
            self.createNotificationChannelGroup(group)

    def createNotificationChannelGroupsCompat(self, groups):
        self.createNotificationChannelGroups(groups)

    def getNotificationChannel(self, channelId, conversationId=None):
        return self._manager.getNotificationChannel(channelId, conversationId)

    def getNotificationChannelCompat(self, channelId, conversationId=None):
        channel = self.getNotificationChannel(channelId, conversationId)
        return NotificationChannelCompat(channel) if channel is not None else None

    def getNotificationChannels(self):
        return self._manager.getNotificationChannels()

    def getNotificationChannelsCompat(self):
        return jcollections.ArrayList([NotificationChannelCompat(channel) for channel in self.getNotificationChannels()])

    def getNotificationChannelGroup(self, groupId):
        return self._manager.getNotificationChannelGroup(groupId)

    def getNotificationChannelGroupCompat(self, groupId):
        group = self.getNotificationChannelGroup(groupId)
        return NotificationChannelGroupCompat(group) if group is not None else None

    def getNotificationChannelGroups(self):
        return self._manager.getNotificationChannelGroups()

    def getNotificationChannelGroupsCompat(self):
        return jcollections.ArrayList([NotificationChannelGroupCompat(group) for group in self.getNotificationChannelGroups()])

    def deleteNotificationChannel(self, channelId):
        self._manager.deleteNotificationChannel(channelId)

    def deleteNotificationChannelGroup(self, groupId):
        self._manager.deleteNotificationChannelGroup(groupId)

    def deleteUnlistedNotificationChannels(self, channelIds):
        keep = set(channelIds)
        for channel in self.getNotificationChannels():
            if channel.getId() not in keep and channel.getParentChannelId() not in keep:
                self.deleteNotificationChannel(channel.getId())

    def getActiveNotifications(self):
        return jcollections.ArrayList(self._manager.getActiveNotifications())

    @staticmethod
    def getEnabledListenerPackages(context):
        return jcollections.HashSet()

    @java_class('androidx.core.app.NotificationManagerCompat$NotificationWithIdAndTag')
    class NotificationWithIdAndTag(JavaObject):
        def __init__(self, *arguments):
            if len(arguments) == 2:
                self.tag = None
                self.id, self.notification = arguments
            elif len(arguments) == 3:
                self.tag, self.id, self.notification = arguments
            else:
                raise TypeError('NotificationWithIdAndTag expects id, notification or tag, id, notification')


@java_class('androidx.core.app.NotificationChannelGroupCompat')
class NotificationChannelGroupCompat(JavaObject):
    def __init__(self, group):
        self._group = group.clone()

    def _native(self):
        return self._group.clone()

    def getId(self):
        return self._group.getId()

    def getName(self):
        return self._group.getName()

    def getDescription(self):
        return self._group.getDescription()

    def isBlocked(self):
        return self._group.isBlocked()

    def getChannels(self):
        return jcollections.ArrayList([NotificationChannelCompat(channel) for channel in self._group.getChannels()])

    def toBuilder(self):
        return self.Builder(self.getId()).setName(self.getName()).setDescription(self.getDescription())

    @java_class('androidx.core.app.NotificationChannelGroupCompat$Builder')
    class Builder(JavaObject):
        def __init__(self, groupId):
            self._group = framework.NotificationChannelGroup(framework._require(groupId), None)

        def setName(self, name):
            self._group._name = name
            return self

        def setDescription(self, description):
            self._group.setDescription(description)
            return self

        def build(self):
            return NotificationChannelGroupCompat(self._group)
