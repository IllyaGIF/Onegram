#import "TGEditableCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionMenuView.h"
#import "TGEditingScrollView.h"

#import "TGPresentation.h"

@interface TGEditableCollectionItemView () <TGEditingScrollViewDelegate>
{
    TGEditingScrollView *_editingScrollView;
    
    UIImageView *_deleteIndicator;
    UIButton *_actionButton;
    
    NSString *_optionText;
}

@end

@implementation TGEditableCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _enableEditing = true;
        _revealsOptionsOnSwipe = true;
        
        _editingScrollView = [[TGEditingScrollView alloc] init];
        if (iosMajorVersion() >= 11)
            _editingScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _editingScrollView.editingDelegate = self;
        [self addSubview:_editingScrollView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    if (_deleteIndicator != nil)
    {
        _deleteIndicator.image = [self indicatorImage];
    }
    if (_actionButton != nil)
    {
        [self updateActionButtonAppearance];
    }
}

- (UIImage *)indicatorImage
{
    if (_indicatorMode == TGEditableCollectionItemViewIndicatorAdd)
        return self.presentation.images.collectionMenuPlusImage;
    return [TGPresentation classicTelegramStyle] ? [self.presentation.images classicEditingMinusImage] : self.presentation.images.collectionMenuMinusImage;
}

- (void)updateActionButtonAppearance
{
    bool addMode = _indicatorMode == TGEditableCollectionItemViewIndicatorAdd;
    bool artworkButton = [TGPresentation classicTelegramStyle] && !addMode;
    _actionButton.backgroundColor = artworkButton ? [UIColor clearColor] : (addMode ? self.presentation.pallete.collectionMenuAccentColor : self.presentation.pallete.collectionMenuDestructiveColor);
    [_actionButton setBackgroundImage:artworkButton ? [self.presentation.images classicDeleteButtonImageHighlighted:false] : nil forState:UIControlStateNormal];
    [_actionButton setBackgroundImage:artworkButton ? [self.presentation.images classicDeleteButtonImageHighlighted:true] : nil forState:UIControlStateHighlighted];
    [_actionButton setTitleShadowColor:artworkButton ? UIColorRGBA(0xa30f0a, 0.2f) : nil forState:UIControlStateNormal];
    _actionButton.titleLabel.shadowOffset = artworkButton ? CGSizeMake(0.0f, -1.0f) : CGSizeZero;
    _actionButton.titleLabel.font = artworkButton ? [TGPresentation classicTelegramBoldFontOfSize:13.0f] : TGSystemFontOfSize(18.0f);
    _actionButton.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 0.0f, 0.0f, artworkButton ? 0.0f : self.safeAreaInset.right);
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    
    [_editingScrollView setOptionsAreRevealed:false];
}

- (UIView *)editingContentView
{
    return _editingScrollView;
}

- (NSString *)optionText
{
    if (_optionText == nil)
        _optionText = TGLocalized(@"Common.Delete");
    
    return _optionText;
}

- (void)setOptionText:(NSString *)optionText
{
    if (_actionButton != nil)
        [_actionButton setTitle:optionText forState:UIControlStateNormal];
    
    _optionText = optionText;
}

static TGCollectionMenuView *_findCollectionMenuView(UIView *baseView)
{
    if (baseView == nil || [baseView isKindOfClass:[TGCollectionMenuView class]])
        return (TGCollectionMenuView *)baseView;
    
    return _findCollectionMenuView(baseView.superview);
}

- (TGCollectionMenuView *)_collectionMenuView
{
    return _findCollectionMenuView(self.superview);
}

- (void)setDisableControls:(bool)disableControls {
    _disableControls = disableControls;
    _editingScrollView.userInteractionEnabled = !disableControls;
}

- (void)reorderSelfToFront
{
    int index = -1;
    int maxCellIndex = -1;
    int selfIndex = -1;
    for (UIView *sibling in self.superview.subviews)
    {
        index++;
        
        if ([sibling isKindOfClass:[TGCollectionItemView class]])
            maxCellIndex = MAX(index, maxCellIndex);
        if (sibling == self)
            selfIndex = index;
    }
    
    if (maxCellIndex != -1 && selfIndex != -1 && maxCellIndex != selfIndex)
        [self.superview exchangeSubviewAtIndex:maxCellIndex withSubviewAtIndex:selfIndex];
}

- (UIButton *)actionButton
{
    if (_actionButton == nil)
    {
        _actionButton = [[UIButton alloc] init];
        [_actionButton setTitle:self.optionText forState:UIControlStateNormal];
        [_actionButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [self updateActionButtonAppearance];
        [_actionButton addTarget:self action:@selector(optionButtonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_actionButton];
    }
    
    return _actionButton;
}

- (void)setRevealsOptionsOnSwipe:(bool)revealsOptionsOnSwipe
{
    _revealsOptionsOnSwipe = revealsOptionsOnSwipe;
    [self _updateEditingScroll];
}

- (void)_updateEditingScroll
{
    _editingScrollView.disableScroll = !_enableEditing || !_revealsOptionsOnSwipe;
}

- (void)setEnableEditing:(bool)enableEditing
{
    [self setEnableEditing:enableEditing animated:false];
}

- (void)setEnableEditing:(bool)enableEditing animated:(bool)animated
{
    if (_enableEditing != enableEditing)
    {
        _enableEditing = enableEditing;
        
        if (!_enableEditing)
            [_editingScrollView setOptionsAreRevealed:false animated:animated];
        
        [self _updateEditingScroll];
        
        if (_deleteIndicator != nil)
        {
            CGFloat deleteIndicatorAlpha = (_enableEditing && _showsDeleteIndicator) ? 1.0f : 0.0f;
            if (ABS(_deleteIndicator.alpha - deleteIndicatorAlpha) > FLT_EPSILON)
            {
                if (animated)
                {
                    [UIView animateWithDuration:0.3 animations:^
                    {
                        _deleteIndicator.alpha = deleteIndicatorAlpha;
                    }];
                }
                else
                    _deleteIndicator.alpha = deleteIndicatorAlpha;
            }
        }
    }
}

- (void)editingScrollViewOptionsOffsetChanged:(TGEditingScrollView *)__unused editingScrollView
{
    if (_editingScrollView.bounds.origin.x > FLT_EPSILON)
        [self actionButton];
    
    [self _layoutActionButton];
}

- (void)editingScrollViewWillRevealOptions:(TGEditingScrollView *)__unused editingScrollView
{
    [self reorderSelfToFront];
    
    [[self _collectionMenuView] _setEditingCell:self editing:true];
}

- (void)editingScrollViewDidHideOptions:(TGEditingScrollView *)__unused editingScrollView
{
    [[self _collectionMenuView] _setEditingCell:self editing:false];
}

- (void)setShowsDeleteIndicator:(bool)showsDeleteIndicator
{
    [self setShowsDeleteIndicator:showsDeleteIndicator animated:false];
}

- (void)setIndicatorMode:(TGEditableCollectionItemViewIndicator)indicatorMode {
    if (_indicatorMode != indicatorMode) {
        _indicatorMode = indicatorMode;
        if (_deleteIndicator != nil) {
            _deleteIndicator.image = [self indicatorImage];
        }
        if (_actionButton != nil) {
            [self updateActionButtonAppearance];
        }
    }
}

- (void)setShowsDeleteIndicator:(bool)showsDeleteIndicator animated:(bool)animated
{
    if (_showsDeleteIndicator != showsDeleteIndicator)
    {
        if (_deleteIndicator == nil)
        {
            _deleteIndicator = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 22.0f, 24.0f)];
            _deleteIndicator.image = [self indicatorImage];
            _deleteIndicator.userInteractionEnabled = true;
            [_deleteIndicator addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(deleteIndicatorTapGesture:)]];
            
            _deleteIndicator.alpha = 0.0f;
            [_editingScrollView addSubview:_deleteIndicator];
            [self _layoutDeleteIndicator];
        }
        
        _showsDeleteIndicator = showsDeleteIndicator;
        
        if (animated)
        {
            [UIView animateWithDuration:0.3 delay:0.0 options:0 animations:^
            {
                _deleteIndicator.alpha = _enableEditing && _showsDeleteIndicator ? 1.0f : 0.0f;
                [self layoutSubviews];
                
                if (!_showsDeleteIndicator)
                    [_editingScrollView setOptionsAreRevealed:false animated:false];
            } completion:nil];
        }
        else
        {
            _deleteIndicator.alpha = _enableEditing && _showsDeleteIndicator ? 1.0f : 0.0f;
            
            if (!_showsDeleteIndicator)
                [_editingScrollView setOptionsAreRevealed:false animated:false];
            
            [self setNeedsLayout];
        }
        
        _editingScrollView.lockScroll = showsDeleteIndicator;
        [self _updateEditingScroll];
    }
}

- (void)setShowsEditingOptions:(bool)showsEditingOptions animated:(bool)animated
{
    if (showsEditingOptions != _editingScrollView.optionsAreRevealed)
    {
        if (showsEditingOptions)
        {
            [self actionButton];
            [self _layoutActionButton];
        }
        
        if (showsEditingOptions || !animated)
        {
            [_editingScrollView setOptionsAreRevealed:showsEditingOptions animated:animated];
        }
        else
        {
            [UIView animateWithDuration:0.3 delay:0.0 options:0 animations:^
            {
                [_editingScrollView setOptionsAreRevealed:false animated:false];
            } completion:nil];
        }
    }
}

- (void)_layoutDeleteIndicator
{
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    CGSize deleteIndicatorSize = telegramStyle && _deleteIndicator.image != nil ? _deleteIndicator.image.size : _deleteIndicator.bounds.size;
    CGFloat indicatorLeft = telegramStyle ? CGFloor(29.0f - deleteIndicatorSize.width / 2.0f) : 12.0f;
    _deleteIndicator.frame = CGRectMake((_showsDeleteIndicator ? indicatorLeft + self.safeAreaInset.left : -deleteIndicatorSize.width), CGFloor((self.bounds.size.height - deleteIndicatorSize.height) / 2.0f) + 1.0f, deleteIndicatorSize.width, deleteIndicatorSize.height);
}

- (void)_layoutActionButton
{
    CGRect bounds = _editingScrollView.bounds;
    CGFloat optionsWidth = [_editingScrollView optionsWidth];
    
    if ([TGPresentation classicTelegramStyle] && _indicatorMode != TGEditableCollectionItemViewIndicatorAdd)
    {
        CGSize titleSize = [_actionButton.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
        CGFloat buttonWidth = MIN(MAX(61.0f, CGCeil(titleSize.width) + 16.0f), MAX(61.0f, optionsWidth - 12.0f));
        CGFloat revealedWidth = MIN(MAX(bounds.origin.x, 0.0f), optionsWidth);
        _actionButton.frame = CGRectMake(bounds.size.width - revealedWidth + optionsWidth - buttonWidth - 16.0f - self.safeAreaInset.right, CGFloor((self.bounds.size.height - 31.0f) / 2.0f), buttonWidth, 31.0f);
        _actionButton.alpha = optionsWidth > FLT_EPSILON ? revealedWidth / optionsWidth : 0.0f;
        return;
    }
    _actionButton.alpha = 1.0f;
    _actionButton.frame = CGRectMake(bounds.size.width - MIN(bounds.origin.x, optionsWidth), _optionsOffset.y, optionsWidth, bounds.size.height);
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [super setSafeAreaInset:safeAreaInset];
    if (_actionButton != nil)
        [self updateActionButtonAppearance];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGRect bounds = self.bounds;
    
    CGFloat separatorHeight = TGScreenPixel;
    
    _editingScrollView.contentSize = CGSizeMake(bounds.size.width + 82.0f + self.safeAreaInset.right, bounds.size.height + separatorHeight);
    _editingScrollView.frame = CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height + separatorHeight);
    
    if (_deleteIndicator != nil)
        [self _layoutDeleteIndicator];
}

#pragma mark -

- (void)_requestSelection
{
    [[self _collectionMenuView] _selectCell:self];
}

#pragma mark -

- (void)deleteIndicatorTapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        if (_disableControls) {
            if (_customOpenControls) {
                _customOpenControls();
            }
        } else {
            [self actionButton];
            [self _layoutActionButton];
            
            [_editingScrollView setOptionsAreRevealed:true animated:true];
        }
    }
}

- (void)optionButtonPressed:(UIButton *)button
{
    if (button == _actionButton)
        [self deleteAction];
}

- (void)deleteAction
{
}

- (UIView *)hitTestDeleteIndicator:(CGPoint)point {
    if (_deleteIndicator != nil) {
        CGPoint converted = [self convertPoint:point toView:_deleteIndicator];
        if (CGRectContainsPoint(_deleteIndicator.bounds, converted)) {
            return _deleteIndicator;
        }
    }
    return nil;
}

@end
