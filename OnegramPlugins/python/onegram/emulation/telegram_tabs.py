from onegram.emulation.android_view import Gravity
from onegram.emulation.android_widget import HorizontalScrollView, LinearLayout, TextView
from onegram.jvm import JavaObject, java_class, java_interface


def _color(name):
    from onegram.emulation.telegram_theme import color_by_name
    return color_by_name(name)


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


@java_interface('org.telegram.ui.Components.FilterTabsView$FilterTabsViewDelegate')
class FilterTabsViewDelegate(JavaObject):
    def onPageSelected(self, page, forward):
        raise NotImplementedError

    def onPageScrolled(self, progress):
        raise NotImplementedError


@java_class('org.telegram.ui.Components.FilterTabsView')
class FilterTabsView(HorizontalScrollView):
    FilterTabsViewDelegate = FilterTabsViewDelegate

    def __init__(self, context, *args):
        HorizontalScrollView.__init__(self, context)
        self._tabs = []
        self._selected = -1
        self._delegate = None
        self._row = LinearLayout(context)
        self._row.setOrientation(LinearLayout.HORIZONTAL)
        self.addView(self._row, HorizontalScrollView.LayoutParams(-2, -1))

    def setDelegate(self, delegate):
        self._delegate = delegate

    def addTab(self, identifier, title, *args):
        view = TextView(self.getContext())
        view.setText(title)
        view.setTextSize(1, 15)
        view.setGravity(Gravity.CENTER)
        view.setPadding(_dp(16), 0, _dp(16), 0)
        view.setTextColor(_color('actionBarDefaultSubtitle'))
        key = int(identifier)
        view.setOnClickListener(lambda clicked: self.selectTabWithId(key))
        self._tabs.append((key, view))
        self._row.addView(view, LinearLayout.LayoutParams(-2, _dp(48)))
        if self._selected < 0:
            self._select(key, False)
        return view

    def _select(self, identifier, notify):
        index = next((i for i, (key, view) in enumerate(self._tabs) if key == int(identifier)), -1)
        if index < 0:
            return False
        previous = self._selected
        self._selected = index
        for i, (key, view) in enumerate(self._tabs):
            view.setTextColor(_color('actionBarDefaultTitle' if i == index else 'actionBarDefaultSubtitle'))
        if notify and previous != index and self._delegate is not None:
            from onegram.emulation.android_app import _call
            _call(self._delegate, 'onPageSelected', int(identifier), previous < index)
        view = self._tabs[index][1]
        self.smoothScrollTo(max(0, view.getLeft() - self.getWidth() // 2 + view.getWidth() // 2), 0)
        return True

    def selectTabWithId(self, identifier, *args):
        return self._select(identifier, True)

    def selectTabWithStableId(self, identifier, *args):
        return self.selectTabWithId(identifier)

    def selectTab(self, identifier, *args):
        return self.selectTabWithId(identifier)

    def scrollToTab(self, identifier, *args):
        return self.selectTabWithId(identifier)

    def getCurrentTabId(self):
        return self._tabs[self._selected][0] if self._selected >= 0 else -1

    def getNextPageId(self, forward):
        if not self._tabs:
            return -1
        step = 1 if forward else -1
        index = self._selected + step
        return self._tabs[index][0] if 0 <= index < len(self._tabs) else -1

    def removeTabs(self):
        self._row.removeAllViews()
        self._tabs.clear()
        self._selected = -1

    def getTabsCount(self):
        return len(self._tabs)
