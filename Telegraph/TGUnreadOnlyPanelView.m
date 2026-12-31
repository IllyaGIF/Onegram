#import "TGUnreadOnlyPanelView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

const CGFloat TGUnreadOnlyPanelHeight = 40.0f;

static const CGFloat TGUnreadOnlyPanelSideInset = 12.0f;
static const CGFloat TGUnreadOnlyPanelIconSize = 24.0f;
static const CGFloat TGUnreadOnlyPanelTextInset = 44.0f;

@interface TGUnreadOnlyPanelView ()
{
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIView *_separatorView;
    UIColor *_iconColor;
}

@end

@implementation TGUnreadOnlyPanelView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.clipsToBounds = true;
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        
        _iconView = [[UIImageView alloc] init];
        [self addSubview:_iconView];
        _titleLabel = [self labelWithFont:TGSemiboldSystemFontOfSize(14.0f)];
        _subtitleLabel = [self labelWithFont:TGSystemFontOfSize(12.0f)];
        _separatorView = [[UIView alloc] init];
        _separatorView.userInteractionEnabled = false;
        [self addSubview:_separatorView];
        [self updateLocalization];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textAlignment = NSTextAlignmentCenter;
    [self addSubview:label];
    return label;
}

- (void)updateLocalization
{
    _titleLabel.text = TGLocalized(@"ChatList.UnreadOnlyPanel.ShowAll");
    _subtitleLabel.text = TGLocalized(@"ChatList.UnreadOnlyPanel.Info");
    self.accessibilityLabel = _titleLabel.text;
    self.accessibilityValue = _subtitleLabel.text;
    [self setNeedsLayout];
}

- (void)setTitleColor:(UIColor *)titleColor subtitleColor:(UIColor *)subtitleColor backgroundColor:(UIColor *)backgroundColor separatorColor:(UIColor *)separatorColor
{
    _titleLabel.textColor = titleColor;
    _subtitleLabel.textColor = subtitleColor;
    _separatorView.backgroundColor = separatorColor;
    self.backgroundColor = backgroundColor;
    if (![_iconColor isEqual:titleColor])
    {
        _iconColor = titleColor;
        _iconView.image = [TGUnreadOnlyPanelView iconWithColor:titleColor];
    }
}

+ (UIImage *)iconWithColor:(UIColor *)color
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(TGUnreadOnlyPanelIconSize, TGUnreadOnlyPanelIconSize), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextAddArc(context, 11.5f, 12.5f, 7.5f, (CGFloat)(-M_PI * 0.12), (CGFloat)(M_PI * 0.68), 0);
    CGContextAddLineToPoint(context, 4.0f, 20.0f);
    CGContextAddLineToPoint(context, 5.4f, 16.9f);
    CGContextAddArc(context, 11.5f, 12.5f, 7.5f, (CGFloat)(M_PI * 0.8), (CGFloat)(-M_PI * 0.38), 0);
    CGContextStrokePath(context);
    CGContextFillEllipseInRect(context, CGRectMake(15.0f, 3.0f, 6.0f, 6.0f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    CGFloat alpha = highlighted ? 0.6f : 1.0f;
    _iconView.alpha = alpha;
    _titleLabel.alpha = alpha;
    _subtitleLabel.alpha = alpha;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat textWidth = MAX(1.0f, size.width - TGUnreadOnlyPanelTextInset * 2.0f);
    _iconView.frame = CGRectMake(TGUnreadOnlyPanelSideInset, CGFloor((size.height - TGUnreadOnlyPanelIconSize) / 2.0f), TGUnreadOnlyPanelIconSize, TGUnreadOnlyPanelIconSize);
    _titleLabel.frame = CGRectMake(TGUnreadOnlyPanelTextInset, 3.0f, textWidth, 18.0f);
    _subtitleLabel.frame = CGRectMake(TGUnreadOnlyPanelTextInset, 20.0f, textWidth, 16.0f);
    CGFloat separatorHeight = TGIsRetina() ? 0.5f : 1.0f;
    _separatorView.frame = CGRectMake(0.0f, size.height - separatorHeight, size.width, separatorHeight);
}

@end
