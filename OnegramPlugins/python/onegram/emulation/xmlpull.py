from onegram import jvm
from onegram.emulation import java_io, java_lang
from onegram.emulation.java_lang_core import Boolean, Integer, compose, utf16, value_string
from onegram.jcollections import _exc, _string_hash
from onegram.jvm import JavaObject, java_class, java_interface

_TYPES = ('START_DOCUMENT', 'END_DOCUMENT', 'START_TAG', 'END_TAG', 'TEXT', 'CDSECT', 'ENTITY_REF', 'IGNORABLE_WHITESPACE',
          'PROCESSING_INSTRUCTION', 'COMMENT', 'DOCDECL')
START_DOCUMENT = 0
END_DOCUMENT = 1
START_TAG = 2
END_TAG = 3
TEXT = 4
CDSECT = 5
ENTITY_REF = 6
IGNORABLE_WHITESPACE = 7
PROCESSING_INSTRUCTION = 8
COMMENT = 9
DOCDECL = 10
FEATURE_PROCESS_NAMESPACES = 'http://xmlpull.org/v1/doc/features.html#process-namespaces'
FEATURE_REPORT_NAMESPACE_ATTRIBUTES = 'http://xmlpull.org/v1/doc/features.html#report-namespace-prefixes'
FEATURE_PROCESS_DOCDECL = 'http://xmlpull.org/v1/doc/features.html#process-docdecl'
FEATURE_VALIDATION = 'http://xmlpull.org/v1/doc/features.html#validation'
FEATURE_RELAXED = 'http://xmlpull.org/v1/doc/features.html#relaxed'
_PROPERTY_XMLDECL_VERSION = 'http://xmlpull.org/v1/doc/properties.html#xmldecl-version'
_PROPERTY_XMLDECL_STANDALONE = 'http://xmlpull.org/v1/doc/properties.html#xmldecl-standalone'
_PROPERTY_LOCATION = 'http://xmlpull.org/v1/doc/properties.html#location'
_INDENT_OUTPUT = 'http://xmlpull.org/v1/doc/features.html#indent-output'


def java_hash_order(keys):
    capacity = 16
    table = {}
    count = 0
    for key in keys:
        count += 1
        if count > capacity * 3 // 4:
            capacity *= 2
        table.setdefault(key, None)
    buckets = {}
    for key in table:
        value = _string_hash(key) & 0xffffffff
        spread = (value ^ (value >> 16)) & (capacity - 1)
        buckets.setdefault(spread, []).append(key)
    return [key for index in sorted(buckets) for key in buckets[index]]


def _at(array, index):
    if index < 0 or index >= len(array):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (len(array), index))
    return array[index]


def _ensure_capacity(array, required):
    if len(array) >= required:
        return array
    return array + [None] * (required + 16 - len(array))


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


@java_interface('org.xmlpull.v1.XmlPullParser')
class XmlPullParser(JavaObject):
    NO_NAMESPACE = ''
    START_DOCUMENT = START_DOCUMENT
    END_DOCUMENT = END_DOCUMENT
    START_TAG = START_TAG
    END_TAG = END_TAG
    TEXT = TEXT
    CDSECT = CDSECT
    ENTITY_REF = ENTITY_REF
    IGNORABLE_WHITESPACE = IGNORABLE_WHITESPACE
    PROCESSING_INSTRUCTION = PROCESSING_INSTRUCTION
    COMMENT = COMMENT
    DOCDECL = DOCDECL
    FEATURE_PROCESS_NAMESPACES = FEATURE_PROCESS_NAMESPACES
    FEATURE_REPORT_NAMESPACE_ATTRIBUTES = FEATURE_REPORT_NAMESPACE_ATTRIBUTES
    FEATURE_PROCESS_DOCDECL = FEATURE_PROCESS_DOCDECL
    FEATURE_VALIDATION = FEATURE_VALIDATION


XmlPullParser.TYPES = jvm.array_type('java.lang.String')(list(_TYPES))


@java_interface('org.xmlpull.v1.XmlSerializer')
class XmlSerializer(JavaObject):
    pass


@java_class('org.xmlpull.v1.XmlPullParserException')
class XmlPullParserException(java_lang.Exception):
    java_name = 'org.xmlpull.v1.XmlPullParserException'

    def __init__(self, *arguments):
        self.detail = None
        self.row = -1
        self.column = -1
        if len(arguments) != 3:
            java_lang.Exception.__init__(self, *arguments)
            return
        message, parser, chain = arguments
        text = ('' if message is None else message + ' ') + ('' if parser is None else '(position:' + value_string(parser.getPositionDescription()) + ') ')
        text += '' if chain is None else 'caused by: ' + value_string(chain)
        java_lang.Exception.__init__(self, text)
        if parser is not None:
            self.row = parser.getLineNumber()
            self.column = parser.getColumnNumber()
        self.detail = chain

    def getDetail(self):
        return self.detail

    def getLineNumber(self):
        return self.row

    def getColumnNumber(self):
        return self.column

    def printStackTrace(self, *target):
        if self.detail is None or target:
            java_lang.Exception.printStackTrace(self, *target)
            return
        error = jvm.require_class('java.lang.System')._python_class.err
        error.println(java_lang.Exception.getMessage(self) + '; nested exception is:')
        self.detail.printStackTrace()


def _class_for_name(name):
    try:
        return jvm.require_class(name)
    except jvm.ClassNotFoundException:
        raise java_lang.AssertionError()


def _instantiation_failure(message, failures):
    error = XmlPullParserException(message)
    for failure in failures or ():
        error.addSuppressed(failure)
    return error


@java_class('org.xmlpull.v1.XmlPullParserFactory')
class XmlPullParserFactory(JavaObject):
    PROPERTY_NAME = 'org.xmlpull.v1.XmlPullParserFactory'

    def __init__(self):
        from onegram import jcollections
        self.parserClasses = jcollections.ArrayList()
        self.serializerClasses = jcollections.ArrayList()
        self.classNamesLocation = None
        self.features = jcollections.HashMap()
        self.parserClasses.add(_class_for_name('com.android.org.kxml2.io.KXmlParser'))
        self.serializerClasses.add(_class_for_name('com.android.org.kxml2.io.KXmlSerializer'))

    def setFeature(self, name, state):
        self.features.put(name, bool(state))

    def getFeature(self, name):
        value = self.features.get(name)
        return bool(value) if value is not None else False

    def setNamespaceAware(self, awareness):
        self.features.put(FEATURE_PROCESS_NAMESPACES, bool(awareness))

    def isNamespaceAware(self):
        return self.getFeature(FEATURE_PROCESS_NAMESPACES)

    def setValidating(self, validating):
        self.features.put(FEATURE_VALIDATION, bool(validating))

    def isValidating(self):
        return self.getFeature(FEATURE_VALIDATION)

    def newPullParser(self):
        parser = self._instance(self.parserClasses, 'Invalid parser class list')
        for name in java_hash_order(list(self.features.keySet())):
            value = self.features.get(name)
            if value:
                parser.setFeature(name, value)
        return parser

    def _instance(self, classes, message):
        failures = None
        if classes is not None and not classes.isEmpty():
            failures = []
            instantiation = (java_lang.InstantiationException, java_lang.IllegalAccessException, jvm.ClassCastException)
            for candidate in classes:
                try:
                    if candidate is not None:
                        return candidate.newInstance()
                except instantiation as error:
                    failures.append(error)
        raise _instantiation_failure(message, failures)

    def newSerializer(self):
        return self._instance(self.serializerClasses, 'Invalid serializer class list')

    @staticmethod
    def newInstance(*arguments):
        return XmlPullParserFactory()


_DEFAULT_ENTITIES = {'lt': '<', 'gt': '>', 'amp': '&', 'apos': "'", 'quot': '"'}
_ELEMENTDECL = 11
_ENTITYDECL = 12
_ATTLISTDECL = 13
_NOTATIONDECL = 14
_PARAMETER_ENTITY_REF = 15
_START_COMMENT = '<!--'
_END_COMMENT = '-->'
_COMMENT_DOUBLE_DASH = '--'
_START_CDATA = '<![CDATA['
_END_CDATA = ']]>'
_START_PROCESSING_INSTRUCTION = '<?'
_END_PROCESSING_INSTRUCTION = '?>'
_START_DOCTYPE = '<!DOCTYPE'
_SYSTEM = 'SYSTEM'
_PUBLIC = 'PUBLIC'
_START_ELEMENT = '<!ELEMENT'
_START_ATTLIST = '<!ATTLIST'
_START_ENTITY = '<!ENTITY'
_START_NOTATION = '<!NOTATION'
_EMPTY = 'EMPTY'
_ANY = 'ANY'
_NDATA = 'NDATA'
_NOTATION = 'NOTATION'
_REQUIRED = 'REQUIRED'
_IMPLIED = 'IMPLIED'
_FIXED = 'FIXED'
_UNEXPECTED_EOF = 'Unexpected EOF'
_ILLEGAL_TYPE = 'Wrong event type'
_XML_DECLARATION = 998
_VALUE_ATTRIBUTE = 0
_VALUE_TEXT = 1
_VALUE_ENTITY_DECLARATION = 2
_EOF_CHARACTER = '\uffff'


class _ContentSource(object):
    def __init__(self, following, buffer, position, limit):
        self.next = following
        self.buffer = buffer
        self.position = position
        self.limit = limit


def _units(text):
    return list(utf16(text))


@java_class('com.android.org.kxml2.io.KXmlParser')
class KXmlParser(XmlPullParser, java_io.Closeable):
    def __init__(self):
        self._location = None
        self._version = None
        self._standalone = None
        self._root_element_name = None
        self._system_id = None
        self._public_id = None
        self._process_docdecl = False
        self._process_namespaces = False
        self._relaxed = False
        self._keep_namespace_attributes = False
        self._buffer_capture = None
        self._document_entities = None
        self._default_attributes = None
        self._depth = 0
        self._element_stack = [None] * 16
        self._namespace_stack = [None] * 8
        self._namespace_counts = [0] * 4
        self._reader = None
        self._encoding = None
        self._next_content_source = None
        self._buffer = jvm.array_type('char')(8192)
        self._position = 0
        self._limit = 0
        self._buffer_start_line = 0
        self._buffer_start_column = 0
        self._type = START_DOCUMENT
        self._is_whitespace = False
        self._namespace = None
        self._prefix = None
        self._name = None
        self._text = None
        self._degenerated = False
        self._attribute_count = 0
        self._parsed_top_level_start_tag = False
        self._attributes = [None] * 16
        self._error = None
        self._unresolved = False

    def keepNamespaceAttributes(self):
        self._keep_namespace_attributes = True

    def _string(self, start, length):
        return compose(''.join(self._buffer[start:start + length]))

    def _adjust_namespaces(self):
        any_prefixed = False
        index = 0
        while index < self._attribute_count << 2:
            attribute_name = self._attributes[index + 2]
            cut = attribute_name.find(':')
            if cut != -1:
                prefix = attribute_name[:cut]
                attribute_name = attribute_name[cut + 1:]
            elif attribute_name == 'xmlns':
                prefix = attribute_name
                attribute_name = None
            else:
                index += 4
                continue
            if prefix != 'xmlns':
                any_prefixed = True
            else:
                slot = self._namespace_counts[self._depth] << 1
                self._namespace_counts[self._depth] += 1
                self._namespace_stack = _ensure_capacity(self._namespace_stack, slot + 2)
                self._namespace_stack[slot] = attribute_name
                self._namespace_stack[slot + 1] = self._attributes[index + 3]
                if attribute_name is not None and self._attributes[index + 3] == '':
                    self._check_relaxed('illegal empty namespace')
                if self._keep_namespace_attributes:
                    self._attributes[index] = 'http://www.w3.org/2000/xmlns/'
                    any_prefixed = True
                else:
                    self._attribute_count -= 1
                    length = (self._attribute_count << 2) - index
                    self._attributes[index:index + length] = self._attributes[index + 4:index + 4 + length]
                    index -= 4
            index += 4
        if any_prefixed:
            for index in range((self._attribute_count << 2) - 4, -1, -4):
                attribute_name = self._attributes[index + 2]
                cut = attribute_name.find(':')
                if cut == 0 and not self._relaxed:
                    raise java_lang.RuntimeException('illegal attribute name: %s at %s' % (attribute_name, self.toString()))
                if cut != -1:
                    attribute_prefix = attribute_name[:cut]
                    attribute_name = attribute_name[cut + 1:]
                    attribute_namespace = self.getNamespace(attribute_prefix)
                    if attribute_namespace is None and not self._relaxed:
                        raise java_lang.RuntimeException('Undefined Prefix: %s in %s' % (attribute_prefix, self.toString()))
                    self._attributes[index] = attribute_namespace
                    self._attributes[index + 1] = attribute_prefix
                    self._attributes[index + 2] = attribute_name
        cut = self._name.find(':')
        if cut == 0:
            self._check_relaxed('illegal tag name: ' + self._name)
        if cut != -1:
            self._prefix = self._name[:cut]
            self._name = self._name[cut + 1:]
        self._namespace = self.getNamespace(self._prefix)
        if self._namespace is None:
            if self._prefix is not None:
                self._check_relaxed('undefined prefix: ' + self._prefix)
            self._namespace = ''
        return any_prefixed

    def _check_relaxed(self, message):
        if not self._relaxed:
            raise XmlPullParserException(message, self, None)
        if self._error is None:
            self._error = 'Error: ' + message

    def next(self):
        return self._next(False)

    def nextToken(self):
        return self._next(True)

    def _next(self, just_one_token):
        if self._reader is None:
            raise XmlPullParserException('setInput() must be called first.', self, None)
        if self._type == END_TAG:
            self._depth -= 1
        if self._degenerated:
            self._degenerated = False
            self._type = END_TAG
            return self._type
        if self._error is not None:
            if just_one_token:
                self._text = self._error
                self._type = COMMENT
                self._error = None
                return self._type
            self._error = None
        self._type = self._peek_type(False)
        if self._type == _XML_DECLARATION:
            self._read_xml_declaration()
            self._type = self._peek_type(False)
        self._text = None
        self._is_whitespace = True
        self._prefix = None
        self._name = None
        self._namespace = None
        self._attribute_count = -1
        throw_on_resolve_failure = not just_one_token
        while True:
            kind = self._type
            if kind == START_TAG:
                self._parse_start_tag(False, throw_on_resolve_failure)
                return self._type
            if kind == END_TAG:
                self._read_end_tag()
                return self._type
            if kind == END_DOCUMENT:
                return self._type
            if kind == ENTITY_REF and just_one_token:
                builder = []
                self._read_entity(builder, True, throw_on_resolve_failure, _VALUE_TEXT)
                self._text = compose(''.join(builder))
            elif kind in (ENTITY_REF, TEXT):
                self._text = self._read_value('<', not just_one_token, throw_on_resolve_failure, _VALUE_TEXT)
                if self._depth == 0 and self._is_whitespace:
                    self._type = IGNORABLE_WHITESPACE
            elif kind == CDSECT:
                self._read(_START_CDATA)
                self._text = self._read_until(_END_CDATA, True)
            elif kind == COMMENT:
                comment = self._read_comment(just_one_token)
                if just_one_token:
                    self._text = comment
            elif kind == PROCESSING_INSTRUCTION:
                self._read(_START_PROCESSING_INSTRUCTION)
                instruction = self._read_until(_END_PROCESSING_INSTRUCTION, just_one_token)
                if just_one_token:
                    self._text = instruction
            elif kind == DOCDECL:
                self._read_doctype(just_one_token)
                if self._parsed_top_level_start_tag:
                    raise XmlPullParserException('Unexpected token', self, None)
            else:
                raise XmlPullParserException('Unexpected token', self, None)
            if self._depth == 0 and self._type in (ENTITY_REF, TEXT, CDSECT):
                raise XmlPullParserException('Unexpected token', self, None)
            if just_one_token:
                return self._type
            if self._type == IGNORABLE_WHITESPACE:
                self._text = None
            peek = self._peek_type(False)
            if self._text is not None and self._text != '' and peek < TEXT:
                self._type = TEXT
                return self._type
            self._type = peek

    def _read_until(self, delimiter, return_text):
        start = self._position
        result = None
        if return_text and self._text is not None:
            result = _units(self._text)
        length = len(delimiter)
        while True:
            if self._position + length > self._limit:
                if start < self._position and return_text:
                    if result is None:
                        result = []
                    result.extend(self._buffer[start:self._position])
                if not self._fill_buffer(length):
                    self._check_relaxed(_UNEXPECTED_EOF)
                    self._type = COMMENT
                    return None
                start = self._position
            if self._buffer[self._position] == delimiter[0] and ''.join(self._buffer[self._position:self._position + length]) == delimiter:
                break
            self._position += 1
        end = self._position
        self._position += length
        if not return_text:
            return None
        if result is None:
            return self._string(start, end - start)
        result.extend(self._buffer[start:end])
        return compose(''.join(result))

    def _read_xml_declaration(self):
        if self._buffer_start_line != 0 or self._buffer_start_column != 0 or self._position != 0:
            self._check_relaxed('processing instructions must not start with xml')
        self._read(_START_PROCESSING_INSTRUCTION)
        self._parse_start_tag(True, True)
        if self._attribute_count < 1 or self._attributes[2] != 'version':
            self._check_relaxed('version expected')
        self._version = self._attributes[3]
        position = 1
        if position < self._attribute_count and self._attributes[2 + 4] == 'encoding':
            self._encoding = self._attributes[3 + 4]
            position += 1
        if position < self._attribute_count and self._attributes[4 * position + 2] == 'standalone':
            standalone = self._attributes[3 + 4 * position]
            if standalone == 'yes':
                self._standalone = Boolean.TRUE
            elif standalone == 'no':
                self._standalone = Boolean.FALSE
            else:
                self._check_relaxed('illegal standalone value: ' + value_string(standalone))
            position += 1
        if position != self._attribute_count:
            self._check_relaxed('unexpected attributes in XML declaration')
        self._is_whitespace = True
        self._text = None

    def _read_comment(self, return_text):
        self._read(_START_COMMENT)
        if self._relaxed:
            return self._read_until(_END_COMMENT, return_text)
        comment = self._read_until(_COMMENT_DOUBLE_DASH, return_text)
        if self._peek_character() != '>':
            raise XmlPullParserException('Comments may not contain --', self, None)
        self._position += 1
        return comment

    def _read_doctype(self, save_text):
        self._read(_START_DOCTYPE)
        start = -1
        if save_text:
            self._buffer_capture = []
            start = self._position
        try:
            self._skip()
            self._root_element_name = self._read_name()
            self._read_external_id(True, True)
            self._skip()
            if self._peek_character() == '[':
                self._read_internal_subset()
            self._skip()
        finally:
            if save_text:
                self._buffer_capture.extend(self._buffer[0:self._position])
                del self._buffer_capture[0:start]
                self._text = compose(''.join(self._buffer_capture))
                self._buffer_capture = None
        self._read('>')
        self._skip()

    def _read_external_id(self, require_system_name, assign_fields):
        self._skip()
        character = self._peek_character()
        if character == 'S':
            self._read(_SYSTEM)
        elif character == 'P':
            self._read(_PUBLIC)
            self._skip()
            if assign_fields:
                self._public_id = self._read_quoted_id(True)
            else:
                self._read_quoted_id(False)
        else:
            return False
        self._skip()
        if not require_system_name:
            delimiter = self._peek_character()
            if delimiter != '"' and delimiter != "'":
                return True
        if assign_fields:
            self._system_id = self._read_quoted_id(True)
        else:
            self._read_quoted_id(False)
        return True

    def _read_quoted_id(self, return_text):
        quote = self._peek_character()
        if quote != '"' and quote != "'":
            raise XmlPullParserException('Expected a quoted string', self, None)
        self._position += 1
        return self._read_until(quote, return_text)

    def _read_internal_subset(self):
        self._read('[')
        while True:
            self._skip()
            if self._peek_character() == ']':
                self._position += 1
                return
            declaration = self._peek_type(True)
            if declaration == _ELEMENTDECL:
                self._read_element_declaration()
            elif declaration == _ATTLISTDECL:
                self._read_attribute_list_declaration()
            elif declaration == _ENTITYDECL:
                self._read_entity_declaration()
            elif declaration == _NOTATIONDECL:
                self._read_notation_declaration()
            elif declaration == PROCESSING_INSTRUCTION:
                self._read(_START_PROCESSING_INSTRUCTION)
                self._read_until(_END_PROCESSING_INSTRUCTION, False)
            elif declaration == COMMENT:
                self._read_comment(False)
            elif declaration == _PARAMETER_ENTITY_REF:
                raise XmlPullParserException('Parameter entity references are not supported', self, None)
            else:
                raise XmlPullParserException('Unexpected token', self, None)

    def _read_element_declaration(self):
        self._read(_START_ELEMENT)
        self._skip()
        self._read_name()
        self._read_content_spec()
        self._skip()
        self._read('>')

    def _read_content_spec(self):
        self._skip()
        character = self._peek_character()
        if character == '(':
            depth = 0
            while True:
                if character == '(':
                    depth += 1
                elif character == ')':
                    depth -= 1
                elif character is None:
                    raise XmlPullParserException('Unterminated element content spec', self, None)
                self._position += 1
                character = self._peek_character()
                if depth <= 0:
                    break
            if character in ('*', '?', '+'):
                self._position += 1
        elif character == _EMPTY[0]:
            self._read(_EMPTY)
        elif character == _ANY[0]:
            self._read(_ANY)
        else:
            raise XmlPullParserException('Expected element content spec', self, None)

    def _read_attribute_list_declaration(self):
        self._read(_START_ATTLIST)
        self._skip()
        element_name = self._read_name()
        while True:
            self._skip()
            character = self._peek_character()
            if character == '>':
                self._position += 1
                return
            attribute_name = self._read_name()
            self._skip()
            if self._position + 1 >= self._limit and not self._fill_buffer(2):
                raise XmlPullParserException('Malformed attribute list', self, None)
            if self._buffer[self._position] == _NOTATION[0] and self._buffer[self._position + 1] == _NOTATION[1]:
                self._read(_NOTATION)
                self._skip()
            character = self._peek_character()
            if character == '(':
                self._position += 1
                while True:
                    self._skip()
                    self._read_name()
                    self._skip()
                    character = self._peek_character()
                    if character == ')':
                        self._position += 1
                        break
                    if character == '|':
                        self._position += 1
                    else:
                        raise XmlPullParserException('Malformed attribute type', self, None)
            else:
                self._read_name()
            self._skip()
            character = self._peek_character()
            if character == '#':
                self._position += 1
                character = self._peek_character()
                if character == 'R':
                    self._read(_REQUIRED)
                elif character == 'I':
                    self._read(_IMPLIED)
                elif character == 'F':
                    self._read(_FIXED)
                else:
                    raise XmlPullParserException('Malformed attribute type', self, None)
                self._skip()
                character = self._peek_character()
            if character == '"' or character == "'":
                self._position += 1
                value = self._read_value(character, True, True, _VALUE_ATTRIBUTE)
                if self._peek_character() == character:
                    self._position += 1
                self._define_attribute_default(element_name, attribute_name, value)

    def _define_attribute_default(self, element_name, attribute_name, value):
        if self._default_attributes is None:
            self._default_attributes = {}
        self._default_attributes.setdefault(element_name, {})[attribute_name] = value

    def _read_entity_declaration(self):
        self._read(_START_ENTITY)
        general = True
        self._skip()
        if self._peek_character() == '%':
            general = False
            self._position += 1
            self._skip()
        name = self._read_name()
        self._skip()
        quote = self._peek_character()
        if quote == '"' or quote == "'":
            self._position += 1
            value = self._read_value(quote, True, False, _VALUE_ENTITY_DECLARATION)
            if self._peek_character() == quote:
                self._position += 1
        elif self._read_external_id(True, False):
            value = ''
            self._skip()
            if self._peek_character() == _NDATA[0]:
                self._read(_NDATA)
                self._skip()
                self._read_name()
        else:
            raise XmlPullParserException('Expected entity value or external ID', self, None)
        if general and self._process_docdecl:
            if self._document_entities is None:
                self._document_entities = {}
            self._document_entities[name] = _units(value)
        self._skip()
        self._read('>')

    def _read_notation_declaration(self):
        self._read(_START_NOTATION)
        self._skip()
        self._read_name()
        if not self._read_external_id(False, False):
            raise XmlPullParserException('Expected external ID or public ID for notation', self, None)
        self._skip()
        self._read('>')

    def _read_end_tag(self):
        self._read('<')
        self._read('/')
        self._name = self._read_name()
        self._skip()
        self._read('>')
        stack_position = (self._depth - 1) * 4
        if self._depth == 0:
            self._check_relaxed('read end tag %s with no tags open' % self._name)
            self._type = COMMENT
            return
        if self._name == _at(self._element_stack, stack_position + 3):
            self._namespace = self._element_stack[stack_position]
            self._prefix = self._element_stack[stack_position + 1]
            self._name = self._element_stack[stack_position + 2]
        elif not self._relaxed:
            raise XmlPullParserException('expected: /%s read: %s' % (value_string(self._element_stack[stack_position + 3]), self._name), self, None)

    def _peek_type(self, in_declaration):
        if self._position >= self._limit and not self._fill_buffer(1):
            return END_DOCUMENT
        buffer = self._buffer
        character = buffer[self._position]
        if character == '&':
            return ENTITY_REF
        if character == '<':
            if self._position + 3 >= self._limit and not self._fill_buffer(4):
                raise XmlPullParserException('Dangling <', self, None)
            buffer = self._buffer
            second = buffer[self._position + 1]
            if second == '/':
                return END_TAG
            if second == '?':
                if ((self._position + 5 < self._limit or self._fill_buffer(6)) and self._buffer[self._position + 2] in 'xX'
                        and self._buffer[self._position + 3] in 'mM' and self._buffer[self._position + 4] in 'lL'
                        and self._buffer[self._position + 5] == ' '):
                    return _XML_DECLARATION
                return PROCESSING_INSTRUCTION
            if second == '!':
                third = buffer[self._position + 2]
                if third == 'D':
                    return DOCDECL
                if third == '[':
                    return CDSECT
                if third == '-':
                    return COMMENT
                if third == 'E':
                    fourth = buffer[self._position + 3]
                    if fourth == 'L':
                        return _ELEMENTDECL
                    if fourth == 'N':
                        return _ENTITYDECL
                elif third == 'A':
                    return _ATTLISTDECL
                elif third == 'N':
                    return _NOTATIONDECL
                raise XmlPullParserException('Unexpected <!', self, None)
            return START_TAG
        if character == '%':
            return _PARAMETER_ENTITY_REF if in_declaration else TEXT
        return TEXT

    def _parse_start_tag(self, xmldecl, throw_on_resolve_failure):
        if not xmldecl:
            self._read('<')
        self._name = self._read_name()
        self._attribute_count = 0
        while True:
            self._skip()
            if self._position >= self._limit and not self._fill_buffer(1):
                self._check_relaxed(_UNEXPECTED_EOF)
                return
            character = self._buffer[self._position]
            if xmldecl:
                if character == '?':
                    self._position += 1
                    self._read('>')
                    return
            elif character == '/':
                self._degenerated = True
                self._position += 1
                self._skip()
                self._read('>')
                break
            elif character == '>':
                self._position += 1
                break
            attribute_name = self._read_name()
            index = self._attribute_count * 4
            self._attribute_count += 1
            self._attributes = _ensure_capacity(self._attributes, index + 4)
            self._attributes[index] = ''
            self._attributes[index + 1] = None
            self._attributes[index + 2] = attribute_name
            self._skip()
            if self._position >= self._limit and not self._fill_buffer(1):
                self._check_relaxed(_UNEXPECTED_EOF)
                return
            if self._buffer[self._position] == '=':
                self._position += 1
                self._skip()
                if self._position >= self._limit and not self._fill_buffer(1):
                    self._check_relaxed(_UNEXPECTED_EOF)
                    return
                delimiter = self._buffer[self._position]
                if delimiter == "'" or delimiter == '"':
                    self._position += 1
                elif self._relaxed:
                    delimiter = ' '
                else:
                    raise XmlPullParserException('attr value delimiter missing!', self, None)
                self._attributes[index + 3] = self._read_value(delimiter, True, throw_on_resolve_failure, _VALUE_ATTRIBUTE)
                if delimiter != ' ' and self._peek_character() == delimiter:
                    self._position += 1
            elif self._relaxed:
                self._attributes[index + 3] = attribute_name
            else:
                self._check_relaxed('Attr.value missing f. ' + attribute_name)
                self._attributes[index + 3] = attribute_name
        stack_position = self._depth * 4
        self._depth += 1
        if self._depth == 1:
            self._parsed_top_level_start_tag = True
        self._element_stack = _ensure_capacity(self._element_stack, stack_position + 4)
        self._element_stack[stack_position + 3] = self._name
        if self._depth >= len(self._namespace_counts):
            self._namespace_counts = self._namespace_counts + [0] * (self._depth + 4 - len(self._namespace_counts))
        self._namespace_counts[self._depth] = self._namespace_counts[self._depth - 1]
        if self._process_namespaces:
            self._adjust_namespaces()
        else:
            self._namespace = ''
        if self._default_attributes is not None:
            defaults = self._default_attributes.get(self._name)
            if defaults is not None:
                for key in java_hash_order(list(defaults)):
                    if self.getAttributeValue(None, key) is not None:
                        continue
                    index = self._attribute_count * 4
                    self._attribute_count += 1
                    self._attributes = _ensure_capacity(self._attributes, index + 4)
                    self._attributes[index] = ''
                    self._attributes[index + 1] = None
                    self._attributes[index + 2] = key
                    self._attributes[index + 3] = defaults[key]
        self._element_stack[stack_position] = self._namespace
        self._element_stack[stack_position + 1] = self._prefix
        self._element_stack[stack_position + 2] = self._name

    def _read_entity(self, out, is_entity_token, throw_on_resolve_failure, value_context):
        start = len(out)
        character = self._buffer[self._position]
        self._position += 1
        if character != '&':
            raise java_lang.AssertionError()
        out.append('&')
        while True:
            character = self._peek_character()
            if character == ';':
                out.append(';')
                self._position += 1
                break
            if character is not None and (ord(character) >= 128 or '0' <= character <= '9' or 'a' <= character <= 'z'
                                          or 'A' <= character <= 'Z' or character in '_-#'):
                self._position += 1
                out.append(character)
            elif self._relaxed:
                return
            else:
                raise XmlPullParserException('unterminated entity ref', self, None)
        code = compose(''.join(out[start + 1:len(out) - 1]))
        if is_entity_token:
            self._name = code
        if code.startswith('#'):
            try:
                value = Integer.parseInt(code[2:], 16) if code.startswith('#x') else Integer.parseInt(code[1:])
                if value < 0 or value > 0x10ffff:
                    raise _exc('java.lang.IllegalArgumentException', 'Not a valid Unicode code point: 0x%X' % (value & 0xffffffff))
            except java_lang.IllegalArgumentException:
                raise XmlPullParserException('Invalid character reference: &' + code)
            del out[start:]
            out.extend(utf16(chr(value)) if value >= 0x10000 else chr(value))
            self._unresolved = False
            return
        if value_context == _VALUE_ENTITY_DECLARATION:
            return
        default = _DEFAULT_ENTITIES.get(code)
        if default is not None:
            del out[start:]
            self._unresolved = False
            out.append(default)
            return
        resolved = self._document_entities.get(code) if self._document_entities is not None else None
        if resolved is not None:
            del out[start:]
            self._unresolved = False
            if self._process_docdecl:
                self._push_content_source(resolved)
            else:
                out.extend(resolved)
            return
        if self._system_id is not None:
            del out[start:]
            return
        self._unresolved = True
        if throw_on_resolve_failure:
            self._check_relaxed('unresolved: &%s;' % code)

    def _read_value(self, delimiter, resolve_entities, throw_on_resolve_failure, value_context):
        start = self._position
        result = None
        if value_context == _VALUE_TEXT and self._text is not None:
            result = _units(self._text)
        while True:
            if self._position >= self._limit:
                if start < self._position:
                    if result is None:
                        result = []
                    result.extend(self._buffer[start:self._position])
                if not self._fill_buffer(1):
                    return compose(''.join(result)) if result is not None else ''
                start = self._position
            character = self._buffer[self._position]
            if (character == delimiter or (delimiter == ' ' and (character <= ' ' or character == '>'))
                    or (character == '&' and not resolve_entities)):
                break
            if (character != '\r' and (character != '\n' or value_context != _VALUE_ATTRIBUTE) and character != '&' and character != '<'
                    and (character != ']' or value_context != _VALUE_TEXT) and (character != '%' or value_context != _VALUE_ENTITY_DECLARATION)):
                self._is_whitespace = self._is_whitespace and character <= ' '
                self._position += 1
                continue
            if result is None:
                result = []
            result.extend(self._buffer[start:self._position])
            if character == '\r':
                if (self._position + 1 < self._limit or self._fill_buffer(2)) and self._buffer[self._position + 1] == '\n':
                    self._position += 1
                character = ' ' if value_context == _VALUE_ATTRIBUTE else '\n'
            elif character == '\n':
                character = ' '
            elif character == '&':
                self._is_whitespace = False
                self._read_entity(result, False, throw_on_resolve_failure, value_context)
                start = self._position
                continue
            elif character == '<':
                if value_context == _VALUE_ATTRIBUTE:
                    self._check_relaxed('Illegal: "<" inside attribute value')
                self._is_whitespace = False
            elif character == ']':
                if ((self._position + 2 < self._limit or self._fill_buffer(3)) and self._buffer[self._position + 1] == ']'
                        and self._buffer[self._position + 2] == '>'):
                    self._check_relaxed('Illegal: "]]>" outside CDATA section')
                self._is_whitespace = False
            elif character == '%':
                raise XmlPullParserException("This parser doesn't support parameter entities", self, None)
            else:
                raise java_lang.AssertionError()
            self._position += 1
            result.append(character)
            start = self._position
        if result is None:
            return self._string(start, self._position - start)
        result.extend(self._buffer[start:self._position])
        return compose(''.join(result))

    def _read(self, expected):
        if len(expected) == 1:
            character = self._peek_character()
            if character != expected:
                self._check_relaxed("expected: '%s' actual: '%s'" % (expected, _EOF_CHARACTER if character is None else character))
                if character is None:
                    return
            self._position += 1
            return
        length = len(expected)
        if self._position + length > self._limit and not self._fill_buffer(length):
            self._check_relaxed("expected: '%s' but was EOF" % expected)
            return
        for index in range(length):
            if self._buffer[self._position + index] != expected[index]:
                self._check_relaxed('expected: "%s" but was "%s..."' % (expected, self._string(self._position, length)))
        self._position += length

    def _peek_character(self):
        if self._position < self._limit or self._fill_buffer(1):
            return self._buffer[self._position]
        return None

    def _fill_buffer(self, minimum):
        while self._next_content_source is not None:
            if self._position < self._limit:
                raise XmlPullParserException('Unbalanced entity!', self, None)
            self._pop_content_source()
            if self._limit - self._position >= minimum:
                return True
        buffer = self._buffer
        for index in range(self._position):
            if buffer[index] == '\n':
                self._buffer_start_line += 1
                self._buffer_start_column = 0
            else:
                self._buffer_start_column += 1
        if self._buffer_capture is not None:
            self._buffer_capture.extend(buffer[0:self._position])
        if self._limit != self._position:
            self._limit -= self._position
            buffer[0:self._limit] = buffer[self._position:self._position + self._limit]
        else:
            self._limit = 0
        self._position = 0
        while True:
            total = self._reader.read(buffer, self._limit, len(buffer) - self._limit)
            if total == -1:
                return False
            self._limit += total
            if self._limit >= minimum:
                return True

    def _read_name(self):
        if self._position >= self._limit and not self._fill_buffer(1):
            self._check_relaxed('name expected')
            return ''
        start = self._position
        result = None
        character = self._buffer[self._position]
        if 'a' <= character <= 'z' or 'A' <= character <= 'Z' or character in '_:' or character >= '\u00c0' or self._relaxed:
            self._position += 1
        else:
            self._check_relaxed('name expected')
            return ''
        while True:
            if self._position >= self._limit:
                if result is None:
                    result = []
                result.extend(self._buffer[start:self._position])
                if not self._fill_buffer(1):
                    return compose(''.join(result))
                start = self._position
            character = self._buffer[self._position]
            if 'a' <= character <= 'z' or 'A' <= character <= 'Z' or '0' <= character <= '9' or character in '_-:.' or character >= '\u00b7':
                self._position += 1
                continue
            if result is None:
                return self._string(start, self._position - start)
            result.extend(self._buffer[start:self._position])
            return compose(''.join(result))

    def _skip(self):
        while self._position < self._limit or self._fill_buffer(1):
            if self._buffer[self._position] > ' ':
                break
            self._position += 1

    def setInput(self, *arguments):
        if len(arguments) == 2:
            self._set_input_stream(*arguments)
            return
        reader = arguments[0]
        self._reader = reader
        self._type = START_DOCUMENT
        self._parsed_top_level_start_tag = False
        self._name = None
        self._namespace = None
        self._degenerated = False
        self._attribute_count = -1
        self._encoding = None
        self._version = None
        self._standalone = None
        if reader is None:
            return
        self._position = 0
        self._limit = 0
        self._buffer_start_line = 0
        self._buffer_start_column = 0
        self._depth = 0
        self._document_entities = None

    def _set_input_stream(self, stream, charset):
        self._position = 0
        self._limit = 0
        detect = charset is None
        if stream is None:
            raise _exc('java.lang.IllegalArgumentException', 'is == null')
        try:
            buffer = self._buffer
            if detect:
                first = 0
                while self._limit < 4:
                    value = stream.read()
                    if value == -1:
                        break
                    first = ((first << 8) | value) & 0xffffffff
                    buffer[self._limit] = chr(value)
                    self._limit += 1
                if self._limit == 4:
                    if first == 0x0000feff:
                        charset = 'UTF-32BE'
                        self._limit = 0
                    elif first == 0xfffe0000:
                        charset = 'UTF-32LE'
                        self._limit = 0
                    elif first == 0x0000003c:
                        charset = 'UTF-32BE'
                        buffer[0] = '<'
                        self._limit = 1
                    elif first == 0x3c000000:
                        charset = 'UTF-32LE'
                        buffer[0] = '<'
                        self._limit = 1
                    elif first == 0x003c003f:
                        charset = 'UTF-16BE'
                        buffer[0] = '<'
                        buffer[1] = '?'
                        self._limit = 2
                    elif first == 0x3c003f00:
                        charset = 'UTF-16LE'
                        buffer[0] = '<'
                        buffer[1] = '?'
                        self._limit = 2
                    elif first == 0x3c3f786d:
                        charset = self._declared_encoding(stream, charset)
                    elif (first & 0xffff0000) == 0xfeff0000:
                        charset = 'UTF-16BE'
                        buffer[0] = chr((ord(buffer[2]) << 8) | ord(buffer[3]))
                        self._limit = 1
                    elif (first & 0xffff0000) == 0xfffe0000:
                        charset = 'UTF-16LE'
                        buffer[0] = chr((ord(buffer[3]) << 8) | ord(buffer[2]))
                        self._limit = 1
                    elif (first & 0xffffff00) == 0xefbbbf00:
                        charset = 'UTF-8'
                        buffer[0] = buffer[3]
                        self._limit = 1
            if charset is None:
                charset = 'UTF-8'
            saved_limit = self._limit
            self.setInput(java_io.InputStreamReader(stream, charset))
            self._encoding = charset
            self._limit = saved_limit
            if not detect and self._peek_character() == '\ufeff':
                self._limit -= 1
                self._buffer[0:self._limit] = self._buffer[1:1 + self._limit]
        except Exception as error:
            failure = error if isinstance(error, jvm.JavaException) else java_lang._java_error(error)
            raise XmlPullParserException('Invalid stream or encoding: ' + value_string(failure), self, failure)

    def _declared_encoding(self, stream, charset):
        buffer = self._buffer
        while True:
            value = stream.read()
            if value == -1:
                return charset
            buffer[self._limit] = chr(value)
            self._limit += 1
            if value == 0x3e:
                text = ''.join(buffer[0:self._limit])
                start = text.find('encoding')
                if start != -1:
                    while _char_at(text, start) != '"' and _char_at(text, start) != "'":
                        start += 1
                    delimiter = _char_at(text, start)
                    start += 1
                    end = text.find(delimiter, start)
                    if end < 0:
                        raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, len(text)))
                    return text[start:end]
                return charset

    def close(self):
        if self._reader is not None:
            self._reader.close()

    def getFeature(self, feature):
        if feature == FEATURE_PROCESS_NAMESPACES:
            return self._process_namespaces
        if feature == FEATURE_RELAXED:
            return self._relaxed
        if feature == FEATURE_PROCESS_DOCDECL:
            return self._process_docdecl
        return False

    def getInputEncoding(self):
        return self._encoding

    def defineEntityReplacementText(self, entity, value):
        if self._process_docdecl:
            raise _exc('java.lang.IllegalStateException', 'Entity replacement text may not be defined with DOCTYPE processing enabled.')
        if self._reader is None:
            raise _exc('java.lang.IllegalStateException', 'Entity replacement text must be defined after setInput()')
        if self._document_entities is None:
            self._document_entities = {}
        self._document_entities[entity] = _units(_require(value))

    def getProperty(self, name):
        if name == _PROPERTY_XMLDECL_VERSION:
            return self._version
        if name == _PROPERTY_XMLDECL_STANDALONE:
            return self._standalone
        if name == _PROPERTY_LOCATION:
            return self._location if self._location is not None else _require(self._reader).toString()
        return None

    def getRootElementName(self):
        return self._root_element_name

    def getSystemId(self):
        return self._system_id

    def getPublicId(self):
        return self._public_id

    def getNamespaceCount(self, depth):
        depth = int(depth)
        if depth > self._depth:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _at(self._namespace_counts, depth)

    def getNamespacePrefix(self, position):
        return _at(self._namespace_stack, int(position) * 2)

    def getNamespaceUri(self, position):
        return _at(self._namespace_stack, int(position) * 2 + 1)

    def getNamespace(self, *prefix):
        if not prefix:
            return self._namespace
        prefix = prefix[0]
        if prefix == 'xml':
            return 'http://www.w3.org/XML/1998/namespace'
        if prefix == 'xmlns':
            return 'http://www.w3.org/2000/xmlns/'
        for index in range((self.getNamespaceCount(self._depth) << 1) - 2, -1, -2):
            if prefix is None:
                if self._namespace_stack[index] is None:
                    return self._namespace_stack[index + 1]
            elif prefix == self._namespace_stack[index]:
                return self._namespace_stack[index + 1]
        return None

    def getDepth(self):
        return self._depth

    def getPositionDescription(self):
        parts = [_TYPES[self._type] if 0 <= self._type < len(_TYPES) else 'unknown', ' ']
        if self._type == START_TAG or self._type == END_TAG:
            if self._degenerated:
                parts.append('(empty) ')
            parts.append('<')
            if self._type == END_TAG:
                parts.append('/')
            if self._prefix is not None:
                parts.append('{%s}%s:' % (value_string(self._namespace), self._prefix))
            parts.append(value_string(self._name))
            for index in range(0, self._attribute_count * 4, 4):
                parts.append(' ')
                if self._attributes[index + 1] is not None:
                    parts.append('{%s}%s:' % (value_string(self._attributes[index]), self._attributes[index + 1]))
                parts.append("%s='%s'" % (value_string(self._attributes[index + 2]), value_string(self._attributes[index + 3])))
            parts.append('>')
        elif self._type == IGNORABLE_WHITESPACE:
            pass
        elif self._type != TEXT:
            parts.append(value_string(self.getText()))
        elif self._is_whitespace:
            parts.append('(whitespace)')
        else:
            text = utf16(self.getText())
            if len(text) > 16:
                text = text[:16] + '...'
            parts.append(compose(text))
        parts.append('@%d:%d' % (self.getLineNumber(), self.getColumnNumber()))
        if self._location is not None:
            parts.append(' in ')
            parts.append(self._location)
        elif self._reader is not None:
            parts.append(' in ')
            parts.append(value_string(self._reader))
        return ''.join(parts)

    def getLineNumber(self):
        result = self._buffer_start_line
        for index in range(self._position):
            if self._buffer[index] == '\n':
                result += 1
        return result + 1

    def getColumnNumber(self):
        result = self._buffer_start_column
        for index in range(self._position):
            if self._buffer[index] == '\n':
                result = 0
            else:
                result += 1
        return result + 1

    def isWhitespace(self):
        if self._type != TEXT and self._type != IGNORABLE_WHITESPACE and self._type != CDSECT:
            raise XmlPullParserException(_ILLEGAL_TYPE, self, None)
        return self._is_whitespace

    def getText(self):
        if self._type < TEXT or (self._type == ENTITY_REF and self._unresolved):
            return None
        if self._text is None:
            return ''
        return self._text

    def getTextCharacters(self, position_length):
        text = self.getText()
        if text is None:
            position_length[0] = -1
            position_length[1] = -1
            return None
        result = jvm.array_type('char')(list(utf16(text)))
        position_length[0] = 0
        position_length[1] = len(result)
        return result

    def getName(self):
        return self._name

    def getPrefix(self):
        return self._prefix

    def isEmptyElementTag(self):
        if self._type != START_TAG:
            raise XmlPullParserException(_ILLEGAL_TYPE, self, None)
        return self._degenerated

    def getAttributeCount(self):
        return self._attribute_count

    def getAttributeType(self, index):
        return 'CDATA'

    def isAttributeDefault(self, index):
        return False

    def _attribute(self, index, offset):
        index = int(index)
        if index >= self._attribute_count:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _at(self._attributes, index * 4 + offset)

    def getAttributeNamespace(self, index):
        return self._attribute(index, 0)

    def getAttributeName(self, index):
        return self._attribute(index, 2)

    def getAttributePrefix(self, index):
        return self._attribute(index, 1)

    def getAttributeValue(self, *arguments):
        if len(arguments) == 1:
            return self._attribute(arguments[0], 3)
        namespace, name = arguments
        for index in range(self._attribute_count * 4 - 4, -1, -4):
            if _require(self._attributes[index + 2]) == name and (namespace is None or _require(self._attributes[index]) == namespace):
                return self._attributes[index + 3]
        return None

    def getEventType(self):
        return self._type

    def nextTag(self):
        self.next()
        if self._type == TEXT and self._is_whitespace:
            self.next()
        if self._type != END_TAG and self._type != START_TAG:
            raise XmlPullParserException('unexpected type', self, None)
        return self._type

    def require(self, kind, namespace, name):
        kind = int(kind)
        if kind != self._type or (namespace is not None and namespace != self.getNamespace()) or (name is not None and name != self.getName()):
            raise XmlPullParserException('expected: %s {%s}%s' % (_at(_TYPES, kind), value_string(namespace), value_string(name)), self, None)

    def nextText(self):
        if self._type != START_TAG:
            raise XmlPullParserException('precondition: START_TAG', self, None)
        self.next()
        if self._type == TEXT:
            result = self.getText()
            self.next()
        else:
            result = ''
        if self._type != END_TAG:
            raise XmlPullParserException('END_TAG expected', self, None)
        return result

    def setFeature(self, feature, value):
        if feature == FEATURE_PROCESS_NAMESPACES:
            self._process_namespaces = bool(value)
        elif feature == FEATURE_PROCESS_DOCDECL:
            self._process_docdecl = bool(value)
        elif feature == FEATURE_RELAXED:
            self._relaxed = bool(value)
        else:
            raise XmlPullParserException('unsupported feature: ' + value_string(feature), self, None)

    def setProperty(self, name, value):
        if _require(name) == _PROPERTY_LOCATION:
            self._location = value_string(value)
        else:
            raise XmlPullParserException('unsupported property: ' + name)

    def _push_content_source(self, buffer):
        self._next_content_source = _ContentSource(self._next_content_source, self._buffer, self._position, self._limit)
        self._buffer = list(buffer)
        self._position = 0
        self._limit = len(buffer)

    def _pop_content_source(self):
        source = self._next_content_source
        self._buffer = source.buffer
        self._position = source.position
        self._limit = source.limit
        self._next_content_source = source.next


def _char_at(text, index):
    if index < 0 or index >= len(text):
        raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d, length %d' % (index, len(text)))
    return text[index]


_BUFFER_LENGTH = 8192


def _is_empty(value):
    return _require(value) == ''


@java_class('com.android.org.kxml2.io.KXmlSerializer')
class KXmlSerializer(XmlSerializer):
    def __init__(self):
        self._text = [''] * _BUFFER_LENGTH
        self._text_position = 0
        self._writer = None
        self._pending = False
        self._auto = 0
        self._depth = 0
        self._element_stack = [None] * 12
        self._namespace_counts = [0] * 4
        self._namespace_stack = [None] * 8
        self._indent = [False] * 4
        self._unicode = False
        self._encoding = None

    def _append(self, units):
        for unit in units:
            if self._text_position >= _BUFFER_LENGTH:
                self._flush_buffer()
            self._text[self._text_position] = unit
            self._text_position += 1

    def _append_text(self, text):
        self._append(utf16(text))

    def _append_space(self, length):
        self._append(' ' * length)

    def _flush_buffer(self):
        if self._text_position > 0:
            self._writer.write(jvm.array_type('char')(self._text[:self._text_position]), 0, self._text_position)
            self._writer.flush()
            self._text_position = 0

    def _check(self, close):
        if not self._pending:
            return
        self._depth += 1
        self._pending = False
        if len(self._indent) <= self._depth:
            self._indent = self._indent[:self._depth] + [False] * 4
        self._indent[self._depth] = self._indent[self._depth - 1]
        for index in range(self._namespace_counts[self._depth - 1], self._namespace_counts[self._depth]):
            self._append_text(' xmlns')
            if not _is_empty(self._namespace_stack[index * 2]):
                self._append(':')
                self._append_text(self._namespace_stack[index * 2])
            elif _is_empty(self.getNamespace()) and not _is_empty(self._namespace_stack[index * 2 + 1]):
                raise _exc('java.lang.IllegalStateException', 'Cannot set default namespace for elements in no namespace')
            self._append_text('="')
            self._write_escaped(self._namespace_stack[index * 2 + 1], '"')
            self._append('"')
        if len(self._namespace_counts) <= self._depth + 1:
            self._namespace_counts = self._namespace_counts[:self._depth + 1] + [0] * 7
        self._namespace_counts[self._depth + 1] = self._namespace_counts[self._depth]
        self._append_text(' />' if close else '>')

    def _write_escaped(self, text, quote):
        units = utf16(_require(text))
        index = 0
        length = len(units)
        while index < length:
            character = units[index]
            if character in '\n\r\t':
                if quote is None:
                    self._append(character)
                else:
                    self._append_text('&#%d;' % ord(character))
            elif character == '&':
                self._append_text('&amp;')
            elif character == '>':
                self._append_text('&gt;')
            elif character == '<':
                self._append_text('&lt;')
            elif character == quote:
                self._append_text('&quot;' if character == '"' else '&apos;')
            else:
                code = ord(character)
                if 0x20 <= code <= 0xd7ff or 0xe000 <= code <= 0xfffd:
                    if self._unicode or code < 127:
                        self._append(character)
                    else:
                        self._append_text('&#%d;' % code)
                elif 0xd800 <= code <= 0xdbff and index < length - 1:
                    self._write_surrogate(character, units[index + 1])
                    index += 1
                else:
                    _report_invalid_character(character)
            index += 1

    def docdecl(self, text):
        self._append_text('<!DOCTYPE')
        self._append_text(_require(text))
        self._append('>')

    def endDocument(self):
        while self._depth > 0:
            self.endTag(self._element_stack[self._depth * 3 - 3], self._element_stack[self._depth * 3 - 1])
        self.flush()

    def entityRef(self, name):
        self._check(False)
        self._append('&')
        self._append_text(_require(name))
        self._append(';')

    def getFeature(self, name):
        return self._indent[self._depth] if name == _INDENT_OUTPUT else False

    def getPrefix(self, namespace, create):
        try:
            return self._get_prefix(namespace, False, create)
        except java_io.IOException as error:
            raise java_lang.RuntimeException(error.toString())

    def _get_prefix(self, namespace, include_default, create):
        top = self._namespace_counts[self._depth + 1] * 2
        for index in range(top - 2, -1, -2):
            if _require(self._namespace_stack[index + 1]) == namespace and (include_default or not _is_empty(self._namespace_stack[index])):
                candidate = self._namespace_stack[index]
                for other in range(index + 2, top):
                    if _require(self._namespace_stack[other]) == candidate:
                        candidate = None
                        break
                if candidate is not None:
                    return candidate
        if not create:
            return None
        if _is_empty(namespace):
            prefix = ''
        else:
            while True:
                prefix = 'n%d' % self._auto
                self._auto += 1
                for index in range(self._namespace_counts[self._depth + 1] * 2 - 2, -1, -2):
                    if prefix == self._namespace_stack[index]:
                        prefix = None
                        break
                if prefix is not None:
                    break
        pending = self._pending
        self._pending = False
        self.setPrefix(prefix, namespace)
        self._pending = pending
        return prefix

    def getProperty(self, name):
        raise java_lang.RuntimeException('Unsupported property')

    def ignorableWhitespace(self, text):
        self.text(text)

    def setFeature(self, name, value):
        if name == _INDENT_OUTPUT:
            self._indent[self._depth] = bool(value)
        else:
            raise java_lang.RuntimeException('Unsupported Feature')

    def setProperty(self, name, value):
        raise java_lang.RuntimeException('Unsupported Property:' + value_string(value))

    def setPrefix(self, prefix, namespace):
        self._check(False)
        if prefix is None:
            prefix = ''
        if namespace is None:
            namespace = ''
        defined = self._get_prefix(namespace, True, False)
        if prefix == defined:
            return
        position = self._namespace_counts[self._depth + 1] << 1
        self._namespace_counts[self._depth + 1] += 1
        if len(self._namespace_stack) < position + 1:
            self._namespace_stack = self._namespace_stack + [None] * 16
        self._namespace_stack[position] = prefix
        self._namespace_stack[position + 1] = namespace

    def setOutput(self, *arguments):
        if len(arguments) == 2:
            stream, encoding = arguments
            if stream is None:
                raise _exc('java.lang.IllegalArgumentException', 'os == null')
            self.setOutput(java_io.OutputStreamWriter(stream) if encoding is None else java_io.OutputStreamWriter(stream, encoding))
            self._encoding = encoding
            if encoding is not None and encoding.lower().startswith('utf'):
                self._unicode = True
            return
        self._writer = arguments[0]
        self._namespace_counts[0] = 2
        self._namespace_counts[1] = 2
        self._namespace_stack[0] = ''
        self._namespace_stack[1] = ''
        self._namespace_stack[2] = 'xml'
        self._namespace_stack[3] = 'http://www.w3.org/XML/1998/namespace'
        self._pending = False
        self._auto = 0
        self._depth = 0
        self._unicode = False

    def startDocument(self, encoding, standalone):
        self._append_text("<?xml version='1.0' ")
        if encoding is not None:
            self._encoding = encoding
            if encoding.lower().startswith('utf'):
                self._unicode = True
        if self._encoding is not None:
            self._append_text("encoding='")
            self._append_text(self._encoding)
            self._append_text("' ")
        if standalone is not None:
            self._append_text("standalone='")
            self._append_text('yes' if standalone else 'no')
            self._append_text("' ")
        self._append_text('?>')

    def startTag(self, namespace, name):
        self._check(False)
        if self._indent[self._depth]:
            self._append('\r\n')
            self._append_space(2 * self._depth)
        stack_position = self._depth * 3
        if len(self._element_stack) < stack_position + 3:
            self._element_stack = self._element_stack + [None] * 12
        prefix = '' if namespace is None else self._get_prefix(namespace, True, True)
        if namespace is not None and namespace == '':
            for index in range(self._namespace_counts[self._depth], self._namespace_counts[self._depth + 1]):
                if _is_empty(self._namespace_stack[index * 2]) and not _is_empty(self._namespace_stack[index * 2 + 1]):
                    raise _exc('java.lang.IllegalStateException', 'Cannot set default namespace for elements in no namespace')
        self._element_stack[stack_position] = namespace
        self._element_stack[stack_position + 1] = prefix
        self._element_stack[stack_position + 2] = name
        self._append('<')
        if not _is_empty(prefix):
            self._append_text(prefix)
            self._append(':')
        self._append_text(_require(name))
        self._pending = True
        return self

    def attribute(self, namespace, name, value):
        if not self._pending:
            raise _exc('java.lang.IllegalStateException', 'illegal position for attribute')
        if namespace is None:
            namespace = ''
        prefix = '' if namespace == '' else self._get_prefix(namespace, False, True)
        self._append(' ')
        if not _is_empty(prefix):
            self._append_text(prefix)
            self._append(':')
        self._append_text(_require(name))
        self._append('=')
        quote = '"' if '"' not in _require(value) else "'"
        self._append(quote)
        self._write_escaped(value, quote)
        self._append(quote)
        return self

    def flush(self):
        self._check(False)
        self._flush_buffer()

    def endTag(self, namespace, name):
        if not self._pending:
            self._depth -= 1
        stack_namespace = _at(self._element_stack, self._depth * 3)
        if ((namespace is None and stack_namespace is not None) or (namespace is not None and namespace != stack_namespace)
                or _require(_at(self._element_stack, self._depth * 3 + 2)) != name):
            raise _exc('java.lang.IllegalArgumentException', '</{%s}%s> does not match start' % (value_string(namespace), value_string(name)))
        if self._pending:
            self._check(True)
            self._depth -= 1
        else:
            if self._indent[self._depth + 1]:
                self._append('\r\n')
                self._append_space(2 * self._depth)
            self._append('</')
            prefix = self._element_stack[self._depth * 3 + 1]
            if not _is_empty(prefix):
                self._append_text(prefix)
                self._append(':')
            self._append_text(name)
            self._append('>')
        self._namespace_counts[self._depth + 1] = self._namespace_counts[self._depth]
        return self

    def getNamespace(self):
        return None if self.getDepth() == 0 else self._element_stack[self.getDepth() * 3 - 3]

    def getName(self):
        return None if self.getDepth() == 0 else self._element_stack[self.getDepth() * 3 - 1]

    def getDepth(self):
        return self._depth + 1 if self._pending else self._depth

    def text(self, *arguments):
        if len(arguments) == 3:
            buffer, start, length = arguments
            self.text(compose(''.join(buffer[int(start):int(start) + int(length)])))
            return self
        self._check(False)
        self._indent[self._depth] = False
        self._write_escaped(arguments[0], None)
        return self

    def cdsect(self, data):
        self._check(False)
        units = utf16(_require(data).replace(']]>', ']]]]><![CDATA[>'))
        self._append_text('<![CDATA[')
        index = 0
        while index < len(units):
            character = units[index]
            code = ord(character)
            if 0x20 <= code <= 0xd7ff or character in '\t\n\r' or 0xe000 <= code <= 0xfffd:
                self._append(character)
            elif 0xd800 <= code <= 0xdbff and index < len(units) - 1:
                self._append_text(']]>')
                index += 1
                self._write_surrogate(character, units[index])
                self._append_text('<![CDATA[')
            else:
                _report_invalid_character(character)
            index += 1
        self._append_text(']]>')

    def _write_surrogate(self, high, low):
        if not 0xdc00 <= ord(low) <= 0xdfff:
            raise _exc('java.lang.IllegalArgumentException', 'Bad surrogate pair (U+%x U+%x)' % (ord(high), ord(low)))
        code = ((ord(high) - 0xd800) << 10) + (ord(low) - 0xdc00) + 0x10000
        self._append_text('&#%d;' % code)

    def comment(self, text):
        self._check(False)
        self._append_text('<!--')
        self._append_text(_require(text))
        self._append_text('-->')

    def processingInstruction(self, text):
        self._check(False)
        self._append_text('<?')
        self._append_text(_require(text))
        self._append_text('?>')


def _report_invalid_character(character):
    raise _exc('java.lang.IllegalArgumentException', 'Illegal character (U+%x)' % ord(character))


@java_class('org.kxml2.io.KXmlParser')
class OrgKXmlParser(KXmlParser):
    pass


@java_class('org.kxml2.io.KXmlSerializer')
class OrgKXmlSerializer(KXmlSerializer):
    pass
