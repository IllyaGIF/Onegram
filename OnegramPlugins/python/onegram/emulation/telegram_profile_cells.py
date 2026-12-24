from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_resources import R
from onegram.emulation.telegram_messenger import LocaleController
from onegram.emulation.android_view import Gravity, MeasureSpec, View
from onegram.emulation.android_widget import FrameLayout, ImageView, TextView
from onegram.emulation.telegram_cells import _DividerMixin, _dp
from onegram.emulation.telegram_components import LayoutHelper
from onegram.emulation.telegram_image import AvatarDrawable, BackupImageView, ImageReceiver
from onegram.emulation.telegram_messages import ContactsController, MessagesController
from onegram.emulation.telegram_theme import color_by_name
from onegram.jvm import java_class, signature


@java_class('org.telegram.ui.Cells.UserCell')
class UserCell(FrameLayout, _DividerMixin):
    @signature('android.content.Context', 'int', 'int', 'boolean')
    def __init__(self, context, padding=6, name_length=0, checkbox=False):
        FrameLayout.__init__(self, context)
        self._init_divider()
        self.currentAccount = 0
        self.avatarImageView = BackupImageView(context)
        self.avatarDrawable = AvatarDrawable()
        self.nameTextView = TextView(context)
        self.nameTextView.setTextSize(1, 16)
        self.nameTextView.setSingleLine(True)
        self.statusTextView = TextView(context)
        self.statusTextView.setTextSize(1, 14)
        self.statusTextView.setSingleLine(True)
        self.addView(self.avatarImageView, LayoutHelper.createFrame(48, 48, Gravity.LEFT | Gravity.CENTER_VERTICAL, padding, 0, 0, 0))
        self.addView(self.nameTextView, LayoutHelper.createFrame(-1, 24, Gravity.TOP, padding + 60, 8, 16, 0))
        self.addView(self.statusTextView, LayoutHelper.createFrame(-1, 20, Gravity.TOP, padding + 60, 35, 16, 0))
        self.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        self.updateColors()

    def updateColors(self):
        self.nameTextView.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        self.statusTextView.setTextColor(color_by_name('windowBackgroundWhiteGrayText2'))

    def setData(self, value, name=None, status=None, res_id=0, divider=False):
        self.setDivider(divider)
        self.nameTextView.setText(name or ' '.join(filter(None, (getattr(value, 'first_name', ''), getattr(value, 'last_name', '')))))
        self.statusTextView.setText(status or '')
        if value is not None:
            self.avatarImageView.setForUserOrChat(value, self.avatarDrawable)
        self.invalidate()

    def setFromUItem(self, account, item, divider):
        self.currentAccount = int(account)
        identifier = int(getattr(item, 'dialogId', 0))
        controller = MessagesController.getInstance(self.currentAccount)
        user = controller.getUser(identifier) if identifier > 0 else None
        chat = controller.getChat(-identifier) if identifier < 0 else None
        title = getattr(item, 'text', None)
        self.setData(user or chat, title, getattr(item, 'subtext', None), 0, divider)

    def getNameTextView(self):
        return self.nameTextView

    def getStatusTextView(self):
        return self.statusTextView

    def getAvatarImageView(self):
        return self.avatarImageView

    def onMeasure(self, width_spec, height_spec):
        FrameLayout.onMeasure(self, width_spec, MeasureSpec.makeMeasureSpec(_dp(64) + int(self.needDivider), MeasureSpec.EXACTLY))

    def onDraw(self, canvas):
        self._draw_divider(canvas)


@java_class('org.telegram.ui.Cells.TextDetailCell')
class TextDetailCell(FrameLayout, _DividerMixin):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        self._init_divider()
        self.resourcesProvider = next((value for value in arguments if value is not None and not isinstance(value, (bool, int))), None)
        padding = arguments[0] if arguments and isinstance(arguments[0], int) and not isinstance(arguments[0], bool) else 23
        self.textView = TextView(context)
        self.textView.setTextSize(1, 16)
        self.valueTextView = TextView(context)
        self.valueTextView.setTextSize(1, 13)
        self.valueTextView.setTextColor(color_by_name('windowBackgroundWhiteGrayText2'))
        self.imageView = ImageView(context)
        self.addView(self.textView, LayoutHelper.createFrame(-1, -2, Gravity.TOP, padding, 10, padding, 0))
        self.addView(self.valueTextView, LayoutHelper.createFrame(-1, -2, Gravity.TOP, padding, 35, padding, 10))
        self.addView(self.imageView, LayoutHelper.createFrame(24, 24, Gravity.RIGHT | Gravity.CENTER_VERTICAL, 0, 0, padding, 0))
        self.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        self.updateColors()

    def setTextAndValue(self, text, value, *arguments):
        self.textView.setText(text)
        self.valueTextView.setText(value)
        self.setDivider(bool(arguments[-1]) if arguments else False)
        self.requestLayout()

    def setTextWithEmojiAndValue(self, text, value, divider):
        self.setTextAndValue(text, value, divider)

    def setImage(self, drawable, description=None):
        self.imageView.setImageDrawable(drawable)
        self.imageView.setContentDescription(description)

    def hasImage(self):
        return self.imageView.getDrawable() is not None

    def getImageView(self):
        return self.imageView

    def getTextView(self):
        return self.textView

    def getValueTextView(self):
        return self.valueTextView

    def setImageClickListener(self, listener):
        self.imageView.setOnClickListener(listener)

    def updateColors(self):
        self.textView.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        self.valueTextView.setTextColor(color_by_name('windowBackgroundWhiteGrayText2'))

    def onMeasure(self, width_spec, height_spec):
        FrameLayout.onMeasure(self, width_spec, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), max(_dp(64), self.getMeasuredHeight()) + int(self.needDivider))

    def onDraw(self, canvas):
        self._draw_divider(canvas)


@java_class('org.telegram.ui.Cells.AboutLinkCell')
class AboutLinkCell(TextDetailCell):
    def __init__(self, context, fragment, resources_provider=None):
        TextDetailCell.__init__(self, context, resources_provider)
        self.parentFragment = fragment
        self.oldText = None
        self.text = None
        self.parseLinks = False
        self.moreButtonDisabled = False
        self.collapsed = False
        self.gradientPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.gradientColor = color_by_name('windowBackgroundWhite')
        self.updateGradientColor(self.gradientColor)
        self.textView.setSingleLine(False)

    def setText(self, text, parse_links):
        self.setTextAndValue(text, None, parse_links)

    @signature('java.lang.String', 'java.lang.String', 'boolean')
    def setTextAndValue(self, text, value, parse_links):
        self.oldText = self.text
        self.text = text
        self.parseLinks = bool(parse_links)
        TextDetailCell.setTextAndValue(self, text, value, False)
        params = self.valueTextView.getLayoutParams()
        params.topMargin = _dp(10)
        self.valueTextView.setLayoutParams(params)
        params = self.textView.getLayoutParams()
        params.topMargin = _dp(31 if value else 10)
        self.textView.setLayoutParams(params)
        if parse_links:
            from onegram.emulation.android_text import LinkMovementMethod
            self.textView.setMovementMethod(LinkMovementMethod.getInstance())
            from onegram.emulation.android_text_util import Linkify
            Linkify.addLinks(self.textView, Linkify.WEB_URLS | Linkify.EMAIL_ADDRESSES | Linkify.PHONE_NUMBERS)
        self.updateCollapse(False, False)

    @signature('int', returns='void')
    def updateGradientColor(self, color):
        self.gradientColor = int(color)
        self.gradientPaint.setColor(color)
        self.invalidate()

    def dispatchDraw(self, canvas):
        TextDetailCell.dispatchDraw(self, canvas)
        if self.collapsed:
            from onegram.emulation.android_graphics_shader import LinearGradient, TileMode
            top = float(max(0, self.getHeight() - _dp(24)))
            bottom = float(self.getHeight())
            self.gradientPaint.setShader(LinearGradient(0.0, top, 0.0, bottom, self.gradientColor & 0x00ffffff, self.gradientColor, TileMode.CLAMP))
            canvas.drawRect(0.0, top, float(self.getWidth()), bottom, self.gradientPaint)

    def updateCollapse(self, value, animated):
        self.collapsed = bool(value)
        self.textView.setMaxLines(3 if self.collapsed else 2147483647)
        self.requestLayout()

    def setMoreButtonDisabled(self, value):
        self.moreButtonDisabled = bool(value)

    def onClick(self):
        if self.moreButtonDisabled:
            return False
        self.updateCollapse(not self.collapsed, True)
        return True

    def onDraw(self, canvas):
        TextDetailCell.onDraw(self, canvas)

    def draw(self, canvas):
        TextDetailCell.draw(self, canvas)


@java_class('org.telegram.ui.Cells.DialogCell')
class DialogCell(View):
    __java_instance_fields__ = {'avatarImage': 'org.telegram.messenger.ImageReceiver', 'currentDialogId': 'long', 'currentAccount': 'int', 'user': 'org.telegram.tgnet.TLRPC$User', 'chat': 'org.telegram.tgnet.TLRPC$Chat', 'useSeparator': 'boolean'}

    def __init__(self, fragment, context, need_check, force_three_lines, account=None, resources_provider=None):
        View.__init__(self, context)
        from onegram.emulation import telegram_core
        self.currentAccount = telegram_core.selected_account() if account is None else int(account)
        self.resourcesProvider = resources_provider
        self.currentDialogId = 0
        self.currentMessageObject = None
        self.user = None
        self.chat = None
        self.avatarImage = ImageReceiver(self)
        self.avatarDrawable = AvatarDrawable()
        self.avatarStart = 10
        self.messagePaddingStart = 72
        self.useSeparator = False
        self.forceThreeLines = bool(force_three_lines)
        self._title_override = None
        self._custom_message = None
        self._selected = False
        self._checked = False
        self._delegate = None
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.setWillNotDraw(False)

    def setDialog(self, dialog, *arguments):
        if isinstance(dialog, int):
            self.currentDialogId = int(dialog)
            self.currentMessageObject = arguments[0] if arguments else None
        else:
            self.currentDialogId = int(dialog.id)
            self.currentMessageObject = None
        self.update(0)

    def update(self, mask, animated=False):
        controller = MessagesController.getInstance(self.currentAccount)
        self.user = controller.getUser(self.currentDialogId) if self.currentDialogId > 0 else None
        self.chat = controller.getChat(-self.currentDialogId) if self.currentDialogId < 0 else None
        peer = self.user if self.user is not None else self.chat
        if peer is not None:
            self.avatarDrawable.setInfo(peer)
            self.avatarImage.setForUserOrChat(peer, self.avatarDrawable)
        self.buildLayout()
        return True

    def buildLayout(self):
        self.nameString = self._title_override if self._title_override is not None else ContactsController.formatName(self.user.first_name, self.user.last_name) if self.user is not None else self.chat.title if self.chat is not None else ''
        self.messageString = self._custom_message if self._custom_message is not None else str(self.currentMessageObject.messageText or '') if self.currentMessageObject is not None else ''
        self.invalidate()

    def getDialogId(self):
        return self.currentDialogId

    def getMessageId(self):
        return self.currentMessageObject.getId() if self.currentMessageObject is not None else 0

    def setCurrentDialogId(self, value):
        self.currentDialogId = int(value)
        self.update(0)

    def setTitleOverride(self, text):
        self._title_override = text
        self.buildLayout()

    def setCustomMessage(self, text):
        self._custom_message = text
        self.buildLayout()

    def setCustomMessageWithoutRebuild(self, text):
        self._custom_message = text
        self.messageString = text

    def setDialogCellDelegate(self, delegate):
        self._delegate = delegate

    def setDialogSelected(self, value):
        self._selected = bool(value)
        self.invalidate()

    def setChecked(self, checked, animated):
        self._checked = bool(checked)
        self.invalidate()

    def onMeasure(self, width_spec, height_spec):
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), _dp(78 if self.forceThreeLines else 72) + int(self.useSeparator))

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        self.avatarImage.onAttachedToWindow()

    def onDetachedFromWindow(self):
        self.avatarImage.onDetachedFromWindow()
        View.onDetachedFromWindow(self)

    def onDraw(self, canvas):
        paint = self._paint
        if self._selected:
            canvas.drawColor(color_by_name('listSelector'))
        side = _dp(52)
        self.avatarImage.setRoundRadius(side // 2)
        self.avatarImage.setImageCoords(_dp(self.avatarStart), _dp(10), side, side)
        self.avatarImage.draw(canvas)
        paint.setColor(color_by_name('windowBackgroundWhiteBlackText'))
        paint.setTextSize(_dp(16))
        canvas.drawText(str(self.nameString), float(_dp(self.messagePaddingStart)), float(_dp(28)), paint)
        paint.setColor(color_by_name('windowBackgroundWhiteGrayText2'))
        paint.setTextSize(_dp(14))
        canvas.drawText(str(self.messageString), float(_dp(self.messagePaddingStart)), float(_dp(52)), paint)
        if self.useSeparator:
            canvas.drawLine(float(_dp(self.messagePaddingStart)), float(self.getHeight() - 1), float(self.getWidth()), float(self.getHeight() - 1), paint)
        if self._checked:
            paint.setColor(color_by_name('windowBackgroundWhiteBlueText'))
            canvas.drawCircle(float(self.getWidth() - _dp(20)), float(_dp(36)), float(_dp(7)), paint)


@java_class('org.telegram.ui.Cells.ProfileChannelCell')
class ProfileChannelCell(FrameLayout):
    def __init__(self, fragment):
        FrameLayout.__init__(self, fragment.getContext())
        self.headerView = TextView(self.getContext())
        self.headerView.setText(LocaleController.getString(R.string.ProfileChannel))
        self.addView(self.headerView, LayoutHelper.createFrame(-1, 28, Gravity.TOP, 16, 0, 16, 0))
        self.dialogCell = DialogCell(None, self.getContext(), False, True, fragment.currentAccount, fragment.getResourceProvider())
        self._fragment = fragment
        self.dialogCell.setOnClickListener(lambda view: self._fragment._open_dialog(self.dialogCell.getDialogId()))
        self.addView(self.dialogCell, LayoutHelper.createFrame(-1, 78, Gravity.TOP, 0, 28, 0, 0))

    def set(self, channel, messages):
        message = messages.get(0) if messages is not None and messages.size() else None
        self.dialogCell.setDialog(-channel.id, message, 0, False, False)
        self.requestLayout()

    def updateColors(self):
        self.headerView.setTextColor(color_by_name('windowBackgroundWhiteBlueHeader'))
        self.dialogCell.invalidate()
