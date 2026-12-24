from onegram.emulation import telegram_theme
from onegram.emulation.android_util import SparseIntArray


class CurrentColors(SparseIntArray):
    def _known(self, key):
        return telegram_theme.key_name(int(key)) is not None

    def get(self, key, *value_if_key_not_found):
        if self._known(key):
            return telegram_theme.color(int(key))
        return self._value(value_if_key_not_found[0]) if value_if_key_not_found else self._default

    def put(self, key, value):
        telegram_theme.Theme.setColor(int(key), self._value(value))

    def append(self, key, value):
        self.put(key, value)

    def delete(self, key):
        telegram_theme.Theme.setColor(int(key), 0, True)

    def removeAt(self, index):
        self.delete(self.keyAt(index))

    def size(self):
        return telegram_theme.Theme.colorsCount

    def keyAt(self, index):
        self._check_index(index)
        return int(index)

    def valueAt(self, index):
        self._check_index(index)
        return self.get(index)

    def setValueAt(self, index, value):
        self._check_index(index)
        self.put(index, value)

    def _check_index(self, index):
        if not 0 <= int(index) < self.size():
            from onegram.emulation.java_lang import ArrayIndexOutOfBoundsException
            raise ArrayIndexOutOfBoundsException(str(index))

    def indexOfKey(self, key):
        return int(key) if self._known(key) else ~self.size()

    def indexOfValue(self, value):
        value = self._value(value)
        return next((index for index in range(self.size()) if self.get(index) == value), -1)

    def clear(self):
        telegram_theme.release_current_overrides()

    def clone(self):
        snapshot = SparseIntArray(self.size())
        for index in range(self.size()):
            snapshot.append(index, self.get(index))
        return snapshot

    def toString(self):
        return self.clone().toString()

    def copyKeys(self):
        return self.clone().copyKeys()
