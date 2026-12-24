import threading


def pick_custom_emoji(callback, *, title='Choose custom emoji', limit=32, account=None):
    if not callable(callback):
        raise TypeError('Custom emoji picker callback must be callable')
    if isinstance(limit, bool) or not isinstance(limit, int) or not 1 <= limit <= 64:
        raise ValueError('Custom emoji picker limit must be 1–64')

    from onegram import lifecycle
    from onegram_sdk import telegram, ui
    token = lifecycle.capture()
    constructors = telegram.TLRPC
    state = {'documents': [], 'seen': set(), 'finished': False}
    lock = threading.RLock()
    queue = []

    def selected(identifier):
        if lifecycle.active(token):
            callback(identifier)

    def rows():
        items = [ui.Header(title)]
        for identifier, label in state['documents']:
            cached = telegram.cached_custom_emoji_file(identifier, account=account)
            path = cached[0] if cached is not None else None
            items.append(ui.emoji_level(label, identifier, path=path,
                                        on_click=lambda _=None, value=identifier: selected(value)))
        if len(items) == 1:
            items.append(ui.Text('No custom emoji documents are available in installed packs'))
        return items

    def downloaded(done):
        if lifecycle.active(token):
            try:
                done.result()
            except Exception:
                from onegram import sink
                sink.report_exception('Custom emoji thumbnail')
            else:
                ui.refresh_screens()
            start_preview()

    def start_preview():
        with lock:
            if not queue or not lifecycle.active(token):
                return
            identifier = queue.pop(0)
        try:
            telegram.custom_emoji_file(identifier, account=account).add_done_callback(downloaded)
        except Exception:
            from onegram import sink
            sink.report_exception('Custom emoji preview')
            start_preview()

    def show():
        if not lifecycle.active(token):
            return
        ui.native_screen(title, rows)
        with lock:
            queue.extend(identifier for identifier, _ in state['documents']
                         if telegram.cached_custom_emoji_file(identifier, account=account) is None)
        for _ in range(min(4, len(queue))):
            start_preview()

    def received_set(done):
        try:
            response = done.result()
            documents = list(getattr(response, 'documents', ()) or ())
        except Exception:
            documents = []
        with lock:
            for document in documents:
                identifier = int(getattr(document, 'id', 0) or 0)
                if identifier <= 0 or identifier in state['seen']:
                    continue
                for attribute in getattr(document, 'attributes', ()) or ():
                    if type(attribute).__name__ == 'TL_documentAttributeCustomEmoji':
                        state['seen'].add(identifier)
                        state['documents'].append((identifier, str(getattr(attribute, 'alt', '') or '✦')[:12]))
                        break
                if len(state['documents']) >= limit:
                    break
            state['pending'] -= 1
            ready = state['pending'] == 0 and not state['finished']
            if ready:
                state['finished'] = True
        if ready:
            show()

    def received_packs(done):
        try:
            response = done.result()
            sets = [value for value in getattr(response, 'sets', ()) or ()
                    if getattr(value, 'emojis', False)][:min(6, limit)]
        except Exception:
            sets = []
        if not sets:
            show()
            return
        with lock:
            state['pending'] = len(sets)
        for value in sets:
            try:
                request = constructors.TL_messages_getStickerSet(
                    stickerset=constructors.TL_inputStickerSetID(
                        id=int(value.id), access_hash=int(value.access_hash)), hash=0)
                telegram.call(request, account=account).add_done_callback(received_set)
            except Exception:
                with lock:
                    state['pending'] -= 1
        with lock:
            ready = state['pending'] == 0 and not state['finished']
            if ready:
                state['finished'] = True
        if ready:
            show()

    request = constructors.TL_messages_getEmojiStickers(hash=0)
    return telegram.call(request, account=account).add_done_callback(received_packs)
