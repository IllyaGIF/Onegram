#import "TGMessagesActionMenu.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGOverlayController.h"

#import "../OnegramPlatform/OGPlatformText.h"

static const CGFloat TGMessagesActionMenuWidth = 60.0f;
static const CGFloat TGMessagesActionMenuSpacing = 90.0f;
static const CGFloat TGMessagesActionMenuEdgeInset = 4.0f;
static const CGFloat TGMessagesActionMenuTouchInset = 10.0f;
static const CGFloat TGMessagesActionMenuGlyphSide = 36.0f;
static const CGFloat TGMessagesActionMenuCollapsedScale = 0.5f;
static const CFTimeInterval TGMessagesActionMenuToggleInterval = 0.25;
static const NSTimeInterval TGMessagesActionMenuTransitionDuration = 0.25;
static const NSTimeInterval TGMessagesActionMenuSpringDuration = 0.7;
static const CGFloat TGMessagesActionMenuSpringStiffness = 400.0f;
static const CGFloat TGMessagesActionMenuSpringDamping = 25.0f;

static UIImage *TGMessagesActionMenuGlyph(UIColor *color, void (^shape)(CGContextRef context), void (^cutout)(CGContextRef context))
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(TGMessagesActionMenuGlyphSide, TGMessagesActionMenuGlyphSide), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    shape(context);
    CGContextSetBlendMode(context, kCGBlendModeClear);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineWidth(context, 2.0f);
    cutout(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMessagesActionMenuCircleGlyph(UIColor *color, void (^cutout)(CGContextRef context))
{
    return TGMessagesActionMenuGlyph(color, ^(CGContextRef context)
    {
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, TGMessagesActionMenuGlyphSide, TGMessagesActionMenuGlyphSide));
    }, cutout);
}

static UIImage *TGMessagesActionMenuSendGlyph(UIColor *color)
{
    return TGMessagesActionMenuGlyph(color, ^(CGContextRef context)
    {
        CGContextTranslateCTM(context, 0.0f, 1.5f);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, 36.0f, 29.5f));
        CGContextMoveToPoint(context, 6.0f, 24.0f);
        CGContextAddQuadCurveToPoint(context, 9.5f, 28.5f, 5.0f, 33.0f);
        CGContextAddQuadCurveToPoint(context, 8.5f, 33.0f, 14.5f, 29.2f);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }, ^(CGContextRef context)
    {
        CGContextMoveToPoint(context, 18.0f, 21.5f);
        CGContextAddLineToPoint(context, 18.0f, 8.0f);
        CGContextMoveToPoint(context, 13.0f, 13.0f);
        CGContextAddLineToPoint(context, 18.0f, 8.0f);
        CGContextAddLineToPoint(context, 23.0f, 13.0f);
        CGContextStrokePath(context);
    });
}

static UIImage *TGMessagesActionMenuPlaybackGlyph(UIColor *color, bool playing)
{
    return TGMessagesActionMenuCircleGlyph(color, ^(CGContextRef context)
    {
        if (playing)
        {
            CGContextFillRect(context, CGRectMake(12.5f, 11.0f, 4.0f, 14.0f));
            CGContextFillRect(context, CGRectMake(19.5f, 11.0f, 4.0f, 14.0f));
            return;
        }
        CGContextMoveToPoint(context, 14.0f, 11.5f);
        CGContextAddLineToPoint(context, 25.4f, 18.0f);
        CGContextAddLineToPoint(context, 14.0f, 24.5f);
        CGContextClosePath(context);
        CGContextDrawPath(context, kCGPathFillStroke);
    });
}

static UIImage *TGMessagesActionMenuRecordingGlyph(void)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(TGMessagesActionMenuGlyphSide, TGMessagesActionMenuGlyphSide), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 3.0f);
    CGContextStrokeEllipseInRect(context, CGRectMake(1.5f, 1.5f, 33.0f, 33.0f));
    CGContextSetFillColorWithColor(context, UIColorRGB(0xff3b30).CGColor);
    CGContextSetStrokeColorWithColor(context, UIColorRGB(0xff3b30).CGColor);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineWidth(context, 4.0f);
    CGContextAddRect(context, CGRectMake(13.0f, 13.0f, 10.0f, 10.0f));
    CGContextDrawPath(context, kCGPathFillStroke);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMessagesActionMenuViewOnceGlyph(UIColor *color)
{
    return TGMessagesActionMenuCircleGlyph(color, ^(CGContextRef context)
    {
        CGContextSetLineWidth(context, 2.5f);
        CGContextMoveToPoint(context, 15.0f, 13.5f);
        CGContextAddLineToPoint(context, 19.0f, 11.0f);
        CGContextAddLineToPoint(context, 19.0f, 25.0f);
        CGContextStrokePath(context);
    });
}

@interface TGMessagesActionMenuItem ()

@property (nonatomic, strong) UIImageView *view;
@property (nonatomic, copy) void (^action)(void);
@property (nonatomic) bool continuesAfterQuickRelease;

@end

@implementation TGMessagesActionMenuItem

- (instancetype)initWithImage:(UIImage *)image highlightedImage:(UIImage *)highlightedImage action:(void (^)(void))action
{
    self = [super init];
    if (self != nil)
    {
        _view = [[UIImageView alloc] initWithImage:image highlightedImage:highlightedImage];
        _action = [action copy];
    }
    return self;
}

+ (instancetype)sendItemWithColor:(UIColor *)color action:(void (^)(void))action
{
    return [[self alloc] initWithImage:TGMessagesActionMenuSendGlyph(color) highlightedImage:TGMessagesActionMenuSendGlyph([UIColor whiteColor]) action:action];
}

+ (instancetype)recordingItemWithAction:(void (^)(void))action
{
    TGMessagesActionMenuItem *item = [[self alloc] initWithImage:TGMessagesActionMenuRecordingGlyph() highlightedImage:nil action:action];
    item.continuesAfterQuickRelease = true;
    return item;
}

+ (instancetype)playbackItemWithColor:(UIColor *)color playing:(bool)playing action:(void (^)(void))action
{
    return [[self alloc] initWithImage:TGMessagesActionMenuPlaybackGlyph([UIColor whiteColor], playing) highlightedImage:TGMessagesActionMenuPlaybackGlyph(color, playing) action:action];
}

+ (instancetype)viewOnceItemWithColor:(UIColor *)color selected:(bool)selected action:(void (^)(void))action
{
    return [[self alloc] initWithImage:TGMessagesActionMenuViewOnceGlyph(selected ? color : [UIColor whiteColor]) highlightedImage:TGMessagesActionMenuViewOnceGlyph(selected ? [UIColor whiteColor] : color) action:action];
}

@end

@interface TGMessagesActionMenuView : UIView

@property (nonatomic, copy) void (^touchMoved)(UITouch *touch);
@property (nonatomic, copy) void (^touchFinished)(UITouch *touch, bool cancelled);

@end

@implementation TGMessagesActionMenuView

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    return CGRectContainsPoint(CGRectInset(self.bounds, -TGMessagesActionMenuTouchInset, -TGMessagesActionMenuTouchInset), point);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)__unused event
{
    _touchMoved([touches anyObject]);
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)__unused event
{
    _touchMoved([touches anyObject]);
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)__unused event
{
    _touchFinished([touches anyObject], false);
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)__unused event
{
    _touchFinished([touches anyObject], true);
}

@end

@interface TGMessagesActionMenu ()
{
    UIWindow *_window;
    UIButton *_dismissButton;
    TGMessagesActionMenuView *_menuView;
    NSArray *_items;
    NSUInteger _defaultIndex;
    CGPoint _anchorPoint;
    CGFloat _spacing;
    CFAbsoluteTime _presentationTime;
    bool _trackingButton;
    bool _visible;
}

@end

@implementation TGMessagesActionMenu

- (instancetype)initWithItems:(NSArray *)items defaultIndex:(NSUInteger)defaultIndex
{
    self = [super init];
    if (self != nil)
    {
        _items = items;
        _defaultIndex = defaultIndex;
        _spacing = TGMessagesActionMenuSpacing;

        _window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        _window.backgroundColor = [UIColor clearColor];
        _window.windowLevel = 1000000000.0f;
        TGOverlayController *overlayController = [[TGOverlayController alloc] init];
        overlayController.autoManageStatusBarBackground = false;
        _window.rootViewController = overlayController;
        UIView *hostView = _window.rootViewController.view;

        _dismissButton = [[UIButton alloc] initWithFrame:hostView.bounds];
        _dismissButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_dismissButton addTarget:self action:@selector(dismissPressed) forControlEvents:UIControlEventTouchDown];
        [hostView addSubview:_dismissButton];

        _menuView = [[TGMessagesActionMenuView alloc] init];
        _menuView.backgroundColor = UIColorRGB(0xacb3bd);
        _menuView.layer.cornerRadius = TGMessagesActionMenuWidth / 2.0f;
        __weak TGMessagesActionMenu *weakSelf = self;
        _menuView.touchMoved = ^(UITouch *touch)
        {
            [weakSelf highlightItemForTouch:touch];
        };
        _menuView.touchFinished = ^(UITouch *touch, bool cancelled)
        {
            [weakSelf finishTouch:touch cancelled:cancelled startedOnButton:false];
        };
        [hostView addSubview:_menuView];
        for (TGMessagesActionMenuItem *item in _items)
            [_menuView addSubview:item.view];
    }
    return self;
}

- (void)dealloc
{
    _window.hidden = true;
}

- (CGFloat)menuHeight
{
    return TGMessagesActionMenuWidth + _spacing * (_items.count - 1);
}

- (void)updateLayout
{
    CGSize hostSize = _window.rootViewController.view.bounds.size;
    CGFloat radius = TGMessagesActionMenuWidth / 2.0f;
    CGFloat edge = TGMessagesActionMenuEdgeInset + radius;
    CGFloat centerX = MAX(edge, MIN(hostSize.width - edge, _anchorPoint.x));
    CGFloat defaultY = MIN(hostSize.height - edge, _anchorPoint.y);
    CGFloat availableHeight = defaultY - edge - 20.0f;
    _spacing = _defaultIndex == 0 ? TGMessagesActionMenuSpacing : MIN(TGMessagesActionMenuSpacing, availableHeight / _defaultIndex);

    _menuView.frame = CGRectMake(centerX - radius, defaultY - radius - _spacing * _defaultIndex, TGMessagesActionMenuWidth, [self menuHeight]);
    [_items enumerateObjectsUsingBlock:^(TGMessagesActionMenuItem *item, NSUInteger index, __unused BOOL *stop)
    {
        item.view.center = CGPointMake(radius, radius + _spacing * index);
    }];
}

- (void)setItems:(NSArray *)items defaultIndex:(NSUInteger)defaultIndex animated:(bool)animated
{
    NSArray *previousItems = _items;
    _items = items;
    _defaultIndex = defaultIndex;
    CGFloat radius = TGMessagesActionMenuWidth / 2.0f;
    NSInteger insertedCount = (NSInteger)items.count - (NSInteger)previousItems.count;
    CGFloat insertedOffset = _spacing * insertedCount;
    for (TGMessagesActionMenuItem *item in items)
    {
        if ([previousItems containsObject:item])
            continue;
        NSInteger previousIndex = MAX(0, (NSInteger)[items indexOfObject:item] - insertedCount);
        item.view.center = CGPointMake(radius, radius + _spacing * previousIndex);
        item.view.alpha = 0.0f;
        [_menuView addSubview:item.view];
    }

    void (^changes)(void) = ^
    {
        for (TGMessagesActionMenuItem *item in previousItems)
        {
            if ([items containsObject:item])
                continue;
            item.view.alpha = 0.0f;
            item.view.center = CGPointMake(item.view.center.x, item.view.center.y + insertedOffset);
        }
        for (TGMessagesActionMenuItem *item in items)
            item.view.alpha = 1.0f;
        [self updateLayout];
    };
    void (^completion)(BOOL) = ^(__unused BOOL finished)
    {
        for (TGMessagesActionMenuItem *item in previousItems)
        {
            if (![_items containsObject:item])
                [item.view removeFromSuperview];
        }
    };
    if (animated && _visible)
        [UIView animateWithDuration:TGMessagesActionMenuTransitionDuration delay:0.0 options:UIViewAnimationOptionAllowUserInteraction animations:changes completion:completion];
    else
    {
        changes();
        completion(true);
    }
}

- (void)presentFromPoint:(CGPoint)point inView:(UIView *)view
{
    _visible = true;
    _trackingButton = true;
    _presentationTime = CFAbsoluteTimeGetCurrent();
    _window.hidden = false;
    [self moveToPoint:point inView:view];
    [self animateExpanded:true];

    __weak UIView *weakView = view;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        UIView *sourceView = weakView;
        if (_visible && sourceView.window != nil)
            [self moveToPoint:point inView:sourceView];
    });
}

- (void)moveToPoint:(CGPoint)point inView:(UIView *)view
{
    _anchorPoint = [view convertPoint:point toView:_window.rootViewController.view];
    [self updateLayout];
}

- (CGRect)frameInView:(UIView *)view
{
    return [_window.rootViewController.view convertRect:_menuView.frame toView:view];
}

- (void)addSpringAnimationToLayer:(CALayer *)layer keyPath:(NSString *)keyPath expanded:(bool)expanded value:(CGFloat (^)(CGFloat progress))value
{
    CGFloat decay = TGMessagesActionMenuSpringDamping / 2.0f;
    CGFloat frequency = (CGFloat)sqrt(TGMessagesActionMenuSpringStiffness - decay * decay);
    NSUInteger frameCount = (NSUInteger)(TGMessagesActionMenuSpringDuration * 60.0);
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:frameCount + 1];
    for (NSUInteger frame = 0; frame <= frameCount; frame++)
    {
        CGFloat time = frame / 60.0f;
        CGFloat remaining = (CGFloat)(exp(-decay * time) * (cos(frequency * time) + decay / frequency * sin(frequency * time)));
        [values addObject:@(value(expanded ? 1.0f - remaining : remaining))];
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    animation.values = values;
    animation.duration = TGMessagesActionMenuSpringDuration;
    animation.fillMode = kCAFillModeForwards;
    animation.removedOnCompletion = expanded;
    [layer addAnimation:animation forKey:keyPath];
}

- (void)animateExpanded:(bool)expanded
{
    CGFloat radius = TGMessagesActionMenuWidth / 2.0f;
    CGFloat height = [self menuHeight];
    CGFloat anchorOffset = radius + _spacing * _defaultIndex;
    CGFloat anchorFraction = anchorOffset / height;
    CGFloat anchorY = _menuView.frame.origin.y + anchorOffset;
    CGFloat (^scaleAtProgress)(CGFloat) = ^CGFloat(CGFloat progress)
    {
        return TGMessagesActionMenuCollapsedScale + (1.0f - TGMessagesActionMenuCollapsedScale) * progress;
    };
    CGFloat (^heightAtProgress)(CGFloat) = ^CGFloat(CGFloat progress)
    {
        return TGMessagesActionMenuWidth + (height - TGMessagesActionMenuWidth) * progress;
    };

    [self addSpringAnimationToLayer:_menuView.layer keyPath:@"transform.scale" expanded:expanded value:scaleAtProgress];
    [self addSpringAnimationToLayer:_menuView.layer keyPath:@"bounds.size.height" expanded:expanded value:heightAtProgress];
    [self addSpringAnimationToLayer:_menuView.layer keyPath:@"position.y" expanded:expanded value:^CGFloat(CGFloat progress)
    {
        return anchorY + (0.5f - anchorFraction) * heightAtProgress(progress) * scaleAtProgress(progress);
    }];
    [self addSpringAnimationToLayer:_menuView.layer keyPath:@"opacity" expanded:expanded value:^CGFloat(CGFloat progress)
    {
        return MAX(0.0f, MIN(1.0f, progress));
    }];
    [_items enumerateObjectsUsingBlock:^(TGMessagesActionMenuItem *item, NSUInteger index, __unused BOOL *stop)
    {
        [self addSpringAnimationToLayer:item.view.layer keyPath:@"position.y" expanded:expanded value:^CGFloat(CGFloat progress)
        {
            return radius + _spacing * index * progress;
        }];
    }];
}

- (void)dismissAnimated:(bool)animated
{
    if (!_visible)
        return;
    _visible = false;
    _released = nil;
    _dismissed = nil;
    _window.userInteractionEnabled = false;
    if (!animated)
    {
        _window.hidden = true;
        return;
    }
    [self animateExpanded:false];
    TGDispatchAfter(0.4, dispatch_get_main_queue(), ^
    {
        _window.hidden = true;
    });
}

- (void)dismissPressed
{
    if (_trackingButton || !_visible)
        return;
    void (^dismissed)(void) = _dismissed;
    [self dismissAnimated:true];
    if (dismissed != nil)
        dismissed();
}

- (TGMessagesActionMenuItem *)itemAtPoint:(CGPoint)point
{
    for (TGMessagesActionMenuItem *item in _items)
    {
        if (CGRectContainsPoint(CGRectInset(item.view.frame, -TGMessagesActionMenuTouchInset, -TGMessagesActionMenuTouchInset), point))
            return item;
    }
    CGFloat radius = TGMessagesActionMenuWidth / 2.0f;
    CGFloat horizontalDistance = ABS(point.x - radius);
    if (radius - point.y > horizontalDistance)
        return [_items objectAtIndex:0];
    if (point.y - ([self menuHeight] - radius) > horizontalDistance)
        return [_items lastObject];
    return nil;
}

- (void)highlightItemForTouch:(UITouch *)touch
{
    TGMessagesActionMenuItem *activeItem = [self itemAtPoint:[touch locationInView:_menuView]];
    for (TGMessagesActionMenuItem *item in _items)
        item.view.highlighted = item == activeItem;
}

- (void)finishTouch:(UITouch *)touch cancelled:(bool)cancelled startedOnButton:(bool)startedOnButton
{
    TGMessagesActionMenuItem *activeItem = cancelled ? nil : [self itemAtPoint:[touch locationInView:_menuView]];
    for (TGMessagesActionMenuItem *item in _items)
        item.view.highlighted = false;
    if (!_visible)
        return;
    if (startedOnButton && activeItem.continuesAfterQuickRelease && CFAbsoluteTimeGetCurrent() - _presentationTime < TGMessagesActionMenuToggleInterval)
        activeItem = nil;
    if (activeItem != nil)
        activeItem.action();
    else if (startedOnButton && _released != nil)
        _released();
}

- (void)micButtonTouchMoved:(UITouch *)touch
{
    if (_trackingButton)
        [self highlightItemForTouch:touch];
}

- (void)micButtonTouchFinished:(UITouch *)touch cancelled:(bool)cancelled
{
    if (!_trackingButton)
        return;
    _trackingButton = false;
    [self finishTouch:touch cancelled:cancelled startedOnButton:true];
}

@end
