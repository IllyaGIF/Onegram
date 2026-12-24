import json
import threading

from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class

_HISTORY_LIMIT = 100
_HISTORY_KEY = 'hashtag_search_history'


@java_class('org.telegram.messenger.HashtagSearchController')
class HashtagSearchController(JavaObject):
    _instances = {}
    _instances_lock = threading.Lock()

    def __init__(self, account):
        self.currentAccount = int(account)
        self.history = ArrayList(self._stored())

    @staticmethod
    def getInstance(account):
        with HashtagSearchController._instances_lock:
            instance = HashtagSearchController._instances.get(int(account))
            if instance is None:
                instance = HashtagSearchController._instances[int(account)] = HashtagSearchController(account)
            return instance

    def _preferences(self):
        from onegram.emulation.telegram_messages import MessagesController
        return MessagesController.getInstance(self.currentAccount).getMainSettings()

    def _stored(self):
        return [str(tag) for tag in json.loads(self._preferences().getString(_HISTORY_KEY, '[]'))]

    def _save(self):
        self._preferences().edit().putString(_HISTORY_KEY, json.dumps([str(tag) for tag in self.history], ensure_ascii=False)).apply()

    def putToHistory(self, hashtag):
        tag = str(hashtag or '')
        if not tag.startswith(('#', '$')) or len(tag) < 2:
            return
        self.history = ArrayList(([tag] + [item for item in self.history if item != tag])[:_HISTORY_LIMIT])
        self._save()

    def removeHashtagFromHistory(self, hashtag):
        self.history = ArrayList([item for item in self.history if item != str(hashtag)])
        self._save()

    def clearHistory(self):
        self.history = ArrayList()
        self._save()
