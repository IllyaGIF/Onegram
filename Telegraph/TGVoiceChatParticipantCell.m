#import "TGVoiceChatParticipantCell.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGPresentation.h"
#import "TGVoiceBlobView.h"
#import "TGVoiceChatMicrophoneView.h"
#import "TGVoiceChatAnimationView.h"

static const CGFloat TGVoiceChatParticipantAvatarSize = 40.0f;
static const CGFloat TGVoiceChatParticipantLeftInset = 58.0f;

@implementation TGVoiceChatParticipantItem

- (bool)isEqualToItem:(TGVoiceChatParticipantItem *)item
{
    if (item == nil)
        return false;
    return _peerId == item.peerId && TGStringCompare(_title, item.title) && TGStringCompare(_avatarUrl, item.avatarUrl) && TGStringCompare(_status, item.status) && TGObjectCompare(_statusColor, item.statusColor) && _icon == item.icon && _microphoneMuted == item.microphoneMuted && TGObjectCompare(_microphoneColor, item.microphoneColor) && TGObjectCompare(_wavesColor, item.wavesColor);
}

@end

static UIImage *TGVoiceChatInviteIcon(UIColor *color)
{
    CGSize size = CGSizeMake(30.0f, 30.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.66f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextStrokeEllipseInRect(context, CGRectMake(7.5f, 6.0f, 9.0f, 9.0f));
    CGContextBeginPath(context);
    CGContextAddArc(context, 12.0f, 25.0f, 7.5f, (CGFloat)M_PI, (CGFloat)(M_PI * 2.0), false);
    CGContextStrokePath(context);
    CGContextMoveToPoint(context, 23.0f, 10.0f);
    CGContextAddLineToPoint(context, 23.0f, 18.0f);
    CGContextMoveToPoint(context, 19.0f, 14.0f);
    CGContextAddLineToPoint(context, 27.0f, 14.0f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGVoiceChatParticipantCell ()
{
    TGLetteredAvatarView *_avatarView;
    TGVoiceBlobView *_blobView;
    UILabel *_titleLabel;
    UILabel *_statusLabel;
    TGVoiceChatMicrophoneView *_microphoneView;
    UIView *_handContainer;
    TGVoiceChatAnimationView *_handView;
    UIImageView *_invitedView;
    UIView *_separatorView;
    NSTimer *_silenceTimer;
    CGFloat _avatarScale;
}

@end

@implementation TGVoiceChatParticipantCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil)
    {
        self.backgroundColor = UIColorRGB(0x2c2c2e);
        self.contentView.backgroundColor = UIColorRGB(0x2c2c2e);
        UIView *selectedView = [[UIView alloc] init];
        selectedView.backgroundColor = UIColorRGB(0x3a3a3c);
        self.selectedBackgroundView = selectedView;
        _avatarScale = 1.0f;

        _blobView = [[TGVoiceBlobView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGVoiceChatParticipantAvatarSize + 28.0f, TGVoiceChatParticipantAvatarSize + 28.0f) maxLevel:1.5f smallBlobRange:TGVoiceBlobRangeMake(0.0f, 0.0f) mediumBlobRange:TGVoiceBlobRangeMake(0.69f, 0.87f) bigBlobRange:TGVoiceBlobRangeMake(0.71f, 1.0f) mediumAlpha:0.3f bigAlpha:0.15f];
        CAShapeLayer *maskLayer = [[CAShapeLayer alloc] init];
        CGRect maskRect = _blobView.bounds;
        maskLayer.frame = maskRect;
        maskLayer.fillRule = kCAFillRuleEvenOdd;
        CGMutablePathRef maskPath = CGPathCreateMutable();
        CGPathAddEllipseInRect(maskPath, NULL, CGRectInset(maskRect, 14.0f, 14.0f));
        CGPathAddRect(maskPath, NULL, maskRect);
        maskLayer.path = maskPath;
        CGPathRelease(maskPath);
        _blobView.layer.mask = maskLayer;
        _blobView.hidden = true;
        [self.contentView addSubview:_blobView];

        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGVoiceChatParticipantAvatarSize, TGVoiceChatParticipantAvatarSize)];
        [_avatarView setSingleFontSize:16.0f doubleFontSize:16.0f useBoldFont:false];
        [self.contentView addSubview:_avatarView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        [self.contentView addSubview:_titleLabel];

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.font = TGSystemFontOfSize(14.0f);
        [self.contentView addSubview:_statusLabel];

        _microphoneView = [[TGVoiceChatMicrophoneView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 36.0f, 36.0f)];
        [self.contentView addSubview:_microphoneView];

        _handContainer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 36.0f, 36.0f)];
        _handContainer.backgroundColor = TGPresentation.current.pallete.accentColor;
        _handContainer.userInteractionEnabled = false;
        _handView = [[TGVoiceChatAnimationView alloc] initWithFrame:_handContainer.bounds];
        _handContainer.layer.mask = _handView.layer;
        _handContainer.hidden = true;
        [self.contentView addSubview:_handContainer];

        _invitedView = [[UIImageView alloc] initWithImage:TGVoiceChatInviteIcon(UIColorRGB(0x979797))];
        _invitedView.hidden = true;
        [self.contentView addSubview:_invitedView];

        _separatorView = [[UIView alloc] init];
        _separatorView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.08f];
        [self.contentView addSubview:_separatorView];
    }
    return self;
}

- (void)dealloc
{
    [_silenceTimer invalidate];
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    [_silenceTimer invalidate];
    _silenceTimer = nil;
    [_blobView stopAnimatingWithDuration:0.0];
    _blobView.hidden = true;
    _avatarScale = 1.0f;
    _avatarView.transform = CGAffineTransformIdentity;
}

- (void)setItem:(TGVoiceChatParticipantItem *)item animated:(bool)animated
{
    TGVoiceChatParticipantItem *previous = _item;
    if ([previous isEqualToItem:item])
        return;
    _item = item;
    bool samePeer = previous != nil && previous.peerId == item.peerId;

    _titleLabel.text = item.title;
    if (samePeer && animated && !TGStringCompare(previous.status, item.status))
    {
        UILabel *snapshot = [[UILabel alloc] initWithFrame:_statusLabel.frame];
        snapshot.backgroundColor = [UIColor clearColor];
        snapshot.font = _statusLabel.font;
        snapshot.textColor = _statusLabel.textColor;
        snapshot.text = _statusLabel.text;
        [self.contentView addSubview:snapshot];
        _statusLabel.alpha = 0.0f;
        [UIView animateWithDuration:0.2 animations:^
        {
            snapshot.alpha = 0.0f;
            _statusLabel.alpha = 1.0f;
        } completion:^(__unused BOOL finished)
        {
            [snapshot removeFromSuperview];
        }];
    }
    _statusLabel.text = item.status;
    _statusLabel.textColor = item.statusColor;

    if (!samePeer || !TGStringCompare(previous.avatarUrl, item.avatarUrl))
    {
        UIImage *placeholder = [[TGPresentation current].images avatarPlaceholderWithDiameter:TGVoiceChatParticipantAvatarSize];
        if (item.avatarUrl.length != 0)
            [_avatarView loadImage:item.avatarUrl filter:@"circle:40x40" placeholder:placeholder];
        else if (item.isUser)
            [_avatarView loadUserPlaceholderWithSize:CGSizeMake(TGVoiceChatParticipantAvatarSize, TGVoiceChatParticipantAvatarSize) uid:item.peerId firstName:item.firstName lastName:item.lastName placeholder:placeholder];
        else
            [_avatarView loadGroupPlaceholderWithSize:CGSizeMake(TGVoiceChatParticipantAvatarSize, TGVoiceChatParticipantAvatarSize) conversationId:item.peerId title:item.title placeholder:placeholder];
    }

    _microphoneView.hidden = item.icon != TGVoiceChatParticipantIconMicrophone;
    _invitedView.hidden = item.icon != TGVoiceChatParticipantIconInvited;
    bool wasHand = !_handContainer.hidden;
    _handContainer.hidden = item.icon != TGVoiceChatParticipantIconWantsToSpeak;
    if (item.icon == TGVoiceChatParticipantIconMicrophone)
        [_microphoneView setMuted:item.microphoneMuted color:item.microphoneColor animated:samePeer && animated];
    else if (item.icon == TGVoiceChatParticipantIconWantsToSpeak && !wasHand)
    {
        if (samePeer && animated)
            [_handView playAnimationNamed:@"anim_hand1"];
        else
            [_handView showLastFrameOfAnimationNamed:@"anim_hand1"];
    }

    if (!samePeer)
    {
        [_blobView stopAnimatingWithDuration:0.0];
        _blobView.hidden = true;
    }
    if (item.wavesColor != nil)
        [_blobView setColor:item.wavesColor animated:samePeer && animated];

    [self setNeedsLayout];
}

- (void)updateAudioLevel:(CGFloat)level
{
    if (_item == nil)
        return;
    CGFloat clamped = MIN(1.0f, MAX(0.0f, level));
    if (_blobView.hidden && level > 0.0f && [TGVoiceBlobView morphingEnabled])
        _blobView.hidden = false;
    [_blobView updateLevel:level immediately:false];
    CGFloat avatarScale = 1.0f;
    if (level > 0.02f)
    {
        if (!_blobView.hidden)
            [_blobView startAnimating:false];
        avatarScale = 1.03f + clamped * 0.13f;
        [_silenceTimer invalidate];
        _silenceTimer = nil;
    }
    else if (_silenceTimer == nil && _blobView.isAnimating)
        _silenceTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(silenceTimerEvent) interval:1.0 repeat:false];
    if (fabs(avatarScale - _avatarScale) > 0.005f)
    {
        _avatarScale = avatarScale;
        [UIView animateWithDuration:0.15 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^
        {
            _avatarView.transform = CGAffineTransformMakeScale(avatarScale, avatarScale);
        } completion:nil];
    }
}

- (void)silenceTimerEvent
{
    _silenceTimer = nil;
    [_blobView stopAnimatingWithDuration:0.75];
}

- (UIView *)avatarSnapshotSourceView
{
    return _avatarView;
}

- (void)setShowsSeparator:(bool)showsSeparator
{
    _showsSeparator = showsSeparator;
    _separatorView.hidden = !showsSeparator;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat pixel = TGScreenPixel;

    CGRect avatarFrame = CGRectMake(8.0f, CGFloor((size.height - TGVoiceChatParticipantAvatarSize) / 2.0f), TGVoiceChatParticipantAvatarSize, TGVoiceChatParticipantAvatarSize);
    _avatarView.bounds = CGRectMake(0.0f, 0.0f, avatarFrame.size.width, avatarFrame.size.height);
    _avatarView.center = CGPointMake(CGRectGetMidX(avatarFrame), CGRectGetMidY(avatarFrame));
    _blobView.center = _avatarView.center;

    CGFloat rightInset = 6.0f + 36.0f + 4.0f;
    CGFloat textWidth = MAX(0.0f, size.width - TGVoiceChatParticipantLeftInset - rightInset);
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    CGSize statusSize = [_statusLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    CGFloat titleHeight = CGCeil(titleSize.height);
    CGFloat statusHeight = _statusLabel.text.length != 0 ? CGCeil(statusSize.height) : 0.0f;
    CGFloat totalHeight = titleHeight + (statusHeight > 0.0f ? 1.0f + statusHeight : 0.0f);
    CGFloat titleY = CGFloor((size.height - totalHeight) / 2.0f);
    _titleLabel.frame = CGRectMake(TGVoiceChatParticipantLeftInset, titleY, MIN(textWidth, CGCeil(titleSize.width)), titleHeight);
    _statusLabel.frame = CGRectMake(TGVoiceChatParticipantLeftInset, titleY + titleHeight + 1.0f, MIN(textWidth, CGCeil(statusSize.width)), statusHeight);

    CGRect iconFrame = CGRectMake(size.width - 36.0f - 6.0f, CGFloor((size.height - 36.0f) / 2.0f) + 1.0f, 36.0f, 36.0f);
    _microphoneView.frame = iconFrame;
    _handContainer.frame = iconFrame;
    _handView.frame = _handContainer.bounds;
    _invitedView.frame = CGRectMake(iconFrame.origin.x + CGFloor((36.0f - _invitedView.bounds.size.width) / 2.0f), iconFrame.origin.y + CGFloor((36.0f - _invitedView.bounds.size.height) / 2.0f), _invitedView.bounds.size.width, _invitedView.bounds.size.height);

    _separatorView.frame = CGRectMake(TGVoiceChatParticipantLeftInset, size.height - pixel, size.width - TGVoiceChatParticipantLeftInset, pixel);
}

@end

@interface TGVoiceChatInviteCell ()
{
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UIView *_separatorView;
}

@end

@implementation TGVoiceChatInviteCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil)
    {
        self.backgroundColor = UIColorRGB(0x2c2c2e);
        self.contentView.backgroundColor = UIColorRGB(0x2c2c2e);
        UIView *selectedView = [[UIView alloc] init];
        selectedView.backgroundColor = UIColorRGB(0x3a3a3c);
        self.selectedBackgroundView = selectedView;

        _iconView = [[UIImageView alloc] initWithImage:TGVoiceChatInviteIcon([UIColor whiteColor])];
        [self.contentView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        _titleLabel.text = TGLocalized(@"VoiceChat.InviteMember");
        [self.contentView addSubview:_titleLabel];

        _separatorView = [[UIView alloc] init];
        _separatorView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.08f];
        [self.contentView addSubview:_separatorView];
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat pixel = TGScreenPixel;
    _iconView.frame = CGRectMake(8.0f + CGFloor((TGVoiceChatParticipantAvatarSize - _iconView.bounds.size.width) / 2.0f), CGFloor((size.height - _iconView.bounds.size.height) / 2.0f), _iconView.bounds.size.width, _iconView.bounds.size.height);
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(size.width - TGVoiceChatParticipantLeftInset - 8.0f, CGFLOAT_MAX)];
    _titleLabel.frame = CGRectMake(TGVoiceChatParticipantLeftInset, CGFloor((size.height - titleSize.height) / 2.0f), CGCeil(titleSize.width), CGCeil(titleSize.height));
    _separatorView.frame = CGRectMake(TGVoiceChatParticipantLeftInset, size.height - pixel, size.width - TGVoiceChatParticipantLeftInset, pixel);
}

@end
