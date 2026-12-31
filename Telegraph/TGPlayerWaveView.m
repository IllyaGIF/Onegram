#import "TGPlayerWaveView.h"

#import <QuartzCore/QuartzCore.h>

static const CGFloat TGPlayerWaveLength = 28.0f;
static const CGFloat TGPlayerWaveAmplitude = 3.0f;
static const CGFloat TGPlayerWaveStep = 2.0f;
static const NSTimeInterval TGPlayerWavePeriod = 1.4;
static NSString *const TGPlayerWaveAnimationKey = @"wave";

@interface TGPlayerWaveView ()
{
    CAShapeLayer *_waveLayer;
}

@end

@implementation TGPlayerWaveView

- (instancetype)initWithColor:(UIColor *)color
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.clipsToBounds = true;
        self.userInteractionEnabled = false;
        _waveLayer = [CAShapeLayer layer];
        _waveLayer.anchorPoint = CGPointZero;
        _waveLayer.fillColor = nil;
        _waveLayer.strokeColor = color.CGColor;
        [self.layer addSublayer:_waveLayer];
    }
    return self;
}

+ (CGFloat)heightForLineWidth:(CGFloat)lineWidth
{
    return TGPlayerWaveAmplitude * 2.0f + lineWidth;
}

- (void)setLineWidth:(CGFloat)lineWidth
{
    if (_lineWidth == lineWidth)
        return;
    _lineWidth = lineWidth;
    [self updatePath];
}

- (void)setTrackWidth:(CGFloat)trackWidth
{
    if (_trackWidth == trackWidth)
        return;
    _trackWidth = trackWidth;
    [self updatePath];
}

- (void)updatePath
{
    CGFloat middle = [TGPlayerWaveView heightForLineWidth:_lineWidth] / 2.0f;
    CGFloat end = _trackWidth + TGPlayerWaveLength;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 0.0f, middle);
    for (CGFloat x = TGPlayerWaveStep; x <= end; x += TGPlayerWaveStep)
        CGPathAddLineToPoint(path, NULL, x, middle + TGPlayerWaveAmplitude * (CGFloat)sin(x / TGPlayerWaveLength * 2.0 * M_PI));
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _waveLayer.lineWidth = _lineWidth;
    _waveLayer.path = path;
    [CATransaction commit];
    CGPathRelease(path);
}

- (void)setPlaying:(bool)playing
{
    if (_playing == playing)
        return;
    _playing = playing;
    if (!playing)
    {
        [_waveLayer removeAnimationForKey:TGPlayerWaveAnimationKey];
        return;
    }
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"position.x"];
    animation.fromValue = @(-TGPlayerWaveLength);
    animation.toValue = @0.0f;
    animation.duration = TGPlayerWavePeriod;
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = false;
    [_waveLayer addAnimation:animation forKey:TGPlayerWaveAnimationKey];
}

@end
