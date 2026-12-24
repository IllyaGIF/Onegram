from onegram.emulation.android_app import Dialog, _call
from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
from onegram.emulation.android_view import Gravity, MeasureSpec, View
from onegram.emulation.android_widget import FrameLayout, ImageView, TextView
from onegram.emulation.java_lang_core import Runnable
from onegram.jvm import JavaObject, java_class, java_interface


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _rtl():
    from onegram.emulation import telegram_locale
    return telegram_locale.is_rtl()


def _theme():
    from onegram.emulation.telegram_theme import Theme
    return Theme


def _create_frame(*arguments):
    from onegram.emulation.telegram_components import LayoutHelper
    return LayoutHelper.createFrame(*arguments)


def _bold():
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.bold()


@java_interface('org.telegram.ui.ActionBar.BottomSheet$BottomSheetDelegateInterface')
class BottomSheetDelegateInterface(JavaObject):
    def onOpenAnimationStart(self):
        pass

    def onOpenAnimationEnd(self):
        pass

    def canDismiss(self):
        return True


@java_class('org.telegram.ui.ActionBar.BottomSheet$BottomSheetDelegate')
class BottomSheetDelegate(BottomSheetDelegateInterface):
    pass


@java_class('org.telegram.ui.ActionBar.BottomSheet$BottomSheetCell')
class BottomSheetCell(FrameLayout):
    def __init__(self, context, cell_type, resources_provider=None):
        FrameLayout.__init__(self, context)
        self.resourcesProvider = resources_provider
        self.currentType = int(cell_type)
        self.checked = False
        theme = _theme()
        if self.currentType != BottomSheet.Builder.CELL_TYPE_CALL:
            self.setBackgroundDrawable(theme.getSelectorDrawable(False, resources_provider))
        self.imageView = ImageView(context)
        self.imageView.setScaleType(ImageView.ScaleType.CENTER)
        self.imageView.setColorFilter(PorterDuffColorFilter(self._color('dialogIcon'), PorterDuff.Mode.MULTIPLY))
        self.addView(self.imageView, _create_frame(56, 48, Gravity.CENTER_VERTICAL | (Gravity.RIGHT if _rtl() else Gravity.LEFT)))
        self.imageView2 = ImageView(context)
        self.imageView2.setScaleType(ImageView.ScaleType.CENTER)
        self.imageView2.setColorFilter(PorterDuffColorFilter(self._color('radioBackgroundChecked'), PorterDuff.Mode.SRC_IN))
        self.addView(self.imageView2, _create_frame(56, 48, Gravity.CENTER_VERTICAL | (Gravity.LEFT if _rtl() else Gravity.RIGHT)))
        self.textView = TextView(context)
        self.textView.setLines(1)
        self.textView.setSingleLine(True)
        self.textView.setGravity(Gravity.CENTER_HORIZONTAL)
        from onegram.emulation.android_text import TextUtils
        self.textView.setEllipsize(TextUtils.TruncateAt.END)
        if self.currentType in (0, BottomSheet.Builder.CELL_TYPE_CALL):
            self.textView.setTextColor(self._color('dialogTextBlack'))
            self.textView.setTextSize(1, 16)
            self.addView(self.textView, _create_frame(-2, -2, (Gravity.RIGHT if _rtl() else Gravity.LEFT) | Gravity.CENTER_VERTICAL))
        elif self.currentType == 1:
            self.textView.setGravity(Gravity.CENTER)
            self.textView.setTextColor(self._color('dialogTextBlack'))
            self.textView.setTextSize(1, 14)
            self.textView.setTypeface(_bold())
            self.addView(self.textView, _create_frame(-1, -1))
        elif self.currentType == 2:
            self.textView.setGravity(Gravity.CENTER)
            self.textView.setTextColor(self._color('featuredStickers_buttonText'))
            self.textView.setTextSize(1, 14)
            self.textView.setTypeface(_bold())
            background = GradientDrawable()
            background.setCornerRadius(_dp(6))
            background.setColor(self._color('featuredStickers_addButton'))
            self.textView.setBackground(background)
            self.addView(self.textView, _create_frame(-1, -1, 0, 16, 16, 16, 16))

    def _color(self, name):
        from onegram.emulation.telegram_theme import key
        return _theme().getColor(key(name), self.resourcesProvider)

    def onMeasure(self, width_spec, height_spec):
        height = 80 if self.currentType == 2 else 48
        if self.currentType == 0:
            width_spec = MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(width_spec), MeasureSpec.EXACTLY)
        FrameLayout.onMeasure(self, width_spec, MeasureSpec.makeMeasureSpec(_dp(height), MeasureSpec.EXACTLY))

    def setTextColor(self, color):
        self.textView.setTextColor(color)

    def setIconColor(self, color):
        self.imageView.setColorFilter(PorterDuffColorFilter(color, PorterDuff.Mode.MULTIPLY))

    def setGravity(self, gravity):
        self.textView.setGravity(gravity)

    def setTextAndIcon(self, text, icon, drawable=None, big_title=False):
        from onegram.emulation.android_graphics_drawable import Drawable
        if isinstance(icon, Drawable):
            icon, drawable = 0, icon
        self.textView.setText(text)
        rtl = _rtl()
        if icon or drawable is not None:
            if drawable is not None:
                self.imageView.setImageDrawable(drawable)
            else:
                self.imageView.setImageResource(icon)
            self.imageView.setVisibility(View.VISIBLE)
            if big_title:
                self.textView.setPadding(_dp(21 if rtl else 72), 0, _dp(72 if rtl else 21), 0)
                self.imageView.setPadding(0 if rtl else _dp(5), 0, _dp(5) if rtl else 5, 0)
            else:
                self.textView.setPadding(_dp(16 if rtl else 72), 0, _dp(72 if rtl else 16), 0)
                self.imageView.setPadding(0, 0, 0, 0)
        else:
            self.imageView.setVisibility(View.INVISIBLE)
            padding = _dp(21) if big_title else _dp(16)
            self.textView.setPadding(padding, 0, padding, 0)

    def setChecked(self, checked):
        from onegram.emulation.android_resources import R
        self.checked = bool(checked)
        self.imageView2.setImageResource(R.drawable.checkbig if self.checked else 0)

    def isChecked(self):
        return self.checked

    def getTextView(self):
        return self.textView

    def getImageView(self):
        return self.imageView


class _DismissRunnable(Runnable):
    def __init__(self, sheet):
        self._sheet = sheet

    def run(self):
        self._sheet.dismiss()


class _RunnableDismissListener(JavaObject):
    def __init__(self, runnable):
        self._runnable = runnable

    def onDismiss(self, dialog):
        _call(self._runnable, 'run')


@java_class('org.telegram.ui.ActionBar.BottomSheet$ContainerView')
class ContainerView(FrameLayout):
    def __init__(self, context, sheet):
        FrameLayout.__init__(self, context)
        self._sheet = sheet

    def onTouchEvent(self, event):
        sheet = self._sheet
        if event.getAction() == 0 and sheet.canDismissWithTouchOutside and sheet.containerView is not None:
            if event.getY() < sheet.containerView.getTop() + sheet.containerView.getTranslationY():
                sheet.onContainerTouchOutside()
                return True
        return FrameLayout.onTouchEvent(self, event)


@java_class('org.telegram.ui.ActionBar.BottomSheet')
class BottomSheet(Dialog):
    BottomSheetCell = BottomSheetCell
    BottomSheetDelegate = BottomSheetDelegate
    BottomSheetDelegateInterface = BottomSheetDelegateInterface
    ContainerView = ContainerView

    def __init__(self, context, need_focus, *arguments):
        Dialog.__init__(self, context)
        resources_provider = arguments[-1] if arguments else None
        self.resourcesProvider = resources_provider
        self.focusable = bool(need_focus)
        self.customView = None
        self.customViewGravity = Gravity.LEFT | Gravity.TOP
        self.title = None
        self.bigTitle = False
        self.multipleLinesTitle = False
        self.items = None
        self.itemIcons = None
        self.itemViews = []
        self.onClickListener = None
        self.cellType = 0
        self.selectedPos = None
        self.applyTopPadding = True
        self.applyBottomPadding = True
        self.canDismissWithSwipe = True
        self.canDismissWithTouchOutside = True
        self.dimBehind = True
        self.dimBehindAlpha = 51
        self.backgroundPaddingTop = 0
        self.backgroundPaddingLeft = 0
        self.fullWidth = False
        self.isFullscreen = False
        self.useHardwareLayer = True
        self.tag = 0
        self.dismissed = False
        self.delegate = None
        self.onHideListener = None
        self.titleView = None
        self.dismissRunnable = _DismissRunnable(self)
        self.container = ContainerView(context, self)
        self.containerView = None
        self._background_color = None
        self.shadowDrawable = GradientDrawable()
        self.drawNavigationBar = False
        self.navBarColor = 0
        self._update_background()

    def _themed_color(self, name):
        from onegram.emulation.telegram_theme import key
        return _theme().getColor(key(name), self.resourcesProvider)

    def getThemedColor(self, color_key):
        return _theme().getColor(color_key, self.resourcesProvider)

    def _update_background(self):
        from onegram.emulation.telegram_theme import surface_radius
        radius = float(_dp(surface_radius('sheet', 12)))
        self.shadowDrawable.setCornerRadii([radius, radius, radius, radius, 0.0, 0.0, 0.0, 0.0])
        self.shadowDrawable.setColor(self._background_color if self._background_color is not None else self._themed_color('dialogBackground'))

    def setBackgroundColor(self, color):
        self._background_color = int(color)
        self._update_background()
        if self.containerView is not None:
            self.containerView.invalidate()

    def fixNavigationBar(self, *arguments):
        self.drawNavigationBar = True
        self.navBarColor = int(arguments[0]) if arguments else self._themed_color('dialogBackground')

    def getBackDrawable(self):
        return self.shadowDrawable

    def getBackgroundPaddingTop(self):
        return self.backgroundPaddingTop

    def getContainer(self):
        return self.container

    def getSheetContainer(self):
        return self.containerView

    def getWindowView(self):
        return self.container

    def getTag(self):
        return self.tag

    def getItemViews(self):
        from onegram.jcollections import ArrayList
        return ArrayList(self.itemViews)

    def getTitleView(self):
        return self.titleView

    def getContainerViewHeight(self):
        return self.containerView.getMeasuredHeight() if self.containerView is not None else 0

    def setCustomView(self, view):
        self.customView = view

    def setTitle(self, value, big=False):
        self.title = value
        self.bigTitle = bool(big)

    def setTitleColor(self, color):
        if self.titleView is not None:
            self.titleView.setTextColor(color)

    def setApplyTopPadding(self, value):
        self.applyTopPadding = bool(value)

    def setApplyBottomPadding(self, value):
        self.applyBottomPadding = bool(value)

    def setCanDismissWithSwipe(self, value):
        self.canDismissWithSwipe = bool(value)

    def setCanDismissWithTouchOutside(self, value):
        self.canDismissWithTouchOutside = bool(value)

    def setCanceledOnTouchOutside(self, value):
        Dialog.setCanceledOnTouchOutside(self, value)
        self.canDismissWithTouchOutside = bool(value)

    def setDimBehind(self, value):
        self.dimBehind = bool(value)
        return self

    def setDimBehindAlpha(self, value):
        self.dimBehindAlpha = int(value)

    def setDelegate(self, delegate):
        self.delegate = delegate

    def setOnHideListener(self, listener):
        self.onHideListener = listener

    def setOnDismissListener(self, listener):
        if listener is not None and isinstance(listener, Runnable):
            listener = _RunnableDismissListener(listener)
        Dialog.setOnDismissListener(self, listener)

    def setItems(self, items, icons, listener):
        self.items = items
        self.itemIcons = icons
        self.onClickListener = listener

    def setItemText(self, item, text):
        if 0 <= item < len(self.itemViews):
            self.itemViews[item].textView.setText(text)

    def setItemColor(self, item, color, icon):
        if 0 <= item < len(self.itemViews):
            cell = self.itemViews[item]
            cell.textView.setTextColor(color)
            cell.imageView.setColorFilter(PorterDuffColorFilter(icon, PorterDuff.Mode.MULTIPLY))

    def isDismissed(self):
        return self.dismissed

    def isShown(self):
        return self._showing and not self.dismissed

    def isFocusable(self):
        return self.focusable

    def setFocusable(self, value):
        self.focusable = bool(value)

    def onContainerTouchOutside(self):
        self.dismiss()

    def onCreate(self, state):
        context = self.getContext()
        if self.containerView is None:
            self.containerView = FrameLayout(context)
            self.containerView.setBackgroundDrawable(self.shadowDrawable)
            self.containerView.setPadding(self.backgroundPaddingLeft, (_dp(8) if self.applyTopPadding else 0) + self.backgroundPaddingTop - 1,
                                          self.backgroundPaddingLeft, _dp(8) if self.applyBottomPadding else 0)
        self.containerView.setVisibility(View.INVISIBLE)
        self.container.addView(self.containerView, 0, _create_frame(-1, -2, Gravity.BOTTOM))
        top_offset = 0
        if self.title is not None:
            from onegram.emulation.android_text import TextUtils
            self.titleView = TextView(context)
            self.titleView.setText(self.title)
            if self.bigTitle:
                self.titleView.setTextColor(self._themed_color('dialogTextBlack'))
                self.titleView.setTextSize(1, 20)
                self.titleView.setTypeface(_bold())
                self.titleView.setPadding(_dp(21), _dp(14 if self.multipleLinesTitle else 6), _dp(21), _dp(8))
            else:
                self.titleView.setTextColor(self._themed_color('dialogTextGray2'))
                self.titleView.setTextSize(1, 16)
                self.titleView.setPadding(_dp(16), _dp(8 if self.multipleLinesTitle else 0), _dp(16), _dp(8))
            if self.multipleLinesTitle:
                self.titleView.setSingleLine(False)
                self.titleView.setMaxLines(5)
                self.titleView.setEllipsize(TextUtils.TruncateAt.END)
            else:
                self.titleView.setLines(1)
                self.titleView.setSingleLine(True)
                self.titleView.setEllipsize(TextUtils.TruncateAt.MIDDLE)
            self.titleView.setGravity(Gravity.CENTER_VERTICAL)
            self.containerView.addView(self.titleView, _create_frame(-1, -2 if self.multipleLinesTitle else 48))
            top_offset += 48
        if self.customView is not None:
            parent = self.customView.getParent()
            if parent is not None:
                parent.removeView(self.customView)
            self.containerView.addView(self.customView, _create_frame(-1, -2, self.customViewGravity, 0, top_offset, 0, 0))
        elif self.items is not None:
            for index in range(len(self.items)):
                if self.items[index] is None:
                    continue
                cell = BottomSheetCell(context, self.cellType, self.resourcesProvider)
                cell.setTextAndIcon(self.items[index], self.itemIcons[index] if self.itemIcons is not None else 0, None, self.bigTitle)
                self.containerView.addView(cell, _create_frame(-1, 48, Gravity.LEFT | Gravity.TOP, 0, top_offset, 0, 0))
                top_offset += 48
                cell.setTag(index)
                cell.setOnClickListener(lambda view: self.dismissWithButtonClick(int(view.getTag())))
                self.itemViews.append(cell)
        self.setContentView(self.container, FrameLayout.LayoutParams(-1, -1))
        attributes = self.getWindow().getAttributes()
        attributes.width = -1
        attributes.height = -1
        attributes.gravity = Gravity.TOP | Gravity.LEFT
        attributes.dimAmount = (self.dimBehindAlpha / 255.0) if self.dimBehind else 0.0
        self.getWindow().setAttributes(attributes)

    def show(self):
        self.dismissed = False
        Dialog.show(self)
        return self

    def animate_in(self, frame, content):
        from onegram.emulation.android_view_animation import DecelerateInterpolator
        sheet = self.containerView
        frame.setAlpha(0.0)
        if self.delegate is not None:
            _call(self.delegate, 'onOpenAnimationStart')

        def opened():
            if self.delegate is not None:
                _call(self.delegate, 'onOpenAnimationEnd')
            self.onOpenAnimationEnd()

        def start():
            sheet.setTranslationY(sheet.getMeasuredHeight() or _dp(400))
            sheet.setVisibility(View.VISIBLE)
            frame.animate().alpha(1.0).setDuration(200).start()
            sheet.animate().translationY(0.0).setDuration(250).setInterpolator(DecelerateInterpolator()).withEndAction(opened).start()
        sheet.post(start)

    def onOpenAnimationEnd(self):
        pass

    def animate_out(self, frame, content, finish):
        from onegram.emulation.android_view_animation import AccelerateInterpolator
        sheet = self.containerView
        frame.animate().alpha(0.0).setDuration(180).start()
        sheet.animate().translationY(float(sheet.getMeasuredHeight() + _dp(10))).setDuration(180).setInterpolator(AccelerateInterpolator()).withEndAction(finish).start()

    def canDismiss(self):
        return self.delegate is None or bool(_call(self.delegate, 'canDismiss'))

    def dismissWithButtonClick(self, item):
        if self.dismissed:
            return
        if self.onClickListener is not None:
            _call(self.onClickListener, 'onClick', self, int(item))
        self.dismiss()

    def dismiss(self, *arguments):
        if self.dismissed or not self.canDismiss():
            return
        self.dismissed = True
        if self.onHideListener is not None:
            _call(self.onHideListener, 'onDismiss', self)
        Dialog.dismiss(self)

    def dismissInternal(self):
        Dialog.dismiss(self)

    def release(self):
        self.dismissInternal()


@java_class('org.telegram.ui.ActionBar.BottomSheet$Builder')
class Builder(JavaObject):
    CELL_TYPE_CALL = 4

    def __init__(self, context, *arguments):
        need_focus = False
        resources_provider = None
        background = None
        for argument in arguments:
            if isinstance(argument, bool):
                need_focus = argument
            elif isinstance(argument, int):
                background = argument
            elif argument is not None:
                resources_provider = argument
        self.bottomSheet = BottomSheet(context, need_focus, resources_provider)
        if background is not None:
            self.bottomSheet.setBackgroundColor(background)
            self.bottomSheet.fixNavigationBar(background)
        else:
            self.bottomSheet.fixNavigationBar()

    def setItems(self, items, *arguments):
        icons, listener = (None, arguments[0]) if len(arguments) == 1 else arguments
        self.bottomSheet.items = items
        self.bottomSheet.itemIcons = icons
        self.bottomSheet.onClickListener = listener
        return self

    def setCustomView(self, view, gravity=None):
        self.bottomSheet.customView = view
        if gravity is not None:
            self.bottomSheet.customViewGravity = int(gravity)
        return self

    def getCustomView(self):
        return self.bottomSheet.customView

    def setTitle(self, title, big=False):
        self.bottomSheet.title = title
        self.bottomSheet.bigTitle = bool(big)
        return self

    def selectedPos(self, position):
        self.bottomSheet.selectedPos = position
        return self

    def setCellType(self, cell_type):
        self.bottomSheet.cellType = int(cell_type)
        return self

    def setTitleMultipleLines(self, value):
        self.bottomSheet.multipleLinesTitle = bool(value)
        return self

    def create(self):
        return self.bottomSheet

    def setDimBehind(self, value):
        self.bottomSheet.dimBehind = bool(value)
        return self.bottomSheet

    def show(self):
        self.bottomSheet.show()
        return self.bottomSheet

    def setTag(self, tag):
        self.bottomSheet.tag = int(tag)
        return self

    def setUseHardwareLayer(self, value):
        self.bottomSheet.useHardwareLayer = bool(value)
        return self

    def setDelegate(self, delegate):
        self.bottomSheet.setDelegate(delegate)
        return self

    def setApplyTopPadding(self, value):
        self.bottomSheet.applyTopPadding = bool(value)
        return self

    def setApplyBottomPadding(self, value):
        self.bottomSheet.applyBottomPadding = bool(value)
        return self

    def getDismissRunnable(self):
        return self.bottomSheet.dismissRunnable

    def setUseFullWidth(self, value):
        self.bottomSheet.fullWidth = bool(value)
        return self.bottomSheet

    def setUseFullscreen(self, value):
        self.bottomSheet.isFullscreen = bool(value)
        return self.bottomSheet

    def setOnPreDismissListener(self, listener):
        self.bottomSheet.setOnHideListener(listener)
        return self


BottomSheet.Builder = Builder
