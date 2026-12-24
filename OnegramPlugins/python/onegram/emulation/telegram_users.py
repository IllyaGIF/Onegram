from onegram.jvm import JavaObject, java_interface


@java_interface('org.telegram.ui.UsersSelectActivity$FilterUsersActivityDelegate')
class FilterUsersActivityDelegate(JavaObject):
    def didSelectChats(self, ids, flags):
        raise NotImplementedError
