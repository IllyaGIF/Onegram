#import "TGSnowflakesView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramSettings.h"
#import "TGOnegramPowerSaving.h"
#import "TGPresentationPallete.h"
#import "TGPresentation.h"

static const NSUInteger TGSnowflakesMaxCountLimit = 300;
static const CGFloat TGSnowflakesAndroidDensity = 3.0f;
static const CGFloat TGSnowflakesSpawnBottomInset = 20.0f;
static const CGFloat TGSnowflakesFadeInDuration = 200.0f;
static const CGFloat TGSnowflakesFadeOutDuration = 2000.0f;
static const NSTimeInterval TGSnowflakesTickInterval = 0.1;
static const NSUInteger TGSnowflakesOpacitySteps = 4;
static const CGFloat TGSnowflakesLifeTimeQuantum = 25.0f;
static const CGFloat TGSnowflakesSpawnProbability = 0.3f;
static const CGFloat TGSnowflakesFramesPerSecond = 60.0f;
static const NSUInteger TGSnowflakesMinimumCycles = 3;
static const NSUInteger TGSnowflakesCycleRange = 4;
static const NSUInteger TGSnowflakesSheetsPerPopulate = 2;
static const NSUInteger TGSnowflakesMaxSheetCount = 12;
static const NSUInteger TGSnowflakesHeaderSheetCount = 6;
static const CGFloat TGSnowflakesThinDiameter = 1.0f;
static const CGFloat TGSnowflakesThickDiameter = 2.5f;

bool TGSnowfallSettingEnabled(void)
{
    if ([TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionEffects])
        return false;
    NSInteger value = [TGOnegramSettings integerForKey:TGOnegramSettingAppearanceSnowfall];
    if (value >= 0)
        return value != 0;
    NSDateComponents *components = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] components:NSMonthCalendarUnit fromDate:[NSDate date]];
    NSInteger month = components.month;
    return month == 12 || month == 1 || month == 2;
}

bool TGSnowflakesSupportedForPallete(TGPresentationPallete *pallete)
{
    if (pallete == nil || [TGPresentation brandedIOS6Style])
        return false;
    CGFloat red = 0.0f, green = 0.0f, blue = 0.0f, alpha = 0.0f;
    UIColor *titleColor = pallete.navigationTitleColor;
    const CGFloat *components = CGColorGetComponents(titleColor.CGColor);
    size_t count = CGColorGetNumberOfComponents(titleColor.CGColor);
    if (components == NULL || count < 2)
        return false;
    if (count >= 4)
    {
        red = components[0];
        green = components[1];
        blue = components[2];
        alpha = components[3];
    }
    else
    {
        red = green = blue = components[0];
        alpha = components[1];
    }
    return alpha > 0.5f && 0.299f * red + 0.587f * green + 0.114f * blue >= 0.5f;
}

bool TGSnowflakesVisibleForPallete(TGPresentationPallete *pallete)
{
    return TGSnowfallSettingEnabled() && TGSnowflakesSupportedForPallete(pallete);
}

static CGFloat TGSnowflakesRandom(void)
{
    return (CGFloat)arc4random_uniform(1 << 24) / (CGFloat)(1 << 24);
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
static Class TGSnowflakesEmitterLayerClass(void)
{
    static Class emitterLayerClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (NSClassFromString(@"CAEmitterCell") != Nil)
            emitterLayerClass = NSClassFromString(@"CAEmitterLayer");
    });
    return emitterLayerClass;
}
#endif

static CGImageRef TGSnowflakesParticleImage(CGFloat diameter, CGFloat scale, CGColorRef color)
{
    size_t side = (size_t)MAX(1.0f, ceil(diameter * scale));
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, side, side, 8, side * 4, colorSpace, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
        return NULL;
    if (color != NULL)
        CGContextSetFillColorWithColor(context, color);
    else
        CGContextSetRGBFillColor(context, 1.0f, 1.0f, 1.0f, 1.0f);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, (CGFloat)side, (CGFloat)side));
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

@interface TGSnowflakesView ()
{
    TGSnowflakesStyle _style;
    NSMutableArray *_sheets;
    NSUInteger _sheetCount;
    CFAbsoluteTime _reassignTimes[TGSnowflakesMaxSheetCount];
    NSMutableDictionary *_opacityAnimations;
    NSTimer *_timer;
    CGColorRef _flakeColor;
    CGImageRef _thinImage;
    CGImageRef _thickImage;
    bool _active;
    bool _paused;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    CAEmitterLayer *_emitterLayer;
#endif
}

@end

@implementation TGSnowflakesView

- (instancetype)initWithFrame:(CGRect)frame
{
    return [self initWithFrame:frame style:TGSnowflakesStyleHeader];
}

- (instancetype)initWithFrame:(CGRect)frame style:(TGSnowflakesStyle)style
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _style = style;
        _sheets = [[NSMutableArray alloc] init];
        _opacityAnimations = [[NSMutableDictionary alloc] init];
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
        self.clipsToBounds = true;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
        Class emitterLayerClass = TGSnowflakesEmitterLayerClass();
        if (emitterLayerClass != Nil)
        {
            _emitterLayer = [emitterLayerClass layer];
            _emitterLayer.emitterShape = @"rectangle";
            _emitterLayer.emitterMode = @"surface";
            _emitterLayer.birthRate = 0.0f;
            [self.layer addSublayer:_emitterLayer];
        }
#endif
        self.color = [UIColor whiteColor];
    }
    return self;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
- (CAEmitterCell *)emitterCellWithName:(NSString *)name diameter:(CGFloat)diameter birthRate:(float)birthRate
{
    CAEmitterCell *cell = [NSClassFromString(@"CAEmitterCell") emitterCell];
    CGFloat scale = [UIScreen mainScreen].scale;
    CGImageRef image = TGSnowflakesParticleImage(diameter, scale, NULL);
    cell.name = name;
    cell.contents = (__bridge id)image;
    if (image != NULL)
        CGImageRelease(image);
    cell.scale = 1.0f / scale;
    cell.color = _flakeColor;
    cell.birthRate = birthRate;
    cell.velocity = 14.67f;
    cell.velocityRange = 1.33f;
    cell.emissionLongitude = (CGFloat)M_PI_2;
    cell.emissionRange = (CGFloat)(20.0 * M_PI / 180.0);
    if (_style == TGSnowflakesStyleHeader)
    {
        cell.lifetime = 2.05f;
        cell.lifetimeRange = 0.05f;
        cell.alphaSpeed = -1.0f / 2.05f;
    }
    else
    {
        cell.lifetime = 4.0f;
        cell.lifetimeRange = 1.0f;
        cell.alphaSpeed = -0.25f;
    }
    return cell;
}

#endif

- (void)updateEmitterCells
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer == nil)
        return;
    float birthRate = _style == TGSnowflakesStyleHeader ? 9.0f : 37.5f;
    _emitterLayer.emitterCells = @[
        [self emitterCellWithName:@"thin" diameter:TGSnowflakesThinDiameter birthRate:birthRate],
        [self emitterCellWithName:@"thick" diameter:TGSnowflakesThickDiameter birthRate:birthRate]
    ];
#endif
}

- (void)layoutSubviews
{
    [super layoutSubviews];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer == nil)
        return;
    CGSize size = self.bounds.size;
    CGFloat spawnHeight = MAX(0.0f, size.height - TGSnowflakesSpawnBottomInset);
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _emitterLayer.frame = self.bounds;
    _emitterLayer.emitterPosition = CGPointMake(size.width / 2.0f, spawnHeight / 2.0f);
    _emitterLayer.emitterSize = CGSizeMake(size.width, spawnHeight);
    [CATransaction commit];
#endif
}

- (void)dealloc
{
    [_timer invalidate];
    if (_flakeColor != NULL)
        CGColorRelease(_flakeColor);
    if (_thinImage != NULL)
        CGImageRelease(_thinImage);
    if (_thickImage != NULL)
        CGImageRelease(_thickImage);
}

- (void)updateFlakeImages
{
    if (_thinImage != NULL)
        CGImageRelease(_thinImage);
    if (_thickImage != NULL)
        CGImageRelease(_thickImage);
    CGFloat scale = TGScreenScaling();
    _thinImage = TGSnowflakesParticleImage(TGSnowflakesThinDiameter, scale, _flakeColor);
    _thickImage = TGSnowflakesParticleImage(TGSnowflakesThickDiameter, scale, _flakeColor);
}

- (void)applyImageToFlake:(CALayer *)flake thin:(bool)thin
{
    flake.contents = (__bridge id)(thin ? _thinImage : _thickImage);
}

- (NSUInteger)maxCount
{
    return _style == TGSnowflakesStyleHeader ? 100 : TGSnowflakesMaxCountLimit;
}

- (void)setColor:(UIColor *)color
{
    _color = color;
    CGFloat red = 1.0f, green = 1.0f, blue = 1.0f;
    const CGFloat *components = CGColorGetComponents(color.CGColor);
    size_t count = CGColorGetNumberOfComponents(color.CGColor);
    if (components != NULL && count >= 3)
    {
        red = components[0];
        green = components[1];
        blue = components[2];
    }
    else if (components != NULL && count >= 1)
        red = green = blue = components[0];
    uint32_t rgb = ((uint32_t)(red * 255.0f + 0.5f) << 16) | ((uint32_t)(green * 255.0f + 0.5f) << 8) | (uint32_t)(blue * 255.0f + 0.5f);
    rgb &= 0xe6e6e6;
    UIColor *flakeColor = UIColorRGB(rgb);
    if (_flakeColor != NULL)
        CGColorRelease(_flakeColor);
    _flakeColor = CGColorRetain(flakeColor.CGColor);
    [self updateFlakeImages];
    [self updateEmitterCells];
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (CALayer *sheet in _sheets)
    {
        for (CALayer *flake in sheet.sublayers)
            [self applyImageToFlake:flake thin:flake.bounds.size.width <= TGSnowflakesThinDiameter];
    }
    [CATransaction commit];
}

- (void)setActive:(bool)active animated:(bool)animated
{
    if (active)
    {
        _active = true;
        self.hidden = false;
        if (animated && self.alpha < 1.0f)
        {
            [UIView animateWithDuration:0.2 animations:^
            {
                self.alpha = 1.0f;
            }];
        }
        else
            self.alpha = 1.0f;
        [self updateTimer];
        return;
    }

    if (!_active)
        return;
    _active = false;
    void (^completion)(BOOL) = ^(__unused BOOL finished)
    {
        if (_active)
            return;
        [self stopTimer];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
        _emitterLayer.birthRate = 0.0f;
#endif
        [self removeAllFlakes];
        [self removeFromSuperview];
    };
    if (animated && self.window != nil)
    {
        [UIView animateWithDuration:0.2 animations:^
        {
            self.alpha = 0.0f;
        } completion:completion];
    }
    else
    {
        self.alpha = 0.0f;
        completion(true);
    }
}

- (void)setPaused:(bool)paused
{
    if (_paused == paused)
        return;
    _paused = paused;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer != nil)
    {
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        if (paused)
        {
            CFTimeInterval pausedTime = [_emitterLayer convertTime:CACurrentMediaTime() fromLayer:nil];
            _emitterLayer.speed = 0.0f;
            _emitterLayer.timeOffset = pausedTime;
        }
        else
        {
            CFTimeInterval pausedTime = _emitterLayer.timeOffset;
            _emitterLayer.speed = 1.0f;
            _emitterLayer.timeOffset = 0.0;
            _emitterLayer.beginTime = 0.0;
            _emitterLayer.beginTime = [_emitterLayer convertTime:CACurrentMediaTime() fromLayer:nil] - pausedTime;
        }
        [CATransaction commit];
        return;
    }
#endif
    [self updateTimer];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    [self updateTimer];
}

- (void)updateTimer
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer != nil)
    {
        _emitterLayer.birthRate = _active && self.window != nil ? 1.0f : 0.0f;
        return;
    }
#endif
    if (_active && !_paused && self.window != nil)
    {
        if (_timer == nil)
        {
            [self populateFlakes];
            _timer = [NSTimer timerWithTimeInterval:TGSnowflakesTickInterval target:self selector:@selector(timerTick) userInfo:nil repeats:true];
            [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
        }
    }
    else
        [self stopTimer];
}

- (void)stopTimer
{
    [_timer invalidate];
    _timer = nil;
}

- (NSUInteger)populationCount
{
    CGFloat attemptsPerFrame = _style == TGSnowflakesStyleHeader ? 1.0f : 10.0f;
    CGFloat meanLifeTime = _style == TGSnowflakesStyleHeader ? 2050.0f : 4000.0f;
    CGFloat alive = attemptsPerFrame * TGSnowflakesSpawnProbability * TGSnowflakesFramesPerSecond * meanLifeTime / 1000.0f;
    return MIN([self maxCount], (NSUInteger)(alive + 0.5f));
}

- (NSUInteger)sheetCountLimit
{
    return _style == TGSnowflakesStyleHeader ? TGSnowflakesHeaderSheetCount : TGSnowflakesMaxSheetCount;
}

- (NSUInteger)flakesPerSheet
{
    NSUInteger sheets = [self sheetCountLimit];
    return MAX((NSUInteger)1, ([self populationCount] + sheets - 1) / sheets);
}

- (void)populateFlakes
{
    NSUInteger limit = [self sheetCountLimit];
    if (_sheetCount >= limit)
        return;
    NSUInteger target = MIN(limit, _sheetCount + TGSnowflakesSheetsPerPopulate);
    NSUInteger flakesPerSheet = [self flakesPerSheet];
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    while (_sheetCount < target)
    {
        if (_sheets.count <= _sheetCount)
        {
            CALayer *sheet = [[CALayer alloc] init];
            for (NSUInteger index = 0; index < flakesPerSheet; index++)
            {
                CALayer *flake = [[CALayer alloc] init];
                [sheet addSublayer:flake];
            }
            [self.layer addSublayer:sheet];
            [_sheets addObject:sheet];
        }
        [self assignSheetAtIndex:_sheetCount time:now phase:TGSnowflakesRandom()];
        _sheetCount++;
    }
    [CATransaction commit];
}

- (void)removeAllFlakes
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (NSUInteger index = 0; index < _sheetCount; index++)
    {
        CALayer *sheet = _sheets[index];
        [sheet removeAllAnimations];
        sheet.hidden = true;
    }
    [CATransaction commit];
    _sheetCount = 0;
}

- (CAKeyframeAnimation *)opacityAnimationWithLifeTime:(CGFloat)lifeTime
{
    NSNumber *key = @((int)lifeTime);
    CAKeyframeAnimation *cached = _opacityAnimations[key];
    if (cached != nil)
        return cached;
    NSMutableArray *keyTimes = [[NSMutableArray alloc] init];
    NSMutableArray *values = [[NSMutableArray alloc] init];
    void (^addKeyframe)(CGFloat, CGFloat) = ^(CGFloat time, CGFloat alpha)
    {
        [keyTimes addObject:@((float)MIN(1.0f, MAX(0.0f, time / lifeTime)))];
        [values addObject:@((float)alpha)];
    };
    for (NSUInteger step = 0; step <= TGSnowflakesOpacitySteps; step++)
    {
        CGFloat progress = (CGFloat)step / (CGFloat)TGSnowflakesOpacitySteps;
        addKeyframe(TGSnowflakesFadeInDuration * progress, progress * progress);
    }
    if (_style == TGSnowflakesStyleHeader)
    {
        for (NSUInteger step = 1; step <= TGSnowflakesOpacitySteps; step++)
        {
            CGFloat progress = (CGFloat)step / (CGFloat)TGSnowflakesOpacitySteps;
            addKeyframe(TGSnowflakesFadeInDuration + (lifeTime - TGSnowflakesFadeInDuration) * progress, (1.0f - progress) * (1.0f - progress));
        }
    }
    else
    {
        CGFloat fadeOutStart = MAX(TGSnowflakesFadeInDuration, lifeTime - TGSnowflakesFadeOutDuration);
        CGFloat fadeOutDuration = lifeTime - fadeOutStart;
        addKeyframe(fadeOutStart, 1.0f);
        for (NSUInteger step = 1; step <= TGSnowflakesOpacitySteps; step++)
        {
            CGFloat time = fadeOutStart + fadeOutDuration * (CGFloat)step / (CGFloat)TGSnowflakesOpacitySteps;
            CGFloat remaining = (lifeTime - time) / TGSnowflakesFadeOutDuration;
            addKeyframe(time, 1.0f - (1.0f - remaining) * (1.0f - remaining));
        }
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    animation.keyTimes = keyTimes;
    animation.values = values;
    animation.calculationMode = kCAAnimationLinear;
    animation.duration = lifeTime / 1000.0f;
    _opacityAnimations[key] = animation;
    return animation;
}

- (void)assignSheetAtIndex:(NSUInteger)index time:(CFAbsoluteTime)time phase:(CGFloat)phase
{
    CGSize size = self.bounds.size;
    CGFloat spawnHeight = MAX(0.0f, size.height - TGSnowflakesSpawnBottomInset);
    CGFloat angle = (CGFloat)((int)arc4random_uniform(40) - 20 + 90) * (CGFloat)M_PI / 180.0f;
    CGFloat lifeTime = _style == TGSnowflakesStyleHeader ? 2000.0f + (CGFloat)arc4random_uniform(100) : 3000.0f + (CGFloat)arc4random_uniform(2000);
    lifeTime = TGSnowflakesLifeTimeQuantum * (CGFloat)floor(lifeTime / TGSnowflakesLifeTimeQuantum);
    CGFloat velocity = 20.0f + TGSnowflakesRandom() * 4.0f;
    CGFloat distance = velocity * lifeTime / 500.0f / TGSnowflakesAndroidDensity;
    CGPoint start = CGPointMake(size.width / 2.0f, size.height / 2.0f);
    CGPoint end = CGPointMake(start.x + (CGFloat)cos(angle) * distance, start.y + (CGFloat)sin(angle) * distance);
    CGFloat duration = lifeTime / 1000.0f;

    CALayer *sheet = _sheets[index];
    [sheet removeAllAnimations];
    sheet.bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    sheet.position = end;
    sheet.opacity = 0.0f;
    sheet.hidden = false;
    for (CALayer *flake in sheet.sublayers)
    {
        bool thin = arc4random_uniform(2) == 1;
        CGFloat diameter = thin ? TGSnowflakesThinDiameter : TGSnowflakesThickDiameter;
        flake.bounds = CGRectMake(0.0f, 0.0f, diameter, diameter);
        [self applyImageToFlake:flake thin:thin];
        flake.position = CGPointMake(TGSnowflakesRandom() * size.width, TGSnowflakesRandom() * spawnHeight);
    }

    CABasicAnimation *positionAnimation = [CABasicAnimation animationWithKeyPath:@"position"];
    positionAnimation.fromValue = [NSValue valueWithCGPoint:start];
    positionAnimation.toValue = [NSValue valueWithCGPoint:end];
    positionAnimation.duration = duration;

    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[positionAnimation, [self opacityAnimationWithLifeTime:lifeTime]];
    group.duration = duration;
    group.repeatCount = HUGE_VALF;
    group.timeOffset = phase * duration;
    [sheet addAnimation:group forKey:@"flake"];

    NSUInteger cycles = TGSnowflakesMinimumCycles + arc4random_uniform((uint32_t)TGSnowflakesCycleRange);
    _reassignTimes[index] = time - phase * duration + (CFAbsoluteTime)cycles * duration - TGSnowflakesTickInterval;
}

- (void)timerTick
{
    [self populateFlakes];
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    bool began = false;
    for (NSUInteger index = 0; index < _sheetCount; index++)
    {
        if (now < _reassignTimes[index])
            continue;
        if (!began)
        {
            [CATransaction begin];
            [CATransaction setDisableActions:true];
            began = true;
        }
        [self assignSheetAtIndex:index time:now phase:0.0f];
    }
    if (began)
        [CATransaction commit];
}

@end
