from onegram import tl


def _params_class():
    from onegram import jvm
    return jvm.python_class('org.telegram.messenger.SendMessagesHelper$SendMessageParams')


def _entities(values):
    result = []
    for data in values or ():
        entity = tl.deserialize(data, exception=False)
        if entity is not None:
            result.append(entity)
    return result


def from_native(parameters):
    from onegram.jcollections import ArrayList, HashMap
    params = _params_class()()
    params.peer = int(parameters.get('peer') or 0)
    params.message = parameters.get('message')
    params.caption = parameters.get('caption')
    params.entities = ArrayList(_entities(parameters.get('entities')))
    params.notify = bool(parameters.get('notify', True))
    params.scheduleDate = int(parameters.get('schedule_date') or 0)
    params.searchLinks = bool(parameters.get('search_links', True))
    params.hasMediaSpoilers = bool(parameters.get('has_media_spoilers', False))
    params.invert_media = bool(parameters.get('invert_media', False))
    params.ttl = int(parameters.get('ttl') or 0)
    params.path = parameters.get('path')
    params.params = HashMap(parameters.get('params') or {})
    params.replyToMsg = None
    params.replyToTopMsg = None
    params._native_kind = parameters.get('kind') or 'text'
    params._native_reply_to_msg_id = int(parameters.get('reply_to_msg_id') or 0)
    params._native_reply_to_top_msg_id = int(parameters.get('reply_to_top_msg_id') or 0)
    if (params._native_reply_to_msg_id or params._native_reply_to_top_msg_id) and params.peer:
        from onegram.emulation import telegram_bridge, telegram_core
        from onegram.emulation.telegram_messages import MessageObject
        if telegram_core.available():
            peer_id = telegram_core.peer_id_for_dialog(params.peer)
            account = int(parameters.get('account') or 0)
            for name, message_id in (('replyToMsg', params._native_reply_to_msg_id),
                                     ('replyToTopMsg', params._native_reply_to_top_msg_id)):
                if message_id:
                    native = telegram_core.message(message_id, peer_id)
                    if native is not None:
                        setattr(params, name, MessageObject(account, telegram_bridge.message_from_native(native, params.peer)))
    return params


def _message_id(message_object, fallback):
    if message_object is None:
        return fallback
    getter = getattr(message_object, 'getId', None)
    if callable(getter):
        return int(getter() or 0)
    return fallback


def to_native(params):
    entities = []
    for entity in getattr(params, 'entities', None) or ():
        if isinstance(entity, tl.TLObject):
            entities.append(entity.toByteArray())
    raw_params = getattr(params, 'params', None)
    return {
        'kind': getattr(params, '_native_kind', 'text'),
        'peer': int(getattr(params, 'peer', 0) or 0),
        'message': getattr(params, 'message', None),
        'caption': getattr(params, 'caption', None),
        'entities': entities,
        'notify': bool(getattr(params, 'notify', True)),
        'schedule_date': int(getattr(params, 'scheduleDate', 0) or 0),
        'search_links': bool(getattr(params, 'searchLinks', True)),
        'has_media_spoilers': bool(getattr(params, 'hasMediaSpoilers', False)),
        'invert_media': bool(getattr(params, 'invert_media', False)),
        'ttl': int(getattr(params, 'ttl', 0) or 0),
        'path': getattr(params, 'path', None),
        'params': dict(raw_params) if raw_params else {},
        'reply_to_msg_id': _message_id(getattr(params, 'replyToMsg', None), getattr(params, '_native_reply_to_msg_id', 0)),
        'reply_to_top_msg_id': _message_id(getattr(params, 'replyToTopMsg', None), getattr(params, '_native_reply_to_top_msg_id', 0)),
    }
