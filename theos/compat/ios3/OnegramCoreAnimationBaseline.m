#import "OnegramIOS3Compatibility.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <math.h>

#undef CADisplayLink
#undef CAShapeLayer
#undef CAGradientLayer
#undef UIPasteboard

static Class OnegramNativeDisplayLinkClass = Nil;
static Class OnegramNativeShapeLayerClass = Nil;
static Class OnegramNativeGradientLayerClass = Nil;
static Class OnegramNativePasteboardClass = Nil;
static NSMutableDictionary *OnegramNamedPasteboards = nil;

@interface OnegramNativeAnimationClasses : NSObject
@end

@implementation OnegramNativeAnimationClasses

+ (void)load
{
    OnegramNativeDisplayLinkClass = objc_getClass("CADisplayLink");
    OnegramNativeShapeLayerClass = objc_getClass("CAShapeLayer");
    OnegramNativeGradientLayerClass = objc_getClass("CAGradientLayer");
    OnegramNativePasteboardClass = objc_getClass("UIPasteboard");
    Class maskNodeLayer = objc_getClass("LOTMaskNodeLayer");
    if (OnegramNativeShapeLayerClass != Nil && maskNodeLayer != Nil)
        class_setSuperclass(maskNodeLayer, OnegramNativeShapeLayerClass);
}

@end

static const CFTimeInterval OnegramDisplayRefreshInterval = 1.0 / 60.0;

@implementation OnegramDisplayLink

@synthesize timestamp = _timestamp;
@synthesize paused = _paused;
@synthesize frameInterval = _frameInterval;

+ (OnegramDisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector
{
    if (OnegramNativeDisplayLinkClass != Nil)
        return [OnegramNativeDisplayLinkClass displayLinkWithTarget:target selector:selector];
    OnegramDisplayLink *displayLink = [[self alloc] init];
    displayLink->_target = [target retain];
    displayLink->_selector = selector;
    displayLink->_frameInterval = 1;
    [displayLink createTimer];
    return [displayLink autorelease];
}

- (void)dealloc
{
    [_timer invalidate];
    [_timer release];
    [_target release];
    [super dealloc];
}

- (void)createTimer
{
    CFTimeInterval interval = OnegramDisplayRefreshInterval * _frameInterval;
    _timer = [[NSTimer alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:interval] interval:interval target:self selector:@selector(timerFired:) userInfo:nil repeats:YES];
}

- (void)timerFired:(__unused NSTimer *)timer
{
    if (_paused)
        return;
    _timestamp = CACurrentMediaTime();
    [[self retain] autorelease];
    [_target performSelector:_selector withObject:self];
}

- (void)addToRunLoop:(NSRunLoop *)runLoop forMode:(NSString *)mode
{
    [runLoop addTimer:_timer forMode:mode];
    if (_schedules == nil)
        _schedules = [[NSMutableArray alloc] init];
    [_schedules addObject:[NSArray arrayWithObjects:runLoop, mode, nil]];
}

- (void)rescheduleTimer
{
    [_timer invalidate];
    [_timer release];
    [self createTimer];
    for (NSArray *schedule in _schedules)
        [[schedule objectAtIndex:0] addTimer:_timer forMode:[schedule objectAtIndex:1]];
}

- (void)removeFromRunLoop:(NSRunLoop *)runLoop forMode:(NSString *)mode
{
    [_schedules removeObject:[NSArray arrayWithObjects:runLoop, mode, nil]];
    [self rescheduleTimer];
}

- (void)setFrameInterval:(NSInteger)frameInterval
{
    if (frameInterval < 1 || frameInterval == _frameInterval)
        return;
    _frameInterval = frameInterval;
    [self rescheduleTimer];
}

- (CFTimeInterval)duration
{
    return OnegramDisplayRefreshInterval;
}

- (void)invalidate
{
    [_timer invalidate];
    [_timer release];
    _timer = nil;
    [_schedules release];
    _schedules = nil;
    [_target autorelease];
    _target = nil;
}

@end

@interface OnegramShapeCanvasLayer : CALayer
@end

@implementation OnegramShapeCanvasLayer

- (void)drawInContext:(CGContextRef)context
{
    CGPoint origin = self.frame.origin;
    CGContextTranslateCTM(context, -origin.x, -origin.y);
    [(OnegramShapeLayer *)self.superlayer drawShapeInContext:context];
}

- (id<CAAction>)actionForKey:(__unused NSString *)event
{
    return nil;
}

@end

@implementation OnegramShapeLayer

@synthesize lineWidth = _lineWidth;
@synthesize miterLimit = _miterLimit;
@synthesize lineDashPhase = _lineDashPhase;
@synthesize fillRule = _fillRule;
@synthesize lineCap = _lineCap;
@synthesize lineJoin = _lineJoin;
@synthesize lineDashPattern = _lineDashPattern;

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == objc_getClass("OnegramShapeLayer") && OnegramNativeShapeLayerClass != Nil)
        return [OnegramNativeShapeLayerClass allocWithZone:zone];
    return [super allocWithZone:zone];
}

+ (id)layer
{
    return [[[self alloc] init] autorelease];
}

+ (Class)class
{
    return self == objc_getClass("OnegramShapeLayer") && OnegramNativeShapeLayerClass != Nil ? OnegramNativeShapeLayerClass : self;
}

+ (BOOL)instancesRespondToSelector:(SEL)selector
{
    if (self == objc_getClass("OnegramShapeLayer") && OnegramNativeShapeLayerClass != Nil)
        return [OnegramNativeShapeLayerClass instancesRespondToSelector:selector];
    return [super instancesRespondToSelector:selector];
}

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        const CGFloat black[] = { 0.0f, 0.0f, 0.0f, 1.0f };
        _fillColor = CGColorCreate(colorSpace, black);
        CGColorSpaceRelease(colorSpace);
        _lineWidth = 1.0f;
        _miterLimit = 10.0f;
        _fillRule = [@"non-zero" copy];
        _lineCap = [@"butt" copy];
        _lineJoin = [@"miter" copy];
    }
    return self;
}

- (id)initWithLayer:(id)layer
{
    self = [super initWithLayer:layer];
    if (self != nil && [layer isKindOfClass:[OnegramShapeLayer class]])
    {
        OnegramShapeLayer *source = layer;
        _path = CGPathRetain(source->_path);
        _fillColor = CGColorRetain(source->_fillColor);
        _strokeColor = CGColorRetain(source->_strokeColor);
        _lineWidth = source->_lineWidth;
        _miterLimit = source->_miterLimit;
        _lineDashPhase = source->_lineDashPhase;
        _fillRule = [source->_fillRule copy];
        _lineCap = [source->_lineCap copy];
        _lineJoin = [source->_lineJoin copy];
        _lineDashPattern = [source->_lineDashPattern copy];
    }
    return self;
}

- (void)dealloc
{
    CGPathRelease(_path);
    CGColorRelease(_fillColor);
    CGColorRelease(_strokeColor);
    [_fillRule release];
    [_lineCap release];
    [_lineJoin release];
    [_lineDashPattern release];
    [super dealloc];
}

- (CGFloat)strokeOutset
{
    if (_strokeColor == NULL || _lineWidth <= 0.0f)
        return 0.0f;
    return [_lineJoin isEqualToString:@"miter"] ? _lineWidth * 2.0f : _lineWidth;
}

- (void)updateCanvas
{
    BOOL visible = _path != NULL && !CGPathIsEmpty(_path) && (_fillColor != NULL || (_strokeColor != NULL && _lineWidth > 0.0f));
    if (!visible && _canvas == nil)
        return;
    [CATransaction begin];
    [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
    if (_canvas == nil)
    {
        _canvas = [OnegramShapeCanvasLayer layer];
        _canvas.anchorPoint = CGPointZero;
        [self insertSublayer:_canvas atIndex:0];
    }
    _canvas.hidden = !visible;
    if (visible)
    {
        CGFloat outset = [self strokeOutset];
        CGRect frame = CGRectIntegral(CGRectInset(CGPathGetBoundingBox(_path), -outset - 1.0f, -outset - 1.0f));
        _canvas.bounds = CGRectMake(0.0f, 0.0f, frame.size.width, frame.size.height);
        _canvas.position = frame.origin;
        [_canvas setNeedsDisplay];
    }
    [CATransaction commit];
}

- (void)drawShapeInContext:(CGContextRef)context
{
    if (_path == NULL)
        return;
    if (_fillColor != NULL)
    {
        CGContextSetFillColorWithColor(context, _fillColor);
        CGContextAddPath(context, _path);
        if ([_fillRule isEqualToString:@"even-odd"])
            CGContextEOFillPath(context);
        else
            CGContextFillPath(context);
    }
    if (_strokeColor == NULL || _lineWidth <= 0.0f)
        return;
    CGContextSetStrokeColorWithColor(context, _strokeColor);
    CGContextSetLineWidth(context, _lineWidth);
    CGContextSetMiterLimit(context, _miterLimit);
    CGContextSetLineCap(context, [_lineCap isEqualToString:@"round"] ? kCGLineCapRound : [_lineCap isEqualToString:@"square"] ? kCGLineCapSquare : kCGLineCapButt);
    CGContextSetLineJoin(context, [_lineJoin isEqualToString:@"round"] ? kCGLineJoinRound : [_lineJoin isEqualToString:@"bevel"] ? kCGLineJoinBevel : kCGLineJoinMiter);
    NSUInteger dashCount = _lineDashPattern.count;
    if (dashCount != 0)
    {
        CGFloat dashes[dashCount];
        for (NSUInteger index = 0; index < dashCount; index++)
            dashes[index] = [[_lineDashPattern objectAtIndex:index] floatValue];
        CGContextSetLineDash(context, _lineDashPhase, dashes, dashCount);
    }
    CGContextAddPath(context, _path);
    CGContextStrokePath(context);
}

- (CGPathRef)path
{
    return _path;
}

- (void)setPath:(CGPathRef)path
{
    if (path == _path)
        return;
    CGPathRef copiedPath = path == NULL ? NULL : CGPathCreateCopy(path);
    CGPathRelease(_path);
    _path = copiedPath;
    [self updateCanvas];
}

- (CGColorRef)fillColor
{
    return _fillColor;
}

- (void)setFillColor:(CGColorRef)fillColor
{
    if (fillColor == _fillColor || (fillColor != NULL && _fillColor != NULL && CGColorEqualToColor(fillColor, _fillColor)))
        return;
    CGColorRetain(fillColor);
    CGColorRelease(_fillColor);
    _fillColor = fillColor;
    [self updateCanvas];
}

- (CGColorRef)strokeColor
{
    return _strokeColor;
}

- (void)setStrokeColor:(CGColorRef)strokeColor
{
    if (strokeColor == _strokeColor || (strokeColor != NULL && _strokeColor != NULL && CGColorEqualToColor(strokeColor, _strokeColor)))
        return;
    CGColorRetain(strokeColor);
    CGColorRelease(_strokeColor);
    _strokeColor = strokeColor;
    [self updateCanvas];
}

- (void)setLineWidth:(CGFloat)lineWidth
{
    if (_lineWidth == lineWidth)
        return;
    _lineWidth = lineWidth;
    [self updateCanvas];
}

- (void)setMiterLimit:(CGFloat)miterLimit
{
    _miterLimit = miterLimit;
    [self updateCanvas];
}

- (void)setLineDashPhase:(CGFloat)lineDashPhase
{
    _lineDashPhase = lineDashPhase;
    [self updateCanvas];
}

- (void)setFillRule:(NSString *)fillRule
{
    NSString *copiedRule = [fillRule copy];
    [_fillRule release];
    _fillRule = copiedRule;
    [self updateCanvas];
}

- (void)setLineCap:(NSString *)lineCap
{
    NSString *copiedCap = [lineCap copy];
    [_lineCap release];
    _lineCap = copiedCap;
    [self updateCanvas];
}

- (void)setLineJoin:(NSString *)lineJoin
{
    NSString *copiedJoin = [lineJoin copy];
    [_lineJoin release];
    _lineJoin = copiedJoin;
    [self updateCanvas];
}

- (void)setLineDashPattern:(NSArray *)lineDashPattern
{
    NSArray *copiedPattern = [lineDashPattern copy];
    [_lineDashPattern release];
    _lineDashPattern = copiedPattern;
    [self updateCanvas];
}

@end

@implementation OnegramGradientLayer

@synthesize colors = _colors;
@synthesize locations = _locations;
@synthesize startPoint = _startPoint;
@synthesize endPoint = _endPoint;
@synthesize type = _type;

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == objc_getClass("OnegramGradientLayer") && OnegramNativeGradientLayerClass != Nil)
        return [OnegramNativeGradientLayerClass allocWithZone:zone];
    return [super allocWithZone:zone];
}

+ (id)layer
{
    return [[[self alloc] init] autorelease];
}

+ (Class)class
{
    return self == objc_getClass("OnegramGradientLayer") && OnegramNativeGradientLayerClass != Nil ? OnegramNativeGradientLayerClass : self;
}

+ (BOOL)instancesRespondToSelector:(SEL)selector
{
    if (self == objc_getClass("OnegramGradientLayer") && OnegramNativeGradientLayerClass != Nil)
        return [OnegramNativeGradientLayerClass instancesRespondToSelector:selector];
    return [super instancesRespondToSelector:selector];
}

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _startPoint = CGPointMake(0.5f, 0.0f);
        _endPoint = CGPointMake(0.5f, 1.0f);
        _type = [@"axial" copy];
        self.needsDisplayOnBoundsChange = YES;
    }
    return self;
}

- (id)initWithLayer:(id)layer
{
    self = [super initWithLayer:layer];
    if (self != nil && [layer isKindOfClass:[OnegramGradientLayer class]])
    {
        OnegramGradientLayer *source = layer;
        _colors = [source->_colors copy];
        _locations = [source->_locations copy];
        _startPoint = source->_startPoint;
        _endPoint = source->_endPoint;
        _type = [source->_type copy];
    }
    return self;
}

- (void)dealloc
{
    [_colors release];
    [_locations release];
    [_type release];
    [super dealloc];
}

- (void)setColors:(NSArray *)colors
{
    if (_colors == colors || [_colors isEqualToArray:colors])
        return;
    NSArray *copiedColors = [colors copy];
    [_colors release];
    _colors = copiedColors;
    [self setNeedsDisplay];
}

- (void)setLocations:(NSArray *)locations
{
    if (_locations == locations || [_locations isEqualToArray:locations])
        return;
    NSArray *copiedLocations = [locations copy];
    [_locations release];
    _locations = copiedLocations;
    [self setNeedsDisplay];
}

- (void)setStartPoint:(CGPoint)startPoint
{
    if (CGPointEqualToPoint(_startPoint, startPoint))
        return;
    _startPoint = startPoint;
    [self setNeedsDisplay];
}

- (void)setEndPoint:(CGPoint)endPoint
{
    if (CGPointEqualToPoint(_endPoint, endPoint))
        return;
    _endPoint = endPoint;
    [self setNeedsDisplay];
}

- (void)drawInContext:(CGContextRef)context
{
    NSUInteger count = _colors.count;
    if (count == 0)
        return;
    CGFloat locations[count];
    BOOL explicitLocations = _locations.count == count;
    for (NSUInteger index = 0; index < count; index++)
        locations[index] = explicitLocations ? [[_locations objectAtIndex:index] floatValue] : count == 1 ? 0.0f : (CGFloat)index / (CGFloat)(count - 1);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, (CFArrayRef)_colors, locations);
    CGColorSpaceRelease(colorSpace);
    if (gradient == NULL)
        return;
    CGRect bounds = self.bounds;
    CGPoint start = CGPointMake(bounds.origin.x + bounds.size.width * _startPoint.x, bounds.origin.y + bounds.size.height * _startPoint.y);
    CGPoint end = CGPointMake(bounds.origin.x + bounds.size.width * _endPoint.x, bounds.origin.y + bounds.size.height * _endPoint.y);
    CGContextDrawLinearGradient(context, gradient, start, end, kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
}

@end

static NSString *const OnegramPasteboardTextType = @"public.utf8-plain-text";
static NSString *const OnegramPasteboardURLType = @"public.url";

static NSArray *OnegramPasteboardImageTypes(void)
{
    return [NSArray arrayWithObjects:@"public.png", @"public.jpeg", @"com.compuserve.gif", nil];
}

@implementation OnegramPasteboard

@synthesize items = _items;
@synthesize persistent = _persistent;

+ (OnegramPasteboard *)generalPasteboard
{
    if (OnegramNativePasteboardClass != Nil)
        return [OnegramNativePasteboardClass generalPasteboard];
    static OnegramPasteboard *pasteboard = nil;
    @synchronized (self)
    {
        if (pasteboard == nil)
            pasteboard = [[self alloc] init];
    }
    return pasteboard;
}

+ (OnegramPasteboard *)pasteboardWithName:(NSString *)pasteboardName create:(BOOL)create
{
    if (OnegramNativePasteboardClass != Nil)
        return [OnegramNativePasteboardClass pasteboardWithName:pasteboardName create:create];
    if (pasteboardName.length == 0)
        return nil;
    @synchronized (self)
    {
        OnegramPasteboard *pasteboard = [OnegramNamedPasteboards objectForKey:pasteboardName];
        if (pasteboard == nil && create)
        {
            if (OnegramNamedPasteboards == nil)
                OnegramNamedPasteboards = [[NSMutableDictionary alloc] init];
            pasteboard = [[[self alloc] init] autorelease];
            [OnegramNamedPasteboards setObject:pasteboard forKey:pasteboardName];
        }
        return [[pasteboard retain] autorelease];
    }
}

+ (void)removePasteboardWithName:(NSString *)pasteboardName
{
    if (OnegramNativePasteboardClass != Nil)
    {
        [OnegramNativePasteboardClass removePasteboardWithName:pasteboardName];
        return;
    }
    if (pasteboardName.length == 0)
        return;
    @synchronized (self)
    {
        [OnegramNamedPasteboards removeObjectForKey:pasteboardName];
    }
}

- (void)dealloc
{
    [_items release];
    [super dealloc];
}

- (id)firstValueForTypes:(NSArray *)types
{
    for (NSDictionary *item in _items)
    {
        for (NSString *type in types)
        {
            id value = [item objectForKey:type];
            if (value != nil)
                return value;
        }
    }
    return nil;
}

- (NSData *)dataForPasteboardType:(NSString *)pasteboardType
{
    id value = [self firstValueForTypes:[NSArray arrayWithObject:pasteboardType]];
    if ([value isKindOfClass:[NSData class]])
        return value;
    if ([value isKindOfClass:[NSString class]])
        return [value dataUsingEncoding:NSUTF8StringEncoding];
    if ([value isKindOfClass:[NSURL class]])
        return [[value absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    if ([value isKindOfClass:[UIImage class]])
        return [pasteboardType isEqualToString:@"public.jpeg"] ? UIImageJPEGRepresentation(value, 0.9f) : UIImagePNGRepresentation(value);
    return nil;
}

- (void)setData:(NSData *)data forPasteboardType:(NSString *)pasteboardType
{
    self.items = data == nil || pasteboardType.length == 0 ? nil : [NSArray arrayWithObject:[NSDictionary dictionaryWithObject:[[data copy] autorelease] forKey:pasteboardType]];
}

- (NSString *)string
{
    id value = [self firstValueForTypes:[NSArray arrayWithObjects:OnegramPasteboardTextType, OnegramPasteboardURLType, nil]];
    if ([value isKindOfClass:[NSURL class]])
        return [value absoluteString];
    if ([value isKindOfClass:[NSData class]])
        return [[[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding] autorelease];
    return value;
}

- (void)setString:(NSString *)string
{
    self.items = string == nil ? nil : [NSArray arrayWithObject:[NSDictionary dictionaryWithObject:[[string copy] autorelease] forKey:OnegramPasteboardTextType]];
}

- (UIImage *)image
{
    id value = [self firstValueForTypes:OnegramPasteboardImageTypes()];
    return [value isKindOfClass:[NSData class]] ? [UIImage imageWithData:value] : value;
}

- (void)setImage:(UIImage *)image
{
    self.items = image == nil ? nil : [NSArray arrayWithObject:[NSDictionary dictionaryWithObject:image forKey:@"public.png"]];
}

@end

@implementation CALayer (OnegramBaseline)

- (CALayer *)onegramIOS3Fallback_mask
{
    return [self valueForKey:@"onegramMask"];
}

- (void)onegramIOS3Fallback_setMask:(CALayer *)mask
{
    [self setValue:mask forKey:@"onegramMask"];
}

+ (BOOL)onegramIOS3Fallback_needsDisplayForKey:(__unused NSString *)key
{
    return NO;
}

@end

@interface OnegramLayerBaselineInstaller : NSObject
@end

@implementation OnegramLayerBaselineInstaller

+ (void)load
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    OnegramInstallFallbackMethods([CALayer class]);
    [pool drain];
}

@end
