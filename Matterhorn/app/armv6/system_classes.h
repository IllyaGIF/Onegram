#ifdef __OBJC__
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

@interface MHBezierPath : NSObject {
    CGMutablePathRef _path;
    CGFloat _lineWidth;
    CGLineCap _lineCapStyle;
    CGLineJoin _lineJoinStyle;
    BOOL _usesEvenOddFillRule;
}

@property (nonatomic, assign) CGFloat lineWidth;
@property (nonatomic, assign) CGLineCap lineCapStyle;
@property (nonatomic, assign) CGLineJoin lineJoinStyle;
@property (nonatomic, assign) BOOL usesEvenOddFillRule;

+ (MHBezierPath*)bezierPath;
+ (MHBezierPath*)bezierPathWithOvalInRect:(CGRect)rect;
+ (MHBezierPath*)bezierPathWithRoundedRect:(CGRect)rect cornerRadius:(CGFloat)radius;
+ (MHBezierPath*)bezierPathWithArcCenter:(CGPoint)center radius:(CGFloat)radius startAngle:(CGFloat)start endAngle:(CGFloat)end clockwise:(BOOL)clockwise;
- (void)moveToPoint:(CGPoint)point;
- (void)addLineToPoint:(CGPoint)point;
- (void)addCurveToPoint:(CGPoint)point controlPoint1:(CGPoint)first controlPoint2:(CGPoint)second;
- (void)closePath;
- (void)appendPath:(MHBezierPath*)path;
- (void)fill;
- (void)stroke;

@end

@interface MHDisplayLink : NSObject {
    id _target;
    SEL _action;
    CFRunLoopTimerRef _timer;
    CFTimeInterval _timestamp;
    NSInteger _frameInterval;
    NSInteger _skippedFrames;
    BOOL _paused;
}

@property (nonatomic, readonly) CFTimeInterval timestamp;
@property (nonatomic, readonly) CFTimeInterval duration;
@property (nonatomic, assign) NSInteger frameInterval;
@property (nonatomic, assign, getter=isPaused) BOOL paused;

+ (MHDisplayLink*)displayLinkWithTarget:(id)target selector:(SEL)action;
- (void)addToRunLoop:(NSRunLoop*)loop forMode:(NSString*)mode;
- (void)invalidate;

@end

@interface MHCache : NSObject {
    NSMutableDictionary* _objects;
    NSMutableArray* _order;
    NSUInteger _countLimit;
}

@property (assign) NSUInteger countLimit;

- (id)objectForKey:(id)key;
- (void)setObject:(id)object forKey:(id)key;
- (void)removeObjectForKey:(id)key;
- (void)removeAllObjects;

@end

#define UIBezierPath MHBezierPath
#define CADisplayLink MHDisplayLink
#define NSCache MHCache
#endif
