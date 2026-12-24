from onegram.jvm import JavaObject, java_class


@java_class('org.telegram.ui.community.CommunityUtils')
class CommunityUtils(JavaObject):
    COLLAPSED_SUPPORT = True
