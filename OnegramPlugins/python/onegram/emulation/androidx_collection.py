from onegram.emulation.android_util import LongSparseArray as AndroidLongSparseArray
from onegram.jvm import java_class


@java_class('androidx.collection.LongSparseArray')
class LongSparseArray(AndroidLongSparseArray):
    def __init__(self, capacity=10):
        AndroidLongSparseArray.__init__(self, capacity)

    def containsKey(self, key):
        return self.indexOfKey(key) >= 0

    def putAll(self, other):
        for index in range(other.size()):
            self.put(other.keyAt(index), other.valueAt(index))
