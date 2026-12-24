#import "TGMessagesScrollDynamics.h"

#import <QuartzCore/QuartzCore.h>

#import <algorithm>
#import <cmath>
#import <map>

#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessagesBubbleView.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"

static const CGFloat TGMessagesScrollFrameTolerance = 0.05f;
static const CGFloat TGMessagesScrollRoundingDistance = 2.5f;
static const CGFloat TGMessagesScrollEasingDistance = 2.0f;
static const CGFloat TGMessagesScrollMinimumSpacing = 1.0f;

static bool TGMessagesScrollElementPrecedes(TGMessagesScrollElement const &lhs, TGMessagesScrollElement const &rhs)
{
    return lhs.frame.origin.y < rhs.frame.origin.y;
}

static CGFloat TGMessagesScrollBezier(CGFloat progress, CGFloat start, CGFloat end)
{
    CGFloat remaining = 1.0f - progress;
    return end + (start - end) * remaining * remaining * remaining;
}

@interface TGMessagesScrollDynamics ()
{
    __weak UIScrollView *_scrollView;
    CADisplayLink *_displayLink;
    std::vector<TGMessagesScrollElement> _elements;
    CFTimeInterval _previousTimestamp;
    CGFloat _previousBoundsPosition;
    CGFloat _viewportHeight;
    CGFloat _anchorPosition;
    CGFloat _targetOffset;
    bool _hasTargetOffset;
}

@end

@implementation TGMessagesScrollDynamics

+ (bool)isAvailable
{
    if (NSClassFromString(@"CADisplayLink") == Nil || OGPlatformUsesConstrainedBackgroundExecution())
        return false;
    return !OGPlatformAccessibilityReduceMotionEnabled();
}

- (instancetype)initWithScrollView:(UIScrollView *)scrollView
{
    self = [super init];
    if (self != nil)
    {
        _scrollView = scrollView;
        _previousBoundsPosition = scrollView.bounds.origin.y;
        _viewportHeight = scrollView.bounds.size.height;
        _anchorPosition = CGRectGetMidY(scrollView.bounds);
    }
    return self;
}

- (void)beginScrollingAtPosition:(CGFloat)position
{
    _anchorPosition = position;
    _hasTargetOffset = false;
}

- (void)setTargetOffset:(CGFloat)targetOffset
{
    _targetOffset = targetOffset;
    _hasTargetOffset = true;
}

- (CGFloat)easingForElement:(TGMessagesScrollElement const &)element
{
    CGFloat distance = ABS(CGRectGetMidY(element.frame) - _anchorPosition);
    CGFloat height = MAX(1.0f, _viewportHeight);
    bool beyondViewport = _hasTargetOffset && distance > height;
    CGFloat range = height;
    if (beyondViewport)
    {
        range = _targetOffset < _anchorPosition ? _anchorPosition - height - _targetOffset : _targetOffset - _anchorPosition;
        range = MAX(height * 0.5f, range);
    }
    CGFloat sum = 0.0f;
    for (int edge = -1; edge <= 1; edge++)
    {
        CGFloat edgeDistance = distance + edge * element.frame.size.height * 0.5f - (beyondViewport ? height : 0.0f);
        CGFloat progress = MAX(0.0f, MIN(1.0f, edgeDistance / range));
        if (beyondViewport)
            sum += element.easingBase + 0.75f + 0.15f * progress * progress * progress;
        else
            sum += TGMessagesScrollBezier(progress, element.easingBase, element.easingBase + 0.75f);
    }
    return sum / 3.0f;
}

- (void)setOffset:(CGFloat)offset forElement:(TGMessagesScrollElement &)element
{
    element.offset = offset;
    if (element.usesTransform)
        element.view.transform = ABS(offset) < FLT_EPSILON ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0.0f, offset);
    else
        element.view.frame = CGRectOffset(element.frame, 0.0f, offset);
}

- (void)restoreElements
{
    if (_displayLink == nil)
        return;
    bool animationsEnabled = [UIView areAnimationsEnabled];
    [UIView setAnimationsEnabled:false];
    for (size_t index = 0; index < _elements.size(); index++)
    {
        TGMessagesScrollElement &element = _elements[index];
        if (element.usesTransform && ABS(element.offset) > FLT_EPSILON)
            element.view.transform = CGAffineTransformIdentity;
    }
    [UIView setAnimationsEnabled:animationsEnabled];
}

- (void)inheritStateForElements:(std::vector<TGMessagesScrollElement> &)elements displacement:(CGFloat *)displacement
{
    std::map<const void *, size_t> previousIndices;
    for (size_t index = 0; index < _elements.size(); index++)
        previousIndices[_elements[index].identifier] = index;

    bool foundReference = false;
    CGFloat referenceShift = 0.0f;
    for (size_t index = 0; index < elements.size(); index++)
    {
        TGMessagesScrollElement &element = elements[index];
        element.offset = 0.0f;
        element.easing = 0.0f;
        element.tracked = false;
        std::map<const void *, size_t>::const_iterator previous = previousIndices.find(element.identifier);
        if (previous == previousIndices.end())
            continue;
        TGMessagesScrollElement const &previousElement = _elements[previous->second];
        element.offset = previousElement.offset;
        element.easing = previousElement.easing;
        element.tracked = true;
        if (!foundReference)
        {
            foundReference = true;
            referenceShift = element.frame.origin.y - previousElement.frame.origin.y;
        }
    }

    for (size_t index = 1; index < elements.size(); index++)
    {
        if (!elements[index].tracked && elements[index - 1].tracked)
        {
            elements[index].offset = elements[index - 1].offset;
            elements[index].easing = elements[index - 1].easing;
            elements[index].tracked = true;
        }
    }
    for (size_t index = elements.size(); index > 1; index--)
    {
        if (!elements[index - 2].tracked && elements[index - 1].tracked)
        {
            elements[index - 2].offset = elements[index - 1].offset;
            elements[index - 2].easing = elements[index - 1].easing;
            elements[index - 2].tracked = true;
        }
    }

    UIScrollView *scrollView = _scrollView;
    CGFloat boundsPosition = scrollView.bounds.origin.y;
    CGFloat distance = boundsPosition - _previousBoundsPosition - referenceShift;
    bool followsScrolling = foundReference && (scrollView.tracking || scrollView.dragging || scrollView.decelerating);
    _anchorPosition += referenceShift;
    if (_hasTargetOffset)
        _targetOffset += referenceShift;
    if (!foundReference || ABS(distance) > scrollView.bounds.size.height)
    {
        for (size_t index = 0; index < elements.size(); index++)
            elements[index].offset = 0.0f;
        followsScrolling = false;
    }
    _previousBoundsPosition = boundsPosition;
    _viewportHeight = scrollView.bounds.size.height;
    *displacement = followsScrolling ? distance : 0.0f;
}

- (CGFloat)consumeElapsedFrames
{
    CFTimeInterval frameDuration = _displayLink != nil ? _displayLink.duration * MAX(1, _displayLink.frameInterval) : 0.0;
    CFTimeInterval timestamp = _displayLink != nil ? _displayLink.timestamp : 0.0;
    if (timestamp <= DBL_EPSILON || frameDuration <= DBL_EPSILON)
    {
        _previousTimestamp = 0.0;
        return 1.0f;
    }
    CGFloat frames = _previousTimestamp <= DBL_EPSILON ? 1.0f : (CGFloat)((timestamp - _previousTimestamp) / frameDuration);
    _previousTimestamp = timestamp;
    return ABS(1.0f - frames) < TGMessagesScrollFrameTolerance ? 1.0f : MAX(0.0f, frames);
}

- (bool)advanceByDisplacement:(CGFloat)displacement frames:(CGFloat)frames
{
    CGFloat scale = TGScreenScaling();
    CGFloat restingDistance = 0.25f / scale;
    CGFloat distance = ABS(displacement);
    bool reversed = displacement > 0.0f;
    bool resting = true;
    size_t count = _elements.size();
    TGMessagesScrollElement *previous = NULL;
    CGFloat previousPosition = 0.0f;
    for (size_t step = 0; step < count; step++)
    {
        TGMessagesScrollElement &element = _elements[reversed ? count - 1 - step : step];
        CGFloat target = element.frame.origin.y;
        CGFloat position = target + element.offset + displacement;
        if (frames > FLT_EPSILON)
        {
            CGFloat rate = 1.0f - element.easing;
            CGFloat change = rate * (target - position) / frames;
            if (rate < 1.0f - FLT_EPSILON)
                change *= (1.0f - (CGFloat)pow(rate, frames)) / element.easing;
            position += change;
        }
        if (distance > TGMessagesScrollRoundingDistance)
            position = (CGFloat)std::floor(position * scale + 0.5f) / scale;

        if (ABS(position - target) < restingDistance)
            position = target;
        else
            resting = false;

        if (previous != NULL)
        {
            if (reversed)
            {
                CGFloat spacing = previous->frame.origin.y - CGRectGetMaxY(element.frame);
                position = MIN(position, previousPosition - element.frame.size.height - MIN(spacing, TGMessagesScrollMinimumSpacing));
            }
            else
            {
                CGFloat spacing = target - CGRectGetMaxY(previous->frame);
                position = MAX(position, previousPosition + previous->frame.size.height + MIN(spacing, TGMessagesScrollMinimumSpacing));
            }
        }

        if (distance > TGMessagesScrollEasingDistance)
            element.easing = [self easingForElement:element];
        [self setOffset:position - target forElement:element];
        previous = &element;
        previousPosition = position;
    }
    return resting;
}

- (void)updateElements:(std::vector<TGMessagesScrollElement> &)elements
{
    std::sort(elements.begin(), elements.end(), TGMessagesScrollElementPrecedes);
    CGFloat displacement = 0.0f;
    [self inheritStateForElements:elements displacement:&displacement];
    _elements = elements;

    bool resting = ABS(displacement) < FLT_EPSILON;
    for (size_t index = 0; resting && index < _elements.size(); index++)
        resting = ABS(_elements[index].offset) < FLT_EPSILON;
    if (resting)
    {
        [self stopDisplayLink];
        return;
    }

    [self applyDisplacement:displacement];
}

- (void)applyDisplacement:(CGFloat)displacement
{
    bool animationsEnabled = [UIView areAnimationsEnabled];
    [UIView setAnimationsEnabled:false];
    bool resting = [self advanceByDisplacement:displacement frames:[self consumeElapsedFrames]];
    [UIView setAnimationsEnabled:animationsEnabled];
    if (resting)
        [self stopDisplayLink];
    else
        [self startDisplayLink];
}

- (void)startDisplayLink
{
    if (_displayLink != nil)
        return;
    _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(displayLinkFired:)];
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stopDisplayLink
{
    [_displayLink invalidate];
    _displayLink = nil;
    _previousTimestamp = 0.0;
}

- (void)displayLinkFired:(CADisplayLink *)__unused displayLink
{
    UIScrollView *scrollView = _scrollView;
    if (scrollView == nil || scrollView.window == nil)
    {
        [self reset];
        return;
    }
    if (ABS(scrollView.bounds.origin.y - _previousBoundsPosition) > FLT_EPSILON)
        return;
    [self applyDisplacement:0.0f];
    [TGMessagesBubbleView updateGradients];
}

- (void)reset
{
    [self restoreElements];
    _elements.clear();
    [self stopDisplayLink];
    _previousBoundsPosition = _scrollView.bounds.origin.y;
}

@end
