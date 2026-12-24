#import "TGMessageReactionAvatarsView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGPresentation.h"
#import "TGDatabase.h"

#import <QuartzCore/QuartzCore.h>

static const CGFloat TGMessageReactionAvatarsDiameter = 24.0f;
static const CGFloat TGMessageReactionAvatarsBorder = 1.5f;
static const CGFloat TGMessageReactionAvatarsStep = 16.0f;
static const NSUInteger TGMessageReactionAvatarsLimit = 3;

@interface TGMessageReactionAvatarsView ()
{
    NSMutableArray *_ringViews;
    NSMutableArray *_avatarViews;
    NSUInteger _visibleCount;
}

@end

@implementation TGMessageReactionAvatarsView

+ (id)peerWithId:(int64_t)peerId
{
    if (TGPeerIdIsUser(peerId))
        return [TGDatabaseInstance() loadUser:peerId];
    if (TGPeerIdIsChannel(peerId) || TGPeerIdIsGroup(peerId))
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        if (conversation == nil && TGPeerIdIsChannel(peerId))
            conversation = [TGDatabaseInstance() loadChannels:@[@(peerId)]][@(peerId)];
        return conversation;
    }
    return nil;
}

+ (NSString *)titleForPeer:(id)peer
{
    if ([peer isKindOfClass:[TGUser class]])
        return ((TGUser *)peer).displayName ?: @"";
    if ([peer isKindOfClass:[TGConversation class]])
        return ((TGConversation *)peer).chatTitle ?: @"";
    return @"";
}

+ (void)loadPeer:(id)peer intoAvatarView:(TGLetteredAvatarView *)avatarView diameter:(CGFloat)diameter presentation:(TGPresentation *)presentation
{
    UIImage *placeholder = [presentation.images avatarPlaceholderWithDiameter:diameter];
    CGSize size = CGSizeMake(diameter, diameter);
    NSString *filter = [[NSString alloc] initWithFormat:@"circle:%dx%d", (int)diameter, (int)diameter];
    if ([peer isKindOfClass:[TGUser class]])
    {
        TGUser *user = peer;
        NSString *avatarUrl = user.photoFullUrlSmall.length != 0 ? user.photoFullUrlSmall : user.photoUrlSmall;
        if (avatarUrl.length != 0)
        {
            if (!TGStringCompare([avatarView currentUrl], avatarUrl))
                [avatarView loadImage:avatarUrl filter:filter placeholder:placeholder];
        }
        else
            [avatarView loadUserPlaceholderWithSize:size uid:user.uid firstName:user.firstName lastName:user.lastName placeholder:placeholder];
    }
    else if ([peer isKindOfClass:[TGConversation class]])
    {
        TGConversation *conversation = peer;
        NSString *avatarUrl = conversation.chatPhotoFullSmall.length != 0 ? conversation.chatPhotoFullSmall : conversation.chatPhotoSmall;
        if (avatarUrl.length != 0)
        {
            if (!TGStringCompare([avatarView currentUrl], avatarUrl))
                [avatarView loadImage:avatarUrl filter:filter placeholder:placeholder];
        }
        else
            [avatarView loadGroupPlaceholderWithSize:size conversationId:conversation.conversationId title:conversation.chatTitle placeholder:placeholder];
    }
    else
        [avatarView loadImage:placeholder];
}

+ (CGSize)sizeForPeerCount:(NSUInteger)count
{
    NSUInteger visibleCount = MIN(count, TGMessageReactionAvatarsLimit);
    if (visibleCount == 0)
        return CGSizeZero;
    CGFloat side = TGMessageReactionAvatarsDiameter + TGMessageReactionAvatarsBorder * 2.0f;
    return CGSizeMake(side + (visibleCount - 1) * TGMessageReactionAvatarsStep, side);
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        _ringViews = [[NSMutableArray alloc] init];
        _avatarViews = [[NSMutableArray alloc] init];
        CGFloat side = TGMessageReactionAvatarsDiameter + TGMessageReactionAvatarsBorder * 2.0f;
        for (NSUInteger index = 0; index < TGMessageReactionAvatarsLimit; index++)
        {
            UIView *ringView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, side, side)];
            ringView.layer.cornerRadius = side / 2.0f;
            ringView.hidden = true;
            [self addSubview:ringView];
            [_ringViews addObject:ringView];

            TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(TGMessageReactionAvatarsBorder, TGMessageReactionAvatarsBorder, TGMessageReactionAvatarsDiameter, TGMessageReactionAvatarsDiameter)];
            [avatarView setSingleFontSize:11.0f doubleFontSize:10.0f useBoldFont:true];
            avatarView.fadeTransition = true;
            [ringView addSubview:avatarView];
            [_avatarViews addObject:avatarView];
        }
    }
    return self;
}

- (void)setBorderColor:(UIColor *)borderColor
{
    _borderColor = borderColor;
    for (UIView *ringView in _ringViews)
        ringView.backgroundColor = borderColor;
}

- (void)setPeers:(NSArray *)peers presentation:(TGPresentation *)presentation
{
    _visibleCount = MIN(peers.count, TGMessageReactionAvatarsLimit);
    for (NSUInteger index = 0; index < TGMessageReactionAvatarsLimit; index++)
    {
        UIView *ringView = _ringViews[index];
        ringView.hidden = index >= _visibleCount;
        if (index < _visibleCount)
            [TGMessageReactionAvatarsView loadPeer:peers[index] intoAvatarView:_avatarViews[index] diameter:TGMessageReactionAvatarsDiameter presentation:presentation];
    }
    CGRect frame = self.frame;
    frame.size = [TGMessageReactionAvatarsView sizeForPeerCount:_visibleCount];
    self.frame = frame;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat side = TGMessageReactionAvatarsDiameter + TGMessageReactionAvatarsBorder * 2.0f;
    bool rtl = TGIsRTL();
    for (NSUInteger index = 0; index < _visibleCount; index++)
    {
        UIView *ringView = _ringViews[index];
        NSUInteger slot = rtl ? (_visibleCount - 1 - index) : index;
        ringView.frame = CGRectMake(slot * TGMessageReactionAvatarsStep, 0.0f, side, side);
        if (rtl)
            [self sendSubviewToBack:ringView];
        else
            [self bringSubviewToFront:ringView];
    }
}

@end
