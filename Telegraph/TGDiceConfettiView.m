#import "TGDiceConfettiView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const NSUInteger TGDiceConfettiPieceCount = 90;
static const NSTimeInterval TGDiceConfettiDuration = 3.2;

@implementation TGDiceConfettiView

+ (void)playInView:(UIView *)view
{
    if (view.window == nil)
        return;
    TGDiceConfettiView *confettiView = [[TGDiceConfettiView alloc] initWithFrame:view.bounds];
    confettiView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [view addSubview:confettiView];
    [confettiView launchPieces];
    
    __weak TGDiceConfettiView *weakView = confettiView;
    TGDispatchAfter(TGDiceConfettiDuration + 0.4, dispatch_get_main_queue(), ^
    {
        [weakView removeFromSuperview];
    });
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
    }
    return self;
}

static CGFloat TGDiceConfettiRandom(CGFloat minimum, CGFloat maximum)
{
    return minimum + (maximum - minimum) * (CGFloat)arc4random_uniform(10001) / 10000.0f;
}

- (void)launchPieces
{
    NSArray *colors = @[UIColorRGB(0x56ce6b), UIColorRGB(0xcd89d0), UIColorRGB(0x1e9aff), UIColorRGB(0xff8724), UIColorRGB(0xffd43a), UIColorRGB(0xe64646)];
    for (NSUInteger index = 0; index < TGDiceConfettiPieceCount; index++)
    {
        bool round = index % 3 == 0;
        CGSize size = round ? CGSizeMake(8.0f, 8.0f) : CGSizeMake(TGDiceConfettiRandom(5.0f, 7.0f), TGDiceConfettiRandom(9.0f, 13.0f));
        CALayer *piece = [[CALayer alloc] init];
        piece.bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
        piece.cornerRadius = round ? 4.0f : 1.0f;
        piece.backgroundColor = ((UIColor *)colors[index % colors.count]).CGColor;
        piece.opacity = 0.0f;
        [self.layer addSublayer:piece];
        [self animatePiece:piece fromLeftSide:index % 2 == 0];
    }
}

- (void)animatePiece:(CALayer *)piece fromLeftSide:(bool)fromLeftSide
{
    CGSize area = self.bounds.size;
    CGPoint start = CGPointMake(fromLeftSide ? -10.0f : area.width + 10.0f, area.height * TGDiceConfettiRandom(0.55f, 0.75f));
    CGPoint peak = CGPointMake(area.width * TGDiceConfettiRandom(0.1f, 0.9f), area.height * TGDiceConfettiRandom(0.05f, 0.45f));
    CGPoint finish = CGPointMake(peak.x + (fromLeftSide ? 1.0f : -1.0f) * TGDiceConfettiRandom(10.0f, 90.0f), area.height + 20.0f);
    
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, start.x, start.y);
    CGPathAddQuadCurveToPoint(path, NULL, (start.x + peak.x) / 2.0f, peak.y, peak.x, peak.y);
    CGPathAddQuadCurveToPoint(path, NULL, finish.x, peak.y, finish.x, finish.y);
    
    CAKeyframeAnimation *flight = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    flight.path = path;
    flight.keyTimes = @[@0.0, @(TGDiceConfettiRandom(0.2f, 0.3f)), @1.0];
    flight.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn]];
    CGPathRelease(path);
    
    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.fromValue = @(TGDiceConfettiRandom(0.0f, (CGFloat)(M_PI * 2.0)));
    spin.byValue = @(TGDiceConfettiRandom((CGFloat)(-M_PI * 8.0), (CGFloat)(M_PI * 8.0)));
    
    CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    fade.values = @[@1.0, @1.0, @0.0];
    fade.keyTimes = @[@0.0, @0.85, @1.0];
    
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[flight, spin, fade];
    group.duration = TGDiceConfettiRandom((CGFloat)TGDiceConfettiDuration - 0.8f, (CGFloat)TGDiceConfettiDuration);
    [piece addAnimation:group forKey:@"confetti"];
}

@end
