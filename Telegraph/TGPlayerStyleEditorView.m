#import "TGPlayerStyleEditorView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "TGMaterialPlayerStyleControls.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"

static const CGFloat TGPlayerStyleEditorCornerRadius = 28.0f;
static const CGFloat TGPlayerStyleEditorBarTop = 4.0f;
static const CGFloat TGPlayerStyleEditorBarHeight = 64.0f;
static const CGFloat TGPlayerStyleEditorDoneHeight = 40.0f;
static const CGFloat TGPlayerStyleEditorTitleMargin = 24.0f;
static const CGFloat TGPlayerStyleEditorTrailingMargin = 16.0f;
static const CGFloat TGPlayerStyleEditorBottomMargin = 24.0f;
static const CGFloat TGPlayerStyleEditorRevealMargin = 12.0f;
static const NSTimeInterval TGPlayerStyleEditorLayoutDuration = 0.22;

@interface TGPlayerStyleEditorView ()
{
    UIView *_backgroundView;
    CAGradientLayer *_glossLayer;
    UILabel *_titleLabel;
    UIButton *_resetButton;
    UIButton *_doneButton;
    UIScrollView *_scrollView;
    TGMaterialStyleSegments *_tabs;

    NSArray *_allElements;
    NSArray *_arrangedElements;
    NSInteger _tab;
    CGSize _arrangedSize;
    CGFloat _cornerRadius;
    bool _refreshScheduled;
}

@end

@implementation TGPlayerStyleEditorView

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation palette:(NSDictionary *)palette
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _presentation = presentation;
        self.clipsToBounds = true;

        _backgroundView = [[UIView alloc] init];
        _backgroundView.clipsToBounds = true;
        [self addSubview:_backgroundView];

        _glossLayer = [CAGradientLayer layer];
        _glossLayer.colors = @[(id)[UIColor colorWithWhite:1.0f alpha:0.22f].CGColor, (id)[UIColor colorWithWhite:1.0f alpha:0.0f].CGColor];
        [_backgroundView.layer addSublayer:_glossLayer];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGBoldSystemFontOfSize(20.0f);
        _titleLabel.adjustsFontSizeToFitWidth = true;
        _titleLabel.text = TGLocalized(@"OnegramPlayerStyle.Title");
        [self addSubview:_titleLabel];

        _resetButton = [self createBarButtonWithTitle:TGLocalized(@"OnegramPlayerStyle.Reset") action:@selector(resetTapped)];
        _doneButton = [self createBarButtonWithTitle:TGLocalized(@"Common.Done") action:@selector(doneTapped)];

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.alwaysBounceVertical = true;
        [self addSubview:_scrollView];

        NSArray *elements = [self createElements];
        [self createTabs];
        _allElements = [@[_tabs] arrayByAddingObjectsFromArray:elements];

        [self setPalette:palette];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIButton *)createBarButtonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.titleLabel.font = TGBoldSystemFontOfSize(14.0f);
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (NSArray *)localizedTitles:(NSArray *)names
{
    NSMutableArray *titles = [[NSMutableArray alloc] init];
    for (NSString *name in names)
        [titles addObject:TGLocalized([@"OnegramPlayerStyle." stringByAppendingString:name])];
    return titles;
}

- (TGMaterialStyleSegments *)segmentsWithSetting:(NSString *)setting names:(NSArray *)names values:(NSArray *)values
{
    return [[TGMaterialStyleSegments alloc] initWithSetting:setting titles:[self localizedTitles:names] values:values];
}

- (TGMaterialStyleSegments *)cardSegmentsWithSetting:(NSString *)setting names:(NSArray *)names values:(NSArray *)values
{
    TGMaterialStyleSegments *segments = [self segmentsWithSetting:setting names:names values:values];
    segments.insideCard = true;
    segments.topMargin = 8.0f;
    return segments;
}

- (TGMaterialStyleChips *)chipsWithSettings:(NSArray *)settings names:(NSArray *)names
{
    return [[TGMaterialStyleChips alloc] initWithSettings:settings titles:[self localizedTitles:names]];
}

- (TGMaterialStyleSlider *)sliderWithSetting:(NSString *)setting name:(NSString *)name valueFormat:(NSString *)valueFormat minimum:(NSInteger)minimum maximum:(NSInteger)maximum step:(NSInteger)step
{
    return [[TGMaterialStyleSlider alloc] initWithSetting:setting title:[self localizedTitles:@[name]][0] valueFormat:valueFormat minimum:minimum maximum:maximum step:step];
}

- (TGMaterialStyleLabel *)headerWithName:(NSString *)name
{
    return [[TGMaterialStyleLabel alloc] initHeaderWithText:[self localizedTitles:@[name]][0]];
}

- (TGMaterialStyleCard *)cardWithName:(NSString *)name movable:(bool)movable visibilitySetting:(NSString *)visibilitySetting
{
    TGMaterialStyleCard *card = [[TGMaterialStyleCard alloc] initWithTitle:[self localizedTitles:@[name]][0] movable:movable visibilitySetting:visibilitySetting];
    __weak TGPlayerStyleEditorView *weakSelf = self;
    __weak TGMaterialStyleCard *weakCard = card;
    card.headerPressed = ^
    {
        [weakSelf toggleCard:weakCard];
    };
    return card;
}

- (void)setElements:(NSArray *)elements ofCard:(TGMaterialStyleCard *)card
{
    if ([card.elements isEqualToArray:elements])
        return;
    card.elements = elements;
    [card refresh];
    [card setPalette:_palette];
}

- (void)createTabs
{
    NSArray *names = [self tabNames];
    NSMutableArray *values = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < names.count; index++)
        [values addObject:@(index)];
    _tab = MIN([self rememberedTab], (NSInteger)names.count - 1);
    _tabs = [[TGMaterialStyleSegments alloc] initWithTitles:[self localizedTitles:names] values:values];
    _tabs.selectedValue = _tab;
    __weak TGPlayerStyleEditorView *weakSelf = self;
    _tabs.valueSelected = ^(NSInteger tab)
    {
        [weakSelf selectTab:tab];
    };
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self setNeedsLayout];
}

- (void)setPalette:(NSDictionary *)palette
{
    _palette = palette;
    UIColor *primaryColor = palette[OGMaterialPalettePrimary];
    UIColor *onPrimaryColor = palette[OGMaterialPaletteOnPrimary];
    _backgroundView.backgroundColor = palette[OGMaterialPaletteSurfaceContainer];
    _titleLabel.textColor = palette[OGMaterialPaletteOnSurface];
    [_resetButton setTitleColor:primaryColor forState:UIControlStateNormal];
    [_resetButton setTitleColor:[primaryColor colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
    _doneButton.backgroundColor = primaryColor;
    [_doneButton setTitleColor:onPrimaryColor forState:UIControlStateNormal];
    [_doneButton setTitleColor:[onPrimaryColor colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
    NSNumber *panelRadius = palette[TGMaterialStylePalettePanelRadius];
    NSNumber *outerRadius = palette[TGMaterialStylePaletteOuterRadius];
    _cornerRadius = panelRadius != nil ? (CGFloat)[panelRadius doubleValue] : TGPlayerStyleEditorCornerRadius;
    _backgroundView.layer.cornerRadius = _cornerRadius;
    _doneButton.layer.cornerRadius = MIN(TGPlayerStyleEditorDoneHeight / 2.0f, outerRadius != nil ? (CGFloat)[outerRadius doubleValue] : TGPlayerStyleEditorDoneHeight / 2.0f);
    _glossLayer.hidden = ![palette[TGMaterialStylePaletteGloss] boolValue];
    [self setNeedsLayout];
    for (TGMaterialStyleElementView *element in _allElements)
        [element setPalette:palette];
}

- (void)settingsChanged:(NSNotification *)notification
{
    if (_refreshScheduled || ![self styleAffectedByNotification:notification])
        return;
    _refreshScheduled = true;
    __weak TGPlayerStyleEditorView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [weakSelf refresh];
    });
}

- (void)refresh
{
    _refreshScheduled = false;
    for (TGMaterialStyleElementView *element in _allElements)
        [element refresh];
    [self arrangeElementsAnimated:true];
}

- (void)arrangeElementsAnimated:(bool)animated
{
    if ([self respondsToSelector:@selector(updateConditionalElements)])
        [self updateConditionalElements];
    for (TGMaterialStyleCard *card in [self cards])
    {
        card.expanded = card == _expandedCard;
        [card setNeedsLayout];
    }
    NSArray *elements = [@[_tabs] arrayByAddingObjectsFromArray:[self elementsForTab:_tab]];
    NSArray *previousElements = _arrangedElements;
    _arrangedElements = elements;

    CGFloat width = _scrollView.bounds.size.width;
    CGFloat y = 0.0f;
    NSMutableArray *frames = [[NSMutableArray alloc] init];
    for (TGMaterialStyleElementView *element in elements)
    {
        CGFloat elementWidth = MAX(0.0f, width - element.sideMargin * 2.0f);
        CGFloat height = [element heightForWidth:elementWidth];
        y += element.topMargin;
        CGRect frame = CGRectMake(element.sideMargin, y, elementWidth, height);
        [frames addObject:[NSValue valueWithCGRect:frame]];
        y += height;
        if (element.superview != _scrollView)
        {
            element.frame = frame;
            element.alpha = 0.0f;
            [_scrollView addSubview:element];
            [element layoutIfNeeded];
        }
    }

    CGSize contentSize = CGSizeMake(width, y + TGPlayerStyleEditorBottomMargin + _safeAreaInset.bottom);
    void (^apply)(void) = ^
    {
        for (NSUInteger index = 0; index < elements.count; index++)
        {
            TGMaterialStyleElementView *element = elements[index];
            element.frame = [frames[index] CGRectValue];
            element.alpha = 1.0f;
            [element layoutIfNeeded];
        }
        for (TGMaterialStyleElementView *element in previousElements)
        {
            if (![elements containsObject:element])
                element.alpha = 0.0f;
        }
        _scrollView.contentSize = contentSize;
        CGFloat maximumOffset = MAX(0.0f, contentSize.height - _scrollView.bounds.size.height);
        if (_scrollView.contentOffset.y > maximumOffset)
            _scrollView.contentOffset = CGPointMake(0.0f, maximumOffset);
    };
    __weak TGPlayerStyleEditorView *weakSelf = self;
    void (^finish)(BOOL) = ^(__unused BOOL finished)
    {
        [weakSelf removeHiddenElements];
    };
    if (animated)
        [UIView animateWithDuration:TGPlayerStyleEditorLayoutDuration delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:apply completion:finish];
    else
    {
        apply();
        finish(true);
    }
}

- (void)removeHiddenElements
{
    for (TGMaterialStyleElementView *element in _allElements)
    {
        if (element.superview == _scrollView && ![_arrangedElements containsObject:element])
            [element removeFromSuperview];
    }
}

- (void)selectTab:(NSInteger)tab
{
    if (_tab == tab)
        return;
    _tab = tab;
    [self rememberTab:tab];
    _tabs.selectedValue = tab;
    [_scrollView setContentOffset:CGPointZero animated:false];
    [self arrangeElementsAnimated:true];
}

- (void)toggleCard:(TGMaterialStyleCard *)card
{
    _expandedCard = _expandedCard == card ? nil : card;
    [self arrangeElementsAnimated:true];
    if (_expandedCard != nil)
        [self scrollToElement:card];
}

- (void)scrollToElement:(UIView *)element
{
    CGFloat maximumOffset = MAX(0.0f, _scrollView.contentSize.height - _scrollView.bounds.size.height);
    CGFloat visibleTop = _scrollView.contentOffset.y;
    CGFloat visibleBottom = visibleTop + _scrollView.bounds.size.height - _safeAreaInset.bottom;
    CGRect frame = CGRectInset(element.frame, 0.0f, -TGPlayerStyleEditorRevealMargin);
    CGFloat offset = visibleTop;
    if (CGRectGetMaxY(frame) > visibleBottom)
        offset += CGRectGetMaxY(frame) - visibleBottom;
    if (CGRectGetMinY(frame) < offset)
        offset = CGRectGetMinY(frame);
    [_scrollView setContentOffset:CGPointMake(0.0f, MAX(0.0f, MIN(maximumOffset, offset))) animated:true];
}

- (void)revealElement:(NSString *)element
{
    NSInteger tab = [self tabForElement:element];
    if (tab < 0)
        return;
    [self selectTab:tab];
    TGMaterialStyleCard *card = [self cardForElement:element];
    if (card == nil)
        return;
    if (_expandedCard != card)
        [self toggleCard:card];
    else
        [self scrollToElement:card];
}

- (void)resetTapped
{
    [self resetStyle];
}

- (void)doneTapped
{
    if (_donePressed != nil)
        _donePressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat width = size.width - _safeAreaInset.right;
    _backgroundView.frame = CGRectMake(0.0f, 0.0f, size.width + (_safeAreaInset.right > 0.0f ? _cornerRadius : 0.0f), size.height + _cornerRadius);
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _glossLayer.frame = CGRectMake(0.0f, 0.0f, _backgroundView.bounds.size.width, TGPlayerStyleEditorBarHeight);
    [CATransaction commit];

    CGFloat barTop = TGPlayerStyleEditorBarTop + _safeAreaInset.top;
    CGFloat doneWidth = (CGFloat)ceil([_doneButton sizeThatFits:CGSizeZero].width) + 36.0f;
    CGFloat resetWidth = (CGFloat)ceil([_resetButton sizeThatFits:CGSizeZero].width) + 20.0f;
    CGFloat buttonY = barTop + (TGPlayerStyleEditorBarHeight - TGPlayerStyleEditorDoneHeight) / 2.0f;
    _doneButton.frame = CGRectMake(width - TGPlayerStyleEditorTrailingMargin - doneWidth, buttonY, doneWidth, TGPlayerStyleEditorDoneHeight);
    _resetButton.frame = CGRectMake(_doneButton.frame.origin.x - 4.0f - resetWidth, buttonY, resetWidth, TGPlayerStyleEditorDoneHeight);
    _titleLabel.frame = CGRectMake(TGPlayerStyleEditorTitleMargin, barTop, MAX(0.0f, _resetButton.frame.origin.x - 8.0f - TGPlayerStyleEditorTitleMargin), TGPlayerStyleEditorBarHeight);

    CGFloat scrollTop = barTop + TGPlayerStyleEditorBarHeight;
    CGRect scrollFrame = CGRectMake(0.0f, scrollTop, width, MAX(0.0f, size.height - scrollTop));
    if (!CGRectEqualToRect(_scrollView.frame, scrollFrame))
        _scrollView.frame = scrollFrame;
    if (!CGSizeEqualToSize(_arrangedSize, scrollFrame.size))
    {
        _arrangedSize = scrollFrame.size;
        [self arrangeElementsAnimated:false];
    }
}

@end
