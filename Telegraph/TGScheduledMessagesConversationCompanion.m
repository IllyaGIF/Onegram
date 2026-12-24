#import "TGScheduledMessagesConversationCompanion.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGReplyMessageMediaAttachment.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGModernConversationController.h"
#import "TGModernViewContext.h"
#import "TGModernConversationActionInputPanel.h"
#import "TGModernConversationEmptyListPlaceholderView.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "TGScheduledMessages.h"
#import "TGMessageSendOptions.h"
#import "TGScheduleMessagePickerView.h"
#import "TGScheduledMessageEditController.h"

@interface TGScheduledMessagesEmptyView : TGModernConversationEmptyListPlaceholderView
{
    UIImageView *_backgroundImageView;
    UILabel *_titleLabel;
    UIView *_containerView;
}

@end

@implementation TGScheduledMessagesEmptyView

@synthesize presentation = _presentation;

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, 200.0f, 72.0f)];
    if (self != nil)
    {
        _presentation = presentation;
        
        _containerView = [[UIView alloc] initWithFrame:self.bounds];
        [self addSubview:_containerView];
        
        _backgroundImageView = [[UIImageView alloc] initWithImage:presentation.images.chatPlaceholderBackground];
        _backgroundImageView.frame = _containerView.bounds;
        [_containerView addSubview:_backgroundImageView];
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = presentation.pallete.chatSystemTextColor;
        _titleLabel.font = TGMediumSystemFontOfSize(14.0f);
        _titleLabel.numberOfLines = 0;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _titleLabel.text = TGLocalized(@"ScheduledMessages.EmptyPlaceholder");
        CGSize labelSize = [_titleLabel sizeThatFits:CGSizeMake(_containerView.frame.size.width - 32.0f, CGFLOAT_MAX)];
        _titleLabel.frame = CGRectMake(CGFloor((_containerView.frame.size.width - labelSize.width) / 2.0f), CGFloor((_containerView.frame.size.height - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
        [_containerView addSubview:_titleLabel];
        
        self.userInteractionEnabled = false;
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    if (_presentation != presentation)
    {
        _presentation = presentation;
        
        _backgroundImageView.image = presentation.images.chatPlaceholderBackground;
        _titleLabel.textColor = presentation.pallete.chatSystemTextColor;
    }
}

- (void)adjustLayoutForSize:(CGSize)size contentInsets:(UIEdgeInsets)contentInsets duration:(NSTimeInterval)duration curve:(int)curve
{
    [super adjustLayoutForSize:size contentInsets:contentInsets duration:duration curve:curve];
    
    CGRect frame = CGRectMake(CGFloor((size.width - self.frame.size.width) / 2.0f), contentInsets.top + CGFloor((size.height - self.frame.size.height - contentInsets.top - contentInsets.bottom) / 2.0f), self.frame.size.width, self.frame.size.height);
    CGFloat alpha = size.height - contentInsets.top - contentInsets.bottom < 110.0f ? 0.0f : 1.0f;
    
    if (duration > DBL_EPSILON)
    {
        [UIView animateWithDuration:duration delay:0 options:curve << 16 animations:^
        {
            self.frame = frame;
            _containerView.alpha = alpha;
        } completion:nil];
    }
    else
    {
        self.frame = frame;
        _containerView.alpha = alpha;
    }
}

@end

@interface TGScheduledMessagesConversationCompanion ()
{
    int64_t _peerId;
    bool _reminders;
    
    TGModernConversationActionInputPanel *_actionPanel;
    SMetaDisposable *_actionDisposable;
    id _messagesObserver;
}

@end

@implementation TGScheduledMessagesConversationCompanion

+ (void)presentForPeerId:(int64_t)peerId
{
    if (![TGScheduledMessages supportsPeerId:peerId])
        return;
    
    TGModernConversationController *conversationController = [[TGModernConversationController alloc] init];
    conversationController.presentation = TGPresentation.current;
    
    TGScheduledMessagesConversationCompanion *companion = [[TGScheduledMessagesConversationCompanion alloc] initWithPeerId:peerId];
    conversationController.companion = companion;
    [conversationController.companion bindController:conversationController];
    
    [TGAppDelegateInstance.rootController pushContentController:conversationController];
}

+ (TGConversation *)conversationForPeerId:(int64_t)peerId
{
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
    if (conversation == nil)
        conversation = [[TGConversation alloc] initWithConversationId:peerId unreadCount:0 serviceUnreadCount:0];
    return conversation;
}

- (instancetype)initWithPeerId:(int64_t)peerId
{
    TGConversation *conversation = [TGScheduledMessagesConversationCompanion conversationForPeerId:peerId];
    self = [super initWithConversation:conversation mayHaveUnreadMessages:false];
    if (self != nil)
    {
        _peerId = peerId;
        _reminders = [TGScheduledMessages peerIsReminderTarget:peerId];
        _conversationId = TGPeerIdFromAdminLogId(1 + (int64_t)(arc4random() % (uint32_t)INT32_MAX));
        _accessHash = conversation.accessHash;
        _manualMessageManagement = true;
        
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        __weak TGScheduledMessagesConversationCompanion *weakSelf = self;
        _messagesObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGScheduledMessagesDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *notification)
        {
            __strong TGScheduledMessagesConversationCompanion *strongSelf = weakSelf;
            if (strongSelf != nil && [notification.userInfo[@"peerId"] longLongValue] == strongSelf->_peerId)
                [strongSelf reloadMessages];
        }];
    }
    return self;
}

- (void)dealloc
{
    [self.actionHandle reset];
    [_actionDisposable dispose];
    if (_messagesObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_messagesObserver];
}

- (void)_controllerAvatarPressed
{
}

- (void)_loadControllerPrimaryTitlePanel
{
}

- (TGModernConversationInputPanel *)_conversationGenericInputPanel
{
    if (_actionPanel == nil)
    {
        TGModernConversationController *controller = self.controller;
        _actionPanel = [[TGModernConversationActionInputPanel alloc] init];
        [_actionPanel setActionWithTitle:TGLocalized(_reminders ? @"Conversation.SendMessage.SetReminder" : @"Conversation.SendMessage.ScheduleMessage") action:@"schedule" color:controller.presentation.pallete.accentColor icon:TGModernConversationActionInputPanelIconNone];
        _actionPanel.companionHandle = self.actionHandle;
        _actionPanel.delegate = controller;
    }
    return _actionPanel;
}

- (TGModernConversationInputPanel *)_conversationEmptyListInputPanel
{
    return [self _conversationGenericInputPanel];
}

- (TGModernConversationEmptyListPlaceholderView *)_conversationEmptyListPlaceholder
{
    return [[TGScheduledMessagesEmptyView alloc] initWithFrame:CGRectZero presentation:self.viewContext.presentation];
}

- (bool)canPostMessages
{
    return false;
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"actionPanelAction"])
    {
        if ([options[@"action"] isEqualToString:@"schedule"])
            [self presentPendingSchedulePicker];
    }
    
    [super actionStageActionRequested:action options:options];
}

- (void)loadInitialState
{
    [super loadInitialState:false];
    
    self.viewContext.commandsEnabled = false;
    self.useInitialSnapshot = false;
    
    [self _setTitle:TGLocalized(_reminders ? @"ScheduledMessages.RemindersTitle" : @"ScheduledMessages.Title") andStatus:@"" accentColored:false allowAnimatioon:false toggleMode:TGModernConversationControllerTitleToggleNone];
    
    if (TGPeerIdIsUser(_peerId))
    {
        TGUser *user = [TGDatabaseInstance() loadUser:_peerId];
        [self _setAvatarConversationId:_peerId firstName:user.firstName lastName:user.lastName];
        [self _setAvatarUrl:user.photoFullUrlSmall];
    }
    else
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_peerId];
        [self _setAvatarConversationId:_peerId title:conversation.chatTitle icon:nil];
        [self _setAvatarUrl:conversation.chatPhotoFullSmall];
    }
    
    TGModernConversationController *controller = self.controller;
    [controller setEnableAboveHistoryRequests:false];
    [controller setEnableBelowHistoryRequests:false];
    
    [self reloadMessages];
    [TGScheduledMessages refreshPeerId:_peerId force:true];
}

- (TGMessage *)displayMessageForMessage:(TGMessage *)storedMessage
{
    if (storedMessage.mid <= 0 || storedMessage.mid >= TGMessageLocalMidEditBaseline - TGMessageLocalMidBaseline)
        return nil;
    
    TGMessage *message = [storedMessage copy];
    message.mid = TGMessageLocalMidBaseline + storedMessage.mid;
    message.cid = _conversationId;
    message.deliveryState = TGMessageDeliveryStateDelivered;
    return message;
}

- (void)reloadMessages
{
    NSArray *storedMessages = [TGScheduledMessages messagesForPeerId:_peerId];
    
    __weak TGScheduledMessagesConversationCompanion *weakSelf = self;
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        __strong TGScheduledMessagesConversationCompanion *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        
        NSMutableArray *messages = [[NSMutableArray alloc] init];
        for (TGMessage *storedMessage in [storedMessages reverseObjectEnumerator])
        {
            TGMessage *message = [strongSelf displayMessageForMessage:storedMessage];
            if (message != nil)
                [messages addObject:message];
        }
        
        [strongSelf _replaceMessages:messages];
        [strongSelf updateControllerEmptyState:true];
        
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = strongSelf.controller;
            [controller setLoadingMessages:false];
            [controller setEnableAboveHistoryRequests:false];
            [controller setEnableBelowHistoryRequests:false];
        });
    }];
}

- (NSString *)_sendMessagePathForMessageId:(int32_t)mid
{
    return [[NSString alloc] initWithFormat:@"/tg/sendCommonMessage/(%@)/(%d)", [self _conversationIdPathComponent], mid];
}

- (void)loadMoreMessagesAbove
{
}

- (void)loadMoreMessagesBelow
{
}

- (bool)allowReplies
{
    return false;
}

- (bool)allowMessageForwarding
{
    return false;
}

- (bool)canDeleteMessage:(TGMessage *)__unused message
{
    return false;
}

- (bool)canModerateMessage:(TGMessage *)__unused message
{
    return false;
}

- (TGUser *)checkedMessageModerateUser
{
    return nil;
}

- (bool)canPinMessage:(TGMessage *)__unused message
{
    return false;
}

- (bool)isMessagePinned:(int32_t)__unused messageId
{
    return false;
}

- (bool)canEditMessage:(TGMessage *)__unused message
{
    return false;
}

- (bool)canDeleteMessages
{
    return false;
}

- (bool)canDeleteAllMessages
{
    return false;
}

- (int64_t)requestPeerId
{
    return _peerId;
}

- (int64_t)requestAccessHash
{
    return _accessHash;
}

- (UIView *)_conversationHeader
{
    return nil;
}

- (void)_performFastScrollDown:(bool)__unused becauseOfSendTextAction becauseOfNavigation:(bool)__unused becauseOfNavigation
{
}

- (bool)shouldFastScrollDown
{
    return false;
}

- (bool)canAddNewMessagesToTop
{
    return true;
}

- (bool)canCreateLinksToMessages
{
    return false;
}

- (TGModernGalleryController *)galleryControllerForAvatar
{
    return nil;
}

- (NSArray *)storedMessagesForDisplayMessageId:(int32_t)messageId
{
    int32_t scheduledId = messageId - TGMessageLocalMidBaseline;
    if (scheduledId <= 0)
        return nil;
    
    NSArray *storedMessages = [TGScheduledMessages messagesForPeerId:_peerId];
    TGMessage *targetMessage = nil;
    for (TGMessage *storedMessage in storedMessages)
    {
        if (storedMessage.mid == scheduledId)
        {
            targetMessage = storedMessage;
            break;
        }
    }
    if (targetMessage == nil)
        return nil;
    if (targetMessage.groupedId == 0)
        return @[targetMessage];
    
    NSMutableArray *groupedMessages = [[NSMutableArray alloc] init];
    for (TGMessage *storedMessage in storedMessages)
    {
        if (storedMessage.groupedId == targetMessage.groupedId)
            [groupedMessages addObject:storedMessage];
    }
    return groupedMessages;
}

- (TGMessage *)editableMessageInMessages:(NSArray *)messages
{
    for (TGMessage *message in messages)
    {
        if (message.actionInfo != nil || message.forwardPeerId != 0)
            return nil;
    }
    for (TGMessage *message in messages)
    {
        if (message.caption.length != 0)
            return message;
    }
    if (messages.count != 1)
        return nil;
    
    TGMessage *message = messages.firstObject;
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if (attachment.type != TGMessageEntitiesAttachmentType && attachment.type != TGReplyMessageMediaAttachmentType && attachment.type != TGWebPageMediaAttachmentType)
            return nil;
    }
    return message.text.length != 0 ? message : nil;
}

- (NSString *)textOfMessage:(TGMessage *)message
{
    return message.caption.length != 0 ? message.caption : message.text;
}

- (void)presentActionsForMessageId:(int32_t)messageId
{
    NSArray *messages = [self storedMessagesForDisplayMessageId:messageId];
    TGModernConversationController *controller = self.controller;
    if (messages.count == 0 || controller == nil)
        return;
    
    NSMutableArray *messageIds = [[NSMutableArray alloc] init];
    for (TGMessage *message in messages)
        [messageIds addObject:@(message.mid)];
    
    TGMessage *editableMessage = [self editableMessageInMessages:messages];
    NSString *copyText = nil;
    for (TGMessage *message in messages)
    {
        NSString *text = [self textOfMessage:message];
        if (text.length != 0)
        {
            copyText = text;
            break;
        }
    }
    int32_t currentDate = (int32_t)((TGMessage *)messages.firstObject).date;
    
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"ScheduledMessages.SendNow") action:@"sendNow"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"ScheduledMessages.EditTime") action:@"reschedule"]];
    if (editableMessage != nil)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.MessageDialogEdit") action:@"edit"]];
    if (copyText.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopy") action:@"copy"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuDelete") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    NSString *title = nil;
    if (currentDate == TGMessageSendOptionsWhenOnlineDate)
        title = TGLocalized(@"ScheduledMessages.ScheduledOnline");
    else
        title = [[NSString alloc] initWithFormat:TGLocalized(@"ScheduledMessages.ScheduledDate"), [[NSString alloc] initWithFormat:@"%@, %@", [TGScheduleMessagePickerView dayTitleForDate:currentDate], [TGDateUtils stringForShortTime:currentDate]]];
    
    [[[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(TGScheduledMessagesConversationCompanion *companion, NSString *action)
    {
        if ([action isEqualToString:@"sendNow"])
            [companion performRequest:[TGScheduledMessages sendNowMessageIds:messageIds peerId:companion->_peerId]];
        else if ([action isEqualToString:@"reschedule"])
            [companion presentReschedulePickerForMessageIds:messageIds currentDate:currentDate];
        else if ([action isEqualToString:@"edit"])
            [companion presentEditorForMessage:editableMessage];
        else if ([action isEqualToString:@"copy"])
            [[UIPasteboard generalPasteboard] setString:copyText];
        else if ([action isEqualToString:@"delete"])
            [companion performRequest:[TGScheduledMessages deleteMessageIds:messageIds peerId:companion->_peerId]];
    } target:self] showInView:controller.view];
}

- (void)performRequest:(SSignal *)signal
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    
    [_actionDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismiss:true];
    }]];
}

- (void)presentReschedulePickerForMessageIds:(NSArray *)messageIds currentDate:(int32_t)currentDate
{
    TGModernConversationController *controller = self.controller;
    __weak TGScheduledMessagesConversationCompanion *weakSelf = self;
    [TGScheduleMessagePickerView presentInView:controller.view reminder:_reminders allowsWhenOnline:[TGScheduledMessages peerSupportsSendingWhenOnline:_peerId] currentDate:currentDate completion:^(int32_t date)
    {
        __strong TGScheduledMessagesConversationCompanion *strongSelf = weakSelf;
        if (strongSelf != nil && date != currentDate)
            [strongSelf performRequest:[TGScheduledMessages rescheduleMessageIds:messageIds peerId:strongSelf->_peerId date:date]];
    }];
}

- (void)presentPendingSchedulePicker
{
    TGModernConversationController *controller = self.controller;
    int64_t peerId = _peerId;
    __weak TGModernConversationController *weakController = controller;
    [TGScheduleMessagePickerView presentInView:controller.view reminder:_reminders allowsWhenOnline:[TGScheduledMessages peerSupportsSendingWhenOnline:peerId] currentDate:0 completion:^(int32_t date)
    {
        [TGMessageSendOptions setPendingOptions:[[TGMessageSendOptions alloc] initWithSilent:false scheduleDate:date] forPeerId:peerId];
        __strong TGModernConversationController *strongController = weakController;
        [strongController.navigationController popViewControllerAnimated:true];
    }];
}

- (void)presentEditorForMessage:(TGMessage *)message
{
    TGModernConversationController *controller = self.controller;
    if (message == nil || controller == nil)
        return;
    
    TGScheduledMessageEditController *editController = [[TGScheduledMessageEditController alloc] initWithText:[self textOfMessage:message] allowsEmptyText:message.caption.length != 0];
    editController.presentation = controller.presentation;
    __weak TGScheduledMessagesConversationCompanion *weakSelf = self;
    editController.completion = ^(NSString *text)
    {
        __strong TGScheduledMessagesConversationCompanion *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        __autoreleasing NSString *resultingText = text;
        NSArray *entities = text.length != 0 ? [TGMessage entitiesForMarkedUpText:text resultingText:&resultingText] : nil;
        [strongSelf performRequest:[TGScheduledMessages editMessage:message peerId:strongSelf->_peerId text:resultingText entities:entities]];
    };
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[editController]];
    if (iosMajorVersion() <= 4)
        [controller presentModalViewController:navigationController animated:true];
    else
        [controller presentViewController:navigationController animated:true completion:nil];
}

@end
