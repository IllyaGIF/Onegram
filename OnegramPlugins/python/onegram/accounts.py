try:
    import _onegram
except ImportError:
    _onegram = None


def accounts():
    if _onegram is None:
        return []
    return list(_onegram.accounts())


def selected_account():
    for account in accounts():
        if account.get('selected'):
            return int(account.get('index') or 0)
    return 0


def client_user_id(account):
    for item in accounts():
        if int(item.get('index') or 0) == int(account):
            return int(item.get('user_id') or 0)
    return 0
