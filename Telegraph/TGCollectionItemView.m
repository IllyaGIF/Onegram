#import "TGCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <QuartzCore/QuartzCore.h>

#import "TGPresentation.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGSettingsAppearance.h"
#import "../OnegramUI/Lists/OGSettingsCell.h"

static const CGFloat TGCollectionItemViewFocusHighlightAlpha = 0.2f;

@interface TGCollectionItemView ()
{
    UIImageView *_classicBackgroundImageView;
    UIImageView *_classicIOS6SelectedBackgroundImageView;
    UIImageView *_currentCornersView;
    CGSize _layoutSize;
}

@end

static const CGFloat TGCollectionItemViewCurrentHorizontalInset = 16.0f;
static const CGFloat TGCollectionItemViewPadCardMaximumWidth = 674.0f;
static const CGFloat TGCollectionItemViewPadGroupedMinimumContainerWidth = 400.0f;
static const CGFloat TGCollectionItemViewCurrentCornerRadius = 26.0f;
static const CGFloat TGCollectionItemViewCurrentSeparatorRightInset = 16.0f;

static bool TGCollectionItemViewCurrentGrouped(int itemPosition)
{
    return ([TGPresentation currentStyle] || [TGPresentation materialStyle]) && (itemPosition & (TGCollectionItemViewPositionFirstInBlock | TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionMiddleInBlock)) != 0;
}

static UIImage *TGCollectionItemViewCurrentCornersImage(UIColor *color, bool top, bool bottom, CGFloat height)
{
    if (color == nil || (!top && !bottom))
        return nil;
    bool capInsets = [UIImage instancesRespondToSelector:@selector(resizableImageWithCapInsets:)];
    int roundedEdges = capInsets ? (top ? 1 : 0) + (bottom ? 1 : 0) : 2;
    CGFloat radius = MIN(TGCollectionItemViewCurrentCornerRadius, CGFloor(MAX(0.0f, height - 1.0f) / roundedEdges));
    if (radius < 1.0f)
        return nil;

    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    NSString *key = [NSString stringWithFormat:@"%@:%d:%d:%d", color, top ? 1 : 0, bottom ? 1 : 0, (int)radius];
    UIImage *cached = [cache objectForKey:key];
    if (cached != nil)
        return cached;

    CGFloat side = radius * 2.0f + 1.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, CGRectMake(0.0f, 0.0f, side, side));
    CGContextSetBlendMode(context, kCGBlendModeClear);
    CGFloat topRadius = top ? radius : 0.0f;
    CGFloat bottomRadius = bottom ? radius : 0.0f;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, topRadius, 0.0f);
    CGPathAddArcToPoint(path, NULL, side, 0.0f, side, topRadius, topRadius);
    CGPathAddArcToPoint(path, NULL, side, side, side - bottomRadius, side, bottomRadius);
    CGPathAddArcToPoint(path, NULL, 0.0f, side, 0.0f, side - bottomRadius, bottomRadius);
    CGPathAddArcToPoint(path, NULL, 0.0f, 0.0f, topRadius, 0.0f, topRadius);
    CGPathCloseSubpath(path);
    CGContextAddPath(context, path);
    CGContextFillPath(context);
    CGPathRelease(path);
    UIImage *drawn = UIGraphicsGetImageFromCurrentImageContext();
    UIImage *image = capInsets ? [drawn resizableImageWithCapInsets:UIEdgeInsetsMake(top ? radius : 0.0f, radius, bottom ? radius : 0.0f, radius)] : [drawn stretchableImageWithLeftCapWidth:(int)radius topCapHeight:(int)radius];
    UIGraphicsEndImageContext();
    if (image != nil)
        [cache setObject:image forKey:key];
    return image;
}

CGFloat TGCollectionItemViewGroupedWidth(CGFloat containerWidth)
{
    if (![TGPresentation currentStyle] && ![TGPresentation materialStyle])
        return containerWidth;
    return MAX(0.0f, containerWidth - TGCollectionItemViewCurrentHorizontalInset * 2.0f);
}

CGFloat TGCollectionItemViewPadSideMargin(CGFloat containerWidth)
{
    if (!TGIsPad())
        return 0.0f;
    if ([TGPresentation currentStyle] || [TGPresentation materialStyle])
        return MAX(0.0f, CGFloor((containerWidth - TGCollectionItemViewPadCardMaximumWidth) / 2.0f) - TGCollectionItemViewCurrentHorizontalInset);
    if ([TGPresentation classicThemeStyle] && containerWidth > TGCollectionItemViewPadGroupedMinimumContainerWidth)
    {
        CGFloat margin = CGFloor(MAX(31.0f, MIN(45.0f, containerWidth * 0.06f)));
        return MAX(0.0f, margin - [TGCollectionItemView classicIOS6DefaultHorizontalInset]);
    }
    return 0.0f;
}

UIEdgeInsets TGCollectionItemViewTelegramContentInset(UIEdgeInsets safeAreaInset)
{
    if (![TGPresentation classicTelegramStyle])
        return safeAreaInset;
    CGFloat horizontalInset = [TGCollectionItemView classicIOS6DefaultHorizontalInset];
    safeAreaInset.left += horizontalInset;
    safeAreaInset.right += horizontalInset;
    return safeAreaInset;
}

static OGGroupedCellPosition TGCollectionItemViewGroupedPosition(int itemPosition)
{
    if ((itemPosition & TGCollectionItemViewPositionFirstInBlock) && (itemPosition & TGCollectionItemViewPositionLastInBlock))
        return OGGroupedCellPositionSingle;
    if (itemPosition & TGCollectionItemViewPositionFirstInBlock)
        return OGGroupedCellPositionTop;
    if (itemPosition & TGCollectionItemViewPositionLastInBlock)
        return OGGroupedCellPositionBottom;
    return OGGroupedCellPositionMiddle;
}

static UIImage *TGCollectionItemViewClassicIOS6Image(int itemPosition, bool selected, TGPresentation *presentation)
{
    if (itemPosition == 0)
        return nil;

    if ([TGPresentation brandedIOS6Style])
        return [OGSettingsCell legacyGroupedBackgroundImageForPosition:TGCollectionItemViewGroupedPosition(itemPosition) selected:selected theme:[OGTheme brandedTheme]];

    NSString *name = nil;
    if ((itemPosition & TGCollectionItemViewPositionFirstInBlock) && (itemPosition & TGCollectionItemViewPositionLastInBlock))
        name = @"GroupedCellSingle";
    else if (itemPosition & TGCollectionItemViewPositionFirstInBlock)
        name = @"GroupedCellTop";
    else if (itemPosition & TGCollectionItemViewPositionLastInBlock)
        name = @"GroupedCellBottom";
    else
        name = @"GroupedCellMiddle";

    if (selected)
        name = [name stringByAppendingString:@"_Selected"];

    UIImage *image = [TGPresentation classicIOS6ResourceImage:name];
    if (image == nil)
        return nil;

    if (presentation.pallete.isDark)
    {
        UIColor *tintColor = selected ? presentation.pallete.collectionMenuCellSelectionColor : presentation.pallete.collectionMenuCellBackgroundColor;
        image = [TGPresentation classicIOS6ThemedImage:image tintColor:tintColor alpha:selected ? 0.78f : 0.88f];
    }

    return [image stretchableImageWithLeftCapWidth:(int)floor(image.size.width / 2.0f) topCapHeight:(int)floor(image.size.height / 2.0f)];
}

@implementation TGCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        _itemPosition = 1 << 31;
        _separatorInset = 15.0f;
        _classicIOS6HorizontalInset = 9.0f;
        
        self.backgroundView = [[UIView alloc] init];
        _classicBackgroundImageView = [[UIImageView alloc] init];
        _classicBackgroundImageView.userInteractionEnabled = false;
        [self.backgroundView addSubview:_classicBackgroundImageView];
        
        self.selectedBackgroundView = [[UIView alloc] init];
        _classicIOS6SelectedBackgroundImageView = [[UIImageView alloc] init];
        _classicIOS6SelectedBackgroundImageView.userInteractionEnabled = false;
        [self.selectedBackgroundView addSubview:_classicIOS6SelectedBackgroundImageView];
        
        if (_topStripeView == nil)
        {
            _topStripeView = [[UIView alloc] init];
            [self.backgroundView addSubview:_topStripeView];
        }
        
        if (_bottomStripeView == nil)
        {
            _bottomStripeView = [[UIView alloc] init];
            [self.backgroundView addSubview:_bottomStripeView];
        }
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    [self setNeedsLayout];
    
    _topStripeView.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
    _bottomStripeView.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
    [self _updateStripes];
}

- (void)setHighlightDisabled:(bool)highlightDisabled
{
    _highlightDisabled = highlightDisabled;
    [self _updateStripes];
}

- (void)setItemPosition:(int)itemPosition
{
    [self setItemPosition:itemPosition animated:false];
}

- (void)setItemPosition:(int)itemPosition animated:(bool)animated
{
    if (_itemPosition != itemPosition)
    {
        _itemPosition = itemPosition;
        if (animated)
        {
            [UIView animateWithDuration:0.25 animations:^
            {
                [self _updateStripes];
            }];
            [self setNeedsLayout];
        }
        else
        {
            [self _updateStripes];
            [self setNeedsLayout];
        }
        [self applyCurrentHorizontalInset];
    }
}

- (void)applyLayoutAttributes:(PSUICollectionViewLayoutAttributes *)layoutAttributes
{
    [super applyLayoutAttributes:layoutAttributes];
    _layoutSize = layoutAttributes.size;
    [self applyCurrentHorizontalInset];
}

- (void)applyCurrentHorizontalInset
{
    if (_layoutSize.width < FLT_EPSILON)
        return;
    CGFloat width = _layoutSize.width;
    if ([self usesCurrentGroupedSurface])
        width = TGCollectionItemViewGroupedWidth(width);
    CGRect bounds = self.bounds;
    if (ABS(bounds.size.width - width) < FLT_EPSILON && ABS(bounds.size.height - _layoutSize.height) < FLT_EPSILON)
        return;
    bounds.size = CGSizeMake(width, _layoutSize.height);
    self.bounds = bounds;
}

- (UIColor *)currentCornersColor
{
    for (UIView *view = self.superview; view != nil; view = view.superview)
    {
        UIColor *color = view.backgroundColor;
        if (color != nil && CGColorGetAlpha(color.CGColor) > 1.0f - FLT_EPSILON)
            return color;
    }
    return _presentation.pallete.collectionMenuBackgroundColor;
}

- (void)didMoveToSuperview
{
    [super didMoveToSuperview];
    if ([self usesCurrentGroupedSurface])
        [self setNeedsLayout];
}

- (void)layoutCurrentCorners
{
    bool grouped = [self usesCurrentGroupedSurface];
    bool top = grouped && (_itemPosition & TGCollectionItemViewPositionFirstInBlock) != 0;
    bool bottom = grouped && (_itemPosition & TGCollectionItemViewPositionLastInBlock) != 0;
    UIImage *image = (top || bottom) ? TGCollectionItemViewCurrentCornersImage([self currentCornersColor], top, bottom, self.bounds.size.height) : nil;
    if (image == nil)
    {
        _currentCornersView.hidden = true;
        return;
    }
    if (_currentCornersView == nil)
    {
        _currentCornersView = [[UIImageView alloc] init];
        _currentCornersView.userInteractionEnabled = false;
    }
    if (_currentCornersView.superview != self)
        [self addSubview:_currentCornersView];
    else
        [self bringSubviewToFront:_currentCornersView];
    _currentCornersView.hidden = false;
    _currentCornersView.image = image;
    _currentCornersView.frame = self.bounds;
}

- (OGSettingsAppearance *)effectiveBrandedGroupedAppearance
{
    return _brandedGroupedAppearance ?: [OGTheme brandedTheme].settingsAppearance;
}

- (void)setBrandedGroupedAppearance:(OGSettingsAppearance *)brandedGroupedAppearance
{
    if (_brandedGroupedAppearance == brandedGroupedAppearance)
        return;
    _brandedGroupedAppearance = brandedGroupedAppearance;
    [self _updateStripes];
    [self setNeedsLayout];
}

- (bool)usesCurrentGroupedInset
{
    return true;
}

- (bool)usesCurrentGroupedSurface
{
    return [self usesCurrentGroupedInset] && TGCollectionItemViewCurrentGrouped(_itemPosition);
}

- (bool)usesBrandedGroupedSurface
{
    return _itemPosition != 0 && [TGPresentation brandedIOS6Style] && [self effectiveBrandedGroupedAppearance].groupedMiddleSurfaceStyle != nil;
}

+ (CGFloat)classicIOS6DefaultHorizontalInset
{
    return [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].settingsAppearance.groupedHorizontalInset : 9.0f;
}

- (CGRect)classicIOS6GroupedFrame
{
    CGSize viewSize = self.bounds.size;
    if (![TGPresentation classicThemeStyle] || _itemPosition == 0)
        return CGRectMake(0.0f, 0.0f, viewSize.width, viewSize.height);
    CGFloat defaultHorizontalInset = [TGPresentation brandedIOS6Style] ? [self effectiveBrandedGroupedAppearance].groupedHorizontalInset : [TGCollectionItemView classicIOS6DefaultHorizontalInset];
    CGFloat horizontalInset = _classicIOS6HorizontalInset > FLT_EPSILON ? _classicIOS6HorizontalInset : defaultHorizontalInset;
    CGFloat leftInset = horizontalInset + self.safeAreaInset.left;
    CGFloat rightInset = horizontalInset + self.safeAreaInset.right;
    return CGRectMake(leftInset, 0.0f, MAX(0.0f, viewSize.width - leftInset - rightInset), viewSize.height);
}

- (UIColor *)cellBackgroundColor
{
    return _presentation.pallete.collectionMenuCellBackgroundColor;
}

- (UIImage *)classicTelegramBackgroundImageSelected:(bool)__unused selected
{
    return nil;
}

- (void)updateGroupedBackground
{
    [self _updateStripes];
}

- (void)setIgnoreSeparatorInset:(bool)ignoreSeparatorInset
{
    _ignoreSeparatorInset = ignoreSeparatorInset;
    [self setNeedsLayout];
}

- (void)_updateStripes
{
    bool classicThemeStyle = [TGPresentation classicThemeStyle] && _itemPosition != 0;
    if (classicThemeStyle)
    {
        bool brandedGroupedSurface = [self usesBrandedGroupedSurface];
        _classicBackgroundImageView.image = brandedGroupedSurface ? nil : ([self classicTelegramBackgroundImageSelected:false] ?: TGCollectionItemViewClassicIOS6Image(_itemPosition, false, _presentation));
        _classicIOS6SelectedBackgroundImageView.image = self.highlightDisabled || brandedGroupedSurface ? nil : ([self classicTelegramBackgroundImageSelected:true] ?: TGCollectionItemViewClassicIOS6Image(_itemPosition, true, _presentation));
        [self setNeedsLayout];
        _classicBackgroundImageView.hidden = false;
        _classicIOS6SelectedBackgroundImageView.hidden = self.highlightDisabled;
        _topStripeView.alpha = 0.0f;
        _bottomStripeView.alpha = 0.0f;
        self.backgroundView.backgroundColor = [UIColor clearColor];
        self.selectedBackgroundView.backgroundColor = [UIColor clearColor];
    }
    else
    {
        _classicBackgroundImageView.image = nil;
        _classicIOS6SelectedBackgroundImageView.image = nil;
        _classicBackgroundImageView.hidden = true;
        _classicIOS6SelectedBackgroundImageView.hidden = true;
        _topStripeView.alpha = (_itemPosition & (TGCollectionItemViewPositionFirstInBlock | TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionMiddleInBlock)) == 0 ? 0.0f : 1.0f;
        _bottomStripeView.alpha = (_itemPosition & (TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionIncludeNextSeparator)) == 0 ? 0.0f : 1.0f;
        if ([self usesCurrentGroupedSurface])
        {
            _topStripeView.alpha = 0.0f;
            _bottomStripeView.alpha = (_itemPosition & TGCollectionItemViewPositionIncludeNextSeparator) != 0 && (_itemPosition & TGCollectionItemViewPositionLastInBlock) == 0 ? 1.0f : 0.0f;
        }
        self.backgroundView.backgroundColor = _itemPosition == 0 ? [UIColor clearColor] : [self cellBackgroundColor];
        self.selectedBackgroundView.backgroundColor = self.highlightDisabled ? [UIColor clearColor] : _presentation.pallete.collectionMenuCellSelectionColor;
    }
}

static void adjustSelectedBackgroundViewFrame(CGSize viewSize, int positionMask, UIEdgeInsets selectionInsets, UIView *backgroundView)
{
    CGRect frame = backgroundView.frame;
    
    CGFloat stripeHeight = TGScreenPixel;
    
    if ((positionMask & TGCollectionItemViewPositionFirstInBlock) && (positionMask & TGCollectionItemViewPositionLastInBlock))
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height;
    }
    else if (positionMask & (TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionIncludeNextSeparator))
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height;
    }
    else if (positionMask & TGCollectionItemViewPositionFirstInBlock)
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height + stripeHeight;
    }
    else
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height + stripeHeight;
    }
    
    frame.origin.y -= selectionInsets.top;
    frame.size.height += selectionInsets.top + selectionInsets.bottom;

    backgroundView.frame = frame;
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    
    if (selected)
    {
        adjustSelectedBackgroundViewFrame(self.frame.size, _itemPosition, _selectionInsets, self.selectedBackgroundView);
        
        [self adjustOrdering];
    }
    [self updateClassicTelegramHighlight];
}

- (void)updateClassicTelegramHighlight
{
    if (![TGPresentation classicTelegramStyle] || _itemPosition == 0)
        return;
    bool highlighted = (self.highlighted || self.selected) && !self.highlightDisabled;
    for (UIView *view in self.subviews)
    {
        if ([view isKindOfClass:[UILabel class]])
            ((UILabel *)view).highlighted = highlighted;
        else if ([view isKindOfClass:[UIImageView class]])
            ((UIImageView *)view).highlighted = highlighted;
    }
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    [self updateClassicTelegramHighlight];
    
    if (highlighted)
    {
        adjustSelectedBackgroundViewFrame(self.frame.size, _itemPosition, _selectionInsets, self.selectedBackgroundView);
        
        [self adjustOrdering];
    }
}

- (void)playFocusHighlight
{
    UIView *highlightView = [[UIView alloc] initWithFrame:[self classicIOS6GroupedFrame]];
    highlightView.userInteractionEnabled = false;
    highlightView.backgroundColor = _presentation.pallete.collectionMenuAccentColor;
    highlightView.alpha = 0.0f;
    [self insertSubview:highlightView aboveSubview:self.contentView];
    [UIView animateWithDuration:0.25 animations:^
    {
        highlightView.alpha = TGCollectionItemViewFocusHighlightAlpha;
    } completion:^(__unused BOOL finished)
    {
        [UIView animateWithDuration:0.6 delay:0.7 options:UIViewAnimationOptionAllowUserInteraction animations:^
        {
            highlightView.alpha = 0.0f;
        } completion:^(__unused BOOL completed)
        {
            [highlightView removeFromSuperview];
        }];
    }];
}

- (void)adjustOrdering
{
    Class UITableViewCellClass = [PSUICollectionViewCell class];
    Class UISearchBarClass = [UISearchBar class];
    int maxCellIndex = 0;
    int index = -1;
    int selfIndex = 0;
    for (UIView *view in self.superview.subviews)
    {
        index++;
        if ([view isKindOfClass:UITableViewCellClass] || [view isKindOfClass:UISearchBarClass])
        {
            maxCellIndex = index;
            
            if (view == self)
                selfIndex = index;
        }
    }
    
    if (selfIndex < maxCellIndex)
    {
        [self.superview insertSubview:self atIndex:maxCellIndex];
    }
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize viewSize = self.bounds.size;
    
    adjustSelectedBackgroundViewFrame(viewSize, _itemPosition, _selectionInsets, self.selectedBackgroundView);
    
    static CGFloat stripeHeight = 0.0f;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        stripeHeight = TGScreenPixel;
    });
    
    if ([TGPresentation classicThemeStyle] && _itemPosition != 0)
    {
        CGRect groupedFrame = [self classicIOS6GroupedFrame];
        CGFloat leftInset = groupedFrame.origin.x;
        CGFloat width = groupedFrame.size.width;
        if ([self usesBrandedGroupedSurface])
        {
            OGTheme *theme = [OGTheme brandedTheme];
            OGSettingsAppearance *appearance = [self effectiveBrandedGroupedAppearance];
            OGGroupedCellPosition position = TGCollectionItemViewGroupedPosition(_itemPosition);
            UIEdgeInsets outsets = UIEdgeInsetsZero;
            _classicBackgroundImageView.image = [OGSettingsCell legacyGroupedSurfaceImageForPosition:position selected:false size:CGSizeMake(width, viewSize.height) appearance:appearance theme:theme outsets:&outsets];
            _classicBackgroundImageView.frame = CGRectMake(leftInset - outsets.left, -outsets.top, width + outsets.left + outsets.right, viewSize.height + outsets.top + outsets.bottom);
            CGFloat selectedHeight = self.selectedBackgroundView.bounds.size.height;
            _classicIOS6SelectedBackgroundImageView.image = self.highlightDisabled ? nil : [OGSettingsCell legacyGroupedSurfaceImageForPosition:position selected:true size:CGSizeMake(width, selectedHeight) appearance:appearance theme:theme outsets:&outsets];
            _classicIOS6SelectedBackgroundImageView.frame = CGRectMake(leftInset - outsets.left, -outsets.top, width + outsets.left + outsets.right, selectedHeight + outsets.top + outsets.bottom);
            return;
        }
        _classicBackgroundImageView.frame = CGRectMake(leftInset, 0.0f, width, viewSize.height);
        _classicIOS6SelectedBackgroundImageView.frame = CGRectMake(leftInset, 0.0f, width, self.selectedBackgroundView.bounds.size.height);
        return;
    }

    [self layoutCurrentCorners];

    CGFloat separatorInset = !_ignoreSeparatorInset ? _separatorInset + self.safeAreaInset.left : 0.0f;
    if ([self usesCurrentGroupedSurface])
    {
        _bottomStripeView.frame = CGRectMake(separatorInset, viewSize.height - stripeHeight, MAX(0.0f, viewSize.width - separatorInset - TGCollectionItemViewCurrentSeparatorRightInset), stripeHeight);
        return;
    }
    
    if (_itemPosition & TGCollectionItemViewPositionFirstInBlock)
        _topStripeView.frame = CGRectMake(0, 0, viewSize.width, stripeHeight);
    else
        _topStripeView.frame = CGRectMake(separatorInset, 0, viewSize.width - separatorInset, stripeHeight);
    
    if (_itemPosition & TGCollectionItemViewPositionLastInBlock)
        _bottomStripeView.frame = CGRectMake(0, viewSize.height - stripeHeight, viewSize.width, stripeHeight);
    else if (_itemPosition & TGCollectionItemViewPositionIncludeNextSeparator)
        _bottomStripeView.frame = CGRectMake(separatorInset, viewSize.height - stripeHeight, viewSize.width - separatorInset, stripeHeight);
}

@end
