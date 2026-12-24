import threading

from onegram import scope
from onegram.emulation.android_widget import FrameLayout
from onegram.emulation.exteragram_settings import _settings
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, JavaType, java_class, java_interface, java_name, signature


class _PillStackType(JavaType):
    def __getattribute__(cls, name):
        if name == 'activePills':
            with type.__getattribute__(cls, '_lock'):
                active = type.__getattribute__(cls, '_active')
                filename = _settings().path
                if active is None or type.__getattribute__(cls, '_active_path') != filename:
                    active = ArrayList(_settings().get('activePills', []))
                    type.__setattr__(cls, '_active', active)
                    type.__setattr__(cls, '_active_path', filename)
                return active
        return super().__getattribute__(name)


@java_class('com.exteragram.messenger.pillstack.core.PillStackConfig')
class PillStackConfig(JavaObject, metaclass=_PillStackType):
    _active = None
    _active_path = None
    _lock = threading.RLock()
    _pending = set()

    @staticmethod
    def savePillsLayout():
        _settings().set('activePills', [int(value) for value in PillStackConfig.activePills])

    @staticmethod
    def notifySettingsChanged():
        from onegram.emulation.telegram_messenger import NotificationCenter
        center = NotificationCenter.getGlobalInstance()
        center.postNotificationName(NotificationCenter.pillStackSettingsChanged, *list(PillStackConfig._pending))

    @staticmethod
    def shouldUpdatePill(arguments, identifier):
        values = list(arguments or ())
        return not values or int(identifier) in (int(value) for value in values)

    @staticmethod
    def checkAndClearPendingUpdate(identifier):
        with PillStackConfig._lock:
            key = int(identifier)
            pending = key in PillStackConfig._pending
            PillStackConfig._pending.discard(key)
            return pending


@java_interface('com.exteragram.messenger.pillstack.core.PillRegistry$PillCreator')
class PillCreator(JavaObject):
    def create(self, context, resources_provider):
        raise NotImplementedError


@java_class('com.exteragram.messenger.pillstack.core.PillRegistry$PillInfo')
class PillInfo(JavaObject):
    __java_instance_fields__ = {
        'id': 'int', 'name': 'java.lang.CharSequence', 'iconRes': 'int',
        'iconColorTop': 'int', 'iconColorBottom': 'int',
        'creator': 'com.exteragram.messenger.pillstack.core.PillRegistry$PillCreator'}

    def __init__(self, identifier, name, icon, top_color, bottom_color, creator):
        self.id = int(identifier)
        self.name = str(name)
        self.iconRes = int(icon)
        self.iconColorTop = int(top_color)
        self.iconColorBottom = int(bottom_color)
        self.creator = creator

    @java_name('id')
    @signature(returns='int')
    def getId(self):
        return self.id

    @java_name('name')
    @signature(returns='java.lang.CharSequence')
    def getName(self):
        return self.name

    @java_name('iconRes')
    @signature(returns='int')
    def getIconRes(self):
        return self.iconRes

    @java_name('iconColorTop')
    @signature(returns='int')
    def getIconColorTop(self):
        return self.iconColorTop

    @java_name('iconColorBottom')
    @signature(returns='int')
    def getIconColorBottom(self):
        return self.iconColorBottom

    @java_name('creator')
    @signature(returns='com.exteragram.messenger.pillstack.core.PillRegistry$PillCreator')
    def getCreator(self):
        return self.creator


@java_class('com.exteragram.messenger.pillstack.core.PillRegistry')
class PillRegistry(JavaObject):
    PillInfo = PillInfo
    PillCreator = PillCreator
    _lock = threading.RLock()
    _pills = {}
    _transaction_depth = 0
    _dirty = False

    @staticmethod
    @signature(returns='void')
    def beginTransaction():
        with PillRegistry._lock:
            PillRegistry._transaction_depth += 1

    @staticmethod
    @signature(returns='void')
    def endTransaction():
        with PillRegistry._lock:
            if PillRegistry._transaction_depth:
                PillRegistry._transaction_depth -= 1
            changed = not PillRegistry._transaction_depth and PillRegistry._dirty
            if changed:
                PillRegistry._dirty = False
        if changed:
            PillStackConfig.notifySettingsChanged()

    @staticmethod
    def _changed():
        with PillRegistry._lock:
            if PillRegistry._transaction_depth:
                PillRegistry._dirty = True
                return
        PillStackConfig.notifySettingsChanged()

    @staticmethod
    def register(info):
        if info is None:
            return False
        if not isinstance(info, PillInfo):
            raise TypeError('PillRegistry requires a PillInfo')
        with PillRegistry._lock:
            PillRegistry._pills[info.id] = info
        record = scope.current_plugin()
        if record is not None:
            record.add_cleanup(lambda: PillRegistry.unregister(info.id))
        PillRegistry._changed()
        return True

    @staticmethod
    def unregister(identifier):
        key = int(identifier)
        with PillRegistry._lock:
            previous = PillRegistry._pills.pop(key, None)
        if key in PillStackConfig.activePills:
            PillStackConfig.activePills.remove(PillStackConfig.activePills.index(key))
            PillStackConfig.savePillsLayout()
        if previous is not None:
            PillRegistry._changed()
        return previous is not None

    @staticmethod
    def activatePill(identifier):
        key = int(identifier)
        with PillRegistry._lock:
            if key not in PillRegistry._pills:
                return False
        if key not in PillStackConfig.activePills:
            PillStackConfig.activePills.add(key)
            PillStackConfig.savePillsLayout()
        PillStackConfig._pending.add(key)
        PillStackConfig.notifySettingsChanged()
        return True

    @staticmethod
    def deactivatePill(identifier):
        key = int(identifier)
        if key in PillStackConfig.activePills:
            PillStackConfig.activePills.remove(PillStackConfig.activePills.index(key))
            PillStackConfig.savePillsLayout()
        PillStackConfig._pending.add(key)
        PillStackConfig.notifySettingsChanged()

    @staticmethod
    def getPill(identifier):
        with PillRegistry._lock:
            return PillRegistry._pills.get(int(identifier))

    getPillInfo = getPill

    @staticmethod
    def isRegistered(identifier):
        with PillRegistry._lock:
            return int(identifier) in PillRegistry._pills

    @staticmethod
    def getRegisteredPills():
        with PillRegistry._lock:
            return ArrayList(PillRegistry._pills.values())

    @staticmethod
    def getRegisteredIds():
        with PillRegistry._lock:
            return ArrayList(PillRegistry._pills.keys())

    @staticmethod
    def createPill(identifier, context, resources_provider):
        info = PillRegistry.getPillInfo(identifier)
        if info is None:
            return None
        try:
            return info.creator.create(context, resources_provider)
        except Exception:
            from onegram import sink
            sink.report_exception('PillRegistry.createPill')
            return None

    @staticmethod
    def getAllPills():
        with PillRegistry._lock:
            return ArrayList(PillRegistry._pills.values())


@java_class('com.exteragram.messenger.pillstack.ui.pills.BasePill')
class BasePill(FrameLayout):
    def __init__(self, context=None, resources_provider=None):
        FrameLayout.__init__(self, context)
        self.resourcesProvider = resources_provider
        self.refresh_interval = 0
        self.pill_id = -1
        self.loading = False
        self._loading_target = None

    def getRefreshInterval(self):
        return self.refresh_interval

    def getPillId(self):
        return self.pill_id

    def setLoadingTargetView(self, view):
        self._loading_target = view

    def updateLoadingColors(self):
        self.invalidate()

    def animateSizeChange(self):
        self.requestLayout()

    def onUpdateData(self, force):
        raise NotImplementedError


@java_class('com.exteragram.messenger.pillstack.ui.pills.weather.WeatherPill')
class WeatherPill(BasePill):
    def __init__(self, context=None, resources_provider=None):
        BasePill.__init__(self, context, resources_provider)

    def onUpdateData(self, force):
        raise RuntimeError('The Android weather pill data source is unavailable on iOS')
