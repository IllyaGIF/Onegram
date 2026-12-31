#import "TGReactionPickerView.h"

#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramUI/Current/OGCurrentGlassView.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessageReactionsLayout.h"
#import "TGReactionAnimations.h"
#import "TGReactionCatalog.h"
#import "TGReactionItemView.h"

typedef struct
{
    CGFloat height;
    CGFloat sideInset;
    CGFloat spacing;
    CGFloat itemSide;
    bool adaptsItemSide;
    CGFloat expandSide;
    CGFloat expandInset;
    CGFloat largeTailSide;
    CGFloat largeTailOverlap;
    CGFloat smallTailSide;
    CGFloat smallTailOverlap;
    CGFloat smallTailGap;
    bool keepsTailExpanded;
} TGReactionPickerMetrics;

static const NSUInteger TGReactionPickerMaximumSlotCount = 8;
static const NSUInteger TGReactionPickerSlidingLimit = 16;
static const NSUInteger TGReactionPickerPreviewedCount = 7;
static const CGFloat TGReactionPickerSlidingVisibleCount = 6.5f;
static const CGFloat TGReactionPickerExternalInset = 4.0f;
static const CGFloat TGReactionPickerCornerRadius = 23.0f;
static const CGFloat TGReactionPickerPendingWidth = 180.0f;
static const CGFloat TGReactionPickerExpandedHeight = 300.0f;
static const CGFloat TGReactionPickerMinimizedScale = 0.9f;
static const CGFloat TGReactionPickerChosenScale = 0.8f;
static const CGFloat TGReactionPickerTouchInset = 8.0f;
static const CGFloat TGReactionPickerGridSpacing = 9.0f;
static const CGFloat TGReactionPickerGridSectionSpacing = 18.0f;
static const CGFloat TGReactionPickerGridHeaderHeight = 24.0f;
static const CGFloat TGReactionPickerGridHeaderInset = 16.0f;
static const CGFloat TGReactionPickerGridChosenRadius = 8.0f;
static const CGFloat TGReactionPickerMinimumItemSpacing = 2.0f;
static const CGFloat TGReactionPickerCompressionDistance = 100.0f;
static const CGFloat TGReactionPickerCompressionExpandDistance = 90.0f;
static const CGFloat TGReactionPickerCompressionExtension = 20.0f;
static const NSTimeInterval TGReactionPickerPressDelay = 0.2;
static const NSTimeInterval TGReactionPickerPressDuration = 0.5;

static TGReactionPickerMetrics TGReactionPickerMetricsForLayout(TGReactionPickerLayout layout)
{
    TGReactionPickerMetrics metrics;
    bool android = layout == TGReactionPickerLayoutAndroid;
    metrics.height = android ? 56.0f : 46.0f;
    metrics.sideInset = android ? 12.0f : 6.0f;
    metrics.spacing = android ? 12.0f : 8.0f;
    metrics.itemSide = android ? 32.0f : 36.0f;
    metrics.adaptsItemSide = !android;
    metrics.expandSide = android ? 40.0f : 30.0f;
    metrics.expandInset = android ? 8.0f : 9.0f;
    metrics.largeTailSide = android ? 12.0f : 16.0f;
    metrics.largeTailOverlap = android ? 4.0f : 8.0f;
    metrics.smallTailSide = android ? 6.0f : 8.0f;
    metrics.smallTailOverlap = android ? 0.0f : 3.0f;
    metrics.smallTailGap = android ? 1.0f : 2.0f;
    metrics.keepsTailExpanded = !android;
    return metrics;
}

static CGFloat TGReactionPickerUsableWidth(TGReactionPickerMetrics metrics, CGFloat containerWidth)
{
    if (metrics.adaptsItemSide)
        return containerWidth - (metrics.sideInset + TGReactionPickerExternalInset) * 2.0f - metrics.spacing;
    return containerWidth - metrics.sideInset * 2.0f + metrics.spacing;
}

static NSUInteger TGReactionPickerColumnCount(TGReactionPickerMetrics metrics, CGFloat containerWidth, CGFloat itemSide)
{
    return (NSUInteger)MAX(1.0f, CGFloor(TGReactionPickerUsableWidth(metrics, containerWidth) / (itemSide + metrics.spacing)));
}

static CGFloat TGReactionPickerItemSide(TGReactionPickerMetrics metrics, CGFloat containerWidth)
{
    if (!metrics.adaptsItemSide || TGReactionPickerColumnCount(metrics, containerWidth, metrics.itemSide) >= TGReactionPickerMaximumSlotCount)
        return metrics.itemSide;
    return MAX(1.0f, CGFloor((TGReactionPickerUsableWidth(metrics, containerWidth) - TGReactionPickerMaximumSlotCount * metrics.spacing) / TGReactionPickerMaximumSlotCount));
}

@interface TGReactionPickerView () <UIGestureRecognizerDelegate, UIScrollViewDelegate>
@end

@implementation TGReactionPickerView
{
    TGReactionPickerMetrics _metrics;
    UIColor *_textColor;
    UIView *_shadowView;
    UIView *_surfaceView;
    OGCurrentGlassView *_surfaceGlass;
    UIView *_largeTail;
    UIView *_smallTail;
    UIView *_clipView;
    UIScrollView *_stripView;
    UIView *_previewContainer;
    UIView *_expandView;
    UIImageView *_expandImageView;
    UIScrollView *_gridView;

    NSArray *_reactions;
    NSArray *_sections;
    NSSet *_chosenKeys;
    bool _customReactionsAvailable;

    CGFloat _itemSide;
    NSUInteger _slotCount;
    NSUInteger _columnCount;
    bool _expandable;
    NSMutableArray *_itemViews;
    NSMutableArray *_selectionViews;
    bool _appeared;

    NSMutableArray *_gridReactions;
    NSMutableArray *_gridFrames;
    NSMutableDictionary *_gridItemViews;
    CGSize _gridSize;
    bool _gridAppearancePending;
    UIImageView *_customReactionView;

    NSUInteger _highlightedIndex;
    CGFloat _compression;
    CGFloat _extension;
    CGFloat _panOriginX;
    UILongPressGestureRecognizer *_pressRecognizer;
    UIPanGestureRecognizer *_expandRecognizer;
}

+ (CGFloat)itemSideForLayout:(TGReactionPickerLayout)layout containerWidth:(CGFloat)containerWidth
{
    return TGReactionPickerItemSide(TGReactionPickerMetricsForLayout(layout), containerWidth);
}

- (instancetype)initWithLayout:(TGReactionPickerLayout)layout surfaceColor:(UIColor *)surfaceColor textColor:(UIColor *)textColor glassFactory:(OGCurrentGlassView *(^)(void))glassFactory
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _metrics = TGReactionPickerMetricsForLayout(layout);
        _textColor = textColor;
        _itemSide = _metrics.itemSide;
        _highlightedIndex = NSNotFound;
        _itemViews = [[NSMutableArray alloc] init];
        _selectionViews = [[NSMutableArray alloc] init];
        self.backgroundColor = [UIColor clearColor];

        _shadowView = [[UIView alloc] init];
        _shadowView.userInteractionEnabled = false;
        [self addSubview:_shadowView];
        _smallTail = [self tailWithSide:_metrics.smallTailSide surfaceColor:surfaceColor glassFactory:glassFactory];
        _largeTail = [self tailWithSide:_metrics.largeTailSide surfaceColor:surfaceColor glassFactory:glassFactory];

        _surfaceView = [[UIView alloc] init];
        _surfaceView.userInteractionEnabled = false;
        _surfaceView.clipsToBounds = true;
        [self addSubview:_surfaceView];
        if (glassFactory != nil)
        {
            _surfaceGlass = glassFactory();
            [_surfaceView addSubview:_surfaceGlass];
        }
        else
            _surfaceView.backgroundColor = surfaceColor;

        _clipView = [[UIView alloc] init];
        _clipView.clipsToBounds = true;
        [self addSubview:_clipView];
        _stripView = [self scrollView];
        [_clipView addSubview:_stripView];

        _expandView = [[UIView alloc] init];
        _expandView.backgroundColor = [textColor colorWithAlphaComponent:layout == TGReactionPickerLayoutAndroid ? 0.12f : 0.3f];
        _expandView.isAccessibilityElement = true;
        _expandView.accessibilityTraits = UIAccessibilityTraitButton;
        _expandView.accessibilityLabel = TGLocalized(@"Common.More");
        _expandImageView = [[UIImageView alloc] init];
        _expandImageView.contentMode = UIViewContentModeCenter;
        [_expandView addSubview:_expandImageView];
        [_clipView addSubview:_expandView];

        _previewContainer = [[UIView alloc] init];
        _previewContainer.userInteractionEnabled = false;
        [self addSubview:_previewContainer];

        UITapGestureRecognizer *tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapRecognized:)];
        tapRecognizer.delegate = self;
        [self addGestureRecognizer:tapRecognizer];
        _pressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressRecognized:)];
        _pressRecognizer.minimumPressDuration = TGReactionPickerPressDelay;
        _pressRecognizer.delegate = self;
        [self addGestureRecognizer:_pressRecognizer];
        _expandRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(expandPanRecognized:)];
        _expandRecognizer.delegate = self;
        [self addGestureRecognizer:_expandRecognizer];
    }
    return self;
}

- (void)dealloc
{
    _gridView.delegate = nil;
    for (UIGestureRecognizer *recognizer in self.gestureRecognizers)
        recognizer.delegate = nil;
}

- (UIView *)tailWithSide:(CGFloat)side surfaceColor:(UIColor *)surfaceColor glassFactory:(OGCurrentGlassView *(^)(void))glassFactory
{
    UIView *tail = nil;
    if (glassFactory != nil)
    {
        OGCurrentGlassView *glass = glassFactory();
        glass.cornerRadius = side / 2.0f;
        tail = glass;
    }
    else
    {
        tail = [[UIView alloc] init];
        tail.backgroundColor = surfaceColor;
        tail.layer.cornerRadius = side / 2.0f;
    }
    tail.userInteractionEnabled = false;
    [self addSubview:tail];
    return tail;
}

- (UIScrollView *)scrollView
{
    UIScrollView *scrollView = [[UIScrollView alloc] init];
    scrollView.backgroundColor = [UIColor clearColor];
    scrollView.showsVerticalScrollIndicator = false;
    scrollView.showsHorizontalScrollIndicator = false;
    scrollView.scrollsToTop = false;
    return scrollView;
}

- (void)setExpandImage:(UIImage *)expandImage
{
    _expandImage = expandImage;
    _expandImageView.image = expandImage;
}

- (void)setPendingView:(UIView *)pendingView
{
    [_pendingView removeFromSuperview];
    _pendingView = pendingView;
    if (pendingView != nil)
        [_clipView addSubview:pendingView];
}

- (void)setReactions:(NSArray *)reactions chosenReactions:(NSArray *)chosenReactions customReactionsAvailable:(bool)customReactionsAvailable
{
    _loaded = true;
    _reactions = [reactions copy];
    NSMutableSet *chosenKeys = [[NSMutableSet alloc] init];
    for (NSString *reaction in chosenReactions)
    {
        NSString *key = [TGMessageReactionItem keyForReaction:reaction];
        if (key != nil)
            [chosenKeys addObject:key];
    }
    _chosenKeys = chosenKeys;
    _customReactionsAvailable = customReactionsAvailable;
    self.pendingView = nil;
    _slotCount = 0;
    [self setNeedsLayout];
}

- (void)setSections:(NSArray *)sections
{
    _sections = [sections copy];
    if (_gridView != nil)
        [self rebuildGrid];
}

- (bool)isChosenReaction:(NSString *)reaction
{
    NSString *key = [TGMessageReactionItem keyForReaction:reaction];
    return key != nil && [_chosenKeys containsObject:key];
}

#pragma mark - Size

- (CGFloat)collapsedHeight
{
    return _metrics.height;
}

- (void)updateSlotsForContainerWidth:(CGFloat)containerWidth
{
    CGFloat itemSide = TGReactionPickerItemSide(_metrics, containerWidth);
    NSUInteger columnCount = MIN(TGReactionPickerColumnCount(_metrics, containerWidth, itemSide), TGReactionPickerMaximumSlotCount);
    bool expandable = _customReactionsAvailable || _reactions.count > (_metrics.adaptsItemSide ? TGReactionPickerSlidingLimit : columnCount);
    NSUInteger slotCount = expandable ? MIN(_reactions.count + 1, columnCount) : _reactions.count;
    if (fabs(itemSide - _itemSide) < FLT_EPSILON && columnCount == _columnCount && expandable == _expandable && slotCount == _slotCount)
        return;
    _itemSide = itemSide;
    _columnCount = columnCount;
    _expandable = expandable;
    _slotCount = slotCount;
    [self rebuildStrip];
    if (_gridView != nil)
        [self rebuildGrid];
}

- (CGFloat)widthForItemCount:(CGFloat)itemCount
{
    return CGFloor(itemCount * _itemSide + MAX(0.0f, itemCount - 1.0f) * _metrics.spacing + _metrics.sideInset * 2.0f);
}

- (CGSize)sizeForContainerWidth:(CGFloat)containerWidth maximumHeight:(CGFloat)maximumHeight
{
    if (!_loaded)
        return _pendingView == nil ? CGSizeZero : CGSizeMake(MIN(TGReactionPickerPendingWidth, containerWidth), _metrics.height);
    if (_reactions.count == 0 && !_customReactionsAvailable)
        return CGSizeZero;
    [self updateSlotsForContainerWidth:containerWidth];
    CGFloat maximumWidth = _metrics.adaptsItemSide ? containerWidth - _metrics.sideInset * 2.0f : containerWidth;
    if (_expanded)
        return CGSizeMake(MIN(maximumWidth, [self widthForItemCount:_columnCount]), MIN(MAX(_metrics.height, maximumHeight), MIN(TGReactionPickerExpandedHeight, [self gridContentHeight])));
    CGFloat visibleCount = _slotCount;
    if (!_expandable)
        visibleCount = MIN(visibleCount, _metrics.adaptsItemSide ? TGReactionPickerSlidingVisibleCount : (CGFloat)_columnCount);
    return CGSizeMake(MIN(maximumWidth, [self widthForItemCount:visibleCount]), _metrics.height);
}

#pragma mark - Strip

- (UIView *)selectionViewWithRadius:(CGFloat)radius
{
    UIView *selectionView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _itemSide, _itemSide)];
    selectionView.userInteractionEnabled = false;
    selectionView.backgroundColor = [_textColor colorWithAlphaComponent:0.12f];
    selectionView.layer.cornerRadius = radius;
    return selectionView;
}

- (void)rebuildStrip
{
    for (NSArray *views in @[_itemViews, _selectionViews])
    {
        for (UIView *view in views)
            [view removeFromSuperview];
    }
    [_itemViews removeAllObjects];
    [_selectionViews removeAllObjects];
    _highlightedIndex = NSNotFound;
    bool animatesAppearance = !_appeared && !_staticContents;
    for (NSUInteger index = 0; index < MIN(_slotCount, _reactions.count); index++)
    {
        NSString *reaction = _reactions[index];
        TGReactionItemView *itemView = [[TGReactionItemView alloc] initWithReaction:reaction side:_itemSide renderScale:2.0f animatesAppearance:animatesAppearance];
        itemView.placeholderColor = [_textColor colorWithAlphaComponent:0.12f];
        if ([self isChosenReaction:reaction])
        {
            UIView *selectionView = [self selectionViewWithRadius:_itemSide / 2.0f];
            selectionView.tag = (NSInteger)index;
            [_selectionViews addObject:selectionView];
            [_stripView addSubview:selectionView];
            itemView.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitSelected;
        }
        [_itemViews addObject:itemView];
        [_stripView addSubview:itemView];
    }
    _expandView.hidden = !_expandable;
    [self setNeedsLayout];
}

- (CGFloat)minimizedHeight
{
    return _highlightedIndex == NSNotFound ? _metrics.height : CGFloor(_metrics.height * TGReactionPickerMinimizedScale);
}

- (void)layoutStrip
{
    bool highlighting = _highlightedIndex != NSNotFound;
    CGFloat contentHeight = [self minimizedHeight];
    CGFloat contentTop = _metrics.height - contentHeight;
    CGFloat visibleCount = MIN(TGReactionPickerPreviewedCount, _reactions.count);
    CGFloat visibleWidth = visibleCount * _itemSide + (visibleCount - 1.0f) * _metrics.spacing;
    CGFloat highlightedSide = CGFloor(_itemSide * 1.5f);
    CGFloat remainingSide = visibleCount > 1.0f ? CGFloor((visibleWidth - highlightedSide - (visibleCount - 2.0f) * _metrics.spacing) / (visibleCount - 1.0f)) : _itemSide;
    CGFloat spacing = TGReactionPickerMinimumItemSpacing + (1.0f - _compression) * (_metrics.spacing - TGReactionPickerMinimumItemSpacing);

    CGFloat x = _metrics.sideInset;
    for (NSUInteger index = 0; index < _itemViews.count; index++)
    {
        TGReactionItemView *itemView = _itemViews[index];
        bool highlighted = highlighting && index == _highlightedIndex;
        CGFloat slotSide = !highlighting ? _itemSide : (highlighted ? highlightedSide : remainingSide);
        CGPoint center = CGPointMake(x + slotSide / 2.0f, contentTop + CGFloor((contentHeight - slotSide) / 2.0f) + slotSide / 2.0f);
        CGFloat contentSide = slotSide;
        x += slotSide + spacing;
        if (highlighted)
        {
            contentSide = CGFloor(_itemSide * 2.0f);
            center.y = contentTop + CGFloor((contentHeight - _itemSide) / 2.0f) + _itemSide + 4.0f - contentSide / 2.0f;
        }
        CGFloat scale = contentSide / _itemSide;
        CGFloat alpha = 1.0f;
        if (_expandable && index == _slotCount - 1)
        {
            center.x -= (1.0f - _compression) * slotSide * 0.5f;
            scale *= 0.001f * (1.0f - _compression) + _compression;
            alpha = MIN(_compression, 0.2f) / 0.2f;
        }
        bool chosen = [self isChosenReaction:itemView.reaction];
        itemView.center = center;
        itemView.transform = CGAffineTransformMakeScale(chosen && !highlighted ? scale * TGReactionPickerChosenScale : scale, chosen && !highlighted ? scale * TGReactionPickerChosenScale : scale);
        itemView.alpha = alpha;
        for (UIView *selectionView in _selectionViews)
        {
            if (selectionView.tag != (NSInteger)index)
                continue;
            selectionView.center = center;
            selectionView.transform = CGAffineTransformMakeScale(scale, scale);
            selectionView.alpha = alpha;
        }
    }

    CGFloat expandSide = highlighting ? CGFloor(_metrics.expandSide * TGReactionPickerMinimizedScale) : _metrics.expandSide;
    _expandView.frame = CGRectMake(self.bounds.size.width - expandSide - _metrics.expandInset, contentTop + CGFloor((contentHeight - expandSide) / 2.0f), expandSide, expandSide + _extension);
    _expandView.layer.cornerRadius = expandSide / 2.0f;
    _expandImageView.frame = CGRectMake(0.0f, _extension, expandSide, expandSide);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    if (size.width < 1.0f || size.height < 1.0f)
        return;
    CGFloat minimizedInset = _expanded ? 0.0f : _metrics.height - [self minimizedHeight];
    CGRect surfaceFrame = CGRectMake(0.0f, minimizedInset, size.width, size.height - minimizedInset + _extension);
    CGFloat cornerRadius = MIN(MAX(TGReactionPickerCornerRadius, _expanded ? 0.0f : _metrics.height / 2.0f), surfaceFrame.size.height / 2.0f);
    _surfaceView.frame = surfaceFrame;
    _surfaceView.layer.cornerRadius = cornerRadius;
    _surfaceGlass.frame = _surfaceView.bounds;
    _surfaceGlass.cornerRadius = cornerRadius;
    _shadowView.frame = surfaceFrame;
    _shadowView.hidden = _staticContents;
    if (!_staticContents)
        OGPlatformApplyRoundedViewShadow(_shadowView, [UIColor blackColor], 0.2f, 4.0f, CGSizeMake(0.0f, 1.0f), cornerRadius);
    _clipView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height + _extension);
    _clipView.layer.cornerRadius = cornerRadius;
    _pendingView.frame = _clipView.bounds;

    _largeTail.hidden = _expanded && !_metrics.keepsTailExpanded;
    _smallTail.hidden = _largeTail.hidden;
    CGRect largeTailFrame = CGRectMake(_tailX - CGFloor(_metrics.largeTailSide / 2.0f), CGRectGetMaxY(surfaceFrame) - _metrics.largeTailOverlap, _metrics.largeTailSide, _metrics.largeTailSide);
    _largeTail.frame = largeTailFrame;
    CGFloat smallTailX = _tailTurnsLeft ? CGRectGetMinX(largeTailFrame) + _metrics.smallTailOverlap - _metrics.smallTailSide : CGRectGetMaxX(largeTailFrame) - _metrics.smallTailOverlap;
    _smallTail.frame = CGRectMake(smallTailX, CGRectGetMaxY(largeTailFrame) + _metrics.smallTailGap, _metrics.smallTailSide, _metrics.smallTailSide);

    _stripView.frame = CGRectMake(0.0f, _extension / 2.0f, size.width, _metrics.height);
    _stripView.contentSize = CGSizeMake(_expandable ? size.width : [self widthForItemCount:_slotCount], _metrics.height);
    _stripView.scrollEnabled = _stripView.contentSize.width > size.width + 0.5f;
    _previewContainer.frame = _stripView.frame;
    _previewContainer.bounds = _stripView.bounds;
    [self layoutStrip];

    if (_gridView != nil)
    {
        [UIView performWithoutAnimation:^
        {
            _gridView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
            [self updateGridItems];
        }];
        if (_gridAppearancePending && _expanded)
        {
            _gridAppearancePending = false;
            [self animateGridAppearance];
        }
    }
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *hit = [super hitTest:point withEvent:event];
    return CGRectContainsPoint(_clipView.frame, point) ? hit : nil;
}

- (bool)pointIsInsideExpandView:(CGPoint)point inset:(CGFloat)inset
{
    return _expandable && !_expanded && CGRectContainsPoint(CGRectInset(_expandView.frame, -inset, -inset), point);
}

- (NSUInteger)selectableItemCount
{
    return _expandable ? MIN(_itemViews.count, _slotCount - 1) : _itemViews.count;
}

- (TGReactionItemView *)itemViewAtPoint:(CGPoint)point
{
    NSArray *itemViews = _expanded ? [_gridItemViews allValues] : [_itemViews subarrayWithRange:NSMakeRange(0, [self selectableItemCount])];
    for (NSNumber *inset in @[@0.0f, @(TGReactionPickerTouchInset)])
    {
        for (TGReactionItemView *itemView in itemViews)
        {
            CGRect frame = [itemView convertRect:itemView.bounds toView:self];
            if (CGRectContainsPoint(CGRectInset(frame, -[inset floatValue], -[inset floatValue]), point))
                return itemView;
        }
    }
    return nil;
}

#pragma mark - Highlight

- (void)performLayoutWithDuration:(NSTimeInterval)duration options:(UIViewAnimationOptions)options
{
    [UIView animateWithDuration:duration delay:0.0 options:options | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^
    {
        [self setNeedsLayout];
        [self layoutIfNeeded];
    } completion:^(BOOL finished)
    {
        if (finished)
            [self returnPreviewedItems];
    }];
}

- (void)returnPreviewedItems
{
    for (NSUInteger index = 0; index < _itemViews.count; index++)
    {
        UIView *itemView = _itemViews[index];
        if (index != _highlightedIndex && itemView.superview == _previewContainer)
            [_stripView addSubview:itemView];
    }
}

- (void)setHighlightedIndex:(NSUInteger)index duration:(NSTimeInterval)duration options:(UIViewAnimationOptions)options
{
    if (_highlightedIndex == index)
        return;
    _highlightedIndex = index;
    if (index != NSNotFound)
    {
        _previewContainer.bounds = _stripView.bounds;
        [_previewContainer addSubview:_itemViews[index]];
    }
    [self performLayoutWithDuration:duration options:options];
}

- (bool)highlightReactionAtPoint:(CGPoint)point
{
    if (!_loaded || _expanded || _staticContents || !CGRectContainsPoint(_stripView.frame, point) || [self pointIsInsideExpandView:point inset:20.0f])
    {
        [self setHighlightedIndex:NSNotFound duration:0.18 options:UIViewAnimationOptionCurveEaseInOut];
        return false;
    }
    NSUInteger closestIndex = NSNotFound;
    CGFloat closestDistance = CGFLOAT_MAX;
    CGFloat contentX = point.x + _stripView.contentOffset.x;
    for (NSUInteger index = 0; index < [self selectableItemCount]; index++)
    {
        CGFloat distance = (CGFloat)fabs(((UIView *)_itemViews[index]).center.x - contentX);
        if (distance < closestDistance)
        {
            closestDistance = distance;
            closestIndex = index;
        }
    }
    [self setHighlightedIndex:closestIndex duration:0.18 options:UIViewAnimationOptionCurveEaseInOut];
    return closestIndex != NSNotFound;
}

- (void)finishHighlightingAndSelect:(bool)select
{
    if (_highlightedIndex == NSNotFound)
        return;
    TGReactionItemView *itemView = _itemViews[_highlightedIndex];
    if (select)
        [self selectItemView:itemView large:false];
    else
        [self setHighlightedIndex:NSNotFound duration:0.18 options:UIViewAnimationOptionCurveEaseInOut];
}

- (void)selectItemView:(TGReactionItemView *)itemView large:(bool)large
{
    if (itemView != nil && self.reactionSelected != nil)
        self.reactionSelected(itemView, large);
}

#pragma mark - Gestures

- (void)tapRecognized:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateEnded || !_loaded)
        return;
    CGPoint point = [recognizer locationInView:self];
    if ([self pointIsInsideExpandView:point inset:0.0f])
    {
        if (self.expansionRequested != nil)
            self.expansionRequested();
        return;
    }
    if (_expanded && _customReactionView != nil && CGRectContainsPoint([_customReactionView convertRect:_customReactionView.bounds toView:self], point))
    {
        if (self.customReactionRequested != nil)
            self.customReactionRequested();
        return;
    }
    [self selectItemView:[self itemViewAtPoint:point] large:false];
}

- (void)cancelPress
{
    _pressRecognizer.enabled = false;
    _pressRecognizer.enabled = true;
}

- (void)completePress
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(completePress) object:nil];
    if (_highlightedIndex == NSNotFound)
        return;
    TGReactionItemView *itemView = _itemViews[_highlightedIndex];
    [self selectItemView:itemView large:true];
    [self cancelPress];
}

- (void)pressRecognized:(UILongPressGestureRecognizer *)recognizer
{
    CGPoint point = [recognizer locationInView:self];
    switch (recognizer.state)
    {
        case UIGestureRecognizerStateBegan:
        {
            TGReactionItemView *itemView = [self itemViewAtPoint:point];
            if (itemView == nil || [self isChosenReaction:itemView.reaction])
            {
                [self cancelPress];
                return;
            }
            if (_expanded)
            {
                [self selectItemView:itemView large:true];
                return;
            }
            [self setHighlightedIndex:[_itemViews indexOfObjectIdenticalTo:itemView] duration:TGReactionPickerPressDuration options:UIViewAnimationOptionCurveLinear];
            [self performSelector:@selector(completePress) withObject:nil afterDelay:TGReactionPickerPressDuration];
            break;
        }
        case UIGestureRecognizerStateChanged:
        {
            if (_highlightedIndex == NSNotFound)
                return;
            TGReactionItemView *itemView = _itemViews[_highlightedIndex];
            CGRect frame = [itemView convertRect:itemView.bounds toView:self];
            if (!CGRectContainsPoint(CGRectInset(frame, -TGReactionPickerTouchInset, -TGReactionPickerTouchInset), point))
                [self cancelPress];
            break;
        }
        case UIGestureRecognizerStateEnded:
            [self completePress];
            break;
        default:
            [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(completePress) object:nil];
            [self setHighlightedIndex:NSNotFound duration:0.3 options:TGReactionSpringAnimationOptions()];
            break;
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (!_loaded)
        return false;
    if (gestureRecognizer != _expandRecognizer)
        return true;
    CGPoint velocity = [_expandRecognizer velocityInView:self];
    return _expandable && !_expanded && _highlightedIndex == NSNotFound && velocity.x < 0.0f && fabs(velocity.x) > fabs(velocity.y);
}

- (void)expandPanRecognized:(UIPanGestureRecognizer *)recognizer
{
    CGFloat x = [recognizer locationInView:self].x;
    if (recognizer.state == UIGestureRecognizerStateBegan)
        _panOriginX = x;
    if (_expanded)
        return;
    CGFloat distance = MAX(0.0f, _panOriginX - x);
    CGFloat compression = MIN(1.0f, distance / TGReactionPickerCompressionDistance);
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged)
    {
        if (compression * compression >= 0.95f)
        {
            if (self.expansionRequested != nil)
                self.expansionRequested();
            return;
        }
        _compression = compression;
        _extension = TGReactionPickerCompressionExtension * compression * compression;
        [self setNeedsLayout];
        [self layoutIfNeeded];
        return;
    }
    if (distance >= TGReactionPickerCompressionExpandDistance && recognizer.state == UIGestureRecognizerStateEnded)
    {
        if (self.expansionRequested != nil)
            self.expansionRequested();
        return;
    }
    _compression = 0.0f;
    _extension = 0.0f;
    [self performLayoutWithDuration:0.4 options:TGReactionSpringAnimationOptions()];
}

#pragma mark - Grid

- (void)expand
{
    if (_expanded || !_expandable)
        return;
    _expanded = true;
    _compression = 0.0f;
    _extension = 0.0f;
    _highlightedIndex = NSNotFound;
    [self returnPreviewedItems];
    _gridView = [self scrollView];
    _gridView.delegate = self;
    [_clipView insertSubview:_gridView belowSubview:_expandView];
    _stripView.hidden = true;
    [self rebuildGrid];
    _gridAppearancePending = true;
    [UIView animateWithDuration:0.2 animations:^
    {
        _expandView.alpha = 0.0f;
    }];
    TGReactionAnimateCurve(_expandView.layer, @"transform.scale", @1.0f, @0.01f, 0.2, 0.0, nil);
    [self setNeedsLayout];
}

- (NSArray *)displayedSections
{
    return _sections.count != 0 ? _sections : @[[[TGReactionSection alloc] initWithTitle:nil reactions:_reactions]];
}

- (CGFloat)gridContentHeight
{
    return _gridSize.height;
}

- (UILabel *)gridHeaderWithTitle:(NSString *)title
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = TGMediumSystemFontOfSize(13.0f);
    label.textColor = [_textColor colorWithAlphaComponent:0.5f];
    label.text = title;
    return label;
}

- (void)rebuildGrid
{
    for (UIView *view in [_gridView.subviews copy])
        [view removeFromSuperview];
    _gridReactions = [[NSMutableArray alloc] init];
    _gridFrames = [[NSMutableArray alloc] init];
    _gridItemViews = [[NSMutableDictionary alloc] init];
    _customReactionView = nil;

    CGFloat width = [self widthForItemCount:_columnCount];
    CGFloat firstRowY = CGFloor((_metrics.height - _itemSide) / 2.0f);
    CGFloat y = firstRowY;
    NSArray *sections = [self displayedSections];
    NSUInteger customReactionSection = MIN((NSUInteger)1, sections.count - 1);
    for (NSUInteger sectionIndex = 0; sectionIndex < sections.count; sectionIndex++)
    {
        TGReactionSection *section = sections[sectionIndex];
        if (sectionIndex != 0)
            y += TGReactionPickerGridSectionSpacing;
        if (section.title.length != 0)
        {
            UILabel *header = [self gridHeaderWithTitle:section.title];
            header.frame = CGRectMake(TGReactionPickerGridHeaderInset, y, width - TGReactionPickerGridHeaderInset * 2.0f, TGReactionPickerGridHeaderHeight - 6.0f);
            [_gridView addSubview:header];
            y += TGReactionPickerGridHeaderHeight;
        }
        bool showsCustomReactions = _customReactionsAvailable && sectionIndex == customReactionSection;
        NSUInteger cellCount = section.reactions.count + (showsCustomReactions ? 1 : 0);
        for (NSUInteger index = 0; index < cellCount; index++)
        {
            CGFloat cellX = _metrics.sideInset + (index % _columnCount) * (_itemSide + _metrics.spacing);
            CGFloat cellY = y + (index / _columnCount) * (_itemSide + TGReactionPickerGridSpacing);
            CGRect frame = CGRectMake(cellX, cellY, _itemSide, _itemSide);
            if (index < section.reactions.count)
            {
                [_gridReactions addObject:section.reactions[index]];
                [_gridFrames addObject:[NSValue valueWithCGRect:frame]];
                continue;
            }
            _customReactionView = [[UIImageView alloc] initWithFrame:frame];
            _customReactionView.image = _customReactionImage;
            _customReactionView.contentMode = UIViewContentModeCenter;
            _customReactionView.isAccessibilityElement = true;
            _customReactionView.accessibilityTraits = UIAccessibilityTraitButton;
            _customReactionView.accessibilityLabel = TGLocalized(@"MessageReactions.CustomReaction");
            [_gridView addSubview:_customReactionView];
        }
        NSUInteger rowCount = (cellCount + _columnCount - 1) / _columnCount;
        y += rowCount * _itemSide + (rowCount == 0 ? 0.0f : (rowCount - 1) * TGReactionPickerGridSpacing);
    }
    _gridSize = CGSizeMake(width, y + firstRowY);
    _gridView.contentSize = _gridSize;
    [self updateGridItems];
}

- (void)updateGridItems
{
    CGRect visibleRect = CGRectInset(_gridView.bounds, 0.0f, -_itemSide);
    for (NSUInteger index = 0; index < _gridFrames.count; index++)
    {
        CGRect frame = [_gridFrames[index] CGRectValue];
        NSNumber *key = @(index);
        TGReactionItemView *itemView = _gridItemViews[key];
        bool visible = CGRectIntersectsRect(visibleRect, frame);
        if (!visible && itemView != nil)
        {
            [[_gridView viewWithTag:(NSInteger)index + 1] removeFromSuperview];
            [itemView removeFromSuperview];
            [_gridItemViews removeObjectForKey:key];
        }
        else if (visible && itemView == nil)
        {
            NSString *reaction = _gridReactions[index];
            itemView = [[TGReactionItemView alloc] initWithReaction:reaction side:_itemSide renderScale:1.0f animatesAppearance:false];
            itemView.placeholderColor = [_textColor colorWithAlphaComponent:0.12f];
            itemView.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
            if ([self isChosenReaction:reaction])
            {
                UIView *selectionView = [self selectionViewWithRadius:TGReactionPickerGridChosenRadius];
                selectionView.frame = frame;
                selectionView.tag = (NSInteger)index + 1;
                [_gridView addSubview:selectionView];
                itemView.transform = CGAffineTransformMakeScale(TGReactionPickerChosenScale, TGReactionPickerChosenScale);
                itemView.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitSelected;
            }
            _gridItemViews[key] = itemView;
            [_gridView addSubview:itemView];
        }
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    if (scrollView == _gridView)
        [self updateGridItems];
}

- (void)animateGridAppearance
{
    TGReactionAnimateCurve(_shadowView.layer, @"opacity", @0.0f, @1.0f, 0.2, 0.2, nil);
    CGFloat firstRowY = _gridFrames.count == 0 ? 0.0f : CGRectGetMidY([_gridFrames[0] CGRectValue]);
    CGFloat maximumDistance = MAX(1.0f, _gridView.bounds.size.height);
    for (NSNumber *key in _gridItemViews)
    {
        TGReactionItemView *itemView = _gridItemViews[key];
        NSUInteger index = [key unsignedIntegerValue];
        CGPoint position = itemView.layer.position;
        if (index < [self selectableItemCount])
        {
            CGPoint stripPosition = CGPointMake(((UIView *)_itemViews[index]).center.x, position.y);
            TGReactionAnimateCurve(itemView.layer, @"position", [NSValue valueWithCGPoint:stripPosition], [NSValue valueWithCGPoint:position], 0.3, 0.0, TGReactionSpringTiming());
            continue;
        }
        CGFloat remainder = 1.0f - MAX(0.0f, MIN(1.0f, (position.y - firstRowY) / maximumDistance));
        NSTimeInterval delay = (1.0f - remainder * remainder * remainder) * 0.1f;
        CGFloat scale = [self isChosenReaction:itemView.reaction] ? TGReactionPickerChosenScale : 1.0f;
        TGReactionAnimateCurve(itemView.layer, @"opacity", @0.0f, @1.0f, 0.15, delay, nil);
        TGReactionAnimateSpring(itemView.layer, @"transform.scale", @0.01f, @(scale), TGReactionSpringDamping, 0.6, delay);
    }
}

#pragma mark - Appearance

- (void)animateAppearance
{
    if (_appeared || _staticContents)
        return;
    TGReactionAnimateCurve(self.layer, @"opacity", @0.0f, @1.0f, 0.15, 0.0, nil);
    if (!_loaded)
        return;
    _appeared = true;
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    CGFloat sourceX = MAX(0.0f, MIN(width - height, _tailX - height / 2.0f));
    CGRect bounds = CGRectMake(0.0f, 0.0f, width, height);
    CGRect sourceBounds = CGRectMake(sourceX, 0.0f, height, height);

    for (UIView *tail in @[_largeTail, _smallTail])
        TGReactionAnimateSpring(tail.layer, @"transform.scale", @0.01f, @1.0f, TGReactionSpringDamping, 0.4, 0.0);
    for (UIView *view in @[_surfaceView, _clipView])
    {
        CGPoint position = view.layer.position;
        CGPoint sourcePosition = CGPointMake(position.x + sourceX + height / 2.0f - width / 2.0f, position.y);
        TGReactionAnimateCurve(view.layer, @"transform.scale", @0.001f, @1.0f, 0.2, 0.1, nil);
        TGReactionAnimateSpring(view.layer, @"position", [NSValue valueWithCGPoint:sourcePosition], [NSValue valueWithCGPoint:position], TGReactionPanelSpringDamping, 0.5, 0.11);
        TGReactionAnimateSpring(view.layer, @"bounds", [NSValue valueWithCGRect:sourceBounds], [NSValue valueWithCGRect:bounds], TGReactionPanelSpringDamping, 0.5, 0.11);
    }
    TGReactionAnimateCurve(_shadowView.layer, @"opacity", @0.0f, @1.0f, 0.2, 0.3, nil);

    for (NSUInteger index = 0; index < _itemViews.count; index++)
    {
        TGReactionItemView *itemView = _itemViews[index];
        if (index >= [self selectableItemCount])
        {
            [itemView appearAnimated:false];
            continue;
        }
        NSTimeInterval delay = 0.01 + fabs(itemView.center.x - sourceX) / width * 0.3;
        __weak TGReactionItemView *weakItemView = itemView;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
        {
            [weakItemView appearAnimated:true];
        });
    }
    if (_expandable)
        TGReactionAnimateSpring(_expandView.layer, @"transform.scale", @0.01f, @1.0f, TGReactionSpringDamping, 0.4, 0.01 + fabs(_expandView.center.x - sourceX) / width * 0.3);
}

- (void)animateDisappearance
{
    self.userInteractionEnabled = false;
    CALayer *presentationLayer = (CALayer *)self.layer.presentationLayer;
    CGFloat opacity = presentationLayer != nil ? presentationLayer.opacity : self.layer.opacity;
    self.layer.opacity = 0.0f;
    TGReactionAnimateCurve(self.layer, @"opacity", @(opacity), @0.0f, 0.2, 0.0, nil);
}

@end
