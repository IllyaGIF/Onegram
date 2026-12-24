import threading

from onegram import jvm, objc
from onegram.emulation import telegram_theme_data as data
from onegram.emulation.android_graphics_drawable import Drawable
from onegram.emulation.android_graphics_paint import Paint
from onegram.jvm import JavaObject, java_class, java_interface

PALETTE = {
    'windowBackgroundWhite': 'collectionMenuCellBackgroundColor',
    'windowBackgroundGray': 'collectionMenuBackgroundColor',
    'windowBackgroundWhiteBlackText': 'collectionMenuTextColor',
    'windowBackgroundWhiteGrayText': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText2': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText3': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText4': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText5': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText6': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText7': 'collectionMenuCommentColor',
    'windowBackgroundWhiteGrayText8': 'collectionMenuCommentColor',
    'windowBackgroundWhiteHintText': 'collectionMenuPlaceholderColor',
    'windowBackgroundWhiteValueText': 'collectionMenuVariantColor',
    'windowBackgroundWhiteBlueText': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueText2': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueText3': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueText4': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueText5': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueText6': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueText7': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueHeader': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueButton': 'collectionMenuAccentColor',
    'windowBackgroundWhiteBlueIcon': 'collectionMenuAccentColor',
    'windowBackgroundWhiteLinkText': 'linkColor',
    'windowBackgroundWhiteLinkSelection': 'selectionColor',
    'windowBackgroundWhiteGrayIcon': 'collectionMenuAccessoryColor',
    'windowBackgroundWhiteInputField': 'collectionMenuSeparatorColor',
    'windowBackgroundWhiteInputFieldActivated': 'collectionMenuAccentColor',
    'windowBackgroundChecked': 'collectionMenuAccentColor',
    'windowBackgroundCheckText': 'accentContrastColor',
    'divider': 'collectionMenuSeparatorColor',
    'listSelector': 'collectionMenuCellSelectionColor',
    'text_RedRegular': 'collectionMenuDestructiveColor',
    'text_RedBold': 'collectionMenuDestructiveColor',
    'switchTrackChecked': 'collectionMenuSwitchColor',
    'switch2TrackChecked': 'collectionMenuSwitchColor',
    'switchTrack': 'checkButtonBorderColor',
    'switch2Track': 'checkButtonBorderColor',
    'checkbox': 'collectionMenuCheckColor',
    'checkboxSquareBackground': 'collectionMenuCheckColor',
    'checkboxSquareUnchecked': 'checkButtonBorderColor',
    'checkboxCheck': 'accentContrastColor',
    'checkboxSquareCheck': 'accentContrastColor',
    'radioBackground': 'checkButtonBorderColor',
    'radioBackgroundChecked': 'collectionMenuAccentColor',
    'graySection': 'sectionHeaderBackgroundColor',
    'graySectionText': 'sectionHeaderTextColor',
    'progressCircle': 'collectionMenuSpinnerColor',
    'dialogBackground': 'menuBackgroundColor',
    'dialogBackgroundGray': 'menuSectionHeaderBackgroundColor',
    'dialogTextBlack': 'menuTextColor',
    'dialogTextGray': 'menuSecondaryTextColor',
    'dialogTextGray2': 'menuSecondaryTextColor',
    'dialogTextGray3': 'menuSecondaryTextColor',
    'dialogTextGray4': 'menuSecondaryTextColor',
    'dialogTextHint': 'menuSecondaryTextColor',
    'dialogTextLink': 'menuLinkColor',
    'dialogTextBlue': 'menuAccentColor',
    'dialogTextBlue2': 'menuAccentColor',
    'dialogTextBlue3': 'menuAccentColor',
    'dialogTextBlue4': 'menuAccentColor',
    'dialogButton': 'menuAccentColor',
    'dialogIcon': 'menuSecondaryTextColor',
    'dialogInputField': 'menuSeparatorColor',
    'dialogInputFieldActivated': 'menuAccentColor',
    'dialogLineProgress': 'menuSpinnerColor',
    'dialogRadioBackground': 'checkButtonBorderColor',
    'dialogRadioBackgroundChecked': 'menuAccentColor',
    'dialogCheckboxSquareBackground': 'menuAccentColor',
    'dialogCheckboxSquareCheck': 'accentContrastColor',
    'dialogButtonSelector': 'menuSelectionColor',
    'dialogScrollGlow': 'menuBackgroundColor',
    'dialogShadowLine': 'menuSeparatorColor',
    'actionBarDefaultSubmenuBackground': 'menuBackgroundColor',
    'actionBarDefaultSubmenuItem': 'menuTextColor',
    'actionBarDefaultSubmenuItemIcon': 'menuSecondaryTextColor',
    'actionBarDefaultSubmenuSeparator': 'menuSeparatorColor',
    'actionBarDefault': 'barBackgroundColor',
    'actionBarWhiteSelector': 'selectionColor',
    'actionBarDefaultSelector': 'selectionColor',
    'actionBarDefaultTitle': 'navigationTitleColor',
    'actionBarDefaultSubtitle': 'navigationSubtitleColor',
    'actionBarDefaultIcon': 'navigationButtonColor',
    'actionBarDefaultSearch': 'searchBarTextColor',
    'actionBarDefaultSearchPlaceholder': 'searchBarPlaceholderColor',
    'actionBarActionModeDefault': 'barBackgroundColor',
    'actionBarActionModeDefaultIcon': 'navigationButtonColor',
    'actionBarActionModeDefaultSelector': 'selectionColor',
    'actionBarTabActiveText': 'tabActiveIconColor',
    'actionBarTabUnactiveText': 'tabTextColor',
    'actionBarTabLine': 'accentColor',
    'featuredStickers_addButton': 'accentColor',
    'featuredStickers_addButtonPressed': 'accentColor',
    'featuredStickers_buttonText': 'accentContrastColor',
    'featuredStickers_unread': 'accentColor',
    'chats_name': 'dialogTitleColor',
    'chats_secretName': 'dialogEncryptedColor',
    'chats_message': 'dialogTextColor',
    'chats_message_threeLines': 'dialogTextColor',
    'chats_nameMessage': 'dialogNameColor',
    'chats_nameMessage_threeLines': 'dialogNameColor',
    'chats_draft': 'dialogDraftColor',
    'chats_date': 'dialogDateColor',
    'chats_pinnedIcon': 'dialogPinnedIconColor',
    'chats_pinnedOverlay': 'dialogPinnedBackgroundColor',
    'chats_sentCheck': 'dialogChecksColor',
    'chats_sentReadCheck': 'dialogChecksColor',
    'chats_sentError': 'dialogUnsentColor',
    'chats_verifiedBackground': 'dialogVerifiedBackgroundColor',
    'chats_verifiedCheck': 'dialogVerifiedIconColor',
    'chats_unreadCounter': 'dialogBadgeColor',
    'chats_unreadCounterText': 'dialogBadgeTextColor',
    'chats_unreadCounterMuted': 'dialogBadgeMutedColor',
    'chats_actionBackground': 'accentColor',
    'chats_actionIcon': 'accentContrastColor',
    'chat_inBubble': 'chatIncomingBubbleColor',
    'chat_inBubbleSelected': 'chatIncomingHighlightedBubbleColor',
    'chat_outBubble': 'chatOutgoingBubbleColor',
    'chat_outBubbleSelected': 'chatOutgoingHighlightedBubbleColor',
    'chat_messageTextIn': 'chatIncomingTextColor',
    'chat_messageTextOut': 'chatOutgoingTextColor',
    'chat_messageLinkIn': 'chatIncomingLinkColor',
    'chat_messageLinkOut': 'chatOutgoingLinkColor',
    'chat_inTimeText': 'chatIncomingDateColor',
    'chat_outTimeText': 'chatOutgoingDateColor',
    'chat_inReplyLine': 'chatIncomingLineColor',
    'chat_outReplyLine': 'chatOutgoingLineColor',
    'chat_inReplyNameText': 'chatIncomingAccentColor',
    'chat_outReplyNameText': 'chatOutgoingAccentColor',
    'chat_inReplyMessageText': 'chatIncomingSubtextColor',
    'chat_outReplyMessageText': 'chatOutgoingSubtextColor',
    'chat_inForwardedNameText': 'chatIncomingAccentColor',
    'chat_outForwardedNameText': 'chatOutgoingAccentColor',
    'chat_inLoader': 'chatIncomingButtonColor',
    'chat_outLoader': 'chatOutgoingButtonColor',
    'chat_inFileIcon': 'chatIncomingButtonIconColor',
    'chat_outFileIcon': 'chatOutgoingButtonIconColor',
    'chat_inAudioProgress': 'chatIncomingAudioForegroundColor',
    'chat_outAudioProgress': 'chatOutgoingAudioForegroundColor',
    'chat_inAudioSeekbar': 'chatIncomingAudioBackgroundColor',
    'chat_outAudioSeekbar': 'chatOutgoingAudioBackgroundColor',
    'chat_outSentCheck': 'chatChecksColor',
    'chat_outSentCheckRead': 'chatChecksColor',
    'chat_mediaSentCheck': 'chatChecksMediaColor',
    'chat_serviceBackground': 'chatSystemBackgroundColor',
    'chat_serviceText': 'chatSystemTextColor',
    'chat_serviceLink': 'chatSystemTextColor',
    'chat_serviceIcon': 'chatSystemTextColor',
    'chat_unreadMessagesStartBackground': 'chatUnreadBackgroundColor',
    'chat_unreadMessagesStartText': 'chatUnreadTextColor',
    'chat_messagePanelBackground': 'chatInputBackgroundColor',
    'chat_messagePanelText': 'chatInputTextColor',
    'chat_messagePanelHint': 'chatInputPlaceholderColor',
    'chat_messagePanelIcons': 'chatInputButtonColor',
    'chat_messagePanelSend': 'chatInputSendButtonColor',
    'chat_messagePanelVoiceBackground': 'chatInputRecordingColor',
    'chat_messagePanelShadow': 'chatInputBorderColor',
    'chat_messagePanelCursor': 'chatInputSelectionColor',
    'chat_recordedVoiceBackground': 'chatInputWaveformBackgroundColor',
    'chat_recordedVoiceProgress': 'chatInputWaveformForegroundColor',
    'chat_emojiPanelBackground': 'chatInputKeyboardBackgroundColor',
    'chat_emojiPanelShadowLine': 'chatInputKeyboardBorderColor',
    'chat_emojiSearchBackground': 'chatInputKeyboardSearchBarColor',
    'chat_emojiSearchIcon': 'chatInputKeyboardSearchBarTextColor',
    'chat_botKeyboardButtonBackground': 'chatInputBotKeyboardButtonColor',
    'chat_botKeyboardButtonBackgroundPressed': 'chatInputBotKeyboardButtonHighlightedColor',
    'chat_botKeyboardButtonText': 'chatInputBotKeyboardButtonTextColor',
    'chat_inReactionButtonBackground': 'chatIncomingAccentColor',
    'chat_outReactionButtonBackground': 'chatOutgoingAccentColor',
    'chat_goDownButton': 'chatActionBackgroundColor',
    'chat_goDownButtonIcon': 'chatActionIconColor',
    'inappPlayerBackground': 'barBackgroundColor',
    'inappPlayerPlayPause': 'musicControlsColor',
    'inappPlayerTitle': 'navigationTitleColor',
    'inappPlayerPerformer': 'navigationSubtitleColor',
    'inappPlayerClose': 'navigationButtonColor',
    'player_background': 'menuBackgroundColor',
    'player_actionBarTitle': 'menuTextColor',
    'player_actionBarSubtitle': 'menuSecondaryTextColor',
    'player_button': 'musicControlsColor',
    'player_buttonActive': 'accentColor',
    'player_progress': 'accentColor',
    'player_progressBackground': 'separatorColor',
    'player_time': 'menuSecondaryTextColor',
    'sheet_scrollUp': 'menuSeparatorColor',
    'sheet_other': 'menuSecondaryTextColor',
    'stickers_menu': 'chatInputButtonColor',
    'stickers_menuSelector': 'selectionColor',
    'location_sendLocationBackground': 'locationAccentColor',
    'location_sendLiveLocationBackground': 'locationLiveColor',
    'profile_title': 'navigationTitleColor',
    'profile_actionBackground': 'accentColor',
    'profile_actionIcon': 'accentContrastColor',
    'profile_verifiedBackground': 'dialogVerifiedBackgroundColor',
    'profile_verifiedCheck': 'dialogVerifiedIconColor',
    'calls_callReceivedGreenIcon': 'chatIncomingCallSuccessfulColor',
    'calls_callReceivedRedIcon': 'chatIncomingCallFailedColor',
    'fastScrollActive': 'accentColor',
    'contextProgressInner1': 'separatorColor',
    'contextProgressOuter1': 'accentColor',
}

_LOOKUP = {name: index for index, name in enumerate(data.KEYS)}
_lock = threading.RLock()
_state = {'presentation': None, 'colors': {}, 'dark': False}
_overrides = {}
_override_owners = {}
_base_colors = threading.local()
_native_theme = {'published': {}, 'scheduled': False, 'hooked': False}


def key(name):
    return _LOOKUP[name]


def key_name(identifier):
    if isinstance(identifier, str):
        return identifier[4:] if identifier.startswith('key_') else identifier
    identifier = int(identifier)
    if 0 <= identifier < len(data.KEYS):
        return data.KEYS[identifier]
    return None


def _presentation():
    from onegram.native import native_views, uikit
    if not native_views.available():
        return None
    return uikit.cls('TGPresentation').current()


def _refresh():
    presentation = _presentation()
    pointer = presentation.pointer if presentation is not None else None
    with _lock:
        if _state['presentation'] == pointer and pointer is not None:
            return _state
        _state['presentation'] = pointer
        _state['colors'] = {}
        if _native_theme['hooked']:
            _schedule_native_theme()
        if presentation is not None:
            pallete = presentation.pallete
            _state['pallete'] = pallete
            _state['dark'] = bool(pallete.isDark)
        else:
            _state['pallete'] = None
            _state['dark'] = False
        return _state


def is_dark():
    return _refresh()['dark']


def uses_ios_dialogs():
    from onegram.native import native_views, uikit
    return native_views.available() and not uikit.cls('TGPresentation').send('materialStyle')


def surface_radius(kind, android_default):
    from onegram.native import native_views, uikit
    if not native_views.available():
        return android_default
    return float(uikit.cls('OGPluginStyle').send(kind + 'CornerRadius'))


def _android_default(name, dark):
    if dark and name in data.NIGHT:
        return data.NIGHT[name]
    if name in data.LIGHT:
        return data.LIGHT[name]
    fallback = data.FALLBACK.get(name)
    if fallback is not None and fallback != name:
        return _android_default(fallback, dark)
    return 0xffff0000


def _signed(value):
    value &= 0xffffffff
    return value - 0x100000000 if value & 0x80000000 else value


def _theme_members():
    return [member for member in Theme.__java_methods__ if member.name in ('getColor', 'getColorOrDefault')]


def _theme_hooks_changed(member):
    from onegram import xposed
    if member.name not in ('getColor', 'getColorOrDefault'):
        return
    with _lock:
        _native_theme['hooked'] = any(xposed.has_hooks(candidate) for candidate in _theme_members())
    _schedule_native_theme()


def _schedule_native_theme():
    from onegram import runtime
    from onegram.native import native_views
    with _lock:
        if _native_theme['scheduled'] or not native_views.available():
            return
        _native_theme['scheduled'] = True
    runtime.run_on_plugins_queue(_publish_native_theme)


def _native_theme_colors(pallete):
    from onegram.native import uikit
    colors = {}
    with _lock:
        overrides = dict(_overrides)
        hooked = _native_theme['hooked']
    for name, value in overrides.items():
        selector = PALETTE.get(name)
        if selector is not None:
            colors.setdefault(selector, value & 0xffffffff)
    if not hooked or pallete is None:
        return colors
    native = uikit.cls('TGPresentationCustomColors').send('colorsWithoutPluginsForSelectorNames:pallete:', objc.to_foundation(sorted(set(PALETTE.values()))), pallete)
    bases = {}
    for selector in set(PALETTE.values()):
        value = native.send('objectForKey:', objc.ns_string(selector))
        if value is not None:
            bases[selector] = _signed(uikit.color_to_argb(value))
    _base_colors.values = bases
    try:
        for name, selector in PALETTE.items():
            if selector in colors or selector not in bases:
                continue
            value = _signed(int(Theme.getColor(_LOOKUP[name])))
            if value != bases[selector]:
                colors[selector] = value & 0xffffffff
    finally:
        _base_colors.values = None
    return colors


def _publish_native_theme():
    from onegram import sink
    from onegram.native import native_views, uikit
    with _lock:
        _native_theme['scheduled'] = False
    try:
        colors = _native_theme_colors(_refresh().get('pallete'))
    except Exception:
        sink.report_exception('Theme colour hooks')
        return
    with _lock:
        if colors == _native_theme['published']:
            return
        _native_theme['published'] = colors

    def apply():
        uikit.cls('TGPresentationCustomColors').send('setPluginColors:', objc.to_foundation(colors))
        with _lock:
            _state['presentation'] = None
            _state['colors'] = {}

    native_views.post(apply)


def _release_overrides(record):
    with _lock:
        names = [name for name, owner in _override_owners.items() if owner is record]
        for name in names:
            _override_owners.pop(name)
            _overrides.pop(name, None)
    if names:
        _schedule_native_theme()


def release_current_overrides():
    from onegram import scope
    _release_overrides(scope.current_plugin())


def color_by_name(name):
    if name in _overrides:
        return _overrides[name]
    bases = getattr(_base_colors, 'values', None)
    if bases is not None and PALETTE.get(name) in bases:
        return bases[PALETTE[name]]
    state = _refresh()
    with _lock:
        cached = state['colors'].get(name)
    if cached is not None:
        return cached
    value = None
    pallete = state.get('pallete')
    selector = PALETTE.get(name)
    if pallete is not None and selector is not None:
        from onegram.native import uikit
        native = pallete.send(selector)
        if native is not None:
            value = uikit.color_to_argb(native)
    if value is None:
        value = _android_default(name, state['dark'])
    value = _signed(value)
    with _lock:
        state['colors'][name] = value
    return value


def color(identifier):
    name = key_name(identifier)
    if name is None:
        return _signed(0xffff0000)
    return color_by_name(name)


def _alpha(color_value, factor):
    color_value = int(color_value) & 0xffffffff
    alpha = int(((color_value >> 24) & 0xff) * float(factor))
    return _signed((max(0, min(255, alpha)) << 24) | (color_value & 0xffffff))


@java_interface('org.telegram.ui.ActionBar.Theme$ResourcesProvider')
class ResourcesProvider(JavaObject):
    def getColor(self, identifier):
        return color(identifier)

    def getColorOrDefault(self, identifier):
        return self.getColor(identifier)

    def getCurrentColor(self, identifier):
        return self.getColor(identifier)

    def setAnimatedColor(self, identifier, value):
        pass

    def getDrawable(self, name):
        return None

    def getPaint(self, name):
        return None

    def hasGradientService(self):
        return False

    def applyServiceShaderMatrix(self, *arguments):
        pass

    def isDark(self):
        return is_dark()


@java_class('org.telegram.ui.ActionBar.Theme$ThemeInfo')
class ThemeInfo(JavaObject):
    def __init__(self, name, dark):
        self.name = name
        self.pathToFile = None
        self.assetName = None
        self.previewBackgroundColor = color_by_name('windowBackgroundWhite')
        self.previewInColor = color_by_name('chat_inBubble')
        self.previewOutColor = color_by_name('chat_outBubble')
        self.currentAccentId = 0
        self._dark = dark

    def isDark(self):
        return self._dark

    def isLight(self):
        return not self._dark

    def getKey(self):
        return self.name

    def getName(self):
        return self.name


class _UnderlineDrawable(Drawable):
    def __init__(self, line_color, thickness_dp):
        from onegram.emulation import telegram_messenger
        Drawable.__init__(self)
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._paint.setColor(int(line_color))
        self._thickness = max(1, telegram_messenger.AndroidUtilities.dp(thickness_dp))

    def draw(self, canvas):
        bounds = self.getBounds()
        canvas.drawRect(float(bounds.left), float(bounds.bottom - self._thickness), float(bounds.right), float(bounds.bottom), self._paint)

    def setAlpha(self, alpha):
        self._paint.setAlpha(int(alpha))

    def setColorFilter(self, color_filter):
        self._paint.setColorFilter(color_filter)

    def getOpacity(self):
        return -3


def _paint(size_dp, bold=False, color_key=None):
    from onegram.emulation.android_graphics_paint import Paint
    from onegram.emulation.android_text_layout import TextPaint
    from onegram.emulation.android_graphics_text_typeface import Typeface
    from onegram.emulation import telegram_messenger
    paint = TextPaint(Paint.ANTI_ALIAS_FLAG)
    paint.setTextSize(telegram_messenger.AndroidUtilities.dp(size_dp))
    if bold:
        paint.setTypeface(Typeface.DEFAULT_BOLD)
    if color_key is not None:
        paint.setColor(color_by_name(color_key))
    return paint


_PAINTS = {
    'chat_msgTextPaint': (16, False, 'chat_messageTextIn'),
    'chat_msgTextPaintOneEmoji': (28, False, None),
    'chat_msgTextPaintTwoEmoji': (24, False, None),
    'chat_msgTextPaintThreeEmoji': (20, False, None),
    'chat_msgBotButtonPaint': (15, True, 'chat_botButtonText'),
    'chat_timePaint': (12, False, 'chat_inTimeText'),
    'chat_namePaint': (14, True, None),
    'chat_forwardNamePaint': (14, False, None),
    'chat_replyNamePaint': (14, True, None),
    'chat_replyTextPaint': (14, False, None),
    'chat_actionTextPaint': (15, False, 'chat_serviceText'),
    'chat_adminPaint': (13, False, None),
    'chat_contextResult_titleTextPaint': (15, True, None),
    'chat_contextResult_descriptionTextPaint': (13, False, None),
    'chat_docNamePaint': (15, True, None),
    'chat_infoPaint': (13, False, None),
    'chat_audioTitlePaint': (16, True, None),
    'chat_audioPerformerPaint': (15, False, None),
    'chat_durationPaint': (12, False, None),
    'dialogs_namePaint': (17, True, 'chats_name'),
    'dialogs_nameEncryptedPaint': (17, True, 'chats_secretName'),
    'dialogs_messagePaint': (16, False, 'chats_message'),
    'dialogs_messageNamePaint': (16, False, 'chats_nameMessage'),
    'dialogs_timePaint': (13, False, 'chats_date'),
    'dialogs_countTextPaint': (13, True, 'chats_unreadCounterText'),
    'dialogs_archiveTextPaint': (13, True, None),
    'profile_aboutTextPaint': (16, False, 'windowBackgroundWhiteBlackText'),
    'avatar_backgroundPaint': None,
    'dividerPaint': None,
    'linkSelectionPaint': None,
    'checkboxSquare_checkPaint': None,
}


@java_class('org.telegram.ui.ActionBar.Theme')
class Theme(JavaObject):
    ACTION_BAR_PHOTO_VIEWER_COLOR = 0x7f000000
    ACTION_BAR_MEDIA_PICKER_COLOR = 0xff333333 - 0x100000000
    ACTION_BAR_VIDEO_EDIT_COLOR = 0xff000000 - 0x100000000
    ACTION_BAR_PLAYER_COLOR = 0xffffffff - 0x100000000
    ACTION_BAR_PICKER_SELECTOR_COLOR = 0xff3d3d3d - 0x100000000
    ACTION_BAR_WHITE_SELECTOR_COLOR = 0x40ffffff
    ACTION_BAR_AUDIO_SELECTOR_COLOR = 0x2f000000
    ARTICLE_VIEWER_MEDIA_PROGRESS_COLOR = 0xffffffff - 0x100000000
    RIPPLE_MASK_CIRCLE_20DP = 1
    RIPPLE_MASK_ALL = 2
    RIPPLE_MASK_CIRCLE_TO_BOUND_EDGE = 3
    RIPPLE_MASK_CIRCLE_TO_BOUND_CORNER = 4
    RIPPLE_MASK_CIRCLE_AUTO = 5
    RIPPLE_MASK_ROUNDRECT_6DP = 7
    DEFALT_THEME_ACCENT_ID = 99
    colorsCount = len(data.KEYS)
    ResourcesProvider = ResourcesProvider
    ThemeInfo = ThemeInfo
    __java_static_fields__ = {'currentColors': 'android.util.SparseIntArray', 'defaultColors': 'int[]'}

    @staticmethod
    def __java_clinit__():
        from onegram.emulation.telegram_theme_colors import CurrentColors
        defaults = jvm.array_type('int')([_signed(_android_default(name, False)) for name in data.KEYS])
        return {'currentColors': CurrentColors(), 'defaultColors': defaults}

    @staticmethod
    def getColor(identifier, provider=None, *arguments):
        if provider is not None and not isinstance(provider, (bool, list)) and hasattr(provider, 'getColor'):
            value = provider.getColor(identifier)
            if value:
                return int(value)
        return color(identifier)

    @staticmethod
    def getColorOrDefault(identifier, provider=None):
        return Theme.getColor(identifier, provider)

    @staticmethod
    def getDefaultColor(identifier):
        name = key_name(identifier)
        return _signed(_android_default(name, False)) if name is not None else 0

    @staticmethod
    def hasThemeKey(identifier):
        return key_name(identifier) is not None

    @staticmethod
    def setColor(identifier, value, use_default=False):
        from onegram import scope
        name = key_name(identifier)
        if name is None:
            return
        record = scope.current_plugin()
        with _lock:
            registered = record is None or record in _override_owners.values()
            if use_default:
                _overrides.pop(name, None)
                _override_owners.pop(name, None)
            else:
                _overrides[name] = _signed(int(value))
                _override_owners[name] = record
        if not registered and not use_default:
            record.add_cleanup(lambda: _release_overrides(record))
        _schedule_native_theme()

    @staticmethod
    def getColorKey(identifier):
        name = key_name(identifier)
        return data.NAMES.get(name, name)

    @staticmethod
    def getKeyByName(name):
        for key_value, mapped in data.NAMES.items():
            if mapped == name:
                return _LOOKUP[key_value]
        return _LOOKUP.get(str(name), -1)

    @staticmethod
    def isCurrentThemeDark():
        return is_dark()

    @staticmethod
    def isCurrentThemeNight():
        return is_dark()

    @staticmethod
    def isCurrentThemeDay():
        return not is_dark()

    _KIND_NAMES = {'day': 'Day', 'default': 'Blue', 'night': 'Night', 'nightBlue': 'Dark Blue', 'custom': 'Custom', 'customDark': 'Custom Dark'}
    _NAME_KINDS = {'Day': 'day', 'Blue': 'default', 'Arctic Blue': 'default', 'Night': 'night', 'Dark Blue': 'nightBlue'}

    @staticmethod
    def _kind():
        from onegram.emulation import telegram_core
        if not telegram_core.available():
            return 'night' if is_dark() else 'default'
        return objc.to_python(telegram_core.host().send('presentationKind')) or 'default'

    @staticmethod
    def isCurrentThemeDefault():
        return Theme._kind() == 'default'

    @staticmethod
    def getActiveTheme():
        kind = Theme._kind()
        return ThemeInfo(Theme._KIND_NAMES.get(kind, 'Custom'), is_dark())

    @staticmethod
    def getCurrentTheme():
        return Theme.getActiveTheme()

    @staticmethod
    def getCurrentNightTheme():
        active = Theme.getActiveTheme()
        return active if active.isDark() else ThemeInfo('Dark Blue', True)

    @staticmethod
    def getTheme(name):
        return ThemeInfo(str(name), Theme._NAME_KINDS.get(str(name)) in ('night', 'nightBlue')) if str(name) in Theme._NAME_KINDS else None

    @staticmethod
    def applyTheme(theme_info, *arguments):
        from onegram.emulation import telegram_core
        if theme_info is None or not telegram_core.available():
            return
        kind = Theme._NAME_KINDS.get(theme_info.getKey())
        if kind is None:
            kind = 'nightBlue' if theme_info.isDark() else 'default'
        if telegram_core.host().send('applyPresentationKind:', objc.ns_string(kind)):
            from onegram.emulation.telegram_messenger import NotificationCenter
            NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.didSetNewTheme, False, False)

    @staticmethod
    def multAlpha(color_value, factor):
        return _alpha(color_value, factor)

    @staticmethod
    def adaptHSV(color_value, saturation, value):
        import colorsys
        argb = int(color_value) & 0xffffffff
        red, green, blue = ((argb >> 16) & 0xff) / 255.0, ((argb >> 8) & 0xff) / 255.0, (argb & 0xff) / 255.0
        hue, sat, val = colorsys.rgb_to_hsv(red, green, blue)
        sat = max(0.0, min(1.0, sat + float(saturation)))
        val = max(0.0, min(1.0, val + float(value)))
        red, green, blue = colorsys.hsv_to_rgb(hue, sat, val)
        return _signed((argb & 0xff000000) | (int(red * 255) << 16) | (int(green * 255) << 8) | int(blue * 255))

    @staticmethod
    def setDrawableColor(drawable, color_value):
        if drawable is None:
            return
        from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
        drawable.setColorFilter(PorterDuffColorFilter(int(color_value), PorterDuff.Mode.SRC_IN))

    @staticmethod
    def setDrawableColorByKey(drawable, identifier):
        Theme.setDrawableColor(drawable, color(identifier))

    @staticmethod
    def setSelectorDrawableColor(drawable, color_value, selected):
        from onegram.emulation.android_graphics_drawable_container import StateListDrawable
        if isinstance(drawable, StateListDrawable):
            for state, child in drawable._states:
                if state and hasattr(child, 'setColor'):
                    child.setColor(int(color_value))

    @staticmethod
    def _rounded(radius, color_value):
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        drawable = GradientDrawable()
        drawable.setShape(GradientDrawable.RECTANGLE)
        drawable.setCornerRadius(float(radius))
        drawable.setColor(int(color_value))
        return drawable

    @staticmethod
    def _selector(normal, pressed):
        from onegram.emulation.android_graphics_drawable import ColorDrawable
        from onegram.emulation.android_graphics_drawable_container import StateListDrawable
        drawable = StateListDrawable()
        drawable.addState([16842919], pressed)
        drawable.addState([16842913], pressed)
        drawable.addState([], normal if normal is not None else ColorDrawable(0))
        return drawable

    @staticmethod
    def createRoundRectDrawable(radius, *arguments):
        if len(arguments) == 1:
            return Theme._rounded(radius, arguments[0])
        bottom, color_value = arguments
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        drawable = GradientDrawable()
        drawable.setCornerRadii([float(radius)] * 4 + [float(bottom)] * 4)
        drawable.setColor(int(color_value))
        return drawable

    @staticmethod
    def createSimpleSelectorRoundRectDrawable(radius, default_color, pressed_color, mask_color=None):
        return Theme._selector(Theme._rounded(radius, default_color), Theme._rounded(radius, pressed_color))

    @staticmethod
    def createSimpleSelectorDrawable(context, resource, default_color, pressed_color):
        return Theme._selector(None, Theme._rounded(0, pressed_color))

    @staticmethod
    def createSelectorDrawable(color_value=None, mask_type=1, radius=-1):
        if color_value is None:
            color_value = color_by_name('listSelector')
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        from onegram.emulation import telegram_messenger
        if isinstance(mask_type, bool):
            mask_type = 1 if mask_type else 2
        mask_type = int(mask_type)
        pressed = GradientDrawable()
        pressed.setColor(int(color_value))
        if mask_type in (Theme.RIPPLE_MASK_CIRCLE_20DP, Theme.RIPPLE_MASK_CIRCLE_TO_BOUND_EDGE, Theme.RIPPLE_MASK_CIRCLE_TO_BOUND_CORNER, Theme.RIPPLE_MASK_CIRCLE_AUTO):
            pressed.setShape(GradientDrawable.OVAL)
        elif mask_type == Theme.RIPPLE_MASK_ROUNDRECT_6DP:
            pressed.setCornerRadius(telegram_messenger.AndroidUtilities.dp(6))
        elif radius is not None and int(radius) > 0:
            pressed.setCornerRadius(float(radius))
        return Theme._selector(None, pressed)

    @staticmethod
    def createSelectorWithBackgroundDrawable(background_color, color_value):
        from onegram.emulation.android_graphics_drawable import ColorDrawable
        return Theme._selector(ColorDrawable(int(background_color)), ColorDrawable(int(color_value)))

    @staticmethod
    def createRadSelectorDrawable(color_value, top_radius, bottom_radius=None):
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        from onegram.emulation import telegram_messenger
        bottom_radius = top_radius if bottom_radius is None else bottom_radius
        top = telegram_messenger.AndroidUtilities.dp(top_radius)
        bottom = telegram_messenger.AndroidUtilities.dp(bottom_radius)
        pressed = GradientDrawable()
        pressed.setCornerRadii([top, top, top, top, bottom, bottom, bottom, bottom])
        pressed.setColor(int(color_value))
        return Theme._selector(None, pressed)

    @staticmethod
    def getSelectorDrawable(*arguments):
        from onegram.emulation.android_graphics_drawable import ColorDrawable
        white = True
        selector_color = color_by_name('listSelector')
        if arguments and isinstance(arguments[0], bool):
            white = arguments[0]
        elif arguments:
            selector_color = int(arguments[0])
            white = bool(arguments[1]) if len(arguments) > 1 else True
        background = ColorDrawable(color_by_name('windowBackgroundWhite')) if white else None
        return Theme._selector(background, ColorDrawable(selector_color))

    @staticmethod
    def createCircleDrawable(size, color_value):
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        drawable = GradientDrawable()
        drawable.setShape(GradientDrawable.OVAL)
        drawable.setSize(int(size), int(size))
        drawable.setColor(int(color_value))
        return drawable

    @staticmethod
    def getThemedDrawable(context, resource, identifier):
        from onegram.emulation import android_resources
        drawable = android_resources.drawable(resource)
        if drawable is not None:
            drawable = drawable.mutate()
            Theme.setDrawableColor(drawable, color(identifier))
        return drawable

    @staticmethod
    def getThemedDrawableByKey(context, resource, identifier, provider=None):
        return Theme.getThemedDrawable(context, resource, identifier)

    @staticmethod
    def getRoundRectSelectorDrawable(*arguments):
        color_value = int(arguments[-1]) if arguments else color_by_name('listSelector')
        radius = int(arguments[0]) if len(arguments) > 1 else 3
        from onegram.emulation import telegram_messenger
        return Theme._selector(None, Theme._rounded(telegram_messenger.AndroidUtilities.dp(radius), _alpha(color_value, 0.19)))

    @staticmethod
    def getShadowDrawable():
        from onegram.emulation.android_graphics_drawable import ColorDrawable
        return ColorDrawable(color_by_name('divider'))

    @staticmethod
    def createEditTextDrawable(context, *arguments):
        from onegram.emulation.android_graphics_drawable_container import StateListDrawable
        if len(arguments) >= 2:
            normal, activated = int(arguments[0]), int(arguments[1])
        else:
            alert = bool(arguments[0]) if arguments else False
            normal = color_by_name('dialogInputField' if alert else 'windowBackgroundWhiteInputField')
            activated = color_by_name('dialogInputFieldActivated' if alert else 'windowBackgroundWhiteInputFieldActivated')
        drawable = StateListDrawable()
        drawable.addState([16842910, 16842908], _UnderlineDrawable(activated, 2))
        drawable.addState([16842908], _UnderlineDrawable(activated, 2))
        drawable.addState([], _UnderlineDrawable(normal, 1))
        return drawable

    @staticmethod
    def getFontScale():
        return 1.0

    @staticmethod
    def applyDialogsTheme():
        _paints_ready()
        _schedule_native_theme()

    @staticmethod
    def createCommonResources(context):
        _paints_ready()

    @staticmethod
    def createChatResources(context, from_theme):
        _paints_ready()

    @staticmethod
    def createDialogsResources(context):
        _paints_ready()

    @staticmethod
    def getCachedWallpaper():
        from onegram.emulation import telegram_core
        if not telegram_core.available():
            return None
        image = telegram_core.host().send('currentWallpaperImage')
        if image is None:
            return None
        from onegram.emulation.android_graphics_bitmap import Bitmap
        from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
        return BitmapDrawable(None, Bitmap(image))

    @staticmethod
    def getCachedWallpaperNonBlocking():
        return Theme.getCachedWallpaper()

    @staticmethod
    def isWallpaperMotion():
        return False

    @staticmethod
    def getEventType():
        import datetime
        now = datetime.datetime.now()
        month, day, hour = now.month - 1, now.day, now.hour
        if (month == 11 and 24 <= day <= 31) or (month == 0 and day == 1):
            return 0
        if month == 1 and day == 14:
            return 1
        if (month == 9 and day >= 30) or (month == 10 and day == 1 and hour < 12):
            return 2
        return -1


jvm.declare_static_fields(Theme, 'int', {'key_' + _name: _index for _index, _name in enumerate(data.KEYS)})
jvm.declare_static_fields(Theme, 'int[]', {_array: jvm.array_type('int')([_LOOKUP[_member] for _member in _members]) for _array, _members in data.ARRAYS.items()})
for _attribute, _spec in _PAINTS.items():
    setattr(Theme, _attribute, None)


def _paints_ready():
    from onegram.emulation.android_graphics_paint import Paint
    for attribute, spec in _PAINTS.items():
        if spec is None:
            paint = Paint(Paint.ANTI_ALIAS_FLAG)
        else:
            paint = _paint(*spec)
        setattr(Theme, attribute, paint)
    Theme.dividerPaint.setColor(color_by_name('divider'))
    Theme.linkSelectionPaint.setColor(color_by_name('windowBackgroundWhiteLinkSelection'))


_paints_ready()
type.__setattr__(Theme, '_java_hooks_changed', staticmethod(_theme_hooks_changed))
