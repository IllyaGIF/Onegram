#import "TGMenuSheetButtonItemView.h"
#import "../../../OnegramPlatform/OGPlatformUIKit.h"

#import "LegacyComponentsInternal.h"
#import "TGFont.h"
#import "TGColor.h"
#import "TGImageUtils.h"

#import "TGModernButton.h"

#import "TGMenuSheetController.h"
#import "TGMenuSheetView.h"

#import "../../../OnegramUI/Material/OGMaterialRipple.h"

const CGFloat TGMenuSheetButtonItemViewHeight = 57.0f;
static const CGFloat TGMenuSheetButtonItemViewMaterialHeight = 52.0f;
static const CGFloat TGMenuSheetButtonItemViewMaterialInset = 24.0f;

@interface TGMenuSheetButtonItemView ()
{
    bool _dark;
    bool _material;
    bool _requiresDivider;
    UIView *_customDivider;
    
    TGMenuSheetPallete *_pallete;
}
@end

@implementation TGMenuSheetButtonItemView

- (instancetype)initWithTitle:(NSString *)title type:(TGMenuSheetButtonType)type action:(void (^)(void))action
{
    self = [super initWithType:(type == TGMenuSheetButtonTypeCancel) ? TGMenuSheetItemTypeFooter : TGMenuSheetItemTypeDefault];
    if (self != nil)
    {
        self.action = action;
        _buttonType = type;
        _material = TGMenuSheetUsesMaterialStyle();
        _requiresDivider = !_material;
        
        _button = [[TGModernButton alloc] init];
        _button.exclusiveTouch = true;
        _button.highlightBackgroundColor = UIColorRGB(0xebebeb);
        [self _updateForType:type];
        _button.titleLabel.adjustsFontSizeToFitWidth = true;
        OGPlatformSetLabelMinimumScaleFactor(_button.titleLabel, 0.7f);
        [_button setTitle:title forState:UIControlStateNormal];
        [_button addTarget:self action:@selector(buttonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_button];
        [self _updateMaterialAppearance];
        
        __weak TGMenuSheetButtonItemView *weakSelf = self;
        _button.highlitedChanged = ^(bool highlighted)
        {
            __strong TGMenuSheetButtonItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf.highlightUpdateBlock != nil)
                strongSelf.highlightUpdateBlock(highlighted);
        };
    }
    return self;
}

- (void)setDark
{
    _dark = true;
    if (_material)
    {
        _material = false;
        _requiresDivider = true;
        [self _updateMaterialAppearance];
    }
    _button.highlightBackgroundColor = nil;
    [self _updateForType:_buttonType];
    
    if (iosMajorVersion() >= 11)
        self.accessibilityIgnoresInvertColors = true;
}

- (void)setPallete:(TGMenuSheetPallete *)pallete
{
    _pallete = pallete;
    _button.highlightBackgroundColor = _material ? nil : pallete.selectionColor;
    [OGMaterialRippleView rippleViewInControl:_button].rippleColor = OGMaterialRippleColor(pallete.isDark);
    _customDivider.backgroundColor = _pallete.separatorColor;
    [self _updateForType:_buttonType];
}

- (void)buttonPressed
{
    if (self.action != nil)
        self.action();
}

- (void)buttonLongPressed:(UILongPressGestureRecognizer *)gestureRecognizer
{
    if (gestureRecognizer.state == UIGestureRecognizerStateBegan)
    {
        if (self.longPressAction != nil)
            self.longPressAction();
    }
}

- (void)setLongPressAction:(void (^)(void))longPressAction
{
    _longPressAction = [longPressAction copy];
    if (_longPressAction != nil)
    {
        UILongPressGestureRecognizer *gestureRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(buttonLongPressed:)];
        gestureRecognizer.minimumPressDuration = 0.4;
        [_button addGestureRecognizer:gestureRecognizer];
    }
}

- (NSString *)title
{
    return [_button titleForState:UIControlStateNormal];
}

- (void)setTitle:(NSString *)title
{
    [_button setTitle:title forState:UIControlStateNormal];
}

- (void)setButtonType:(TGMenuSheetButtonType)buttonType
{
    _buttonType = buttonType;
    [self _updateForType:buttonType];
}

- (void)_updateForType:(TGMenuSheetButtonType)type
{
    bool emphasized = type == TGMenuSheetButtonTypeCancel || type == TGMenuSheetButtonTypeSend;
    UIFont *palleteFont = emphasized ? _pallete.cancelButtonFont : _pallete.buttonFont;
    _button.titleLabel.font = palleteFont != nil ? palleteFont : (emphasized ? TGMediumSystemFontOfSize(20) : TGSystemFontOfSize(20));
    if (_material)
        _button.titleLabel.font = emphasized ? TGMediumSystemFontOfSize(17) : TGSystemFontOfSize(17);
    [_button setTitleShadowColor:_pallete.textShadowColor forState:UIControlStateNormal];
    _button.titleLabel.shadowOffset = _pallete.textShadowColor != nil ? _pallete.textShadowOffset : CGSizeZero;
    UIColor *accentColor = _dark ? UIColorRGB(0x4fbcff) : TGAccentColor();
    if (_pallete != nil)
        accentColor = _pallete.accentColor;
    UIColor *destructiveColor = TGDestructiveAccentColor();
    if (_pallete != nil)
        destructiveColor = _pallete.destructiveColor;
    UIColor *textColor = accentColor;
    if (_material && type == TGMenuSheetButtonTypeDefault)
        textColor = _pallete.textColor ?: [UIColor blackColor];
    [_button setTitleColor:(type == TGMenuSheetButtonTypeDestructive) ? destructiveColor : textColor];
}

- (void)_updateMaterialAppearance
{
    OGMaterialRippleView *rippleView = [OGMaterialRippleView rippleViewInControl:_button];
    if (_material)
    {
        _button.modernHighlight = false;
        _button.highlightBackgroundColor = nil;
        _button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        _button.contentEdgeInsets = UIEdgeInsetsMake(0.0f, TGMenuSheetButtonItemViewMaterialInset, 0.0f, TGMenuSheetButtonItemViewMaterialInset);
        if (rippleView == nil)
            rippleView = [OGMaterialRippleView attachToControl:_button];
        rippleView.rippleColor = OGMaterialRippleColor(_pallete.isDark);
        rippleView.hidden = false;
    }
    else
    {
        _button.modernHighlight = true;
        _button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
        _button.contentEdgeInsets = UIEdgeInsetsZero;
        rippleView.hidden = true;
    }
    [self _updateForType:_buttonType];
}

- (void)setCollapsed:(bool)collapsed animated:(bool)animated
{
    _collapsed = collapsed;
    [self _updateHeightAnimated:animated];
}

- (CGFloat)preferredHeightForWidth:(CGFloat)__unused width screenHeight:(CGFloat)__unused screenHeight
{
    _button.alpha = _collapsed ? 0.0f : 1.0f;
    return _collapsed ? 0.0f : (_material ? TGMenuSheetButtonItemViewMaterialHeight : TGMenuSheetButtonItemViewHeight);
}

- (void)setThickDivider:(bool)thickDivider
{
    if (thickDivider && _customDivider == nil)
    {
        _customDivider = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.bounds.size.width, TGScreenPixel)];
        _customDivider.backgroundColor = _pallete.separatorColor;
        [self addSubview:_customDivider];
    }
    else if (!thickDivider)
    {
        [_customDivider removeFromSuperview];
        _customDivider = nil;
    }
}

- (bool)requiresDivider
{
    return _requiresDivider;
}

- (void)setRequiresDivider:(bool)requiresDivider
{
    _requiresDivider = requiresDivider;
}

- (void)layoutSubviews
{
    _button.frame = self.bounds;
    _customDivider.frame = CGRectMake(0.0f, 0.0f, self.bounds.size.width, TGScreenPixel);
}

@end
