#import "TGCollectionMenuController.h"
#import "../OnegramRuntime/OGPluginAvailability.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#endif

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGSettingsAppearance.h"
#import "../OnegramUI/Lists/OGSettingsCell.h"

#import "TGCollectionMenuView.h"
#import "TGHeaderCollectionItem.h"
#import "TGCollectionMenuLayout.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialFormView.h"
#import "TGMaterialNavigationBarDecorator.h"
#endif

static UIColor *TGCollectionMenuClassicBackgroundColor(void)
{
    static UIColor *backgroundColor = nil;
    static dispatch_once_t backgroundOnce;
    dispatch_once(&backgroundOnce, ^
    {
        UIImage *pattern = OGPlatformBundledArtwork(@"SettingsBackground", @"png", @"ClassicIOS6", OGPlatformArtworkDensity());
        backgroundColor = pattern != nil ? [UIColor colorWithPatternImage:pattern] : UIColorRGB(0xc9d4dd);
    });
    return backgroundColor;
}

@interface TGCollectionMenuSection ()

- (void)insertItem:(TGCollectionItem *)item atIndex:(NSUInteger)index;
- (void)deleteItemAtIndex:(NSUInteger)index;
- (void)replaceItemAtIndex:(NSUInteger)index withItem:(TGCollectionItem *)item;

@end

@interface TGCollectionMenuController ()
<
PSUICollectionViewDataSource,
PSUICollectionViewDelegateFlowLayout,
TGCollectionMenuViewDelegate,
TGCollectionMenuLayoutDataSource,
TGCollectionMenuLayoutDelegateFlowLayout
#if ONEGRAM_MATERIAL
, TGMaterialNavigationPage
#endif
>
{
    bool _editingMode;
    
    NSMutableSet *_collectionRegisteredIdentifiers;
    
    CGFloat _currentLayoutWidth;
    
    UIView *_headerBackgroundView;
    UIView *_brandedScreenBackgroundView;
    
    id<SDisposable> _presentationDisposable;
    
    __weak TGNavigationController *_weakNavController;
    
    NSString *_focusedItemTitle;
    NSString *_focusedItemHeader;
    NSUInteger _focusAttemptsLeft;
}

@end


@implementation TGCollectionMenuController

- (id)init
{
    self = [super init];
    
    if (self)
    {
        _menuSections = [[TGCollectionMenuSectionList alloc] init];
        
        __weak TGCollectionMenuController *weakSelf = self;
        
        _presentationDisposable = [TGPresentation.signal startWithNext:^(TGPresentation *next)
                                   {
                                       __strong TGCollectionMenuController *strongSelf = weakSelf;
                                       
                                       if (strongSelf != nil)
                                           [strongSelf setPresentation:next];
                                   }];
    }
    
    return self;
}

- (bool)usesBrandedScreenBackground
{
    return [TGPresentation brandedIOS6Style] && [OGTheme brandedTheme].settingsAppearance.screenBackgroundSurfaceStyle != nil;
}

- (UIColor *)collectionMenuBackgroundColor
{
    if ([self usesBrandedScreenBackground])
        return [UIColor clearColor];
    if ([TGPresentation brandedIOS6Style])
        return [OGSettingsCell legacyCollectionBackgroundColorWithTheme:[OGTheme brandedTheme]];
    return [TGPresentation classicThemeStyle] && !_presentation.pallete.isDark ? TGCollectionMenuClassicBackgroundColor() : _presentation.pallete.collectionMenuBackgroundColor;
}

- (TGNavigationBarBackgroundVariant)navigationBarBackgroundVariant
{
    return [self usesBrandedScreenBackground] ? TGNavigationBarBackgroundVariantGloss : TGNavigationBarBackgroundVariantDefault;
}

- (void)updateBrandedScreenBackground
{
    if (![self isViewLoaded])
        return;

    UIColor *screenBackgroundColor = [self usesBrandedScreenBackground] ? [OGSettingsCell legacyScreenBackgroundColorWithTheme:[OGTheme brandedTheme]] : nil;
    if (screenBackgroundColor == nil)
    {
        [_brandedScreenBackgroundView removeFromSuperview];
        _brandedScreenBackgroundView = nil;
        return;
    }

    if (_brandedScreenBackgroundView == nil)
    {
        _brandedScreenBackgroundView = [[UIView alloc] init];
        _brandedScreenBackgroundView.userInteractionEnabled = false;
        [self.view insertSubview:_brandedScreenBackgroundView atIndex:0];
    }
    _brandedScreenBackgroundView.backgroundColor = screenBackgroundColor;

    CGFloat navigationBarHeight = self.navigationController.navigationBar.frame.size.height;
    CGFloat top = MAX(0.0f, self.controllerInset.top - navigationBarHeight);
    CGSize viewSize = self.view.bounds.size;
    _brandedScreenBackgroundView.frame = CGRectMake(0.0f, top, viewSize.width, MAX(0.0f, viewSize.height - top));
}

- (void)dealloc
{
    _collectionView.delegate = nil;
    _collectionView.dataSource = nil;
    [_collectionView removeFromSuperview];
    
    [_presentationDisposable dispose];
    
    if (iosMajorVersion() >= 7)
    {
        TGNavigationController *navController = _weakNavController;
        
        if (navController != nil)
            navController.interactivePopGestureRecognizer.enabled = true;
    }
}

- (void)enterEditingMode:(bool)animated
{
    if (!_editingMode)
    {
        _editingMode = true;
        
        [_collectionView setEditing:true animated:animated];
        
        [self didEnterEditingMode:animated];
        
        if (iosMajorVersion() >= 7)
            self.navigationController.interactivePopGestureRecognizer.enabled = false;
    }
}

- (void)leaveEditingMode:(bool)animated
{
    if (_editingMode)
    {
        _editingMode = false;
        
        [_collectionView setEditing:false animated:animated];
        
        [self didLeaveEditingMode:animated];
        
        if (iosMajorVersion() >= 7)
            self.navigationController.interactivePopGestureRecognizer.enabled = true;
    }
}

- (void)didEnterEditingMode:(bool)__unused animated
{
}

- (void)didLeaveEditingMode:(bool)__unused animated
{
}

- (void)_resetCollectionView
{
    if (_collectionView != nil)
    {
#if ONEGRAM_MATERIAL
        [(TGMaterialFormView *)_collectionView.contentHost invalidate];
#endif
        _collectionView.delegate = nil;
        _collectionView.dataSource = nil;
        
        [_collectionView removeFromSuperview];
    }
    
    _currentLayoutWidth = self.view.frame.size.width;
    
    _collectionRegisteredIdentifiers = [[NSMutableSet alloc] init];
    
    _collectionLayout = [[TGCollectionMenuLayout alloc] init];
    
    _collectionView = [[TGCollectionMenuView alloc] initWithFrame:self.view.bounds
                                             collectionViewLayout:_collectionLayout];
    
    if (iosMajorVersion() >= 11)
        _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    
    _collectionView.backgroundColor = nil;
    _collectionView.opaque = false;
    
    _collectionView.autoresizingMask =
    UIViewAutoresizingFlexibleWidth |
    UIViewAutoresizingFlexibleHeight;
    
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    
    _collectionView.alwaysBounceVertical = true;
    
    [_collectionView registerClass:[TGCollectionItemView class]
        forCellWithReuseIdentifier:@"_empty"];
    
    __weak TGCollectionMenuController *weakSelf = self;
    
    _collectionView.layoutForSize = ^(CGSize size)
    {
        __strong TGCollectionMenuController *strongSelf = weakSelf;
        
        if (strongSelf != nil)
        {
            strongSelf->_currentLayoutWidth = size.width;
            
            [strongSelf->_collectionLayout invalidateLayout];
            
            [strongSelf->_collectionView setNeedsLayout];
            [strongSelf->_collectionView layoutSubviews];
        }
    };
    
#if ONEGRAM_MATERIAL
    if ([self usesMaterialContent])
    {
        TGMaterialFormView *materialView = [[TGMaterialFormView alloc] initWithController:self collectionView:_collectionView];
        [_collectionView addSubview:materialView];
        _collectionView.contentHost = materialView;
        [materialView setEditing:_editingMode];
    }
#endif
    
    [self.view insertSubview:_collectionView
                aboveSubview:_headerBackgroundView];
}

- (bool)supportsMaterialContent
{
    return true;
}

#if ONEGRAM_MATERIAL
- (bool)usesMaterialContent
{
    return [self supportsMaterialContent] && [TGMaterialFormView available];
}

- (TGPresentationPallete *)materialNavigationPagePallete
{
    return [(TGMaterialFormView *)_collectionView.contentHost contentPallete];
}

- (UIColor *)materialNavigationEdgeColor
{
    TGMaterialFormView *materialView = (TGMaterialFormView *)_collectionView.contentHost;
    return [materialView displaysProfileHeader] ? [materialView contentPallete].accentContainerColor : nil;
}

- (void)updateMaterialContent
{
    if (_collectionView == nil)
        return;
    
    if ((_collectionView.contentHost != nil) == [self usesMaterialContent])
    {
        [(TGMaterialFormView *)_collectionView.contentHost updatePresentation];
        return;
    }
    
    UIEdgeInsets contentInset = _collectionView.contentInset;
    bool hidden = _collectionView.hidden;
    [self _resetCollectionView];
    _collectionView.hidden = hidden;
    _collectionView.contentInset = contentInset;
    _collectionView.scrollIndicatorInsets = contentInset;
    if (_collectionView.contentHost == nil)
        [_collectionView setContentOffset:CGPointMake(0.0f, -contentInset.top) animated:false];
}
#endif

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    if ([self isViewLoaded])
    {
        UIColor *backgroundColor = [self collectionMenuBackgroundColor];
        self.view.backgroundColor = backgroundColor;
        _headerBackgroundView.backgroundColor = backgroundColor;
        [self updateBrandedScreenBackground];
    }
    
    for (TGCollectionMenuSection *section in _menuSections.sections)
    {
        for (TGCollectionItem *listItem in section.items)
        {
            [listItem setPresentation:presentation];
        }
    }
    
#if ONEGRAM_MATERIAL
    if ([self isViewLoaded])
        [self updateMaterialContent];
#endif
}

- (void)_ensureBinding
{
    for (NSIndexPath *indexPath in _collectionView.indexPathsForVisibleItems)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
        {
            TGCollectionItemView *itemView =
            (TGCollectionItemView *)[_collectionView cellForItemAtIndexPath:indexPath];
            
            if (itemView.boundItem == nil)
                [item bindView:itemView];
        }
    }
}

- (void)collectionMenuViewDidEnterEditingMode:(TGCollectionMenuView *)__unused collectionMenuView
{
    if (!_editingMode)
    {
        _editingMode = true;
        
        [self didEnterEditingMode:true];
    }
}

- (void)collectionMenuViewDidLeaveEditingMode:(TGCollectionMenuView *)__unused collectionMenuView
{
    if (_editingMode)
    {
        _editingMode = false;
        
        [self didLeaveEditingMode:true];
    }
}

- (NSIndexPath *)indexPathForItem:(TGCollectionItem *)item
{
    int sectionIndex = -1;
    
    for (TGCollectionMenuSection *section in _menuSections.sections)
    {
        sectionIndex++;
        
        int itemIndex = -1;
        
        for (TGCollectionItem *listItem in section.items)
        {
            itemIndex++;
            
            if (listItem == item)
            {
                return [NSIndexPath indexPathForItem:itemIndex
                                           inSection:sectionIndex];
            }
        }
    }
    
    return nil;
}

- (void)focusItemWithTitle:(NSString *)title header:(NSString *)header
{
    _focusedItemTitle = [title copy];
    _focusedItemHeader = [header copy];
    _focusAttemptsLeft = 10;
}

- (NSIndexPath *)indexPathForItemWithTitle:(NSString *)title header:(NSString *)header
{
    NSInteger sectionIndex = -1;
    for (TGCollectionMenuSection *section in _menuSections.sections)
    {
        sectionIndex++;
        NSInteger itemIndex = -1;
        NSString *currentHeader = nil;
        for (TGCollectionItem *item in section.items)
        {
            itemIndex++;
            if ([item isKindOfClass:[TGHeaderCollectionItem class]])
            {
                currentHeader = ((TGHeaderCollectionItem *)item).title;
                continue;
            }
            if (![item respondsToSelector:@selector(title)] || (header.length != 0 && ![header isEqualToString:currentHeader]))
                continue;
            if ([title isEqual:[item valueForKey:@"title"]])
                return [NSIndexPath indexPathForItem:itemIndex inSection:sectionIndex];
        }
    }
    return nil;
}

- (void)revealFocusedItemWithTitle
{
    if (_focusedItemTitle == nil)
        return;
    NSIndexPath *indexPath = [self indexPathForItemWithTitle:_focusedItemTitle header:_focusedItemHeader];
    if (indexPath != nil || _focusAttemptsLeft == 0)
    {
        _focusedItemTitle = nil;
        _focusedItemHeader = nil;
        if (indexPath != nil)
            [_collectionView focusItemAtIndexPath:indexPath];
        return;
    }
    _focusAttemptsLeft--;
    __weak TGCollectionMenuController *weakSelf = self;
    TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
    {
        __strong TGCollectionMenuController *strongSelf = weakSelf;
        [strongSelf revealFocusedItemWithTitle];
    });
}

- (NSUInteger)indexForSection:(TGCollectionMenuSection *)section
{
    int index = -1;
    
    for (TGCollectionMenuSection *listSection in _menuSections.sections)
    {
        index++;
        
        if (listSection == section)
            return (NSUInteger)index;
    }
    
    return NSNotFound;
}

- (void)loadView
{
    [super loadView];
    
    if (TGIsPad())
    {
        self.view.frame = self.navigationController.view.bounds;
    }
    
    self.view.backgroundColor = [self collectionMenuBackgroundColor];
    
    _headerBackgroundView =
    [[UIView alloc] initWithFrame:CGRectMake(
                                             0.0f,
                                             0.0f,
                                             self.view.frame.size.width,
                                             self.controllerInset.top
                                             )];
    
    _headerBackgroundView.backgroundColor = self.view.backgroundColor;
    
    [self.view addSubview:_headerBackgroundView];
    
    [self _resetCollectionView];
    
    [self setExplicitTableInset:UIEdgeInsetsMake(-(TGScreenPixel), 0, 0, 0)];
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];

    [self updateBrandedScreenBackground];
#if OG_PLUGINS_AVAILABLE
    OGPluginUIProfileEvent(self, OGPluginUIConversationPhaseCreate);
#endif
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self updateBrandedScreenBackground];
}

#pragma mark -

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    
    if ([self isViewLoaded])
    {
        _headerBackgroundView.frame =
        CGRectMake(
                   0.0f,
                   0.0f,
                   self.view.frame.size.width,
                   self.controllerInset.top
                   );
        
        for (TGCollectionItemView *itemView in [_collectionView visibleCells])
        {
            itemView.safeAreaInset = self.controllerSafeAreaInset;
        }

        [self updateBrandedScreenBackground];
    }
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self revealFocusedItemWithTitle];
    
    _weakNavController = (TGNavigationController *)self.navigationController;
    
    if (_editingMode && iosMajorVersion() >= 7)
    {
        TGNavigationController *navController = _weakNavController;
        
        if (navController != nil)
            navController.interactivePopGestureRecognizer.enabled = false;
    }
#if OG_PLUGINS_AVAILABLE
    OGPluginUIProfileEvent(self, OGPluginUIConversationPhaseVisible);
#endif
}

- (void)viewWillAppear:(BOOL)animated
{
    for (NSIndexPath *indexPath in [_collectionView indexPathsForSelectedItems])
    {
        [_collectionView deselectItemAtIndexPath:indexPath
                                        animated:animated];
    }
    
    [super viewWillAppear:animated];
#if OG_PLUGINS_AVAILABLE
    OGPluginUIProfileEvent(self, OGPluginUIConversationPhaseResume);
#endif
}

- (void)viewWillDisappear:(BOOL)animated
{
    if (!self.disableStopScrolling)
        [_collectionView stopScrollingAnimation];
    
#if OG_PLUGINS_AVAILABLE
    OGPluginUIProfileEvent(self, OGPluginUIConversationPhasePause);
#endif
    [super viewWillDisappear:animated];
}

- (void)viewDidDisappear:(BOOL)animated
{
    if (iosMajorVersion() >= 7)
    {
        TGNavigationController *navController = _weakNavController;
        
        if (navController != nil)
            navController.interactivePopGestureRecognizer.enabled = true;
    }
    
    [super viewDidDisappear:animated];
#if OG_PLUGINS_AVAILABLE
    OGPluginUIProfileEvent(self, OGPluginUIConversationPhaseHidden);
#endif
}


- (NSInteger)numberOfSectionsInCollectionView:(PSUICollectionView *)collectionView
{
    if (collectionView == _collectionView)
        return _menuSections.sections.count;
    
    return 0;
}

- (NSInteger)collectionView:(PSUICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section
{
    if (collectionView == _collectionView &&
        section < (NSInteger)_menuSections.sections.count)
    {
        return ((TGCollectionMenuSection *)
                _menuSections.sections[section]).items.count;
    }
    
    return 0;
}

- (void)updateItem:(TGCollectionItem *)item
          itemView:(TGCollectionItemView *)itemView
positionAtIndexPath:(NSIndexPath *)indexPath
    ignoreDragging:(bool)ignoreDragging
          animated:(bool)animated
{
    TGCollectionItem *previousItem = nil;
    
    if (indexPath.item > 0)
    {
        if (ignoreDragging ||
            _collectionLayout.selectedItemIndexPath == nil ||
            ![_collectionLayout.selectedItemIndexPath
              isEqual:[NSIndexPath indexPathForItem:indexPath.item - 1
                                          inSection:indexPath.section]])
        {
            previousItem =
            ((TGCollectionMenuSection *)
             _menuSections.sections[indexPath.section]).items[indexPath.item - 1];
        }
    }
    
    TGCollectionItem *nextItem = nil;
    
    if (indexPath.item <
        (NSInteger)((TGCollectionMenuSection *)
                    _menuSections.sections[indexPath.section]).items.count - 1)
    {
        if (ignoreDragging ||
            _collectionLayout.selectedItemIndexPath == nil ||
            ![_collectionLayout.selectedItemIndexPath
              isEqual:[NSIndexPath indexPathForItem:indexPath.item + 1
                                          inSection:indexPath.section]])
        {
            nextItem =
            ((TGCollectionMenuSection *)
             _menuSections.sections[indexPath.section]).items[indexPath.item + 1];
        }
    }
    
    int itemPositionMask = 0;
    
    if (!item.transparent)
    {
        if (previousItem == nil || previousItem.transparent)
            itemPositionMask |= TGCollectionItemViewPositionFirstInBlock;
        
        if (nextItem == nil || nextItem.transparent)
            itemPositionMask |= TGCollectionItemViewPositionLastInBlock;
        
        if (itemPositionMask == 0)
            itemPositionMask = TGCollectionItemViewPositionMiddleInBlock;
    }
    
    [itemView setItemPosition:itemPositionMask
                     animated:animated];
}

- (PSUICollectionViewCell *)collectionView:(TGCollectionMenuView *)collectionView
                    cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGCollectionItem *item =
    indexPath.section < (NSInteger)_menuSections.sections.count &&
    indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                _menuSections.sections[indexPath.section]).items.count
    ? ((TGCollectionMenuSection *)
       _menuSections.sections[indexPath.section]).items[indexPath.item]
    : nil;
    
    if (item != nil)
    {
        if (item.presentation != _presentation)
            item.presentation = _presentation;
        
        TGCollectionItemView *itemView =
        [item dequeueItemView:collectionView
        registeredIdentifiers:_collectionRegisteredIdentifiers
                 forIndexPath:indexPath];
        
        if (itemView.boundItem != nil)
            [itemView.boundItem unbindView];
        
        itemView.safeAreaInset = self.controllerSafeAreaInset;
        
        [self updateItem:item
                itemView:itemView
     positionAtIndexPath:indexPath
          ignoreDragging:false
                animated:false];
        
        [item bindView:itemView];
        
        [collectionView setupCellForEditing:itemView];
        
        return itemView;
    }
    
    return [collectionView dequeueReusableCellWithReuseIdentifier:@"_empty"
                                                     forIndexPath:indexPath];
}

- (void)collectionView:(TGCollectionMenuView *)__unused collectionView
       willDisplayCell:(PSUICollectionViewCell *)__unused cell
    forItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (iosMajorVersion() >= 8)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
            [self willDisplayItem:item];
    }
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView
didEndDisplayingCell:(TGCollectionItemView *)cell
forItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    [cell.boundItem unbindView];
}

- (UIEdgeInsets)layoutInsetsForSectionAtIndex:(NSInteger)index
{
    if (index >= (NSInteger)_menuSections.sections.count)
        return UIEdgeInsetsZero;
    TGCollectionMenuSection *section = _menuSections.sections[index];
    UIEdgeInsets insets = section.insets;
    if (section.items.count == 0 || ![(TGCollectionItem *)section.items[0] spansContainerWidth])
    {
        CGFloat margin = TGCollectionItemViewPadSideMargin(_collectionView.frame.size.width);
        insets.left += margin;
        insets.right += margin;
    }
    return insets;
}

- (CGSize)collectionView:(PSUICollectionView *)collectionView
layout:(PSUICollectionViewLayout *)__unused collectionViewLayout
sizeForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGCollectionItem *item =
    indexPath.section < (NSInteger)_menuSections.sections.count &&
    indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                _menuSections.sections[indexPath.section]).items.count
    ? ((TGCollectionMenuSection *)
       _menuSections.sections[indexPath.section]).items[indexPath.item]
    : nil;
    
    CGSize layoutSize = collectionView.frame.size;
    
    UIInterfaceOrientation orientation = UIInterfaceOrientationPortrait;
    
    if (layoutSize.width > layoutSize.height)
        orientation = UIInterfaceOrientationLandscapeLeft;
    
    if (item != nil)
    {
        UIEdgeInsets layoutInsets = [self layoutInsetsForSectionAtIndex:indexPath.section];
        UIEdgeInsets sectionInsets = ((TGCollectionMenuSection *)_menuSections.sections[indexPath.section]).insets;
        layoutSize.width -= (layoutInsets.left - sectionInsets.left) + (layoutInsets.right - sectionInsets.right);
        CGSize itemSize = [item itemSizeForContainerSize:layoutSize
                                           safeAreaInset:[TGViewController safeAreaInsetForOrientation:orientation]];
        if ([item scalesWithInterface] && itemSize.height > FLT_EPSILON)
            itemSize.height = OGInterfaceMetric(itemSize.height);
        if (iosMajorVersion() < 7)
        {
            CGFloat maximumWidth = MAX(TGScreenPixel, collectionView.bounds.size.width - layoutInsets.left - layoutInsets.right);
            if (itemSize.width >= maximumWidth)
                itemSize.width = maximumWidth;
        }
        return itemSize;
    }
    
    return CGSizeZero;
}

- (CGFloat)collectionView:(PSUICollectionView *)__unused collectionView
layout:(PSUICollectionViewLayout *)__unused collectionViewLayout
minimumLineSpacingForSectionAtIndex:(NSInteger)__unused section
{
    return 0.0f;
}

- (UIEdgeInsets)collectionView:(PSUICollectionView *)collectionView
layout:(PSUICollectionViewLayout *)__unused collectionViewLayout
insetForSectionAtIndex:(NSInteger)section
{
    if (collectionView == _collectionView)
        return [self layoutInsetsForSectionAtIndex:section];
    
    return UIEdgeInsetsZero;
}

- (BOOL)collectionView:(PSUICollectionView *)collectionView
shouldHighlightItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (collectionView == _collectionView)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
            return item.highlightable;
    }
    
    return false;
}

- (BOOL)collectionView:(PSUICollectionView *)collectionView
shouldSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (collectionView == _collectionView)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
            return item.selectable;
    }
    
    return false;
}

- (void)collectionView:(PSUICollectionView *)collectionView
didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (collectionView == _collectionView)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
        {
            [item itemSelected:self];
            
            if (item.deselectAutomatically)
            {
                [collectionView deselectItemAtIndexPath:indexPath
                                               animated:true];
            }
        }
    }
}

- (BOOL)collectionView:(PSUICollectionView *)collectionView
shouldShowMenuForItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (collectionView == _collectionView)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
            return [item itemWantsMenu];
    }
    
    return false;
}

- (BOOL)collectionView:(PSUICollectionView *)collectionView
canPerformAction:(SEL)action
forItemAtIndexPath:(NSIndexPath *)indexPath
withSender:(id)__unused sender
{
    if (collectionView == _collectionView)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
            return [item itemCanPerformAction:action];
    }
    
    return false;
}

- (void)collectionView:(PSUICollectionView *)collectionView
performAction:(SEL)action
forItemAtIndexPath:(NSIndexPath *)indexPath
withSender:(id)__unused sender
{
    if (collectionView == _collectionView)
    {
        TGCollectionItem *item =
        indexPath.section < (NSInteger)_menuSections.sections.count &&
        indexPath.row < (NSInteger)((TGCollectionMenuSection *)
                                    _menuSections.sections[indexPath.section]).items.count
        ? ((TGCollectionMenuSection *)
           _menuSections.sections[indexPath.section]).items[indexPath.item]
        : nil;
        
        if (item != nil)
            [item itemPerformAction:action];
    }
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView
itemAtIndexPath:(NSIndexPath *)fromIndexPath
willMoveToIndexPath:(NSIndexPath *)toIndexPath
{
    TGCollectionMenuSection *fromSection =
    _menuSections.sections[fromIndexPath.section];
    
    TGCollectionMenuSection *toSection =
    _menuSections.sections[toIndexPath.section];
    
    if (fromSection == toSection)
    {
        NSInteger fromIndex = fromIndexPath.item;
        
        id item = fromSection.items[fromIndex];
        
        NSInteger toIndex = toIndexPath.item;
        
        [fromSection deleteItemAtIndex:fromIndex];
        [fromSection insertItem:item atIndex:toIndex];
    }
    else
    {
        id item = fromSection.items[fromIndexPath.item];
        
        [fromSection deleteItemAtIndex:fromIndexPath.item];
        [toSection insertItem:item atIndex:toIndexPath.item];
    }
}

- (void)animateCollectionCrossfade
{
    UIView *snapshotView =
    [self.collectionView snapshotViewAfterScreenUpdates:false];
    
    [self.view insertSubview:snapshotView
                aboveSubview:self.collectionView];
    
    [UIView animateWithDuration:0.3
                     animations:^
     {
         snapshotView.alpha = 0.0f;
     }
                     completion:^(__unused BOOL finished)
     {
         [snapshotView removeFromSuperview];
     }];
}

- (void)updateItemPositions
{
    [self updateItemPositions:false];
}

- (void)updateItemPositions:(bool)ignoreDragging
{
    if (_collectionView.contentHost != nil)
        return;
    for (NSIndexPath *indexPath in [_collectionView indexPathsForVisibleItems])
    {
        TGCollectionMenuSection *section =
        _menuSections.sections[indexPath.section];
        
        TGCollectionItem *item =
        section.items[indexPath.item];
        
        TGCollectionItemView *itemView =
        (TGCollectionItemView *)[_collectionView cellForItemAtIndexPath:indexPath];
        
        [self updateItem:item
                itemView:itemView
     positionAtIndexPath:indexPath
          ignoreDragging:ignoreDragging
                animated:true];
    }
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView
itemAtIndexPath:(NSIndexPath *)__unused fromIndexPath
willBeginMovingToIndexPath:(NSIndexPath *)__unused toIndexPath
{
    [self updateItemPositions:false];
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView
layout:(PSUICollectionViewLayout *)__unused collectionViewLayout
willEndDraggingItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    [self updateItemPositions:true];
}

- (void)collectionView:(PSUICollectionView *)collectionView
layout:(PSUICollectionViewLayout *)__unused collectionViewLayout
willBeginDraggingItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGCollectionItemView *itemView =
    (TGCollectionItemView *)[collectionView cellForItemAtIndexPath:indexPath];
    
    [itemView setItemPosition:
     TGCollectionItemViewPositionFirstInBlock |
     TGCollectionItemViewPositionLastInBlock];
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView
layout:(PSUICollectionViewLayout *)__unused collectionViewLayout
didBeginDraggingItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    [self updateItemPositions:false];
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView
itemAtIndexPath:(NSIndexPath *)__unused fromIndexPath
didMoveToIndexPath:(NSIndexPath *)__unused toIndexPath
{
}

- (BOOL)collectionView:(PSUICollectionView *)__unused collectionView
canMoveItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGCollectionMenuSection *section =
    _menuSections.sections[indexPath.section];
    
    TGCollectionItem *item =
    section.items[indexPath.item];
    
    return _editingMode &&
    item.canBeMovedToSectionAtIndex != nil;
}

- (BOOL)collectionView:(PSUICollectionView *)__unused collectionView
itemAtIndexPath:(NSIndexPath *)fromIndexPath
canMoveToIndexPath:(NSIndexPath *)toIndexPath
{
    TGCollectionMenuSection *section =
    _menuSections.sections[fromIndexPath.section];
    
    TGCollectionItem *item =
    section.items[fromIndexPath.item];
    
    return item.canBeMovedToSectionAtIndex != nil &&
    item.canBeMovedToSectionAtIndex(
                                    toIndexPath.section,
                                    toIndexPath.item
                                    );
}

- (BOOL)collectionViewCanMoveItems:(PSUICollectionView *)__unused collectionView
{
    return _enableItemReorderingGestures;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    if (scrollView == _collectionView)
    {
        if (scrollView.contentOffset.y >=
            scrollView.contentSize.height -
            scrollView.bounds.size.height * 2.0f)
        {
            [self loadMore];
        }
    }
}

- (void)willDisplayItem:(TGCollectionItem *)__unused item
{
}

- (void)loadMore
{
}

@end