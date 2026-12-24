#import "OGSharePeerCell.h"
#import "OGShareStyle.h"

#import "../OnegramExtensions/OGExtensionPeer.h"

static const CGFloat OGSharePeerCheckedScale = 0.8666666f;
static const CGFloat OGSharePeerCheckOffset = 2.0f;
static const CGFloat OGSharePeerTitleSpacing = 4.0f;
static const CGFloat OGSharePeerHiddenCheckScale = 0.01f;

@implementation OGSharePeerCell
{
    UIImageView *_avatarView;
    UIImageView *_selectionView;
    UIImageView *_checkView;
    UILabel *_titleLabel;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _avatarView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, OGShareAvatarDiameter, OGShareAvatarDiameter)];
        [self.contentView addSubview:_avatarView];

        _selectionView = [[UIImageView alloc] initWithImage:OGShareSelectionImage()];
        [self.contentView addSubview:_selectionView];

        _checkView = [[UIImageView alloc] initWithImage:OGShareCheckImage()];
        [self.contentView addSubview:_checkView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = [UIFont systemFontOfSize:11.0f];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.numberOfLines = 2;
        [self.contentView addSubview:_titleLabel];

        self.isAccessibilityElement = true;
        [self setChecked:false animated:false];
    }
    return self;
}

- (void)setPeer:(OGExtensionPeer *)peer
{
    _peer = peer;
    _avatarView.image = OGShareAvatarImage(peer);
    _titleLabel.text = peer.isUser && !peer.isSelf ? [peer.title stringByReplacingOccurrencesOfString:@" " withString:@"\n"] : peer.title;
    self.accessibilityLabel = peer.title;
    [self setNeedsLayout];
}

- (void)setChecked:(bool)checked animated:(bool)animated
{
    _titleLabel.textColor = checked ? OGShareAccentColor() : [UIColor blackColor];
    _selectionView.hidden = !checked;
    self.accessibilityTraits = checked ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
    void (^changes)(void) = ^
    {
        self->_avatarView.transform = checked ? CGAffineTransformMakeScale(OGSharePeerCheckedScale, OGSharePeerCheckedScale) : CGAffineTransformIdentity;
        self->_checkView.transform = checked ? CGAffineTransformIdentity : CGAffineTransformMakeScale(OGSharePeerHiddenCheckScale, OGSharePeerHiddenCheckScale);
        self->_checkView.alpha = checked ? 1.0f : 0.0f;
    };
    if (animated)
        [UIView animateWithDuration:0.4 delay:0.0 usingSpringWithDamping:0.48f initialSpringVelocity:0.0f options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:changes completion:nil];
    else
        [UIView performWithoutAnimation:changes];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGFloat width = self.contentView.bounds.size.width;
    CGPoint center = CGPointMake((CGFloat)floor(width / 2.0f), OGShareAvatarDiameter / 2.0f);
    _avatarView.center = center;
    _selectionView.center = center;
    CGFloat checkRadius = _checkView.bounds.size.width / 2.0f;
    _checkView.center = CGPointMake(center.x + OGShareAvatarDiameter / 2.0f + OGSharePeerCheckOffset - checkRadius, OGShareAvatarDiameter + OGSharePeerCheckOffset - checkRadius);
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    _titleLabel.frame = CGRectMake(0.0f, OGShareAvatarDiameter + OGSharePeerTitleSpacing, width, (CGFloat)ceil(titleSize.height));
}

@end
