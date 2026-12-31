#import "TGCustomEmojiKeyboardView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "TGTelegramNetworking.h"
#import "TGCustomEmojiSignals.h"
#import "TGEmojiSearchField.h"
#import "TGStickerCollectionHeader.h"

static NSString *const TGCustomEmojiKeyboardCellIdentifier = @"TGCustomEmojiKeyboardCell";
static NSString *const TGCustomEmojiKeyboardHeaderIdentifier = @"TGCustomEmojiKeyboardHeader";
static NSString *const TGCustomEmojiKeyboardHintIdentifier = @"TGCustomEmojiKeyboardHint";
static const CGFloat TGCustomEmojiKeyboardItemSide = 40.0f;
static const CGFloat TGCustomEmojiKeyboardHeaderHeight = 32.0f;

@interface TGCustomEmojiKeyboardCell : PSUICollectionViewCell
{
    UIImageView *_imageView;
    SMetaDisposable *_disposable;
    int64_t _documentId;
}

@property (nonatomic, readonly) UIImage *image;

- (void)setItem:(TGCustomEmojiItem *)item;

@end

@implementation TGCustomEmojiKeyboardCell

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[UIImageView alloc] initWithFrame:CGRectInset(self.bounds, 4.0f, 4.0f)];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.contentView addSubview:_imageView];
        _disposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
}

- (UIImage *)image
{
    return _imageView.image;
}

- (void)setItem:(TGCustomEmojiItem *)item
{
    if (_documentId == item.documentId && _imageView.image != nil)
        return;
    _documentId = item.documentId;
    _imageView.image = nil;
    int64_t documentId = item.documentId;
    __weak TGCustomEmojiKeyboardCell *weakSelf = self;
    [_disposable setDisposable:[[[TGCustomEmojiSignals imageSignalForItem:item] deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
    {
        __strong TGCustomEmojiKeyboardCell *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_documentId == documentId && [image isKindOfClass:[UIImage class]])
            strongSelf->_imageView.image = image;
    }]];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _imageView.alpha = highlighted ? 0.5f : 1.0f;
}

@end

@interface TGCustomEmojiKeyboardHint : PSUICollectionReusableView
{
    UILabel *_label;
}

- (void)setText:(NSString *)text color:(UIColor *)color;
+ (CGFloat)heightForText:(NSString *)text width:(CGFloat)width;

@end

@implementation TGCustomEmojiKeyboardHint

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _label = [[UILabel alloc] init];
        _label.backgroundColor = [UIColor clearColor];
        _label.font = TGSystemFontOfSize(13.0f);
        _label.numberOfLines = 0;
        _label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_label];
    }
    return self;
}

+ (UIFont *)font
{
    return TGSystemFontOfSize(13.0f);
}

+ (CGFloat)heightForText:(NSString *)text width:(CGFloat)width
{
    CGSize size = [text sizeWithFont:[self font] constrainedToSize:CGSizeMake(MAX(1.0f, width - 32.0f), CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return CGCeil(size.height) + 20.0f;
}

- (void)setText:(NSString *)text color:(UIColor *)color
{
    _label.text = text;
    _label.textColor = color;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _label.frame = CGRectMake(16.0f, 10.0f, MAX(0.0f, self.bounds.size.width - 32.0f), MAX(0.0f, self.bounds.size.height - 20.0f));
}

@end

@interface TGCustomEmojiKeyboardView () <PSUICollectionViewDataSource, PSUICollectionViewDelegateFlowLayout>
{
    PSUICollectionView *_collectionView;
    PSUICollectionViewFlowLayout *_collectionLayout;
    UILabel *_emptyLabel;
    NSArray *_recentItems;
    NSArray *_emojiPacks;
    NSArray *_featuredPacks;
    NSArray *_displayedFeaturedPacks;
    NSArray *_foundItems;
    bool _loaded;
    SMetaDisposable *_packsDisposable;
    SMetaDisposable *_featuredPacksDisposable;
    SMetaDisposable *_installDisposable;
    SMetaDisposable *_searchDisposable;
    TGEmojiSearchField *_searchField;
    bool _searchCompleted;
}

@end

@implementation TGCustomEmojiKeyboardView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _collectionLayout = [[PSUICollectionViewFlowLayout alloc] init];
        _collectionLayout.itemSize = CGSizeMake(TGCustomEmojiKeyboardItemSide, TGCustomEmojiKeyboardItemSide);
        _collectionLayout.minimumInteritemSpacing = 0.0f;
        _collectionLayout.minimumLineSpacing = 0.0f;
        _collectionView = [[PSUICollectionView alloc] initWithFrame:self.bounds collectionViewLayout:_collectionLayout];
        if (iosMajorVersion() >= 11)
            _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _collectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _collectionView.backgroundColor = [UIColor clearColor];
        _collectionView.opaque = false;
        _collectionView.alwaysBounceVertical = true;
        _collectionView.showsHorizontalScrollIndicator = false;
        _collectionView.delaysContentTouches = false;
        _collectionView.dataSource = self;
        _collectionView.delegate = self;
        [_collectionView registerClass:[TGCustomEmojiKeyboardCell class] forCellWithReuseIdentifier:TGCustomEmojiKeyboardCellIdentifier];
        [_collectionView registerClass:[TGStickerCollectionHeader class] forSupplementaryViewOfKind:PSTCollectionElementKindSectionHeader withReuseIdentifier:TGCustomEmojiKeyboardHeaderIdentifier];
        [_collectionView registerClass:[TGCustomEmojiKeyboardHint class] forSupplementaryViewOfKind:PSTCollectionElementKindSectionHeader withReuseIdentifier:TGCustomEmojiKeyboardHintIdentifier];
        [self addSubview:_collectionView];

        _emptyLabel = [[UILabel alloc] init];
        _emptyLabel.backgroundColor = [UIColor clearColor];
        _emptyLabel.font = TGSystemFontOfSize(15.0f);
        _emptyLabel.textAlignment = NSTextAlignmentCenter;
        _emptyLabel.numberOfLines = 0;
        _emptyLabel.text = TGLocalized(@"CustomEmoji.Empty");
        _emptyLabel.hidden = true;
        [self addSubview:_emptyLabel];

        _packsDisposable = [[SMetaDisposable alloc] init];
        _featuredPacksDisposable = [[SMetaDisposable alloc] init];
        _installDisposable = [[SMetaDisposable alloc] init];
        _searchDisposable = [[SMetaDisposable alloc] init];
        _featuredPacks = @[];
        _recentItems = @[];
        _emojiPacks = @[];
    }
    return self;
}

- (void)dealloc
{
    [_packsDisposable dispose];
    [_featuredPacksDisposable dispose];
    [_installDisposable dispose];
    [_searchDisposable dispose];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _emptyLabel.textColor = presentation.pallete.chatInputKeyboardHeaderColor ?: UIColorRGB(0x949599);
    _searchField.presentation = presentation;
    [_collectionView reloadData];
}

- (void)setContentInset:(UIEdgeInsets)contentInset
{
    bool displaysTop = _collectionView.contentOffset.y <= -_collectionView.contentInset.top + FLT_EPSILON;
    _contentInset = contentInset;
    UIEdgeInsets collectionInset = contentInset;
    collectionInset.top += [TGEmojiSearchField height];
    _collectionView.contentInset = collectionInset;
    _collectionView.scrollIndicatorInsets = contentInset;
    if (displaysTop)
        _collectionView.contentOffset = CGPointMake(0.0f, -collectionInset.top);
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _collectionView.frame = self.bounds;
    _searchField.frame = CGRectMake(0.0f, -[TGEmojiSearchField height], self.bounds.size.width, [TGEmojiSearchField height]);
    CGFloat top = _contentInset.top + [TGEmojiSearchField height];
    _emptyLabel.frame = CGRectMake(20.0f, top + 20.0f, MAX(0.0f, self.bounds.size.width - 40.0f), MAX(0.0f, self.bounds.size.height - top - _contentInset.bottom - 40.0f));
    [_collectionLayout invalidateLayout];
}

- (void)createSearchFieldIfNeeded
{
    if (_searchField != nil)
        return;
    _searchField = [[TGEmojiSearchField alloc] initWithKind:_groupsKind];
    _searchField.placeholder = TGLocalized(_groupsKind == TGEmojiGroupsKindStatus ? @"EmojiSearch.SearchStatusesPlaceholder" : @"EmojiSearch.SearchEmojiPlaceholder");
    _searchField.presentation = _presentation;
    __weak TGCustomEmojiKeyboardView *weakSelf = self;
    _searchField.activityChanged = ^(bool active)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (active)
            [strongSelf applySearchSignal:nil];
        if (strongSelf->_searchActivityChanged != nil)
            strongSelf->_searchActivityChanged(active);
    };
    _searchField.queryChanged = ^(NSString *query)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        [strongSelf searchQueryChanged:query];
    };
    _searchField.groupSelected = ^(TGEmojiGroup *group)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applySearchSignal:group == nil ? nil : [TGEmojiGroupsSignals customEmojiInGroup:group installedPacks:strongSelf->_emojiPacks]];
    };
    [_collectionView addSubview:_searchField];
    [self setNeedsLayout];
}

- (void)searchQueryChanged:(NSString *)query
{
    NSString *trimmedQuery = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmedQuery.length == 0)
    {
        [self applySearchSignal:nil];
        return;
    }
    SSignal *results = [TGEmojiGroupsSignals customEmojiForQuery:trimmedQuery installedPacks:_emojiPacks];
    [self applySearchSignal:[[[SSignal complete] delay:0.3 onQueue:[SQueue mainQueue]] then:results]];
}

- (void)applySearchSignal:(SSignal *)signal
{
    _searchCompleted = false;
    if (signal == nil)
    {
        [_searchDisposable setDisposable:nil];
        _foundItems = nil;
        [_collectionView reloadData];
        [self updateEmpty];
        return;
    }
    __weak TGCustomEmojiKeyboardView *weakSelf = self;
    [_searchDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *result)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_foundItems = result[@"items"];
        strongSelf->_searchCompleted = [result[@"final"] boolValue];
        [strongSelf->_collectionView reloadData];
        [strongSelf updateEmpty];
    } error:nil completed:nil]];
}

- (void)endSearch
{
    if (_searchField.isActive)
        [_searchField deactivate];
    [self applySearchSignal:nil];
}

- (void)loadFeaturedPacks
{
    __weak TGCustomEmojiKeyboardView *weakSelf = self;
    [_featuredPacksDisposable setDisposable:[[[TGEmojiGroupsSignals featuredEmojiPacks] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *packs)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_featuredPacks = packs;
        [strongSelf updateDisplayedFeaturedPacks];
        [strongSelf->_collectionView reloadData];
        [strongSelf updateEmpty];
    } error:^(__unused id error)
    {
    } completed:nil]];
}

- (void)updateDisplayedFeaturedPacks
{
    _displayedFeaturedPacks = [self visibleFeaturedPacks];
}

- (NSArray *)visibleFeaturedPacks
{
    NSMutableSet *installedPackIds = [[NSMutableSet alloc] init];
    for (TGCustomEmojiPack *pack in _emojiPacks)
        [installedPackIds addObject:@(pack.packId)];
    NSMutableArray *packs = [[NSMutableArray alloc] init];
    for (TGCustomEmojiPack *pack in _featuredPacks)
    {
        if (![installedPackIds containsObject:@(pack.packId)])
            [packs addObject:pack];
    }
    return packs;
}

- (void)installPack:(TGCustomEmojiPack *)pack
{
    __weak TGCustomEmojiKeyboardView *weakSelf = self;
    [_installDisposable setDisposable:[[[TGEmojiGroupsSignals installEmojiPackWithId:pack.packId accessHash:pack.accessHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
    {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        NSString *errorText = TGLocalized([errorType isEqualToString:@"STICKERSETS_TOO_MUCH"] ? @"CustomEmoji.TooManyPacks" : @"Login.UnknownError");
        [TGCustomAlertView presentAlertWithTitle:nil message:errorText cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        [strongSelf reloadInstalledPacks];
    }]];
}

- (TGCustomEmojiPack *)packForSection:(NSInteger)section
{
    NSInteger packIndex = section - [self firstPackSection];
    if (packIndex < 0)
        return nil;
    if (packIndex < (NSInteger)_emojiPacks.count)
        return _emojiPacks[packIndex];
    packIndex -= (NSInteger)_emojiPacks.count;
    return packIndex < (NSInteger)_displayedFeaturedPacks.count ? _displayedFeaturedPacks[packIndex] : nil;
}

- (void)loadIfNeeded
{
    [self createSearchFieldIfNeeded];
    [_searchField loadIfNeeded];
    _recentItems = _groupsKind == TGEmojiGroupsKindStatus ? @[] : [TGCustomEmojiSignals recentItems];
    [_collectionView reloadData];
    [self updateEmpty];
    if (_loaded)
        return;
    _loaded = true;
    [self loadFeaturedPacks];
    [self reloadInstalledPacks];
}

- (void)reloadInstalledPacks
{
    __weak TGCustomEmojiKeyboardView *weakSelf = self;
    [_packsDisposable setDisposable:[[[TGCustomEmojiSignals installedPacks] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *packs)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        if (strongSelf == nil || ![packs isKindOfClass:[NSArray class]])
            return;
        strongSelf->_emojiPacks = packs;
        [strongSelf updateDisplayedFeaturedPacks];
        [strongSelf->_collectionView reloadData];
        [strongSelf updateEmpty];
    } error:^(__unused id error)
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_loaded = false;
    } completed:nil]];
}

- (void)updateEmpty
{
    if (_foundItems != nil)
    {
        _emptyLabel.text = TGLocalized(_groupsKind == TGEmojiGroupsKindStatus ? @"EmojiSearch.SearchStatusesEmptyResult" : @"EmojiSearch.SearchEmojiEmptyResult");
        _emptyLabel.hidden = _foundItems.count != 0 || !_searchCompleted;
        return;
    }
    _emptyLabel.text = TGLocalized(@"CustomEmoji.Empty");
    _emptyLabel.hidden = _displayedFeaturedPacks.count != 0 || _collectibleItems.count != 0 || _featuredItems.count != 0 || _recentItems.count != 0 || _emojiPacks.count != 0;
}

- (void)setFeaturedItems:(NSArray *)featuredItems
{
    _featuredItems = featuredItems;
    [_collectionView reloadData];
    [self updateEmpty];
}

- (void)setCollectibleItems:(NSArray *)collectibleItems
{
    _collectibleItems = collectibleItems;
    [_collectionView reloadData];
    [self updateEmpty];
}

- (void)setHintText:(NSString *)hintText
{
    _hintText = hintText;
    [_collectionView reloadData];
}

- (NSString *)displayedHintText
{
    return _hintText ?: TGLocalized(@"CustomEmoji.PremiumHint");
}

- (void)setItemLongPressed:(void (^)(TGCustomEmojiItem *item))itemLongPressed
{
    if (_itemLongPressed == nil && itemLongPressed != nil)
        [_collectionView addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(itemLongPressRecognized:)]];
    _itemLongPressed = [itemLongPressed copy];
}

- (void)itemLongPressRecognized:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    NSIndexPath *indexPath = [_collectionView indexPathForItemAtPoint:[recognizer locationInView:_collectionView]];
    if (indexPath == nil)
        return;
    NSArray *items = [self itemsForSection:indexPath.section];
    if (indexPath.item < (NSInteger)items.count && _itemLongPressed != nil)
        _itemLongPressed(items[indexPath.item]);
}

- (bool)showsHint
{
    if (_hintText.length != 0)
        return true;
    return !_hidesHint && ![TGCustomEmojiSignals canSendCustomEmoji];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView
{
    if (_searchField.isActive)
        [_searchField endEditing:true];
}

- (NSInteger)hintSection
{
    return [self showsHint] ? 0 : -1;
}

- (NSInteger)featuredSection
{
    if (_featuredItems.count == 0)
        return -1;
    return [self showsHint] ? 1 : 0;
}

- (NSInteger)collectibleSection
{
    if (_collectibleItems.count == 0)
        return -1;
    return ([self showsHint] ? 1 : 0) + (_featuredItems.count != 0 ? 1 : 0);
}

- (NSInteger)recentSection
{
    if (_recentItems.count == 0)
        return -1;
    return [self firstPackSection] - 1;
}

- (NSInteger)firstPackSection
{
    return ([self showsHint] ? 1 : 0) + (_featuredItems.count != 0 ? 1 : 0) + (_collectibleItems.count != 0 ? 1 : 0) + (_recentItems.count != 0 ? 1 : 0);
}

- (NSArray *)itemsForSection:(NSInteger)section
{
    if (_foundItems != nil)
        return _foundItems;
    if (section == [self featuredSection])
        return _featuredItems;
    if (section == [self collectibleSection])
        return _collectibleItems;
    if (section == [self recentSection])
        return _recentItems;
    return [self packForSection:section].items ?: @[];
}

- (NSString *)titleForSection:(NSInteger)section
{
    if (section == [self featuredSection])
        return _featuredTitle;
    if (section == [self collectibleSection])
        return _collectibleTitle;
    if (section == [self recentSection])
        return TGLocalized(@"CustomEmoji.Recent");
    return [self packForSection:section].title;
}

- (NSInteger)numberOfSectionsInCollectionView:(PSUICollectionView *)__unused collectionView
{
    if (_foundItems != nil)
        return 1;
    return [self firstPackSection] + (NSInteger)(_emojiPacks.count + _displayedFeaturedPacks.count);
}

- (NSInteger)collectionView:(PSUICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)section
{
    return (NSInteger)[self itemsForSection:section].count;
}

- (CGSize)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout referenceSizeForHeaderInSection:(NSInteger)section
{
    if (_foundItems != nil)
        return CGSizeZero;
    if (section == [self hintSection])
        return CGSizeMake(collectionView.bounds.size.width, [TGCustomEmojiKeyboardHint heightForText:[self displayedHintText] width:collectionView.bounds.size.width]);
    return CGSizeMake(collectionView.bounds.size.width, TGCustomEmojiKeyboardHeaderHeight);
}

- (UIEdgeInsets)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout insetForSectionAtIndex:(NSInteger)section
{
    if (_foundItems == nil && section == [self hintSection])
        return UIEdgeInsetsZero;
    CGFloat width = collectionView.bounds.size.width;
    NSInteger columns = MAX(1, (NSInteger)CGFloor((width - 12.0f) / TGCustomEmojiKeyboardItemSide));
    CGFloat side = CGFloor((width - columns * TGCustomEmojiKeyboardItemSide) / 2.0f);
    return UIEdgeInsetsMake(2.0f, side, 6.0f, side);
}

- (PSUICollectionReusableView *)collectionView:(PSUICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath
{
    if (_foundItems == nil && indexPath.section == [self hintSection])
    {
        TGCustomEmojiKeyboardHint *hint = (TGCustomEmojiKeyboardHint *)[collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:TGCustomEmojiKeyboardHintIdentifier forIndexPath:indexPath];
        [hint setText:[self displayedHintText] color:_presentation.pallete.chatInputKeyboardHeaderColor ?: UIColorRGB(0x949599)];
        return hint;
    }
    TGStickerCollectionHeader *header = (TGStickerCollectionHeader *)[collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:TGCustomEmojiKeyboardHeaderIdentifier forIndexPath:indexPath];
    header.presentation = _presentation;
    header.icon = nil;
    header.title = [self titleForSection:indexPath.section];
    TGCustomEmojiPack *pack = [self packForSection:indexPath.section];
    bool installable = pack != nil && [_displayedFeaturedPacks containsObject:pack] && [TGCustomEmojiSignals canSendCustomEmoji];
    header.accessoryTitle = installable ? TGLocalized(@"Stickers.Install") : nil;
    __weak TGCustomEmojiKeyboardView *weakSelf = self;
    header.accessoryPressed = !installable ? nil : ^
    {
        __strong TGCustomEmojiKeyboardView *strongSelf = weakSelf;
        [strongSelf installPack:pack];
    };
    return header;
}

- (PSUICollectionViewCell *)collectionView:(PSUICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGCustomEmojiKeyboardCell *cell = (TGCustomEmojiKeyboardCell *)[collectionView dequeueReusableCellWithReuseIdentifier:TGCustomEmojiKeyboardCellIdentifier forIndexPath:indexPath];
    NSArray *items = [self itemsForSection:indexPath.section];
    if (indexPath.item < (NSInteger)items.count)
        [cell setItem:items[indexPath.item]];
    return cell;
}

- (void)collectionView:(PSUICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    [collectionView deselectItemAtIndexPath:indexPath animated:false];
    NSArray *items = [self itemsForSection:indexPath.section];
    if (indexPath.item >= (NSInteger)items.count)
        return;
    TGCustomEmojiItem *item = items[indexPath.item];
    TGCustomEmojiKeyboardCell *cell = (TGCustomEmojiKeyboardCell *)[collectionView cellForItemAtIndexPath:indexPath];
    if (_groupsKind != TGEmojiGroupsKindStatus)
        [TGCustomEmojiSignals addRecentItem:item];
    if (_itemSelected)
        _itemSelected(item, [cell isKindOfClass:[TGCustomEmojiKeyboardCell class]] ? cell.image : nil);
}

@end
