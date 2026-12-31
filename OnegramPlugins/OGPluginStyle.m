#import "OGPluginStyle.h"

#if OG_PLUGINS_AVAILABLE

#import <QuartzCore/QuartzCore.h>

#import "../OnegramUI/Current/OGCurrentGlassView.h"
#import "../Telegraph/TGActionSheet.h"
#import "../Telegraph/TGCollectionItemDescription.h"
#import "../Telegraph/TGCommentCollectionItem.h"
#import "../Telegraph/TGCurrentStyle.h"
#import "../Telegraph/TGCustomActionSheet.h"
#import "../Telegraph/TGCustomAlertView.h"
#import "../Telegraph/TGFlatControls.h"
#import "../Telegraph/TGPresentation.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"

static const CGFloat OGPluginStyleBlockInset = 16.0f;
static const CGFloat OGPluginStyleBlockCornerRadius = 26.0f;
static const CGFloat OGPluginStyleTextInset = 15.0f;
static const CGFloat OGPluginStyleFooterVerticalInset = 7.0f;
static const CGFloat OGPluginStyleAccessorySpacing = 8.0f;
static const CGFloat OGPluginStyleSubtitleVerticalInset = 10.0f;
static const CGFloat OGPluginStyleSubtitleRowHeight = 60.0f;
static const CGFloat OGPluginStyleNoticeHorizontalInset = 16.0f;
static const CGFloat OGPluginStyleNoticeVerticalInset = 12.0f;
static const NSInteger OGPluginStyleNoSelection = -1;
static const CGFloat OGPluginStyleFocusHighlightAlpha = 0.2f;

static TGPresentationPallete *OGPluginStylePallete(void)
{
    return TGPresentation.current.pallete;
}

static NSAttributedString *OGPluginStyleFooterText(NSString *text)
{
    return [TGCommentCollectionItem attributedStringFromText:text allowFormatting:false paragraphSpacing:0.0f];
}

static bool OGPluginStyleGroupsSettings(void)
{
    return [TGPresentation currentStyle] || [TGPresentation materialStyle];
}

static OGCurrentGlassView *OGPluginStyleInstallGlass(UIView *view, CGFloat cornerRadius)
{
    OGCurrentGlassView *glassView = [[OGCurrentGlassView alloc] initWithFrame:view.bounds];
    glassView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    glassView.userInteractionEnabled = NO;
    [TGCurrentStyle configureGlassView:glassView dark:OGPluginStylePallete().isDark];
    glassView.cornerRadius = cornerRadius;
    [view insertSubview:glassView atIndex:0];
    return glassView;
}

@interface OGPluginSettingsSurface : UIView

@property (nonatomic, strong) UIView *fillView;
@property (nonatomic, assign) BOOL roundsTop;
@property (nonatomic, assign) BOOL roundsBottom;

@end

@implementation OGPluginSettingsSurface

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
        _fillView = [[UIView alloc] initWithFrame:self.bounds];
        [self addSubview:_fillView];
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = _roundsTop || _roundsBottom ? MIN(OGPluginStyleBlockCornerRadius, bounds.size.height / 2.0f) : 0.0f;
    CGFloat top = _roundsTop ? 0.0f : radius;
    CGFloat bottom = _roundsBottom ? 0.0f : radius;
    _fillView.layer.cornerRadius = radius;
    _fillView.frame = CGRectMake(0.0f, -top, bounds.size.width, bounds.size.height + top + bottom);
}

@end

@interface OGPluginSettingsCell ()
{
    OGPluginSettingsSurface *_surface;
    OGPluginSettingsSurface *_selectedSurface;
    UIView *_separator;
    UILabel *_valueLabel;
}

@end

@implementation OGPluginSettingsCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil)
    {
        _surface = [[OGPluginSettingsSurface alloc] initWithFrame:self.bounds];
        _selectedSurface = [[OGPluginSettingsSurface alloc] initWithFrame:self.bounds];
        self.backgroundView = _surface;
        self.selectedBackgroundView = _selectedSurface;
        _separator = [[UIView alloc] initWithFrame:CGRectZero];
        _separator.userInteractionEnabled = NO;
        [self addSubview:_separator];
        self.textLabel.backgroundColor = [UIColor clearColor];
        self.detailTextLabel.backgroundColor = [UIColor clearColor];
    }
    return self;
}

+ (CGFloat)footerHeightForText:(NSString *)text width:(CGFloat)width
{
    CGSize size = [OGPluginStyleFooterText(text) boundingRectWithSize:CGSizeMake(MAX(0.0f, width - OGPluginStyleTextInset * 2.0f), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin context:NULL].size;
    return CGCeil(size.height) + OGPluginStyleFooterVerticalInset * 2.0f;
}

+ (CGFloat)heightForTitle:(NSString *)title subtitle:(NSString *)subtitle iconName:(NSString *)iconName accessoryWidth:(CGFloat)accessoryWidth width:(CGFloat)width
{
    CGFloat textWidth = width - OGPluginStyleTextInset * 2.0f;
    if (iconName.length != 0)
    {
        UIImage *icon = [UIImage imageNamed:iconName];
        if (icon != nil)
            textWidth -= icon.size.width + OGPluginStyleTextInset;
    }
    if (accessoryWidth > FLT_EPSILON)
        textWidth -= accessoryWidth + OGPluginStyleAccessorySpacing;
    CGFloat height = TGCollectionItemTitleHeight(title, 0.0f) + TGCollectionItemDescriptionTextHeight(subtitle, textWidth) + OGPluginStyleSubtitleVerticalInset * 2.0f;
    return MAX(OGPluginStyleSubtitleRowHeight, height);
}

+ (CGFloat)switchWidth
{
    return TGSwitchControlWidth();
}

+ (CGFloat)disclosureWidth
{
    return TGPresentation.current.images.collectionMenuDisclosureIcon.size.width;
}

- (CGFloat)blockInset
{
    return !_inSheet && OGPluginStyleGroupsSettings() ? OGPluginStyleBlockInset : 0.0f;
}

- (void)applyStyle
{
    TGPresentationPallete *pallete = OGPluginStylePallete();
    self.backgroundColor = [UIColor clearColor];
    bool grouped = [self blockInset] > FLT_EPSILON;
    _surface.fillView.backgroundColor = _inSheet || _sectionHeader || _sectionFooter ? [UIColor clearColor] : pallete.collectionMenuCellBackgroundColor;
    _selectedSurface.fillView.backgroundColor = _inSheet ? pallete.menuSelectionColor : pallete.collectionMenuCellSelectionColor;
    for (OGPluginSettingsSurface *surface in @[_surface, _selectedSurface])
    {
        surface.roundsTop = grouped && _firstInBlock;
        surface.roundsBottom = grouped && _lastInBlock;
        [surface setNeedsLayout];
    }
    _separator.backgroundColor = _inSheet ? pallete.menuSeparatorColor : pallete.collectionMenuSeparatorColor;
    _separator.hidden = _sectionHeader || _sectionFooter || _lastInBlock;

    UIColor *textColor = _inSheet ? pallete.menuTextColor : pallete.collectionMenuTextColor;
    UIColor *secondaryColor = _inSheet ? pallete.menuSecondaryTextColor : pallete.collectionMenuVariantColor;
    if (_sectionFooter)
    {
        self.textLabel.numberOfLines = 0;
        self.textLabel.attributedText = OGPluginStyleFooterText(self.textLabel.text);
        self.textLabel.textColor = _inSheet ? secondaryColor : pallete.collectionMenuCommentColor;
    }
    else if (_sectionHeader)
    {
        bool material = [TGPresentation materialStyle];
        self.textLabel.font = material ? TGMediumSystemFontOfSize(14.0f) : TGSystemFontOfSize(14.0f);
        self.textLabel.textColor = material ? pallete.accentColor : (_inSheet ? secondaryColor : pallete.collectionMenuCommentColor);
        self.textLabel.numberOfLines = 2;
    }
    else
    {
        self.textLabel.font = TGCollectionItemTitleFont();
        if (_dimmed)
            self.textLabel.textColor = secondaryColor;
        else if (_destructive)
            self.textLabel.textColor = _inSheet ? pallete.menuDestructiveColor : pallete.collectionMenuDestructiveColor;
        else if (_accented)
            self.textLabel.textColor = _inSheet ? pallete.menuAccentColor : pallete.collectionMenuAccentColor;
        else
            self.textLabel.textColor = textColor;
    }
    self.detailTextLabel.font = TGCollectionItemDescriptionFont();
    self.detailTextLabel.numberOfLines = 0;
    self.detailTextLabel.textColor = secondaryColor;
    _valueLabel.font = TGSystemFontOfSize(17.0f);
    _valueLabel.textColor = secondaryColor;
    [self setNeedsLayout];
}

- (void)showValue:(NSString *)value
{
    if (_valueLabel == nil)
    {
        _valueLabel = [[UILabel alloc] init];
        _valueLabel.backgroundColor = [UIColor clearColor];
        _valueLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_valueLabel];
    }
    _valueLabel.text = value;
    [self applyStyle];
}

- (void)showDisclosure
{
    self.accessoryView = [[UIImageView alloc] initWithImage:TGPresentation.current.images.collectionMenuDisclosureIcon];
}

- (void)showCheckmark:(BOOL)checked
{
    self.accessoryView = checked ? [[UIImageView alloc] initWithImage:TGPresentation.current.images.collectionMenuCheckImage] : nil;
}

- (void)playFocusHighlight
{
    OGPluginSettingsSurface *highlight = [[OGPluginSettingsSurface alloc] initWithFrame:_surface.frame];
    highlight.fillView.backgroundColor = OGPluginStylePallete().collectionMenuAccentColor;
    highlight.roundsTop = _surface.roundsTop;
    highlight.roundsBottom = _surface.roundsBottom;
    highlight.alpha = 0.0f;
    [self addSubview:highlight];
    [UIView animateWithDuration:0.25 animations:^
    {
        highlight.alpha = OGPluginStyleFocusHighlightAlpha;
    } completion:^(__unused BOOL finished)
    {
        [UIView animateWithDuration:0.6 delay:0.7 options:UIViewAnimationOptionAllowUserInteraction animations:^
        {
            highlight.alpha = 0.0f;
        } completion:^(__unused BOOL completed)
        {
            [highlight removeFromSuperview];
        }];
    }];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect block = CGRectInset(self.bounds, [self blockInset], 0.0f);
    _surface.frame = block;
    _selectedSurface.frame = block;

    CGFloat contentRight = CGRectGetMaxX(block);
    if (self.accessoryView != nil)
    {
        CGRect accessoryFrame = self.accessoryView.frame;
        accessoryFrame.origin.x = CGRectGetMaxX(block) - OGPluginStyleTextInset - accessoryFrame.size.width;
        accessoryFrame.origin.y = CGFloor((block.size.height - accessoryFrame.size.height) / 2.0f);
        self.accessoryView.frame = accessoryFrame;
        contentRight = accessoryFrame.origin.x - OGPluginStyleAccessorySpacing;
    }
    self.contentView.frame = CGRectMake(block.origin.x, 0.0f, MAX(0.0f, contentRight - block.origin.x), block.size.height);

    CGFloat textLeft = OGPluginStyleTextInset;
    if (self.imageView.image != nil)
    {
        CGRect imageFrame = self.imageView.frame;
        imageFrame.origin.x = OGPluginStyleTextInset;
        self.imageView.frame = imageFrame;
        textLeft = CGRectGetMaxX(imageFrame) + OGPluginStyleTextInset;
    }
    CGFloat textWidth = MAX(0.0f, self.contentView.bounds.size.width - textLeft - (self.accessoryView == nil ? OGPluginStyleTextInset : 0.0f));
    for (UILabel *label in @[self.textLabel, self.detailTextLabel])
    {
        CGRect labelFrame = label.frame;
        labelFrame.origin.x = textLeft;
        labelFrame.size.width = textWidth;
        label.frame = labelFrame;
    }
    if (_sectionFooter)
    {
        self.textLabel.frame = CGRectMake(textLeft, OGPluginStyleFooterVerticalInset, textWidth, MAX(0.0f, block.size.height - OGPluginStyleFooterVerticalInset * 2.0f));
    }
    else if (_sectionHeader)
    {
        CGFloat labelHeight = MIN(block.size.height, CGCeil([self.textLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height));
        self.textLabel.frame = CGRectMake(textLeft, MAX(0.0f, block.size.height - labelHeight - 7.0f), textWidth, labelHeight);
    }
    else if (self.detailTextLabel.text.length != 0)
    {
        CGFloat titleHeight = CGCeil([self.textLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
        CGFloat detailHeight = MIN(MAX(0.0f, block.size.height - titleHeight - 4.0f), CGCeil([self.detailTextLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height));
        CGFloat top = CGFloor((block.size.height - titleHeight - detailHeight) / 2.0f);
        self.textLabel.frame = CGRectMake(textLeft, top, textWidth, titleHeight);
        self.detailTextLabel.frame = CGRectMake(textLeft, top + titleHeight, textWidth, detailHeight);
    }
    if (_valueLabel.text.length != 0)
    {
        CGRect titleFrame = self.textLabel.frame;
        CGFloat titleWidth = TGCollectionItemVariantTitleWidth(self.textLabel.text, _valueLabel.text, textWidth);
        _valueLabel.frame = CGRectMake(textLeft + titleWidth + OGPluginStyleAccessorySpacing, titleFrame.origin.y, MAX(0.0f, textWidth - titleWidth - OGPluginStyleAccessorySpacing), titleFrame.size.height);
        titleFrame.size.width = titleWidth;
        self.textLabel.frame = titleFrame;
    }

    CGFloat separatorHeight = TGSeparatorHeight();
    CGFloat separatorRightInset = [self blockInset];
    _separator.frame = CGRectMake(block.origin.x + textLeft, block.size.height - separatorHeight, MAX(0.0f, block.size.width - textLeft - separatorRightInset), separatorHeight);
}

@end

@implementation OGPluginStyle

+ (CGFloat)alertCornerRadius
{
    return OGPluginStyleGroupsSettings() ? 28.0f : 12.0f;
}

+ (CGFloat)sheetCornerRadius
{
    if ([TGPresentation currentStyle])
        return 26.0f;
    return [TGPresentation materialStyle] ? 28.0f : 14.5f;
}

+ (CGFloat)noticeCornerRadius
{
    if ([TGPresentation currentStyle])
        return 22.0f;
    return [TGPresentation materialStyle] ? 4.0f : 12.0f;
}

+ (CGFloat)settingsContentWidthForWidth:(CGFloat)width
{
    return OGPluginStyleGroupsSettings() ? MAX(0.0f, width - OGPluginStyleBlockInset * 2.0f) : width;
}

+ (UIView *)installSheetSurfaceInView:(UIView *)view backgroundColor:(UIColor *)backgroundColor
{
    CGFloat radius = [self sheetCornerRadius];
    view.layer.cornerRadius = radius;
    view.layer.masksToBounds = YES;
    if (backgroundColor != nil)
    {
        view.backgroundColor = backgroundColor;
        return nil;
    }
    if ([TGPresentation currentStyle])
    {
        view.backgroundColor = [UIColor clearColor];
        return OGPluginStyleInstallGlass(view, radius);
    }
    view.backgroundColor = OGPluginStylePallete().menuBackgroundColor;
    return nil;
}

+ (UIView *)noticeViewWithText:(NSString *)text maximumWidth:(CGFloat)maximumWidth
{
    TGPresentationPallete *pallete = OGPluginStylePallete();
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.font = TGSystemFontOfSize(15.0f);
    label.backgroundColor = [UIColor clearColor];
    CGSize textSize = [label sizeThatFits:CGSizeMake(maximumWidth - OGPluginStyleNoticeHorizontalInset * 2.0f, CGFLOAT_MAX)];
    CGSize size = CGSizeMake(CGCeil(textSize.width) + OGPluginStyleNoticeHorizontalInset * 2.0f, CGCeil(textSize.height) + OGPluginStyleNoticeVerticalInset * 2.0f);

    UIView *notice = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    CGFloat radius = MIN([self noticeCornerRadius], size.height / 2.0f);
    notice.userInteractionEnabled = NO;
    notice.layer.cornerRadius = radius;
    notice.layer.masksToBounds = YES;
    if ([TGPresentation currentStyle])
    {
        notice.backgroundColor = [UIColor clearColor];
        OGPluginStyleInstallGlass(notice, radius);
        label.textColor = pallete.menuTextColor;
    }
    else if ([TGPresentation materialStyle])
    {
        notice.backgroundColor = pallete.isDark ? UIColorRGB(0xe6e0e9) : UIColorRGB(0x322f35);
        label.textColor = pallete.isDark ? UIColorRGB(0x322f35) : UIColorRGB(0xf5eff7);
    }
    else
    {
        notice.backgroundColor = UIColorRGBA(0x000000, 0.8f);
        label.textColor = [UIColor whiteColor];
    }
    label.frame = CGRectInset(notice.bounds, OGPluginStyleNoticeHorizontalInset, OGPluginStyleNoticeVerticalInset);
    [notice addSubview:label];
    return notice;
}

+ (void)applyActionStyleToButton:(UIButton *)button
{
    TGPresentationPallete *pallete = OGPluginStylePallete();
    UIColor *titleColor = pallete.accentContrastColor ?: [UIColor whiteColor];
    button.backgroundColor = pallete.accentColor;
    [button setTitleColor:titleColor forState:UIControlStateNormal];
    [button setTitleColor:[titleColor colorWithAlphaComponent:0.6f] forState:UIControlStateHighlighted];
}

+ (UIControl *)switchControlWithValue:(BOOL)value enabled:(BOOL)enabled
{
    TGPresentationPallete *pallete = OGPluginStylePallete();
    UIControl<TGSwitchControl> *control = TGSwitchControlCreate();
    [control setSwitchOnColor:pallete.collectionMenuSwitchColor offColor:pallete.collectionMenuSwitchColor != nil ? pallete.collectionMenuAccessoryColor : nil];
    [control setOn:value animated:NO];
    control.enabled = enabled;
    return control;
}

+ (void)applyStyleToSlider:(UISlider *)slider
{
    TGPresentationPallete *pallete = OGPluginStylePallete();
    if (TGFlatControlsEnabled())
        TGFlatControlsApplySliderStyle(slider, pallete.collectionMenuAccentColor, pallete.collectionMenuSeparatorColor);
    else if ([slider respondsToSelector:@selector(setMinimumTrackTintColor:)])
        slider.minimumTrackTintColor = pallete.collectionMenuAccentColor;
}

+ (void)highlightRow:(NSInteger)row inSettingsTable:(UITableView *)tableView
{
    if (row < 0 || row >= [tableView numberOfRowsInSection:0])
        return;
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:row inSection:0];
    [tableView scrollToRowAtIndexPath:indexPath atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    [tableView layoutIfNeeded];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if ([cell isKindOfClass:[OGPluginSettingsCell class]])
        [(OGPluginSettingsCell *)cell playFocusHighlight];
}

+ (void)applyStyleToSettingsTable:(UITableView *)tableView sheet:(BOOL)sheet
{
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    tableView.backgroundView = nil;
    tableView.backgroundColor = sheet ? [UIColor clearColor] : OGPluginStylePallete().collectionMenuBackgroundColor;
}

+ (id)presentAlertWithTitle:(NSString *)title message:(NSString *)message buttons:(NSArray *)buttons fromView:(UIView *)view selection:(void (^)(int32_t))selection
{
    NSUInteger count = buttons.count;
    if (count == 0)
        return nil;
    if (count > 3)
    {
        NSString *sheetTitle = title.length != 0 && message.length != 0 ? [NSString stringWithFormat:@"%@\n%@", title, message] : (title.length != 0 ? title : message);
        return [self presentSheetWithTitle:sheetTitle buttons:buttons fromView:view selection:selection];
    }
    __block bool dismissedOutside = false;
    TGCustomAlertView *alertView = [TGCustomAlertView presentAlertWithTitle:title message:message cancelButtonTitle:buttons[count - 1] okButtonTitle:count > 1 ? buttons[0] : nil completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            selection(0);
        else
            selection(dismissedOutside ? (int32_t)OGPluginStyleNoSelection : (int32_t)count - 1);
    }];
    alertView.shouldDismissOnDimTap = ^bool
    {
        dismissedOutside = true;
        return true;
    };
    if (count == 3)
    {
        [alertView setMiddleButtonTitle:buttons[1] destructive:false action:^
        {
            selection(1);
        }];
    }
    return alertView;
}

+ (id)presentSheetWithTitle:(NSString *)title buttons:(NSArray *)buttons fromView:(UIView *)view selection:(void (^)(int32_t))selection
{
    if (view == nil)
        return nil;
    static NSString *const cancelAction = @"cancel";
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [buttons enumerateObjectsUsingBlock:^(NSString *buttonTitle, NSUInteger index, __unused BOOL *stop)
    {
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:buttonTitle action:[NSString stringWithFormat:@"%lu", (unsigned long)index]]];
    }];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:cancelAction type:TGActionSheetActionTypeCancel]];
    __block bool selected = false;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if (selected)
            return;
        selected = true;
        selection([action isEqualToString:cancelAction] ? (int32_t)OGPluginStyleNoSelection : (int32_t)[action intValue]);
    } target:[UIApplication sharedApplication]];
    void (^didDismiss)(bool) = sheet.controller.didDismiss;
    sheet.controller.didDismiss = ^(bool manual)
    {
        if (didDismiss != nil)
            didDismiss(manual);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            if (selected)
                return;
            selected = true;
            selection((int32_t)OGPluginStyleNoSelection);
        });
    };
    CGRect sourceRect = CGRectMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds), 1.0f, 1.0f);
    [sheet showFromRect:sourceRect inView:view animated:true];
    return sheet.controller;
}

+ (id)presentInputWithTitle:(NSString *)title text:(NSString *)text completion:(void (^)(NSString *))completion
{
    UITextField *textField = [[UITextField alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 230.0f, 36.0f)];
    textField.borderStyle = UITextBorderStyleRoundedRect;
    textField.text = text;
    TGCustomAlertView *alertView = [TGCustomAlertView presentAlertWithTitle:title customView:textField cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
    {
        completion(okButtonPressed ? (textField.text ?: @"") : nil);
    } disableKeyboardWorkaround:true];
    alertView.followsKeyboard = true;
    [textField becomeFirstResponder];
    return alertView;
}

+ (id)presentProgressWithTitle:(NSString *)title message:(NSString *)message cancelTitle:(NSString *)cancelTitle cancelled:(void (^)(void))cancelled
{
    UIActivityIndicatorView *indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:OGPluginStylePallete().isDark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
    [indicator startAnimating];
    TGCallAlertView *alertView = [TGCallAlertView _presentAlert:[TGCustomAlertView class] withTitle:title message:message.length != 0 ? message : @" " customView:indicator cancelButtonTitle:cancelTitle doneButtonTitle:nil completionBlock:^(__unused bool done)
    {
        if (cancelled != nil)
            cancelled();
    }];
    alertView.noActionOnDimTap = true;
    alertView.shouldDismissOnDimTap = ^bool
    {
        return false;
    };
    return alertView;
}

+ (void)dismissPresented:(id)presented
{
    if ([presented isKindOfClass:[TGCallAlertView class]])
        [(TGCallAlertView *)presented dismiss:false fromDim:true animated:true];
    else if ([presented isKindOfClass:[TGMenuSheetController class]])
        [(TGMenuSheetController *)presented dismissAnimated:true];
}

@end

#endif
