from onegram import host, objc
from onegram.jvm import JavaObject, java_class


@java_class('org.telegram.PhoneFormat.PhoneFormat')
class PhoneFormat(JavaObject):
    _instance = None

    @staticmethod
    def getInstance():
        if PhoneFormat._instance is None:
            PhoneFormat._instance = PhoneFormat()
        return PhoneFormat._instance

    @staticmethod
    def strip(text):
        return ''.join(character for character in str(text) if character in '0123456789+*#')

    @staticmethod
    def stripExceptNumbers(text, include_plus=False):
        return ''.join(character for character in str(text or '') if character.isdigit() or (include_plus and character == '+'))

    def format(self, text):
        if not host.DARWIN:
            return str(text)
        return str(objc.to_python(objc.ObjCClass('TGPhoneUtils').send('formatPhone:forceInternational:', objc.ns_string(str(text)), str(text).startswith('+'))))
