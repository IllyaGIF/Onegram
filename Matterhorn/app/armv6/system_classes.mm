#include <math.h>

namespace {

constexpr CFTimeInterval kRefreshPeriod = 1.0 / 60;
constexpr CGFloat kCircleShare = 0.5522847498f;

}

@implementation MHBezierPath

@synthesize lineWidth = _lineWidth;
@synthesize lineCapStyle = _lineCapStyle;
@synthesize lineJoinStyle = _lineJoinStyle;
@synthesize usesEvenOddFillRule = _usesEvenOddFillRule;

+ (MHBezierPath*)bezierPath
{
    return [[[self alloc] init] autorelease];
}

+ (MHBezierPath*)bezierPathWithOvalInRect:(CGRect)rect
{
    MHBezierPath* result = [self bezierPath];
    CGPathAddEllipseInRect(result->_path, NULL, rect);
    return result;
}

+ (MHBezierPath*)bezierPathWithRoundedRect:(CGRect)rect cornerRadius:(CGFloat)radius
{
    MHBezierPath* result = [self bezierPath];
    const CGFloat side = MIN(radius, MIN(rect.size.width, rect.size.height) / 2);
    const CGFloat bend = side * (1 - kCircleShare);
    const CGFloat left = CGRectGetMinX(rect);
    const CGFloat right = CGRectGetMaxX(rect);
    const CGFloat top = CGRectGetMinY(rect);
    const CGFloat bottom = CGRectGetMaxY(rect);
    CGMutablePathRef const path = result->_path;
    CGPathMoveToPoint(path, NULL, left + side, top);
    CGPathAddLineToPoint(path, NULL, right - side, top);
    CGPathAddCurveToPoint(path, NULL, right - bend, top, right, top + bend, right, top + side);
    CGPathAddLineToPoint(path, NULL, right, bottom - side);
    CGPathAddCurveToPoint(path, NULL, right, bottom - bend, right - bend, bottom, right - side, bottom);
    CGPathAddLineToPoint(path, NULL, left + side, bottom);
    CGPathAddCurveToPoint(path, NULL, left + bend, bottom, left, bottom - bend, left, bottom - side);
    CGPathAddLineToPoint(path, NULL, left, top + side);
    CGPathAddCurveToPoint(path, NULL, left, top + bend, left + bend, top, left + side, top);
    CGPathCloseSubpath(path);
    return result;
}

+ (MHBezierPath*)bezierPathWithArcCenter:(CGPoint)center radius:(CGFloat)radius startAngle:(CGFloat)start endAngle:(CGFloat)end clockwise:(BOOL)clockwise
{
    MHBezierPath* result = [self bezierPath];
    CGPathAddArc(result->_path, NULL, center.x, center.y, radius, start, end, !clockwise);
    return result;
}

- (id)init
{
    self = [super init];
    if (self) {
        _path = CGPathCreateMutable();
        _lineWidth = 1;
        _lineCapStyle = kCGLineCapButt;
        _lineJoinStyle = kCGLineJoinMiter;
    }
    return self;
}

- (void)dealloc
{
    CGPathRelease(_path);
    [super dealloc];
}

- (void)moveToPoint:(CGPoint)point
{
    CGPathMoveToPoint(_path, NULL, point.x, point.y);
}

- (void)addLineToPoint:(CGPoint)point
{
    CGPathAddLineToPoint(_path, NULL, point.x, point.y);
}

- (void)addCurveToPoint:(CGPoint)point controlPoint1:(CGPoint)first controlPoint2:(CGPoint)second
{
    CGPathAddCurveToPoint(_path, NULL, first.x, first.y, second.x, second.y, point.x, point.y);
}

- (void)closePath
{
    CGPathCloseSubpath(_path);
}

- (void)appendPath:(MHBezierPath*)path
{
    CGPathAddPath(_path, NULL, path->_path);
}

- (void)fill
{
    CGContextRef const context = UIGraphicsGetCurrentContext();
    CGContextBeginPath(context);
    CGContextAddPath(context, _path);
    if (_usesEvenOddFillRule)
        CGContextEOFillPath(context);
    else
        CGContextFillPath(context);
}

- (void)stroke
{
    CGContextRef const context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextSetLineWidth(context, _lineWidth);
    CGContextSetLineCap(context, _lineCapStyle);
    CGContextSetLineJoin(context, _lineJoinStyle);
    CGContextBeginPath(context);
    CGContextAddPath(context, _path);
    CGContextStrokePath(context);
    CGContextRestoreGState(context);
}

@end

@interface MHDisplayLink ()
- (id)initWithTarget:(id)target selector:(SEL)action;
- (void)refresh;
@end

namespace {

void refreshLink(CFRunLoopTimerRef, void* link)
{
    [static_cast<MHDisplayLink*>(link) refresh];
}

}

@implementation MHDisplayLink

@synthesize timestamp = _timestamp;
@synthesize frameInterval = _frameInterval;
@synthesize paused = _paused;

+ (MHDisplayLink*)displayLinkWithTarget:(id)target selector:(SEL)action
{
    return [[[self alloc] initWithTarget:target selector:action] autorelease];
}

- (id)initWithTarget:(id)target selector:(SEL)action
{
    self = [super init];
    if (self) {
        _target = [target retain];
        _action = action;
        _frameInterval = 1;
        CFRunLoopTimerContext context = { 0, self, CFRetain, CFRelease, NULL };
        _timer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + kRefreshPeriod, kRefreshPeriod, 0, 0, &refreshLink, &context);
    }
    return self;
}

- (void)dealloc
{
    [_target release];
    if (_timer)
        CFRelease(_timer);
    [super dealloc];
}

- (CFTimeInterval)duration
{
    return kRefreshPeriod;
}

- (void)setPaused:(BOOL)paused
{
    if (_paused == paused || !_timer)
        return;
    _paused = paused;
    _skippedFrames = 0;
    CFRunLoopTimerSetNextFireDate(_timer, CFAbsoluteTimeGetCurrent() + (paused ? 1e9 : kRefreshPeriod));
}

- (void)addToRunLoop:(NSRunLoop*)loop forMode:(NSString*)mode
{
    if (_timer)
        CFRunLoopAddTimer([loop getCFRunLoop], _timer, reinterpret_cast<CFStringRef>(mode));
}

- (void)refresh
{
    if (_paused || ++_skippedFrames < _frameInterval)
        return;
    _skippedFrames = 0;
    const CFTimeInterval now = CACurrentMediaTime();
    _timestamp = floor(now / kRefreshPeriod) * kRefreshPeriod;
    [_target performSelector:_action withObject:self];
}

- (void)invalidate
{
    if (!_timer)
        return;
    CFRunLoopTimerRef const timer = _timer;
    _timer = NULL;
    [_target release];
    _target = nil;
    CFRunLoopTimerInvalidate(timer);
    CFRelease(timer);
}

@end

@implementation MHCache

- (id)init
{
    self = [super init];
    if (self) {
        _objects = [[NSMutableDictionary alloc] init];
        _order = [[NSMutableArray alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(removeAllObjects) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_objects release];
    [_order release];
    [super dealloc];
}

- (NSUInteger)countLimit
{
    @synchronized(self) {
        return _countLimit;
    }
}

- (void)setCountLimit:(NSUInteger)limit
{
    @synchronized(self) {
        _countLimit = limit;
    }
}

- (id)objectForKey:(id)key
{
    if (!key)
        return nil;
    @synchronized(self) {
        id const object = [[[_objects objectForKey:key] retain] autorelease];
        if (object) {
            [_order removeObject:key];
            [_order addObject:key];
        }
        return object;
    }
}

- (void)setObject:(id)object forKey:(id)key
{
    @synchronized(self) {
        [_order removeObject:key];
        [_objects setObject:object forKey:key];
        [_order addObject:key];
        while (_countLimit && [_order count] > _countLimit) {
            [_objects removeObjectForKey:[_order objectAtIndex:0]];
            [_order removeObjectAtIndex:0];
        }
    }
}

- (void)removeObjectForKey:(id)key
{
    if (!key)
        return;
    @synchronized(self) {
        [_order removeObject:key];
        [_objects removeObjectForKey:key];
    }
}

- (void)removeAllObjects
{
    @synchronized(self) {
        [_order removeAllObjects];
        [_objects removeAllObjects];
    }
}

@end
