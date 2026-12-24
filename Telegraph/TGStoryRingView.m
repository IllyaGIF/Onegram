#import "TGStoryRingView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#include <pthread.h>

static UIImage *TGStoryRingRenderImage(CGFloat diameter, CGFloat lineWidth, TGStoryRingState state)
{
    CGSize size = CGSizeMake(diameter, diameter);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect ringRect = CGRectInset(CGRectMake(0.0f, 0.0f, diameter, diameter), lineWidth / 2.0f, lineWidth / 2.0f);
    CGContextSetLineWidth(context, lineWidth);
    if (state == TGStoryRingStateRead)
    {
        CGContextSetStrokeColorWithColor(context, UIColorRGB(0xbcbcc0).CGColor);
        CGContextStrokeEllipseInRect(context, ringRect);
    }
    else
    {
        CGContextAddEllipseInRect(context, ringRect);
        CGContextReplacePathWithStrokedPath(context);
        CGContextClip(context);
        NSArray *ringColors = @[[UIColor colorWithRed:0.204f green:0.780f blue:0.349f alpha:1.0f], [UIColor colorWithRed:0.0f green:0.478f blue:1.0f alpha:1.0f]];
        OGPlatformDrawGradient(context, CGPointMake(0.0f, diameter), CGPointMake(diameter, 0.0f), ringColors, NULL);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

UIImage *TGStoryRingImage(CGFloat diameter, CGFloat lineWidth, TGStoryRingState state)
{
    if (state == TGStoryRingStateNone || diameter < 1.0f)
        return nil;

    static NSMutableDictionary *cache = nil;
    static pthread_mutex_t cacheLock = PTHREAD_MUTEX_INITIALIZER;
    NSString *key = [[NSString alloc] initWithFormat:@"%d:%.3f:%.3f", (int)state, (double)diameter, (double)lineWidth];

    pthread_mutex_lock(&cacheLock);
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    UIImage *image = cache[key];
    pthread_mutex_unlock(&cacheLock);
    if (image != nil)
        return image;

    image = TGStoryRingRenderImage(diameter, lineWidth, state);
    if (image != nil)
    {
        pthread_mutex_lock(&cacheLock);
        cache[key] = image;
        pthread_mutex_unlock(&cacheLock);
    }
    return image;
}

@interface TGStoryRingView ()
{
    UIImageView *_imageView;
    CGFloat _renderedDiameter;
    TGStoryRingState _renderedState;
}

@end

@implementation TGStoryRingView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        _lineWidth = 2.5f;
        _imageView = [[UIImageView alloc] init];
        [self addSubview:_imageView];
        self.hidden = true;
    }
    return self;
}

- (void)setState:(TGStoryRingState)state
{
    _state = state;
    self.hidden = state == TGStoryRingStateNone;
    [self setNeedsLayout];
}

- (void)layoutAroundFrame:(CGRect)frame spacing:(CGFloat)spacing
{
    CGFloat inset = -(spacing + _lineWidth);
    self.frame = CGRectInset(frame, inset, inset);
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat diameter = MIN(self.bounds.size.width, self.bounds.size.height);
    _imageView.frame = self.bounds;
    if (fabs(diameter - _renderedDiameter) > FLT_EPSILON || _renderedState != _state)
    {
        _renderedDiameter = diameter;
        _renderedState = _state;
        _imageView.image = TGStoryRingImage(diameter, _lineWidth, _state);
    }
}

@end
