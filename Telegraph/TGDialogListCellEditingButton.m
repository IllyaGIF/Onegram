#import "TGDialogListCellEditingButton.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <Lottie.h>
#import <QuartzCore/QuartzCore.h>

#import "TGPresentation.h"

static const CGFloat TGDialogListEditingCurrentShapeSide = 50.0f;
static const CGFloat TGDialogListEditingCurrentCompactShapeHeight = 32.0f;
static const CGFloat TGDialogListEditingCurrentTitleSpacing = 4.0f;
static const CGFloat TGDialogListEditingCurrentExpandedIconInset = 20.0f;
static const CGFloat TGDialogListEditingCurrentCompactExpandedPadding = 8.0f;
static const CGFloat TGDialogListEditingCurrentMinimumScale = 0.3f;
static const CGFloat TGDialogListEditingLabelInset = 2.0f;

@interface TGDialogListCellEditingButton () {
    UIView *_pillView;
    UIColor *_fillColor;
    UILabel *_labelView;
    UIImageView *_iconView;
    NSString *_animationName;
    
    LOTAnimationView *_animationView;
    LOTColorValueCallback *_colorCallback;
    
    bool _triggered;
}

@end

@implementation TGDialogListCellEditingButton

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _labelView = [[UILabel alloc] init];
        _labelView.backgroundColor = nil;
        _labelView.opaque = false;
        _labelView.textAlignment = UITextAlignmentCenter;
        _labelView.adjustsFontSizeToFitWidth = true;
        _labelView.minimumFontSize = 8.0f;
        _labelView.textColor = [UIColor whiteColor];
        
        static UIFont *font;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            font = TGMediumSystemFontOfSize(13.0f);
        });
        
        _labelView.font = font;
        [self addSubview:_labelView];
        
        _iconView = [[UIImageView alloc] init];
        [self addSubview:_iconView];
    }
    return self;
}

- (void)setLabelOnly:(bool)labelOnly {
    _labelOnly = labelOnly;
    [self updateLabelFont];
}

- (void)setSmallLabel:(bool)smallLabel {
    _smallLabel = smallLabel;
    [self updateLabelFont];
}

- (void)setCurrentStyle:(bool)currentStyle {
    if (_currentStyle == currentStyle)
        return;
    _currentStyle = currentStyle;
    if (_currentStyle && _pillView == nil) {
        _pillView = [[UIView alloc] init];
        _pillView.userInteractionEnabled = false;
        [self insertSubview:_pillView atIndex:0];
    }
    _pillView.hidden = !_currentStyle;
    [super setBackgroundColor:_currentStyle ? [UIColor clearColor] : _fillColor];
    _pillView.backgroundColor = _fillColor;
    if (!_currentStyle)
        self.layer.sublayerTransform = CATransform3DIdentity;
    [self updateLabelFont];
    [self setNeedsLayout];
}

- (void)setRevealProgress:(CGFloat)revealProgress {
    _revealProgress = MAX(0.0f, MIN(1.0f, revealProgress));
    if (!_currentStyle)
        return;
    CGFloat scale = TGDialogListEditingCurrentMinimumScale + (1.0f - TGDialogListEditingCurrentMinimumScale) * _revealProgress;
    self.layer.sublayerTransform = CATransform3DMakeScale(MAX(0.0001f, scale), MAX(0.0001f, scale), 1.0f);
}

- (void)setCurrentCaptionColor:(UIColor *)currentCaptionColor {
    _currentCaptionColor = currentCaptionColor;
    [self updateLabelFont];
}

- (void)setCurrentForegroundColor:(UIColor *)currentForegroundColor {
    _currentForegroundColor = currentForegroundColor;
    [self updateLabelFont];
}

- (bool)currentCompact {
    return _labelOnly || self.bounds.size.height < TGDialogListEditingCurrentShapeSide + TGDialogListEditingCurrentTitleSpacing + CGCeil(OGPlatformFontLineHeight(TGSystemFontOfSize(11.0f)));
}

- (void)applyCurrentLabelStyle:(bool)compact {
    UIFont *font = TGSystemFontOfSize(compact ? 13.0f : 11.0f);
    UIColor *color = compact ? _currentForegroundColor : _currentCaptionColor;
    _labelView.textColor = color != nil ? color : [UIColor whiteColor];
    _labelView.shadowColor = nil;
    if (![_labelView.font isEqual:font]) {
        _labelView.font = font;
        [_labelView sizeToFit];
    }
}

- (void)updateLabelFont {
    if (_currentStyle) {
        [self applyCurrentLabelStyle:[self currentCompact]];
    } else {
        _labelView.font = TGMediumSystemFontOfSize(_smallLabel ? 14.0f : (_labelOnly ? 18.0f : 13.0f));
        _labelView.textColor = [UIColor whiteColor];
    }
    [_labelView sizeToFit];
    [self setNeedsLayout];
}

- (void)setTitle:(NSString *)title animationName:(NSString *)animationName fallbackImage:(UIImage *)image {
    if (![_animationName isEqualToString:animationName]) {
        [_animationView removeFromSuperview];
        _animationView = nil;
    }
    [_animationView stop];
    _animationView.hidden = true;
    _iconView.image = image;
    _iconView.hidden = _labelOnly;
    [self og_compat_restLabel];
    _labelView.text = title;
    self.accessibilityLabel = title;
    [_labelView sizeToFit];
    
    _animationName = animationName;
    
    [self setNeedsLayout];
}

- (LOTAnimationView *)animationView
{
    if (_animationName.length == 0)
        return nil;

    LOTAnimationView *animationView = [LOTAnimationView animationNamed:_animationName];
    LOTComposition *model = animationView.sceneModel;
    if (model == nil || model.compBounds.size.width <= 0.0f || model.compBounds.size.height <= 0.0f || model.endFrame.doubleValue <= model.startFrame.doubleValue || model.framerate.doubleValue <= 0.0f)
        return nil;

    animationView.transform = CGAffineTransformMakeScale(0.3333f, 0.3333f);
    animationView.userInteractionEnabled = false;
    return animationView;
}

- (void)playAnimation {
    if (_labelOnly)
        return;
    
    if (_animationName.length == 0)
        return;
    
    if (_animationView == nil) {
        _animationView = [self animationView];
        if (_animationView == nil) {
            [self og_compat_restLabel];
            _iconView.hidden = _labelOnly;
            return;
        }
        [self addSubview:_animationView];
        [self setNeedsLayout];
        [self layoutIfNeeded];
    }
    
    _iconView.hidden = true;
    if (_animationView.isAnimationPlaying)
        return;
    _animationView.hidden = false;
    
    _labelView.transform = CGAffineTransformMakeScale(0.4f, 0.4f);
    [UIView animateWithDuration:0.2 animations:^
    {
        _labelView.transform = CGAffineTransformIdentity;
        _labelView.alpha = 1.0f;
    }];
    
    [self fixAnimation];
    if (_currentStyle && [_animationName isEqualToString:@"anim_delete"])
    {
        [_animationView playFromFrame:@0 toFrame:@25 withCompletion:nil];
        return;
    }
    
    __weak TGDialogListCellEditingButton *weakSelf = self;
    __weak LOTAnimationView *currentAnimationView = _animationView;
    [_animationView playWithCompletion:^(BOOL finished) {
        __strong TGDialogListCellEditingButton *strongSelf = weakSelf;
        if (finished && strongSelf != nil && strongSelf->_animationView == currentAnimationView) {
            strongSelf->_animationView.hidden = true;
            strongSelf->_iconView.hidden = strongSelf->_labelOnly;
        }
    }];
}

- (void)resetAnimation {
    if (_triggered)
    {
        _triggered = false;
        [self setNeedsLayout];
    }
    
    [_animationView stop];
    _animationView.hidden = true;
    [self og_compat_restLabel];
    _iconView.hidden = _labelOnly;
}

- (void)og_compat_restLabel {
    _labelView.alpha = 1.0f;
    _labelView.transform = CGAffineTransformIdentity;
}

- (void)skipAnimation {
    [_animationView stop];
    _animationView.hidden = true;
    [self og_compat_restLabel];
    _iconView.hidden = _labelOnly;
}

- (void)fixAnimation {
    if ([_animationName rangeOfString:@"unpin"].location != NSNotFound || [_animationName rangeOfString:@"mute"].location != NSNotFound || [_animationName rangeOfString:@"ungroup"].location != NSNotFound) {
        NSString *key = @"un Outlines.Group 1.Stroke 1";
        _colorCallback = [LOTColorValueCallback withCGColor:_fillColor.CGColor];
        [_animationView setValueDelegate:_colorCallback forKeypath:[LOTKeypath keypathWithString:[key stringByAppendingString:@".Color"]]];
    }
    else if ([_animationName rangeOfString:@"unread"].location != NSNotFound) {
        NSString *key = @"Oval.Oval.Stroke 1";
        _colorCallback = [LOTColorValueCallback withCGColor:_fillColor.CGColor];
        [_animationView setValueDelegate:_colorCallback forKeypath:[LOTKeypath keypathWithString:[key stringByAppendingString:@".Color"]]];
    }
}

- (void)setTitle:(NSString *)title image:(UIImage *)image {
    _animationName = nil;
    [_animationView stop];
    [_animationView removeFromSuperview];
    _animationView = nil;
    
    [self og_compat_restLabel];
    _labelView.text = title;
    self.accessibilityLabel = title;
    [_labelView sizeToFit];
    
    _iconView.hidden = _labelOnly;
    _iconView.image = image;
    [self setNeedsLayout];
}

- (bool)triggered {
    return _triggered;
}

- (void)setTriggered:(bool)triggered {
    [self setTriggered:triggered animated:false];
}

- (void)setTriggered:(bool)triggered animated:(bool)animated {
    if (triggered == _triggered)
        return;
    
    _triggered = triggered;
    
    if (animated)
    {
        [UIView animateWithDuration:0.3 delay:0.0 options:7 << 16 animations:^{
            [self layoutSubviews];
        } completion:nil];
    }
    else
    {
        [self setNeedsLayout];
    }
}

- (void)layoutCurrentSubviews {
    CGRect bounds = self.bounds;
    bool compact = [self currentCompact];
    [self applyCurrentLabelStyle:compact];
    [_labelView sizeToFit];
    bool showsTitle = _labelOnly || (_iconView.image == nil && _animationName.length == 0);
    _labelView.hidden = !showsTitle;
    _iconView.hidden = showsTitle || (_animationView != nil && !_animationView.hidden);
    CGFloat shapeHeight = compact ? TGDialogListEditingCurrentCompactShapeHeight : TGDialogListEditingCurrentShapeSide;
    CGSize labelSize = _labelView.bounds.size;
    CGFloat contentHeight = shapeHeight;
    CGFloat shapeY = TGScreenPixelFloor((bounds.size.height - contentHeight) / 2.0f);
    CGRect shapeFrame = CGRectMake(0.0f, shapeY, bounds.size.width, shapeHeight);
    _pillView.frame = shapeFrame;
    _pillView.layer.cornerRadius = shapeHeight / 2.0f;

    CGFloat contentCenterX = CGRectGetMidX(shapeFrame);
    if (_triggered) {
        CGFloat inset = compact ? MAX(TGDialogListEditingCurrentExpandedIconInset, labelSize.width / 2.0f + TGDialogListEditingCurrentCompactExpandedPadding) : TGDialogListEditingCurrentExpandedIconInset;
        contentCenterX = _expandsTowardTrailing ? CGRectGetMaxX(shapeFrame) - inset : CGRectGetMinX(shapeFrame) + inset;
    }
    CGFloat iconCenterY = CGRectGetMidY(shapeFrame);
    CGSize iconSize = _iconView.image.size;
    _iconView.frame = CGRectMake(TGScreenPixelFloor(contentCenterX - iconSize.width / 2.0f), TGScreenPixelFloor(iconCenterY - iconSize.height / 2.0f), iconSize.width, iconSize.height);
    CGFloat animationCenterY = iconCenterY;
    if (_animationView != nil && [_animationName isEqualToString:@"anim_delete"])
    {
        CGFloat scale = compact ? 0.21f : 0.28f;
        CGFloat artworkCenterY = 86.46f;
        _animationView.transform = CGAffineTransformMakeScale(scale, scale);
        animationCenterY += (CGRectGetMidY(_animationView.sceneModel.compBounds) - artworkCenterY) * scale;
    }
    _animationView.center = CGPointMake(contentCenterX, animationCenterY);
    if (compact || showsTitle) {
        CGFloat labelWidth = MIN(labelSize.width, MAX(0.0f, shapeFrame.size.width - 8.0f));
        _labelView.frame = CGRectMake(TGScreenPixelFloor(contentCenterX - labelWidth / 2.0f), TGScreenPixelFloor(iconCenterY - labelSize.height / 2.0f), labelWidth, labelSize.height);
    } else
        _labelView.frame = CGRectMake(TGScreenPixelFloor(contentCenterX - labelSize.width / 2.0f), CGRectGetMaxY(shapeFrame) + TGDialogListEditingCurrentTitleSpacing, labelSize.width, labelSize.height);
}

- (void)layoutSubviews {
    [super layoutSubviews];

    if (_currentStyle) {
        [self layoutCurrentSubviews];
        return;
    }
    _labelView.hidden = false;
    
    CGRect bounds = self.bounds;
    CGFloat buttonWidth = self.buttonWidth;
    
    CGSize iconSize = _iconView.image.size;
    
    if ([TGPresentation brandedIOS6Style] && !_labelOnly)
    {
        _labelView.font = TGBoldSystemFontOfSize(8.0f);
        [_labelView sizeToFit];
        _labelView.textColor = [UIColor whiteColor];
        _labelView.shadowColor = UIColorRGBA(0x000000, 0.40f);
        _labelView.shadowOffset = CGSizeMake(0.0f, 1.0f);
        OGPlatformApplyViewShadow(_iconView, [UIColor blackColor], 0.30f, 1.0f, CGSizeMake(0.0f, 1.0f));
    }

    CGSize labelSize = _labelView.bounds.size;
    CGFloat labelY = [TGPresentation brandedIOS6Style] && !_labelOnly ? 39.0f : (_labelOnly ? 17.0f : 49.0f);
    if (_smallLabel) {
        labelY = 15.0f;
    } else if (_offsetLabel) {
        labelY = 14.0f;
    }
    
    CGFloat offset = _triggered ? bounds.size.width - buttonWidth : 0.0f;
    labelSize.width = MIN([_labelView sizeThatFits:CGSizeZero].width, MAX(0.0f, buttonWidth - TGDialogListEditingLabelInset * 2.0f));
    _labelView.bounds = CGRectMake(0.0f, 0.0f, labelSize.width, labelSize.height);
    _labelView.center = CGPointMake(offset + buttonWidth / 2.0f, labelY + labelSize.height / 2.0f);
    if ([TGPresentation brandedIOS6Style] && !_labelOnly)
        iconSize = CGSizeMake(18.0f, 18.0f);
    _iconView.frame = CGRectMake(offset + CGFloor((buttonWidth - iconSize.width) / 2.0f), [TGPresentation brandedIOS6Style] && !_labelOnly ? 17.0f : 14.0f, iconSize.width, iconSize.height);
    if (_animationView != nil && [_animationName isEqualToString:@"anim_delete"])
        _animationView.transform = CGAffineTransformMakeScale(0.3333f, 0.3333f);
    _animationView.center = CGPointMake(offset + buttonWidth / 2.0f, bounds.size.height / 2.0f - 2.0f);
}

- (void)setBackgroundColor:(UIColor *)backgroundColor {
    [self setBackgroundColor:backgroundColor force:false];
}

- (void)setBackgroundColor:(UIColor *)backgroundColor force:(bool)force {
    if (force) {
        _fillColor = backgroundColor;
        _pillView.backgroundColor = backgroundColor;
        [super setBackgroundColor:_currentStyle ? [UIColor clearColor] : backgroundColor];
        [self fixAnimation];
    }
}

@end
