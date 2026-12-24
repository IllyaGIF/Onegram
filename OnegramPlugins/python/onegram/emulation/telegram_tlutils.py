import zlib

from onegram import jvm, tl
from onegram.emulation.java_lang_core import Enum, Long, define_enum, utf16, wrap
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class


def _tl(container, name):
    return tl.containers()[container][name]


def _is(value, container, *names):
    members = tl.containers()[container]
    return value is not None and any(isinstance(value, members[name]) for name in names)


def _java_class(value):
    return jvm.find_class(value)


def _exc(name, message=None):
    cls = jvm.python_class(name)
    return cls() if message is None else cls(message)


def _ldiv(left, right):
    if right == 0:
        raise _exc('java.lang.ArithmeticException', '/ by zero')
    quotient = abs(left) // abs(right)
    return wrap(-quotient if (left < 0) != (right < 0) else quotient, 64)


def _lrem(left, right):
    return wrap(left - right * _ldiv(left, right), 64)


_SEND_REQUESTS = ('TL_messages_sendMessage', 'TL_messages_sendMedia', 'TL_messages_sendInlineBotResult', 'TL_messages_forwardMessages',
                  'TL_messages_sendMultiMedia')


def _ephemeral_send(request):
    return _is(request, 'TL_ephemeral', 'TL_sendMessage')


@java_class('org.telegram.messenger.utils.tlutils.TlUtils')
class TlUtils(JavaObject):
    @staticmethod
    def validateEntities(entities, text):
        from onegram.emulation.telegram_messenger import ApplicationLoader
        if entities is None or entities.isEmpty() or ApplicationLoader.isAndroidTestEnvironment():
            return
        text_length = len(utf16(text)) if text is not None else 0
        for index in range(entities.size()):
            entity = entities.get(index)
            if entity is None or entity.offset < 0 or entity.offset > text_length or entity.length <= 0 or \
                    entity.length > text_length - entity.offset:
                entities.clear()
                return

    @staticmethod
    def getInputPeerFromSendMessageRequest(request):
        if _is(request, 'TLRPC', 'TL_messages_forwardMessages'):
            return request.to_peer
        if _is(request, 'TLRPC', *_SEND_REQUESTS) or _ephemeral_send(request):
            return request.peer
        return None

    @staticmethod
    def getInputReplyToFromSendMessageRequest(request):
        if _is(request, 'TLRPC', *_SEND_REQUESTS) or _ephemeral_send(request):
            return request.reply_to
        return None

    @staticmethod
    def getMessageFromSendMessageRequest(request):
        from onegram.emulation.android_text import TextUtils
        if _is(request, 'TLRPC', 'TL_messages_sendMessage', 'TL_messages_sendMedia') or _ephemeral_send(request):
            return request.message
        if _is(request, 'TLRPC', 'TL_messages_sendMultiMedia'):
            for media in request.multi_media:
                if not TextUtils.isEmpty(media.message):
                    return media.message
        return None

    @staticmethod
    def setInputReplyToFromSendMessageRequest(request, reply_to):
        if _ephemeral_send(request):
            request.reply_to = reply_to
            request.flags |= tl.TLObject.FLAG_5
        elif _is(request, 'TLRPC', *_SEND_REQUESTS):
            request.reply_to = reply_to
            request.flags |= 1

    @staticmethod
    def findFirstInstance(values, cls):
        cls = _java_class(cls)
        if values is None or cls is None:
            return None
        for entry in values:
            if cls.isInstance(entry):
                return cls.cast(entry)
        return None

    @staticmethod
    def findAllInstances(values, cls):
        cls = _java_class(cls)
        result = ArrayList()
        if values is None or cls is None:
            return result
        for entry in values:
            if cls.isInstance(entry):
                result.add(cls.cast(entry))
        return result

    @staticmethod
    def getOrCalculateRandomIdFromSendMessageRequest(request):
        from onegram.emulation.telegram_media import MediaDataController
        if _is(request, 'TLRPC', 'TL_messages_forwardMessages'):
            hash_value = 0
            for value in request.random_id:
                hash_value = MediaDataController.calcHash(hash_value, value)
            return hash_value
        if _is(request, 'TLRPC', 'TL_messages_sendMultiMedia'):
            hash_value = 0
            for media in request.multi_media:
                hash_value = MediaDataController.calcHash(hash_value, media.random_id)
            return hash_value
        if _is(request, 'TLRPC', *_SEND_REQUESTS) or _ephemeral_send(request):
            return request.random_id
        return 0

    @staticmethod
    def isInstance(value, *classes):
        if len(classes) == 1 and isinstance(classes[0], (list, tuple)):
            classes = classes[0]
        if value is None or classes is None:
            return False
        return any(_java_class(cls).isInstance(value) for cls in classes)

    @staticmethod
    def _gift_document(gift, attribute_name):
        document = gift.sticker
        if gift.attributes is not None and document is None:
            for attribute in gift.attributes:
                if _is(attribute, 'TL_stars', attribute_name):
                    document = attribute.document
                    break
        return document

    @staticmethod
    def getGiftDocument(gift):
        return TlUtils._gift_document(gift, 'starGiftAttributeModel')

    @staticmethod
    def getGiftDocumentPattern(gift):
        return TlUtils._gift_document(gift, 'starGiftAttributePattern')

    @staticmethod
    def getThemeEmoticonOrGiftTitle(chat_theme):
        if _is(chat_theme, 'TLRPC', 'TL_chatTheme'):
            return chat_theme.emoticon
        if _is(chat_theme, 'TLRPC', 'TL_chatThemeUniqueGift'):
            return chat_theme.gift.title
        return None

    @staticmethod
    def applyGroupCallUpdate(old_group_call, new_group_call):
        if _is(new_group_call, 'TLRPC', 'TL_groupCall') and _is(old_group_call, 'TLRPC', 'TL_groupCall') and new_group_call.min:
            new_group_call.can_change_join_muted = old_group_call.can_change_join_muted
            new_group_call.can_start_video = old_group_call.can_start_video
            new_group_call.creator = old_group_call.creator
            new_group_call.can_change_messages_enabled = old_group_call.can_change_messages_enabled
        return new_group_call

    @staticmethod
    def toInputMediaGeo(location):
        if _is(location, 'TLRPC', 'TL_messageMediaVenue'):
            input_media = _tl('TLRPC', 'TL_inputMediaVenue')()
            input_media.address = location.address
            input_media.title = location.title
            input_media.provider = location.provider
            input_media.venue_id = location.venue_id
            input_media.venue_type = ''
        elif _is(location, 'TLRPC', 'TL_messageMediaGeoLive'):
            input_media = _tl('TLRPC', 'TL_inputMediaGeoLive')()
            input_media.period = location.period
            input_media.flags |= 2
            if location.heading != 0:
                input_media.heading = location.heading
                input_media.flags |= 4
            if location.proximity_notification_radius != 0:
                input_media.proximity_notification_radius = location.proximity_notification_radius
                input_media.flags |= 8
        else:
            input_media = _tl('TLRPC', 'TL_inputMediaGeoPoint')()
        input_media.geo_point = _tl('TLRPC', 'TL_inputGeoPoint')()
        input_media.geo_point.lat = location.geo.lat
        input_media.geo_point._long = location.geo._long
        return input_media

    @staticmethod
    def calculateAnswerShuffleHash(poll, user_id):
        if poll is None:
            return
        for index in range(poll.answers.size()):
            poll.answers.get(index).unshuffled_index = index
        if not poll.creator and poll.shuffle_answers:
            user_bytes = str(int(user_id)).encode('utf-8')
            poll_bytes = str(int(poll.id)).encode('utf-8')
            for index in range(poll.answers.size()):
                answer = poll.answers.get(index)
                if answer.option is None:
                    continue
                answer.shuffle_hash = zlib.crc32(poll_bytes, zlib.crc32(tl._bytes(answer.option), zlib.crc32(user_bytes)))
            poll.shuffled_answers = ArrayList(poll.answers)
            poll.shuffled_answers.sort(lambda first, second: Long.compareUnsigned(first.shuffle_hash, second.shuffle_hash))

    @staticmethod
    def tlEquals(first, second):
        if first is second:
            return True
        if first is None or second is None:
            return False
        size = first.getObjectSize()
        if size != second.getObjectSize():
            return False
        try:
            first_data = tl.NativeByteBuffer(size)
            first.serializeToStream(first_data)
            second_data = tl.NativeByteBuffer(size)
            second.serializeToStream(second_data)
            return tl._bytes(first_data.toByteArray()) == tl._bytes(second_data.toByteArray())
        except BaseException as error:
            raise jvm.python_class('java.lang.RuntimeException')(error)


@java_class('org.telegram.messenger.utils.tlutils.TLKeyboardHelper')
class TLKeyboardHelper(JavaObject):
    @staticmethod
    def isButtonWebView(button):
        keyboard = tl.containers()['TL_keyboard']
        return TLKeyboardHelper.isType(button, keyboard['TL_inlineButtonTypeWebView']) or \
            TLKeyboardHelper.isType(button, keyboard['TL_buttonTypeSimpleWebView'])

    @staticmethod
    def isType(button, cls):
        return TLKeyboardHelper.getType(button, cls) is not None

    @staticmethod
    def getType(button, cls):
        cls = _java_class(cls)
        if button is None or cls is None:
            return None
        button_type = button.getType()
        if cls.isInstance(button_type):
            return cls.cast(button_type)
        return None

    @staticmethod
    def isForceReply(reply_markup):
        if reply_markup is None:
            return False
        if _is(reply_markup, 'TLRPC', 'TL_replyKeyboardForceReply'):
            return True
        if _is(reply_markup, 'TLRPC', 'TL_replyInlineMarkup', 'TL_replyKeyboardMarkup'):
            return bool(reply_markup.force_reply)
        return False


@java_class('org.telegram.messenger.utils.tlutils.AmountUtils$Currency')
class Currency(Enum):
    pass


define_enum(Currency, ('STARS', 'TON'))

_TEN_POW = 9
_DECIMALS = 1000000000


def _messages_controller():
    from onegram.emulation.telegram_messages import MessagesController
    from onegram.emulation.telegram_messenger import UserConfig
    return MessagesController.getInstance(UserConfig.selectedAccount)


def _big_decimal():
    from onegram.emulation.java_math import BigDecimal
    return BigDecimal


@java_class('org.telegram.messenger.utils.tlutils.AmountUtils$Amount')
class Amount(JavaObject):
    def __init__(self, currency, nanos):
        if currency is None:
            raise _exc('java.lang.NullPointerException')
        self.currency = currency
        self._nanos = wrap(int(nanos), 64)

    def asDecimal(self):
        return _ldiv(self._nanos, _DECIMALS)

    def asNano(self):
        return self._nanos

    def asDouble(self):
        return float(self._nanos) / _DECIMALS

    def asDecimalString(self):
        from onegram.emulation.java_math import MathContext
        decimal = _big_decimal()
        return decimal(self.asNano()).divide(decimal.valueOf(_DECIMALS), MathContext.UNLIMITED).stripTrailingZeros().toPlainString()

    def asFormatString(self, thousands_separator=','):
        from onegram.emulation.telegram_messenger import LocaleController
        text = LocaleController.formatNumber(self.asDecimal(), thousands_separator)
        part = _lrem(self._nanos, _DECIMALS)
        if part == 0:
            return text
        digits = str(part)
        return text + '.' + '0' * (_TEN_POW - len(digits)) + digits.rstrip('0')

    def isZero(self):
        return self._nanos == 0

    def isRound(self):
        return _lrem(self._nanos, _DECIMALS) == 0

    def formatAsDecimalSpaced(self):
        from onegram.emulation.android_resources import R
        from onegram.emulation.telegram_messenger import LocaleController
        if self.isRound():
            key = 'StarsCount' if self.currency is Currency.STARS else 'TonCount'
            return LocaleController.formatPluralStringSpaced(key, wrap(self.asDecimal(), 32))
        resource = R.string.StarsCountX if self.currency is Currency.STARS else R.string.TonCountX
        return LocaleController.formatString(resource, self.asDecimalString())

    def _equals(self, other):
        if self is other:
            return True
        return isinstance(other, Amount) and Amount._static_equals(self, other)

    def applyPerMille(self, per_mille):
        return Amount.fromNano(_ldiv(wrap(self._nanos * int(per_mille), 64), 1000), self.currency)

    def round(self, decimals):
        digits = _TEN_POW - int(decimals)
        if digits <= 0:
            return self
        scale = 10 ** digits
        return Amount.fromNano(wrap(_ldiv(self._nanos, scale) * scale, 64), self.currency)

    @staticmethod
    def fromUsd(usd, currency):
        if currency is Currency.TON:
            return Amount.fromDecimal(float(usd) / _messages_controller().config.tonUsdRate.get(), Currency.TON).round(2)
        if currency is Currency.STARS:
            return Amount.fromDecimal(float(usd) * 100000 / _messages_controller().starsUsdSellRate1000, Currency.STARS).round(0)
        return Amount.fromDecimal(0, currency)

    def convertToUsd(self):
        if self.currency is Currency.STARS:
            return self.asDouble() / 1000 * _messages_controller().starsUsdSellRate1000 / 100
        if self.currency is Currency.TON:
            return self.asDouble() * _messages_controller().config.tonUsdRate.get()
        return 0.0

    def convertTo(self, currency):
        if self.currency is currency:
            return self
        return Amount.fromUsd(self.convertToUsd(), currency)

    def toTl(self):
        if self.currency is Currency.STARS:
            amount = _tl('TL_stars', 'TL_starsAmount')()
            amount.amount = _ldiv(self._nanos, _DECIMALS)
            amount.nanos = wrap(_lrem(self._nanos, _DECIMALS), 32)
            return amount
        if self.currency is Currency.TON:
            amount = _tl('TL_stars', 'TL_starsTonAmount')()
            amount.amount = self._nanos
            return amount
        return None

    @staticmethod
    def fromNano(nanos, currency):
        if currency is None:
            return None
        return Amount(currency, nanos)

    @staticmethod
    def fromDecimal(decimal, currency):
        if currency is None:
            return None
        if isinstance(decimal, str):
            try:
                big = _big_decimal()(decimal).multiply(_big_decimal().valueOf(_DECIMALS))
            except jvm.python_class('java.lang.NumberFormatException'):
                return None
            if big.compareTo(_big_decimal().valueOf(9223372036854775807)) > 0:
                return None
            return Amount.fromNano(big.longValue(), currency)
        if isinstance(decimal, float):
            return Amount(currency, tl.d2l(decimal * _DECIMALS))
        return Amount(currency, wrap(int(decimal) * _DECIMALS, 64))

    @staticmethod
    def of(amount):
        if _is(amount, 'TL_stars', 'TL_starsAmount'):
            return Amount.fromNano(wrap(amount.amount * _DECIMALS + amount.nanos, 64), Currency.STARS)
        if _is(amount, 'TL_stars', 'TL_starsTonAmount'):
            return Amount.fromNano(amount.amount, Currency.TON)
        return None

    @staticmethod
    def ofSafe(amount):
        result = Amount.of(amount)
        return result if result is not None else Amount.fromNano(0, Currency.STARS)

    @staticmethod
    def _static_equals(first, second):
        if not isinstance(first, Amount) and first is not None:
            first = Amount.of(first)
        if not isinstance(second, Amount) and second is not None:
            second = Amount.of(second)
        if first is second:
            return True
        if first is None or second is None:
            return False
        return first.currency is second.currency and first._nanos == second._nanos


Amount.equals = jvm.StaticOrInstance(Amount._static_equals, Amount._equals, (1,))


class _AmountLimit(object):
    __slots__ = ('min', 'max')

    def __init__(self, minimum, maximum):
        self.min = minimum
        self.max = maximum


@java_class('org.telegram.messenger.utils.tlutils.AmountUtils$AmountLimits')
class AmountLimits(JavaObject):
    OK = 0
    TOO_SMALL = -1
    TOO_BIG = 1

    def __init__(self):
        self._limits = [None] * len(Currency.values())

    def set(self, minimum, maximum):
        from onegram.emulation.telegram_messenger import BuildConfig
        if minimum.currency is not maximum.currency:
            if BuildConfig.DEBUG_PRIVATE_VERSION:
                raise _exc('java.lang.IllegalArgumentException')
            return
        self._limits[minimum.currency.ordinal()] = _AmountLimit(minimum, maximum)

    def setAsNano(self, currency, nano_min, nano_max):
        self.set(Amount.fromNano(nano_min, currency), Amount.fromNano(nano_max, currency))

    def setAsDecimal(self, currency, decimal_min, decimal_max):
        self.set(Amount.fromDecimal(int(decimal_min), currency), Amount.fromDecimal(int(decimal_max), currency))

    def _limit(self, currency):
        limit = self._limits[currency.ordinal()]
        if limit is None:
            raise _exc('java.lang.NullPointerException')
        return limit

    def getMin(self, currency):
        return self._limit(currency).min

    def getMax(self, currency):
        return self._limit(currency).max

    def check(self, amount):
        limit = self._limits[amount.currency.ordinal()]
        if limit is None:
            return AmountLimits.OK
        nanos = amount.asNano()
        if nanos > limit.max.asNano():
            return AmountLimits.TOO_BIG
        if nanos < limit.min.asNano():
            return AmountLimits.TOO_SMALL
        return AmountLimits.OK


@java_class('org.telegram.messenger.utils.tlutils.AmountUtils')
class AmountUtils(JavaObject):
    Currency = Currency
    Amount = Amount
    AmountLimits = AmountLimits
