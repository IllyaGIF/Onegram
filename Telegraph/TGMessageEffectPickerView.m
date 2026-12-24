#import "TGMessageEffectPickerView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessageEffects.h"
#import "TGPresentation.h"

static const CGFloat TGMessageEffectPickerCellSide = 44.0f;
static const CGFloat TGMessageEffectPickerHeaderHeight = 40.0f;
static const CGFloat TGMessageEffectPickerInset = 6.0f;
static const CGFloat TGMessageEffectPickerMargin = 8.0f;
static const CGFloat TGMessageEffectPickerTopMargin = 28.0f;
static const NSUInteger TGMessageEffectPickerMaxColumns = 6;
static const NSUInteger TGMessageEffectPickerMaxVisibleRows = 4;

@interface TGMessageEffectPickerView ()
{
    int64_t _peerId;
    CGRect _sourceRect;
    NSArray *_effects;
    NSMutableArray *_effectButtons;
    
    UIButton *_dismissButton;
    UIView *_panelView;
    UILabel *_titleLabel;
    UIButton *_removeButton;
    UIScrollView *_scrollView;
    UILabel *_loadingLabel;
}

@end

@implementation TGMessageEffectPickerView

+ (void)presentInView:(UIView *)view sourceRect:(CGRect)sourceRect peerId:(int64_t)peerId
{
    if (view == nil || peerId == 0)
        return;
    TGMessageEffectPickerView *pickerView = [[TGMessageEffectPickerView alloc] initWithFrame:view.bounds sourceRect:sourceRect peerId:peerId];
    [view addSubview:pickerView];
    if (iosMajorVersion() >= 4)
    {
        pickerView.alpha = 0.0f;
        [UIView animateWithDuration:0.18 animations:^
        {
            pickerView.alpha = 1.0f;
        }];
    }
}

- (instancetype)initWithFrame:(CGRect)frame sourceRect:(CGRect)sourceRect peerId:(int64_t)peerId
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _peerId = peerId;
        _sourceRect = sourceRect;
        _effectButtons = [[NSMutableArray alloc] init];
        
        TGPresentationPallete *pallete = [TGPresentation current].pallete;
        
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.2f];
        
        _dismissButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _dismissButton.frame = self.bounds;
        _dismissButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_dismissButton addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_dismissButton];
        
        _panelView = [[UIView alloc] init];
        _panelView.backgroundColor = pallete.backgroundColor;
        _panelView.layer.cornerRadius = 12.0f;
        _panelView.clipsToBounds = true;
        [self addSubview:_panelView];
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(15.0f);
        _titleLabel.textColor = pallete.textColor;
        _titleLabel.text = TGLocalized(@"MessageEffects.Title");
        [_panelView addSubview:_titleLabel];
        
        _removeButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _removeButton.titleLabel.font = TGSystemFontOfSize(15.0f);
        [_removeButton setTitle:TGLocalized(@"MessageEffects.Remove") forState:UIControlStateNormal];
        [_removeButton setTitleColor:pallete.destructiveColor forState:UIControlStateNormal];
        [_removeButton addTarget:self action:@selector(removePressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_removeButton];
        
        _scrollView = [[UIScrollView alloc] init];
        _scrollView.backgroundColor = [UIColor clearColor];
        _scrollView.showsHorizontalScrollIndicator = false;
        [_panelView addSubview:_scrollView];
        
        _loadingLabel = [[UILabel alloc] init];
        _loadingLabel.backgroundColor = [UIColor clearColor];
        _loadingLabel.font = TGSystemFontOfSize(14.0f);
        _loadingLabel.textColor = pallete.secondaryTextColor;
        _loadingLabel.textAlignment = NSTextAlignmentCenter;
        _loadingLabel.text = TGLocalized(@"MessageEffects.Loading");
        [_panelView addSubview:_loadingLabel];
        
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(catalogUpdated:) name:TGMessageEffectsCatalogDidUpdateNotification object:nil];
        
        [self reloadEffects];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)catalogUpdated:(NSNotification *)__unused notification
{
    [self reloadEffects];
}

- (void)reloadEffects
{
    for (UIButton *button in _effectButtons)
        [button removeFromSuperview];
    [_effectButtons removeAllObjects];
    
    _effects = [TGMessageEffects selectableEffects];
    int64_t selectedEffectId = [TGMessageEffects pendingEffectIdForPeerId:_peerId];
    TGPresentationPallete *pallete = [TGPresentation current].pallete;
    NSInteger index = 0;
    for (TGMessageEffect *effect in _effects)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = index;
        button.titleLabel.font = TGSystemFontOfSize(28.0f);
        button.accessibilityLabel = effect.emoticon;
        button.layer.cornerRadius = 8.0f;
        button.backgroundColor = effect.effectId == selectedEffectId ? pallete.selectionColor : [UIColor clearColor];
        [button setTitle:effect.emoticon forState:UIControlStateNormal];
        [button addTarget:self action:@selector(effectPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:button];
        [_effectButtons addObject:button];
        index++;
    }
    _removeButton.hidden = selectedEffectId == 0;
    _loadingLabel.hidden = _effects.count != 0;
    _scrollView.hidden = _effects.count == 0;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    NSUInteger columns = MAX((NSUInteger)1, MIN(TGMessageEffectPickerMaxColumns, (NSUInteger)((size.width - TGMessageEffectPickerMargin * 2.0f - TGMessageEffectPickerInset * 2.0f) / TGMessageEffectPickerCellSide)));
    CGFloat panelWidth = columns * TGMessageEffectPickerCellSide + TGMessageEffectPickerInset * 2.0f;
    NSUInteger rows = (_effects.count + columns - 1) / columns;
    CGFloat gridHeight = rows * TGMessageEffectPickerCellSide;
    CGFloat contentHeight = _effects.count == 0 ? TGMessageEffectPickerCellSide : MIN(gridHeight, TGMessageEffectPickerMaxVisibleRows * TGMessageEffectPickerCellSide);
    CGFloat panelHeight = TGMessageEffectPickerHeaderHeight + contentHeight + TGMessageEffectPickerInset;
    
    CGFloat panelX = MAX(TGMessageEffectPickerMargin, MIN(size.width - panelWidth - TGMessageEffectPickerMargin, CGRectGetMaxX(_sourceRect) - panelWidth));
    CGFloat panelY = MAX(TGMessageEffectPickerTopMargin, CGRectGetMinY(_sourceRect) - panelHeight - TGMessageEffectPickerInset);
    _panelView.frame = CGRectMake(CGFloor(panelX), CGFloor(panelY), panelWidth, panelHeight);
    
    [_removeButton sizeToFit];
    CGFloat removeWidth = _removeButton.hidden ? 0.0f : MIN(_removeButton.frame.size.width, panelWidth / 2.0f);
    _removeButton.frame = CGRectMake(panelWidth - removeWidth - 12.0f, 0.0f, removeWidth, TGMessageEffectPickerHeaderHeight);
    _titleLabel.frame = CGRectMake(12.0f, 0.0f, MAX(0.0f, panelWidth - removeWidth - 32.0f), TGMessageEffectPickerHeaderHeight);
    
    _scrollView.frame = CGRectMake(TGMessageEffectPickerInset, TGMessageEffectPickerHeaderHeight, panelWidth - TGMessageEffectPickerInset * 2.0f, contentHeight);
    _scrollView.contentSize = CGSizeMake(_scrollView.frame.size.width, gridHeight);
    _loadingLabel.frame = _scrollView.frame;
    
    NSUInteger index = 0;
    for (UIButton *button in _effectButtons)
    {
        button.frame = CGRectMake((index % columns) * TGMessageEffectPickerCellSide, (index / columns) * TGMessageEffectPickerCellSide, TGMessageEffectPickerCellSide, TGMessageEffectPickerCellSide);
        index++;
    }
}

- (void)effectPressed:(UIButton *)button
{
    NSUInteger index = (NSUInteger)button.tag;
    if (index >= _effects.count)
        return;
    TGMessageEffect *effect = _effects[index];
    bool alreadySelected = [TGMessageEffects pendingEffectIdForPeerId:_peerId] == effect.effectId;
    [TGMessageEffects setPendingEffectId:alreadySelected ? 0 : effect.effectId forPeerId:_peerId];
    [self dismiss];
}

- (void)removePressed
{
    [TGMessageEffects setPendingEffectId:0 forPeerId:_peerId];
    [self dismiss];
}

- (void)dismiss
{
    self.userInteractionEnabled = false;
    if (iosMajorVersion() >= 4)
    {
        [UIView animateWithDuration:0.18 animations:^
        {
            self.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [self removeFromSuperview];
        }];
    }
    else
        [self removeFromSuperview];
}

@end
