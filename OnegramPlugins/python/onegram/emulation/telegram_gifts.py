import itertools
import threading
from collections import OrderedDict

from onegram import lifecycle, objc, scope, sink, ui_bridge
from onegram.emulation import telegram_core
from onegram.emulation.android_app import _call
from onegram.emulation.android_widget import LinearLayout, TextView
from onegram.emulation.java_lang import IllegalArgumentException, UnsupportedOperationException
from onegram.emulation.telegram_bottomsheet import BottomSheet
from onegram.emulation.telegram_stars import StarsController
from onegram.emulation.telegram_table_view import TableView
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class, signature, variants

_MAX_ACTIONS = 128
_lock = threading.RLock()
_identifiers = itertools.count(1)
_actions = OrderedDict()


def _types():
    from onegram import tl
    return tl.containers()['TL_stars']


def _peer(dialog_id):
    from onegram.emulation.telegram_messages import MessagesController
    return MessagesController.getInstance(telegram_core.selected_account()).getPeer(int(dialog_id)) if dialog_id else None


def _name(dialog_id):
    from onegram.emulation.telegram_messages import DialogObject, MessagesController
    return DialogObject.getDialogTitle(MessagesController.getInstance(telegram_core.selected_account()).getUserOrChat(int(dialog_id)))


def _dialog(payload, name):
    peer = int(payload.get(name) or 0)
    return telegram_core.dialog_id_for_peer(peer) if peer else 0


def _register(action, token):
    with _lock:
        identifier = next(_identifiers)
        _actions[identifier] = action, token
        while len(_actions) > _MAX_ACTIONS:
            _actions.popitem(last=False)
    return identifier


def _row(title, text, button=None, action=None, token=None):
    row = {'title': title, 'text': text}
    if action is not None:
        row['button'] = button or text
        row['id'] = _register(action, token)
    return row


class _InfoLayout(LinearLayout):
    _changed = None

    def onViewAdded(self, child):
        LinearLayout.onViewAdded(self, child)
        if self._changed is not None:
            self._changed()

    def onViewRemoved(self, child):
        LinearLayout.onViewRemoved(self, child)
        if self._changed is not None:
            self._changed()


@java_class('org.telegram.ui.Stars.StarGiftSheet')
class StarGiftSheet(BottomSheet):
    __java_instance_fields__ = {
        'currentAccount': 'int',
        'dialogId': 'long',
        'savedStarGift': 'org.telegram.tgnet.tl.TL_stars$SavedStarGift',
        'giftsList': 'org.telegram.ui.Stars.StarsController$IGiftsList',
        'slugStarGift': 'org.telegram.tgnet.tl.TL_stars$TL_starGiftUnique',
        'tableView': 'org.telegram.ui.Components.TableView',
        'infoLayout': 'android.widget.LinearLayout',
        'onGiftUpdatedListener': 'java.lang.Runnable',
    }

    def __init__(self, context, current_account, dialog_id, resources_provider=None, *arguments):
        BottomSheet.__init__(self, context, False, resources_provider)
        self.currentAccount = int(current_account)
        self.dialogId = int(dialog_id)
        self.savedStarGift = None
        self.giftsList = None
        self.slugStarGift = None
        self.onGiftUpdatedListener = None
        self._native_token = None
        self.tableView = TableView(context, resources_provider)
        self.infoLayout = _InfoLayout(context)
        self.infoLayout.setOrientation(LinearLayout.VERTICAL)
        self.infoLayout.addView(self.tableView, LinearLayout.LayoutParams(-1, -2))
        self.setCustomView(self.infoLayout)
        self.infoLayout._changed = self.tableView._changed = self._publish

    @signature('org.telegram.tgnet.tl.TL_stars$SavedStarGift', 'org.telegram.ui.Stars.StarsController$IGiftsList', returns='org.telegram.ui.Stars.StarGiftSheet')
    def _set_saved(self, gift, gifts):
        self.savedStarGift = gift
        self.giftsList = gifts
        self.slugStarGift = None
        return self

    @signature('org.telegram.tgnet.tl.TL_stars$TL_starGiftUnique', 'boolean', returns='org.telegram.ui.Stars.StarGiftSheet')
    def _set_unique(self, gift, refunded):
        self.savedStarGift = None
        self.giftsList = None
        self.slugStarGift = gift
        return self

    set = variants(_set_saved, _set_unique)

    def getDialogId(self):
        return self.dialogId

    def getCurrentAccount(self):
        return self.currentAccount

    def getGift(self):
        return self.savedStarGift.gift if self.savedStarGift is not None else self.slugStarGift

    def getUniqueGift(self):
        gift = self.getGift()
        return gift if isinstance(gift, _types()['TL_starGiftUnique']) else None

    def getInputStarGift(self):
        gift = self.savedStarGift
        if gift is None:
            return None
        if gift.saved_id and self.dialogId < 0:
            from onegram.emulation.telegram_messages import MessagesController
            result = _types()['TL_inputSavedStarGiftChat']()
            result.peer = MessagesController.getInstance(self.currentAccount).getInputPeer(self.dialogId)
            result.saved_id = gift.saved_id
            return result
        if gift.msg_id:
            result = _types()['TL_inputSavedStarGiftUser']()
            result.msg_id = gift.msg_id
            return result
        return None

    def setOnGiftUpdatedListener(self, listener):
        self.onGiftUpdatedListener = listener
        return self

    def native_rows(self):
        rows = [_row(*entry) for entry in self.tableView.entries()]
        for index in range(self.infoLayout.getChildCount()):
            child = self.infoLayout.getChildAt(index)
            if isinstance(child, TextView):
                action = child.performClick if child.hasOnClickListeners() else None
                rows.append(_row('', str(child.getText()), None, action))
        return rows

    def _publish(self):
        token = self._native_token
        if token is None:
            return
        port = ui_bridge.port()
        port.post_to_main(lambda: port.update_gift_sheet(token, self.native_rows()))

    def dismiss(self, *arguments):
        token = self._native_token
        if token is None:
            BottomSheet.dismiss(self, *arguments)
            return
        port = ui_bridge.port()
        port.post_to_main(lambda: port.dismiss_gift_sheet(token))


@java_class('org.telegram.ui.Gifts.SendGiftSheet')
class SendGiftSheet(BottomSheet):
    __java_instance_fields__ = {
        'currentAccount': 'int',
        'dialogId': 'long',
        'starGift': 'org.telegram.tgnet.tl.TL_stars$StarGift',
        'name': 'java.lang.String',
        'closeParentSheet': 'java.lang.Runnable',
    }

    def __init__(self, context, current_account, gift, dialog_id, close_parent=None, *arguments):
        BottomSheet.__init__(self, context, True)
        self.currentAccount = int(current_account)
        self.dialogId = int(dialog_id)
        self.starGift = gift
        self.name = _name(self.dialogId)
        self.closeParentSheet = close_parent

    @signature('java.util.ArrayList', 'org.telegram.ui.Components.UniversalAdapter', returns='void')
    def fillItems(self, items, adapter):
        return None


def _regular_gift(payload):
    gift = _types()['TL_starGift']()
    gift.id = int(payload['giftId'])
    gift.title = payload.get('title') or None
    gift.stars = int(payload.get('stars') or 0)
    gift.convert_stars = int(payload.get('convertStars') or 0)
    gift.availability_remains = int(payload.get('availabilityRemains') or 0)
    gift.availability_total = int(payload.get('availabilityTotal') or 0)
    gift.limited = gift.availability_total > 0
    return gift


def _unique_gift(payload):
    gift = _types()['TL_starGiftUnique']()
    gift.id = int(payload.get('uniqueGiftId') or 0)
    gift.gift_id = int(payload['giftId'])
    gift.title = payload.get('title') or ''
    gift.slug = payload.get('slug') or ''
    gift.num = int(payload.get('number') or 0)
    gift.owner_id = _peer(_dialog(payload, 'giftOwnerPeerId'))
    return gift


def _saved_gift(payload):
    saved = _types()['TL_savedStarGift']()
    saved.gift = _unique_gift(payload) if payload.get('unique') else _regular_gift(payload)
    saved.from_id = _peer(_dialog(payload, 'fromPeerId'))
    saved.date = int(payload.get('date') or 0)
    saved.msg_id = int(payload.get('messageId') or 0)
    saved.saved_id = int(payload.get('savedId') or 0)
    saved.unsaved = bool(payload.get('unsaved'))
    saved.name_hidden = bool(payload.get('nameHidden'))
    saved.convert_stars = int(payload.get('convertStars') or 0)
    return saved


def _sending_rows(payload):
    from onegram import method_bridges
    from onegram.emulation.exteragram import UniversalAdapter
    from onegram.emulation.telegram_ui import launch_activity
    sheet = SendGiftSheet(launch_activity(), telegram_core.selected_account(), _regular_gift(payload), _dialog(payload, 'ownerPeerId'))
    items = ArrayList()
    method_bridges.intercept(SendGiftSheet, 'fillItems', sheet, (items, None))
    rows = []
    for item in items.toArray():
        view = getattr(item, 'view', None)
        if isinstance(view, TableView):
            rows.extend(_row(*entry) for entry in view.entries())
        elif isinstance(view, TextView):
            rows.append(_row('', str(view.getText()), None, view.performClick if view.hasOnClickListeners() else None))
        elif getattr(item, 'text', None):
            listener = getattr(item, 'clickCallback', None)
            rows.append(_row('', str(item.text), None, (lambda callback=listener: _call(callback, 'onClick', None)) if listener is not None else None))
    return rows


def native_rows(payload):
    from onegram import method_bridges
    from onegram.emulation.telegram_ui import launch_activity
    if payload.get('sending'):
        rows = _sending_rows(payload)
        return {'rows': rows} if rows else None
    sheet = StarGiftSheet(launch_activity(), telegram_core.selected_account(), _dialog(payload, 'ownerPeerId'))
    if payload.get('ownerPeerId'):
        arguments = (_saved_gift(payload), None)
        sheet._set_saved(*arguments)
    elif payload.get('unique'):
        arguments = (_unique_gift(payload), False)
        sheet._set_unique(*arguments)
    else:
        arguments = (_saved_gift(payload), None)
        sheet._set_saved(*arguments)
    method_bridges.intercept(StarGiftSheet, 'set', sheet, arguments, True)
    sheet._native_token = str(payload['token'])
    rows = sheet.native_rows()
    return {'rows': rows} if rows else None


def native_row_pressed(identifier):
    with _lock:
        entry = _actions.get(identifier)
    if entry is None:
        return
    action, token = entry
    if not lifecycle.active(token):
        return
    try:
        with scope.plugin(lifecycle.owner(token)):
            _call(action, 'run')
    except Exception:
        sink.report_exception('gift row action')


@java_class('org.telegram.ui.Gifts.GiftSheet')
class GiftSheet(JavaObject):
    def __init__(self, activity, account, user_id, *arguments):
        self._account = int(account)
        self._user_id = int(user_id)
        if self._user_id <= 0:
            raise IllegalArgumentException('GiftSheet requires a valid recipient user ID')

    def show(self):
        from onegram.emulation.telegram_core import peer_id_for_dialog
        from onegram.emulation.telegram_messenger import UserConfig
        from onegram.native import native_views, uikit
        if not native_views.available():
            raise UnsupportedOperationException('GiftSheet requires the native Onegram gift catalog')
        if self._account != int(UserConfig.selectedAccount):
            raise UnsupportedOperationException('GiftSheet cannot open a gift catalog for a nonselected account')
        peer_id = peer_id_for_dialog(self._user_id)
        if not peer_id:
            raise IllegalArgumentException('GiftSheet recipient is unavailable')

        def present():
            controller = uikit.top_view_controller()
            if controller is not None:
                objc.ObjCClass('TGStarGiftCatalogController').send('presentForPeerId:fromController:', peer_id, controller)

        objc.run_on_main(present)
        return self


ui_bridge.register_interest_members(StarGiftSheet, ('set',), ui_bridge.INTEREST_GIFT_SHEETS)
ui_bridge.register_interest_members(SendGiftSheet, ('fillItems',), ui_bridge.INTEREST_GIFT_SHEETS)
