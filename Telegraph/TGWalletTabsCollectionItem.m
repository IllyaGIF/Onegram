#import "TGWalletTabsCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"

static const CGFloat TGWalletTabsSideInset = 16.0f;
static const CGFloat TGWalletTabsMaxWidth = 430.0f;
static const CGFloat TGWalletTabsHeight = 40.0f;
static const CGFloat TGWalletTabsSelectionInset = 4.0f;

@interface TGWalletTabsCollectionItemView : TGCollectionItemView
{
    UIView *_backgroundView;
    UIView *_selectionView;
    NSArray *_buttons;
    NSUInteger _selectedIndex;
}

@property (nonatomic, copy) void (^tabPressed)(NSUInteger index);

- (void)setTitles:(NSArray *)titles;
- (void)setSelectedIndex:(NSUInteger)selectedIndex animated:(bool)animated;

@end

@implementation TGWalletTabsCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;
        _backgroundView = [[UIView alloc] init];
        _backgroundView.layer.cornerRadius = TGWalletTabsHeight / 2.0f;
        [self addSubview:_backgroundView];
        _selectionView = [[UIView alloc] init];
        _selectionView.layer.cornerRadius = (TGWalletTabsHeight - TGWalletTabsSelectionInset * 2.0f) / 2.0f;
        _selectionView.userInteractionEnabled = false;
        [_backgroundView addSubview:_selectionView];
        _buttons = @[];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _backgroundView.backgroundColor = presentation.pallete.collectionMenuCellBackgroundColor;
    _selectionView.backgroundColor = [presentation.pallete.collectionMenuVariantColor colorWithAlphaComponent:0.14f];
    [self updateButtonColors];
}

- (void)setTitles:(NSArray *)titles
{
    for (UIButton *button in _buttons)
        [button removeFromSuperview];
    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    for (NSString *title in titles)
    {
        UIButton *button = [[UIButton alloc] init];
        button.titleLabel.font = TGSemiboldSystemFontOfSize(15.0f);
        button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        button.adjustsImageWhenHighlighted = false;
        [button setTitle:title forState:UIControlStateNormal];
        [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_backgroundView addSubview:button];
        [buttons addObject:button];
    }
    _buttons = buttons;
    [self updateButtonColors];
    [self setNeedsLayout];
}

- (void)updateButtonColors
{
    TGPresentation *presentation = self.presentation;
    if (presentation == nil)
        return;
    for (NSUInteger index = 0; index < _buttons.count; index++)
    {
        UIButton *button = [_buttons objectAtIndex:index];
        UIColor *color = index == _selectedIndex ? presentation.pallete.collectionMenuTextColor : presentation.pallete.collectionMenuVariantColor;
        [button setTitleColor:color forState:UIControlStateNormal];
        [button setTitleColor:[color colorWithAlphaComponent:0.6f] forState:UIControlStateHighlighted];
        button.accessibilityTraits = index == _selectedIndex ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}

- (void)buttonPressed:(UIButton *)button
{
    NSUInteger index = [_buttons indexOfObject:button];
    if (index == NSNotFound || index == _selectedIndex)
        return;
    if (_tabPressed != nil)
        _tabPressed(index);
}

- (void)setSelectedIndex:(NSUInteger)selectedIndex animated:(bool)animated
{
    _selectedIndex = selectedIndex;
    [self updateButtonColors];
    if (animated)
    {
        [UIView animateWithDuration:0.25 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
        {
            [self layoutSelection];
        } completion:nil];
    }
    else
        [self layoutSelection];
}

- (void)layoutSelection
{
    if (_selectedIndex >= _buttons.count)
    {
        _selectionView.hidden = true;
        return;
    }
    _selectionView.hidden = false;
    UIButton *button = [_buttons objectAtIndex:_selectedIndex];
    _selectionView.frame = CGRectInset(button.frame, 0.0f, TGWalletTabsSelectionInset);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat available = MAX(1.0f, bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right - TGWalletTabsSideInset * 2.0f);
    CGFloat width = CGFloor(MIN(TGWalletTabsMaxWidth, available));
    CGFloat left = CGFloor(self.safeAreaInset.left + (bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right - width) / 2.0f);
    _backgroundView.frame = CGRectMake(left, CGFloor((bounds.size.height - TGWalletTabsHeight) / 2.0f), width, TGWalletTabsHeight);
    if (_buttons.count == 0)
        return;
    CGFloat buttonWidth = CGFloor((width - TGWalletTabsSelectionInset * 2.0f) / _buttons.count);
    for (NSUInteger index = 0; index < _buttons.count; index++)
    {
        UIButton *button = [_buttons objectAtIndex:index];
        CGFloat x = TGWalletTabsSelectionInset + buttonWidth * index;
        CGFloat w = index + 1 == _buttons.count ? width - TGWalletTabsSelectionInset - x : buttonWidth;
        button.frame = CGRectMake(x, 0.0f, w, TGWalletTabsHeight);
    }
    [self layoutSelection];
}

@end

@implementation TGWalletTabsCollectionItem

- (instancetype)initWithTitles:(NSArray *)titles
{
    self = [super init];
    if (self != nil)
    {
        _titles = titles;
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletTabsCollectionItemView class];
}

- (bool)scalesWithInterface
{
    return false;
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGWalletTabsHeight);
}

- (void)bindView:(TGWalletTabsCollectionItemView *)view
{
    [super bindView:view];
    [view setTitles:_titles];
    [view setSelectedIndex:_selectedIndex animated:false];
    __weak TGWalletTabsCollectionItem *weakSelf = self;
    view.tabPressed = ^(NSUInteger index)
    {
        __strong TGWalletTabsCollectionItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf.selectedIndex = index;
        if (strongSelf->_selectedIndexChanged != nil)
            strongSelf->_selectedIndexChanged(index);
    };
}

- (void)unbindView
{
    ((TGWalletTabsCollectionItemView *)self.boundView).tabPressed = nil;
    [super unbindView];
}

- (void)setSelectedIndex:(NSUInteger)selectedIndex
{
    if (_selectedIndex == selectedIndex)
        return;
    _selectedIndex = selectedIndex;
    [(TGWalletTabsCollectionItemView *)self.boundView setSelectedIndex:selectedIndex animated:true];
}

@end
