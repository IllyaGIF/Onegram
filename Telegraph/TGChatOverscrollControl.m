#import "TGOnegramSettings.h"
#import "TGChatOverscrollControl.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGNextUnreadChat.h"
#import "TGPresentation.h"

const CGFloat TGChatOverscrollControlHeight = 94.0f;

static const CGFloat TGChatOverscrollCircleSize = 56.0f;
static const CGFloat TGChatOverscrollAvatarInset = 6.0f;
static const NSTimeInterval TGChatOverscrollStateDuration = 0.18;

static UIImage *TGChatOverscrollArrowImage(UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(30.0f, 30.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 3.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 5.0f, 15.0f);
    CGContextAddLineToPoint(context, 15.0f, 5.0f);
    CGContextAddLineToPoint(context, 25.0f, 15.0f);
    CGContextMoveToPoint(context, 15.0f, 5.0f);
    CGContextAddLineToPoint(context, 15.0f, 25.0f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGChatOverscrollCheckImage(UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(30.0f, 30.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 3.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 5.0f, 16.0f);
    CGContextAddLineToPoint(context, 12.0f, 23.0f);
    CGContextAddLineToPoint(context, 26.0f, 8.0f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGChatOverscrollControl ()
{
    bool _hasNextChat;
    bool _usesFolderShape;
    UIView *_backgroundView;
    UIImageView *_arrowView;
    UIImageView *_checkView;
    UIView *_avatarContainer;
    TGLetteredAvatarView *_avatarView;
    UIView *_badgeView;
    UIView *_titleContainer;
    UILabel *_titleLabel;
    CGFloat _expandDistance;
    bool _fullyExpanded;
    UIImpactFeedbackGenerator *_feedbackGenerator;
}

@end

@implementation TGChatOverscrollControl

- (instancetype)initWithPresentation:(TGPresentation *)presentation nextChat:(TGNextUnreadChat *)nextChat topicChat:(bool)topicChat
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        _hasNextChat = nextChat != nil;
        _usesFolderShape = nextChat.leadsToAnotherFolder;
        
        UIColor *backgroundColor = presentation.pallete.chatSystemBackgroundColor;
        UIColor *foregroundColor = presentation.pallete.chatSystemTextColor;
        
        _backgroundView = [[UIView alloc] init];
        _backgroundView.backgroundColor = backgroundColor;
        [self addSubview:_backgroundView];
        
        _arrowView = [[UIImageView alloc] initWithImage:TGChatOverscrollArrowImage(foregroundColor)];
        [self addSubview:_arrowView];
        
        if (nextChat != nil)
            [self addAvatarForChat:nextChat backgroundColor:backgroundColor foregroundColor:foregroundColor];
        else
        {
            _checkView = [[UIImageView alloc] initWithImage:TGChatOverscrollCheckImage(foregroundColor)];
            _checkView.alpha = 0.0f;
            [self addSubview:_checkView];
        }
        
        _titleContainer = [[UIView alloc] init];
        _titleContainer.backgroundColor = backgroundColor;
        _titleContainer.alpha = 0.0f;
        [self addSubview:_titleContainer];
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(13.0f);
        _titleLabel.textColor = foregroundColor;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.text = nextChat != nil ? nextChat.title : TGLocalized(topicChat ? @"Chat.NavigationNoTopics" : @"Chat.NavigationNoChannels");
        [_titleContainer addSubview:_titleLabel];
        
        if (iosMajorVersion() >= 10)
            _feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    }
    return self;
}

- (void)addAvatarForChat:(TGNextUnreadChat *)chat backgroundColor:(UIColor *)backgroundColor foregroundColor:(UIColor *)foregroundColor
{
    CGSize size = CGSizeMake(TGChatOverscrollCircleSize, TGChatOverscrollCircleSize);
    _avatarContainer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    [self addSubview:_avatarContainer];
    
    if (chat.topicId != 0)
    {
        int32_t color = chat.topicIconColor == 0 ? 0x6fb9f0 : chat.topicIconColor;
        UILabel *topicLabel = [[UILabel alloc] initWithFrame:_avatarContainer.bounds];
        topicLabel.backgroundColor = UIColorRGB(color);
        topicLabel.layer.cornerRadius = size.width / 2.0f;
        topicLabel.layer.masksToBounds = true;
        topicLabel.font = TGMediumSystemFontOfSize(24.0f);
        topicLabel.textColor = [UIColor whiteColor];
        topicLabel.textAlignment = NSTextAlignmentCenter;
        if (chat.title.length != 0)
            topicLabel.text = [[chat.title substringWithRange:[chat.title rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString];
        [_avatarContainer addSubview:topicLabel];
    }
    else
    {
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:_avatarContainer.bounds];
        [_avatarView setSingleFontSize:24.0f doubleFontSize:24.0f useBoldFont:false];
        [_avatarContainer addSubview:_avatarView];
        if (chat.avatarUri.length != 0)
            [_avatarView loadImage:chat.avatarUri filter:@"circle:56x56" placeholder:nil];
        else
            [_avatarView loadGroupPlaceholderWithSize:size conversationId:chat.peerId title:chat.title placeholder:nil];
    }
    
    if (chat.unreadCount > 0)
    {
        UILabel *badgeLabel = [[UILabel alloc] init];
        badgeLabel.backgroundColor = [UIColor clearColor];
        badgeLabel.font = TGSystemFontOfSize(13.0f);
        badgeLabel.textColor = foregroundColor;
        badgeLabel.textAlignment = NSTextAlignmentCenter;
        badgeLabel.text = [TGStringUtils stringWithLocalizedNumber:chat.unreadCount];
        [badgeLabel sizeToFit];
        CGFloat badgeHeight = CGCeil(badgeLabel.frame.size.height) + 4.0f;
        CGFloat badgeWidth = MAX(badgeHeight, CGCeil(badgeLabel.frame.size.width) + 8.0f);
        _badgeView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, badgeWidth, badgeHeight)];
        _badgeView.backgroundColor = backgroundColor;
        _badgeView.layer.cornerRadius = badgeHeight / 2.0f;
        _badgeView.center = CGPointMake(CGFloor(size.width * 0.854f), CGFloor(size.height * 0.146f));
        badgeLabel.frame = _badgeView.bounds;
        [_badgeView addSubview:badgeLabel];
        _badgeView.alpha = 0.0f;
        [_avatarContainer addSubview:_badgeView];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(self.bounds.size.width - 50.0f, CGFLOAT_MAX)];
    titleSize.width = MIN(CGCeil(titleSize.width), self.bounds.size.width - 50.0f);
    CGFloat titleHeight = CGCeil(titleSize.height) + 8.0f;
    _titleContainer.layer.cornerRadius = titleHeight / 2.0f;
    _titleContainer.bounds = CGRectMake(0.0f, 0.0f, titleSize.width + 18.0f, titleHeight);
    _titleContainer.center = CGPointMake(CGFloor(self.bounds.size.width / 2.0f), TGChatOverscrollControlHeight - 8.0f - titleHeight / 2.0f);
    _titleLabel.frame = CGRectMake(9.0f, 4.0f, titleSize.width, CGCeil(titleSize.height));
    [self layoutForExpandDistance];
}

- (void)setExpandDistance:(CGFloat)expandDistance
{
    _expandDistance = MAX(0.0f, expandDistance);
    bool fullyExpanded = _expandDistance >= TGChatOverscrollControlHeight;
    if (_fullyExpanded == fullyExpanded)
    {
        [self layoutForExpandDistance];
        return;
    }
    
    _fullyExpanded = fullyExpanded;
    if (fullyExpanded && TGOnegramHapticsEnabled())
        [_feedbackGenerator impactOccurred];
    [UIView animateWithDuration:TGChatOverscrollStateDuration delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        [self layoutForExpandDistance];
    } completion:nil];
}

- (void)layoutForExpandDistance
{
    CGFloat progress = MAX(0.1f, MIN(1.0f, _expandDistance / TGChatOverscrollControlHeight));
    CGFloat centerX = CGFloor(self.bounds.size.width / 2.0f);
    CGFloat bottom = TGChatOverscrollControlHeight;
    CGFloat minimumHeight = TGChatOverscrollCircleSize + 5.0f;
    CGFloat fullHeight = _fullyExpanded ? TGChatOverscrollCircleSize : minimumHeight + (TGChatOverscrollControlHeight - minimumHeight) * progress;
    CGFloat width = TGChatOverscrollCircleSize * progress;
    CGFloat height = fullHeight * progress;
    CGFloat originY = _fullyExpanded ? 0.0f : bottom - height;
    
    self.alpha = MIN(1.0f, _expandDistance / 10.0f);
    
    _backgroundView.layer.cornerRadius = _usesFolderShape ? 14.0f * progress : MIN(width, height) / 2.0f;
    _backgroundView.frame = CGRectMake(centerX - width / 2.0f, originY, width, height);
    _backgroundView.alpha = _fullyExpanded && _hasNextChat ? 0.0f : 1.0f;
    
    CGAffineTransform scale = CGAffineTransformMakeScale(progress, progress);
    _arrowView.transform = scale;
    _arrowView.center = CGPointMake(centerX, originY + width / 2.0f);
    _arrowView.alpha = _fullyExpanded ? 0.0f : 1.0f;
    
    _checkView.center = CGPointMake(centerX, originY + width / 2.0f);
    _checkView.alpha = _fullyExpanded ? 1.0f : 0.0f;
    
    CGFloat avatarProgress = progress * progress;
    CGFloat collapsedScale = (TGChatOverscrollCircleSize - TGChatOverscrollAvatarInset * 2.0f) / TGChatOverscrollCircleSize;
    CGFloat avatarScale = _fullyExpanded ? 1.0f : avatarProgress * collapsedScale;
    _avatarContainer.transform = CGAffineTransformMakeScale(avatarScale, avatarScale);
    CGFloat collapsedCenterY = bottom - TGChatOverscrollCircleSize / 2.0f + (1.0f - (0.1f + 0.9f * avatarProgress)) * TGChatOverscrollCircleSize / 2.0f;
    _avatarContainer.center = CGPointMake(centerX, _fullyExpanded ? TGChatOverscrollCircleSize / 2.0f : collapsedCenterY);
    _badgeView.alpha = _fullyExpanded ? 1.0f : 0.0f;
    
    _titleContainer.alpha = _fullyExpanded ? 1.0f : 0.0f;
    _titleContainer.transform = _fullyExpanded ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.05f, 0.05f);
}

@end
