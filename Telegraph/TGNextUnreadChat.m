#import "TGNextUnreadChat.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGDialogListController.h"
#import "TGRootController.h"

const int32_t TGNextUnreadChatUnknownFolderId = -1;

@implementation TGNextUnreadChat

- (instancetype)initWithChannel:(TGConversation *)channel folderId:(int32_t)folderId leadsToAnotherFolder:(bool)leadsToAnotherFolder
{
    self = [super init];
    if (self != nil)
    {
        _peerId = channel.conversationId;
        _title = channel.chatTitle ?: @"";
        _avatarUri = channel.chatPhotoSmall;
        _unreadCount = channel.unreadCount;
        _folderId = folderId;
        _leadsToAnotherFolder = leadsToAnotherFolder;
    }
    return self;
}

- (instancetype)initWithPeerId:(int64_t)peerId topicId:(int32_t)topicId title:(NSString *)title topMessageId:(int32_t)topMessageId iconColor:(int32_t)iconColor unreadCount:(int32_t)unreadCount
{
    self = [super init];
    if (self != nil)
    {
        _folderId = TGNextUnreadChatUnknownFolderId;
        _peerId = peerId;
        _topicId = topicId;
        _title = title ?: @"";
        _topicTopMessageId = topMessageId;
        _topicIconColor = iconColor;
        _unreadCount = unreadCount;
    }
    return self;
}

- (NSDictionary *)navigationActions
{
    if (_topicId == 0)
        return @{@"nextUnreadChatFolderId": @(_folderId)};
    return @{
        @"ios6SkipForumTopics": @true,
        @"ios6ForumTopicId": @(_topicId),
        @"ios6ForumTopicTopMessageId": @(_topicTopMessageId),
        @"ios6ForumTopicTitle": _title
    };
}

+ (SSignal *)nextUnreadChannelAfterPeerId:(int64_t)peerId folderId:(int32_t)folderId
{
    SSignal *unreadChannels = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        [TGDatabaseInstance() loadUnreadBroadcastChannels:^(NSArray *channels)
        {
            [subscriber putNext:channels];
            [subscriber putCompletion];
        }];
        return nil;
    }];
    return [[unreadChannels deliverOn:[SQueue mainQueue]] map:^id(NSArray *channels)
    {
        bool leadsToAnotherFolder = false;
        int32_t channelFolderId = folderId;
        TGConversation *channel = [TGAppDelegateInstance.rootController.dialogListController nextUnreadChannelAfterPeerId:peerId inChannels:channels folderId:&channelFolderId leadsToAnotherFolder:&leadsToAnotherFolder];
        return channel == nil ? [NSNull null] : [[TGNextUnreadChat alloc] initWithChannel:channel folderId:channelFolderId leadsToAnotherFolder:leadsToAnotherFolder];
    }];
}

@end
