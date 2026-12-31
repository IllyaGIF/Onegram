#import "TGSwitchCollectionItemView.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramUI/Lists/OGSettingsCell.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGSettingsAppearance.h"
#import "../OnegramUI/Core/OGProfileAppearance.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGIconSwitchView.h"

#import "TGPresentation.h"
#import "TGFlatControls.h"
#import "TGCollectionItemDescription.h"

static const CGFloat TGSwitchCounterSpacing = 8.0f;
static const CGFloat TGSwitchChevronSpacing = 4.0f;

static UIImage *TGSwitchChevronImage(bool expanded, UIColor *color)
{
    CGSize size = CGSizeMake(11.0f, 7.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat tip = expanded ? 1.0f : size.height - 1.0f;
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 1.0f, size.height - tip);
    CGContextAddLineToPoint(context, size.width / 2.0f, tip);
    CGContextAddLineToPoint(context, size.width - 1.0f, size.height - tip);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGSwitchCollectionItemView ()
{
    UILabel *_counterLabel;
    UIImageView *_chevronView;
    bool _expanded;
    UILabel *_titleLabel;
    UILabel *_descriptionLabel;
    UIControl<TGSwitchControl> *_switchView;
    bool _switchEnabled;
    bool _switchLocked;
    UIImageView *_iconView;
    bool _brandedUserInfoStyle;
    NSString *_iconName;
}

@end

@implementation TGSwitchCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {   
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17);
        _titleLabel.numberOfLines = 2;
        _titleLabel.textAlignment = NSTextAlignmentLeft;
        [self addSubview:_titleLabel];
        
        if ([self isKindOfClass:[TGPermissionSwitchCollectionItemView class]] && iosMajorVersion() >= 8) {
            _switchView = [[TGIconSwitchView alloc] init];
        } else {
            _switchView = TGSwitchControlCreate();
        }
        [_switchView addTarget:self action:@selector(switchValueChanged) forControlEvents:UIControlEventValueChanged];
        
        [self addSubview:_switchView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _descriptionLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    if (_brandedUserInfoStyle && [TGPresentation brandedIOS6Style])
    {
        OGSettingsAppearance *rowAppearance = [OGTheme brandedTheme].profileAppearance.actionRowAppearance;
        [OGSettingsCell applyLegacyBrandedTitleStyleWithAppearance:rowAppearance titleLabel:_titleLabel];
        self.brandedGroupedAppearance = rowAppearance;
        self.classicIOS6HorizontalInset = rowAppearance.groupedHorizontalInset;
    }
    else
    {
        _titleLabel.font = TGCollectionItemTitleFont();
        _titleLabel.shadowColor = nil;
        _titleLabel.shadowOffset = CGSizeZero;
        self.brandedGroupedAppearance = nil;
        self.classicIOS6HorizontalInset = 9.0f;
    }
    [self updateIcon];
    [self updateCounterColors];
    if ([_switchView setSwitchOnColor:presentation.pallete.collectionMenuSwitchColor offColor:presentation.pallete.collectionMenuSwitchColor != nil ? presentation.pallete.collectionMenuAccessoryColor : nil])
    {
        if ([_switchView isKindOfClass:[TGIconSwitchView class]])
            _switchView.backgroundColor = presentation.pallete.collectionMenuDestructiveColor;
    }
}

- (void)setFullSeparator:(bool)fullSeparator {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    self.separatorInset = fullSeparator ? 0.0f : 15.0f;
#endif
}

- (void)setTitle:(NSString *)title
{
    _titleLabel.text = title;
}

- (void)setDescriptionText:(NSString *)descriptionText
{
    if (descriptionText.length == 0)
    {
        _descriptionLabel.hidden = true;
        _descriptionLabel.text = nil;
        [self setNeedsLayout];
        return;
    }
    if (_descriptionLabel == nil)
    {
        _descriptionLabel = TGCollectionItemDescriptionLabel();
        _descriptionLabel.textColor = self.presentation.pallete.collectionMenuVariantColor;
        [self addSubview:_descriptionLabel];
    }
    _descriptionLabel.hidden = false;
    _descriptionLabel.text = descriptionText;
    [self setNeedsLayout];
}

- (void)setCounterText:(NSString *)counterText expanded:(bool)expanded
{
    bool visible = counterText.length != 0;
    if (visible && _counterLabel == nil)
    {
        _counterLabel = [[UILabel alloc] init];
        _counterLabel.backgroundColor = [UIColor clearColor];
        [self addSubview:_counterLabel];
        _chevronView = [[UIImageView alloc] init];
        [self addSubview:_chevronView];
    }
    _expanded = expanded;
    _counterLabel.text = counterText;
    _counterLabel.hidden = !visible;
    _chevronView.hidden = !visible;
    [self updateCounterColors];
    [self setNeedsLayout];
}

- (void)updateCounterColors
{
    if (_counterLabel == nil || self.presentation == nil)
        return;
    UIColor *color = self.presentation.pallete.collectionMenuTextColor;
    _counterLabel.font = _titleLabel.font;
    _counterLabel.textColor = color;
    _chevronView.image = TGSwitchChevronImage(_expanded, color);
}

- (void)layoutCounterWithTitleWidth:(CGFloat)titleWidth
{
    if (_counterLabel == nil || _counterLabel.hidden)
        return;
    CGSize chevronSize = _chevronView.image.size;
    CGFloat counterWidth = CGCeil([_counterLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)].width);
    CGFloat reservedWidth = TGSwitchCounterSpacing + counterWidth + TGSwitchChevronSpacing + chevronSize.width;
    CGRect titleFrame = _titleLabel.frame;
    CGFloat naturalWidth = CGCeil([_titleLabel.text sizeWithFont:_titleLabel.font].width);
    titleFrame.size.width = MAX(0.0f, MIN(naturalWidth, titleWidth - reservedWidth));
    _titleLabel.frame = titleFrame;
    _counterLabel.frame = CGRectMake(CGRectGetMaxX(titleFrame) + TGSwitchCounterSpacing, titleFrame.origin.y, counterWidth, titleFrame.size.height);
    _chevronView.frame = CGRectMake(CGRectGetMaxX(_counterLabel.frame) + TGSwitchChevronSpacing, CGFloor(CGRectGetMidY(titleFrame) - chevronSize.height / 2.0f) + 1.0f, chevronSize.width, chevronSize.height);
}

- (void)setIsOn:(bool)isOn animated:(bool)animated
{
    [_switchView setOn:isOn animated:animated];
}

- (void)setIsEnabled:(bool)isEnabled {
    _switchEnabled = isEnabled;
    _switchView.userInteractionEnabled = isEnabled;
    [self og_compat_refreshDimming];
}

- (void)setIsRestricted:(bool)isLocked {
    _switchLocked = isLocked;
    [self og_compat_refreshDimming];
}

- (void)og_compat_refreshDimming {
    CGFloat alpha = (_switchEnabled && !_switchLocked) ? 1.0f : 0.5f;
    _titleLabel.alpha = alpha;
    _switchView.alpha = alpha;
}


- (void)setIconName:(NSString *)iconName brandedUserInfoStyle:(bool)brandedUserInfoStyle
{
    _brandedUserInfoStyle = brandedUserInfoStyle;
    _iconName = iconName;
    if (self.presentation != nil)
        [self setPresentation:self.presentation];
    else
        [self updateIcon];
}

- (void)updateIcon
{
    OGTheme *theme = [OGTheme brandedTheme];
    OGSettingsAppearance *rowAppearance = theme.profileAppearance.actionRowAppearance;
    UIImage *image = [TGPresentation brandedIOS6Style] && _brandedUserInfoStyle ? [OGSettingsCell legacyBrandedIconNamed:_iconName appearance:rowAppearance theme:theme] : nil;
    if (_iconView == nil && image != nil)
    {
        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];
    }
    _iconView.image = image;
    _iconView.hidden = image == nil;
    if (image != nil)
        [OGSettingsCell applyLegacyBrandedIconStyleWithAppearance:rowAppearance iconView:_iconView];
    [self setNeedsLayout];
}

- (void)switchValueChanged
{
    id<TGSwitchCollectionItemViewDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(switchCollectionItemViewChangedValue:isOn:)])
        [delegate switchCollectionItemViewChangedValue:self isOn:_switchView.on];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    CGSize switchSize = _switchView.bounds.size;

    if (_brandedUserInfoStyle && [TGPresentation brandedIOS6Style])
    {
        OGSettingsAppearance *rowAppearance = [OGTheme brandedTheme].profileAppearance.actionRowAppearance;
        OGSettingsCellLegacyLayout layout;
        OGSettingsCellGetLegacyLayout(rowAppearance, bounds, self.safeAreaInset, switchSize, OGSettingsCellAccessoryControl, CGSizeZero, 0.0f, rowAppearance.titleTrailingSpacing, &layout);
        _switchView.frame = layout.accessoryFrame;
        _titleLabel.frame = layout.titleFrame;
        if (_iconView.image != nil)
        {
            _iconView.frame = layout.iconFrame;
        }
        return;
    }

    CGFloat switchY = CGFloor((bounds.size.height - switchSize.height) / 2.0f);
    CGFloat classicInset = TGCollectionItemDescriptionHorizontalInset();
    CGFloat switchInset = [TGPresentation classicTelegramStyle] ? 18.0f : 20.0f;
    _switchView.frame = CGRectMake(bounds.size.width - switchSize.width - switchInset - self.safeAreaInset.right, switchY, switchSize.width, switchSize.height);
    CGFloat titleX = 15.0f + classicInset + self.safeAreaInset.left;
    CGFloat titleWidth = MAX(0.0f, CGRectGetMinX(_switchView.frame) - titleX - 8.0f);
    CGFloat wrappedHeight = TGCollectionItemTitleHeight(_titleLabel.text, titleWidth);
    if (_descriptionLabel != nil && !_descriptionLabel.hidden)
    {
        CGFloat descriptionHeight = TGCollectionItemDescriptionTextHeight(_descriptionLabel.text, titleWidth);
        CGFloat titleSpace = bounds.size.height - TGCollectionItemDescriptionTitleTop - TGCollectionItemDescriptionSpacing - descriptionHeight - TGCollectionItemDescriptionBottom;
        CGFloat titleHeight = MAX(TGCollectionItemDescriptionTitleHeight, MIN(wrappedHeight, titleSpace));
        _titleLabel.frame = CGRectMake(titleX, TGCollectionItemDescriptionTitleTop, titleWidth, titleHeight);
        _descriptionLabel.frame = CGRectMake(titleX, TGCollectionItemDescriptionTitleTop + titleHeight + TGCollectionItemDescriptionSpacing, titleWidth, descriptionHeight);
    }
    else
    {
        CGFloat titleSpace = bounds.size.height - TGCollectionItemDescriptionTitleTop - TGCollectionItemDescriptionBottom;
        CGFloat titleHeight = MAX(MAX(24.0f, ceilf(OGPlatformFontLineHeight(_titleLabel.font))), MIN(wrappedHeight, titleSpace));
        _titleLabel.frame = CGRectMake(titleX, CGFloor((bounds.size.height - titleHeight) / 2.0f), titleWidth, titleHeight);
    }
    [self layoutCounterWithTitleWidth:titleWidth];
}

@end

@implementation TGPermissionSwitchCollectionItemView

@end
