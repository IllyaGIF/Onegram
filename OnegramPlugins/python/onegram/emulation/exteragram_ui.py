from onegram.emulation.android_view import View
from onegram.emulation.android_widget import FrameLayout, LinearLayout, ScrollView, TextView
from onegram.emulation.exteragram import PluginsController, UItem, UniversalAdapter
from onegram.emulation.telegram_ui import BaseFragment
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class, java_interface


def _invoke(delegate, name, *args):
    handler = getattr(delegate, name, None)
    return handler(*args) if handler is not None else None


@java_interface('com.exteragram.messenger.plugins.ui.components.templates.UniversalFragment$UniversalFragmentDelegate')
class UniversalFragmentDelegate(JavaObject):
    def fillItems(self, items, adapter):
        raise NotImplementedError


@java_class('com.exteragram.messenger.plugins.ui.components.templates.UniversalFragment')
class UniversalFragment(BaseFragment):
    UniversalFragmentDelegate = UniversalFragmentDelegate

    def __init__(self, delegate):
        BaseFragment.__init__(self)
        self.delegate = delegate
        self.items = ArrayList()
        self.adapter = UniversalAdapter()

    def onFragmentCreate(self):
        _invoke(self.delegate, 'onFragmentCreate')
        return True

    def onFragmentDestroy(self):
        _invoke(self.delegate, 'onFragmentDestroy')
        BaseFragment.onFragmentDestroy(self)

    def createView(self, context):
        title = _invoke(self.delegate, 'getTitle')
        if self.actionBar is None:
            self.actionBar = self.createActionBar(context)
        if title is not None:
            self.actionBar.setTitle(str(title))
        view = _invoke(self.delegate, 'beforeCreateView')
        if view is None:
            self.items.clear()
            _invoke(self.delegate, 'fillItems', self.items, self.adapter)
            scroll = ScrollView(context)
            column = LinearLayout(context)
            column.setOrientation(LinearLayout.VERTICAL)
            scroll.addView(column)
            for position, item in enumerate(self.items):
                cell = UniversalAdapter.create_view(context, item)
                if cell is None:
                    continue
                cell.setOnClickListener(lambda target, index=position, value=item: _invoke(
                    self.delegate, 'onClick', value, target, index, 0.0, 0.0))
                column.addView(cell)
            view = scroll
        self.fragmentView = _invoke(self.delegate, 'afterCreateView', view) or view
        return self.fragmentView

    def onBackPressed(self):
        result = _invoke(self.delegate, 'onBackPressed')
        return bool(result) if result is not None else True


@java_interface('com.exteragram.messenger.plugins.ui.components.templates.UniversalView$UniversalViewDelegate')
class UniversalViewDelegate(JavaObject):
    def onDraw(self, canvas, original):
        raise NotImplementedError


class _OriginalDraw:
    def __init__(self, method):
        self.method = method

    def run(self, *arguments):
        return self.method(*arguments)


@java_class('com.exteragram.messenger.plugins.ui.components.templates.UniversalView')
class UniversalView(View):
    UniversalViewDelegate = UniversalViewDelegate

    def __init__(self, context, delegate):
        View.__init__(self, context)
        self.delegate = delegate

    def onDraw(self, canvas):
        handler = getattr(self.delegate, 'onDraw', None)
        if handler is None:
            View.onDraw(self, canvas)
        else:
            handler(canvas, _OriginalDraw(lambda value: View.onDraw(self, value)))

    def onMeasure(self, width_spec, height_spec):
        if getattr(self.delegate, 'onMeasure', None) is None:
            return View.onMeasure(self, width_spec, height_spec)
        return self.delegate.onMeasure(width_spec, height_spec,
                                       _OriginalDraw(lambda width, height: View.onMeasure(self, width, height)))

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        _invoke(self.delegate, 'onAttachedToWindow')

    def onDetachedFromWindow(self):
        _invoke(self.delegate, 'onDetachedFromWindow')
        View.onDetachedFromWindow(self)


@java_interface('com.exteragram.messenger.plugins.ui.components.PluginCellDelegate')
class PluginCellDelegate(JavaObject):
    def onPluginClick(self, plugin):
        raise NotImplementedError


@java_class('com.exteragram.messenger.plugins.ui.components.PluginCell')
class PluginCell(FrameLayout):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        self.plugin = None
        self.delegate = next((value for value in arguments if hasattr(value, 'onPluginClick')), None)
        self.titleView = TextView(context)
        self.addView(self.titleView)

    def set(self, plugin, *arguments):
        self.plugin = plugin
        self.bindNormalState()

    def bindNormalState(self):
        if self.plugin is None:
            raise RuntimeError('PluginCell has not been bound to a plugin')
        self.titleView.setText(self.plugin.getName())
        self.setEnabled(self.plugin.isEnabled())

    def bindErrorState(self):
        if self.plugin is None:
            raise RuntimeError('PluginCell has not been bound to a plugin')
        self.titleView.setText(self.plugin.getName() + ': ' + str(self.plugin.getError()))

    def performClick(self):
        if self.delegate is not None:
            _invoke(self.delegate, 'onPluginClick', self.plugin)
        return FrameLayout.performClick(self)


@java_class('com.exteragram.messenger.plugins.ui.components.InstallPluginBottomSheet$PluginInstallParams')
class PluginInstallParams(JavaObject):
    def __init__(self, path=None, *arguments):
        self.path = str(path) if path is not None else None
        self.arguments = arguments


@java_class('com.exteragram.messenger.plugins.ui.components.InstallPluginBottomSheet')
class InstallPluginBottomSheet(JavaObject):
    PluginInstallParams = PluginInstallParams

    def __init__(self, fragment, params=None, *arguments):
        self.fragment = fragment
        self.params = params

    def show(self):
        path = self.params.path if isinstance(self.params, PluginInstallParams) else self.params
        if not path:
            raise ValueError('Plugin install sheet needs a plugin archive path')
        return PluginsController.getInstance().showInstallDialog(self.fragment, path)


@java_class('com.exteragram.messenger.plugins.ui.components.SafeModeBottomSheet')
class SafeModeBottomSheet(JavaObject):
    def __init__(self, fragment):
        self.fragment = fragment

    def show(self):
        from onegram.emulation.telegram_alert import AlertDialog
        builder = AlertDialog.Builder(self.fragment.getParentActivity())
        builder.setTitle('Plugin safe mode')
        builder.setMessage('The Python plugin engine is disabled until safe mode is turned off.')
        builder.setPositiveButton('OK', None)
        return builder.show()
