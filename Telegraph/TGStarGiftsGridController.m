#import "TGStarGiftsGridController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGProfileGridView.h"
#import "TGStarGiftTileView.h"
#import "TGStarGiftSheetView.h"
#import "TGStarGiftsSignals.h"
#import "TGStarGift.h"
#import "TGPresentation.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGStarGiftCollectionTitleController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

static const int32_t TGStarGiftsGridPageSize = 30;
static const CGFloat TGStarGiftsGridTabsHeight = 46.0f;
static const NSInteger TGStarGiftsGridSelectionTag = 0x51f7;
static const NSInteger TGStarGiftsGridAllTab = -1;
static const NSInteger TGStarGiftsGridCreateTab = -2;

@interface TGStarGiftsGridController ()
{
    int64_t _peerId;
    bool _canManage;
    NSMutableArray *_gifts;
    NSString *_nextOffset;
    bool _loading;
    bool _reachedEnd;
    TGProfileGridView *_gridView;
    UILabel *_emptyLabel;
    UIActivityIndicatorView *_activityIndicator;
    SMetaDisposable *_loadDisposable;
    
    int32_t _collectionId;
    NSArray *_collections;
    UIScrollView *_tabsView;
    NSArray *_tabButtons;
    SMetaDisposable *_collectionsDisposable;
    SMetaDisposable *_actionDisposable;
    
    bool _selectionMode;
    NSMutableArray *_selectedGifts;
    UIBarButtonItem *_doneItem;
}

@end

@implementation TGStarGiftsGridController

- (instancetype)initWithPeerId:(int64_t)peerId canManage:(bool)canManage
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _canManage = canManage;
        _gifts = [[NSMutableArray alloc] init];
        _loadDisposable = [[SMetaDisposable alloc] init];
        _collectionsDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        _collections = @[];
        [self setTitleText:TGLocalized(@"OnegramGifts.Title")];
        [self loadCollections];
    }
    return self;
}

- (instancetype)initForSelectionWithPeerId:(int64_t)peerId collectionId:(int32_t)collectionId title:(NSString *)title doneTitle:(NSString *)doneTitle
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _collectionId = collectionId;
        _selectionMode = true;
        _gifts = [[NSMutableArray alloc] init];
        _selectedGifts = [[NSMutableArray alloc] init];
        _loadDisposable = [[SMetaDisposable alloc] init];
        _collections = @[];
        [self setTitleText:title];
        _doneItem = [[UIBarButtonItem alloc] initWithTitle:doneTitle style:UIBarButtonItemStyleDone target:self action:@selector(selectionDonePressed)];
        _doneItem.enabled = false;
        [self setRightBarButtonItem:_doneItem];
    }
    return self;
}

- (void)dealloc
{
    [_loadDisposable dispose];
    [_collectionsDisposable dispose];
    [_actionDisposable dispose];
}

- (void)loadView
{
    [super loadView];
    TGPresentation *presentation = [TGPresentation current];
    self.view.backgroundColor = presentation.pallete.collectionMenuBackgroundColor;

    _gridView = [[TGProfileGridView alloc] initWithFrame:self.view.bounds];
    _gridView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _gridView.columns = 3;
    _gridView.tileAspect = 1.0f;
    _gridView.spacing = 10.0f;
    _gridView.gridInsets = UIEdgeInsetsMake(16.0f, 16.0f, 16.0f, 16.0f);
    _gridView.backgroundColor = presentation.pallete.collectionMenuBackgroundColor;
    __weak TGStarGiftsGridController *weakSelf = self;
    _gridView.tileFactory = ^UIView *
    {
        TGStarGiftTileView *tile = [[TGStarGiftTileView alloc] init];
        tile.presentation = [TGPresentation current];
        tile.profileStyle = true;
        tile.animated = true;
        return tile;
    };
    _gridView.configureTile = ^(UIView *tile, NSUInteger index)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil || index >= strongSelf->_gifts.count)
            return;
        TGSavedStarGift *savedGift = [strongSelf->_gifts objectAtIndex:index];
        [(TGStarGiftTileView *)tile setSavedGift:savedGift];
        [strongSelf updateSelectionIndicatorForTile:tile gift:savedGift];
    };
    _gridView.tileSelected = ^(NSUInteger index)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf openGiftAtIndex:index];
    };
    _gridView.nearEnd = ^
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf loadMore];
    };
    [self.view addSubview:_gridView];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.backgroundColor = [UIColor clearColor];
    _emptyLabel.textColor = presentation.pallete.collectionMenuCommentColor;
    _emptyLabel.font = TGSystemFontOfSize(15.0f);
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.text = TGLocalized(@"OnegramGifts.Empty");
    _emptyLabel.hidden = true;
    [self.view addSubview:_emptyLabel];

    _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.hidesWhenStopped = true;
    [self.view addSubview:_activityIndicator];

    if (!_selectionMode)
    {
        _tabsView = [[UIScrollView alloc] init];
        _tabsView.backgroundColor = presentation.pallete.collectionMenuBackgroundColor;
        _tabsView.showsHorizontalScrollIndicator = false;
        _tabsView.scrollsToTop = false;
        _tabsView.hidden = true;
        [self.view addSubview:_tabsView];
        [self rebuildTabs];
    }

    self.scrollViewsForAutomaticInsetsAdjustment = @[_gridView];
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
    [self loadMore];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    CGRect bounds = self.view.bounds;
    _emptyLabel.frame = CGRectMake(20.0f, CGFloor(bounds.size.height / 2.0f) - 12.0f, bounds.size.width - 40.0f, 24.0f);
    _activityIndicator.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    [self layoutTabs];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutTabs];
}

- (bool)tabsVisible
{
    return !_selectionMode && (_collections.count != 0 || _canManage);
}

- (void)layoutTabs
{
    if (_tabsView == nil)
        return;
    bool visible = [self tabsVisible];
    _tabsView.hidden = !visible;
    _tabsView.frame = CGRectMake(0.0f, self.controllerInset.top, self.view.bounds.size.width, TGStarGiftsGridTabsHeight);
    UIEdgeInsets insets = _gridView.gridInsets;
    CGFloat top = 16.0f + (visible ? TGStarGiftsGridTabsHeight : 0.0f);
    if (insets.top != top)
    {
        insets.top = top;
        _gridView.gridInsets = insets;
        [_gridView reloadData];
    }
}

- (NSString *)titleForTab:(NSInteger)tab
{
    if (tab == TGStarGiftsGridAllTab)
        return TGLocalized(@"GiftCollections.AllGifts");
    if (tab == TGStarGiftsGridCreateTab)
        return [@"+ " stringByAppendingString:TGLocalized(@"GiftCollections.Add")];
    TGStarGiftCollection *collection = _collections[(NSUInteger)tab];
    return collection.giftsCount > 0 ? [NSString stringWithFormat:@"%@ %d", collection.title, collection.giftsCount] : collection.title;
}

- (bool)isTabSelected:(NSInteger)tab
{
    if (tab == TGStarGiftsGridAllTab)
        return _collectionId == 0;
    if (tab < 0)
        return false;
    return ((TGStarGiftCollection *)_collections[(NSUInteger)tab]).collectionId == _collectionId;
}

- (void)rebuildTabs
{
    if (_tabsView == nil)
        return;
    for (UIView *button in _tabButtons)
        [button removeFromSuperview];
    
    TGPresentation *presentation = [TGPresentation current];
    NSMutableArray *tabs = [[NSMutableArray alloc] init];
    [tabs addObject:@(TGStarGiftsGridAllTab)];
    for (NSUInteger index = 0; index < _collections.count; index++)
        [tabs addObject:@((NSInteger)index)];
    if (_canManage)
        [tabs addObject:@(TGStarGiftsGridCreateTab)];
    
    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    CGFloat x = 12.0f;
    for (NSNumber *tabNumber in tabs)
    {
        NSInteger tab = [tabNumber integerValue];
        bool selected = [self isTabSelected:tab];
        UIButton *button = [[UIButton alloc] init];
        button.tag = tab;
        button.titleLabel.font = TGMediumSystemFontOfSize(14.0f);
        [button setTitle:[self titleForTab:tab] forState:UIControlStateNormal];
        UIColor *accentColor = presentation.pallete.collectionMenuAccentColor ?: TGAccentColor();
        [button setTitleColor:selected ? [UIColor whiteColor] : (tab == TGStarGiftsGridCreateTab ? accentColor : presentation.pallete.collectionMenuTextColor) forState:UIControlStateNormal];
        button.backgroundColor = selected ? accentColor : [UIColor clearColor];
        button.layer.cornerRadius = 15.0f;
        CGSize size = [[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font];
        CGFloat width = CGCeil(size.width) + 24.0f;
        button.frame = CGRectMake(x, 8.0f, width, 30.0f);
        x += width + 6.0f;
        [button addTarget:self action:@selector(tabPressed:) forControlEvents:UIControlEventTouchUpInside];
        if (_canManage && tab >= 0)
            [button addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tabLongPressed:)]];
        [_tabsView addSubview:button];
        [buttons addObject:button];
    }
    _tabButtons = buttons;
    _tabsView.contentSize = CGSizeMake(x + 6.0f, TGStarGiftsGridTabsHeight);
    [self layoutTabs];
}

- (void)loadCollections
{
    __weak TGStarGiftsGridController *weakSelf = self;
    [_collectionsDisposable setDisposable:[[[TGStarGiftsSignals giftCollectionsForPeerId:_peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *collections)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_collections = collections;
        bool currentExists = strongSelf->_collectionId == 0;
        for (TGStarGiftCollection *collection in collections)
        {
            if (collection.collectionId == strongSelf->_collectionId)
                currentExists = true;
        }
        if (!currentExists)
            [strongSelf selectCollectionId:0];
        [strongSelf rebuildTabs];
    }]];
}

- (void)selectCollectionId:(int32_t)collectionId
{
    [self selectCollectionId:collectionId force:false];
}

- (void)selectCollectionId:(int32_t)collectionId force:(bool)force
{
    if (!force && _collectionId == collectionId && _gifts.count != 0)
        return;
    _collectionId = collectionId;
    [_loadDisposable setDisposable:nil];
    _loading = false;
    _reachedEnd = false;
    _nextOffset = nil;
    [_gifts removeAllObjects];
    _gridView.itemCount = 0;
    [_gridView reloadData];
    [_gridView setContentOffset:CGPointMake(0.0f, -_gridView.contentInset.top) animated:false];
    [self rebuildTabs];
    if (self.isViewLoaded)
        [self loadMore];
}

- (void)tabPressed:(UIButton *)button
{
    NSInteger tab = button.tag;
    if (tab == TGStarGiftsGridCreateTab)
    {
        [self createCollection];
        return;
    }
    int32_t collectionId = tab == TGStarGiftsGridAllTab ? 0 : ((TGStarGiftCollection *)_collections[(NSUInteger)tab]).collectionId;
    if (collectionId == _collectionId)
    {
        if (_canManage && tab >= 0)
            [self presentActionsForCollection:_collections[(NSUInteger)tab]];
        return;
    }
    [self selectCollectionId:collectionId];
}

- (void)tabLongPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    NSInteger tab = recognizer.view.tag;
    if (tab < 0 || tab >= (NSInteger)_collections.count)
        return;
    [self presentActionsForCollection:_collections[(NSUInteger)tab]];
}

- (void)runCollectionAction:(SSignal *)signal completion:(void (^)(id result))completion
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    __weak TGStarGiftsGridController *weakSelf = self;
    [_actionDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(id result)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil && completion != nil)
            completion(result);
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"GiftCollections.Failed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismiss:true];
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf loadCollections];
        if (strongSelf->_giftsChanged != nil)
            strongSelf->_giftsChanged();
    }]];
}

- (void)createCollection
{
    TGStarGiftCollectionTitleController *controller = [[TGStarGiftCollectionTitleController alloc] initWithTitle:@"" isNew:true];
    __weak TGStarGiftsGridController *weakSelf = self;
    controller.completion = ^(NSString *title)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        [strongSelf runCollectionAction:[TGStarGiftsSignals createGiftCollectionForPeerId:strongSelf->_peerId title:title gifts:@[]] completion:^(TGStarGiftCollection *collection)
        {
            __strong TGStarGiftsGridController *innerSelf = weakSelf;
            if (innerSelf == nil || ![collection isKindOfClass:[TGStarGiftCollection class]])
                return;
            innerSelf->_collections = [innerSelf->_collections arrayByAddingObject:collection];
            [innerSelf selectCollectionId:collection.collectionId];
            TGDispatchAfter(0.45, dispatch_get_main_queue(), ^
            {
                __strong TGStarGiftsGridController *delayedSelf = weakSelf;
                if (delayedSelf != nil && delayedSelf.navigationController.topViewController == delayedSelf)
                    [delayedSelf pickGiftsForCollection:collection removing:false];
            });
        }];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)pickGiftsForCollection:(TGStarGiftCollection *)collection removing:(bool)removing
{
    TGStarGiftsGridController *controller = [[TGStarGiftsGridController alloc] initForSelectionWithPeerId:_peerId collectionId:removing ? collection.collectionId : 0 title:TGLocalized(removing ? @"GiftCollections.RemoveGifts" : @"GiftCollections.AddGifts") doneTitle:TGLocalized(removing ? @"GiftCollections.RemoveDone" : @"GiftCollections.AddDone")];
    int32_t collectionId = collection.collectionId;
    __weak TGStarGiftsGridController *weakSelf = self;
    controller.selectionCompleted = ^(NSArray *gifts)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        if (gifts.count == 0)
            return;
        SSignal *signal = [TGStarGiftsSignals updateGiftCollection:collectionId peerId:strongSelf->_peerId title:nil addGifts:removing ? nil : gifts removeGifts:removing ? gifts : nil];
        [strongSelf runCollectionAction:signal completion:^(__unused id result)
        {
            __strong TGStarGiftsGridController *innerSelf = weakSelf;
            if (innerSelf == nil)
                return;
            [innerSelf selectCollectionId:collectionId force:true];
        }];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)presentActionsForCollection:(TGStarGiftCollection *)collection
{
    NSUInteger index = [_collections indexOfObject:collection];
    if (index == NSNotFound)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GiftCollections.AddGifts") action:@"add"]];
    if (collection.giftsCount > 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GiftCollections.RemoveGifts") action:@"remove"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GiftCollections.Rename") action:@"rename"]];
    if (index > 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GiftCollections.MoveLeft") action:@"left"]];
    if (index + 1 < _collections.count)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GiftCollections.MoveRight") action:@"right"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GiftCollections.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    __weak TGStarGiftsGridController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:collection.title actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"add"])
            [strongSelf pickGiftsForCollection:collection removing:false];
        else if ([action isEqualToString:@"remove"])
            [strongSelf pickGiftsForCollection:collection removing:true];
        else if ([action isEqualToString:@"rename"])
            [strongSelf renameCollection:collection];
        else if ([action isEqualToString:@"left"] || [action isEqualToString:@"right"])
            [strongSelf moveCollection:collection by:[action isEqualToString:@"left"] ? -1 : 1];
        else if ([action isEqualToString:@"delete"])
            [strongSelf deleteCollection:collection];
    } target:self] showInView:self.view];
}

- (void)renameCollection:(TGStarGiftCollection *)collection
{
    TGStarGiftCollectionTitleController *controller = [[TGStarGiftCollectionTitleController alloc] initWithTitle:collection.title isNew:false];
    int32_t collectionId = collection.collectionId;
    __weak TGStarGiftsGridController *weakSelf = self;
    controller.completion = ^(NSString *title)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        if ([title isEqualToString:collection.title])
            return;
        [strongSelf runCollectionAction:[TGStarGiftsSignals updateGiftCollection:collectionId peerId:strongSelf->_peerId title:title addGifts:nil removeGifts:nil] completion:nil];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)moveCollection:(TGStarGiftCollection *)collection by:(NSInteger)offset
{
    NSMutableArray *collections = [_collections mutableCopy];
    NSUInteger index = [collections indexOfObject:collection];
    NSInteger target = (NSInteger)index + offset;
    if (index == NSNotFound || target < 0 || target >= (NSInteger)collections.count)
        return;
    [collections exchangeObjectAtIndex:index withObjectAtIndex:(NSUInteger)target];
    _collections = collections;
    [self rebuildTabs];
    NSMutableArray *order = [[NSMutableArray alloc] init];
    for (TGStarGiftCollection *item in collections)
        [order addObject:@(item.collectionId)];
    [self runCollectionAction:[TGStarGiftsSignals reorderGiftCollections:order peerId:_peerId] completion:nil];
}

- (void)deleteCollection:(TGStarGiftCollection *)collection
{
    int32_t collectionId = collection.collectionId;
    __weak TGStarGiftsGridController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"GiftCollections.DeleteTitle") message:TGLocalized(@"GiftCollections.DeleteText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"GiftCollections.Delete") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (!okButtonPressed || strongSelf == nil)
            return;
        [strongSelf runCollectionAction:[TGStarGiftsSignals deleteGiftCollection:collectionId peerId:strongSelf->_peerId] completion:^(__unused id result)
        {
            __strong TGStarGiftsGridController *innerSelf = weakSelf;
            if (innerSelf != nil && innerSelf->_collectionId == collectionId)
                [innerSelf selectCollectionId:0];
        }];
    } disableKeyboardWorkaround:false];
}

- (UIImage *)selectionImage:(bool)selected
{
    CGFloat side = 26.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect circle = CGRectMake(1.5f, 1.5f, side - 3.0f, side - 3.0f);
    CGContextSetFillColorWithColor(context, selected ? TGAccentColor().CGColor : [UIColor colorWithWhite:0.0f alpha:0.25f].CGColor);
    CGContextFillEllipseInRect(context, circle);
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextStrokeEllipseInRect(context, circle);
    if (selected)
    {
        CGContextSetLineWidth(context, 2.0f);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, 8.0f, 13.5f);
        CGContextAddLineToPoint(context, 11.5f, 17.0f);
        CGContextAddLineToPoint(context, 18.5f, 9.5f);
        CGContextStrokePath(context);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)updateSelectionIndicatorForTile:(UIView *)tile gift:(TGSavedStarGift *)gift
{
    UIImageView *indicator = (UIImageView *)[tile viewWithTag:TGStarGiftsGridSelectionTag];
    if (!_selectionMode)
    {
        indicator.hidden = true;
        return;
    }
    if (indicator == nil)
    {
        indicator = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 26.0f, 26.0f)];
        indicator.tag = TGStarGiftsGridSelectionTag;
        indicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
        [tile addSubview:indicator];
    }
    indicator.frame = CGRectMake(tile.bounds.size.width - 30.0f, 4.0f, 26.0f, 26.0f);
    indicator.hidden = false;
    indicator.image = [self selectionImage:[_selectedGifts indexOfObjectIdenticalTo:gift] != NSNotFound];
    [tile bringSubviewToFront:indicator];
}

- (void)toggleSelectionAtIndex:(NSUInteger)index
{
    if (index >= _gifts.count)
        return;
    TGSavedStarGift *gift = _gifts[index];
    NSUInteger selectedIndex = [_selectedGifts indexOfObjectIdenticalTo:gift];
    if (selectedIndex == NSNotFound)
        [_selectedGifts addObject:gift];
    else
        [_selectedGifts removeObjectAtIndex:selectedIndex];
    _doneItem.enabled = _selectedGifts.count != 0;
    [_gridView reloadTileAtIndex:index];
}

- (void)selectionDonePressed
{
    if (_selectedGifts.count == 0)
        return;
    if (_selectionCompleted != nil)
        _selectionCompleted([_selectedGifts copy]);
}

- (void)loadMore
{
    if (_loading || _reachedEnd)
        return;
    _loading = true;
    if (_gifts.count == 0)
        [_activityIndicator startAnimating];
    __weak TGStarGiftsGridController *weakSelf = self;
    [_loadDisposable setDisposable:[[[TGStarGiftsSignals savedGifts:_peerId collectionId:_collectionId offset:_nextOffset limit:TGStarGiftsGridPageSize] deliverOn:[SQueue mainQueue]] startWithNext:^(TGSavedStarGiftsPage *page)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf appendPage:page];
    } error:^(__unused id error)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_loading = false;
            [strongSelf->_activityIndicator stopAnimating];
            [strongSelf updateEmptyState];
        }
    } completed:nil]];
}

- (void)appendPage:(TGSavedStarGiftsPage *)page
{
    _loading = false;
    [_activityIndicator stopAnimating];
    [_gifts addObjectsFromArray:page.gifts];
    _nextOffset = page.nextOffset;
    if (_nextOffset.length == 0 || page.gifts.count == 0)
        _reachedEnd = true;
    _gridView.itemCount = _gifts.count;
    [_gridView reloadData];
    [self updateEmptyState];
}

- (void)updateEmptyState
{
    _emptyLabel.hidden = _gifts.count != 0 || _loading;
}

- (void)openGiftAtIndex:(NSUInteger)index
{
    if (index >= _gifts.count)
        return;
    if (_selectionMode)
    {
        [self toggleSelectionAtIndex:index];
        return;
    }
    __block TGSavedStarGift *gift = [_gifts objectAtIndex:index];
    TGStarGiftSheetView *sheet = [[TGStarGiftSheetView alloc] initWithSavedGift:gift canManage:_canManage];
    __weak TGStarGiftsGridController *weakSelf = self;
    sheet.giftUpdated = ^(TGSavedStarGift *updatedGift)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf replaceGift:gift withGift:updatedGift];
        gift = updatedGift;
    };
    sheet.giftRemoved = ^(__unused TGSavedStarGift *removedGift)
    {
        __strong TGStarGiftsGridController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf replaceGift:gift withGift:nil];
    };
    [sheet presentFromController:self];
}

- (void)replaceGift:(TGSavedStarGift *)gift withGift:(TGSavedStarGift *)updatedGift
{
    NSUInteger index = [_gifts indexOfObjectIdenticalTo:gift];
    if (index == NSNotFound)
        return;
    if (updatedGift == nil)
        [_gifts removeObjectAtIndex:index];
    else
        [_gifts replaceObjectAtIndex:index withObject:updatedGift];
    _gridView.itemCount = _gifts.count;
    [_gridView reloadData];
    [self updateEmptyState];
    if (_giftsChanged != nil)
        _giftsChanged();
}

@end
