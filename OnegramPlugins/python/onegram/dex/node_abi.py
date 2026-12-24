from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('cpb.CpbNodePackage')
class CpbNodePackage(JavaObject):
    def nodes(self):
        raise NotImplementedError


@java_interface('cpb.CpbNode')
class CpbNode(JavaObject):
    def id(self):
        raise NotImplementedError

    def name(self):
        raise NotImplementedError

    def hint(self):
        raise NotImplementedError

    def category(self):
        raise NotImplementedError

    def knobs(self):
        raise NotImplementedError

    def filter(self, bitmap, knobs):
        raise NotImplementedError

    def render(self, context):
        raise NotImplementedError


@java_interface('cpb.CpbRenderContext')
class CpbRenderContext(JavaObject):
    def alpha(self):
        raise NotImplementedError

    def drawImage(self, bitmap, paint):
        raise NotImplementedError

    def image(self):
        raise NotImplementedError

    def knobs(self):
        raise NotImplementedError


@java_class('cpb.KnobDef')
class KnobDef(JavaObject):
    def __init__(self, name, *values):
        if len(values) == 3:
            self.kind = 0
            self.min, self.max, self.start = map(int, values)
        elif len(values) == 4:
            self.kind, self.min, self.max, self.start = map(int, values)
        else:
            raise TypeError('KnobDef requires three or four numeric parameters')
        self.name = str(name)
