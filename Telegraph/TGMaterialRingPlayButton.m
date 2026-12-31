#import "TGMaterialRingPlayButton.h"

#import <QuartzCore/QuartzCore.h>

#import "TGMaterialPlayerGlyphs.h"

static const CGFloat TGMaterialRingTau = (CGFloat)(M_PI * 2.0);
static const CGFloat TGMaterialRingHighlightRadius = 20.0f;

@interface TGMaterialRingPlayButton ()
{
    CGFloat _radius;
    CGFloat _maxAmplitude;
    NSInteger _waves;
    CGFloat _iconSize;

    CAShapeLayer *_highlightLayer;
    CAShapeLayer *_trackLayer;
    CAShapeLayer *_ringLayer;
    CAShapeLayer *_playLayer;
    CAShapeLayer *_pauseLayer;

    TGMaterialSpring _alt;
    CGFloat _amplitude;
    CGFloat _phase;
    bool _playing;
    bool _ringHidden;

    NSTimeInterval _position;
    NSTimeInterval _duration;
    CGFloat _rate;
    CFTimeInterval _timestamp;
    CGFloat _drawnProgress;
    CGFloat _drawnAmplitude;

    CADisplayLink *_displayLink;
    CFTimeInterval _lastFrame;
}

@end

@implementation TGMaterialRingPlayButton

- (instancetype)initWithRadius:(CGFloat)radius strokeWidth:(CGFloat)strokeWidth iconSize:(CGFloat)iconSize amplitude:(CGFloat)amplitude waves:(NSInteger)waves
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _radius = radius;
        _maxAmplitude = amplitude;
        _waves = waves;
        _iconSize = iconSize;
        _alt = TGMaterialSpringMake(0.0f, 520.0f, 0.6f, 0.002f);
        _rate = 1.0f;
        _drawnProgress = -1.0f;
        _drawnAmplitude = -1.0f;

        _highlightLayer = [CAShapeLayer layer];
        _highlightLayer.opacity = 0.0f;
        [self.layer addSublayer:_highlightLayer];

        _trackLayer = [CAShapeLayer layer];
        _trackLayer.fillColor = [UIColor clearColor].CGColor;
        _trackLayer.lineWidth = strokeWidth;
        [self.layer addSublayer:_trackLayer];

        _ringLayer = [CAShapeLayer layer];
        _ringLayer.fillColor = [UIColor clearColor].CGColor;
        _ringLayer.lineWidth = strokeWidth;
        _ringLayer.lineCap = kCALineCapRound;
        _ringLayer.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:_ringLayer];

        _playLayer = [CAShapeLayer layer];
        _playLayer.path = TGMaterialPlayerGlyphPath(TGMaterialPlayerGlyphPlay(), iconSize);
        _playLayer.bounds = CGRectMake(0.0f, 0.0f, iconSize, iconSize);
        [self.layer addSublayer:_playLayer];

        _pauseLayer = [CAShapeLayer layer];
        _pauseLayer.path = TGMaterialPlayerGlyphPath(TGMaterialPlayerGlyphPause(), iconSize);
        _pauseLayer.bounds = CGRectMake(0.0f, 0.0f, iconSize, iconSize);
        [self.layer addSublayer:_pauseLayer];

        [self applyAlt];
    }
    return self;
}

- (void)dealloc
{
    [_displayLink invalidate];
}

- (void)setRingColor:(UIColor *)ringColor trackColor:(UIColor *)trackColor iconColor:(UIColor *)iconColor highlightColor:(UIColor *)highlightColor
{
    _ringLayer.strokeColor = ringColor.CGColor;
    _trackLayer.strokeColor = trackColor.CGColor;
    _playLayer.fillColor = iconColor.CGColor;
    _pauseLayer.fillColor = iconColor.CGColor;
    _highlightLayer.fillColor = highlightColor.CGColor;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    [CATransaction begin];
    [CATransaction setAnimationDuration:highlighted ? 0.08 : 0.2];
    _highlightLayer.opacity = highlighted ? 1.0f : 0.0f;
    [CATransaction commit];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _highlightLayer.frame = bounds;
    CGMutablePathRef highlight = CGPathCreateMutable();
    CGPathAddEllipseInRect(highlight, NULL, CGRectMake(center.x - TGMaterialRingHighlightRadius, center.y - TGMaterialRingHighlightRadius, TGMaterialRingHighlightRadius * 2.0f, TGMaterialRingHighlightRadius * 2.0f));
    _highlightLayer.path = highlight;
    CGPathRelease(highlight);
    _trackLayer.frame = bounds;
    CGMutablePathRef track = CGPathCreateMutable();
    CGPathAddEllipseInRect(track, NULL, CGRectMake(center.x - _radius, center.y - _radius, _radius * 2.0f, _radius * 2.0f));
    _trackLayer.path = track;
    CGPathRelease(track);
    _ringLayer.frame = bounds;
    _playLayer.position = center;
    _pauseLayer.position = center;
    [CATransaction commit];

    _drawnProgress = -1.0f;
    [self updateRing];
}

- (void)setRingVisible:(bool)ringVisible
{
    if (_ringHidden == !ringVisible)
        return;
    _ringHidden = !ringVisible;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _trackLayer.hidden = _ringHidden;
    _ringLayer.hidden = _ringHidden;
    [CATransaction commit];
    [self updateRing];
    [self updateTicking];
}

- (void)setPlaying:(bool)playing animated:(bool)animated
{
    _playing = playing;
    if (animated)
        _alt.target = playing ? 1.0f : 0.0f;
    else
    {
        TGMaterialSpringSnap(&_alt, playing ? 1.0f : 0.0f);
        [self applyAlt];
    }
    [self updateTicking];
}

- (void)setPosition:(NSTimeInterval)position duration:(NSTimeInterval)duration rate:(CGFloat)rate timestamp:(CFTimeInterval)timestamp
{
    _position = position;
    _duration = duration;
    _rate = rate;
    _timestamp = timestamp;
    [self updateRing];
}

- (CGFloat)currentProgress
{
    if (_duration <= 0.0)
        return 0.0f;
    NSTimeInterval elapsed = _playing && _timestamp > 0.0 ? MAX(0.0, CACurrentMediaTime() - _timestamp) * MAX(0.1f, _rate) : 0.0;
    return (CGFloat)MAX(0.0, MIN(1.0, (_position + elapsed) / _duration));
}

- (void)applyAlt
{
    CGFloat t = MAX(0.0f, MIN(1.0f, _alt.value));
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _playLayer.opacity = (float)(1.0f - t);
    _playLayer.transform = CATransform3DMakeScale(1.0f - 0.4f * _alt.value, 1.0f - 0.4f * _alt.value, 1.0f);
    _pauseLayer.opacity = (float)t;
    _pauseLayer.transform = CATransform3DMakeScale(0.6f + 0.4f * _alt.value, 0.6f + 0.4f * _alt.value, 1.0f);
    [CATransaction commit];
}

- (void)updateRing
{
    if (_ringHidden)
        return;
    CGFloat progress = [self currentProgress];
    if (fabs(progress - _drawnProgress) * TGMaterialRingTau * _radius < 1.0f && fabs(_amplitude - _drawnAmplitude) < 0.01f && _amplitude <= 0.0f)
        return;
    _drawnProgress = progress;
    _drawnAmplitude = _amplitude;

    CGRect bounds = self.bounds;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    CGFloat sweep = 360.0f * progress;
    CGMutablePathRef path = CGPathCreateMutable();
    if (sweep > 0.5f)
    {
        for (CGFloat degrees = 0.0f; ; degrees += 3.0f)
        {
            bool last = degrees >= sweep;
            CGFloat d = last ? sweep : degrees;
            CGFloat theta = (d - 90.0f) * (CGFloat)M_PI / 180.0f;
            CGFloat r = _radius + _amplitude * (CGFloat)sin(_waves * d * (CGFloat)M_PI / 180.0f + _phase);
            CGFloat x = center.x + r * (CGFloat)cos(theta);
            CGFloat y = center.y + r * (CGFloat)sin(theta);
            if (degrees <= 0.0f)
                CGPathMoveToPoint(path, NULL, x, y);
            else
                CGPathAddLineToPoint(path, NULL, x, y);
            if (last)
                break;
        }
    }
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _ringLayer.path = path;
    [CATransaction commit];
    CGPathRelease(path);
}

- (bool)needsTicking
{
    bool altMoving = !TGMaterialSpringSettled(&_alt);
    if (_ringHidden)
        return self.window != nil && altMoving;
    CGFloat targetAmplitude = _playing ? _maxAmplitude : 0.0f;
    return self.window != nil && (altMoving || _amplitude != targetAmplitude || _amplitude > 0.0f || _playing);
}

- (void)updateTicking
{
    bool needed = [self needsTicking];
    if (needed && _displayLink == nil)
    {
        _lastFrame = 0.0;
        _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(displayLinkFired:)];
        [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    else if (!needed && _displayLink != nil)
    {
        [_displayLink invalidate];
        _displayLink = nil;
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window == nil)
    {
        [_displayLink invalidate];
        _displayLink = nil;
    }
    else
        [self updateTicking];
}

- (void)displayLinkFired:(CADisplayLink *)displayLink
{
    CFTimeInterval now = displayLink.timestamp;
    CGFloat dt = _lastFrame <= 0.0 ? 0.016f : (CGFloat)MIN(0.05, now - _lastFrame);
    _lastFrame = now;

    bool altMoving = TGMaterialSpringStep(&_alt, dt);
    [self applyAlt];

    CGFloat targetAmplitude = _playing ? _maxAmplitude : 0.0f;
    _amplitude += (targetAmplitude - _amplitude) * (1.0f - (CGFloat)pow(0.85, dt / 0.04f));
    if (fabs(_amplitude - targetAmplitude) < 0.03f)
        _amplitude = targetAmplitude;
    if (_amplitude > 0.0f)
        _phase = (CGFloat)fmod(_phase + 6.0f * dt, TGMaterialRingTau);

    _displayLink.frameInterval = (altMoving || _amplitude != targetAmplitude) ? 1 : 2;
    [self updateRing];
    [self updateTicking];
}

@end
