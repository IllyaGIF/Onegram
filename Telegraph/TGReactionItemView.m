#import "TGReactionItemView.h"

#import "TGAnimatedStickerView.h"
#import "TGMessageReactionGlyphView.h"
#import "TGReactionAnimations.h"
#import "TGReactionCatalog.h"

static const NSTimeInterval TGReactionItemAppearDuration = 0.4;
static const NSTimeInterval TGReactionItemAppearLoadingTimeout = 0.15;

@implementation TGReactionItemView
{
    UIView *_contentView;
    TGMessageReactionGlyphView *_glyphView;
    TGAnimatedStickerView *_stillView;
    TGAnimatedStickerView *_appearView;
    bool _appeared;
}

- (instancetype)initWithReaction:(NSString *)reaction side:(CGFloat)side renderScale:(CGFloat)renderScale animatesAppearance:(bool)animatesAppearance
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, side, side)];
    if (self != nil)
    {
        _reaction = [reaction copy];
        _side = side;
        _contentView = [[UIView alloc] initWithFrame:self.bounds];
        _contentView.userInteractionEnabled = false;
        [self addSubview:_contentView];

        _glyphView = [[TGMessageReactionGlyphView alloc] initWithFrame:self.bounds];
        _glyphView.reaction = reaction;
        [_contentView addSubview:_glyphView];
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = _glyphView.accessibilityLabel;

        TGReactionEntry *entry = [TGReactionCatalog entryForReaction:reaction];
        if (entry.selectAnimation != nil)
        {
            _stillView = [self stickerViewWithSide:side * renderScale];
            _stillView.transform = CGAffineTransformMakeScale(1.0f / renderScale, 1.0f / renderScale);
            __weak TGReactionItemView *weakSelf = self;
            _stillView.readyBlock = ^
            {
                __strong TGReactionItemView *strongSelf = weakSelf;
                if (strongSelf != nil)
                    strongSelf->_glyphView.hidden = true;
            };
            [_stillView setDocument:entry.selectAnimation placeholderUri:nil];
        }
        if (animatesAppearance && entry.appearAnimation != nil && [TGReactionCatalog animationsEnabled])
        {
            _appearView = [self stickerViewWithSide:side];
            _appearView.hidden = true;
            [_appearView setDocument:entry.appearAnimation placeholderUri:nil];
        }
        if (animatesAppearance)
            [self setStillContentHidden:true];
        else
            _appeared = true;
    }
    return self;
}

- (TGAnimatedStickerView *)stickerViewWithSide:(CGFloat)side
{
    TGAnimatedStickerView *stickerView = [[TGAnimatedStickerView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, side, side)];
    stickerView.center = CGPointMake(_side / 2.0f, _side / 2.0f);
    stickerView.playing = false;
    stickerView.loops = false;
    stickerView.ignoresPlayingLimit = true;
    [_contentView addSubview:stickerView];
    return stickerView;
}

- (void)setPlaceholderColor:(UIColor *)placeholderColor
{
    _placeholderColor = placeholderColor;
    _glyphView.placeholderColor = placeholderColor;
}

- (void)setStillContentHidden:(bool)hidden
{
    _stillView.hidden = hidden;
    _glyphView.hidden = hidden || _stillView.contentReady;
}

- (void)finishAppearance
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(springIn) object:nil];
    [_appearView removeFromSuperview];
    _appearView = nil;
    [self setStillContentHidden:false];
}

- (void)appearAnimated:(bool)animated
{
    if (_appeared)
        return;
    _appeared = true;
    if (!animated)
        [self finishAppearance];
    else if (_appearView == nil)
        [self springIn];
    else if (_appearView.contentReady)
        [self playAppearAnimation];
    else
    {
        __weak TGReactionItemView *weakSelf = self;
        _appearView.readyBlock = ^
        {
            [weakSelf playAppearAnimation];
        };
        [self performSelector:@selector(springIn) withObject:nil afterDelay:TGReactionItemAppearLoadingTimeout];
    }
}

- (void)playAppearAnimation
{
    if (_appearView == nil || !_appearView.hidden)
        return;
    if (!_appearView.framesComplete)
    {
        [self springIn];
        return;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(springIn) object:nil];
    __weak TGReactionItemView *weakSelf = self;
    _appearView.playbackFinished = ^
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [weakSelf finishAppearance];
        });
    };
    _appearView.hidden = false;
    [_appearView restart];
}

- (void)springIn
{
    [self finishAppearance];
    TGReactionAnimateSpring(_contentView.layer, @"transform.scale", @0.01f, @1.0f, TGReactionSpringDamping, TGReactionItemAppearDuration, 0.0);
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window == nil && _appeared && _appearView != nil)
        [self finishAppearance];
}

@end
