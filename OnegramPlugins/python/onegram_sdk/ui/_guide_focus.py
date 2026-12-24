from onegram import objc, sdk_ui
from onegram_sdk import _core


def _identifier(value):
    if not isinstance(value, str) or not value or len(value) > 128:
        raise ValueError('Focus identifier must be a nonempty string of at most 128 characters')
    return value


def element_rect(identifier):
    identifier = _identifier(identifier)
    if not sdk_ui.port().available():
        return None

    def resolve():
        value = objc.ObjCClass('OGPluginGuideFocus').send('rectForIdentifier:', objc.ns_string(identifier))
        return objc.to_python(value) if value is not None else None

    return objc.run_on_main_sync(resolve)


def highlight_element(identifier):
    identifier = _identifier(identifier)
    if not sdk_ui.port().available():
        return None
    return _core.run_on_main(lambda: bool(objc.ObjCClass('OGPluginGuideFocus').send(
        'highlightIdentifier:', objc.ns_string(identifier))))


def highlight_first(identifiers):
    if isinstance(identifiers, str):
        identifiers = (identifiers,)
    identifiers = tuple(_identifier(value) for value in identifiers)
    if not identifiers:
        raise ValueError('At least one focus identifier is required')
    for identifier in identifiers:
        if element_rect(identifier) and highlight_element(identifier):
            return identifier
    return None


def clear_highlight():
    if not sdk_ui.port().available():
        return None
    return _core.run_on_main(lambda: objc.ObjCClass('OGPluginGuideFocus').send('clear'))
