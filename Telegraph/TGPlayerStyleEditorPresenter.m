#import "TGPlayerStyleEditorPresenter.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPlayerStyleEditorView.h"

static const NSTimeInterval TGPlayerStyleEditorPresentDuration = 0.42;
static const CGFloat TGPlayerStyleEditorMinimumHeight = 320.0f;
static const CGFloat TGPlayerStyleEditorMaximumWidth = 600.0f;
static const CGFloat TGPlayerStyleEditorCompactLandscapeHeight = 600.0f;
static const CGFloat TGPlayerStylePreviewReserve = 240.0f;
static const CGFloat TGPlayerStylePreviewTop = 8.0f;
static const CGFloat TGPlayerStylePreviewVerticalMargins = 20.0f;
static const CGFloat TGPlayerStylePreviewHorizontalMargins = 32.0f;
static const CGFloat TGPlayerStylePreviewMinimumScale = 0.2f;
static const CGFloat TGPlayerStylePreviewRadius = 26.0f;

@interface TGPlayerStyleEditorPresenter ()
{
    __weak UIView *_containerView;
    __weak UIView *_overlayView;
    UIView *_previewView;
    UIView *_backdropView;
    UIControl *_previewControl;
}

@end

@implementation TGPlayerStyleEditorPresenter

- (instancetype)initWithContainerView:(UIView *)containerView previewView:(UIView *)previewView overlayView:(UIView *)overlayView editorView:(TGPlayerStyleEditorView *)editorView
{
    self = [super init];
    if (self != nil)
    {
        _containerView = containerView;
        _previewView = previewView;
        _overlayView = overlayView;
        _editorView = editorView;

        _backdropView = [[UIView alloc] init];
        _previewControl = [[UIControl alloc] init];
        [_previewControl addTarget:self action:@selector(previewPressed:withEvent:) forControlEvents:UIControlEventTouchUpInside];

        __weak TGPlayerStyleEditorPresenter *weakSelf = self;
        editorView.donePressed = ^
        {
            [weakSelf dismiss];
        };
    }
    return self;
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self layout];
}

- (void)setBackdropColor:(UIColor *)backdropColor borderColor:(UIColor *)borderColor
{
    _backdropView.backgroundColor = backdropColor;
    _previewView.layer.borderColor = borderColor.CGColor;
}

- (bool)besidePreview
{
    CGSize size = _containerView.bounds.size;
    return size.width > size.height && size.height < TGPlayerStyleEditorCompactLandscapeHeight;
}

- (CGRect)editorFrame
{
    CGSize size = _containerView.bounds.size;
    if ([self besidePreview])
    {
        CGFloat x = (CGFloat)floor(size.width / 2.0f);
        return CGRectMake(x, 0.0f, size.width - x, size.height);
    }
    CGFloat width = MIN(size.width, TGPlayerStyleEditorMaximumWidth);
    CGFloat height = (CGFloat)floor(MAX(TGPlayerStyleEditorMinimumHeight, MIN(size.height - TGPlayerStylePreviewReserve, size.height / 2.0f)));
    return CGRectMake((CGFloat)floor((size.width - width) / 2.0f), size.height - height, width, height);
}

- (CGRect)hiddenEditorFrame
{
    CGRect frame = [self editorFrame];
    if ([self besidePreview])
        return CGRectOffset(frame, frame.size.width, 0.0f);
    return CGRectOffset(frame, 0.0f, frame.size.height);
}

- (CGRect)previewFrame
{
    CGSize size = _containerView.bounds.size;
    CGRect editorFrame = [self editorFrame];
    bool beside = [self besidePreview];
    CGFloat left = beside ? _safeAreaInset.left : 0.0f;
    CGFloat areaWidth = (beside ? editorFrame.origin.x : size.width) - left;
    CGFloat areaHeight = beside ? size.height - _safeAreaInset.bottom : editorFrame.origin.y;
    CGFloat scale = MIN((areaHeight - _safeAreaInset.top - TGPlayerStylePreviewVerticalMargins) / size.height, (areaWidth - TGPlayerStylePreviewHorizontalMargins) / size.width);
    scale = MAX(TGPlayerStylePreviewMinimumScale, scale);
    CGSize previewSize = CGSizeMake(size.width * scale, size.height * scale);
    CGFloat y = _safeAreaInset.top + TGPlayerStylePreviewTop;
    if (beside)
        y = MAX(y, _safeAreaInset.top + (areaHeight - _safeAreaInset.top - previewSize.height) / 2.0f);
    return CGRectMake(left + (areaWidth - previewSize.width) / 2.0f, y, previewSize.width, previewSize.height);
}

- (void)layout
{
    UIView *containerView = _containerView;
    if (_editorView.superview == nil || containerView == nil)
        return;
    CGRect bounds = containerView.bounds;
    CGRect previewFrame = _editing ? [self previewFrame] : bounds;
    CGFloat scale = bounds.size.width > 0.0f ? previewFrame.size.width / bounds.size.width : 1.0f;
    _previewView.bounds = CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height);
    _previewView.center = CGPointMake(CGRectGetMidX(previewFrame), CGRectGetMidY(previewFrame));
    _previewView.transform = CGAffineTransformMakeScale(scale, scale);
    _previewView.layer.cornerRadius = _editing ? TGPlayerStylePreviewRadius / scale : 0.0f;
    _previewView.layer.borderWidth = _editing ? 1.0f / scale : 0.0f;
    _previewView.layer.masksToBounds = true;
    _backdropView.frame = bounds;
    _previewControl.frame = previewFrame;

    bool beside = [self besidePreview];
    _editorView.safeAreaInset = UIEdgeInsetsMake(beside ? _safeAreaInset.top : 0.0f, 0.0f, _safeAreaInset.bottom, beside ? _safeAreaInset.right : 0.0f);
    _editorView.frame = _editing ? [self editorFrame] : [self hiddenEditorFrame];
}

- (void)present
{
    UIView *containerView = _containerView;
    if (containerView == nil || _editorView.superview != nil)
        return;
    [containerView insertSubview:_backdropView belowSubview:_previewView];
    UIView *overlayView = _overlayView;
    if (overlayView != nil)
    {
        [containerView insertSubview:_previewControl belowSubview:overlayView];
        [containerView insertSubview:_editorView belowSubview:overlayView];
    }
    else
    {
        [containerView addSubview:_previewControl];
        [containerView addSubview:_editorView];
    }
    [self layout];
    [_editorView layoutIfNeeded];
    [self animateShown:true completion:nil];
}

- (void)dismiss
{
    if (!_editing)
        return;
    if (_willDismiss != nil)
        _willDismiss();
    [self animateShown:false completion:^
    {
        [self finishDismissal];
    }];
}

- (void)finishDismissal
{
    [_editorView removeFromSuperview];
    [_backdropView removeFromSuperview];
    [_previewControl removeFromSuperview];
    if (_previewView.superview == _containerView)
        _previewView.layer.masksToBounds = false;
    if (_didDismiss != nil)
        _didDismiss();
}

- (void)animateShown:(bool)shown completion:(void (^)(void))completion
{
    NSArray *keyPaths = @[@"position", @"transform", @"cornerRadius", @"borderWidth"];
    CALayer *previewLayer = _previewView.layer;
    CALayer *editorLayer = _editorView.layer;
    NSMutableDictionary *fromValues = [[NSMutableDictionary alloc] init];
    for (NSString *keyPath in keyPaths)
        fromValues[keyPath] = [previewLayer valueForKeyPath:keyPath];
    NSValue *fromEditorPosition = [NSValue valueWithCGPoint:editorLayer.position];

    _editing = shown;
    _editorView.userInteractionEnabled = shown;
    [self layout];

    CAMediaTimingFunction *timing = [CAMediaTimingFunction functionWithControlPoints:0.2f :0.0f :0.0f :1.0f];
    for (NSString *keyPath in keyPaths)
        [self animateLayer:previewLayer keyPath:keyPath fromValue:fromValues[keyPath] timing:timing completion:nil];
    [self animateLayer:editorLayer keyPath:@"position" fromValue:fromEditorPosition timing:timing completion:completion];
}

- (void)animateLayer:(CALayer *)layer keyPath:(NSString *)keyPath fromValue:(id)fromValue timing:(CAMediaTimingFunction *)timing completion:(void (^)(void))completion
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
    animation.fromValue = fromValue;
    animation.toValue = [layer valueForKeyPath:keyPath];
    animation.duration = TGPlayerStyleEditorPresentDuration;
    animation.timingFunction = timing;
    if (completion != nil)
    {
        TGAnimationBlockDelegate *delegate = [[TGAnimationBlockDelegate alloc] initWithLayer:layer];
        delegate.completion = ^(__unused BOOL finished)
        {
            completion();
        };
        animation.delegate = delegate;
    }
    [layer addAnimation:animation forKey:[@"editor." stringByAppendingString:keyPath]];
}

- (void)previewPressed:(__unused UIControl *)control withEvent:(UIEvent *)event
{
    if (_elementAtPoint == nil)
        return;
    NSString *element = _elementAtPoint([[event.allTouches anyObject] locationInView:_previewView]);
    if (element != nil)
        [_editorView revealElement:element];
}

@end
