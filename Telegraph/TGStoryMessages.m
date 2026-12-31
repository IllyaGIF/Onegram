#import "TGStoryMessages.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGDatabaseUpdateMessage.h"
#import "TGPaidMessagesSignals.h"
#import "TGPeerSettingsSignals.h"
#import "TGSendMessageSignals.h"
#import "TGShareMenu.h"
#import "TGStoriesSignals.h"
#import "TGStoryItem.h"
#import "TGStoryMediaAttachment.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TL/TLMetaScheme.h"

@implementation TGStoryMessages

+ (NSMutableSet *)requestedMessageKeys
{
    static NSMutableSet *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        keys = [[NSMutableSet alloc] init];
    });
    return keys;
}

+ (void)loadStoryInMessage:(TGMessage *)message
{
    TGStoryMediaAttachment *attachment = [TGStoryMediaAttachment storyInMediaAttachments:message.mediaAttachments];
    if (attachment == nil || attachment.state != TGStoryMediaStateNotLoaded || message.mid <= 0)
        return;
    NSString *key = [[NSString alloc] initWithFormat:@"%lld:%d", (long long)message.cid, (int)message.mid];
    NSMutableSet *requestedKeys = [self requestedMessageKeys];
    @synchronized(requestedKeys)
    {
        if ([requestedKeys containsObject:key])
            return;
        [requestedKeys addObject:key];
    }
    int64_t conversationId = message.cid;
    int32_t messageId = message.mid;
    [[TGStoriesSignals storiesWithPeerId:attachment.peerId storyIds:@[@(attachment.storyId)]] startWithNext:^(TGStoriesPage *page)
    {
        TGStoryItem *story = nil;
        for (TGStoryItem *item in page.stories)
        {
            if (item.storyId == attachment.storyId)
                story = item;
        }
        NSArray *storyAttachments = nil;
        if (story != nil)
            storyAttachments = [attachment attachmentsWithStory:story conversationId:conversationId messageId:messageId];
        else
            storyAttachments = @[[[TGStoryMediaAttachment alloc] initWithPeerId:attachment.peerId storyId:attachment.storyId viaMention:attachment.viaMention state:TGStoryMediaStateUnavailable]];
        [self replaceStoryInMessageId:messageId conversationId:conversationId withAttachments:storyAttachments];
    } error:^(__unused id error)
    {
        @synchronized(requestedKeys)
        {
            [requestedKeys removeObject:key];
        }
    } completed:nil];
}

+ (void)replaceStoryInMessageId:(int32_t)messageId conversationId:(int64_t)conversationId withAttachments:(NSArray *)storyAttachments
{
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        TGMessage *message = [[TGDatabaseInstance() loadMessageWithMid:messageId peerId:conversationId] copy];
        if (message == nil)
            return;
        NSMutableArray *attachments = [[NSMutableArray alloc] init];
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGStoryMediaAttachmentType)
                [attachments addObjectsFromArray:storyAttachments];
            else if (attachment.type != TGImageMediaAttachmentType && attachment.type != TGVideoMediaAttachmentType)
                [attachments addObject:attachment];
        }
        message.mediaAttachments = attachments;
        TGDatabaseUpdateMessageWithMessage *messageUpdate = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:conversationId messageId:messageId message:message dispatchEdited:false];
        [TGDatabaseInstance() transactionUpdateMessages:@[messageUpdate] updateConversationDatas:nil];
        [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesChanged", (long long)conversationId] resource:[[SGraphObjectNode alloc] initWithObject:@[@(messageId), message]]];
    } synchronous:false];
}

+ (bool)canShareStory:(TGStoryItem *)story
{
    return story != nil && story.isPublic && !story.noforwards && story.storyId != 0;
}

+ (void)shareStory:(TGStoryItem *)story fromController:(TGViewController *)controller sourceView:(UIView *)sourceView finished:(void (^)(void))finished
{
    __weak UIView *weakSourceView = sourceView;
    TGMenuSheetController *menuController = [TGShareMenu presentInParentController:controller menuController:nil buttonTitle:nil buttonAction:nil shareAction:^(NSArray *peerIds, NSString *caption)
    {
        [self sendStory:story comment:caption toPeerIds:peerIds];
    } externalShareItemSignal:nil sourceView:sourceView sourceRect:^CGRect
    {
        return weakSourceView.bounds;
    } barButtonItem:nil];
    menuController.didDismiss = ^(__unused bool manual)
    {
        if (finished != nil)
            finished();
    };
}

+ (void)sendStory:(TGStoryItem *)story comment:(NSString *)comment toPeerIds:(NSArray *)peerIds
{
    if (peerIds.count == 0)
        return;
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (NSNumber *peerId in peerIds)
    {
        SSignal *sendSignal = [self sendStory:story toPeerId:[peerId longLongValue]];
        if (comment.length != 0)
            sendSignal = [[self sendComment:comment toPeerId:[peerId longLongValue]] then:sendSignal];
        [signals addObject:[[sendSignal map:^id(__unused id result)
        {
            return @true;
        }] catch:^SSignal *(__unused id error)
        {
            return [SSignal single:@false];
        }]];
    }
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    [[[SSignal combineSignals:signals] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *results)
    {
        [progressWindow dismiss:true];
        NSMutableArray *sentPeerIds = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0; i < results.count; i++)
        {
            if ([results[i] boolValue])
                [sentPeerIds addObject:peerIds[i]];
        }
        NSString *message = sentPeerIds.count == 0 ? TGLocalized(@"StoryReply.Failed") : [self confirmationForPeerIds:sentPeerIds];
        [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    }];
}

+ (SSignal *)sendComment:(NSString *)comment toPeerId:(int64_t)peerId
{
    return [[[TGSendMessageSignals sendTextMessageWithPeerId:peerId text:comment replyToMid:0] filter:^bool(__unused id next)
    {
        return false;
    }] catch:^SSignal *(__unused id error)
    {
        return [SSignal complete];
    }];
}

+ (SSignal *)sendStory:(TGStoryItem *)story toPeerId:(int64_t)peerId
{
    id targetPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    id storyPeer = [TGStoriesSignals inputPeerForPeerId:story.peerId];
    if (targetPeer == nil || storyPeer == nil)
        return [SSignal fail:nil];
    int64_t randomId = (int64_t)(((uint64_t)arc4random() << 32) | arc4random());
    TGTLDynamicObject *media = [TGTLDynamicObject objectWithConstructor:@"inputMediaStory" fields:@{@"peer": storyPeer, @"id": @(story.storyId)}];
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:@{@"peer": targetPeer, @"media": media, @"message": @"", @"random_id": @(randomId)}];
    int64_t paidStars = [TGPaidMessagesSignals allowedStarsForPeerId:peerId];
    if (paidStars > 0)
        parameters[@"allow_paid_stars"] = @(paidStars);
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.sendMedia" parameters:parameters dynamicTypes:[NSSet set] failOnFloodErrors:true] onNext:^(id updates)
    {
        if ([updates isKindOfClass:[TLUpdates class]])
            [TGPeerSettingsSignals applyUpdates:updates];
    }];
}

+ (NSString *)nameForPeerId:(int64_t)peerId
{
    if (TGPeerIdIsUser(peerId))
        return [TGDatabaseInstance() loadUser:peerId].displayName ?: @"";
    return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle ?: @"";
}

+ (NSString *)confirmationForPeerIds:(NSArray *)peerIds
{
    int64_t firstPeerId = [peerIds[0] longLongValue];
    NSString *text = nil;
    if (peerIds.count == 1 && firstPeerId == TGTelegraphInstance.clientUserId)
        text = TGLocalized(@"Conversation.StoryForwardTooltip.SavedMessages.One");
    else if (peerIds.count == 1)
        text = [[NSString alloc] initWithFormat:TGLocalized(@"Conversation.StoryForwardTooltip.Chat.One"), [self nameForPeerId:firstPeerId]];
    else if (peerIds.count == 2)
        text = [[NSString alloc] initWithFormat:TGLocalized(@"Conversation.StoryForwardTooltip.TwoChats.One"), [self nameForPeerId:firstPeerId], [self nameForPeerId:[peerIds[1] longLongValue]]];
    else
        text = [[NSString alloc] initWithFormat:TGLocalized(@"Conversation.StoryForwardTooltip.ManyChats.One"), [self nameForPeerId:firstPeerId], [[NSString alloc] initWithFormat:@"%d", (int)peerIds.count - 1]];
    return [text stringByReplacingOccurrencesOfString:@"**" withString:@""];
}

@end
