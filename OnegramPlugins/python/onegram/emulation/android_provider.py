import json
import os
import secrets
import threading

from onegram import jcollections, jvm
from onegram.emulation import android_provider_settings_data as _data
from onegram.emulation.android_content_resolver import ContentProvider
from onegram.emulation.android_os import Bundle
from onegram.emulation.android_util_misc import AndroidException
from onegram.jvm import JavaObject, java_class, java_interface

_TAG = 'Settings'
_WRITE_SETTINGS = 'android.permission.WRITE_SETTINGS'
_WRITE_SECURE_SETTINGS = 'android.permission.WRITE_SECURE_SETTINGS'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _uri(text):
    from onegram.emulation.android_net import Uri
    return Uri.parse(text)


def _warn(message):
    from onegram import sink
    sink.write(5, _TAG, message)


@java_interface('android.provider.BaseColumns')
class BaseColumns(JavaObject):
    _ID = '_id'
    _COUNT = '_count'


@java_interface('android.provider.OpenableColumns')
class OpenableColumns(JavaObject):
    DISPLAY_NAME = '_display_name'
    SIZE = '_size'


def _parse_int(value, default):
    try:
        return default if value is None else _java_int(value)
    except ValueError:
        return default


def _java_int(value):
    from onegram.emulation.java_lang_core import Integer
    try:
        return Integer.parseInt(value)
    except Exception as error:
        if type(error).__name__ == 'NumberFormatException' or isinstance(error, ValueError):
            raise ValueError(str(value))
        raise


def _java_long(value):
    from onegram.emulation.java_lang_core import Long
    try:
        return Long.parseLong(value)
    except Exception as error:
        if type(error).__name__ == 'NumberFormatException' or isinstance(error, ValueError):
            raise ValueError(str(value))
        raise


def _java_float(value):
    from onegram.emulation.java_lang_core import Float
    try:
        return Float.parseFloat(value)
    except Exception as error:
        if type(error).__name__ == 'NumberFormatException' or isinstance(error, ValueError):
            raise ValueError(str(value))
        raise


def _float_string(value):
    from onegram.emulation.java_lang_core import Float
    return Float.toString(value)


def _parse(value, name, parser):
    if value is None:
        raise Settings.SettingNotFoundException(name)
    try:
        return parser(value)
    except ValueError:
        raise Settings.SettingNotFoundException(name)


def _parse_default(value, default, parser):
    if value is None:
        return default
    try:
        return parser(value)
    except ValueError:
        return default


class _NameValueCache(object):
    def __init__(self, table, keys, readable, readable_max):
        self._table = table
        self._get = 'GET_' + table
        self._put = 'PUT_' + table
        self._delete = 'DELETE_' + table
        self._list = 'LIST_' + table
        self._keys = keys
        self._readable = readable
        self._readable_max = readable_max

    def _check_readable(self, name):
        if name in self._keys:
            if name not in self._readable:
                raise _exc('java.lang.SecurityException', 'Settings key: <%s> is not readable. From S+, settings keys annotated with @hide are restricted to '
                           'system_server and system apps only, unless they are annotated with @Readable.' % name)
            maximum = self._readable_max.get(name)
            if maximum is not None:
                from onegram.emulation.android_content import ApplicationInfo
                if ApplicationInfo().targetSdkVersion > maximum:
                    raise _exc('java.lang.SecurityException', 'Settings key: <%s> is only readable to apps with targetSdkVersion lower than or equal to: %d'
                               % (name, maximum))

    def get(self, resolver, name, user_handle):
        self._check_readable(name)
        arguments = Bundle()
        arguments.putInt(Settings.CALL_METHOD_USER_KEY, int(user_handle))
        result = resolver.call(Settings.AUTHORITY, self._get, name, arguments)
        return None if result is None else result.getString(Settings.NameValueTable.VALUE)

    def put(self, resolver, name, value, user_handle, tag=None, make_default=False, overrideable_by_restore=False):
        arguments = Bundle()
        arguments.putString(Settings.NameValueTable.VALUE, value)
        arguments.putInt(Settings.CALL_METHOD_USER_KEY, int(user_handle))
        if tag is not None:
            arguments.putString(Settings.CALL_METHOD_TAG_KEY, tag)
        if make_default:
            arguments.putBoolean(Settings.CALL_METHOD_MAKE_DEFAULT_KEY, True)
        if overrideable_by_restore:
            arguments.putBoolean(Settings.CALL_METHOD_OVERRIDEABLE_BY_RESTORE_KEY, True)
        resolver.call(Settings.AUTHORITY, self._put, name, arguments)
        return True

    def delete(self, resolver, name, user_handle):
        arguments = Bundle()
        arguments.putInt(Settings.CALL_METHOD_USER_KEY, int(user_handle))
        resolver.call(Settings.AUTHORITY, self._delete, name, arguments)
        return True


_SYSTEM_CACHE = _NameValueCache('system', _data.SYSTEM_KEYS, _data.SYSTEM_READABLE, _data.SYSTEM_READABLE_MAX_TARGET_SDK)
_SECURE_CACHE = _NameValueCache('secure', _data.SECURE_KEYS, _data.SECURE_READABLE, _data.SECURE_READABLE_MAX_TARGET_SDK)
_GLOBAL_CACHE = _NameValueCache('global', _data.GLOBAL_KEYS, _data.GLOBAL_READABLE, _data.GLOBAL_READABLE_MAX_TARGET_SDK)


def _typed_accessors(cls):
    def get_int(resolver, name, *default):
        value = cls.getString(resolver, name)
        if default:
            return _parse_default(value, int(default[0]), _java_int)
        return _parse(value, name, _java_int)

    def get_long(resolver, name, *default):
        value = cls.getString(resolver, name)
        if default:
            return _parse_default(value, int(default[0]), _java_long)
        return _parse(value, name, _java_long)

    def get_float(resolver, name, *default):
        value = cls.getString(resolver, name)
        if default:
            return _parse_default(value, float(default[0]), _java_float)
        return _parse(value, name, _java_float)

    def get_int_for_user(resolver, name, *arguments):
        value = cls.getStringForUser(resolver, name, arguments[-1])
        if len(arguments) == 2:
            return _parse_default(value, int(arguments[0]), _java_int)
        return _parse(value, name, _java_int)

    def get_long_for_user(resolver, name, *arguments):
        value = cls.getStringForUser(resolver, name, arguments[-1])
        if len(arguments) == 2:
            return _parse_default(value, int(arguments[0]), _java_long)
        return _parse(value, name, _java_long)

    def get_float_for_user(resolver, name, *arguments):
        value = cls.getStringForUser(resolver, name, arguments[-1])
        if len(arguments) == 2:
            return _parse_default(value, float(arguments[0]), _java_float)
        return _parse(value, name, _java_float)

    cls.getInt = staticmethod(get_int)
    cls.getLong = staticmethod(get_long)
    cls.getFloat = staticmethod(get_float)
    cls.getIntForUser = staticmethod(get_int_for_user)
    cls.getLongForUser = staticmethod(get_long_for_user)
    cls.getFloatForUser = staticmethod(get_float_for_user)
    cls.putInt = staticmethod(lambda resolver, name, value: cls.putString(resolver, name, str(int(value))))
    cls.putLong = staticmethod(lambda resolver, name, value: cls.putString(resolver, name, str(int(value))))
    cls.putFloat = staticmethod(lambda resolver, name, value: cls.putString(resolver, name, _float_string(value)))
    cls.putIntForUser = staticmethod(lambda resolver, name, value, user: cls.putStringForUser(resolver, name, str(int(value)), user))
    cls.putLongForUser = staticmethod(lambda resolver, name, value, user: cls.putStringForUser(resolver, name, str(int(value)), user))
    cls.putFloatForUser = staticmethod(lambda resolver, name, value, user: cls.putStringForUser(resolver, name, _float_string(value), user))
    return cls


@java_class('android.provider.Settings')
class Settings(JavaObject):
    ACTION_SETTINGS = 'android.settings.SETTINGS'
    ACTION_APN_SETTINGS = 'android.settings.APN_SETTINGS'
    ACTION_LOCATION_SOURCE_SETTINGS = 'android.settings.LOCATION_SOURCE_SETTINGS'
    ACTION_WIRELESS_SETTINGS = 'android.settings.WIRELESS_SETTINGS'
    ACTION_AIRPLANE_MODE_SETTINGS = 'android.settings.AIRPLANE_MODE_SETTINGS'
    EXTRA_SUB_ID = 'android.provider.extra.SUB_ID'
    ACTION_VOICE_CONTROL_AIRPLANE_MODE = 'android.settings.VOICE_CONTROL_AIRPLANE_MODE'
    ACTION_ACCESSIBILITY_SETTINGS = 'android.settings.ACCESSIBILITY_SETTINGS'
    ACTION_USAGE_ACCESS_SETTINGS = 'android.settings.USAGE_ACCESS_SETTINGS'
    INTENT_CATEGORY_USAGE_ACCESS_CONFIG = 'android.intent.category.USAGE_ACCESS_CONFIG'
    METADATA_USAGE_ACCESS_REASON = 'android.settings.metadata.USAGE_ACCESS_REASON'
    ACTION_SECURITY_SETTINGS = 'android.settings.SECURITY_SETTINGS'
    ACTION_MANAGE_UNKNOWN_APP_SOURCES = 'android.settings.MANAGE_UNKNOWN_APP_SOURCES'
    ACTION_REQUEST_SCHEDULE_EXACT_ALARM = 'android.settings.REQUEST_SCHEDULE_EXACT_ALARM'
    ACTION_REQUEST_MANAGE_MEDIA = 'android.settings.REQUEST_MANAGE_MEDIA'
    ACTION_APP_OPEN_BY_DEFAULT_SETTINGS = 'android.settings.APP_OPEN_BY_DEFAULT_SETTINGS'
    ACTION_PRIVACY_SETTINGS = 'android.settings.PRIVACY_SETTINGS'
    ACTION_VPN_SETTINGS = 'android.settings.VPN_SETTINGS'
    ACTION_WIFI_SETTINGS = 'android.settings.WIFI_SETTINGS'
    ACTION_ADVANCED_MEMORY_PROTECTION_SETTINGS = 'android.settings.ADVANCED_MEMORY_PROTECTION_SETTINGS'
    ACTION_WIFI_IP_SETTINGS = 'android.settings.WIFI_IP_SETTINGS'
    ACTION_PROCESS_WIFI_EASY_CONNECT_URI = 'android.settings.PROCESS_WIFI_EASY_CONNECT_URI'
    EXTRA_EASY_CONNECT_ERROR_CODE = 'android.provider.extra.EASY_CONNECT_ERROR_CODE'
    EXTRA_EASY_CONNECT_ATTEMPTED_SSID = 'android.provider.extra.EASY_CONNECT_ATTEMPTED_SSID'
    EXTRA_EASY_CONNECT_CHANNEL_LIST = 'android.provider.extra.EASY_CONNECT_CHANNEL_LIST'
    EXTRA_EASY_CONNECT_BAND_LIST = 'android.provider.extra.EASY_CONNECT_BAND_LIST'
    ACTION_DATA_USAGE_SETTINGS = 'android.settings.DATA_USAGE_SETTINGS'
    ACTION_BLUETOOTH_SETTINGS = 'android.settings.BLUETOOTH_SETTINGS'
    ACTION_APP_SEARCH_SETTINGS = 'android.settings.APP_SEARCH_SETTINGS'
    ACTION_FINGERPRINT_ENROLL = 'android.settings.FINGERPRINT_ENROLL'
    ACTION_BIOMETRIC_ENROLL = 'android.settings.BIOMETRIC_ENROLL'
    EXTRA_BIOMETRIC_AUTHENTICATORS_ALLOWED = 'android.provider.extra.BIOMETRIC_AUTHENTICATORS_ALLOWED'
    ACTION_CAST_SETTINGS = 'android.settings.CAST_SETTINGS'
    ACTION_DATE_SETTINGS = 'android.settings.DATE_SETTINGS'
    ACTION_SOUND_SETTINGS = 'android.settings.SOUND_SETTINGS'
    ACTION_DISPLAY_SETTINGS = 'android.settings.DISPLAY_SETTINGS'
    ACTION_AUTO_ROTATE_SETTINGS = 'android.settings.AUTO_ROTATE_SETTINGS'
    ACTION_NIGHT_DISPLAY_SETTINGS = 'android.settings.NIGHT_DISPLAY_SETTINGS'
    ACTION_LOCALE_SETTINGS = 'android.settings.LOCALE_SETTINGS'
    ACTION_APP_LOCALE_SETTINGS = 'android.settings.APP_LOCALE_SETTINGS'
    ACTION_REGIONAL_PREFERENCES_SETTINGS = 'android.settings.REGIONAL_PREFERENCES_SETTINGS'
    ACTION_VOICE_INPUT_SETTINGS = 'android.settings.VOICE_INPUT_SETTINGS'
    ACTION_INPUT_METHOD_SETTINGS = 'android.settings.INPUT_METHOD_SETTINGS'
    ACTION_INPUT_METHOD_SUBTYPE_SETTINGS = 'android.settings.INPUT_METHOD_SUBTYPE_SETTINGS'
    ACTION_USER_DICTIONARY_SETTINGS = 'android.settings.USER_DICTIONARY_SETTINGS'
    ACTION_HARD_KEYBOARD_SETTINGS = 'android.settings.HARD_KEYBOARD_SETTINGS'
    ACTION_APPLICATION_SETTINGS = 'android.settings.APPLICATION_SETTINGS'
    ACTION_APPLICATION_DEVELOPMENT_SETTINGS = 'android.settings.APPLICATION_DEVELOPMENT_SETTINGS'
    ACTION_QUICK_LAUNCH_SETTINGS = 'android.settings.QUICK_LAUNCH_SETTINGS'
    ACTION_MANAGE_APPLICATIONS_SETTINGS = 'android.settings.MANAGE_APPLICATIONS_SETTINGS'
    ACTION_MANAGE_ALL_APPLICATIONS_SETTINGS = 'android.settings.MANAGE_ALL_APPLICATIONS_SETTINGS'
    ACTION_MANAGE_ALL_SIM_PROFILES_SETTINGS = 'android.settings.MANAGE_ALL_SIM_PROFILES_SETTINGS'
    ACTION_MANAGE_OVERLAY_PERMISSION = 'android.settings.action.MANAGE_OVERLAY_PERMISSION'
    ACTION_MANAGE_WRITE_SETTINGS = 'android.settings.action.MANAGE_WRITE_SETTINGS'
    ACTION_APP_USAGE_SETTINGS = 'android.settings.action.APP_USAGE_SETTINGS'
    ACTION_APPLICATION_DETAILS_SETTINGS = 'android.settings.APPLICATION_DETAILS_SETTINGS'
    ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS = 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS'
    ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS = 'android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'
    ACTION_IGNORE_BACKGROUND_DATA_RESTRICTIONS_SETTINGS = 'android.settings.IGNORE_BACKGROUND_DATA_RESTRICTIONS_SETTINGS'
    ACTION_SYNC_SETTINGS = 'android.settings.SYNC_SETTINGS'
    ACTION_ADD_ACCOUNT = 'android.settings.ADD_ACCOUNT_SETTINGS'
    ACTION_NETWORK_OPERATOR_SETTINGS = 'android.settings.NETWORK_OPERATOR_SETTINGS'
    ACTION_DATA_ROAMING_SETTINGS = 'android.settings.DATA_ROAMING_SETTINGS'
    ACTION_INTERNAL_STORAGE_SETTINGS = 'android.settings.INTERNAL_STORAGE_SETTINGS'
    ACTION_MEMORY_CARD_SETTINGS = 'android.settings.MEMORY_CARD_SETTINGS'
    ACTION_SEARCH_SETTINGS = 'android.search.action.SEARCH_SETTINGS'
    ACTION_DEVICE_INFO_SETTINGS = 'android.settings.DEVICE_INFO_SETTINGS'
    ACTION_NFC_SETTINGS = 'android.settings.NFC_SETTINGS'
    ACTION_NFCSHARING_SETTINGS = 'android.settings.NFCSHARING_SETTINGS'
    ACTION_NFC_PAYMENT_SETTINGS = 'android.settings.NFC_PAYMENT_SETTINGS'
    ACTION_DREAM_SETTINGS = 'android.settings.DREAM_SETTINGS'
    ACTION_NOTIFICATION_ASSISTANT_SETTINGS = 'android.settings.NOTIFICATION_ASSISTANT_SETTINGS'
    ACTION_NOTIFICATION_LISTENER_SETTINGS = 'android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS'
    ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS = 'android.settings.NOTIFICATION_LISTENER_DETAIL_SETTINGS'
    EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME = 'android.provider.extra.NOTIFICATION_LISTENER_COMPONENT_NAME'
    ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS = 'android.settings.NOTIFICATION_POLICY_ACCESS_SETTINGS'
    ACTION_CONDITION_PROVIDER_SETTINGS = 'android.settings.ACTION_CONDITION_PROVIDER_SETTINGS'
    ACTION_CAPTIONING_SETTINGS = 'android.settings.CAPTIONING_SETTINGS'
    ACTION_PRINT_SETTINGS = 'android.settings.ACTION_PRINT_SETTINGS'
    ACTION_ZEN_MODE_PRIORITY_SETTINGS = 'android.settings.ZEN_MODE_PRIORITY_SETTINGS'
    ACTION_VOICE_CONTROL_DO_NOT_DISTURB_MODE = 'android.settings.VOICE_CONTROL_DO_NOT_DISTURB_MODE'
    ACTION_SHOW_REGULATORY_INFO = 'android.settings.SHOW_REGULATORY_INFO'
    ACTION_BATTERY_SAVER_SETTINGS = 'android.settings.BATTERY_SAVER_SETTINGS'
    ACTION_VOICE_CONTROL_BATTERY_SAVER_MODE = 'android.settings.VOICE_CONTROL_BATTERY_SAVER_MODE'
    ACTION_HOME_SETTINGS = 'android.settings.HOME_SETTINGS'
    ACTION_MANAGE_DEFAULT_APPS_SETTINGS = 'android.settings.MANAGE_DEFAULT_APPS_SETTINGS'
    ACTION_ALL_APPS_NOTIFICATION_SETTINGS = 'android.settings.ALL_APPS_NOTIFICATION_SETTINGS'
    ACTION_APP_NOTIFICATION_SETTINGS = 'android.settings.APP_NOTIFICATION_SETTINGS'
    ACTION_CHANNEL_NOTIFICATION_SETTINGS = 'android.settings.CHANNEL_NOTIFICATION_SETTINGS'
    ACTION_APP_NOTIFICATION_BUBBLE_SETTINGS = 'android.settings.APP_NOTIFICATION_BUBBLE_SETTINGS'
    EXTRA_APP_PACKAGE = 'android.provider.extra.APP_PACKAGE'
    EXTRA_CHANNEL_ID = 'android.provider.extra.CHANNEL_ID'
    EXTRA_CONVERSATION_ID = 'android.provider.extra.CONVERSATION_ID'
    EXTRA_CHANNEL_FILTER_LIST = 'android.provider.extra.CHANNEL_FILTER_LIST'
    EXTRA_SUPERVISOR_RESTRICTED_SETTING_KEY = 'android.provider.extra.SUPERVISOR_RESTRICTED_SETTING_KEY'
    SUPERVISOR_VERIFICATION_SETTING_UNKNOWN = 0
    SUPERVISOR_VERIFICATION_SETTING_BIOMETRICS = 1
    ACTION_MANAGE_SUPERVISOR_RESTRICTED_SETTING = 'android.settings.MANAGE_SUPERVISOR_RESTRICTED_SETTING'
    ACTION_VR_LISTENER_SETTINGS = 'android.settings.VR_LISTENER_SETTINGS'
    ACTION_WEBVIEW_SETTINGS = 'android.settings.WEBVIEW_SETTINGS'
    ACTION_SHOW_WORK_POLICY_INFO = 'android.settings.SHOW_WORK_POLICY_INFO'
    ACTION_REQUEST_SET_AUTOFILL_SERVICE = 'android.settings.REQUEST_SET_AUTOFILL_SERVICE'
    ACTION_QUICK_ACCESS_WALLET_SETTINGS = 'android.settings.QUICK_ACCESS_WALLET_SETTINGS'
    ACTION_STORAGE_VOLUME_ACCESS_SETTINGS = 'android.settings.STORAGE_VOLUME_ACCESS_SETTINGS'
    EXTRA_AUTHORITIES = 'authorities'
    EXTRA_ACCOUNT_TYPES = 'account_types'
    EXTRA_INPUT_METHOD_ID = 'input_method_id'
    EXTRA_AIRPLANE_MODE_ENABLED = 'airplane_mode_enabled'
    EXTRA_BATTERY_SAVER_MODE_ENABLED = 'android.settings.extra.battery_saver_mode_enabled'
    EXTRA_DO_NOT_DISTURB_MODE_ENABLED = 'android.settings.extra.do_not_disturb_mode_enabled'
    EXTRA_DO_NOT_DISTURB_MODE_MINUTES = 'android.settings.extra.do_not_disturb_mode_minutes'
    AUTHORITY = 'settings'
    ACTION_WIFI_ADD_NETWORKS = 'android.settings.WIFI_ADD_NETWORKS'
    EXTRA_WIFI_NETWORK_LIST = 'android.provider.extra.WIFI_NETWORK_LIST'
    EXTRA_WIFI_NETWORK_RESULT_LIST = 'android.provider.extra.WIFI_NETWORK_RESULT_LIST'
    ADD_WIFI_RESULT_SUCCESS = 0
    ADD_WIFI_RESULT_ADD_OR_UPDATE_FAILED = 1
    ADD_WIFI_RESULT_ALREADY_EXISTS = 2
    ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION = 'android.settings.MANAGE_ALL_FILES_ACCESS_PERMISSION'
    ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION = 'android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION'
    ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT = 'android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT'
    ACTION_SETTINGS_EMBED_DEEP_LINK_ACTIVITY = 'android.settings.SETTINGS_EMBED_DEEP_LINK_ACTIVITY'
    EXTRA_SETTINGS_EMBEDDED_DEEP_LINK_INTENT_URI = 'android.provider.extra.SETTINGS_EMBEDDED_DEEP_LINK_INTENT_URI'
    EXTRA_SETTINGS_EMBEDDED_DEEP_LINK_HIGHLIGHT_MENU_KEY = 'android.provider.extra.SETTINGS_EMBEDDED_DEEP_LINK_HIGHLIGHT_MENU_KEY'
    CALL_METHOD_GET_SYSTEM = 'GET_system'
    CALL_METHOD_GET_SECURE = 'GET_secure'
    CALL_METHOD_GET_GLOBAL = 'GET_global'
    CALL_METHOD_PUT_SYSTEM = 'PUT_system'
    CALL_METHOD_PUT_SECURE = 'PUT_secure'
    CALL_METHOD_PUT_GLOBAL = 'PUT_global'
    CALL_METHOD_DELETE_SYSTEM = 'DELETE_system'
    CALL_METHOD_DELETE_SECURE = 'DELETE_secure'
    CALL_METHOD_DELETE_GLOBAL = 'DELETE_global'
    CALL_METHOD_LIST_SYSTEM = 'LIST_system'
    CALL_METHOD_LIST_SECURE = 'LIST_secure'
    CALL_METHOD_LIST_GLOBAL = 'LIST_global'
    CALL_METHOD_USER_KEY = '_user'
    CALL_METHOD_TAG_KEY = '_tag'
    CALL_METHOD_MAKE_DEFAULT_KEY = '_make_default'
    CALL_METHOD_OVERRIDEABLE_BY_RESTORE_KEY = '_overrideable_by_restore'

    @staticmethod
    def canDrawOverlays(context):
        return True

    @staticmethod
    def _allowed_to_write_settings(context, throw):
        from onegram.emulation.android_content import PackageManager
        if context.checkCallingOrSelfPermission(_WRITE_SETTINGS) == PackageManager.PERMISSION_GRANTED:
            return True
        if throw:
            raise _exc('java.lang.SecurityException', '%s was not granted  this permission: %s.' % (context.getOpPackageName(), _WRITE_SETTINGS))
        return False

    @java_class('android.provider.Settings$SettingNotFoundException')
    class SettingNotFoundException(AndroidException):
        java_name = 'android.provider.Settings$SettingNotFoundException'

    @java_class('android.provider.Settings$NameValueTable')
    class NameValueTable(BaseColumns):
        NAME = 'name'
        VALUE = 'value'

        @staticmethod
        def putString(resolver, uri, name, value):
            from onegram.emulation.android_database import ContentValues, SQLException
            try:
                values = ContentValues()
                values.put(Settings.NameValueTable.NAME, name)
                values.put(Settings.NameValueTable.VALUE, value)
                resolver.insert(uri, values)
                return True
            except SQLException:
                _warn("Can't set key %s in %s" % (name, uri.toString()))
                return False

        @staticmethod
        def getUriFor(uri, name):
            from onegram.emulation.android_net import Uri
            return Uri.withAppendedPath(uri, name)

    @java_class('android.provider.Settings$Panel')
    class Panel(JavaObject):
        ACTION_INTERNET_CONNECTIVITY = 'android.settings.panel.action.INTERNET_CONNECTIVITY'
        ACTION_NFC = 'android.settings.panel.action.NFC'
        ACTION_WIFI = 'android.settings.panel.action.WIFI'
        ACTION_VOLUME = 'android.settings.panel.action.VOLUME'

    @_typed_accessors
    @java_class('android.provider.Settings$System')
    class System(NameValueTable):
        STAY_ON_WHILE_PLUGGED_IN = 'stay_on_while_plugged_in'
        END_BUTTON_BEHAVIOR = 'end_button_behavior'
        AIRPLANE_MODE_ON = 'airplane_mode_on'
        RADIO_BLUETOOTH = 'bluetooth'
        RADIO_WIFI = 'wifi'
        RADIO_CELL = 'cell'
        RADIO_NFC = 'nfc'
        AIRPLANE_MODE_RADIOS = 'airplane_mode_radios'
        WIFI_SLEEP_POLICY = 'wifi_sleep_policy'
        WIFI_SLEEP_POLICY_DEFAULT = 0
        WIFI_SLEEP_POLICY_NEVER_WHILE_PLUGGED = 1
        WIFI_SLEEP_POLICY_NEVER = 2
        MODE_RINGER = 'mode_ringer'
        WIFI_USE_STATIC_IP = 'wifi_use_static_ip'
        WIFI_STATIC_IP = 'wifi_static_ip'
        WIFI_STATIC_GATEWAY = 'wifi_static_gateway'
        WIFI_STATIC_NETMASK = 'wifi_static_netmask'
        WIFI_STATIC_DNS1 = 'wifi_static_dns1'
        WIFI_STATIC_DNS2 = 'wifi_static_dns2'
        BLUETOOTH_DISCOVERABILITY = 'bluetooth_discoverability'
        BLUETOOTH_DISCOVERABILITY_TIMEOUT = 'bluetooth_discoverability_timeout'
        LOCK_PATTERN_ENABLED = 'lock_pattern_autolock'
        LOCK_PATTERN_VISIBLE = 'lock_pattern_visible_pattern'
        LOCK_PATTERN_TACTILE_FEEDBACK_ENABLED = 'lock_pattern_tactile_feedback_enabled'
        NEXT_ALARM_FORMATTED = 'next_alarm_formatted'
        FONT_SCALE = 'font_scale'
        DEBUG_APP = 'debug_app'
        WAIT_FOR_DEBUGGER = 'wait_for_debugger'
        DIM_SCREEN = 'dim_screen'
        SCREEN_OFF_TIMEOUT = 'screen_off_timeout'
        SCREEN_BRIGHTNESS = 'screen_brightness'
        SCREEN_BRIGHTNESS_MODE = 'screen_brightness_mode'
        SCREEN_BRIGHTNESS_MODE_MANUAL = 0
        SCREEN_BRIGHTNESS_MODE_AUTOMATIC = 1
        SHOW_PROCESSES = 'show_processes'
        ALWAYS_FINISH_ACTIVITIES = 'always_finish_activities'
        MODE_RINGER_STREAMS_AFFECTED = 'mode_ringer_streams_affected'
        MUTE_STREAMS_AFFECTED = 'mute_streams_affected'
        VIBRATE_ON = 'vibrate_on'
        RINGTONE = 'ringtone'
        NOTIFICATION_SOUND = 'notification_sound'
        ALARM_ALERT = 'alarm_alert'
        TEXT_AUTO_REPLACE = 'auto_replace'
        TEXT_AUTO_CAPS = 'auto_caps'
        TEXT_AUTO_PUNCTUATE = 'auto_punctuate'
        TEXT_SHOW_PASSWORD = 'show_password'
        SHOW_GTALK_SERVICE_STATUS = 'SHOW_GTALK_SERVICE_STATUS'
        WALLPAPER_ACTIVITY = 'wallpaper_activity'
        AUTO_TIME = 'auto_time'
        AUTO_TIME_ZONE = 'auto_time_zone'
        TIME_12_24 = 'time_12_24'
        DATE_FORMAT = 'date_format'
        SETUP_WIZARD_HAS_RUN = 'setup_wizard_has_run'
        WINDOW_ANIMATION_SCALE = 'window_animation_scale'
        TRANSITION_ANIMATION_SCALE = 'transition_animation_scale'
        ANIMATOR_DURATION_SCALE = 'animator_duration_scale'
        ACCELEROMETER_ROTATION = 'accelerometer_rotation'
        USER_ROTATION = 'user_rotation'
        VIBRATE_WHEN_RINGING = 'vibrate_when_ringing'
        DTMF_TONE_WHEN_DIALING = 'dtmf_tone'
        DTMF_TONE_TYPE_WHEN_DIALING = 'dtmf_tone_type'
        SOUND_EFFECTS_ENABLED = 'sound_effects_enabled'
        HAPTIC_FEEDBACK_ENABLED = 'haptic_feedback_enabled'
        SHOW_WEB_SUGGESTIONS = 'show_web_suggestions'
        ADB_ENABLED = 'adb_enabled'
        ANDROID_ID = 'android_id'
        BLUETOOTH_ON = 'bluetooth_on'
        DATA_ROAMING = 'data_roaming'
        DEVICE_PROVISIONED = 'device_provisioned'
        HTTP_PROXY = 'http_proxy'
        INSTALL_NON_MARKET_APPS = 'install_non_market_apps'
        LOCATION_PROVIDERS_ALLOWED = 'location_providers_allowed'
        LOGGING_ID = 'logging_id'
        NETWORK_PREFERENCE = 'network_preference'
        PARENTAL_CONTROL_ENABLED = 'parental_control_enabled'
        PARENTAL_CONTROL_LAST_UPDATE = 'parental_control_last_update'
        PARENTAL_CONTROL_REDIRECT_URL = 'parental_control_redirect_url'
        SETTINGS_CLASSNAME = 'settings_classname'
        USB_MASS_STORAGE_ENABLED = 'usb_mass_storage_enabled'
        USE_GOOGLE_MAIL = 'use_google_mail'
        WIFI_MAX_DHCP_RETRY_COUNT = 'wifi_max_dhcp_retry_count'
        WIFI_MOBILE_DATA_TRANSITION_WAKELOCK_TIMEOUT_MS = 'wifi_mobile_data_transition_wakelock_timeout_ms'
        WIFI_NETWORKS_AVAILABLE_NOTIFICATION_ON = 'wifi_networks_available_notification_on'
        WIFI_NETWORKS_AVAILABLE_REPEAT_DELAY = 'wifi_networks_available_repeat_delay'
        WIFI_NUM_OPEN_NETWORKS_KEPT = 'wifi_num_open_networks_kept'
        WIFI_ON = 'wifi_on'
        WIFI_WATCHDOG_ACCEPTABLE_PACKET_LOSS_PERCENTAGE = 'wifi_watchdog_acceptable_packet_loss_percentage'
        WIFI_WATCHDOG_AP_COUNT = 'wifi_watchdog_ap_count'
        WIFI_WATCHDOG_BACKGROUND_CHECK_DELAY_MS = 'wifi_watchdog_background_check_delay_ms'
        WIFI_WATCHDOG_BACKGROUND_CHECK_ENABLED = 'wifi_watchdog_background_check_enabled'
        WIFI_WATCHDOG_BACKGROUND_CHECK_TIMEOUT_MS = 'wifi_watchdog_background_check_timeout_ms'
        WIFI_WATCHDOG_INITIAL_IGNORED_PING_COUNT = 'wifi_watchdog_initial_ignored_ping_count'
        WIFI_WATCHDOG_MAX_AP_CHECKS = 'wifi_watchdog_max_ap_checks'
        WIFI_WATCHDOG_ON = 'wifi_watchdog_on'
        WIFI_WATCHDOG_PING_COUNT = 'wifi_watchdog_ping_count'
        WIFI_WATCHDOG_PING_DELAY_MS = 'wifi_watchdog_ping_delay_ms'
        WIFI_WATCHDOG_PING_TIMEOUT_MS = 'wifi_watchdog_ping_timeout_ms'

        @staticmethod
        def getString(resolver, name):
            return Settings.System.getStringForUser(resolver, name, resolver.getUserId())

        @staticmethod
        def getStringForUser(resolver, name, user_handle):
            if name in _data.SYSTEM_MOVED_TO_SECURE:
                _warn('Setting %s has moved from android.provider.Settings.System to android.provider.Settings.Secure, returning read-only value.' % name)
                return Settings.Secure.getStringForUser(resolver, name, user_handle)
            if name in _data.SYSTEM_MOVED_TO_GLOBAL or name in _data.SYSTEM_MOVED_TO_SECURE_THEN_GLOBAL:
                _warn('Setting %s has moved from android.provider.Settings.System to android.provider.Settings.Global, returning read-only value.' % name)
                return Settings.Global.getStringForUser(resolver, name, user_handle)
            return _SYSTEM_CACHE.get(resolver, name, user_handle)

        @staticmethod
        def putString(resolver, name, value, *overrideable_by_restore):
            return Settings.System._put(resolver, name, value, resolver.getUserId(), bool(overrideable_by_restore and overrideable_by_restore[0]))

        @staticmethod
        def putStringForUser(resolver, name, value, user_handle):
            return Settings.System._put(resolver, name, value, user_handle, False)

        @staticmethod
        def _put(resolver, name, value, user_handle, overrideable_by_restore):
            if name in _data.SYSTEM_MOVED_TO_SECURE:
                _warn('Setting %s has moved from android.provider.Settings.System to android.provider.Settings.Secure, value is unchanged.' % name)
                return False
            if name in _data.SYSTEM_MOVED_TO_GLOBAL or name in _data.SYSTEM_MOVED_TO_SECURE_THEN_GLOBAL:
                _warn('Setting %s has moved from android.provider.Settings.System to android.provider.Settings.Global, value is unchanged.' % name)
                return False
            return _SYSTEM_CACHE.put(resolver, name, value, user_handle, overrideable_by_restore=overrideable_by_restore)

        @staticmethod
        def getUriFor(*arguments):
            if len(arguments) == 2:
                return Settings.NameValueTable.getUriFor(*arguments)
            name = arguments[0]
            if name in _data.SYSTEM_MOVED_TO_SECURE:
                _warn('Setting %s has moved from android.provider.Settings.System to android.provider.Settings.Secure, returning Secure URI.' % name)
                return Settings.NameValueTable.getUriFor(Settings.Secure.CONTENT_URI, name)
            if name in _data.SYSTEM_MOVED_TO_GLOBAL or name in _data.SYSTEM_MOVED_TO_SECURE_THEN_GLOBAL:
                _warn('Setting %s has moved from android.provider.Settings.System to android.provider.Settings.Global, returning read-only global URI.' % name)
                return Settings.NameValueTable.getUriFor(Settings.Global.CONTENT_URI, name)
            return Settings.NameValueTable.getUriFor(Settings.System.CONTENT_URI, name)

        @staticmethod
        def getConfiguration(resolver, configuration):
            font_scale = Settings.System.getFloat(resolver, Settings.System.FONT_SCALE, 1.0)
            configuration.fontScale = font_scale if font_scale >= 0 else 1.0
            locales = Settings.System.getString(resolver, 'system_locales')
            if locales is not None and hasattr(configuration, 'setLocales'):
                from onegram.emulation.android_os_extra import LocaleList
                configuration.setLocales(LocaleList.forLanguageTags(locales))

        @staticmethod
        def putConfiguration(resolver, configuration):
            stored = Settings.System.putFloat(resolver, Settings.System.FONT_SCALE, configuration.fontScale)
            if stored and hasattr(configuration, 'getLocales'):
                stored = Settings.System.putStringForUser(resolver, 'system_locales', configuration.getLocales().toLanguageTags(), resolver.getUserId())
            return stored

        @staticmethod
        def getShowGTalkServiceStatus(resolver):
            return Settings.System.getInt(resolver, Settings.System.SHOW_GTALK_SERVICE_STATUS, 0) != 0

        @staticmethod
        def setShowGTalkServiceStatus(resolver, flag):
            Settings.System.putInt(resolver, Settings.System.SHOW_GTALK_SERVICE_STATUS, 1 if flag else 0)

        @staticmethod
        def canWrite(context):
            return Settings._allowed_to_write_settings(context, False)

    @_typed_accessors
    @java_class('android.provider.Settings$Secure')
    class Secure(NameValueTable):
        DEVELOPMENT_SETTINGS_ENABLED = 'development_settings_enabled'
        ADB_ENABLED = 'adb_enabled'
        ALLOW_MOCK_LOCATION = 'mock_location'
        ANDROID_ID = 'android_id'
        BLUETOOTH_ON = 'bluetooth_on'
        DATA_ROAMING = 'data_roaming'
        DEFAULT_INPUT_METHOD = 'default_input_method'
        SELECTED_INPUT_METHOD_SUBTYPE = 'selected_input_method_subtype'
        INPUT_METHOD_SELECTOR_VISIBILITY = 'input_method_selector_visibility'
        DEVICE_PROVISIONED = 'device_provisioned'
        SECURE_FRP_MODE = 'secure_frp_mode'
        ENABLED_INPUT_METHODS = 'enabled_input_methods'
        HTTP_PROXY = 'http_proxy'
        INSTALL_NON_MARKET_APPS = 'install_non_market_apps'
        LOCATION_PROVIDERS_ALLOWED = 'location_providers_allowed'
        LOCATION_MODE = 'location_mode'
        LOCATION_MODE_OFF = 0
        LOCATION_MODE_SENSORS_ONLY = 1
        LOCATION_MODE_BATTERY_SAVING = 2
        LOCATION_MODE_HIGH_ACCURACY = 3
        LOCK_PATTERN_ENABLED = 'lock_pattern_autolock'
        LOCK_PATTERN_VISIBLE = 'lock_pattern_visible_pattern'
        LOCK_PATTERN_TACTILE_FEEDBACK_ENABLED = 'lock_pattern_tactile_feedback_enabled'
        LOGGING_ID = 'logging_id'
        NETWORK_PREFERENCE = 'network_preference'
        PARENTAL_CONTROL_ENABLED = 'parental_control_enabled'
        PARENTAL_CONTROL_LAST_UPDATE = 'parental_control_last_update'
        PARENTAL_CONTROL_REDIRECT_URL = 'parental_control_redirect_url'
        SETTINGS_CLASSNAME = 'settings_classname'
        USB_MASS_STORAGE_ENABLED = 'usb_mass_storage_enabled'
        USE_GOOGLE_MAIL = 'use_google_mail'
        ACCESSIBILITY_ENABLED = 'accessibility_enabled'
        TOUCH_EXPLORATION_ENABLED = 'touch_exploration_enabled'
        ENABLED_ACCESSIBILITY_SERVICES = 'enabled_accessibility_services'
        ACCESSIBILITY_SPEAK_PASSWORD = 'speak_password'
        ACCESSIBILITY_DISPLAY_INVERSION_ENABLED = 'accessibility_display_inversion_enabled'
        TTS_USE_DEFAULTS = 'tts_use_defaults'
        TTS_DEFAULT_RATE = 'tts_default_rate'
        TTS_DEFAULT_PITCH = 'tts_default_pitch'
        TTS_DEFAULT_SYNTH = 'tts_default_synth'
        TTS_DEFAULT_LANG = 'tts_default_lang'
        TTS_DEFAULT_COUNTRY = 'tts_default_country'
        TTS_DEFAULT_VARIANT = 'tts_default_variant'
        TTS_ENABLED_PLUGINS = 'tts_enabled_plugins'
        WIFI_NETWORKS_AVAILABLE_NOTIFICATION_ON = 'wifi_networks_available_notification_on'
        WIFI_NETWORKS_AVAILABLE_REPEAT_DELAY = 'wifi_networks_available_repeat_delay'
        WIFI_NUM_OPEN_NETWORKS_KEPT = 'wifi_num_open_networks_kept'
        WIFI_ON = 'wifi_on'
        WIFI_WATCHDOG_ACCEPTABLE_PACKET_LOSS_PERCENTAGE = 'wifi_watchdog_acceptable_packet_loss_percentage'
        WIFI_WATCHDOG_AP_COUNT = 'wifi_watchdog_ap_count'
        WIFI_WATCHDOG_BACKGROUND_CHECK_DELAY_MS = 'wifi_watchdog_background_check_delay_ms'
        WIFI_WATCHDOG_BACKGROUND_CHECK_ENABLED = 'wifi_watchdog_background_check_enabled'
        WIFI_WATCHDOG_BACKGROUND_CHECK_TIMEOUT_MS = 'wifi_watchdog_background_check_timeout_ms'
        WIFI_WATCHDOG_INITIAL_IGNORED_PING_COUNT = 'wifi_watchdog_initial_ignored_ping_count'
        WIFI_WATCHDOG_MAX_AP_CHECKS = 'wifi_watchdog_max_ap_checks'
        WIFI_WATCHDOG_ON = 'wifi_watchdog_on'
        WIFI_WATCHDOG_WATCH_LIST = 'wifi_watchdog_watch_list'
        WIFI_WATCHDOG_PING_COUNT = 'wifi_watchdog_ping_count'
        WIFI_WATCHDOG_PING_DELAY_MS = 'wifi_watchdog_ping_delay_ms'
        WIFI_WATCHDOG_PING_TIMEOUT_MS = 'wifi_watchdog_ping_timeout_ms'
        WIFI_MAX_DHCP_RETRY_COUNT = 'wifi_max_dhcp_retry_count'
        WIFI_MOBILE_DATA_TRANSITION_WAKELOCK_TIMEOUT_MS = 'wifi_mobile_data_transition_wakelock_timeout_ms'
        BACKGROUND_DATA = 'background_data'
        ALLOWED_GEOLOCATION_ORIGINS = 'allowed_geolocation_origins'
        RTT_CALLING_MODE = 'rtt_calling_mode'
        SKIP_FIRST_USE_HINTS = 'skip_first_use_hints'

        @staticmethod
        def getString(resolver, name):
            return Settings.Secure.getStringForUser(resolver, name, resolver.getUserId())

        @staticmethod
        def getStringForUser(resolver, name, user_handle):
            if name in _data.SECURE_MOVED_TO_GLOBAL:
                _warn('Setting %s has moved from android.provider.Settings.Secure to android.provider.Settings.Global.' % name)
                return Settings.Global.getStringForUser(resolver, name, user_handle)
            if name in _data.SECURE_MOVED_TO_LOCK_SETTINGS:
                return None
            return _SECURE_CACHE.get(resolver, name, user_handle)

        @staticmethod
        def putString(resolver, name, value):
            return Settings.Secure.putStringForUser(resolver, name, value, resolver.getUserId())

        @staticmethod
        def putStringForUser(resolver, name, value, user_handle):
            if name in _data.SECURE_MOVED_TO_GLOBAL:
                _warn('Setting %s has moved from android.provider.Settings.Secure to android.provider.Settings.Global' % name)
                return Settings.Global.putStringForUser(resolver, name, value, user_handle)
            return _SECURE_CACHE.put(resolver, name, value, user_handle)

        @staticmethod
        def getUriFor(*arguments):
            if len(arguments) == 2:
                return Settings.NameValueTable.getUriFor(*arguments)
            name = arguments[0]
            if name in _data.SECURE_MOVED_TO_GLOBAL:
                _warn('Setting %s has moved from android.provider.Settings.Secure to android.provider.Settings.Global, returning global URI.' % name)
                return Settings.NameValueTable.getUriFor(Settings.Global.CONTENT_URI, name)
            return Settings.NameValueTable.getUriFor(Settings.Secure.CONTENT_URI, name)

        @staticmethod
        def isLocationProviderEnabled(resolver, provider):
            from onegram.emulation.android_text import TextUtils
            allowed = Settings.Secure.getString(resolver, Settings.Secure.LOCATION_PROVIDERS_ALLOWED)
            return TextUtils.delimitedStringContains(allowed, ',', provider)

        @staticmethod
        def setLocationProviderEnabled(resolver, provider, enabled):
            pass

    @_typed_accessors
    @java_class('android.provider.Settings$Global')
    class Global(NameValueTable):
        APPLY_RAMPING_RINGER = 'apply_ramping_ringer'
        AIRPLANE_MODE_ON = 'airplane_mode_on'
        RADIO_BLUETOOTH = 'bluetooth'
        RADIO_WIFI = 'wifi'
        RADIO_CELL = 'cell'
        RADIO_NFC = 'nfc'
        AIRPLANE_MODE_RADIOS = 'airplane_mode_radios'
        WIFI_SLEEP_POLICY = 'wifi_sleep_policy'
        WIFI_SLEEP_POLICY_DEFAULT = 0
        WIFI_SLEEP_POLICY_NEVER_WHILE_PLUGGED = 1
        WIFI_SLEEP_POLICY_NEVER = 2
        AUTO_TIME = 'auto_time'
        AUTO_TIME_ZONE = 'auto_time_zone'
        STAY_ON_WHILE_PLUGGED_IN = 'stay_on_while_plugged_in'
        ADB_ENABLED = 'adb_enabled'
        BLUETOOTH_ON = 'bluetooth_on'
        DATA_ROAMING = 'data_roaming'
        DEVELOPMENT_SETTINGS_ENABLED = 'development_settings_enabled'
        DEVICE_PROVISIONED = 'device_provisioned'
        SECURE_FRP_MODE = 'secure_frp_mode'
        INSTALL_NON_MARKET_APPS = 'install_non_market_apps'
        NETWORK_PREFERENCE = 'network_preference'
        USB_MASS_STORAGE_ENABLED = 'usb_mass_storage_enabled'
        USE_GOOGLE_MAIL = 'use_google_mail'
        WIFI_NETWORKS_AVAILABLE_NOTIFICATION_ON = 'wifi_networks_available_notification_on'
        WIFI_NETWORKS_AVAILABLE_REPEAT_DELAY = 'wifi_networks_available_repeat_delay'
        WIFI_NUM_OPEN_NETWORKS_KEPT = 'wifi_num_open_networks_kept'
        WIFI_ON = 'wifi_on'
        WIFI_WATCHDOG_ON = 'wifi_watchdog_on'
        WIFI_MAX_DHCP_RETRY_COUNT = 'wifi_max_dhcp_retry_count'
        WIFI_MOBILE_DATA_TRANSITION_WAKELOCK_TIMEOUT_MS = 'wifi_mobile_data_transition_wakelock_timeout_ms'
        WIFI_DEVICE_OWNER_CONFIGS_LOCKDOWN = 'wifi_device_owner_configs_lockdown'
        MODE_RINGER = 'mode_ringer'
        HTTP_PROXY = 'http_proxy'
        WINDOW_ANIMATION_SCALE = 'window_animation_scale'
        TRANSITION_ANIMATION_SCALE = 'transition_animation_scale'
        ANIMATOR_DURATION_SCALE = 'animator_duration_scale'
        DEBUG_APP = 'debug_app'
        WAIT_FOR_DEBUGGER = 'wait_for_debugger'
        SHOW_PROCESSES = 'show_processes'
        ALWAYS_FINISH_ACTIVITIES = 'always_finish_activities'
        DEVICE_NAME = 'device_name'
        BOOT_COUNT = 'boot_count'
        CONTACT_METADATA_SYNC_ENABLED = 'contact_metadata_sync_enabled'

        @staticmethod
        def getString(resolver, name):
            return Settings.Global.getStringForUser(resolver, name, resolver.getUserId())

        @staticmethod
        def getStringForUser(resolver, name, user_handle):
            if name in _data.GLOBAL_MOVED_TO_SECURE:
                _warn('Setting %s has moved from android.provider.Settings.Global to android.provider.Settings.Secure, returning read-only value.' % name)
                return Settings.Secure.getStringForUser(resolver, name, user_handle)
            if name in _data.GLOBAL_MOVED_TO_SYSTEM:
                _warn('Setting %s has moved from android.provider.Settings.Global to android.provider.Settings.System, returning read-only value.' % name)
                return Settings.System.getStringForUser(resolver, name, user_handle)
            return _GLOBAL_CACHE.get(resolver, name, user_handle)

        @staticmethod
        def putString(resolver, name, value):
            return Settings.Global.putStringForUser(resolver, name, value, resolver.getUserId())

        @staticmethod
        def putStringForUser(resolver, name, value, user_handle):
            if name in _data.GLOBAL_MOVED_TO_SECURE:
                _warn('Setting %s has moved from android.provider.Settings.Global to android.provider.Settings.Secure, value is unchanged.' % name)
                return Settings.Secure.putStringForUser(resolver, name, value, user_handle)
            if name in _data.GLOBAL_MOVED_TO_SYSTEM:
                _warn('Setting %s has moved from android.provider.Settings.Global to android.provider.Settings.System, value is unchanged.' % name)
                return Settings.System.putStringForUser(resolver, name, value, user_handle)
            return _GLOBAL_CACHE.put(resolver, name, value, user_handle)

        @staticmethod
        def getUriFor(*arguments):
            if len(arguments) == 2:
                return Settings.NameValueTable.getUriFor(*arguments)
            return Settings.NameValueTable.getUriFor(Settings.Global.CONTENT_URI, arguments[0])


Settings.System.CONTENT_URI = _uri('content://settings/system')
Settings.System.DEFAULT_RINGTONE_URI = Settings.System.getUriFor(Settings.System.RINGTONE)
Settings.System.DEFAULT_NOTIFICATION_URI = Settings.System.getUriFor(Settings.System.NOTIFICATION_SOUND)
Settings.System.DEFAULT_ALARM_ALERT_URI = Settings.System.getUriFor(Settings.System.ALARM_ALERT)
Settings.Secure.CONTENT_URI = _uri('content://settings/secure')
Settings.Global.CONTENT_URI = _uri('content://settings/global')


def _device_value(table, name):
    from onegram.native import native_views
    if not native_views.available():
        return None
    from onegram import objc
    from onegram.native import uikit
    if table == 'system' and name == 'screen_brightness':
        screen = uikit.cls('UIScreen').send('mainScreen')
        if screen.responds('brightness'):
            return str(int(round(float(screen.send('brightness')) * 255.0)))
    if table == 'global' and name == 'device_name':
        device = uikit.cls('UIDevice').send('currentDevice')
        return objc.to_python(device.send('name'))
    return None


def _apply_device_value(table, name, value):
    from onegram.native import native_views
    if not native_views.available() or table != 'system' or name != 'screen_brightness':
        return
    from onegram.native import uikit
    level = _parse_default(value, None, _java_int)
    if level is None:
        return

    def apply():
        screen = uikit.cls('UIScreen').send('mainScreen')
        if screen.responds('setBrightness:'):
            screen.send('setBrightness:', max(0.0, min(1.0, level / 255.0)))
    native_views.post(apply)


_TABLES = ('system', 'secure', 'global')


def _effective_defaults():
    tables = {'system': {}, 'secure': {}, 'global': {}}
    moved = {'system': ((_data.SYSTEM_MOVED_TO_SECURE, 'secure'), (_data.SYSTEM_MOVED_TO_GLOBAL, 'global'),
                        (_data.SYSTEM_MOVED_TO_SECURE_THEN_GLOBAL, 'global')),
             'secure': ((_data.SECURE_MOVED_TO_GLOBAL, 'global'),),
             'global': ((_data.GLOBAL_MOVED_TO_SECURE, 'secure'), (_data.GLOBAL_MOVED_TO_SYSTEM, 'system'))}
    for table, values in (('system', _data.SYSTEM_DEFAULTS), ('secure', _data.SECURE_DEFAULTS), ('global', _data.GLOBAL_DEFAULTS)):
        for name, value in values.items():
            target = next((destination for keys, destination in moved[table] if name in keys), table)
            tables[target].setdefault(name, value)
    return tables


_DEFAULTS = _effective_defaults()


class _SettingsState(object):
    def __init__(self, table):
        self.table = table
        self.lock = threading.RLock()
        self.values = None
        self.generation = 0

    def _path(self):
        from onegram import paths
        directory = os.path.join(paths.get('data'), 'system', 'users', '0')
        os.makedirs(directory, exist_ok=True)
        return os.path.join(directory, 'settings_%s.json' % self.table)

    def load(self):
        with self.lock:
            if self.values is not None:
                return self.values
            try:
                with open(self._path(), 'r', encoding='utf-8') as handle:
                    self.values = dict(json.load(handle))
            except (OSError, ValueError):
                self.values = dict(_DEFAULTS[self.table])
                if self.table == 'secure':
                    self.values['android_id'] = secrets.token_hex(8)
                if self.table == 'global':
                    from onegram.emulation.android_os import Build
                    self.values.setdefault('device_name', Build.MODEL)
                self._store()
            return self.values

    def _store(self):
        path = self._path()
        temporary = path + '.tmp'
        with open(temporary, 'w', encoding='utf-8') as handle:
            json.dump(self.values, handle, sort_keys=True)
        os.replace(temporary, path)

    def get(self, name):
        live = _device_value(self.table, name)
        if live is not None:
            return live
        with self.lock:
            return self.load().get(name)

    def put(self, name, value):
        with self.lock:
            values = self.load()
            if name in values and values[name] == value and _device_value(self.table, name) is None:
                return False
            if value is None:
                values.pop(name, None)
            else:
                values[name] = value
            self.generation += 1
            self._store()
        _apply_device_value(self.table, name, value)
        return True

    def delete(self, name):
        with self.lock:
            values = self.load()
            if name not in values:
                return False
            del values[name]
            self.generation += 1
            self._store()
        return True

    def items(self):
        with self.lock:
            return sorted(self.load().items())


@java_class('com.android.providers.settings.SettingsProvider')
class SettingsProvider(ContentProvider):
    _COLUMNS = ('_id', 'name', 'value')

    def __init__(self):
        ContentProvider.__init__(self)
        self._states = {table: _SettingsState(table) for table in _TABLES}

    def onCreate(self):
        return True

    def _enforce_write(self, table, name):
        from onegram.emulation.android_content import PackageManager
        context = self.getContext()
        if table == 'system':
            if context.checkCallingOrSelfPermission(_WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED:
                return
            Settings._allowed_to_write_settings(context, True)
            if name not in _data.SYSTEM_PUBLIC:
                raise _exc('java.lang.IllegalArgumentException', 'You cannot change private secure settings.')
            return
        if context.checkCallingOrSelfPermission(_WRITE_SECURE_SETTINGS) != PackageManager.PERMISSION_GRANTED:
            raise _exc('java.lang.SecurityException', 'Permission denial: writing to settings requires:' + _WRITE_SECURE_SETTINGS)

    def _notify(self, table, name):
        from onegram.emulation.android_net import Uri
        uri = Uri.withAppendedPath({'system': Settings.System.CONTENT_URI, 'secure': Settings.Secure.CONTENT_URI,
                                    'global': Settings.Global.CONTENT_URI}[table], name)
        self.getContext().getContentResolver().notifyChange(uri, None, 0)

    def get_setting(self, table, name):
        return self._states[table].get(name)

    def put_setting(self, table, name, value, enforce=True):
        if enforce:
            self._enforce_write(table, name)
        if self._states[table].put(name, value):
            self._notify(table, name)
        return True

    def delete_setting(self, table, name, enforce=True):
        if enforce:
            self._enforce_write(table, name)
        if self._states[table].delete(name):
            self._notify(table, name)
            return True
        return False

    def call(self, *arguments):
        if len(arguments) == 4:
            arguments = arguments[1:]
        method, name, extras = arguments
        method = str(method)
        prefix, _separator, table = method.partition('_')
        if table not in self._states:
            _warn('call() with invalid method: ' + method)
            return None
        if prefix == 'GET':
            result = Bundle()
            result.putString(Settings.NameValueTable.VALUE, self.get_setting(table, name))
            return result
        if prefix == 'PUT':
            value = extras.getString(Settings.NameValueTable.VALUE) if extras is not None else None
            self.put_setting(table, name, value)
            return None
        if prefix == 'DELETE':
            self.delete_setting(table, name)
            return None
        if prefix == 'LIST':
            result = Bundle()
            from onegram.jcollections import ArrayList
            result.putStringArrayList('result_settings_list', ArrayList(['%s=%s' % item for item in self._states[table].items()]))
            return result
        _warn('call() with invalid method: ' + method)
        return None

    def _table_for(self, uri, require_name=False):
        segments = uri.getPathSegments()
        if segments.size() == 0 or segments.size() > 2:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid URI: ' + uri.toString())
        table = segments.get(0)
        if table not in self._states:
            raise _exc('java.lang.IllegalArgumentException', 'Bad root path: ' + table)
        name = segments.get(1) if segments.size() == 2 else None
        if require_name and name is None:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid URI: ' + uri.toString())
        return table, name

    def query(self, uri, projection, *arguments):
        if len(arguments) == 2:
            return ContentProvider.query(self, uri, projection, *arguments)
        from onegram.emulation.android_database import MatrixCursor
        table, name = self._table_for(uri)
        selection = arguments[0]
        selection_arguments = arguments[1]
        if name is None and selection is not None and selection_arguments is not None and len(selection_arguments) == 1 \
                and selection.replace(' ', '') == 'name=?':
            name = selection_arguments[0]
        columns = list(projection) if projection is not None else list(SettingsProvider._COLUMNS)
        for column in columns:
            if column not in SettingsProvider._COLUMNS:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid column: ' + column)
        cursor = MatrixCursor(jvm.array_type('java.lang.String')(columns), 1)
        if name is not None:
            if table == 'secure' or table == 'global' or table == 'system':
                {'system': _SYSTEM_CACHE, 'secure': _SECURE_CACHE, 'global': _GLOBAL_CACHE}[table]._check_readable(name)
            value = self.get_setting(table, name)
            if value is not None:
                cursor.addRow([self._column(column, index=0, name=name, value=value) for column in columns])
            return cursor
        for index, (key, value) in enumerate(self._states[table].items()):
            cursor.addRow([self._column(column, index=index, name=key, value=value) for column in columns])
        return cursor

    @staticmethod
    def _column(column, index, name, value):
        if column == '_id':
            return index
        if column == 'name':
            return name
        return value

    def getType(self, uri):
        table, name = self._table_for(uri)
        if name is None:
            return 'vnd.android.cursor.dir/' + table
        return 'vnd.android.cursor.item/' + table

    def insert(self, uri, values, *extras):
        table, _name = self._table_for(uri)
        name = values.getAsString(Settings.NameValueTable.NAME) if values is not None else None
        if not name:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid name: ' + str(name))
        value = values.getAsString(Settings.NameValueTable.VALUE)
        self.put_setting(table, name, value)
        from onegram.emulation.android_net import Uri
        return Uri.withAppendedPath(uri, name)

    def bulkInsert(self, uri, values):
        count = 0
        for value in values:
            if self.insert(uri, value) is not None:
                count += 1
        return count

    def delete(self, uri, *arguments):
        if len(arguments) == 1:
            return ContentProvider.delete(self, uri, *arguments)
        table, name = self._table_for(uri)
        selection, selection_arguments = arguments
        if name is None and selection is not None and selection_arguments is not None and len(selection_arguments) == 1 \
                and selection.replace(' ', '') == 'name=?':
            name = selection_arguments[0]
        if name is None:
            return 0
        return 1 if self.delete_setting(table, name) else 0

    def update(self, uri, values, *arguments):
        if len(arguments) == 1:
            return ContentProvider.update(self, uri, values, *arguments)
        table, name = self._table_for(uri)
        selection, selection_arguments = arguments
        if name is None:
            name = values.getAsString(Settings.NameValueTable.NAME)
        if not name:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid name: ' + str(name))
        self.put_setting(table, name, values.getAsString(Settings.NameValueTable.VALUE))
        return 1

    def openFile(self, uri, mode, *signal):
        raise jvm.python_class('java.io.FileNotFoundException')('Direct file access no longer supported; ringtone playback is available through android.media.Ringtone')
