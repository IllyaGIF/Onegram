from onegram.jvm import JavaObject, java_class


@java_class('android.view.DragEvent')
class DragEvent(JavaObject):
    ACTION_DRAG_STARTED = 1
    ACTION_DRAG_LOCATION = 2
    ACTION_DROP = 3
    ACTION_DRAG_ENDED = 4
    ACTION_DRAG_ENTERED = 5
    ACTION_DRAG_EXITED = 6

    def __init__(self, action, x=0, y=0, clip_data=None, local_state=None, result=False):
        self._action = int(action)
        self._x = float(x)
        self._y = float(y)
        self._clip_data = clip_data
        self._local_state = local_state
        self._result = bool(result)

    def getAction(self):
        return self._action

    def getX(self):
        return self._x

    def getY(self):
        return self._y

    def getClipData(self):
        return self._clip_data

    def getClipDescription(self):
        return self._clip_data.getDescription() if self._clip_data is not None else None

    def getLocalState(self):
        return self._local_state

    def getResult(self):
        return self._result

    def recycle(self):
        self._clip_data = None
        self._local_state = None
