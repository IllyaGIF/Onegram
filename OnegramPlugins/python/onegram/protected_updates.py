import sys


SERVICE_USER_ID = 777000
_PEER_FIELDS = ('user_id', 'from_id', 'to_id', 'peer_id', 'peer', 'saved_peer_id')
_CHILD_FIELDS = ('update', 'updates', 'other_updates', 'new_messages', 'messages', 'message', 'fwd_from', 'reply_to')


def _service_peer(value):
    if isinstance(value, int):
        return value == SERVICE_USER_ID
    name = getattr(type(value), '_tl_name', None)
    return name in ('peerUser', 'inputPeerUser', 'inputUser') and getattr(value, 'user_id', None) == SERVICE_USER_ID


def contains_protected_data(value, depth=16):
    if value is None:
        return False
    if depth <= 0:
        return True
    compatibility_tl = sys.modules.get('onegram.tl')
    if compatibility_tl is not None and isinstance(value, compatibility_tl.Vector):
        value = value.objects
    if isinstance(value, (list, tuple)):
        return any(contains_protected_data(item, depth - 1) for item in value)

    name = getattr(type(value), '_tl_name', None)
    if not isinstance(name, str):
        return False
    if name == 'updateServiceNotification' or name.startswith(('auth.', 'account.password')):
        return True
    if any(_service_peer(getattr(value, field, None)) for field in _PEER_FIELDS):
        return True
    return any(contains_protected_data(getattr(value, field, None), depth - 1) for field in _CHILD_FIELDS)
