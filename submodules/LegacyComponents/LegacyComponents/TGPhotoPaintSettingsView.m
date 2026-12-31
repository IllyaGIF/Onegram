#import "TGPhotoPaintSettingsView.h"

#import "LegacyComponentsInternal.h"
#import "TGImageUtils.h"

#import "TGPhotoEditorInterfaceAssets.h"

#import "TGModernButton.h"
#import "TGPhotoPaintColorPicker.h"
#import "TGPhotoEditorTintSwatchView.h"

const CGFloat TGPhotoPaintSettingsPadPickerWidth = 360.0f;

@interface TGPhotoPaintSettingsView ()
{
    TGPhotoPaintColorPicker *_colorPicker;
    TGModernButton *_settingsButton;
    TGModernButton *_eyedropperButton;
    TGPhotoPaintSettingsViewIcon _icon;
    
    id<LegacyComponentsContext> _context;
}
@end

@implementation TGPhotoPaintSettingsView

@dynamic swatch;

- (instancetype)initWithContext:(id<LegacyComponentsContext>)context
{
    self = [super initWithFrame:CGRectZero];
    if (self)
    {
        _context = context;
        
        __weak TGPhotoPaintSettingsView *weakSelf = self;
        _colorPicker = [[TGPhotoPaintColorPicker alloc] init];
        _colorPicker.beganPicking = ^
        {
            __strong TGPhotoPaintSettingsView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf.beganColorPicking != nil)
                strongSelf.beganColorPicking();
        };
        _colorPicker.valueChanged = ^
        {
            __strong TGPhotoPaintSettingsView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf.changedColor != nil)
                strongSelf.changedColor(strongSelf, strongSelf->_colorPicker.swatch);
        };
        _colorPicker.finishedPicking = ^
        {
            __strong TGPhotoPaintSettingsView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf.finishedColorPicking != nil)
                strongSelf.finishedColorPicking(strongSelf, strongSelf->_colorPicker.swatch);
        };
        [self addSubview:_colorPicker];
        
        _icon = TGPhotoPaintSettingsViewIconBrush;
        
        _settingsButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0, 0, 44.0f, 44.0f)];
        _settingsButton.exclusiveTouch = true;
        [_settingsButton setImage:[self _imageForIcon:_icon highlighted:false] forState:UIControlStateNormal];
        [_settingsButton addTarget:self action:@selector(settingsButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_settingsButton];
        
        _eyedropperButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0, 0, 44.0f, 44.0f)];
        _eyedropperButton.exclusiveTouch = true;
        [_eyedropperButton setImage:[TGPhotoPaintSettingsView eyedropperIcon] forState:UIControlStateNormal];
        [_eyedropperButton addTarget:self action:@selector(eyedropperButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_eyedropperButton];
    }
    return self;
}

- (TGPaintSwatch *)swatch
{
    return _colorPicker.swatch;
}

- (void)setSwatch:(TGPaintSwatch *)swatch
{
    [_colorPicker setSwatch:swatch];
}

- (UIInterfaceOrientation)interfaceOrientation
{
    return _colorPicker.orientation;
}

- (void)setInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation
{
    _colorPicker.orientation = interfaceOrientation;
}

- (TGPaintSwatch *)swatchWithCustomColor:(UIColor *)color
{
    return [_colorPicker swatchWithCustomColor:color];
}

- (void)eyedropperButtonPressed
{
    if (self.eyedropperPressed != nil)
        self.eyedropperPressed();
}

+ (UIImage *)eyedropperIcon
{
    static dispatch_once_t onceToken;
    static UIImage *image;
    dispatch_once(&onceToken, ^
    {
        CGFloat side = 26.0f;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextTranslateCTM(context, side / 2.0f, side / 2.0f);
        CGContextRotateCTM(context, (CGFloat)M_PI_4);
        [[UIColor whiteColor] setFill];
        [[UIColor whiteColor] setStroke];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(-3.0f, -13.0f, 6.0f, 9.0f) cornerRadius:3.0f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(-5.5f, -5.0f, 11.0f, 3.0f) cornerRadius:1.5f] fill];
        UIBezierPath *tube = [UIBezierPath bezierPath];
        [tube moveToPoint:CGPointMake(-3.0f, -2.0f)];
        [tube addLineToPoint:CGPointMake(-3.0f, 7.0f)];
        [tube addLineToPoint:CGPointMake(0.0f, 12.0f)];
        [tube addLineToPoint:CGPointMake(3.0f, 7.0f)];
        [tube addLineToPoint:CGPointMake(3.0f, -2.0f)];
        tube.lineWidth = 1.5f;
        tube.lineJoinStyle = kCGLineJoinRound;
        [tube stroke];
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

- (void)settingsButtonPressed
{
    if (self.settingsPressed != nil)
        self.settingsPressed();
}

- (UIButton *)settingsButton
{
    return _settingsButton;
}

- (void)setIcon:(TGPhotoPaintSettingsViewIcon)icon animated:(bool)animated
{
    void (^changeBlock)(void) = ^
    {
        [_settingsButton setImage:[self _imageForIcon:icon highlighted:false] forState:UIControlStateNormal];
    };
    
    if (icon == _icon)
        return;
    
    _icon = icon;
    
    if (animated)
    {
        UIView *transitionView = [_settingsButton snapshotViewAfterScreenUpdates:false];
        transitionView.frame = _settingsButton.frame;
        [_settingsButton.superview addSubview:transitionView];
        
        changeBlock();
        _settingsButton.alpha = 0.0f;
        _settingsButton.transform = CGAffineTransformMakeScale(0.2f, 0.2);
        
        [UIView animateWithDuration:0.2 animations:^
        {
            transitionView.alpha = 0.0f;
            transitionView.transform = CGAffineTransformMakeScale(0.2f, 0.2f);
            
            _settingsButton.alpha = 1.0f;
            _settingsButton.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL finished)
        {
            [transitionView removeFromSuperview];
        }];
    }
    else
    {
        changeBlock();
    }
}

- (void)setHighlighted:(bool)__unused highlighted
{
    [_settingsButton setImage:[self _imageForIcon:_icon highlighted:false] forState:UIControlStateNormal];
}

- (UIImage *)_imageForIcon:(TGPhotoPaintSettingsViewIcon)icon highlighted:(bool)highlighted
{
    UIImage *iconImage = nil;
    switch (icon)
    {
        case TGPhotoPaintSettingsViewIconBrush:
            iconImage = TGComponentsImageNamed(@"PaintBrushIcon");
            break;
            
        case TGPhotoPaintSettingsViewIconText:
            iconImage = TGComponentsImageNamed(@"PaintTextSettingsIcon");
            break;
            
        case TGPhotoPaintSettingsViewIconMirror:
            iconImage = TGComponentsImageNamed(@"PaintMirrorIcon");
            break;
    }
    
    if (highlighted)
        iconImage = TGTintedImage(iconImage, [TGPhotoEditorInterfaceAssets accentColor]);
    
    return iconImage;
}

+ (NSArray *)colors
{
    static dispatch_once_t onceToken;
    static NSArray *colors;
    dispatch_once(&onceToken, ^
    {
        colors = @
        [
            UIColorRGB(0xfd2a69),
            UIColorRGB(0xfe921d),
            UIColorRGB(0xfec926),
            UIColorRGB(0x67d442),
            UIColorRGB(0x1dabf0),
            UIColorRGB(0xc273d7),
            UIColorRGB(0xffffff),
            UIColorRGB(0x282828)
        ];
    });
    return colors;
}

- (void)layoutSubviews
{
    if (self.frame.size.width > self.frame.size.height)
    {
        if ([_context currentSizeClass] == UIUserInterfaceSizeClassRegular)
        {
            _colorPicker.frame = CGRectMake(ceil((self.frame.size.width - TGPhotoPaintSettingsPadPickerWidth) / 2.0f), ceil((self.frame.size.height - 18.0f) / 2.0f), TGPhotoPaintSettingsPadPickerWidth, 18.0f);
            _settingsButton.frame = CGRectMake(CGRectGetMaxX(_colorPicker.frame) + 11.0f, floor((self.frame.size.height - _settingsButton.frame.size.height) / 2.0f) + 1.0f, _settingsButton.frame.size.width, _settingsButton.frame.size.height);
            _eyedropperButton.frame = CGRectMake(CGRectGetMinX(_colorPicker.frame) - 11.0f - _eyedropperButton.frame.size.width, _settingsButton.frame.origin.y, _eyedropperButton.frame.size.width, _eyedropperButton.frame.size.height);
        }
        else
        {
            _colorPicker.frame = CGRectMake(66.0f, ceil((self.frame.size.height - 18.0f) / 2.0f), self.frame.size.width - 66.0f * 2.0f, 18.0f);
            _settingsButton.frame = CGRectMake(self.frame.size.width - _settingsButton.frame.size.width - 10.0f, floor((self.frame.size.height - _settingsButton.frame.size.height) / 2.0f) + 1.0f, _settingsButton.frame.size.width, _settingsButton.frame.size.height);
            _eyedropperButton.frame = CGRectMake(10.0f, _settingsButton.frame.origin.y, _eyedropperButton.frame.size.width, _eyedropperButton.frame.size.height);
        }
    }
    else
    {
        _colorPicker.frame = CGRectMake(ceil((self.frame.size.width - 18.0f) / 2.0f), 66.0f, 18.0f, self.frame.size.height - 66.0f * 2.0f);
        _settingsButton.frame = CGRectMake(floor((self.frame.size.width - _settingsButton.frame.size.width) / 2.0f), 10.0f, _settingsButton.frame.size.width, _settingsButton.frame.size.height);
        _eyedropperButton.frame = CGRectMake(_settingsButton.frame.origin.x, self.frame.size.height - _eyedropperButton.frame.size.height - 10.0f, _eyedropperButton.frame.size.width, _eyedropperButton.frame.size.height);
    }
}

+ (UIImage *)landscapeLeftBackgroundImage
{
    static dispatch_once_t onceToken;
    static UIImage *image;
    dispatch_once(&onceToken, ^
    {
        image = [TGTintedImage(TGComponentsImageNamed(@"PaintPopupLandscapeLeftBackground"), UIColorRGB(0xf7f7f7)) resizableImageWithCapInsets:UIEdgeInsetsMake(32.0f, 32.0f, 32.0f, 32.0f)];
    });
    return image;
}

+ (UIImage *)landscapeRightBackgroundImage
{
    static dispatch_once_t onceToken;
    static UIImage *image;
    dispatch_once(&onceToken, ^
    {
        image = [TGTintedImage(TGComponentsImageNamed(@"PaintPopupLandscapeRightBackground"), UIColorRGB(0xf7f7f7)) resizableImageWithCapInsets:UIEdgeInsetsMake(32.0f, 32.0f, 32.0f, 32.0f)];
    });
    return image;
}

+ (UIImage *)portraitBackgroundImage
{
    static dispatch_once_t onceToken;
    static UIImage *image;
    dispatch_once(&onceToken, ^
    {
        image = [TGTintedImage(TGComponentsImageNamed(@"PaintPopupPortraitBackground"), UIColorRGB(0xf7f7f7)) resizableImageWithCapInsets:UIEdgeInsetsMake(32.0f, 32.0f, 32.0f, 32.0f)];
    });
    return image;
}

@end
