from onegram import tl
from onegram.emulation.java_lang_core import float32, wrap
from onegram.jcollections import HashMap, HashSet
from onegram.jvm import ClassCastException, JavaObject, java_class, java_interface


def _tl(name):
    return tl.containers()['TLRPC'][name]


def _file_log_error(error):
    from onegram.emulation.telegram_messenger import FileLog
    FileLog.e(error)


@java_interface('org.telegram.messenger.AppGlobalConfig$ConfigInternal')
class ConfigInternal(JavaObject):
    pass


class _Internal(ConfigInternal):
    def __init__(self, name, default_value, initial):
        self.name = name
        self.defaultValue = default_value
        self.value = initial


class _IntInternal(_Internal):
    def __init__(self, name, default_value):
        _Internal.__init__(self, name, int(default_value), 0)

    def apply(self, editor, tl_value):
        if isinstance(tl_value, _tl('TL_jsonNumber')) and tl_value.value != self.value:
            self.value = tl.d2i(tl_value.value)
            editor.putInt(self.name, self.value)
            return True
        return False

    def load(self, preferences):
        self.value = int(preferences.getInt(self.name, self.defaultValue))


class _LongInternal(_Internal):
    def __init__(self, name, default_value):
        _Internal.__init__(self, name, int(default_value), 0)

    def apply(self, editor, tl_value):
        if isinstance(tl_value, _tl('TL_jsonNumber')) and tl_value.value != self.value:
            self.value = tl.d2l(tl_value.value)
            editor.putLong(self.name, self.value)
            return True
        return False

    def load(self, preferences):
        self.value = int(preferences.getLong(self.name, self.defaultValue))


class _DoubleInternal(_Internal):
    def __init__(self, name, default_value):
        _Internal.__init__(self, name, float(default_value), 0.0)

    def apply(self, editor, tl_value):
        if isinstance(tl_value, _tl('TL_jsonNumber')) and tl_value.value != self.value:
            self.value = float(tl_value.value)
            editor.putFloat(self.name, float32(self.value))
            return True
        return False

    def load(self, preferences):
        self.value = float(preferences.getFloat(self.name, float32(self.defaultValue)))


class _StringInternal(_Internal):
    def __init__(self, name, default_value):
        _Internal.__init__(self, name, default_value, None)

    def apply(self, editor, tl_value):
        from onegram.emulation.android_text import TextUtils
        if isinstance(tl_value, _tl('TL_jsonString')) and not TextUtils.equals(tl_value.value, self.value):
            self.value = tl_value.value
            editor.putString(self.name, self.value)
            return True
        return False

    def load(self, preferences):
        self.value = preferences.getString(self.name, self.defaultValue)


class _StringSetInternal(_Internal):
    def __init__(self, name, default_value):
        _Internal.__init__(self, name, None if default_value is None else HashSet(default_value), None)

    def apply(self, editor, tl_value):
        if isinstance(tl_value, _tl('TL_jsonArray')):
            json_string = _tl('TL_jsonString')
            new_value = HashSet()
            for index in range(tl_value.value.size()):
                item = tl_value.value.get(index)
                if isinstance(item, json_string):
                    new_value.add(item.value)
            if not new_value.equals(self.value):
                self.value = new_value
                editor.putStringSet(self.name, HashSet(self.value))
                return True
        return False

    def load(self, preferences):
        stored = preferences.getStringSet(self.name, self.defaultValue)
        self.value = None if stored is None else HashSet(stored)


class _BooleanInternal(_Internal):
    def __init__(self, name, default_value):
        _Internal.__init__(self, name, bool(default_value), False)

    def apply(self, editor, tl_value):
        if isinstance(tl_value, _tl('TL_jsonBool')) and bool(tl_value.value) != self.value:
            self.value = bool(tl_value.value)
            editor.putBoolean(self.name, self.value)
            return True
        return False

    def load(self, preferences):
        self.value = bool(preferences.getBoolean(self.name, self.defaultValue))


class _Config(JavaObject):
    _internal = None

    def __init__(self, name, default_value):
        self.handler = self._internal(name, default_value)

    def get(self):
        return self.handler.value


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigInt')
class ConfigInt(_Config):
    _internal = _IntInternal


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigLong')
class ConfigLong(_Config):
    _internal = _LongInternal


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigDouble')
class ConfigDouble(_Config):
    _internal = _DoubleInternal


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigString')
class ConfigString(_Config):
    _internal = _StringInternal

    def is_(self, value):
        from onegram.emulation.android_text import TextUtils
        return TextUtils.equals(self.get(), value)


setattr(ConfigString, 'is', ConfigString.is_)


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigStringSet')
class ConfigStringSet(_Config):
    _internal = _StringSetInternal


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigBoolean')
class ConfigBoolean(_Config):
    _internal = _BooleanInternal


@java_class('org.telegram.messenger.AppGlobalConfig$ConfigTime')
class ConfigTime(JavaObject):
    def __init__(self, name, time_unit, default_value):
        self.handler = _LongInternal(name, default_value)
        self.timeUnit = time_unit

    def get(self, time_unit):
        return wrap(int(time_unit.convert(self.handler.value, self.timeUnit)), 64)


def _seconds():
    from onegram.emulation.java_util_concurrent import TimeUnit
    return TimeUnit.SECONDS


def _definitions():
    from onegram.emulation.telegram_messenger import BuildVars
    debug = bool(BuildVars.DEBUG_VERSION)
    return (
        ('starsPaidMessagesChannelAmountDefault', ConfigInt, 'stars_paid_messages_channel_amount_default', 10),
        ('starsSuggestedPostCommissionPermille', ConfigInt, 'stars_suggested_post_commission_permille', 850),
        ('starsSuggestedPostAmountMin', ConfigInt, 'stars_suggested_post_amount_min', 5),
        ('starsSuggestedPostAmountMax', ConfigInt, 'stars_suggested_post_amount_max', 100000),
        ('tonSuggestedPostCommissionPermille', ConfigInt, 'ton_suggested_post_commission_permille', 850),
        ('tonSuggestedPostAmountMin', ConfigLong, 'ton_suggested_post_amount_min', 10000000),
        ('tonSuggestedPostAmountMax', ConfigLong, 'ton_suggested_post_amount_max', 10000000000000),
        ('starsSuggestedPostAgeMin', ConfigTime, 'stars_suggested_post_age_min', 86400),
        ('starsSuggestedPostFutureMin', ConfigTime, 'stars_suggested_post_future_min', 300),
        ('starsSuggestedPostFutureMax', ConfigTime, 'stars_suggested_post_future_max', 2678400),
        ('tonUsdRate', ConfigDouble, 'ton_usd_rate', 3.0),
        ('starsRatingLearnMoreUrl', ConfigString, 'stars_rating_learnmore_url', 'https://telegram.org/blog/telegram-stars'),
        ('needAgeVideoVerification', ConfigBoolean, 'need_age_video_verification', False),
        ('starsStarGiftResaleCommissionPermille', ConfigInt, 'stars_stargift_resale_commission_permille', 800),
        ('tonStarGiftResaleCommissionPermille', ConfigInt, 'ton_stargift_resale_commission_permille', 800),
        ('starsStarGiftResaleAmountMin', ConfigInt, 'stars_stargift_resale_amount_min', 125),
        ('starsStarGiftResaleAmountMax', ConfigInt, 'stars_stargift_resale_amount_max', 35000),
        ('tonStarGiftResaleAmountMin', ConfigLong, 'ton_stargift_resale_amount_min', 10000000),
        ('tonStarGiftResaleAmountMax', ConfigLong, 'ton_stargift_resale_amount_max', 10000000000000),
        ('stargiftsCollectionsLimit', ConfigInt, 'stargifts_collections_limit', 100),
        ('stargiftsCollectionGiftsLimit', ConfigInt, 'stargifts_collection_gifts_limit', 100),
        ('storiesAlbumsLimit', ConfigInt, 'stories_albums_limit', 100),
        ('storiesAlbumStoriesLimit', ConfigInt, 'stories_album_stories_limit', 100),
        ('messageTypingDraftTtl', ConfigTime, 'message_typing_draft_ttl', 30),
        ('groupCallMessageTtl', ConfigTime, 'group_call_message_ttl', 10),
        ('groupCallMessageLengthLimit', ConfigInt, 'group_call_message_length_limit', 128),
        ('contactNoteLengthLimit', ConfigInt, 'contact_note_length_limit', 128),
        ('passkeysAccountPasskeysMax', ConfigInt, 'passkeys_account_passkeys_max', 5),
        ('settingsDisplayPasskeys', ConfigBoolean, 'settings_display_passkeys', debug),
        ('disableBlurInLightTheme', ConfigBoolean, 'android_disable_blur_in_light_theme', False),
        ('disableBlurInDarkTheme', ConfigBoolean, 'android_disable_blur_in_dark_theme', False),
        ('audioRecorderV2Disabled', ConfigBoolean, 'android_audio_recorder_v2_disabled', False),
        ('noForwardsRequestExpirePeriod', ConfigTime, 'no_forwards_request_expire_period', 86400),
        ('pollClosePeriodMax', ConfigTime, 'poll_close_period_max', 86400 * 30),
        ('musicSearchUsername', ConfigString, 'music_search_username', None),
        ('pollAnswersMax', ConfigInt, 'poll_answers_max', 12),
        ('pollCountriesMax', ConfigInt, 'poll_countries_max', 12),
        ('pollAnswerLengthMax', ConfigInt, 'poll_answer_length_max', 100),
        ('pollQuestionLengthMax', ConfigInt, 'poll_question_length_max', 255),
        ('pollSolutionLengthMax', ConfigInt, 'poll_solution_length_max', 200),
        ('pollCaptionLengthMax', ConfigInt, 'poll_caption_length_max', 300),
        ('pollAnswerDeletePeriod', ConfigTime, 'poll_answer_delete_period', 300),
        ('botsCreateLimitDefault', ConfigInt, 'bots_create_limit_default', 20),
        ('botsCreateLimitPremium', ConfigInt, 'bots_create_limit_premium', 40),
        ('botAdditionalUsernamesLimit', ConfigInt, 'bot_additional_usernames_limit', 2),
        ('phoneCountryIso2', ConfigString, 'phone_country_iso2', 'en'),
        ('aicomposeToneExamplesNum', ConfigInt, 'aicompose_tone_examples_num', 3),
        ('aicomposeToneTitleLengthMax', ConfigInt, 'aicompose_tone_title_length_max', 12),
        ('aicomposeTonePromptLengthMax', ConfigInt, 'aicompose_tone_prompt_length_max', 1024),
        ('aicomposeToneSavedLimitDefault', ConfigInt, 'aicompose_tone_saved_limit_default', 5),
        ('aicomposeToneSavedLimitPremium', ConfigInt, 'aicompose_tone_saved_limit_premium', 20),
        ('messagePrimaryEditedDate', ConfigBoolean, 'message_primary_edited_date', False),
        ('richMessageLengthLimit', ConfigInt, 'rich_message_length_limit', 32768),
        ('richMessageMaxBlocks', ConfigInt, 'rich_message_max_blocks', 500),
        ('richMessageMaxDepth', ConfigInt, 'rich_message_max_depth', 16),
        ('richMessageMaxMedia', ConfigInt, 'rich_message_max_media', 50),
        ('richMessageMaxTableCols', ConfigInt, 'rich_message_max_table_cols', 20),
        ('richMessagePosting', ConfigString, 'rich_message_posting', 'premium'),
        ('communityPeersLimit', ConfigInt, 'community_peers_limit', 100),
        ('communityBotPeersLimit', ConfigInt, 'community_bot_peers_limit', 100),
        ('messageLengthLimitDefault', ConfigInt, 'message_length_limit_default', 4096),
        ('messageLengthLimitPremium', ConfigInt, 'message_length_limit_premium', 8192),
        ('quickReplyMessagesLimit', ConfigInt, 'quick_reply_messages_limit', 20),
        ('ephemeralWelcomeMessagesMax', ConfigInt, 'ephemeral_welcome_messages_max', 5),
        ('roundVideoRecorder2Allowed', ConfigBoolean, 'round_video_recorder_2_allowed', True),
        ('starsSpendTopUpInvoiceDisabled', ConfigBoolean, 'stars_spend_topup_invoice_disabled', False),
        ('botAllowedSuffixes', ConfigStringSet, 'bot_allowed_suffixes', ('bot',)),
        ('walletAvailable', ConfigBoolean, 'wallet_available', debug),
        ('walletPaidMessageRecipientMessageAmountCheck', ConfigBoolean, 'wallet_paid_message_recipient_message_amount_check', True),
        ('walletTransferMinNanos', ConfigLong, 'wallet_transfer_min_nanos', 100000000),
        ('walletGaslessMinNanos', ConfigLong, 'wallet_gasless_min_nanos', 100000000),
        ('walletCardBgGifts', ConfigStringSet, 'wallet_card_bg_gifts', ()),
    )


@java_class('org.telegram.messenger.AppGlobalConfig')
class AppGlobalConfig(JavaObject):
    ConfigInt = ConfigInt
    ConfigLong = ConfigLong
    ConfigDouble = ConfigDouble
    ConfigString = ConfigString
    ConfigStringSet = ConfigStringSet
    ConfigBoolean = ConfigBoolean
    ConfigTime = ConfigTime

    def __init__(self):
        self._map = HashMap()
        for field, kind, name, default_value in _definitions():
            config = kind(name, _seconds(), default_value) if kind is ConfigTime else kind(name, default_value)
            self._map.put(name, config.handler)
            setattr(self, field, config)

    def apply(self, editor, json_object):
        changed = False
        for index in range(json_object.value.size()):
            value = json_object.value.get(index)
            handler = self._map.get(value.key)
            if handler is None:
                continue
            changed |= bool(handler.apply(editor, value.value))
        return changed

    def load(self, preferences):
        for handler in self._map.values():
            try:
                handler.load(preferences)
            except ClassCastException as error:
                _file_log_error(error)

    @staticmethod
    def getInstance(num):
        from onegram.emulation.telegram_messages import MessagesController
        return MessagesController.getInstance(num).config
