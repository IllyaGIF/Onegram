from onegram.emulation import android_resources
from onegram.emulation.android_resources import R
from onegram.emulation.android_text_layout import Layout, TextPaint
from onegram.emulation.android_text_static import StaticLayout
from onegram.emulation.telegram_messenger import LocaleController
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
from onegram.emulation.android_graphics_rect import Rect, RectF
from onegram.emulation.android_view import Gravity, MeasureSpec, MotionEvent, View, _call_listener
from onegram.emulation.android_widget import FrameLayout, LinearLayout, TextView
from onegram.emulation.java_lang_core import Enum, define_enum, utf16
from onegram.emulation.telegram_cells import _dp
from onegram.emulation.telegram_components import LayoutHelper
from onegram.emulation.telegram_recycler import Holder, LinearLayoutManager, OnScrollListener, RecyclerListView, SelectionAdapter
from onegram.emulation.telegram_theme import color_by_name
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, array_type, java_class, java_interface, signature


@java_class('org.telegram.ui.ActionBar.SimpleTextView')
class SimpleTextView(View):
    def __init__(self, context):
        View.__init__(self, context)
        self.text = ''
        self.textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG)
        self.textPaint.setTextSize(_dp(14))
        self.gravity = Gravity.TOP | Gravity.START
        self.leftDrawable = None
        self.rightDrawable = None
        self.rightPadding = 0
        self.setWillNotDraw(False)

    def setText(self, text, *arguments):
        self.text = str(text or '')
        self.requestLayout()
        self.invalidate()
        return True

    def getText(self):
        return self.text

    def setTextSize(self, *arguments):
        self.textPaint.setTextSize(_dp(arguments[-1]))
        self.requestLayout()
        self.invalidate()

    def setTextSizePx(self, value):
        self.textPaint.setTextSize(value)
        self.requestLayout()
        self.invalidate()

    def setTextColor(self, color):
        self.textPaint.setColor(color)
        self.invalidate()

    def getCurrentTextColor(self):
        return self.textPaint.getColor()

    def getPaint(self):
        return self.textPaint

    def setTypeface(self, typeface):
        self.textPaint.setTypeface(typeface)
        self.requestLayout()
        self.invalidate()

    def setGravity(self, gravity):
        self.gravity = int(gravity)
        self.invalidate()

    def getGravity(self):
        return self.gravity

    def getTextWidth(self):
        return self.textPaint.measureText(self.text)

    def getTextSize(self):
        return self.textPaint.getTextSize()

    def getExactWidth(self):
        return self.getTextWidth() + self.getPaddingLeft() + self.getPaddingRight() + self.rightPadding

    def getRightDrawableX(self):
        return self.rightDrawable.getBounds().left if self.rightDrawable is not None else 0

    def getRightDrawableY(self):
        return self.rightDrawable.getBounds().top if self.rightDrawable is not None else 0

    def getTextHeight(self):
        metrics = self.textPaint.getFontMetrics()
        return int(metrics.descent - metrics.ascent + 0.5)

    def getLineHeight(self):
        return self.getTextHeight()

    def setLeftDrawable(self, drawable):
        self.leftDrawable = android_resources.drawable(drawable) if isinstance(drawable, int) else drawable
        self.requestLayout()
        self.invalidate()

    def setRightDrawable(self, drawable):
        self.rightDrawable = android_resources.drawable(drawable) if isinstance(drawable, int) else drawable
        self.requestLayout()
        self.invalidate()

    def getRightDrawable(self):
        return self.rightDrawable

    def setRightPadding(self, value):
        self.rightPadding = int(value)
        self.requestLayout()

    def onMeasure(self, width_spec, height_spec):
        width = self.getTextWidth() + self.getPaddingLeft() + self.getPaddingRight() + self.rightPadding
        height = self.getTextHeight() + self.getPaddingTop() + self.getPaddingBottom()
        for drawable in (self.leftDrawable, self.rightDrawable):
            if drawable is not None:
                width += max(0, drawable.getIntrinsicWidth()) + _dp(4)
                height = max(height, drawable.getIntrinsicHeight())
        self.setMeasuredDimension(View.resolveSize(int(width + 0.5), width_spec), View.resolveSize(int(height + 0.5), height_spec))

    def onDraw(self, canvas):
        paint = self.textPaint
        metrics = paint.getFontMetrics()
        left, right = self.getPaddingLeft(), self.getWidth() - self.getPaddingRight() - self.rightPadding
        vertical = self.gravity & Gravity.VERTICAL_GRAVITY_MASK
        height = metrics.descent - metrics.ascent
        top = (self.getHeight() - height) / 2 if vertical == Gravity.CENTER_VERTICAL else self.getHeight() - self.getPaddingBottom() - height if vertical == Gravity.BOTTOM else self.getPaddingTop()
        horizontal = Gravity.getAbsoluteGravity(self.gravity, self.getLayoutDirection()) & Gravity.HORIZONTAL_GRAVITY_MASK
        width = self.getTextWidth()
        x = right - width if horizontal == Gravity.RIGHT else (left + right - width) / 2 if horizontal == Gravity.CENTER_HORIZONTAL else left
        for drawable, position in ((self.leftDrawable, x - _dp(4)), (self.rightDrawable, x + width + _dp(4))):
            if drawable is not None:
                size = max(0, drawable.getIntrinsicWidth())
                start = position - size if drawable is self.leftDrawable else position
                y = int((self.getHeight() - drawable.getIntrinsicHeight()) / 2)
                drawable.setBounds(int(start), y, int(start + size), y + drawable.getIntrinsicHeight())
                drawable.draw(canvas)
        canvas.drawText(self.text, float(x), float(top - metrics.ascent), paint)


@java_class('org.telegram.ui.ActionBar.DrawerLayoutContainer')
class DrawerLayoutContainer(FrameLayout):
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        self.drawerLayout = None
        self.parentActionBarLayout = None
        self.allowOpenDrawer = True
        self.drawerOpened = False
        self.drawerPosition = 0.0

    def setParentActionBarLayout(self, layout):
        self.parentActionBarLayout = layout

    def setDrawerLayout(self, layout):
        if self.drawerLayout is not None and self.drawerLayout.getParent() is self:
            self.removeView(self.drawerLayout)
        self.drawerLayout = layout
        if layout is not None:
            self.addView(layout)
            layout.setVisibility(View.GONE)

    def setAllowOpenDrawer(self, value, animated):
        self.allowOpenDrawer = bool(value)
        if not value:
            self.closeDrawer(not animated)

    def openDrawer(self, fast):
        if self.allowOpenDrawer and self.drawerLayout is not None:
            self.drawerOpened = True
            self.drawerLayout.setVisibility(View.VISIBLE)
            self.setDrawerPosition(self.drawerLayout.getMeasuredWidth())

    def closeDrawer(self, fast):
        self.drawerOpened = False
        self.setDrawerPosition(0)
        if self.drawerLayout is not None:
            self.drawerLayout.setVisibility(View.GONE)

    def isDrawerOpened(self):
        return self.drawerOpened

    def setDrawerPosition(self, value):
        self.drawerPosition = float(value)
        if self.drawerLayout is not None:
            self.drawerLayout.setTranslationX(self.drawerPosition - self.drawerLayout.getMeasuredWidth())
        self.invalidate()

    def getDrawerPosition(self):
        return self.drawerPosition

    def onDraw(self, canvas):
        FrameLayout.onDraw(self, canvas)

    def drawChild(self, canvas, child, drawing_time):
        return FrameLayout.drawChild(self, canvas, child, drawing_time)

    def dispatchDraw(self, canvas):
        FrameLayout.dispatchDraw(self, canvas)


@java_class('org.telegram.ui.Components.Text')
class Text(JavaObject):
    @signature('java.lang.CharSequence', 'float', 'android.graphics.Typeface')
    def __init__(self, text, size, typeface=None):
        self.paint = size if isinstance(size, TextPaint) else TextPaint(Paint.ANTI_ALIAS_FLAG)
        if not isinstance(size, TextPaint):
            self.paint.setTextSize(_dp(size))
            self.paint.setTypeface(typeface)
        self.maxWidth = 9999.0
        self.maxLines = 1
        self.alignment = Layout.Alignment.ALIGN_NORMAL
        self.lineSpacingAdd = 0.0
        self.layout = None
        self.setText(text)

    def setText(self, text):
        value = str(text or '')
        if self.maxLines == 1:
            value = value.replace('\n', ' ')
        self.layout = (StaticLayout.Builder.obtain(value, 0, len(utf16(value)), self.paint, max(1, int(self.maxWidth)))
                       .setAlignment(self.alignment).setMaxLines(self.maxLines).setLineSpacing(self.lineSpacingAdd, 1.0)
                       .setIncludePad(False).build())
        self.width = self.layout.getWidth() if self.alignment == Layout.Alignment.ALIGN_CENTER else self.calculateRealWidth()
        self.left = 0.0 if self.alignment == Layout.Alignment.ALIGN_CENTER else min(self.layout.getLineLeft(index) for index in range(self.layout.getLineCount()))

    def __str__(self):
        return str(self.getText())

    def calculateRealWidth(self):
        return max(self.layout.getLineWidth(index) for index in range(self.layout.getLineCount()))

    def multiline(self, max_lines):
        self.maxLines = int(max_lines)
        self.setText(self.getText())
        return self

    def isMultiline(self):
        return self.maxLines > 1

    def align(self, alignment):
        if self.alignment != alignment:
            self.alignment = alignment
            self.setText(self.getText())
        return self

    def lineSpacing(self, addition):
        if self.lineSpacingAdd != addition:
            self.lineSpacingAdd = float(addition)
            self.setText(self.getText())
        return self

    def setMaxWidth(self, width):
        if self.maxWidth != width:
            self.maxWidth = float(width)
            self.setText(self.getText())
        return self

    def setTextSizePx(self, size):
        self.paint.setTextSize(size)
        self.setText(self.getText())
        return self

    def setColor(self, color):
        self.paint.setColor(color)
        return self

    def setAlpha(self, alpha):
        self.paint.setAlpha(alpha)
        return self

    def getTextSize(self):
        return self.paint.getTextSize()

    def getFontMetricsInt(self):
        return self.paint.getFontMetricsInt()

    def getLineCount(self):
        return self.layout.getLineCount()

    def getLayout(self):
        return self.layout

    def getWidth(self):
        return self.width

    def getCurrentWidth(self):
        return self.width

    def getHeight(self):
        return float(self.layout.getHeight())

    def getText(self):
        return self.layout.getText()

    def isEmpty(self):
        return not self.getText()

    def draw(self, canvas, *arguments):
        x, cy, alpha = 0.0, 0.0, 1.0
        if len(arguments) == 1:
            self.paint.setColor(arguments[0])
        elif len(arguments) >= 2:
            x, cy = arguments[:2]
            if len(arguments) == 4:
                self.paint.setColor(arguments[2])
                alpha = arguments[3]
            elif len(arguments) == 3:
                alpha = arguments[2]
            if not self.isMultiline():
                cy -= self.getHeight() / 2
        saved = canvas.save()
        previous_alpha = self.paint.getAlpha()
        try:
            self.paint.setAlpha(round(previous_alpha * alpha))
            canvas.translate(float(x - self.left), float(cy))
            self.layout.draw(canvas)
        finally:
            self.paint.setAlpha(previous_alpha)
            canvas.restoreToCount(saved)


@java_class('org.telegram.ui.Components.ProfileActionsView$ActionButton')
class ActionButton(Enum):
    pass


define_enum(ActionButton, ('MESSAGE', 'NOTIFICATION_MUTE', 'NOTIFICATION_UNMUTE', 'DISCUSS', 'GIFT', 'SHARE', 'CALL', 'VIDEO', 'JOIN', 'REPORT', 'LEAVE', 'VOICE_CHAT', 'STREAM', 'STORY', 'STOP', 'SET_PHOTO', 'EDIT_USERNAME', 'EDIT_INFO', 'SETTINGS'))
for _button, _title, _filled, _outline in zip(ActionButton.values(),
    ('ProfileActionsMessage', 'ProfileButtonMute', 'ProfileButtonUnmute', 'ProfileActionsDiscuss', 'ProfileActionsGift', 'ProfileActionsShare', 'ProfileActionsCall', 'ProfileActionsVideo', 'ProfileActionsJoin', 'ProfileActionsReport', 'ProfileActionsLeave', 'ProfileActionsVoiceChat', 'ProfileActionsLiveStream', 'ProfileActionsAddStory', 'ProfileActionsStop', 'ProfileActionsEditPhoto2', 'ProfileActionsEditUsername', 'ProfileActionsEditInfo', 'Settings'),
    ('filled_profile_message_24', 'filled_profile_mute_24', 'filled_profile_unmute_24', 'filled_profile_message_24', 'gift', 'action_share', 'filled_profile_call_24', 'filled_profile_video_24', 'filled_profile_member_24', 'report', 'leave', 'live_stream', 'live_stream', 'filled_profile_story', 'filled_profile_stop_24', 'filled_profile_photo', 'filled_profile_edit_24', 'filled_profile_edit_24', 'filled_profile_settings'),
    ('outline_profile_message_24', 'outline_profile_mute_24', 'outline_profile_unmute_24', 'outline_profile_message_24', 'input_gift_s', 'msg_share', 'outline_profile_call_24', 'outline_profile_video_24', 'outline_profile_member_24', 'msg_report', 'leave', 'live_stream', 'live_stream', 'outline_profile_story', 'outline_profile_stop_24', 'outline_profile_photo', 'outline_profile_edit_24', 'outline_profile_edit_24', 'outline_profile_settings')):
    _button.title = android_resources.identifier(_title, 'string')
    _button.filledIcon = android_resources.identifier(_filled, 'drawable')
    _button.outlineIcon = android_resources.identifier(_outline, 'drawable')



@java_class('org.telegram.ui.Components.ProfileActionsView$Action')
class Action(JavaObject):
    __java_instance_fields__ = {'this$0': 'org.telegram.ui.Components.ProfileActionsView'}

    @signature('org.telegram.ui.Components.ProfileActionsView', 'org.telegram.ui.Components.ProfileActionsView$ActionButton')
    def __init__(self, parent, button=None):
        setattr(self, 'this$0', parent)
        self.key = button.ordinal() if button is not None else 0
        self.rect = RectF()
        self.prevRect = RectF()
        self.bounds = Rect()
        self.textScale = 1.0
        self.iconScale = 1.0
        self.iconTranslationY = 0
        self.isDeleted = False
        self.isLoading = False
        self.drawableFilled = None
        self.drawableOutline = None
        self.drawableAnimated = None
        self.text = Text('', 11).multiline(3).align(Layout.Alignment.ALIGN_CENTER)
        if button is not None:
            self.update(button)

    def setBounds(self, left, top, right, bottom):
        self.bounds.set(left, top, right, bottom)
        for drawable in (self.drawableFilled, self.drawableOutline, self.drawableAnimated):
            if drawable is not None:
                drawable.setBounds(self.bounds)

    def setText(self, value):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        self.text = Text(value, 11, AndroidUtilities.bold()).multiline(3).align(Layout.Alignment.ALIGN_CENTER)

    def update(self, button):
        self.setText(LocaleController.getString(button.title))
        self.drawableFilled = android_resources.drawable(button.filledIcon)
        self.drawableOutline = android_resources.drawable(button.outlineIcon)

    def getAlpha(self):
        return 0.0 if self.isDeleted else 1.0

    def getScale(self):
        return 1.0

    def delete(self):
        self.isDeleted = True


@java_interface('org.telegram.ui.Components.ProfileActionsView$OnActionClickListener')
class OnActionClickListener(JavaObject):
    def onClick(self, key):
        pass


@java_class('org.telegram.ui.Components.ProfileActionsView')
class ProfileActionsView(View):
    MODE_USER = 0
    MODE_CHANNEL = 1
    MODE_BOT = 2
    MODE_GROUP = 3
    MODE_FORUM = 4
    MODE_TOPIC = 5
    MODE_MY_PROFILE = 6
    KEY_MESSAGE = 0
    KEY_NOTIFICATION = 1
    KEY_DISCUSS = 2
    KEY_GIFT = 3
    KEY_SHARE = 4
    KEY_CALL = 5
    KEY_VIDEO = 6
    KEY_JOIN = 7
    KEY_REPORT = 8
    KEY_LEAVE = 9
    KEY_VOICE_CHAT = 10
    KEY_STREAM = 11
    KEY_STORY = 12
    KEY_STOP = 13
    KEY_SET_PHOTO = 14
    KEY_EDIT_USERNAME = 15
    KEY_EDIT_INFO = 16
    KEY_SETTINGS = 17

    def __init__(self, context, height):
        View.__init__(self, context)
        self.mode = self.MODE_USER
        self.myProfile = False
        self.actions = ArrayList()
        self._enabled = set()
        self.isApplying = False
        self._height = int(height)
        self.xpadding = float(_dp(14))
        self.ypadding = float(_dp(12))
        self.top = float(_dp(8))
        self.textPadding = float(_dp(4))
        self.activeCount = 0
        self.targetHeight = int(height - self.ypadding - self.top)
        self.currentHeight = float(height)
        self.clipHeight = -1.0
        self.textColor = color_by_name('actionBarDefaultTitle')
        self.lastColorFilter = None
        self.lastColorFilterColor = None
        self.onActionClickListener = None
        self.isNotificationsEnabled = True
        self.parentExpanded = 0.0
        self.actionsColor = color_by_name('actionBarDefault')
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.setWillNotDraw(False)

    def setOnActionClickListener(self, listener):
        self.onActionClickListener = listener

    def setParentExpanded(self, value):
        self.parentExpanded = float(value)
        self.invalidate()

    def setActionsColor(self, color, has_color_by_id):
        self.actionsColor = int(color)
        self.hasColorById = bool(has_color_by_id)
        self.invalidate()

    def getRoundRadius(self):
        return float(_dp(12))

    def beginApplyingActions(self):
        self.isApplying = True

    def set(self, key, enabled):
        if enabled:
            self._enabled.add(int(key))
        else:
            self._enabled.discard(int(key))
        self.applyVisibleActions()

    def setNotifications(self, enabled):
        self.isNotificationsEnabled = bool(enabled)
        self.commitActions()

    def addCameraAction(self):
        self.set(self.KEY_SET_PHOTO, True)

    def addEditInfo(self):
        self.set(self.KEY_EDIT_INFO, True)

    def addSettings(self):
        self.set(self.KEY_SETTINGS, True)

    def commitActions(self):
        self.isApplying = False
        self.applyVisibleActions()

    @signature(returns='void')
    def applyVisibleActions(self):
        if self.isApplying:
            return
        by_key = {action.key: action for action in self.actions}
        self.actions.clear()
        keys = []
        def available(key):
            if key in self._enabled:
                keys.append(key)
        if self.mode == self.MODE_MY_PROFILE:
            for key in (self.KEY_SET_PHOTO, self.KEY_EDIT_USERNAME, self.KEY_EDIT_INFO, self.KEY_SETTINGS):
                available(key)
        elif self.mode in (self.MODE_USER, self.MODE_BOT, self.MODE_TOPIC):
            for key in (self.KEY_MESSAGE, self.KEY_NOTIFICATION):
                available(key)
            if self.mode == self.MODE_USER:
                for key in (self.KEY_CALL, self.KEY_VIDEO):
                    available(key)
            elif self.mode == self.MODE_BOT:
                available(self.KEY_SHARE)
                available(self.KEY_STOP)
        else:
            joining = self.KEY_JOIN in self._enabled
            if joining:
                available(self.KEY_JOIN)
            elif self.mode != self.MODE_CHANNEL:
                available(self.KEY_MESSAGE)
            else:
                available(self.KEY_VOICE_CHAT)
                if self.KEY_VOICE_CHAT not in keys:
                    available(self.KEY_STREAM)
            available(self.KEY_NOTIFICATION)
            if self.mode == self.MODE_CHANNEL:
                if not joining:
                    available(self.KEY_DISCUSS)
                if self.KEY_STORY not in self._enabled:
                    available(self.KEY_SHARE)
            if joining:
                keys.append(self.KEY_REPORT)
            else:
                if self.mode != self.MODE_CHANNEL:
                    available(self.KEY_VOICE_CHAT)
                    if self.KEY_VOICE_CHAT not in keys:
                        available(self.KEY_STREAM)
                available(self.KEY_STORY)
                if self.mode != self.MODE_CHANNEL or self.KEY_STORY not in keys:
                    available(self.KEY_LEAVE)
        for key in keys:
            enum_index = key + 1 if key >= 2 else key
            if key == self.KEY_NOTIFICATION and not self.isNotificationsEnabled:
                enum_index = 2
            button = ActionButton.values()[enum_index]
            action = by_key.get(key)
            if action is None:
                action = Action(self, button)
            else:
                action.update(button)
            action.key = key
            self.actions.add(action)
        self.activeCount = len(self.actions)
        self.requestLayout()
        self.invalidate()

    def updatePosition(self, y, new_height):
        self.currentHeight = float(new_height)
        self.setTranslationY(y)
        self.invalidate()

    def onMeasure(self, width_spec, height_spec):
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), self._height)

    def onLayout(self, changed, left, top, right, bottom):
        self._layout_actions(right - left)

    def _layout_actions(self, width):
        count = sum(not action.isDeleted for action in self.actions)
        self.activeCount = count
        spacing = self.xpadding / 2
        item_width = (width - self.xpadding * 2 - spacing * max(0, count - 1)) / max(1, count)
        left = self.xpadding
        height = max(0.0, self.currentHeight - self.ypadding - self.top)
        for action in self.actions:
            if action.isDeleted:
                continue
            action.prevRect.set(action.rect)
            action.rect.set(left, self.top, left + item_width, self.top + height)
            left += item_width + spacing
            self.updateBounds(action)

    def updateBounds(self, action):
        action.text.setMaxWidth(max(1, action.rect.width() - _dp(2)))
        lines = action.text.getLineCount()
        action.textScale = 0.75 if lines >= 3 else 0.85 if lines >= 2 else 1.0
        drawable_top = max(0, (self.targetHeight - action.text.getHeight() * action.textScale) / 3 + _dp(1.33))
        cx = action.rect.centerX()
        action.setBounds(int(cx - _dp(12)), int(drawable_top), int(cx + _dp(12)), int(drawable_top + _dp(24)))

    def onDraw(self, canvas):
        if self.clipHeight >= 0:
            bottom = self.clipHeight - self.getY()
            if bottom <= 0:
                return
            canvas.clipRect(0.0, 0.0, float(self.getWidth()), bottom)
        self._layout_actions(self.getWidth())
        height = max(0.0, self.currentHeight - self.ypadding - self.top)
        fraction = min(1.0, height / self.targetHeight) if self.targetHeight > 0 else 0.0
        background_alpha = max(0.0, min(1.0, (fraction - 0.2) / 0.8))
        content_alpha = max(0.0, min(1.0, (fraction - 0.4) / 0.6))
        paint = self._paint
        for action in self.actions:
            if action.isDeleted:
                continue
            paint.setColor(self.actionsColor)
            paint.setAlpha(round(255 * background_alpha * action.getAlpha()))
            canvas.drawRoundRect(action.rect, self.getRoundRadius(), self.getRoundRadius(), paint)
        for action in self.actions:
            if content_alpha > 0:
                self.drawAction(canvas, action, fraction, content_alpha)

    def dispatchDraw(self, canvas):
        View.dispatchDraw(self, canvas)

    @signature('android.graphics.Canvas', 'org.telegram.ui.Components.ProfileActionsView$Action', 'float', 'float')
    def drawAction(self, canvas, action, fraction, alpha):
        if action is None or action.isDeleted:
            return
        from onegram.emulation.android_os import Build
        from onegram.emulation.telegram_messenger import AndroidUtilities
        light = AndroidUtilities.computePerceivedBrightness(self.actionsColor) > 0.72
        white = 1.0 if not light else max(0.0, min(1.0, (self.parentExpanded - 0.75) / 0.25))
        if light and Build.VERSION.SDK_INT < 31:
            white = 0.0
        component = round(255 * white)
        self.textColor = 0xff000000 | component << 16 | component << 8 | component
        if self.lastColorFilterColor != self.textColor:
            self.lastColorFilterColor = self.textColor
            self.lastColorFilter = PorterDuffColorFilter(self.textColor, PorterDuff.Mode.SRC_IN)
        paint = self._paint
        saved = canvas.save()
        try:
            canvas.scale(fraction, fraction, action.rect.centerX(), action.rect.centerY())
            canvas.clipRect(action.rect)
            self.updateBounds(action)
            paint.setAlpha(round(255 * alpha * action.getAlpha()))
            text_y = action.bounds.bottom + action.bounds.top - action.text.getHeight() * action.textScale / 2 - _dp(4.66)
            text_saved = canvas.save()
            canvas.scale(action.textScale, action.textScale, action.rect.centerX(), text_y + action.text.getHeight() * action.textScale / 2)
            action.text.draw(canvas, action.rect.centerX() - action.text.getWidth() / 2, text_y, self.textColor, alpha * action.getAlpha())
            canvas.restoreToCount(text_saved)
            canvas.translate(0.0, float(action.iconTranslationY))
            canvas.scale(action.iconScale, action.iconScale, action.bounds.centerX(), action.bounds.centerY())
            if action.drawableAnimated is not None:
                self.drawActionDrawable(canvas, action.drawableAnimated, alpha)
            else:
                self.drawActionDrawable(canvas, action.drawableOutline, (1.0 - white) * alpha)
                self.drawActionDrawable(canvas, action.drawableFilled, white * alpha)
        finally:
            canvas.restoreToCount(saved)

    def drawActionDrawable(self, canvas, drawable, alpha):
        if drawable is not None:
            previous = drawable.getAlpha()
            drawable.setColorFilter(self.lastColorFilter)
            drawable.setAlpha(round(255 * alpha))
            try:
                drawable.draw(canvas)
            finally:
                drawable.setAlpha(previous)

    def onTouchEvent(self, event):
        if event.getActionMasked() == MotionEvent.ACTION_UP:
            action = next((action for action in self.actions if action.rect.contains(event.getX(), event.getY())), None)
            if action is not None and self.onActionClickListener is not None:
                _call_listener(self.onActionClickListener, 'onClick', action.key)
                return True
        return event.getActionMasked() in (MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE)


@java_class('org.telegram.ui.Components.SharedMediaLayout$ScrollSlidingTextTabStripInner')
class ScrollSlidingTextTabStripInner(LinearLayout):
    def __init__(self, context):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)
        self._tabs = []
        self._selected = 0
        self._delegate = None

    def addTextTab(self, identifier, text):
        label = SimpleTextView(self.getContext())
        label.setText(text)
        label.setGravity(Gravity.CENTER)
        label.setTextSize(1, 13)
        label.setOnClickListener(lambda view: self.selectTabWithId(identifier, 1.0))
        self._tabs.append((int(identifier), label))
        self.addView(label, LayoutHelper.createLinear(0, 48, 1.0))
        self._update_colors()

    def setDelegate(self, delegate):
        self._delegate = delegate

    def getCurrentTabId(self):
        return self._selected

    def selectTabWithId(self, identifier, progress):
        if not any(value == int(identifier) for value, _ in self._tabs):
            return
        self._selected = int(identifier)
        self._update_colors()
        if self._delegate is not None:
            _call_listener(self._delegate, 'onPageSelected', self._selected, True)

    def _update_colors(self):
        for identifier, label in self._tabs:
            label.setTextColor(color_by_name('windowBackgroundWhiteBlueText' if identifier == self._selected else 'windowBackgroundWhiteGrayText2'))

    def onDraw(self, canvas):
        LinearLayout.onDraw(self, canvas)

    def dispatchDraw(self, canvas):
        LinearLayout.dispatchDraw(self, canvas)


@java_class('org.telegram.ui.Components.SharedMediaLayout$SharedMediaData')
class SharedMediaData(JavaObject):
    def __init__(self):
        self.messages = ArrayList()
        self.totalCount = array_type('int')([0, 0])
        self.loading = False
        self.endReached = array_type('boolean')([False, True])
        self.max_id = array_type('int')([2147483647, 2147483647])
        self._loaded = False
        from onegram.emulation.android_util import SparseArray
        self.messagesDict = [SparseArray(), SparseArray()]
        self.sections = ArrayList()
        self.fastScrollPeriods = ArrayList()
        self.min_id = 0
        self.startReached = True
        self.requestIndex = 0

    def setTotalCount(self, count):
        self.totalCount[0] = int(count)

    def getTotalCount(self):
        return sum(self.totalCount)


class _MediaAdapter(SelectionAdapter):
    def __init__(self, layout):
        SelectionAdapter.__init__(self)
        self.layout = layout

    def getItemCount(self):
        return len(self.layout._items())

    def onCreateViewHolder(self, parent, view_type):
        from onegram.emulation.telegram_cells import TextCell
        return Holder(TextCell(parent.getContext()))

    def onBindViewHolder(self, holder, position):
        message = self.layout._items()[position]
        holder.itemView.setTextAndValueAndIcon(str(message.messageText or ''), str(message.getId()), 0, position + 1 < self.getItemCount())


class _MediaScrollListener(OnScrollListener):
    def __init__(self, layout):
        self.layout = layout

    def onScrolled(self, recycler, dx, dy):
        manager = recycler.getLayoutManager()
        if dy > 0 and manager.findLastVisibleItemPosition() >= recycler.getAdapter().getItemCount() - 5:
            self.layout.loadMedia(self.layout.getCurrentTab(), True)


@java_class('org.telegram.ui.Components.SharedMediaLayout$MediaPage')
class MediaPage(FrameLayout):
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        self.selectedType = 0
        self.listView = RecyclerListView(context)
        self.addView(self.listView, LayoutHelper.createFrame(-1, -1))


@java_class('org.telegram.ui.Components.SharedMediaLayout')
class SharedMediaLayout(FrameLayout):
    TAB_PHOTOVIDEO = 0
    TAB_FILE = 1
    TAB_VOICE = 2
    TAB_LINKS = 3
    TAB_MUSIC = 4
    TAB_GIFS = 5

    def __init__(self, context, dialog_id, *arguments):
        FrameLayout.__init__(self, context)
        self.dialog_id = int(dialog_id)
        self.mediaPages = array_type(MediaPage)([MediaPage(context)])
        self.sharedMediaData = array_type(SharedMediaData)([SharedMediaData() for _ in range(6)])
        self.currentAccount = arguments[0].currentAccount if arguments else 0
        self._requests = {}
        self.scrollSlidingTextTabStrip = ScrollSlidingTextTabStripInner(context)
        for identifier, resource in enumerate((R.string.SharedMediaTab2, R.string.SharedFilesTab2, R.string.SharedVoiceTab2, R.string.SharedLinksTab2, R.string.SharedMusicTab2, R.string.SharedGIFsTab2)):
            self.scrollSlidingTextTabStrip.addTextTab(identifier, LocaleController.getString(resource))
        self.scrollSlidingTextTabStrip.setDelegate(lambda identifier, forward: self._select(identifier))
        self.addView(self.scrollSlidingTextTabStrip, LayoutHelper.createFrame(-1, 48, Gravity.TOP))
        self.listView = self.mediaPages[0].listView
        self.listView.setLayoutManager(LinearLayoutManager(context))
        self._adapter = _MediaAdapter(self)
        self.listView.setAdapter(self._adapter)
        self.listView.addOnScrollListener(_MediaScrollListener(self))
        self.addView(self.mediaPages[0], LayoutHelper.createFrame(-1, -1, Gravity.TOP, 0, 48, 0, 0))
        self.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        self._selected = 0
        self._click = None
        self.listView.setOnItemClickListener(self._open_message)
        self.emptyView = TextView(context)
        self.emptyView.setText(LocaleController.getString(R.string.NoMedia))
        self.emptyView.setGravity(Gravity.CENTER)
        self.emptyView.setTextColor(color_by_name('windowBackgroundWhiteGrayText2'))
        self.addView(self.emptyView, LayoutHelper.createFrame(-1, 64, Gravity.TOP, 0, 48, 0, 0))

    def _items(self):
        return list(self.sharedMediaData[self._selected].messages)

    def _select(self, identifier):
        self._selected = int(identifier)
        self.mediaPages[0].selectedType = self._selected
        self._adapter.notifyDataSetChanged()
        self._update_empty()
        if self.isAttachedToWindow():
            self.loadMedia(self._selected, False)

    def _update_empty(self):
        data = self.sharedMediaData[self._selected]
        self.emptyView.setVisibility(View.GONE if data.messages else View.VISIBLE)
        self.emptyView.setText(LocaleController.getString(R.string.Loading if data.loading else R.string.NoMedia))

    def onAttachedToWindow(self):
        FrameLayout.onAttachedToWindow(self)
        self.loadMedia(self._selected, False)

    def onDetachedFromWindow(self):
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        connection = ConnectionsManager.getInstance(self.currentAccount)
        for token in self._requests.values():
            connection.cancelRequest(token, True)
        self._requests.clear()
        for data in self.sharedMediaData:
            data.loading = False
        FrameLayout.onDetachedFromWindow(self)

    def loadMedia(self, media_type, more=False):
        from onegram.emulation import telegram_core
        from onegram.emulation.telegram_messages import MessageObject, MessagesController
        from onegram.emulation.telegram_tgnet import ConnectionsManager, TLRPC
        from onegram.native import native_views
        media_type = int(media_type)
        data = self.sharedMediaData[media_type]
        if data.loading or data.endReached[0] or data._loaded and not more or not telegram_core.network_available():
            return
        filters = (TLRPC.TL_inputMessagesFilterPhotoVideo, TLRPC.TL_inputMessagesFilterDocument, TLRPC.TL_inputMessagesFilterVoice, TLRPC.TL_inputMessagesFilterUrl, TLRPC.TL_inputMessagesFilterMusic, TLRPC.TL_inputMessagesFilterGif)
        controller = MessagesController.getInstance(self.currentAccount)
        request = TLRPC.TL_messages_search()
        request.peer = controller.getInputPeer(self.dialog_id)
        request.q = ''
        request.filter = filters[media_type]()
        request.limit = 50
        request.offset_id = data.messages[-1].getId() if more and data.messages else 0
        data.loading = True
        self._update_empty()
        def complete(response, error):
            def apply():
                self._requests.pop(media_type, None)
                data.loading = False
                if response is not None:
                    controller.putUsers(response.users)
                    controller.putChats(response.chats)
                    known = {message.getId() for message in data.messages}
                    for message in response.messages:
                        if message.id not in known:
                            obj = MessageObject(self.currentAccount, message)
                            data.messages.add(obj)
                            data.messagesDict[0].put(message.id, obj)
                            known.add(message.id)
                    if data.messages:
                        data.max_id[0] = data.messages[-1].getId()
                    data.totalCount[0] = response.count if isinstance(response, (TLRPC.TL_messages_messagesSlice, TLRPC.TL_messages_channelMessages)) else len(data.messages)
                    data.endReached[0] = len(response.messages) < request.limit
                    data._loaded = True
                if media_type == self._selected:
                    self._adapter.notifyDataSetChanged()
                    self._update_empty()
            native_views.post(apply)
        try:
            self._requests[media_type] = ConnectionsManager.getInstance(self.currentAccount).sendRequest(request, complete)
        except Exception:
            data.loading = False
            self._update_empty()
            raise

    def _open_message(self, view, position):
        if self._click is not None:
            self._click(self._items()[position])

    def getThemedColor(self, key):
        from onegram.emulation.telegram_theme import Theme
        return Theme.getColor(key)

    def getCurrentTab(self):
        return self._selected

    def switchToTab(self, identifier):
        self.scrollSlidingTextTabStrip.selectTabWithId(identifier, 1.0)

    def getClosestTab(self):
        return self._selected

    def onMeasure(self, width_spec, height_spec):
        if MeasureSpec.getMode(height_spec) == MeasureSpec.UNSPECIFIED:
            height_spec = MeasureSpec.makeMeasureSpec(_dp(360), MeasureSpec.EXACTLY)
        FrameLayout.onMeasure(self, width_spec, height_spec)

    def onDraw(self, canvas):
        FrameLayout.onDraw(self, canvas)

    def dispatchDraw(self, canvas):
        FrameLayout.dispatchDraw(self, canvas)


ProfileActionsView.ActionButton = ActionButton
ProfileActionsView.OnActionClickListener = OnActionClickListener
SharedMediaLayout.ScrollSlidingTextTabStripInner = ScrollSlidingTextTabStripInner
SharedMediaLayout.SharedMediaData = SharedMediaData
SharedMediaLayout.MediaPage = MediaPage
