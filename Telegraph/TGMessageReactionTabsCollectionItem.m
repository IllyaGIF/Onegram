#import "TGMessageReactionTabsCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGMessageViewsView.h"
#import "TGMessageReactionGlyphView.h"

#import <QuartzCore/QuartzCore.h>

static const CGFloat TGMessageReactionTabsHeight = 48.0f;
static const CGFloat TGMessageReactionTabsPillHeight = 32.0f;
static const CGFloat TGMessageReactionTabsGlyphSide = 20.0f;
static const CGFloat TGMessageReactionTabsSpacing = 8.0f;

@implementation TGMessageReactionTab

- (instancetype)initWithReaction:(NSString *)reaction count:(NSInteger)count
{
    self = [super init];
    if (self != nil)
    {
        _reaction = [reaction copy];
        _count = count;
    }
    return self;
}

@end

@interface TGMessageReactionTabsCollectionItem ()
{
    NSArray *_tabs;
    NSUInteger _selectedIndex;
}

@end

@implementation TGMessageReactionTabsCollectionItem


- (bool)scalesWithInterface
{
    return false;
}
- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.highlightable = false;
        self.selectable = false;
        self.transparent = true;
        _tabs = @[];
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGMessageReactionTabsCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGMessageReactionTabsHeight);
}

- (void)setTabs:(NSArray *)tabs selectedIndex:(NSUInteger)selectedIndex
{
    _tabs = tabs == nil ? @[] : [tabs copy];
    _selectedIndex = selectedIndex;
    if ([self.boundView isKindOfClass:[TGMessageReactionTabsCollectionItemView class]])
        [(TGMessageReactionTabsCollectionItemView *)self.boundView setTabs:_tabs selectedIndex:_selectedIndex];
}

- (void)bindView:(TGMessageReactionTabsCollectionItemView *)view
{
    [super bindView:view];
    if (![view isKindOfClass:[TGMessageReactionTabsCollectionItemView class]])
        return;
    [view setTabs:_tabs selectedIndex:_selectedIndex];
    __weak TGMessageReactionTabsCollectionItem *weakSelf = self;
    view.tabPressed = ^(NSUInteger index)
    {
        __strong TGMessageReactionTabsCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_selectionChanged != nil)
            strongSelf->_selectionChanged(index);
    };
}

- (void)unbindView
{
    if ([self.boundView isKindOfClass:[TGMessageReactionTabsCollectionItemView class]])
        ((TGMessageReactionTabsCollectionItemView *)self.boundView).tabPressed = nil;
    [super unbindView];
}

@end

@interface TGMessageReactionTabsCollectionItemView ()
{
    UIScrollView *_scrollView;
    NSMutableArray *_buttons;
    NSMutableArray *_glyphViews;
    NSMutableArray *_titleLabels;
    NSArray *_tabs;
    NSUInteger _selectedIndex;
}

@end

@implementation TGMessageReactionTabsCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _scrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.scrollsToTop = false;
        _scrollView.backgroundColor = [UIColor clearColor];
        [self addSubview:_scrollView];
        _buttons = [[NSMutableArray alloc] init];
        _glyphViews = [[NSMutableArray alloc] init];
        _titleLabels = [[NSMutableArray alloc] init];
        _tabs = @[];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateColors];
}

- (NSString *)titleForTab:(TGMessageReactionTab *)tab
{
    NSString *countText = [TGMessageViewsView stringForCount:(int32_t)MAX((NSInteger)0, tab.count)];
    if (tab.reaction.length == 0)
        return [[NSString alloc] initWithFormat:TGLocalized(@"MessageReactions.TabAll"), countText];
    return countText;
}

- (void)setTabs:(NSArray *)tabs selectedIndex:(NSUInteger)selectedIndex
{
    _tabs = tabs == nil ? @[] : [tabs copy];
    _selectedIndex = selectedIndex;

    while (_buttons.count > _tabs.count)
    {
        [(UIView *)[_buttons lastObject] removeFromSuperview];
        [_buttons removeLastObject];
        [_glyphViews removeLastObject];
        [_titleLabels removeLastObject];
    }
    while (_buttons.count < _tabs.count)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.layer.cornerRadius = TGMessageReactionTabsPillHeight / 2.0f;
        button.exclusiveTouch = true;
        [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:button];
        [_buttons addObject:button];

        TGMessageReactionGlyphView *glyphView = [[TGMessageReactionGlyphView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGMessageReactionTabsGlyphSide, TGMessageReactionTabsGlyphSide)];
        [button addSubview:glyphView];
        [_glyphViews addObject:glyphView];

        UILabel *titleLabel = [[UILabel alloc] init];
        titleLabel.backgroundColor = [UIColor clearColor];
        titleLabel.font = TGMediumSystemFontOfSize(14.0f);
        titleLabel.userInteractionEnabled = false;
        [button addSubview:titleLabel];
        [_titleLabels addObject:titleLabel];
    }

    for (NSUInteger index = 0; index < _tabs.count; index++)
    {
        TGMessageReactionTab *tab = _tabs[index];
        UIButton *button = _buttons[index];
        TGMessageReactionGlyphView *glyphView = _glyphViews[index];
        UILabel *titleLabel = _titleLabels[index];
        button.tag = (NSInteger)index;
        glyphView.reaction = tab.reaction;
        glyphView.hidden = tab.reaction.length == 0;
        titleLabel.text = [self titleForTab:tab];
        button.accessibilityLabel = glyphView.hidden ? titleLabel.text : [[NSString alloc] initWithFormat:@"%@ %@", glyphView.accessibilityLabel ?: @"", titleLabel.text];
    }
    [self updateColors];
    [self setNeedsLayout];
}

- (void)updateColors
{
    UIColor *accentColor = self.presentation.pallete.collectionMenuAccentColor;
    UIColor *textColor = self.presentation.pallete.collectionMenuVariantColor;
    for (NSUInteger index = 0; index < _buttons.count; index++)
    {
        bool selected = index == _selectedIndex;
        UIButton *button = _buttons[index];
        UILabel *titleLabel = _titleLabels[index];
        TGMessageReactionGlyphView *glyphView = _glyphViews[index];
        button.backgroundColor = selected ? [accentColor colorWithAlphaComponent:0.14f] : [textColor colorWithAlphaComponent:0.1f];
        titleLabel.textColor = selected ? accentColor : textColor;
        glyphView.placeholderColor = [textColor colorWithAlphaComponent:0.4f];
        button.accessibilityTraits = selected ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}

- (void)buttonPressed:(UIButton *)button
{
    if (button.tag < 0 || (NSUInteger)button.tag >= _tabs.count)
        return;
    if (_tabPressed != nil)
        _tabPressed((NSUInteger)button.tag);
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    bool classic = [TGPresentation classicThemeStyle];
    CGFloat leftInset = (classic ? 10.0f : 15.0f) + self.safeAreaInset.left;
    CGFloat rightInset = (classic ? 10.0f : 15.0f) + self.safeAreaInset.right;
    _scrollView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);

    NSMutableArray *widths = [[NSMutableArray alloc] initWithCapacity:_buttons.count];
    CGFloat contentWidth = leftInset + rightInset;
    for (NSUInteger index = 0; index < _buttons.count; index++)
    {
        UILabel *titleLabel = _titleLabels[index];
        TGMessageReactionGlyphView *glyphView = _glyphViews[index];
        CGFloat titleWidth = CGCeil([titleLabel.text sizeWithFont:titleLabel.font].width);
        CGFloat width = 12.0f + (glyphView.hidden ? 0.0f : TGMessageReactionTabsGlyphSide + 5.0f) + titleWidth + 12.0f;
        [widths addObject:@(width)];
        contentWidth += width + (index != 0 ? TGMessageReactionTabsSpacing : 0.0f);
    }
    contentWidth = MAX(contentWidth, size.width);

    bool rtl = TGIsRTL();
    CGFloat pillY = CGFloor((size.height - TGMessageReactionTabsPillHeight) / 2.0f);
    CGFloat cursor = leftInset;
    for (NSUInteger index = 0; index < _buttons.count; index++)
    {
        UIButton *button = _buttons[index];
        UILabel *titleLabel = _titleLabels[index];
        TGMessageReactionGlyphView *glyphView = _glyphViews[index];
        CGFloat width = [widths[index] floatValue];
        CGFloat originX = rtl ? contentWidth - cursor - width : cursor;
        button.frame = CGRectMake(originX, pillY, width, TGMessageReactionTabsPillHeight);
        CGFloat innerX = 12.0f;
        if (!glyphView.hidden)
        {
            glyphView.frame = CGRectMake(innerX, CGFloor((TGMessageReactionTabsPillHeight - TGMessageReactionTabsGlyphSide) / 2.0f), TGMessageReactionTabsGlyphSide, TGMessageReactionTabsGlyphSide);
            innerX += TGMessageReactionTabsGlyphSide + 5.0f;
        }
        titleLabel.frame = CGRectMake(innerX, 0.0f, MAX(0.0f, width - innerX - 12.0f), TGMessageReactionTabsPillHeight);
        cursor += width + TGMessageReactionTabsSpacing;
    }

    bool contentWidthChanged = fabs(_scrollView.contentSize.width - contentWidth) > FLT_EPSILON;
    _scrollView.contentSize = CGSizeMake(contentWidth, size.height);
    if (contentWidthChanged && rtl)
        _scrollView.contentOffset = CGPointMake(MAX(0.0f, contentWidth - size.width), 0.0f);
}

@end
