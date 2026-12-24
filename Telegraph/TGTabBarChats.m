#import "TGTabBarChats.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGDatabase.h"
#import "TGOnegramBookmarks.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"

static const NSUInteger TGTabBarChatsMaximumCount = 2;
static NSString *const TGTabBarChatsAccountKey = @"account";
static NSString *const TGTabBarChatsPeerKey = @"peer";

@interface TGTabBarChat ()
{
    TGUser *_user;
    NSString *_avatarUrl;
}

- (instancetype)initWithPeerId:(int64_t)peerId;

@end

@implementation TGTabBarChat

- (instancetype)initWithPeerId:(int64_t)peerId
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _title = [TGOnegramBookmarks titleForPeerId:peerId];
        if (peerId > 0)
        {
            _user = [TGDatabaseInstance() loadUser:peerId];
            _avatarUrl = _user.photoFullUrlSmall.length != 0 ? _user.photoFullUrlSmall : _user.photoUrlSmall;
        }
        else
        {
            TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
            _avatarUrl = conversation.chatPhotoFullSmall.length != 0 ? conversation.chatPhotoFullSmall : conversation.chatPhotoSmall;
        }
    }
    return self;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGTabBarChat class]])
        return false;
    TGTabBarChat *chat = object;
    return chat->_peerId == _peerId && TGStringCompare(chat->_title, _title) && TGStringCompare(chat->_avatarUrl, _avatarUrl);
}

- (NSUInteger)hash
{
    return (NSUInteger)_peerId;
}

- (TGLetteredAvatarView *)avatarViewWithSide:(CGFloat)side presentation:(TGPresentation *)presentation
{
    CGSize size = CGSizeMake(side, side);
    TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, side, side)];
    avatarView.userInteractionEnabled = false;
    avatarView.fadeTransition = true;
    [avatarView setSingleFontSize:11.0f doubleFontSize:11.0f useBoldFont:true];
    UIImage *placeholder = [presentation.images avatarPlaceholderWithDiameter:side];
    if (_peerId == TGTelegraphInstance.clientUserId)
        [avatarView loadSavedMessagesWithSize:size placeholder:placeholder];
    else if (_avatarUrl.length != 0)
        [avatarView loadImage:_avatarUrl filter:[[NSString alloc] initWithFormat:@"circle:%.0fx%.0f", side, side] placeholder:placeholder];
    else if (_user != nil)
        [avatarView loadUserPlaceholderWithSize:size uid:_user.uid firstName:_user.firstName lastName:_user.lastName placeholder:placeholder];
    else
        [avatarView loadGroupPlaceholderWithSize:size conversationId:_peerId title:_title placeholder:placeholder];
    return avatarView;
}

@end

@implementation TGTabBarChats

+ (NSUInteger)maximumCount
{
    return TGTabBarChatsMaximumCount;
}

+ (NSArray *)chats
{
    int64_t account = TGTelegraphInstance.clientUserId;
    NSMutableArray *chats = [[NSMutableArray alloc] init];
    if (account == 0)
        return chats;
    for (NSDictionary *entry in [TGOnegramSettings arrayForKey:TGOnegramSettingInterfaceTabChats])
    {
        if ([entry[TGTabBarChatsAccountKey] longLongValue] == account && chats.count < TGTabBarChatsMaximumCount)
            [chats addObject:[[TGTabBarChat alloc] initWithPeerId:[entry[TGTabBarChatsPeerKey] longLongValue]]];
    }
    return chats;
}

+ (NSMutableArray *)entriesWithoutPeerId:(int64_t)peerId
{
    int64_t account = TGTelegraphInstance.clientUserId;
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in [TGOnegramSettings arrayForKey:TGOnegramSettingInterfaceTabChats])
    {
        if ([entry[TGTabBarChatsAccountKey] longLongValue] != account || [entry[TGTabBarChatsPeerKey] longLongValue] != peerId)
            [entries addObject:entry];
    }
    return entries;
}

+ (void)addPeerId:(int64_t)peerId
{
    if (peerId == 0 || TGTelegraphInstance.clientUserId == 0)
        return;
    NSMutableArray *entries = [self entriesWithoutPeerId:peerId];
    [entries addObject:@{TGTabBarChatsAccountKey: @(TGTelegraphInstance.clientUserId), TGTabBarChatsPeerKey: @(peerId)}];
    [TGOnegramSettings setArray:entries forKey:TGOnegramSettingInterfaceTabChats];
}

+ (void)removePeerId:(int64_t)peerId
{
    [TGOnegramSettings setArray:[self entriesWithoutPeerId:peerId] forKey:TGOnegramSettingInterfaceTabChats];
}

@end
