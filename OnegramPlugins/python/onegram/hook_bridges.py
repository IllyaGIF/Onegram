NATIVE_METHOD_BRIDGES = {
    'org.telegram.ui.ChatActivity': frozenset(('<init>', 'onFragmentCreate', 'createView', 'onResume',
        'onTransitionAnimationStart', 'onTransitionAnimationEnd', 'onBecomeFullyVisible',
        'onBecomeFullyHidden', 'onPause', 'onFragmentDestroy', 'addToSelectedMessages', 'hideActionMode')),
    'org.telegram.ui.ProfileActivity': frozenset(('<init>', 'onFragmentCreate', 'createView', 'onResume',
        'onTransitionAnimationStart', 'onTransitionAnimationEnd', 'onBecomeFullyVisible',
        'onBecomeFullyHidden', 'onPause', 'onFragmentDestroy',
        'updateRowsIds', 'updateProfileData')),
    'org.telegram.ui.SettingsActivity': frozenset(('<init>', 'onFragmentCreate', 'createView', 'onResume',
        'onTransitionAnimationStart', 'onTransitionAnimationEnd', 'onBecomeFullyVisible',
        'onBecomeFullyHidden', 'onPause', 'onFragmentDestroy')),
    'org.telegram.ui.DialogsActivity': frozenset(('<init>', 'onFragmentCreate', 'createView', 'onResume',
        'onTransitionAnimationStart', 'onTransitionAnimationEnd', 'onBecomeFullyVisible',
        'onBecomeFullyHidden', 'onPause', 'onFragmentDestroy')),
    'org.telegram.ui.Components.ChatAvatarContainer': frozenset(('updateSubtitle', 'onAvatarClick', 'openProfile')),
    'org.telegram.ui.Cells.ChatMessageCell': frozenset(('<init>', 'setMessageObject', 'setMessageObjectInternal', 'setMessageContent')),
    'org.telegram.ui.ContentPreviewViewer$1': frozenset(('run',)),
    'org.telegram.ui.Stars.StarGiftSheet': frozenset(('set',)),
    'org.telegram.ui.Gifts.SendGiftSheet': frozenset(('fillItems',)),
    'org.telegram.ui.Components.EditTextCaption': frozenset(('setMaxLines',)),
    'org.telegram.ui.ProfileActivity$ListAdapter': frozenset(('<init>', 'getItemCount', 'getItemViewType',
        'onCreateViewHolder', 'onBindViewHolder', 'isEnabled')),
    'org.telegram.ui.Components.AudioPlayerAlert': frozenset(('<init>', 'updateTitle', 'onSubItemClick')),
    'org.telegram.ui.Components.ChatActivityEnterView': frozenset(('setReplyingMessageObject', 'checkSendButton')),
    'org.telegram.ui.ActionBar.Theme': frozenset(('getColor', 'getColorOrDefault')),
    'org.telegram.messenger.MediaController': frozenset(('playMessage',)),
    'org.telegram.messenger.NotificationsController': frozenset(('processNewMessages',)),
    'org.telegram.messenger.TranslateController': frozenset(('pushToTranslate',)),
    'org.telegram.messenger.browser.Browser': frozenset(('openUrl',)),
    'org.telegram.messenger.AndroidUtilities': frozenset(('openForView', 'handleProxyIntent')),
    'org.telegram.ui.Components.voip.VoIPHelper': frozenset(('startCall',)),
    'org.telegram.ui.LaunchActivity': frozenset(('onActivityResult', 'handleIntent')),
    'org.telegram.messenger.SendMessagesHelper': frozenset(('sendMessage',)),
}


def is_bridged(class_name, method_name=None):
    if class_name in NATIVE_METHOD_BRIDGES:
        return method_name is None or method_name in NATIVE_METHOD_BRIDGES[class_name]
    if method_name is None:
        class_name, separator, method_name = class_name.rpartition('.')
        return bool(separator and method_name in NATIVE_METHOD_BRIDGES.get(class_name, ()))
    return False
