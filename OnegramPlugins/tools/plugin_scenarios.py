import time

from onegram import accounts, runtime, ui_bridge
from onegram.async_ui import AsyncDecisionQueue, AsyncUIQueue
from onegram.native import native_views
from support import ScenarioController, ScenarioPort


def _messages():
    from org.telegram.tgnet import TLRPC
    from onegram.emulation.telegram_messages import MessagesController
    controller = MessagesController.getInstance(0)
    for identifier, name in ((1, 'My Account'), (2, 'Alice Example')):
        user = TLRPC.TL_user()
        user.id = identifier
        user.first_name, user.last_name = name.split(' ', 1)
        user.username = 'onegram_test_%d' % identifier
        user.phone = '100000000%d' % identifier
        user.self = identifier == 1
        user.bot = False
        user.premium = False
        user.deleted = False
        user.status = TLRPC.TL_userStatusOnline(expires=int(time.time()) + 300)
        user.photo = TLRPC.TL_userProfilePhotoEmpty()
        controller.putUser(user)
        full = TLRPC.TL_userFull()
        full.id = identifier
        full.about = 'Example profile for %s' % name
        controller.putUserFull(full)
    entries = []
    for index in range(20):
        if index % 7 == 6:
            message = TLRPC.TL_messageService()
            message.action = TLRPC.TL_messageActionPinMessage()
        else:
            message = TLRPC.TL_message()
            message.message = 'Scenario message %d from Alice' % (index + 1)
            message.media = TLRPC.TL_messageMediaEmpty()
            if index % 7 == 1:
                message.media = TLRPC.TL_messageMediaPhoto(photo=TLRPC.TL_photoEmpty())
            elif index % 7 == 2:
                message.media = TLRPC.TL_messageMediaDocument(document=TLRPC.TL_documentEmpty())
            elif index % 7 == 3:
                message.reply_to = TLRPC.TL_messageReplyHeader(reply_to_msg_id=index)
            elif index % 7 == 4:
                message.fwd_from = TLRPC.TL_messageFwdHeader(from_id=TLRPC.TL_peerUser(user_id=1), date=int(time.time()) - 60)
        message.id = index + 1
        message.dialog_id = 2
        message.peer_id = TLRPC.TL_peerUser(user_id=2)
        message.from_id = TLRPC.TL_peerUser(user_id=1 if index % 3 == 0 else 2)
        message.out = index % 3 == 0
        message.date = int(time.time()) - 20 * 60 + index * 60
        message.send_state = 0
        entries.append(message)
    return entries


def run(step):
    from onegram.emulation.telegram_profile_cells import DialogCell
    from onegram.emulation.telegram_core import application_context
    messages = _messages()
    port = ScenarioPort(messages)
    previous = ui_bridge.port()
    original_client_id = accounts.client_user_id
    accounts.client_user_id = lambda account: 1
    ui_bridge.install_port(port)
    ui_bridge.demand(ui_bridge.INTEREST_CONVERSATION | ui_bridge.INTEREST_MESSAGE_CELLS |
                     ui_bridge.INTEREST_PROFILE | ui_bridge.INTEREST_SETTINGS | ui_bridge.INTEREST_BROWSER)
    native_views.pump(0.05)
    def handle(kind, payload):
        if kind == 'send_message':
            return runtime.dispatcher().send_message(0, payload)
        return ui_bridge.dispatch(kind, payload)
    queue = AsyncUIQueue(handle, lambda callback: native_views.post(callback, system=True), port.apply_cell_state)
    decisions = AsyncDecisionQueue(queue, lambda callback: native_views.post(callback, system=True))
    def settle(timeout=5.0, condition=None):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            native_views.pump(0.01)
            if queue.pending() == 0 and (condition is None or condition()):
                native_views.pump(0.01)
                return
        raise TimeoutError('Asynchronous UI event did not complete')
    def event(kind, payload):
        queue.event(kind, payload)
        settle()
    try:
        def screen(kind, controller):
            data = {'controller': controller, 'viewport': (320, 568), 'peerId': 2, 'peer': 1 if getattr(controller, 'own', False) else 2, 'messages': messages, 'hasMainTabs': False, 'inputFrame': (0, 500, 320, 48)}
            for phase in ('create', 'resume', 'visible', 'layout'):
                queue.event(kind, dict(data, phase=phase))
            settle()
            activity = ui_bridge.activity_for(controller)
            if activity is None or activity.fragmentView is None or not activity._created:
                raise RuntimeError('%s screen did not create a native bridge activity' % kind)
            deadline = time.monotonic() + 2.0
            while (activity.fragmentView.getWidth() <= 0 or activity.fragmentView.getHeight() <= 0) and time.monotonic() < deadline:
                native_views.pump(0.01)
            if activity.fragmentView.getWidth() <= 0 or activity.fragmentView.getHeight() <= 0:
                raise RuntimeError('%s screen layout not ready: width=%d height=%d measured=%d:%d overlay=%s same_root=%s' %
                                   (kind, activity.fragmentView.getWidth(), activity.fragmentView.getHeight(),
                                    activity.fragmentView.getMeasuredWidth(), activity.fragmentView.getMeasuredHeight(),
                                    activity._overlay is not None, getattr(activity._overlay, 'root', None) is activity.fragmentView))
            native_views.draw_view(activity.fragmentView, 'draw')
            from onegram.emulation.android_graphics_bitmap import Bitmap, Config
            from onegram.emulation.android_graphics_canvas import Canvas
            bitmap = Bitmap.createBitmap(activity.fragmentView.getWidth(), activity.fragmentView.getHeight(), Config.ARGB_8888)
            try:
                started = time.perf_counter()
                activity.fragmentView.draw(Canvas(bitmap))
                frame_ms = (time.perf_counter() - started) * 1000
            finally:
                bitmap.recycle()
            return {'frame_ms': round(frame_ms, 3)}

        chat = ScenarioController('TGModernConversationController')
        step('conversation', lambda: screen('conversation', chat))

        def cells():
            from onegram.emulation.android_graphics_canvas import Canvas
            from onegram.emulation.android_graphics_bitmap import Bitmap, Config
            for index, message in enumerate(messages):
                cell = object()
                payload = {'controller': chat, 'cell': cell, 'message': message, 'messageId': message.id, 'peerId': 2, 'index': index,
                           'frame': (0, index * 76, 320, 76),
                           'contentFrame': (8, 0, 304, 76)}
                applied = len(port.applied)
                queue.bind(payload)
                settle(condition=lambda: len(port.applied) > applied)
                activity = ui_bridge.activity_for(chat)
                if activity is not None:
                    view = activity._cells.get(id(cell))
                    if view is None:
                        raise RuntimeError('Message cell bind did not create a view')
                    bitmap = Bitmap.createBitmap(320, 80, Config.ARGB_8888)
                    try:
                        view.draw(Canvas(bitmap))
                    finally:
                        bitmap.recycle()
                queue.unbind(chat, cell)
            settle()

        step('message_cells', cells)
        def fast_scroll():
            before = len(port.applied)
            for index in range(100):
                cell = object()
                message = messages[index % len(messages)]
                queue.bind({'controller': chat, 'cell': cell, 'message': message, 'messageId': message.id,
                            'peerId': 99, 'index': index, 'frame': (0, 0, 320, 76),
                            'contentFrame': (8, 0, 304, 76)})
                queue.unbind(chat, cell)
            settle(timeout=10.0)
            if len(port.applied) != before:
                raise RuntimeError('A stale cell result was applied after unbind')
        step('fast_scroll', fast_scroll)
        event('conversation', {'controller': chat, 'phase': 'pause'})
        event('conversation', {'controller': chat, 'phase': 'destroy'})

        def profile(own):
            controller = ScenarioController('TGProfileController')
            controller.own = own
            frame = screen('profile', controller)
            event('profile', {'controller': controller, 'phase': 'pause'})
            event('profile', {'controller': controller, 'phase': 'destroy'})
            return frame

        step('profile_self', lambda: profile(True))
        step('profile_peer', lambda: profile(False))

        settings = ScenarioController('TGSettingsController')
        step('settings', lambda: screen('settings', settings))
        event('settings', {'controller': settings, 'phase': 'destroy'})
        def decision(call):
            result = []
            call(result.append)
            settle(condition=lambda: bool(result))
            return result[0]
        step('browser', lambda: decision(lambda complete: decisions.link('https://example.org/scenario', complete)))
        step('send_message', lambda: decision(lambda complete: decisions.send(2, {
            'kind': 'text', 'peer': 2, 'message': 'Scenario outgoing text', 'account': 0,
            'entities': [], 'reply_to_msg_id': 0}, complete)))

        def dialogs():
            for identifier in (1, 2):
                cell = DialogCell(None, application_context(), False, False, 0, None)
                cell.setDialog(identifier, None, 0, False, False)
                cell.buildLayout()
                width = 320
                from onegram.emulation.android_view import MeasureSpec
                cell.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
                             MeasureSpec.makeMeasureSpec(78, MeasureSpec.EXACTLY))
                cell.layout(0, 0, width, 78)
                native_views.draw_view(cell, 'draw')

        step('dialog_list', dialogs)
    finally:
        queue.close()
        accounts.client_user_id = original_client_id
        ui_bridge.install_port(previous)
