#import "TGGroupInfoCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGGroupInfoCollectionItemView.h"
#import "TGPresentation.h"
#import "TGOnegramSettings.h"
#import "TGProfileHeaderLayout.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASHandle.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"

@interface TGGroupInfoCollectionItem () <TGGroupInfoCollectionItemViewDelegate>
{
    TGConversation *_conversation;
    NSString *_editingTitle;
    
    NSString *_updatingTitle;
    UIImage *_updatingAvatar;
    bool _hasUpdatingAvatar;
    
    UIImage *_staticAvatar;
    bool _hasStaticAvatar;
    
    bool _makeFieldFirstResponder;
}

@end

@implementation TGGroupInfoCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGGroupInfoCollectionItemView class];
}

- (bool)scalesWithInterface
{
    return ![self usesModernLayout];
}

- (bool)spansContainerWidth
{
    return [self usesModernLayout];
}

- (bool)usesModernLayout
{
    return !_editing && TGOnegramModernInterfaceEnabled();
}

- (bool)transparent
{
    return [super transparent] || [self usesModernLayout] || [TGPresentation classicTelegramStyle];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    if ([self usesModernLayout])
        return CGSizeMake(containerSize.width, TGProfileHeaderHeight(0.0f));
    if ([TGPresentation classicTelegramStyle])
        return CGSizeMake(containerSize.width, 86.0f);
    return CGSizeMake(containerSize.width, ([super transparent] && _isChannel && !_editing) ? 88.0f : 93.0f);
}

- (NSString *)title
{
    return _updatingTitle != nil ? _updatingTitle : _conversation.chatTitle;
}

- (NSString *)subtitle
{
    int32_t count = MAX(_memberCount, _conversation.chatParticipantCount);
    if (count <= 0)
        return nil;
    bool subscribers = _isChannel && !_conversation.isChannelGroup;
    return [effectiveLocalization() getPluralized:subscribers ? @"Conversation.StatusSubscribers" : @"Conversation.StatusMembers" count:count];
}

- (void)setStoryRingState:(int)storyRingState
{
    _storyRingState = storyRingState;
    [(TGGroupInfoCollectionItemView *)[self boundView] setStoryRingState:storyRingState];
}

- (void)setPinnedGifts:(NSArray *)pinnedGifts
{
    _pinnedGifts = pinnedGifts;
    [(TGGroupInfoCollectionItemView *)[self boundView] setPinnedGifts:pinnedGifts];
}

- (void)setMemberCount:(int32_t)memberCount
{
    if (_memberCount == memberCount)
        return;
    _memberCount = memberCount;
    [(TGGroupInfoCollectionItemView *)[self boundView] setSubtitle:[self subtitle]];
}

- (void)bindView:(TGGroupInfoCollectionItemView *)view
{
    [super bindView:view];
    
    view.delegate = self;
    
    view.isBroadcast = _isBroadcast;
    view.isChannel = _isChannel;
    view.isVerified = _conversation.isVerified;
    [view setGroupId:_conversation.conversationId];
    [view setUpdatingTitle:_updatingTitle != nil animated:false];
    if (_conversation.conversationId == 0) {
        [view setAvatarImage:_staticAvatar animated:false];
    } else {
        [view setUpdatingAvatar:_hasUpdatingAvatar animated:false];
        if (_updatingAvatar == nil)
            [view setAvatarUri:_conversation.chatPhotoFullSmall animated:false];
        else
            [view setAvatarImage:_updatingAvatar animated:false];
    }
    
    [view setTitle:_updatingTitle != nil ? _updatingTitle : _conversation.chatTitle];
    [view setSubtitle:[self subtitle]];
    [view setStoryRingState:_storyRingState];
    [view setPinnedGifts:_pinnedGifts];
    
    [view setEditing:_editing animated:false];
    
    if (_makeFieldFirstResponder)
    {
        _makeFieldFirstResponder = false;
        [view makeNameFieldFirstResponder];
    }
}

- (void)unbindView
{
    ((TGGroupInfoCollectionItemView *)[self boundView]).delegate = nil;
    
    [super unbindView];
}

- (void)setConversation:(TGConversation *)conversation
{
    _conversation = conversation;
    
    TGGroupInfoCollectionItemView *view = (TGGroupInfoCollectionItemView *)[self boundView];
    if (view != nil)
    {
        if (_conversation.conversationId == 0) {
            [view setAvatarImage:_staticAvatar animated:true];
        } else if (_updatingAvatar == nil)
            [view setAvatarUri:_conversation.chatPhotoFullSmall animated:true];
        else
            [view setAvatarImage:_updatingAvatar animated:true];
        
        [view setTitle:_updatingTitle != nil ? _updatingTitle : _conversation.chatTitle];
        [view setSubtitle:[self subtitle]];
        
        view.isVerified = _conversation.isVerified;
    }
    [self contentChanged];
}

- (void)setUpdatingTitle:(NSString *)updatingTitle
{
    if (!TGStringCompare(_updatingTitle, updatingTitle))
    {
        _updatingTitle = updatingTitle;
        
        TGGroupInfoCollectionItemView *view = (TGGroupInfoCollectionItemView *)[self boundView];
        if (view != nil)
        {
            [view setUpdatingTitle:_updatingTitle != nil animated:true];
            [view setTitle:_updatingTitle != nil ? _updatingTitle : _conversation.chatTitle];
        }
    }
    [self contentChanged];
}

- (void)copyUpdatingAvatarToCacheWithUri:(NSString *)uri
{
    if ([self boundView] != nil && _updatingAvatar != nil && uri != nil)
    {
        [[TGRemoteImageView sharedCache] cacheImage:_updatingAvatar withData:nil url:[[NSString alloc] initWithFormat:@"{filter:circle:64x64}%@", uri] availability:TGCacheMemory];
    }
}

- (void)makeNameFieldFirstResponder
{
    if ([self boundView] == nil)
        _makeFieldFirstResponder = true;
    else
        [(TGGroupInfoCollectionItemView *)[self boundView] makeNameFieldFirstResponder];
}

- (void)setUpdatingAvatar:(UIImage *)updatingAvatar hasUpdatingAvatar:(bool)hasUpdatingAvatar
{
    if (_updatingAvatar != updatingAvatar || _hasUpdatingAvatar != hasUpdatingAvatar)
    {
        _updatingAvatar = updatingAvatar;
        _hasUpdatingAvatar = hasUpdatingAvatar;
        
        TGGroupInfoCollectionItemView *view = (TGGroupInfoCollectionItemView *)[self boundView];
        if (view != nil)
        {
            [view setUpdatingAvatar:_hasUpdatingAvatar animated:true];
            
            if (_updatingAvatar == nil)
                [view setAvatarUri:_conversation.chatPhotoFullSmall animated:false];
            else
                [view setAvatarImage:_updatingAvatar animated:false];
        }
    }
    [self contentChanged];
}

- (bool)hasUpdatingAvatar
{
    return _hasUpdatingAvatar;
}

- (void)setStaticAvatar:(UIImage *)staticAvatar {
    _staticAvatar = staticAvatar;
    
    TGGroupInfoCollectionItemView *view = (TGGroupInfoCollectionItemView *)[self boundView];
    if (view != nil) {
        if (_conversation.conversationId == 0) {
            [view setAvatarImage:staticAvatar animated:false];
        }
    }
    [self contentChanged];
}

- (UIImage *)staticAvatar {
    return _staticAvatar;
}

- (void)setEditing:(bool)editing animated:(bool)animated
{
    if (_editing != editing)
    {
        _editing = editing;
        
        [(TGGroupInfoCollectionItemView *)[self boundView] setEditing:_editing animated:animated];
    }
    [self contentChanged];
}

- (id)avatarView
{
    return [(TGGroupInfoCollectionItemView *)[self boundView] avatarView];
}

- (NSString *)editingTitle
{
    return _editing ? _editingTitle : nil;
}

- (void)groupInfoViewHasTappedAvatar:(TGGroupInfoCollectionItemView *)groupInfoView
{
    if (groupInfoView == [self boundView])
    {
        if (_hasUpdatingAvatar)
            [_interfaceHandle requestAction:@"showUpdatingAvatarOptions" options:nil];
        else
            [_interfaceHandle requestAction:@"openAvatar" options:nil];
    }
}

- (void)groupInfoView:(TGGroupInfoCollectionItemView *)groupInfoView hasTappedPinnedGift:(TGSavedStarGift *)gift
{
    if (groupInfoView == [self boundView] && gift != nil)
        [_interfaceHandle requestAction:@"pinnedGiftTapped" options:gift];
}

- (void)groupInfoViewHasChangedEditedTitle:(TGGroupInfoCollectionItemView *)groupInfoView title:(NSString *)title
{
    if (groupInfoView == [self boundView])
    {
        _editingTitle = title;
        [_interfaceHandle requestAction:@"editedTitleChanged" options:@{@"title": title == nil ? @"" : title}];
    }
}

@end
