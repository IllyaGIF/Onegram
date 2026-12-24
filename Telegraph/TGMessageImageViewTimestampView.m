#import "TGOnegramSettings.h"
#import "TGMessageImageViewTimestampView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGStaticBackdropAreaData.h"

#import "TGPresentation.h"
#import "TGMessageViewsView.h"
#import "../OnegramPlatform/OGMemoryCache.h"

static const float luminanceThreshold = 0.8f;
static const CGFloat TGMessageImageTimestampHeight = 18.0f;

static UIFont *TGMessageImageTimestampFont(void)
{
    static UIFont *font = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = TGSystemFontOfSize(11.0f);
    });
    return font;
}

CGSize TGMessageImageTimestampTextSize(NSString *text)
{
    if (text.length == 0)
        return CGSizeZero;
    
    static OGMemoryCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[OGMemoryCache alloc] initWithCountLimit:512 costLimit:64 * 1024];
    });
    
    NSValue *value = [cache objectForKey:text];
    if (value != nil)
        return [value CGSizeValue];
    
    CGSize size = [text sizeWithFont:TGMessageImageTimestampFont()];
    [cache setObject:[NSValue valueWithCGSize:size] forKey:text cost:64 + text.length * sizeof(unichar)];
    return size;
}

@interface TGMessageImageTimestampContent : NSObject
{
@public
    TGPresentation *_presentation;
    bool _serviceStyle;
    UIColor *_timestampColor;
    UIColor *_timestampTextColor;
    NSString *_timestampString;
    NSString *_signatureString;
    NSString *_viewsString;
    bool _displayCheckmarks;
    int _checkmarkValue;
    int _checkmarkDisplayValue;
    bool _isBroadcast;
    bool _transparent;
    CGFloat _maxWidth;
    
    bool _timestampStringSizeCalculated;
    CGSize _timestampStringSize;
    CGSize _signatureStringSize;
}

- (UIImage *)viewsIconImage;
- (UIImage *)deliveredIconImage;
- (UIImage *)readIconImage;
- (CGSize)timestampStringSize;
- (CGSize)timestampSize;
- (UIImage *)renderedImage;
- (void)drawInRect:(CGRect)backgroundRect;

@end

@implementation TGMessageImageTimestampContent

- (UIImage *)viewsIconImage
{
    return _serviceStyle ? _presentation.images.chatStickerMessageViewsIcon : _presentation.images.chatMediaMessageViewsIcon;
}

- (UIImage *)deliveredIconImage
{
    return _serviceStyle ? _presentation.images.chatDeliveredIconSticker : _presentation.images.chatDeliveredIconMedia;
}

- (UIImage *)readIconImage
{
    return _serviceStyle ? _presentation.images.chatReadIconSticker : _presentation.images.chatReadIconMedia;
}

- (CGSize)timestampStringSize
{
    if (!_timestampStringSizeCalculated)
    {
        _timestampStringSizeCalculated = true;
        _timestampStringSize = TGMessageImageTimestampTextSize(_timestampString);
        _signatureStringSize = TGMessageImageTimestampTextSize(_signatureString);
        _signatureStringSize.width = MIN(_maxWidth - 8.0f - _timestampStringSize.width - (_displayCheckmarks ? 20.0f : 0.0f) - (_viewsString.length == 0 ? 0 : 40.0f), _signatureStringSize.width);
        if (_signatureString != nil) {
            if ([_signatureString isEqualToString:TGOnegramEditedLabel()]) {
                _signatureStringSize.width += 5.0f;
            } else {
                _signatureStringSize.width += 8.0f;
            }
        }
        _timestampStringSize.width += _signatureStringSize.width;
    }
    
    return _timestampStringSize;
}

- (CGFloat)broadcastIconWidth
{
    return 17.0f;
}

- (CGFloat)viewsWidth
{
    return _viewsString == nil ? 0.0f : 11.0f + TGMessageImageTimestampTextSize(_viewsString).width;
}

- (CGSize)timestampSize
{
    CGSize size = [self timestampStringSize];
    if (_displayCheckmarks)
        size.width += 18.0f;
    size.width += 12.0f;
    
    if (_isBroadcast)
        size.width += [self broadcastIconWidth];
    
    if (_viewsString != nil && (!_displayCheckmarks || _checkmarkValue != 0)) {
        size.width += [self viewsWidth];
        if (!_displayCheckmarks) {
            size.width += 18.0f;
        }
    }
    
    return size;
}

- (UIImage *)renderedImage
{
    CGSize size = CGSizeMake([self timestampSize].width, TGMessageImageTimestampHeight);
    if (size.width < 1.0f)
        return nil;
    
    static OGMemoryCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[OGMemoryCache alloc] initWithCountLimit:96 costLimit:OGMemoryCacheBudget(1536 * 1024)];
    });
    
    NSUInteger flags = (_serviceStyle ? 1 : 0) | (_displayCheckmarks ? 2 : 0) | (_transparent ? 4 : 0) | (_checkmarkValue != 0 ? 8 : 0) | ((NSUInteger)MAX(0, MIN(2, _checkmarkDisplayValue)) << 4);
    NSArray *key = @[_timestampString ?: @"", _signatureString ?: (id)[NSNull null], _viewsString ?: (id)[NSNull null], @(flags), @(size.width), _timestampColor ?: (id)[NSNull null], _timestampTextColor ?: (id)[NSNull null], _presentation ?: (id)[NSNull null]];
    UIImage *image = [cache objectForKey:key];
    if (image != nil)
        return image;
    
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    [self drawContentInRect:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image != nil)
        [cache setObject:image forKey:key cost:CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage)];
    return image;
}

- (void)drawInRect:(CGRect)backgroundRect
{
    [[self renderedImage] drawAtPoint:backgroundRect.origin];
}

- (void)drawContentInRect:(CGRect)backgroundRect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGContextBeginPath(context);
    CGContextAddEllipseInRect(context, CGRectMake(backgroundRect.origin.x, backgroundRect.origin.y, backgroundRect.size.height, backgroundRect.size.height));
    CGContextAddRect(context, CGRectMake(backgroundRect.origin.x + backgroundRect.size.height / 2.0f, backgroundRect.origin.y, backgroundRect.size.width - backgroundRect.size.height, backgroundRect.size.height));
    CGContextAddEllipseInRect(context, CGRectMake(backgroundRect.origin.x + backgroundRect.size.width - backgroundRect.size.height, backgroundRect.origin.y, backgroundRect.size.height, backgroundRect.size.height));
    CGContextClip(context);
    
    
    static UIColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        color = UIColorRGBA(0x000000, 0.4f);
    });
    
    if (!_transparent)
    {
        CGContextSetFillColorWithColor(context, _timestampColor == nil ? color.CGColor : _timestampColor.CGColor);
        CGContextFillRect(context, backgroundRect);
    }
    
    CGFloat luminance = 0.0f;
    
    CGContextSetBlendMode(context, kCGBlendModeNormal);
    
    UIColor *textColor = luminance > luminanceThreshold ? UIColorRGBA(0x525252, 0.6f) : _timestampTextColor;
    
    CGContextSetFillColorWithColor(context, textColor.CGColor);
    CGContextSetStrokeColorWithColor(context, textColor.CGColor);
    
    CGFloat viewsWidth = 0.0f;
    if (_viewsString != nil) {
        if (!_displayCheckmarks || _checkmarkValue != 0) {
            viewsWidth = [self viewsWidth];
            
            [[self viewsIconImage] drawAtPoint:CGPointMake(backgroundRect.origin.x + 6.0f, backgroundRect.origin.y + 5.0f)];
            
            [_viewsString drawAtPoint:CGPointMake(backgroundRect.origin.x + 23.0f, backgroundRect.origin.y + 2.0f) withFont:TGMessageImageTimestampFont()];
            
            viewsWidth += 17.0f;
        } else {
            viewsWidth = 17.0f;
        }
    }
    
    if (_signatureString != nil) {
        CGFloat origin = ([_signatureString isEqualToString:TGOnegramEditedLabel()]) ? 9.0f : 6.0f;
        [_signatureString drawInRect:CGRectMake(backgroundRect.origin.x + viewsWidth + 6.0f - TGScreenPixel, backgroundRect.origin.y + 2.0f, _signatureStringSize.width, _signatureStringSize.height) withFont:TGMessageImageTimestampFont() lineBreakMode:NSLineBreakByTruncatingTail];
    }
    
    [_timestampString drawAtPoint:CGPointMake(backgroundRect.origin.x + viewsWidth + _signatureStringSize.width + 6.0f - TGScreenPixel, backgroundRect.origin.y + 2.0f) withFont:TGMessageImageTimestampFont()];
    
    if (_displayCheckmarks && _viewsString == nil)
    {
        if (_checkmarkDisplayValue >= 1)
        {
            CGImageRef checkmarkImage = [self deliveredIconImage].CGImage;
            if (checkmarkImage != NULL)
            {
                CGRect checkmarkFrame = CGRectMake(backgroundRect.origin.x + backgroundRect.size.width - 21.0f, 4.0f, 12.0f, 11.0f);
                
                CGContextTranslateCTM(context, CGRectGetMidX(checkmarkFrame), CGRectGetMidY(checkmarkFrame));
                CGContextScaleCTM(context, 1.0f, -1.0f);
                CGContextTranslateCTM(context, -CGRectGetMidX(checkmarkFrame), -CGRectGetMidY(checkmarkFrame));
                
                CGContextDrawImage(context, checkmarkFrame, checkmarkImage);
                
                CGContextTranslateCTM(context, CGRectGetMidX(checkmarkFrame), CGRectGetMidY(checkmarkFrame));
                CGContextScaleCTM(context, 1.0f, -1.0f);
                CGContextTranslateCTM(context, -CGRectGetMidX(checkmarkFrame), -CGRectGetMidY(checkmarkFrame));
            }
        }
        
        if (_checkmarkDisplayValue >= 2)
        {
            CGImageRef checkmarkImage = [self readIconImage].CGImage;
            if (checkmarkImage != NULL)
            {
                CGRect checkmarkFrame = CGRectMake(backgroundRect.origin.x + backgroundRect.size.width - 21.0f + 4.0f, 4.0f, 12.0f, 11.0f);
                
                CGContextTranslateCTM(context, CGRectGetMidX(checkmarkFrame), CGRectGetMidY(checkmarkFrame));
                CGContextScaleCTM(context, 1.0f, -1.0f);
                CGContextTranslateCTM(context, -CGRectGetMidX(checkmarkFrame), -CGRectGetMidY(checkmarkFrame));
                
                CGContextDrawImage(context, checkmarkFrame, checkmarkImage);
                
                CGContextTranslateCTM(context, CGRectGetMidX(checkmarkFrame), CGRectGetMidY(checkmarkFrame));
                CGContextScaleCTM(context, 1.0f, -1.0f);
                CGContextTranslateCTM(context, -CGRectGetMidX(checkmarkFrame), -CGRectGetMidY(checkmarkFrame));
            }
        }
    }
}

@end

@interface TGMessageImageViewTimestampView ()
{
    TGStaticBackdropAreaData *_backdropArea;
    
    TGMessageImageTimestampContent *_content;
    
    CALayer *_chechmarkFirstLayer;
    CALayer *_chechmarkSecondLayer;
    
    CALayer *_clockFrameLayer;
    CALayer *_clockMinLayer;
    CALayer *_clockHourLayer;
    
}

@end

@implementation TGMessageImageViewTimestampView


- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        _content = [[TGMessageImageTimestampContent alloc] init];
    }
    return self;
}

- (void)setFrame:(CGRect)frame {
    bool update = !CGSizeEqualToSize(self.frame.size, frame.size);
    
    [super setFrame:frame];
    
    if (update)
        [self setNeedsDisplay];
}

- (void)setBackdropArea:(TGStaticBackdropAreaData *)backdropArea transitionDuration:(NSTimeInterval)transitionDuration
{
    if (false && cpuCoreCount() >= 2 && transitionDuration > DBL_EPSILON)
    {
        id currentContents = self.layer.contents;
        if (currentContents != nil)
        {
            [CATransaction begin];
            [CATransaction setDisableActions:true];
            CALayer *transitionLayer = [[CALayer alloc] init];
            transitionLayer.frame = self.bounds;
            transitionLayer.contents = currentContents;
            [CATransaction commit];
            
            [self.layer addSublayer:transitionLayer];
            
            CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
            animation.fromValue = @(1.0f);
            animation.toValue = @(0.0f);
            animation.duration = 5.0;
            animation.removedOnCompletion = true;
            
            TGAnimationBlockDelegate *animationDelegate = [[TGAnimationBlockDelegate alloc] initWithLayer:transitionLayer];;
            animationDelegate.removeLayerOnCompletion = true;
            animation.delegate = animationDelegate;
            
            [transitionLayer addAnimation:animation forKey:@"opacity"];
        }
    }
    
    CGFloat previousLuminance = 0.0f;
    CGFloat currentLuminance = 0.0f;
    
    if (_backdropArea != backdropArea)
    {
        _backdropArea = backdropArea;
        
        if (ABS(currentLuminance - previousLuminance) > FLT_EPSILON)
        {
            if (_clockFrameLayer != nil)
            {
                _clockFrameLayer.contents = (__bridge id)[self frameImage];
                _clockMinLayer.contents = (__bridge id)[self minuteImage];
                _clockHourLayer.contents = (__bridge id)[self hourImage];
            }
        }
        
        [self setNeedsDisplay];
    }
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _content->_presentation = presentation;
    
    _chechmarkFirstLayer.contents = (__bridge id)[_content deliveredIconImage].CGImage;
    _chechmarkSecondLayer.contents = (__bridge id)[_content readIconImage].CGImage;
    
    [self setNeedsDisplay];
}

- (void)setTimestampColor:(UIColor *)timestampColor
{
    if (_content->_timestampColor != timestampColor)
    {
        _content->_timestampColor = timestampColor;
        [self setNeedsDisplay];
    }
}

- (void)setTimestampTextColor:(UIColor *)timestampTextColor
{
    if (_content->_timestampTextColor != timestampTextColor)
    {
        _content->_timestampTextColor = timestampTextColor;
        [self setNeedsDisplay];
    }
}

- (void)setServiceStyle:(bool)serviceStyle
{
    if (_content->_serviceStyle != serviceStyle)
    {
        _content->_serviceStyle = serviceStyle;
        [self setNeedsDisplay];
        
        _chechmarkFirstLayer.contents = (__bridge id)[_content deliveredIconImage].CGImage;
        _chechmarkSecondLayer.contents = (__bridge id)[_content readIconImage].CGImage;
    }
}

- (void)setTimestampString:(NSString *)timestampString signatureString:(NSString *)signatureString displayCheckmarks:(bool)displayCheckmarks checkmarkValue:(int)checkmarkValue displayViews:(bool)displayViews viewsValue:(int)viewsValue animated:(bool)animated
{
    NSString *viewsString = nil;
    if (displayViews) {
        viewsString = [TGMessageViewsView stringForCount:viewsValue];
    }
    
    if (!TGStringCompare(_content->_viewsString, viewsString)) {
        _content->_viewsString = viewsString;
        _content->_timestampStringSizeCalculated = false;
        [self setNeedsDisplay];
    }
    
    if (_content->_checkmarkValue != checkmarkValue)
    {
        if (animated)
        {
            _content->_checkmarkValue = checkmarkValue;
            
            if (_content->_viewsString == nil && (_content->_checkmarkValue >= 1) != (_chechmarkFirstLayer != nil) && _content->_checkmarkDisplayValue < 1)
                [self _addFirstCheckmark];
            
            if (_content->_viewsString == nil && (_content->_checkmarkValue >= 2) != (_chechmarkSecondLayer != nil) && _content->_checkmarkDisplayValue < 2)
                [self _addSecondCheckmark];
            
            [self setNeedsDisplay];
        }
        else
        {
            _content->_checkmarkValue = checkmarkValue;
            _content->_checkmarkDisplayValue = checkmarkValue;
            
            [self setNeedsDisplay];
        }
    }
    else if (!animated && _content->_checkmarkDisplayValue != _content->_checkmarkValue)
    {
        _content->_checkmarkDisplayValue = _content->_checkmarkValue;
        
        [self setNeedsDisplay];
    }
    
    if (!animated)
        [self _removeCheckmarks];
    
    if (!TGStringCompare(_content->_timestampString, timestampString) || !TGStringCompare(_content->_signatureString, signatureString) || _content->_displayCheckmarks != displayCheckmarks)
    {
        _content->_timestampString = timestampString;
        _content->_signatureString = signatureString;
        _content->_timestampStringSizeCalculated = false;
        
        _content->_displayCheckmarks = displayCheckmarks;
        
        [self setNeedsDisplay];
    }
    
    if (_clockFrameLayer != nil) {
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        [self updateProgressPosition];
        [CATransaction commit];
    }
}

- (void)setDisplayProgress:(bool)displayProgress
{
    if (displayProgress != (_clockFrameLayer != nil))
    {
        if (displayProgress)
            [self _addProgress];
        else
            [self _removeProgress];
    }
}

- (void)setIsBroadcast:(bool)isBroadcast
{
    if (_content->_isBroadcast != isBroadcast)
    {
        _content->_isBroadcast = isBroadcast;
        
        [self setNeedsDisplay];
    }
}

- (NSMutableArray *)_layerQueue
{
    static NSMutableArray *array = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        array = [[NSMutableArray alloc] init];
    });

    return array;
}

- (CALayer *)_dequeueLayer
{
    CALayer *layer = [[self _layerQueue] lastObject];
    if (layer != nil)
        [[self _layerQueue] removeLastObject];
    else
        layer = [[CALayer alloc] init];
    
    return layer;
}

- (void)_enqueueLayer:(CALayer *)layer
{
    if (layer != nil)
    {
        [layer removeFromSuperlayer];
        [layer removeAllAnimations];
        [[self _layerQueue] addObject:layer];
    }
}

- (CAAnimation *)_createRotationAnimationWithDuration:(NSTimeInterval)duration
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    [animation setFromValue:@(0.0f)];
    [animation setToValue:@((float)M_PI * 2.0f)];
    [animation setDuration:duration];
    [animation setRepeatCount:INFINITY];
    [animation setAutoreverses:false];
    
    return animation;
}

- (CGImageRef)frameImage
{
    return _content->_presentation.images.chatClockFrameIconMedia.CGImage;
}

- (CGImageRef)hourImage
{
    return _content->_presentation.images.chatClockHourIconMedia.CGImage;
}

- (CGImageRef)minuteImage
{
    return _content->_presentation.images.chatClockMinuteIconMedia.CGImage;
}

- (void)_addProgress
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _clockFrameLayer = [self _dequeueLayer];
    _clockFrameLayer.contents = (__bridge id)[self frameImage];
    _clockFrameLayer.anchorPoint = CGPointMake(0.5f, 0.5f);
    _clockFrameLayer.bounds = CGRectMake(0.0f, 0.0f, 15.0f, 15.0f);
    
    _clockMinLayer = [self _dequeueLayer];
    _clockMinLayer.contents = (__bridge id)[self minuteImage];
    _clockMinLayer.anchorPoint = CGPointMake(0.5f, 0.5f);
    _clockMinLayer.bounds = CGRectMake(0.0f, 0.0f, 15.0f, 15.0f);
    
    _clockHourLayer = [self _dequeueLayer];
    _clockHourLayer.contents = (__bridge id)[self hourImage];
    _clockHourLayer.anchorPoint = CGPointMake(0.5f, 0.5f);
    _clockHourLayer.bounds = CGRectMake(0.0f, 0.0f, 15.0f, 15.0f);
    [self updateProgressPosition];
    [CATransaction commit];
    
    [self.layer addSublayer:_clockFrameLayer];
    [self.layer addSublayer:_clockMinLayer];
    [self.layer addSublayer:_clockHourLayer];
    
    [_clockHourLayer addAnimation:[self _createRotationAnimationWithDuration:1.0 * 6.0] forKey:@"transform.rotation.z"];
    [_clockMinLayer addAnimation:[self _createRotationAnimationWithDuration:1.0] forKey:@"transform.rotation.z"];
}

- (void)updateProgressPosition {
    if (_clockFrameLayer != nil) {
        CGPoint position = CGPointZero;
        if (_content->_viewsString != nil) {
            position = CGPointMake(self.bounds.size.width - [_content timestampStringSize].width - 6.0f - 19.0f - TGScreenPixel + 15.0f / 2.0f, 1.0f + TGScreenPixel + 15.0f / 2.0f);;
        } else {
            position = CGPointMake(self.bounds.size.width - 19.0f - TGScreenPixel + 15.0f / 2.0f, 1.0f + TGScreenPixel + 15.0f / 2.0f);
        }
        _clockFrameLayer.position = position;
        _clockMinLayer.position = position;
        _clockHourLayer.position = position;
    }
}

- (void)_removeProgress
{
    [self _enqueueLayer:_clockFrameLayer];
    _clockFrameLayer = nil;
    
    [self _enqueueLayer:_clockMinLayer];
    _clockMinLayer = nil;
    
    [self _enqueueLayer:_clockHourLayer];
    _clockHourLayer = nil;
}

- (CAAnimation *)_checkmarkAnimation
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    animation.fromValue = @(1.3f);
    animation.toValue = @(1.0f);
    animation.duration = 0.1;
    animation.removedOnCompletion = true;
    return animation;
}

- (void)_addFirstCheckmark
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    
    _chechmarkFirstLayer = [self _dequeueLayer];
    _chechmarkFirstLayer.contents = (__bridge id)[_content deliveredIconImage].CGImage;
    _chechmarkFirstLayer.anchorPoint = CGPointMake(0.5f, 0.5f);
    _chechmarkFirstLayer.bounds = CGRectMake(0.0f, 0.0f, 12.0f, 11.0f);
    _chechmarkFirstLayer.position = CGPointMake(self.bounds.size.width - 15.0f, 9.5f);
    
    [CATransaction commit];
    
    [self.layer addSublayer:_chechmarkFirstLayer];
    [_chechmarkFirstLayer addAnimation:[self _checkmarkAnimation] forKey:@"transform.scale"];
}

- (void)_addSecondCheckmark
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    
    _chechmarkSecondLayer = [self _dequeueLayer];
    _chechmarkSecondLayer.contents = (__bridge id)[_content readIconImage].CGImage;
    _chechmarkSecondLayer.anchorPoint = CGPointMake(0.5f, 0.5f);
    _chechmarkSecondLayer.bounds = CGRectMake(0.0f, 0.0f, 12.0f, 11.0f);
    _chechmarkSecondLayer.position = CGPointMake(self.bounds.size.width - 11.0f, 9.5f);
    
    [CATransaction commit];
    
    [self.layer addSublayer:_chechmarkSecondLayer];
    [_chechmarkSecondLayer addAnimation:[self _checkmarkAnimation] forKey:@"transform.scale"];
}

- (void)_removeCheckmarks
{
    if (_chechmarkFirstLayer != nil)
    {
        [self _enqueueLayer:_chechmarkFirstLayer];
        _chechmarkFirstLayer = nil;
    }
    
    if (_chechmarkSecondLayer != nil)
    {
        [self _enqueueLayer:_chechmarkSecondLayer];
        _chechmarkSecondLayer = nil;
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
}

- (void)setTransparent:(bool)transparent
{
    if (_content->_transparent != transparent)
    {
        _content->_transparent = transparent;
        [self setNeedsDisplay];
    }
}

- (void)drawRect:(CGRect)__unused rect
{
    CGFloat contentWidth = [_content timestampSize].width;
    [_content drawInRect:CGRectMake(self.bounds.size.width - contentWidth, 0.0f, contentWidth, TGMessageImageTimestampHeight)];
}

+ (void)prepareTimestampString:(NSString *)timestampString signatureString:(NSString *)signatureString displayCheckmarks:(bool)displayCheckmarks checkmarkValue:(int)checkmarkValue displayViews:(bool)displayViews viewsValue:(int)viewsValue isBroadcast:(bool)isBroadcast serviceStyle:(bool)serviceStyle transparent:(bool)transparent timestampColor:(UIColor *)timestampColor timestampTextColor:(UIColor *)timestampTextColor maxWidth:(CGFloat)maxWidth presentation:(TGPresentation *)presentation
{
    TGMessageImageTimestampContent *content = [[TGMessageImageTimestampContent alloc] init];
    content->_presentation = presentation;
    content->_serviceStyle = serviceStyle;
    content->_timestampColor = timestampColor;
    content->_timestampTextColor = timestampTextColor;
    content->_timestampString = timestampString;
    content->_signatureString = signatureString;
    content->_viewsString = displayViews ? [TGMessageViewsView stringForCount:viewsValue] : nil;
    content->_displayCheckmarks = displayCheckmarks;
    content->_checkmarkValue = checkmarkValue;
    content->_checkmarkDisplayValue = checkmarkValue;
    content->_isBroadcast = isBroadcast;
    content->_transparent = transparent;
    content->_maxWidth = maxWidth;
    [content renderedImage];
}

- (CGSize)sizeForMaxWidth:(CGFloat)maxWidth
{
    if (ABS(_content->_maxWidth - maxWidth) > FLT_EPSILON) {
        _content->_maxWidth = maxWidth;
        _content->_timestampStringSizeCalculated = false;
        if (_content->_signatureString != nil)
            [self setNeedsDisplay];
    }
    return [_content timestampSize];
}

@end
