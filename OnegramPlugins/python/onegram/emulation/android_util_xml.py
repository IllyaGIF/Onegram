from onegram.emulation import java_io, java_lang
from onegram.emulation.java_lang_core import Enum, Float, Integer, Long, String, define_enum, utf16, value_string, wrap
from onegram.emulation.xmlpull import (CDSECT, COMMENT, DOCDECL, END_DOCUMENT, END_TAG, ENTITY_REF, FEATURE_PROCESS_DOCDECL,
                                       FEATURE_PROCESS_NAMESPACES, IGNORABLE_WHITESPACE, PROCESSING_INSTRUCTION, START_DOCUMENT,
                                       START_TAG, TEXT, KXmlParser, KXmlSerializer, XmlPullParserException)
from onegram.jcollections import _exc
from onegram.jvm import JavaObject, java_class, java_interface


def _abstract(name):
    return _exc('java.lang.AbstractMethodError', 'android.util.AttributeSet.' + name)


@java_interface('android.util.AttributeSet')
class AttributeSet(JavaObject):
    def getAttributeCount(self):
        raise _abstract('getAttributeCount')

    def getAttributeNamespace(self, index):
        return None

    def getAttributeName(self, index):
        raise _abstract('getAttributeName')

    def getAttributeValue(self, *arguments):
        raise _abstract('getAttributeValue')

    def getPositionDescription(self):
        raise _abstract('getPositionDescription')

    def getAttributeNameResource(self, index):
        raise _abstract('getAttributeNameResource')

    def getAttributeListValue(self, *arguments):
        raise _abstract('getAttributeListValue')

    def getAttributeBooleanValue(self, *arguments):
        raise _abstract('getAttributeBooleanValue')

    def getAttributeResourceValue(self, *arguments):
        raise _abstract('getAttributeResourceValue')

    def getAttributeIntValue(self, *arguments):
        raise _abstract('getAttributeIntValue')

    def getAttributeUnsignedIntValue(self, *arguments):
        raise _abstract('getAttributeUnsignedIntValue')

    def getAttributeFloatValue(self, *arguments):
        raise _abstract('getAttributeFloatValue')

    def getIdAttribute(self):
        raise _abstract('getIdAttribute')

    def getClassAttribute(self):
        raise _abstract('getClassAttribute')

    def getIdAttributeResourceValue(self, default_value):
        raise _abstract('getIdAttributeResourceValue')

    def getStyleAttribute(self):
        raise _abstract('getStyleAttribute')


def _is_empty(value):
    return value is None or len(utf16(value_string(value))) == 0


def convert_value_to_list(value, options, default_value):
    if not _is_empty(value):
        for index, option in enumerate(options):
            if String.equals(value_string(value), option):
                return index
    return int(default_value)


def convert_value_to_boolean(value, default_value):
    if _is_empty(value):
        return bool(default_value)
    return value_string(value) in ('1', 'true', 'TRUE')


def _radix_prefix(text, index):
    if String.charAt(text, index) == '0':
        if index == len(utf16(text)) - 1:
            return None, 0
        following = String.charAt(text, index + 1)
        if following in 'xX':
            return index + 2, 16
        return index + 1, 8
    if String.charAt(text, index) == '#':
        return index + 1, 16
    return index, 10


def convert_value_to_int(value, default_value):
    if _is_empty(value):
        return int(default_value)
    text = value_string(value)
    sign = 1
    index = 0
    if String.charAt(text, 0) == '-':
        sign = -1
        index += 1
    index, base = _radix_prefix(text, index)
    if index is None:
        return 0
    return wrap(Integer.parseInt(String.substring(text, index), base) * sign, 32)


def parse_unsigned_int_attribute(value):
    text = value_string(value)
    index, base = _radix_prefix(text, 0)
    if index is None:
        return 0
    return wrap(Long.parseLong(String.substring(text, index), base), 32)


def convert_value_to_unsigned_int(value, default_value):
    if _is_empty(value):
        return int(default_value)
    return parse_unsigned_int_attribute(value)


@java_class('android.util.XmlPullAttributes')
class XmlPullAttributes(AttributeSet):
    def __init__(self, parser):
        self.mParser = parser

    def getAttributeCount(self):
        return self.mParser.getAttributeCount()

    def getAttributeNamespace(self, index):
        return self.mParser.getAttributeNamespace(index)

    def getAttributeName(self, index):
        return self.mParser.getAttributeName(index)

    def getAttributeValue(self, *arguments):
        return self.mParser.getAttributeValue(*arguments)

    def getPositionDescription(self):
        return self.mParser.getPositionDescription()

    def getAttributeNameResource(self, index):
        return 0

    def getAttributeListValue(self, *arguments):
        *location, options, default_value = arguments
        return convert_value_to_list(self.getAttributeValue(*location), options, default_value)

    def getAttributeBooleanValue(self, *arguments):
        *location, default_value = arguments
        return convert_value_to_boolean(self.getAttributeValue(*location), default_value)

    def getAttributeResourceValue(self, *arguments):
        *location, default_value = arguments
        return convert_value_to_int(self.getAttributeValue(*location), default_value)

    def getAttributeIntValue(self, *arguments):
        *location, default_value = arguments
        return convert_value_to_int(self.getAttributeValue(*location), default_value)

    def getAttributeUnsignedIntValue(self, *arguments):
        *location, default_value = arguments
        return convert_value_to_unsigned_int(self.getAttributeValue(*location), default_value)

    def getAttributeFloatValue(self, *arguments):
        *location, default_value = arguments
        value = self.getAttributeValue(*location)
        if value is not None:
            return Float.parseFloat(value)
        return default_value

    def getIdAttribute(self):
        return self.getAttributeValue(None, 'id')

    def getClassAttribute(self):
        return self.getAttributeValue(None, 'class')

    def getIdAttributeResourceValue(self, default_value):
        return self.getAttributeResourceValue(None, 'id', default_value)

    def getStyleAttribute(self):
        return self.getAttributeResourceValue(None, 'style', 0)


def _normalize_namespace(namespace):
    if namespace is None or len(namespace) == 0:
        return None
    return namespace


@java_class('android.util.Xml')
class Xml(JavaObject):
    FEATURE_RELAXED = 'http://xmlpull.org/v1/doc/features.html#relaxed'

    @java_class('android.util.Xml$Encoding')
    class Encoding(Enum):
        pass

    @staticmethod
    def newPullParser():
        try:
            parser = KXmlParser()
            parser.setFeature(FEATURE_PROCESS_DOCDECL, True)
            parser.setFeature(FEATURE_PROCESS_NAMESPACES, True)
            return parser
        except XmlPullParserException:
            raise java_lang.AssertionError()

    @staticmethod
    def newSerializer():
        return KXmlSerializer()

    @staticmethod
    def copy(source, target):
        if source.getEventType() == START_DOCUMENT:
            target.startDocument(source.getInputEncoding(), True)
        while True:
            token = source.nextToken()
            if token == START_DOCUMENT:
                target.startDocument(source.getInputEncoding(), True)
            elif token == END_DOCUMENT:
                target.endDocument()
                return
            elif token == START_TAG:
                target.startTag(_normalize_namespace(source.getNamespace()), source.getName())
                for index in range(source.getAttributeCount()):
                    target.attribute(_normalize_namespace(source.getAttributeNamespace(index)), source.getAttributeName(index),
                                     source.getAttributeValue(index))
            elif token == END_TAG:
                target.endTag(_normalize_namespace(source.getNamespace()), source.getName())
            elif token == TEXT:
                target.text(source.getText())
            elif token == CDSECT:
                target.cdsect(source.getText())
            elif token == ENTITY_REF:
                target.entityRef(source.getName())
            elif token == IGNORABLE_WHITESPACE:
                target.ignorableWhitespace(source.getText())
            elif token == PROCESSING_INSTRUCTION:
                target.processingInstruction(source.getText())
            elif token == COMMENT:
                target.comment(source.getText())
            elif token == DOCDECL:
                target.docdecl(source.getText())
            else:
                raise _exc('java.lang.IllegalStateException', 'Unknown token %d' % token)

    @staticmethod
    def findEncodingByName(name):
        if name is None:
            return Xml.Encoding.UTF_8
        for encoding in Xml.Encoding.values():
            if String.equalsIgnoreCase(encoding.expatName, name):
                return encoding
        raise java_io.UnsupportedEncodingException(name)

    @staticmethod
    def asAttributeSet(parser):
        return parser if isinstance(parser, AttributeSet) else XmlPullAttributes(parser)


for _encoding, _expat in zip(define_enum(Xml.Encoding, ('US_ASCII', 'UTF_8', 'UTF_16', 'ISO_8859_1')), ('US-ASCII', 'UTF-8', 'UTF-16', 'ISO-8859-1')):
    _encoding.expatName = _expat
