#import "TGThemeSampleConversationCompanion.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntitiesAttachment.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityUrl.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGReplyMessageMediaAttachment.h"

#import "TGTelegraph.h"
#import "TGModernConversationController.h"
#import "TGModernViewContext.h"
#import "TGPresentation.h"

static const int64_t TGThemeSampleConversationIndex = 1;
static const NSTimeInterval TGThemeSampleMessageInterval = 60.0;

@implementation TGThemeSampleConversationCompanion

+ (TGModernConversationController *)conversationController
{
    TGModernConversationController *controller = [[TGModernConversationController alloc] init];
    controller.presentation = TGPresentation.current;
    controller.companion = [[TGThemeSampleConversationCompanion alloc] init];
    [controller.companion bindController:controller];
    return controller;
}

- (instancetype)init
{
    int64_t conversationId = TGPeerIdFromAdminLogId(TGThemeSampleConversationIndex);
    self = [super initWithConversation:[[TGConversation alloc] initWithConversationId:conversationId unreadCount:0 serviceUnreadCount:0] mayHaveUnreadMessages:false];
    if (self != nil)
    {
        _manualMessageManagement = true;
        self.replaceInitialText = TGLocalized(@"OnegramTheme.Sample.Text2");
    }
    return self;
}

- (void)dealloc
{
    [self.actionHandle reset];
}

- (void)_controllerAvatarPressed
{
}

- (void)_loadControllerPrimaryTitlePanel
{
}

- (void)loadInitialState
{
    [super loadInitialState:false];

    self.viewContext.commandsEnabled = false;
    self.useInitialSnapshot = false;

    NSString *name = TGLocalized(@"Appearance.PreviewReplyAuthor");
    [self _setTitle:name andStatus:TGLocalized(@"Presence.online") accentColored:true allowAnimatioon:false toggleMode:TGModernConversationControllerTitleToggleNone];
    [self _setAvatarConversationId:_conversationId firstName:name lastName:nil];

    TGModernConversationController *controller = self.controller;
    [controller setEnableAboveHistoryRequests:false];
    [controller setEnableBelowHistoryRequests:false];

    [self loadSampleMessages];
}

- (TGMessage *)messageWithIndex:(int32_t)index text:(NSString *)text outgoing:(bool)outgoing date:(NSTimeInterval)date
{
    TGMessage *message = [[TGMessage alloc] init];
    message.mid = TGMessageLocalMidBaseline + index;
    message.cid = _conversationId;
    message.fromUid = outgoing ? TGTelegraphInstance.clientUserId : _conversationId;
    message.toUid = outgoing ? _conversationId : TGTelegraphInstance.clientUserId;
    message.outgoing = outgoing;
    message.text = text;
    message.date = date;
    message.deliveryState = TGMessageDeliveryStateDelivered;

    NSRange linkRange = [text rangeOfString:@"telegram.org"];
    if (linkRange.location != NSNotFound)
    {
        linkRange.length = text.length - linkRange.location;
        TGMessageEntitiesAttachment *entitiesAttachment = [[TGMessageEntitiesAttachment alloc] init];
        entitiesAttachment.entities = @[[[TGMessageEntityUrl alloc] initWithRange:linkRange]];
        message.mediaAttachments = @[entitiesAttachment];
    }
    return message;
}

- (NSArray *)sampleMessages
{
    NSArray *texts = @[
        TGLocalized(@"Appearance.PreviewReplyText"),
        TGLocalized(@"Appearance.PreviewIncomingText"),
        TGLocalized(@"Appearance.PreviewOutgoingText"),
        TGLocalized(@"OnegramThemeEditor.SampleIncoming"),
        TGLocalized(@"OnegramThemeEditor.SampleOutgoing")
    ];
    NSTimeInterval now = CFAbsoluteTimeGetCurrent() + kCFAbsoluteTimeIntervalSince1970;
    NSMutableArray *messages = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < texts.count; i++)
        [messages insertObject:[self messageWithIndex:(int32_t)i + 1 text:texts[i] outgoing:i % 2 == 0 date:now - TGThemeSampleMessageInterval * (NSTimeInterval)(texts.count - i)] atIndex:0];

    TGMessage *repliedMessage = messages[texts.count - 1];
    TGReplyMessageMediaAttachment *replyAttachment = [[TGReplyMessageMediaAttachment alloc] init];
    replyAttachment.replyMessageId = repliedMessage.mid;
    replyAttachment.replyMessage = repliedMessage;
    ((TGMessage *)messages[texts.count - 2]).mediaAttachments = @[replyAttachment];
    return messages;
}

- (void)loadSampleMessages
{
    NSArray *messages = [self sampleMessages];
    __weak TGThemeSampleConversationCompanion *weakSelf = self;
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        __strong TGThemeSampleConversationCompanion *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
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

- (void)updateControllerInputText:(NSString *)__unused inputText entities:(NSArray *)__unused entities messageEditingContext:(TGMessageEditingContext *)__unused messageEditingContext
{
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
    return 0;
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

@end
