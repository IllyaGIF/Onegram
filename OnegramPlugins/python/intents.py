import urllib.parse
from dataclasses import dataclass
from typing import Any, Callable, Dict, List, Optional, Union

from onegram.native import intents_bridge

__all__ = ('IntentsManager', 'HandlerHandle', 'HandlerInfo', 'HandlerNotRegistered')


class HandlerNotRegistered(Exception):
    def __init__(self, handler_id):
        Exception.__init__(self, 'Intent handler %r is not registered' % handler_id)
        self.handler_id = handler_id


class HandlerHandle(object):
    def __init__(self, handler_id):
        self.handler_id = handler_id

    def unhandle(self):
        IntentsManager.unhandle(self.handler_id)

    def __repr__(self):
        return 'HandlerHandle(%r)' % self.handler_id


def _filters(scheme, host, path, required_path_args_names, action, whitelist_flags, blacklist_flags, type, categories):
    if whitelist_flags and blacklist_flags and set(whitelist_flags) & set(blacklist_flags):
        raise ValueError('A flag cannot be both whitelisted and blacklisted')
    return {'scheme': scheme, 'host': host, 'path': path, 'required_path_args_names': list(required_path_args_names or ()),
            'action': action, 'whitelist_flags': list(whitelist_flags or ()), 'blacklist_flags': list(blacklist_flags or ()),
            'type': type, 'categories': list(categories or ())}


@dataclass
class HandlerInfo:
    callback: Callable[..., Any]
    scheme: Optional[str] = None
    host: Optional[str] = None
    path: Optional[str] = None
    required_path_args_names: Optional[List[str]] = None
    priority: Optional[int] = 0
    action: Optional[str] = None
    whitelist_flags: Optional[List[int]] = None
    blacklist_flags: Optional[List[int]] = None
    type: Optional[str] = None
    categories: Optional[List[str]] = None


def _register(phase, callback, scheme, host, path, required_path_args_names, action, whitelist_flags, blacklist_flags, type, categories, priority):
    if isinstance(callback, HandlerInfo):
        info = callback
        return _register(phase, info.callback, info.scheme, info.host, info.path, info.required_path_args_names, info.action,
                         info.whitelist_flags, info.blacklist_flags, info.type, info.categories, info.priority)
    if not callable(callback):
        raise TypeError('callback must be callable')
    filters = _filters(scheme, host, path, required_path_args_names, action, whitelist_flags, blacklist_flags, type, categories)
    return HandlerHandle(intents_bridge.add(phase, callback, filters, priority or 0))


class IntentsManager(object):
    HandlerInfo = HandlerInfo
    HandlerNotRegistered = HandlerNotRegistered
    HandlerHandle = HandlerHandle

    @staticmethod
    def new_global_before_handler(callback: Union[HandlerInfo, Callable[..., Any]], scheme: Optional[str] = None, host: Optional[str] = None,
                                  path: Optional[str] = None, required_path_args_names: Optional[List[str]] = None,
                                  action: Optional[str] = None, whitelist_flags: Optional[List[int]] = None,
                                  blacklist_flags: Optional[List[int]] = None, type: Optional[str] = None,
                                  categories: Optional[List[str]] = None, priority: int = 0) -> HandlerHandle:
        return _register('before', callback, scheme, host, path, required_path_args_names, action, whitelist_flags, blacklist_flags, type, categories, priority)

    @staticmethod
    def new_global_after_handler(callback: Union[HandlerInfo, Callable[..., Any]], scheme: Optional[str] = None, host: Optional[str] = None,
                                 path: Optional[str] = None, required_path_args_names: Optional[List[str]] = None,
                                 action: Optional[str] = None, whitelist_flags: Optional[List[int]] = None,
                                 blacklist_flags: Optional[List[int]] = None, type: Optional[str] = None,
                                 categories: Optional[List[str]] = None, priority: int = 0) -> HandlerHandle:
        return _register('after', callback, scheme, host, path, required_path_args_names, action, whitelist_flags, blacklist_flags, type, categories, priority)

    @staticmethod
    def unhandle(handler_id: str) -> None:
        if not intents_bridge.remove(handler_id):
            raise HandlerNotRegistered(handler_id)

    @staticmethod
    def parse(url: str) -> Dict[str, Any]:
        parts = urllib.parse.urlsplit(str(url))
        result = {'scheme': parts.scheme or None, 'host': parts.hostname}
        if parts.path:
            result['path'] = parts.path
        if parts.query:
            result['query'] = parts.query
        if parts.fragment:
            result['fragment'] = parts.fragment
        return result

    @staticmethod
    def _stop(record=None):
        intents_bridge.remove_owner(record)
