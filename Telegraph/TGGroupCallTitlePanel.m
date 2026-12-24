#import "TGGroupCallTitlePanel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGDatabase.h"
#import "TGPresentation.h"
#import "TGGroupCallManager.h"

static const CGFloat TGGroupCallTitlePanelHeight = 50.0f;
static const CGFloat TGGroupCallTitlePanelAvatarSize = 32.0f;
static const CGFloat TGGroupCallTitlePanelAvatarStep = 24.0f;

@interface TGGroupCallTitlePanel ()
{
    UILabel *_titleLabel;
    UILabel *_textLabel;
    UIView *_avatarsContainer;
    NSMutableArray *_avatarViews;
    UIButton *_joinButton;
    UIImageView *_joinBackgroundView;
    UILabel *_joinLabel;
    UIView *_separatorView;
    TGGroupCallSummary *_summary;
    NSTimer *_countdownTimer;
}

@end

@implementation TGGroupCallTitlePanel

- (instancetype)init
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, TGGroupCallTitlePanelHeight)];
    if (self != nil)
    {
        self.backgroundColor = UIColorRGB(0xf7f7f7);

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSemiboldSystemFontOfSize(15.0f);
        [self addSubview:_titleLabel];

        _textLabel = [[UILabel alloc] init];
        _textLabel.backgroundColor = [UIColor clearColor];
        _textLabel.font = TGSystemFontOfSize(13.0f);
        [self addSubview:_textLabel];

        _avatarsContainer = [[UIView alloc] init];
        _avatarsContainer.userInteractionEnabled = false;
        [self addSubview:_avatarsContainer];
        _avatarViews = [[NSMutableArray alloc] init];

        _joinBackgroundView = [[UIImageView alloc] init];
        _joinBackgroundView.layer.cornerRadius = 14.0f;
        _joinBackgroundView.clipsToBounds = true;
        [self addSubview:_joinBackgroundView];

        _joinLabel = [[UILabel alloc] init];
        _joinLabel.backgroundColor = [UIColor clearColor];
        _joinLabel.adjustsFontSizeToFitWidth = true;
        _joinLabel.font = TGSemiboldSystemFontOfSize(15.0f);
        _joinLabel.textAlignment = NSTextAlignmentCenter;
        [_joinBackgroundView addSubview:_joinLabel];

        _joinButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_joinButton addTarget:self action:@selector(joinButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_joinButton addTarget:self action:@selector(joinButtonHighlighted) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
        [_joinButton addTarget:self action:@selector(joinButtonUnhighlighted) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit | UIControlEventTouchUpInside];
        [self addSubview:_joinButton];

        _separatorView = [[UIView alloc] init];
        [self addSubview:_separatorView];

        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapGesture:)]];
    }
    return self;
}

- (void)dealloc
{
    [_countdownTimer invalidate];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    bool current = [self usesCurrentGlass];
    self.backgroundColor = current ? [UIColor clearColor] : presentation.pallete.navigationPanelBackgroundColor;
    _separatorView.hidden = current;
    _titleLabel.textColor = presentation.pallete.navigationTitleColor;
    _textLabel.textColor = presentation.pallete.navigationSubtitleColor;
    _separatorView.backgroundColor = presentation.pallete.barSeparatorColor;
    [self updateJoinButton];
}

- (void)joinButtonHighlighted
{
    _joinBackgroundView.alpha = 0.6f;
}

- (void)joinButtonUnhighlighted
{
    [UIView animateWithDuration:0.2 animations:^
    {
        _joinBackgroundView.alpha = 1.0f;
    }];
}

- (void)joinButtonPressed
{
    if (_joinPressed != nil)
        _joinPressed();
}

- (void)tapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized && _joinPressed != nil)
        _joinPressed();
}

- (UIImage *)scheduledGradientImage
{
    CGSize size = CGSizeMake(100.0f, 1.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 1.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(__bridge id)UIColorRGB(0x5d4ed1).CGColor, (__bridge id)UIColorRGB(0xea436f).CGColor];
    CGFloat locations[2] = {0.0f, 1.0f};
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, (__bridge CFArrayRef)colors, locations);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0f, 0.0f), CGPointMake(size.width, 0.0f), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (NSString *)countdownString
{
    int32_t remaining = MAX(0, _summary.info.scheduleDate - (int32_t)[[NSDate date] timeIntervalSince1970]);
    if (remaining >= 24 * 60 * 60)
        return [effectiveLocalization() getPluralized:@"MessageTimer.Days" count:remaining / (24 * 60 * 60)];
    int32_t hours = remaining / 3600;
    int32_t minutes = (remaining / 60) % 60;
    int32_t seconds = remaining % 60;
    if (hours > 0)
        return [NSString stringWithFormat:@"%d:%02d:%02d", hours, minutes, seconds];
    return [NSString stringWithFormat:@"%02d:%02d", minutes, seconds];
}

- (void)updateJoinButton
{
    bool scheduled = _summary.info.scheduleDate != 0;
    if (scheduled)
    {
        _joinBackgroundView.image = [self scheduledGradientImage];
        _joinBackgroundView.backgroundColor = nil;
        _joinLabel.textColor = [UIColor whiteColor];
        _joinLabel.text = [self countdownString];
    }
    else
    {
        _joinBackgroundView.image = nil;
        _joinBackgroundView.backgroundColor = self.presentation.pallete.accentColor ?: TGAccentColor();
        _joinLabel.textColor = self.presentation.pallete.accentContrastColor ?: [UIColor whiteColor];
        _joinLabel.text = [TGLocalized(@"VoiceChat.PanelJoin") uppercaseString];
    }
    [self setNeedsLayout];
}

- (void)countdownTimerEvent
{
    [self updateJoinButton];
}

- (void)setSummary:(TGGroupCallSummary *)summary
{
    _summary = summary;
    TGGroupCallInfo *info = summary.info;
    _titleLabel.text = info.title.length != 0 ? info.title : TGLocalized(@"VoiceChat.Title");
    if (info.scheduleDate != 0)
        _textLabel.text = TGLocalized(@"VoiceChat.Scheduled");
    else if (info.participantsCount == 0)
        _textLabel.text = TGLocalized(@"VoiceChat.Panel.TapToJoin");
    else
        _textLabel.text = [effectiveLocalization() getPluralized:@"VoiceChat.Panel.Members" count:info.participantsCount];

    [_countdownTimer invalidate];
    _countdownTimer = nil;
    if (info.scheduleDate != 0)
        _countdownTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(countdownTimerEvent) interval:1.0 repeat:true];

    NSArray *peerIds = summary.topParticipantPeerIds;
    while (_avatarViews.count < peerIds.count)
    {
        UIView *ringView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGGroupCallTitlePanelAvatarSize + 3.0f, TGGroupCallTitlePanelAvatarSize + 3.0f)];
        ringView.layer.cornerRadius = (TGGroupCallTitlePanelAvatarSize + 3.0f) / 2.0f;
        TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(1.5f, 1.5f, TGGroupCallTitlePanelAvatarSize, TGGroupCallTitlePanelAvatarSize)];
        [avatarView setSingleFontSize:14.0f doubleFontSize:14.0f useBoldFont:false];
        [ringView addSubview:avatarView];
        [_avatarsContainer insertSubview:ringView atIndex:0];
        [_avatarViews addObject:ringView];
    }
    UIImage *placeholder = [self.presentation.images avatarPlaceholderWithDiameter:TGGroupCallTitlePanelAvatarSize];
    for (NSUInteger i = 0; i < _avatarViews.count; i++)
    {
        UIView *ringView = _avatarViews[i];
        ringView.hidden = i >= peerIds.count;
        ringView.backgroundColor = self.backgroundColor;
        if (i >= peerIds.count)
            continue;
        TGLetteredAvatarView *avatarView = ringView.subviews.firstObject;
        int64_t peerId = [peerIds[i] longLongValue];
        if (TGPeerIdIsUser(peerId))
        {
            TGUser *user = [TGDatabaseInstance() loadUser:peerId];
            if (user.photoUrlSmall.length != 0)
                [avatarView loadImage:user.photoUrlSmall filter:@"circle:32x32" placeholder:placeholder];
            else
                [avatarView loadUserPlaceholderWithSize:CGSizeMake(TGGroupCallTitlePanelAvatarSize, TGGroupCallTitlePanelAvatarSize) uid:peerId firstName:user.firstName lastName:user.lastName placeholder:placeholder];
        }
        else
        {
            TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
            if (conversation.chatPhotoSmall.length != 0)
                [avatarView loadImage:conversation.chatPhotoSmall filter:@"circle:32x32" placeholder:placeholder];
            else
                [avatarView loadGroupPlaceholderWithSize:CGSizeMake(TGGroupCallTitlePanelAvatarSize, TGGroupCallTitlePanelAvatarSize) conversationId:peerId title:conversation.chatTitle placeholder:placeholder];
        }
    }
    [self updateJoinButton];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    UIEdgeInsets safeAreaInset = self.safeAreaInset;
    CGFloat leftInset = safeAreaInset.left;
    CGFloat rightInset = safeAreaInset.right;

    CGSize joinTextSize = [_joinLabel sizeThatFits:CGSizeMake(150.0f, CGFLOAT_MAX)];
    CGSize joinSize = CGSizeMake(CGCeil(joinTextSize.width) + 20.0f, 28.0f);
    CGRect joinFrame = CGRectMake(size.width - rightInset - 7.0f - joinSize.width, CGFloor((size.height - joinSize.height) / 2.0f), joinSize.width, joinSize.height);
    _joinBackgroundView.frame = joinFrame;
    _joinLabel.frame = CGRectInset(_joinBackgroundView.bounds, 6.0f, 0.0f);
    _joinButton.frame = CGRectInset(joinFrame, -8.0f, -8.0f);

    NSUInteger avatarsCount = 0;
    for (UIView *view in _avatarViews)
    {
        if (!view.hidden)
            avatarsCount++;
    }
    CGFloat ringSize = TGGroupCallTitlePanelAvatarSize + 3.0f;
    CGFloat avatarsWidth = avatarsCount == 0 ? 0.0f : ringSize + TGGroupCallTitlePanelAvatarStep * (CGFloat)(avatarsCount - 1);
    _avatarsContainer.frame = CGRectMake(CGFloor((size.width - avatarsWidth) / 2.0f), CGFloor((size.height - ringSize) / 2.0f), avatarsWidth, ringSize);
    NSUInteger index = 0;
    for (UIView *view in _avatarViews)
    {
        if (view.hidden)
            continue;
        view.frame = CGRectMake(TGGroupCallTitlePanelAvatarStep * (CGFloat)index, 0.0f, ringSize, ringSize);
        index++;
    }

    CGFloat textWidth = MAX(0.0f, _avatarsContainer.frame.origin.x - leftInset - 16.0f - 8.0f);
    if (avatarsCount == 0)
        textWidth = MAX(0.0f, joinFrame.origin.x - leftInset - 16.0f - 8.0f);
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    CGSize textSize = [_textLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    _titleLabel.frame = CGRectMake(leftInset + 16.0f, 9.0f, MIN(textWidth, CGCeil(titleSize.width)), CGCeil(titleSize.height));
    _textLabel.frame = CGRectMake(leftInset + 16.0f, CGRectGetMaxY(_titleLabel.frame) + 1.0f, MIN(textWidth, CGCeil(textSize.width)), CGCeil(textSize.height));

    CGFloat pixel = TGScreenPixel;
    _separatorView.frame = CGRectMake(0.0f, size.height - pixel, size.width, pixel);
}

@end
