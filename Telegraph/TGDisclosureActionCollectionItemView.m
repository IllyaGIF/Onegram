#import "TGDisclosureActionCollectionItemView.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformInterfaceScale.h"

#import "TGSimpleImageView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGCollectionItemDescription.h"
#import "../OnegramUI/Lists/OGSettingsCell.h"
#import "../OnegramUI/Core/OGTheme.h"


@interface TGDisclosureActionCollectionItemView ()
{
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    TGSimpleImageView *_iconView;
    UIImage *_icon;
    TGSimpleImageView *_disclosureIndicator;
    
    UILabel *_badgeLabel;
    TGSimpleImageView *_badgeView;
    bool _hideArrow;
    bool _brandedProfileMusic;
    bool _brandedSettingsStyle;
    NSString *_brandedSettingsIconName;
}

@end

@implementation TGDisclosureActionCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textAlignment = NSTextAlignmentLeft;
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17);
        [self addSubview:_titleLabel];
        
        _disclosureIndicator = [[TGSimpleImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 8.0f, 14.0f)];
        [self addSubview:_disclosureIndicator];
    }
    return self;
}

- (void)setDisclosureImage:(UIImage *)image
{
    _disclosureIndicator.image = image;
    if (image != nil)
    {
        CGRect frame = _disclosureIndicator.frame;
        frame.size = image.size;
        _disclosureIndicator.frame = frame;
    }
    [self setNeedsLayout];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    bool classicThemeStyle = [TGPresentation classicThemeStyle];
    bool classicDarkStyle = classicThemeStyle && presentation.pallete.isDark;
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    _titleLabel.highlightedTextColor = telegramStyle ? [UIColor whiteColor] : nil;
    _subtitleLabel.highlightedTextColor = _titleLabel.highlightedTextColor;
    _titleLabel.textColor = classicThemeStyle && !classicDarkStyle && !telegramStyle ? UIColorRGB(0x111111) : presentation.pallete.collectionMenuTextColor;
    UIImage *disclosureImage = classicThemeStyle ? [TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator"] : presentation.images.collectionMenuDisclosureIcon;
    if ([TGPresentation brandedIOS6Style])
        disclosureImage = [OGSettingsCell legacyBrandedDisclosureImageWithTheme:[OGTheme brandedTheme]] ?: disclosureImage;
    else if (classicDarkStyle)
        disclosureImage = [TGPresentation classicIOS6ThemedImage:disclosureImage tintColor:presentation.pallete.collectionMenuAccessoryColor alpha:0.82f];
    [self setDisclosureImage:disclosureImage];
    _disclosureIndicator.highlightedImage = telegramStyle ? [TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator_Highlighted"] : nil;
    
    _badgeLabel.textColor = self.presentation.pallete.collectionMenuBadgeTextColor;
    _badgeView.image = self.presentation.images.collectionMenuBadgeImage;
    _subtitleLabel.textColor = presentation.pallete.collectionMenuVariantColor;

    if ([TGPresentation brandedIOS6Style] && _brandedSettingsStyle)
    {
        OGTheme *theme = [OGTheme brandedTheme];
        [OGSettingsCell applyLegacyBrandedTitleStyleWithTheme:theme titleLabel:_titleLabel];
        _iconView.image = _brandedSettingsIconName.length == 0 ? _icon : [TGPresentation brandedIOS6ResourceImage:_brandedSettingsIconName];
        if (_iconView.image != nil)
            [OGSettingsCell applyLegacyBrandedIconStyleWithTheme:theme iconView:_iconView];
        UIImage *brandedDisclosureImage = [OGSettingsCell legacyBrandedDisclosureImageWithTheme:theme];
        if (brandedDisclosureImage != nil)
            [self setDisclosureImage:brandedDisclosureImage];
        _disclosureIndicator.hidden = false;
    }
    else if ([TGPresentation brandedIOS6Style] && _brandedProfileMusic)
    {
        _titleLabel.font = TGSystemFontOfSize(15.0f);
        _titleLabel.textColor = UIColorRGB(0x111111);
        UIImage *brandedDisclosureImage = presentation.images.collectionMenuDisclosureIcon;
        if (brandedDisclosureImage != nil)
            [self setDisclosureImage:brandedDisclosureImage];
        _disclosureIndicator.hidden = false;
    }
    else
    {
        _titleLabel.font = TGCollectionItemTitleFont();
        _disclosureIndicator.hidden = _hideArrow;
    }
}

- (void)setTitle:(NSString *)title
{
    _titleLabel.text = title;
    
    [self setNeedsLayout];
    
    [_titleLabel setNeedsDisplay];
}

- (void)setSubtitle:(NSString *)subtitle
{
    if (subtitle.length != 0 && _subtitleLabel == nil)
    {
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.textAlignment = NSTextAlignmentLeft;
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGSystemFontOfSize(14.0f);
        _subtitleLabel.numberOfLines = [TGPresentation currentStyle] ? 0 : 1;
        _subtitleLabel.lineBreakMode = [TGPresentation currentStyle] ? NSLineBreakByWordWrapping : NSLineBreakByTruncatingTail;
        _subtitleLabel.textColor = self.presentation.pallete.collectionMenuVariantColor;
        [self addSubview:_subtitleLabel];
    }
    _subtitleLabel.text = subtitle;
    _subtitleLabel.hidden = subtitle.length == 0;
    [self setNeedsLayout];
}

- (void)setIcon:(UIImage *)icon
{
    _icon = icon;
    if (_iconView == nil && icon != nil)
    {
        _iconView = [[TGSimpleImageView alloc] initWithFrame:CGRectMake(15, (self.frame.size.height - 15) / 2, 29, 29)];
        _iconView.contentMode = UIViewContentModeCenter;
        [self addSubview:_iconView];
    }
    
    if (!([TGPresentation brandedIOS6Style] && _brandedSettingsStyle))
        _iconView.image = icon;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    self.separatorInset = (icon != nil) ? 59.0f : 15.0f;
#endif
    
    [self setNeedsLayout];
}

- (void)setBadge:(NSString *)badge {
    if (badge != nil) {
        if (_badgeLabel == nil) {
            _badgeLabel = [[UILabel alloc] init];
            _badgeLabel.font = TGSystemFontOfSize(14);
            _badgeLabel.backgroundColor = [UIColor clearColor];
            _badgeLabel.textColor = self.presentation.pallete.collectionMenuBadgeTextColor;
            [self addSubview:_badgeLabel];
            
            _badgeView = [[TGSimpleImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 20.0f, 20.0f)];
            _badgeView.image = self.presentation.images.collectionMenuBadgeImage;
            
            [self addSubview:_badgeView];
            [self addSubview:_badgeLabel];
        }
        _badgeLabel.text = badge;
        [_badgeLabel sizeToFit];
    } else {
        [_badgeView removeFromSuperview];
        _badgeView = nil;
        [_badgeLabel removeFromSuperview];
        _badgeLabel = nil;
    }
    
    [self setNeedsLayout];
}

- (void)setHideArrow:(bool)hideArrow
{
    _hideArrow = hideArrow;
    _disclosureIndicator.hidden = hideArrow && !([TGPresentation brandedIOS6Style] && _brandedProfileMusic);
}


- (void)setBrandedProfileMusic:(bool)brandedProfileMusic
{
    _brandedProfileMusic = brandedProfileMusic;
    [self setNeedsLayout];
}

- (void)setBrandedSettingsStyle:(bool)brandedSettingsStyle iconName:(NSString *)iconName
{
    _brandedSettingsStyle = brandedSettingsStyle;
    _brandedSettingsIconName = iconName;
    if (_iconView == nil && iconName.length != 0)
    {
        _iconView = [[TGSimpleImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];
    }
    if (self.presentation != nil)
        [self setPresentation:self.presentation];
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGRect bounds = self.bounds;
    bool centerMusic = _brandedProfileMusic && _hideArrow && [TGPresentation currentStyle];
    _titleLabel.textAlignment = centerMusic ? NSTextAlignmentCenter : NSTextAlignmentLeft;

    if ([TGPresentation brandedIOS6Style] && _brandedSettingsStyle)
    {
        _iconView.hidden = _iconView.image == nil;
        _disclosureIndicator.hidden = false;
        [OGSettingsCell applyLegacyBrandedStyleWithTheme:[OGTheme brandedTheme] titleLabel:_titleLabel iconView:_iconView disclosureView:_disclosureIndicator bounds:bounds safeAreaInsets:self.safeAreaInset];
        _badgeView.hidden = true;
        _badgeLabel.hidden = true;
        return;
    }

    if ([TGPresentation brandedIOS6Style] && _brandedProfileMusic)
    {
        _iconView.hidden = true;
        _titleLabel.font = TGSystemFontOfSize(15.0f);
        CGFloat titleHeight = MAX(22.0f, ceilf(OGPlatformFontLineHeight(_titleLabel.font)));
        _titleLabel.frame = CGRectMake(21.0f + self.safeAreaInset.left, CGFloor((bounds.size.height - titleHeight) / 2.0f), bounds.size.width - 66.0f - self.safeAreaInset.left - self.safeAreaInset.right, titleHeight);
        _disclosureIndicator.hidden = false;
        _disclosureIndicator.frame = CGRectMake(bounds.size.width - _disclosureIndicator.frame.size.width - 27.0f - self.safeAreaInset.right, CGFloor((bounds.size.height - _disclosureIndicator.frame.size.height) / 2.0f), _disclosureIndicator.frame.size.width, _disclosureIndicator.frame.size.height);
        _badgeView.hidden = true;
        _badgeLabel.hidden = true;
        return;
    }

    _iconView.hidden = false;
    _badgeView.hidden = false;
    _badgeLabel.hidden = false;
    CGFloat classicInset = TGCollectionItemDescriptionHorizontalInset();
    
    if (_iconView.image != nil)
    {
        CGSize iconSize = _iconView.image.size;
        CGFloat iconCenterX = 29.0f + classicInset + self.safeAreaInset.left;
        _iconView.frame = CGRectMake(CGFloor(iconCenterX - iconSize.width / 2.0f), CGFloor((bounds.size.height - iconSize.height) / 2.0f), iconSize.width, iconSize.height);
    }
    
    CGFloat startingX = (_iconView.image != nil) ? 59.0f : 15.0f;
    startingX += classicInset + self.safeAreaInset.left;
    CGFloat titleHeight = MAX(24.0f, ceilf(OGPlatformFontLineHeight(_titleLabel.font)));
    CGFloat trailingInset = centerMusic ? 15.0f : 40.0f;
    CGFloat textWidth = MAX(0.0f, bounds.size.width - startingX - trailingInset - classicInset - self.safeAreaInset.right);
    if (_subtitleLabel != nil && !_subtitleLabel.hidden)
    {
        CGFloat subtitleHeight = ceilf(OGPlatformFontLineHeight(_subtitleLabel.font));
        if ([TGPresentation currentStyle])
        {
            titleHeight = MAX(OGInterfaceMetric(24.0f), ceil(OGPlatformFontLineHeight(_titleLabel.font)));
            subtitleHeight = MIN(MAX(0.0f, bounds.size.height - titleHeight), ceil([_subtitleLabel sizeThatFits:CGSizeMake(MAX(1.0f, textWidth), CGFLOAT_MAX)].height));
        }
        CGFloat contentTop = CGFloor((bounds.size.height - titleHeight - subtitleHeight) / 2.0f);
        _titleLabel.frame = CGRectMake(startingX, contentTop, textWidth, titleHeight);
        _subtitleLabel.frame = CGRectMake(startingX, contentTop + titleHeight, textWidth, subtitleHeight);
    }
    else
        _titleLabel.frame = CGRectMake(startingX, CGFloor((bounds.size.height - titleHeight) / 2.0f), textWidth, titleHeight);
    _disclosureIndicator.frame = CGRectMake(bounds.size.width - _disclosureIndicator.frame.size.width - 15 - classicInset - self.safeAreaInset.right, CGFloor((bounds.size.height - _disclosureIndicator.frame.size.height) / 2), _disclosureIndicator.frame.size.width, _disclosureIndicator.frame.size.height);
    
    if (_badgeLabel != nil) {
        CGSize labelSize = _badgeLabel.frame.size;
        CGFloat badgeWidth = MAX(20.0f, labelSize.width + 12.0);
        _badgeView.frame = CGRectMake((_disclosureIndicator.hidden ? bounds.size.width - self.safeAreaInset.right : CGRectGetMinX(_disclosureIndicator.frame)) - 10.0 - badgeWidth, CGFloor((bounds.size.height - 20.0f) / 2.0f), badgeWidth, 20.0f);
        _badgeLabel.frame = CGRectMake(CGRectGetMinX(_badgeView.frame) + TGRetinaFloor((badgeWidth - labelSize.width) / 2.0f), CGRectGetMinY(_badgeView.frame) + 1.0f + TGScreenPixel, labelSize.width, labelSize.height);
    }
}

@end
