#import "TGStickerChoiceController.h"

#import "TGAnimatedStickerCollectionViewCell.h"
#import "TGPresentation.h"
#import "TGStickerCollectionHeader.h"
#import "TGStickersSignals.h"

static NSString *const TGStickerChoiceCellIdentifier = @"TGStickerChoiceCell";
static NSString *const TGStickerChoiceHeaderIdentifier = @"TGStickerChoiceHeader";
static const CGFloat TGStickerChoiceCellSide = 62.0f;
static const CGFloat TGStickerChoiceHeaderHeight = 30.0f;

@interface TGStickerChoiceController () <PSUICollectionViewDataSource, PSUICollectionViewDelegate, PSUICollectionViewDelegateFlowLayout>
{
    id<TGStickerPackReference> _excludedPack;
    NSArray *_packs;
    PSUICollectionView *_collectionView;
    PSUICollectionViewFlowLayout *_layout;
    TGActivityIndicatorView *_activityIndicator;
    UILabel *_emptyLabel;
    SMetaDisposable *_packsDisposable;
    bool _chosen;
}

@end

@implementation TGStickerChoiceController

- (instancetype)initWithExcludedPack:(id<TGStickerPackReference>)excludedPack
{
    self = [super init];
    if (self != nil)
    {
        _excludedPack = excludedPack;
        _packsDisposable = [[SMetaDisposable alloc] init];
        self.title = TGLocalized(@"Stickers.ChooseSticker.Title");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
    }
    return self;
}

- (void)dealloc
{
    _collectionView.delegate = nil;
    _collectionView.dataSource = nil;
    [_packsDisposable dispose];
}

- (void)cancelPressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)loadView
{
    [super loadView];
    TGPresentation *presentation = [TGPresentation current];
    self.view.backgroundColor = presentation.pallete.backgroundColor;

    _layout = [[PSUICollectionViewFlowLayout alloc] init];
    _collectionView = [[PSUICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:_layout];
    if (iosMajorVersion() >= 11)
        _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _collectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _collectionView.backgroundColor = [UIColor clearColor];
    _collectionView.opaque = false;
    _collectionView.alwaysBounceVertical = true;
    _collectionView.delegate = self;
    _collectionView.dataSource = self;
    [_collectionView registerClass:[TGAnimatedStickerCollectionViewCell class] forCellWithReuseIdentifier:TGStickerChoiceCellIdentifier];
    [_collectionView registerClass:[TGStickerCollectionHeader class] forSupplementaryViewOfKind:PSTCollectionElementKindSectionHeader withReuseIdentifier:TGStickerChoiceHeaderIdentifier];
    [self.view addSubview:_collectionView];

    _emptyLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 24.0f, 0.0f)];
    _emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _emptyLabel.backgroundColor = [UIColor clearColor];
    _emptyLabel.font = TGSystemFontOfSize(15.0f);
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.textColor = presentation.pallete.secondaryTextColor;
    _emptyLabel.text = TGLocalized(@"Stickers.NoStickersFound");
    _emptyLabel.userInteractionEnabled = false;
    _emptyLabel.hidden = true;
    [self.view addSubview:_emptyLabel];

    _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.color = presentation.pallete.collectionMenuSpinnerColor;
    _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    _activityIndicator.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
    [self.view addSubview:_activityIndicator];
    [_activityIndicator startAnimating];

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];

    __weak TGStickerChoiceController *weakSelf = self;
    [_packsDisposable setDisposable:[[[TGStickersSignals stickerPacks] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *next)
    {
        __strong TGStickerChoiceController *strongSelf = weakSelf;
        NSArray *packs = next[@"packs"];
        if (packs.count != 0 || [next[@"cacheUpdateDate"] intValue] != 0)
            [strongSelf applyPacks:packs];
    }]];
}

- (void)applyPacks:(NSArray *)packs
{
    NSMutableArray *visiblePacks = [[NSMutableArray alloc] init];
    for (TGStickerPack *pack in packs)
    {
        if (!pack.hidden && !pack.isMask && pack.documents.count != 0 && ![pack.packReference isEqual:_excludedPack])
            [visiblePacks addObject:pack];
    }
    _packs = visiblePacks;
    [_activityIndicator stopAnimating];
    [_activityIndicator removeFromSuperview];
    _emptyLabel.hidden = visiblePacks.count != 0;
    [_collectionView reloadData];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [_layout invalidateLayout];
}

- (NSInteger)numberOfSectionsInCollectionView:(PSUICollectionView *)__unused collectionView
{
    return _packs.count;
}

- (NSInteger)collectionView:(PSUICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)section
{
    return ((TGStickerPack *)_packs[section]).documents.count;
}

- (PSUICollectionViewCell *)collectionView:(PSUICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGAnimatedStickerCollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:TGStickerChoiceCellIdentifier forIndexPath:indexPath];
    cell.documentMedia = ((TGStickerPack *)_packs[indexPath.section]).documents[indexPath.item];
    cell.animationAllowed = false;
    return cell;
}

- (PSUICollectionReusableView *)collectionView:(PSUICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath
{
    if (![kind isEqualToString:PSTCollectionElementKindSectionHeader])
        return nil;
    TGStickerCollectionHeader *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:TGStickerChoiceHeaderIdentifier forIndexPath:indexPath];
    header.presentation = [TGPresentation current];
    header.title = ((TGStickerPack *)_packs[indexPath.section]).title;
    header.icon = nil;
    return header;
}

- (CGSize)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout referenceSizeForHeaderInSection:(NSInteger)__unused section
{
    return CGSizeMake(collectionView.bounds.size.width, TGStickerChoiceHeaderHeight);
}

- (CGSize)collectionView:(PSUICollectionView *)__unused collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    return CGSizeMake(TGStickerChoiceCellSide, TGStickerChoiceCellSide);
}

- (UIEdgeInsets)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout insetForSectionAtIndex:(NSInteger)__unused section
{
    CGFloat sideInset = collectionView.bounds.size.width < 330.0f ? 3.0f : 12.0f;
    UIEdgeInsets safeAreaInset = self.controllerSafeAreaInset;
    return UIEdgeInsetsMake(8.0f, sideInset + safeAreaInset.left, 12.0f, sideInset + safeAreaInset.right);
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (_chosen)
        return;
    _chosen = true;
    TGDocumentMediaAttachment *document = ((TGStickerPack *)_packs[indexPath.section]).documents[indexPath.item];
    NSString *emoji = @"";
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
            emoji = ((TGDocumentAttributeSticker *)attribute).alt ?: @"";
    }
    void (^stickerChosen)(TGDocumentMediaAttachment *, NSString *) = _stickerChosen;
    [self.presentingViewController dismissViewControllerAnimated:true completion:^
    {
        if (stickerChosen != nil)
            stickerChosen(document, emoji);
    }];
}

@end
