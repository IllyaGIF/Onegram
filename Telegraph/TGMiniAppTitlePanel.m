#import "TGMiniAppTitlePanel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGPresentation.h"

static const CGFloat TGMiniAppTitlePanelHeight = 44.0f;
static const CGFloat TGMiniAppTitlePanelButtonWidth = 44.0f;

static UIImage *TGMiniAppTitlePanelChevronImage(UIColor *color)
{
    CGSize size = CGSizeMake(14.0f, 9.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 2.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 1.0f, size.height - 1.5f);
    CGContextAddLineToPoint(context, size.width / 2.0f, 1.5f);
    CGContextAddLineToPoint(context, size.width - 1.0f, size.height - 1.5f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGMiniAppTitlePanel ()
{
    UIView *_backgroundView;
    CALayer *_stripeLayer;
    TGModernButton *_closeButton;
    UILabel *_titleLabel;
    UIImageView *_chevronView;
}

@end

@implementation TGMiniAppTitlePanel

+ (CGFloat)panelHeight
{
    return TGMiniAppTitlePanelHeight;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, frame.size.width, TGMiniAppTitlePanelHeight)];
    if (self != nil)
    {
        _backgroundView = [TGBackdropView viewWithLightNavigationBarStyle];
        _backgroundView.userInteractionEnabled = false;
        [self addSubview:_backgroundView];

        _stripeLayer = [[CALayer alloc] init];
        _stripeLayer.backgroundColor = UIColorRGB(0xb2b2b2).CGColor;
        [self.layer addSublayer:_stripeLayer];

        _closeButton = [[TGModernButton alloc] init];
        _closeButton.adjustsImageWhenHighlighted = false;
        _closeButton.extendedEdgeInsets = UIEdgeInsetsMake(8.0f, 8.0f, 8.0f, 8.0f);
        _closeButton.accessibilityLabel = TGLocalized(@"Common.Close");
        [_closeButton addTarget:self action:@selector(closeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(15.0f);
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.userInteractionEnabled = false;
        [self addSubview:_titleLabel];

        _chevronView = [[UIImageView alloc] init];
        _chevronView.userInteractionEnabled = false;
        [self addSubview:_chevronView];

        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapGesture:)]];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    bool current = [self usesCurrentGlass];
    _backgroundView.backgroundColor = presentation.pallete.navigationPanelBackgroundColor;
    _backgroundView.hidden = current;
    _stripeLayer.backgroundColor = presentation.pallete.barSeparatorColor.CGColor;
    _stripeLayer.hidden = current;
    _titleLabel.textColor = presentation.pallete.navigationTitleColor;
    [_closeButton setImage:presentation.images.navigationPanelCloseIcon forState:UIControlStateNormal];
    _chevronView.image = TGMiniAppTitlePanelChevronImage(presentation.pallete.navigationButtonColor);
    [self setNeedsLayout];
}

- (void)setTitle:(NSString *)title
{
    _titleLabel.text = title;
    [self setNeedsLayout];
}

- (void)tapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateEnded && _expandPressed != nil)
        _expandPressed();
}

- (void)closeButtonPressed
{
    if (_closePressed != nil)
        _closePressed();
}

- (CGRect)currentGlassFrame
{
    UIEdgeInsets margins = [TGModernConversationTitlePanel currentStyleMargins];
    CGFloat left = margins.left + self.safeAreaInset.left;
    return CGRectMake(left, 0.0f, MAX(0.0f, self.bounds.size.width - left - margins.right - self.safeAreaInset.right), TGMiniAppTitlePanelHeight);
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = CGSizeMake(self.bounds.size.width, TGMiniAppTitlePanelHeight);
    _backgroundView.frame = self.bounds;
    _stripeLayer.frame = CGRectMake(0.0f, 0.0f, size.width, TGScreenPixel);

    UIEdgeInsets margins = [self usesCurrentGlass] ? [TGModernConversationTitlePanel currentStyleMargins] : UIEdgeInsetsZero;
    CGFloat left = self.safeAreaInset.left + margins.left;
    CGFloat right = size.width - self.safeAreaInset.right - margins.right;
    _closeButton.frame = CGRectMake(left + 4.0f, 0.0f, TGMiniAppTitlePanelButtonWidth, size.height);

    CGSize chevronSize = _chevronView.image.size;
    _chevronView.frame = CGRectMake(right - 15.0f - chevronSize.width, CGFloor((size.height - chevronSize.height) / 2.0f), chevronSize.width, chevronSize.height);

    CGFloat titleLeft = CGRectGetMaxX(_closeButton.frame) + 4.0f;
    CGFloat titleWidth = MAX(0.0f, CGRectGetMinX(_chevronView.frame) - 12.0f - titleLeft);
    CGFloat titleHeight = CGCeil(_titleLabel.font.ascender - _titleLabel.font.descender);
    _titleLabel.frame = CGRectMake(titleLeft, CGFloor((size.height - titleHeight) / 2.0f), titleWidth, titleHeight);
}

@end
