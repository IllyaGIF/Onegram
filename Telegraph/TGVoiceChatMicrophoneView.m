#import "TGVoiceChatMicrophoneView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const NSTimeInterval TGVoiceChatMicrophoneTransitionDuration = 0.18;

void TGVoiceChatAddSvgPath(CGContextRef context, const char *path)
{
    const char *cursor = path;
    char command = 0;
    CGFloat values[6];
    int needed = 0;
    int count = 0;
    while (*cursor != 0)
    {
        char c = *cursor;
        if (c == 'M' || c == 'L' || c == 'C' || c == 'Z')
        {
            command = c;
            count = 0;
            needed = c == 'C' ? 6 : (c == 'Z' ? 0 : 2);
            if (c == 'Z')
                CGContextClosePath(context);
            cursor++;
            continue;
        }
        if (c == ' ' || c == ',')
        {
            cursor++;
            continue;
        }
        char *end = NULL;
        double value = strtod(cursor, &end);
        if (end == cursor)
        {
            cursor++;
            continue;
        }
        cursor = end;
        if (needed == 0)
            continue;
        values[count++] = (CGFloat)value;
        if (count == needed)
        {
            if (command == 'M')
            {
                CGContextMoveToPoint(context, values[0], values[1]);
                command = 'L';
            }
            else if (command == 'L')
                CGContextAddLineToPoint(context, values[0], values[1]);
            else if (command == 'C')
                CGContextAddCurveToPoint(context, values[0], values[1], values[2], values[3], values[4], values[5]);
            count = 0;
        }
    }
}

static void TGVoiceChatFillSvgPath(CGContextRef context, const char *path)
{
    CGContextBeginPath(context);
    TGVoiceChatAddSvgPath(context, path);
    CGContextFillPath(context);
}

@interface TGVoiceChatMicrophoneView ()
{
    bool _hasState;
    bool _muted;
    UIColor *_color;
    bool _previousMuted;
    UIColor *_previousColor;
    CFAbsoluteTime _transitionStart;
    NSTimer *_timer;
}

@end

@implementation TGVoiceChatMicrophoneView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
        self.contentMode = UIViewContentModeRedraw;
        _color = [UIColor blackColor];
    }
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
}

- (void)setMuted:(bool)muted color:(UIColor *)color animated:(bool)animated
{
    if (!_hasState)
    {
        _hasState = true;
        animated = false;
    }
    if (_muted == muted && [_color isEqual:color])
        return;
    _previousMuted = _muted;
    _previousColor = _color;
    _muted = muted;
    _color = color;
    [_timer invalidate];
    _timer = nil;
    if (animated)
    {
        _transitionStart = CFAbsoluteTimeGetCurrent();
        _timer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(timerEvent) interval:1.0 / 30.0 repeat:true runLoopModes:NSRunLoopCommonModes];
    }
    else
        _transitionStart = 0.0;
    [self setNeedsDisplay];
}

- (void)timerEvent
{
    if (CFAbsoluteTimeGetCurrent() - _transitionStart >= TGVoiceChatMicrophoneTransitionDuration)
    {
        [_timer invalidate];
        _timer = nil;
        _transitionStart = 0.0;
    }
    [self setNeedsDisplay];
}

static UIColor *TGVoiceChatInterpolateColor(UIColor *from, UIColor *to, CGFloat t)
{
    CGFloat r1 = 0.0f, g1 = 0.0f, b1 = 0.0f, a1 = 0.0f, r2 = 0.0f, g2 = 0.0f, b2 = 0.0f, a2 = 0.0f;
    const CGFloat *c1 = CGColorGetComponents(from.CGColor);
    const CGFloat *c2 = CGColorGetComponents(to.CGColor);
    size_t n1 = CGColorGetNumberOfComponents(from.CGColor);
    size_t n2 = CGColorGetNumberOfComponents(to.CGColor);
    if (n1 == 4) { r1 = c1[0]; g1 = c1[1]; b1 = c1[2]; a1 = c1[3]; } else if (n1 == 2) { r1 = g1 = b1 = c1[0]; a1 = c1[1]; }
    if (n2 == 4) { r2 = c2[0]; g2 = c2[1]; b2 = c2[2]; a2 = c2[3]; } else if (n2 == 2) { r2 = g2 = b2 = c2[0]; a2 = c2[1]; }
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect bounds = self.bounds;

    CGFloat transition = _muted ? 1.0f : 0.0f;
    UIColor *color = _color;
    bool reverse = false;
    if (_transitionStart > DBL_EPSILON)
    {
        CGFloat t = (CGFloat)((CFAbsoluteTimeGetCurrent() - _transitionStart) / TGVoiceChatMicrophoneTransitionDuration);
        t = MIN(1.0f, MAX(0.0f, t));
        if (_previousMuted != _muted)
        {
            transition = _muted ? t : 1.0f - t;
            reverse = _previousMuted;
        }
        if (_previousColor != nil && ![_previousColor isEqual:_color])
            color = TGVoiceChatInterpolateColor(_previousColor, _color, t);
    }

    CGFloat pixel = TGScreenPixel;
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGFloat clearLineWidth = 2.0f;
    CGFloat lineWidth = 1.0f + pixel;
    bool small = bounds.size.width < 30.0f;
    if (bounds.size.width > 36.0f)
        CGContextScaleCTM(context, 2.0f, 2.0f);
    else if (small)
        lineWidth = 1.0f;

    if (small)
    {
        CGContextTranslateCTM(context, 4.0f, 3.0f);
        TGVoiceChatFillSvgPath(context, "M14,8.335 C14.36727,8.335 14.665,8.632731 14.665,9 C14.665,11.903515 12.48064,14.296846 9.665603,14.626311 L9.665,16 C9.665,16.367269 9.367269,16.665 9,16.665 C8.666119,16.665 8.389708,16.418942 8.34221,16.098269 L8.335,16 L8.3354,14.626428 C5.519879,14.297415 3.335,11.90386 3.335,9 C3.335,8.632731 3.632731,8.335 4,8.335 C4.367269,8.335 4.665,8.632731 4.665,9 C4.665,11.394154 6.605846,13.335 9,13.335 C11.39415,13.335 13.335,11.394154 13.335,9 C13.335,8.632731 13.63273,8.335 14,8.335 Z");
        TGVoiceChatFillSvgPath(context, "M9,2.5 C10.38071,2.5 11.5,3.61929 11.5,5 L11.5,9 C11.5,10.380712 10.38071,11.5 9,11.5 C7.619288,11.5 6.5,10.380712 6.5,9 L6.5,5 C6.5,3.61929 7.619288,2.5 9,2.5 Z");
        CGContextTranslateCTM(context, -4.0f, -3.0f);
    }
    else
    {
        CGContextTranslateCTM(context, 17.0f, 18.0f);
        TGVoiceChatFillSvgPath(context, "M-0.004,-9.864 C2.296,-9.864 4.166,-8.054 4.256,-5.774 C4.256,-5.774 4.266,-5.604 4.266,-5.604 C4.266,-5.604 4.266,-0.804 4.266,-0.804 C4.266,1.556 2.356,3.466 -0.004,3.466 C-2.294,3.466 -4.164,1.646 -4.264,-0.624 C-4.264,-0.624 -4.264,-0.804 -4.264,-0.804 C-4.264,-0.804 -4.264,-5.604 -4.264,-5.604 C-4.264,-7.954 -2.354,-9.864 -0.004,-9.864 Z");
        CGContextSetBlendMode(context, kCGBlendModeClear);
        TGVoiceChatFillSvgPath(context, "M0.004,-8.536 C-1.566,-8.536 -2.846,-7.306 -2.936,-5.756 C-2.936,-5.756 -2.936,-5.596 -2.936,-5.596 C-2.936,-5.596 -2.936,-0.796 -2.936,-0.796 C-2.936,0.824 -1.626,2.134 0.004,2.134 C1.574,2.134 2.854,0.904 2.934,-0.646 C2.934,-0.646 2.934,-0.796 2.934,-0.796 C2.934,-0.796 2.934,-5.596 2.934,-5.596 C2.934,-7.226 1.624,-8.536 0.004,-8.536 Z");
        CGContextSetBlendMode(context, kCGBlendModeNormal);
        TGVoiceChatFillSvgPath(context, "M6.796,-1.464 C7.166,-1.464 7.466,-1.164 7.466,-0.804 C7.466,3.096 4.476,6.296 0.666,6.636 C0.666,6.636 0.666,9.196 0.666,9.196 C0.666,9.566 0.366,9.866 -0.004,9.866 C-0.334,9.866 -0.614,9.606 -0.654,9.286 C-0.654,9.286 -0.664,9.196 -0.664,9.196 C-0.664,9.196 -0.664,6.636 -0.664,6.636 C-4.474,6.296 -7.464,3.096 -7.464,-0.804 C-7.464,-1.164 -7.164,-1.464 -6.804,-1.464 C-6.434,-1.464 -6.134,-1.164 -6.134,-0.804 C-6.134,2.586 -3.384,5.336 -0.004,5.336 C3.386,5.336 6.136,2.586 6.136,-0.804 C6.136,-1.164 6.436,-1.464 6.796,-1.464 Z");
        CGContextTranslateCTM(context, -18.0f, -18.0f);
    }

    if (transition > 0.0f)
    {
        CGPoint origin = small ? CGPointMake(5.0f + pixel, 4.0f + pixel) : CGPointMake(9.0f, 10.0f - pixel);
        CGFloat length = small ? 15.0f : 17.0f;
        CGPoint startPoint;
        CGPoint endPoint;
        if (reverse)
        {
            startPoint = CGPointMake(origin.x + length * (1.0f - transition) + pixel, origin.y + length * (1.0f - transition) - pixel);
            endPoint = CGPointMake(origin.x + length + pixel, origin.y + length - pixel);
        }
        else
        {
            startPoint = CGPointMake(origin.x + pixel, origin.y - pixel);
            endPoint = CGPointMake(origin.x + length * transition + pixel, origin.y + length * transition - pixel);
        }
        CGContextSetBlendMode(context, kCGBlendModeClear);
        CGContextSetLineWidth(context, clearLineWidth);
        CGContextMoveToPoint(context, startPoint.x, startPoint.y + 1.0f + pixel);
        CGContextAddLineToPoint(context, endPoint.x, endPoint.y + 1.0f + pixel);
        CGContextStrokePath(context);
        CGContextSetBlendMode(context, kCGBlendModeNormal);
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, lineWidth);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, startPoint.x, startPoint.y);
        CGContextAddLineToPoint(context, endPoint.x, endPoint.y);
        CGContextStrokePath(context);
    }
}

@end
