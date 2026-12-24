#import "TGDustEffectView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const CGFloat TGDustEffectMapScale = 0.25f;
static const CGFloat TGDustEffectMinimumTile = 3.0f;
static const uint8_t TGDustEffectAlphaThreshold = 12;

static CGFloat TGDustEffectRandom(void)
{
    return (CGFloat)(arc4random() % 10000) / 10000.0f;
}

@implementation TGDustEffectView

+ (NSUInteger)tileLimit
{
    if (iosMajorVersion() < 7)
        return 220;
    if (iosMajorVersion() < 11)
        return 480;
    return 900;
}

+ (void)playWithImage:(UIImage *)image frame:(CGRect)frame aboveView:(UIView *)view
{
    if (image.CGImage == NULL || view.superview == nil || frame.size.width < 1.0f || frame.size.height < 1.0f)
        return;

    TGDustEffectView *effectView = [[TGDustEffectView alloc] initWithFrame:frame];
    effectView.userInteractionEnabled = false;
    effectView.backgroundColor = [UIColor clearColor];
    effectView.opaque = false;
    [view.superview insertSubview:effectView aboveSubview:view];
    NSTimeInterval duration = [effectView startWithImage:image];
    [effectView performSelector:@selector(removeFromSuperview) withObject:nil afterDelay:duration + 0.05];
}

- (NSTimeInterval)startWithImage:(UIImage *)image
{
    CGSize size = self.bounds.size;
    size_t mapWidth = (size_t)MAX(1.0f, (CGFloat)ceil(size.width * TGDustEffectMapScale));
    size_t mapHeight = (size_t)MAX(1.0f, (CGFloat)ceil(size.height * TGDustEffectMapScale));
    uint8_t *map = calloc(mapWidth * mapHeight, 1);
    if (map == NULL)
        return 0.0;

    CGContextRef mapContext = CGBitmapContextCreate(map, mapWidth, mapHeight, 8, mapWidth, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (mapContext == NULL)
    {
        free(map);
        return 0.0;
    }
    CGContextDrawImage(mapContext, CGRectMake(0.0f, 0.0f, (CGFloat)mapWidth, (CGFloat)mapHeight), image.CGImage);
    CGContextRelease(mapContext);

    size_t minX = mapWidth;
    size_t minY = mapHeight;
    size_t maxX = 0;
    size_t maxY = 0;
    bool hasContent = false;
    for (size_t y = 0; y < mapHeight; y++)
    {
        const uint8_t *row = map + y * mapWidth;
        for (size_t x = 0; x < mapWidth; x++)
        {
            if (row[x] > TGDustEffectAlphaThreshold)
            {
                hasContent = true;
                if (x < minX)
                    minX = x;
                if (x > maxX)
                    maxX = x;
                if (y < minY)
                    minY = y;
                if (y > maxY)
                    maxY = y;
            }
        }
    }
    if (!hasContent)
    {
        free(map);
        return 0.0;
    }

    CGRect contentRect = CGRectMake((CGFloat)minX / TGDustEffectMapScale, (CGFloat)minY / TGDustEffectMapScale, (CGFloat)(maxX - minX + 1) / TGDustEffectMapScale, (CGFloat)(maxY - minY + 1) / TGDustEffectMapScale);
    contentRect = CGRectIntersection(contentRect, self.bounds);

    CGFloat tile = MAX(TGDustEffectMinimumTile, (CGFloat)ceil(sqrt((double)(contentRect.size.width * contentRect.size.height) / (double)[TGDustEffectView tileLimit])));
    NSInteger columns = (NSInteger)(CGFloat)ceil(contentRect.size.width / tile);
    NSInteger rows = (NSInteger)(CGFloat)ceil(contentRect.size.height / tile);

    CFTimeInterval startTime = [self.layer convertTime:CACurrentMediaTime() fromLayer:nil];
    NSTimeInterval totalDuration = 0.0;
    CGFloat sweepDuration = MIN(0.55f, 0.25f + contentRect.size.width / 900.0f);
    id contents = (__bridge id)image.CGImage;
    CAMediaTimingFunction *easeIn = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (NSInteger row = 0; row < rows; row++)
    {
        for (NSInteger column = 0; column < columns; column++)
        {
            CGRect tileRect = CGRectIntersection(CGRectMake(contentRect.origin.x + column * tile, contentRect.origin.y + row * tile, tile, tile), contentRect);
            if (tileRect.size.width < 0.5f || tileRect.size.height < 0.5f)
                continue;

            size_t sampleX = MIN(mapWidth - 1, (size_t)(CGRectGetMidX(tileRect) * TGDustEffectMapScale));
            size_t sampleY = MIN(mapHeight - 1, (size_t)(CGRectGetMidY(tileRect) * TGDustEffectMapScale));
            if (map[sampleY * mapWidth + sampleX] <= TGDustEffectAlphaThreshold)
                continue;

            CALayer *layer = [[CALayer alloc] init];
            layer.frame = tileRect;
            layer.contents = contents;
            layer.contentsRect = CGRectMake(tileRect.origin.x / size.width, tileRect.origin.y / size.height, tileRect.size.width / size.width, tileRect.size.height / size.height);
            [self.layer addSublayer:layer];

            CGFloat progress = contentRect.size.width > 1.0f ? (tileRect.origin.x - contentRect.origin.x) / contentRect.size.width : 0.0f;
            NSTimeInterval delay = progress * sweepDuration + TGDustEffectRandom() * 0.16f;
            NSTimeInterval duration = 0.5f + TGDustEffectRandom() * 0.4f;
            totalDuration = MAX(totalDuration, delay + duration);

            CGPoint position = layer.position;
            CGFloat driftX = 18.0f + TGDustEffectRandom() * 56.0f;
            CGFloat driftY = -(12.0f + TGDustEffectRandom() * 48.0f);
            CGMutablePathRef path = CGPathCreateMutable();
            CGPathMoveToPoint(path, NULL, position.x, position.y);
            CGPathAddQuadCurveToPoint(path, NULL, position.x + driftX * 0.35f, position.y + driftY * 0.1f + (TGDustEffectRandom() - 0.5f) * 14.0f, position.x + driftX, position.y + driftY);

            CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"position"];
            move.path = path;
            move.calculationMode = kCAAnimationPaced;
            CGPathRelease(path);

            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fade.fromValue = @1.0f;
            fade.toValue = @0.0f;

            CABasicAnimation *shrink = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            shrink.fromValue = @1.0f;
            shrink.toValue = @(0.2f + TGDustEffectRandom() * 0.3f);

            CAAnimationGroup *group = [CAAnimationGroup animation];
            group.animations = @[move, fade, shrink];
            group.beginTime = startTime + delay;
            group.duration = duration;
            group.timingFunction = easeIn;
            group.fillMode = kCAFillModeBoth;
            group.removedOnCompletion = false;
            [layer addAnimation:group forKey:@"dust"];
        }
    }
    [CATransaction commit];
    free(map);
    return totalDuration;
}

@end
