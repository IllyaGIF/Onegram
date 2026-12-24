#import "TGPollMediaSourceControllers.h"
#import "../OnegramPlatform/OGPlatformInterfaceScale.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGStickerCollectionViewCell.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGPresentation.h"
#import "TGStickersSignals.h"
#import "TGRecentGifsSignal.h"
#import "TGSharedFileSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedMediaCacheSignals.h"

static const CGFloat TGPollStickerTabsHeight = 40.0f;
static const CGFloat TGPollStickerItemSide = 62.0f;
static const CGFloat TGPollStickerSideInset = 12.0f;
static const CGFloat TGPollGifSpacing = 8.0f;
static const NSUInteger TGPollDeviceFilesLimit = 200;
static NSString *const TGPollStickerCellIdentifier = @"TGStickerCollectionViewCell";
static NSString *const TGPollGifCellIdentifier = @"TGPollGifThumbnailCell";

@interface TGPollGifThumbnailCell : PSUICollectionViewCell
{
    TGImageView *_imageView;
}

@property (nonatomic, strong) TGDocumentMediaAttachment *document;

@end

@implementation TGPollGifThumbnailCell

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[TGImageView alloc] initWithFrame:self.bounds];
        _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        _imageView.clipsToBounds = true;
        _imageView.backgroundColor = [UIColor colorWithWhite:0.5f alpha:0.2f];
        [self.contentView addSubview:_imageView];
    }
    return self;
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    _document = nil;
    [_imageView reset];
}

- (void)setDocument:(TGDocumentMediaAttachment *)document
{
    _document = document;
    if (document == nil)
    {
        [_imageView reset];
        return;
    }
    CGFloat scale = [UIScreen mainScreen].scale;
    CGSize size = CGSizeMake(MAX(1.0f, self.bounds.size.width * scale), MAX(1.0f, self.bounds.size.height * scale));
    [_imageView setSignal:[TGSharedFileSignals squareFileThumbnail:document ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil]];
}

@end

@interface TGPollStickerPickerController () <PSUICollectionViewDataSource, PSUICollectionViewDelegateFlowLayout>
{
    UIScrollView *_tabsView;
    NSMutableArray *_tabButtons;
    PSUICollectionView *_collectionView;
    PSUICollectionViewFlowLayout *_collectionLayout;
    UILabel *_emptyLabel;
    NSArray *_stickerPacks;
    NSArray *_gifs;
    bool _gifMode;
    bool _modeChosen;
    NSInteger _selectedTab;
    id<SDisposable> _packsDisposable;
    id<SDisposable> _gifsDisposable;
}

@end

@implementation TGPollStickerPickerController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _stickerPacks = @[];
        _gifs = @[];
        _tabButtons = [[NSMutableArray alloc] init];
        self.title = TGLocalized(@"CreatePoll.StickerTitle");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
    }
    return self;
}

- (void)dealloc
{
    [_packsDisposable dispose];
    [_gifsDisposable dispose];
    _collectionView.delegate = nil;
    _collectionView.dataSource = nil;
}

- (void)loadView
{
    [super loadView];

    TGPresentation *presentation = TGPresentation.current;
    self.view.backgroundColor = presentation.pallete.backgroundColor;

    _collectionLayout = [[PSUICollectionViewFlowLayout alloc] init];
    _collectionView = [[PSUICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:_collectionLayout];
    if (iosMajorVersion() >= 11)
        _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _collectionView.backgroundColor = [UIColor clearColor];
    _collectionView.opaque = false;
    _collectionView.alwaysBounceVertical = true;
    _collectionView.delegate = self;
    _collectionView.dataSource = self;
    [_collectionView registerClass:[TGStickerCollectionViewCell class] forCellWithReuseIdentifier:TGPollStickerCellIdentifier];
    [_collectionView registerClass:[TGPollGifThumbnailCell class] forCellWithReuseIdentifier:TGPollGifCellIdentifier];
    [self.view addSubview:_collectionView];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.backgroundColor = [UIColor clearColor];
    _emptyLabel.font = TGSystemFontOfSize(15.0f);
    _emptyLabel.textColor = presentation.pallete.collectionMenuCommentColor;
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.hidden = true;
    [self.view addSubview:_emptyLabel];

    _tabsView = [[UIScrollView alloc] init];
    _tabsView.backgroundColor = presentation.pallete.collectionMenuCellBackgroundColor ?: presentation.pallete.backgroundColor;
    _tabsView.showsHorizontalScrollIndicator = false;
    _tabsView.showsVerticalScrollIndicator = false;
    _tabsView.scrollsToTop = false;
    [self.view addSubview:_tabsView];

    __weak TGPollStickerPickerController *weakSelf = self;
    _packsDisposable = [[[[TGStickersSignals stickerPacks] startOn:[SQueue concurrentDefaultQueue]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *dict)
    {
        __strong TGPollStickerPickerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableArray *packs = [[NSMutableArray alloc] init];
        for (TGStickerPack *pack in dict[@"packs"])
        {
            if ([pack isKindOfClass:[TGStickerPack class]] && [pack.packReference isKindOfClass:[TGStickerPackIdReference class]] && !pack.hidden && !pack.isMask && pack.documents.count != 0)
                [packs addObject:pack];
        }
        [strongSelf setStickerPacks:packs gifs:strongSelf->_gifs];
    }];
    _gifsDisposable = [[[TGRecentGifsSignal recentGifs] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *gifs)
    {
        __strong TGPollStickerPickerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableArray *documents = [[NSMutableArray alloc] init];
        for (id document in gifs)
        {
            if ([document isKindOfClass:[TGDocumentMediaAttachment class]])
                [documents addObject:document];
        }
        [strongSelf setStickerPacks:strongSelf->_stickerPacks gifs:documents];
    }];

    [self layoutContent];
}

- (void)setStickerPacks:(NSArray *)stickerPacks gifs:(NSArray *)gifs
{
    _stickerPacks = stickerPacks;
    _gifs = gifs;
    if (!_modeChosen)
    {
        _gifMode = stickerPacks.count == 0 && gifs.count != 0;
        _selectedTab = _gifMode ? 0 : 1;
    }
    if (_selectedTab > (NSInteger)stickerPacks.count)
        _selectedTab = stickerPacks.count != 0 ? 1 : 0;
    [self rebuildTabs];
    [_collectionView reloadData];
    [self updateEmptyState];
}

- (void)updateEmptyState
{
    bool empty = _gifMode ? _gifs.count == 0 : _stickerPacks.count == 0;
    _emptyLabel.text = TGLocalized(_gifMode ? @"CreatePoll.GifsEmpty" : @"CreatePoll.StickersEmpty");
    _emptyLabel.hidden = !empty;
}

- (void)rebuildTabs
{
    for (UIButton *button in _tabButtons)
        [button removeFromSuperview];
    [_tabButtons removeAllObjects];

    NSMutableArray *titles = [[NSMutableArray alloc] initWithObjects:TGLocalized(@"CreatePoll.GifTab"), nil];
    for (TGStickerPack *pack in _stickerPacks)
        [titles addObject:pack.title.length != 0 ? pack.title : @" "];

    CGFloat x = 6.0f;
    UIFont *font = TGMediumSystemFontOfSize(14.0f);
    NSInteger index = 0;
    for (NSString *title in titles)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = index;
        button.titleLabel.font = font;
        button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [button setTitle:title forState:UIControlStateNormal];
        [button addTarget:self action:@selector(tabPressed:) forControlEvents:UIControlEventTouchUpInside];
        CGFloat width = MIN(140.0f, CGCeil([title sizeWithFont:font].width)) + 20.0f;
        button.frame = CGRectMake(x, 0.0f, width, TGPollStickerTabsHeight);
        x += width;
        [_tabsView addSubview:button];
        [_tabButtons addObject:button];
        index++;
    }
    _tabsView.contentSize = CGSizeMake(x + 6.0f, TGPollStickerTabsHeight);
    [self updateTabSelection:false];
}

- (void)updateTabSelection:(bool)animated
{
    TGPresentation *presentation = TGPresentation.current;
    UIColor *accentColor = presentation.pallete.collectionMenuAccentColor ?: UIColorRGB(0x007aff);
    UIColor *normalColor = presentation.pallete.collectionMenuCommentColor ?: UIColorRGB(0x8e8e93);
    for (UIButton *button in _tabButtons)
        [button setTitleColor:button.tag == _selectedTab ? accentColor : normalColor forState:UIControlStateNormal];
    if (_selectedTab >= 0 && _selectedTab < (NSInteger)_tabButtons.count)
        [_tabsView scrollRectToVisible:CGRectInset(((UIButton *)_tabButtons[_selectedTab]).frame, -20.0f, 0.0f) animated:animated];
}

- (void)tabPressed:(UIButton *)button
{
    _modeChosen = true;
    bool gifMode = button.tag == 0;
    bool modeChanged = gifMode != _gifMode;
    _gifMode = gifMode;
    _selectedTab = button.tag;
    [self updateTabSelection:true];
    if (modeChanged)
    {
        [_collectionView reloadData];
        [_collectionView layoutIfNeeded];
        [self updateEmptyState];
    }
    if (gifMode)
        [_collectionView setContentOffset:CGPointMake(0.0f, -_collectionView.contentInset.top) animated:false];
    else if (button.tag - 1 < (NSInteger)_stickerPacks.count)
        [_collectionView scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:button.tag - 1] atScrollPosition:UICollectionViewScrollPositionTop animated:!modeChanged];
}

- (void)layoutContent
{
    UIEdgeInsets inset = self.controllerInset;
    CGRect bounds = self.view.bounds;
    _tabsView.frame = CGRectMake(0.0f, inset.top, bounds.size.width, TGPollStickerTabsHeight);
    CGRect collectionFrame = CGRectMake(0.0f, inset.top + TGPollStickerTabsHeight, bounds.size.width, MAX(0.0f, bounds.size.height - inset.top - TGPollStickerTabsHeight));
    if (!CGRectEqualToRect(_collectionView.frame, collectionFrame))
    {
        _collectionView.frame = collectionFrame;
        [_collectionLayout invalidateLayout];
    }
    _collectionView.contentInset = UIEdgeInsetsMake(0.0f, 0.0f, inset.bottom, 0.0f);
    _collectionView.scrollIndicatorInsets = _collectionView.contentInset;
    _emptyLabel.frame = CGRectInset(collectionFrame, 20.0f, 20.0f);
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutContent];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self layoutContent];
}

- (void)cancelPressed
{
    TGDismissViewController(self, true, nil);
}

- (NSInteger)numberOfSectionsInCollectionView:(PSUICollectionView *)__unused collectionView
{
    return _gifMode ? 1 : (NSInteger)_stickerPacks.count;
}

- (NSInteger)collectionView:(PSUICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)section
{
    if (_gifMode)
        return (NSInteger)_gifs.count;
    return (NSInteger)((TGStickerPack *)_stickerPacks[section]).documents.count;
}

- (TGDocumentMediaAttachment *)documentAtIndexPath:(NSIndexPath *)indexPath
{
    if (_gifMode)
        return indexPath.item < (NSInteger)_gifs.count ? _gifs[indexPath.item] : nil;
    if (indexPath.section >= (NSInteger)_stickerPacks.count)
        return nil;
    NSArray *documents = ((TGStickerPack *)_stickerPacks[indexPath.section]).documents;
    return indexPath.item < (NSInteger)documents.count ? documents[indexPath.item] : nil;
}

- (CGSize)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    if (!_gifMode)
        return CGSizeMake(TGPollStickerItemSide, TGPollStickerItemSide);
    CGFloat width = CGFloor((collectionView.bounds.size.width - TGPollStickerSideInset * 2.0f - TGPollGifSpacing) / 2.0f) - 1.0f;
    return CGSizeMake(MAX(1.0f, width), MAX(1.0f, CGFloor(width * 0.75f)));
}

- (UIEdgeInsets)collectionView:(PSUICollectionView *)__unused collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout insetForSectionAtIndex:(NSInteger)__unused section
{
    return UIEdgeInsetsMake(8.0f, TGPollStickerSideInset, 8.0f, TGPollStickerSideInset);
}

- (CGFloat)collectionView:(PSUICollectionView *)__unused collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout minimumLineSpacingForSectionAtIndex:(NSInteger)__unused section
{
    return TGPollGifSpacing;
}

- (CGFloat)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout minimumInteritemSpacingForSectionAtIndex:(NSInteger)__unused section
{
    if (_gifMode)
        return TGPollGifSpacing;
    CGFloat available = collectionView.bounds.size.width - TGPollStickerSideInset * 2.0f;
    NSInteger columns = MAX(1, (NSInteger)((available + 4.0f) / (TGPollStickerItemSide + 4.0f)));
    return columns > 1 ? MAX(0.0f, CGFloor((available - columns * TGPollStickerItemSide) / (columns - 1)) - 1.0f) : 0.0f;
}

- (PSUICollectionViewCell *)collectionView:(PSUICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGDocumentMediaAttachment *document = [self documentAtIndexPath:indexPath];
    if (_gifMode)
    {
        TGPollGifThumbnailCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:TGPollGifCellIdentifier forIndexPath:indexPath];
        cell.document = document;
        return cell;
    }
    TGStickerCollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:TGPollStickerCellIdentifier forIndexPath:indexPath];
    [cell setDocumentMedia:document];
    return cell;
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGDocumentMediaAttachment *document = [self documentAtIndexPath:indexPath];
    if (document == nil)
        return;
    void (^documentSelected)(TGDocumentMediaAttachment *) = _documentSelected;
    TGDismissViewController(self, true, nil);
    if (documentSelected)
        documentSelected(document);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    if (scrollView != _collectionView || _gifMode || !(scrollView.isDragging || scrollView.isDecelerating))
        return;
    NSInteger section = NSNotFound;
    for (NSIndexPath *indexPath in [_collectionView indexPathsForVisibleItems])
        section = MIN(section, indexPath.section);
    if (section != NSNotFound && section + 1 != _selectedTab)
    {
        _selectedTab = section + 1;
        [self updateTabSelection:true];
    }
}

@end

@interface TGPollFileEntry : NSObject

@property (nonatomic, strong) NSString *name;
@property (nonatomic, strong) NSString *path;
@property (nonatomic, strong) TGDocumentMediaAttachment *document;
@property (nonatomic) int64_t size;
@property (nonatomic, strong) NSDate *date;

- (NSString *)detailText;

@end

@implementation TGPollFileEntry

- (NSString *)detailText
{
    NSString *type = [[_name pathExtension] uppercaseString];
    NSString *size = [TGStringUtils stringForFileSize:_size];
    return type.length != 0 ? [[NSString alloc] initWithFormat:@"%@ • %@", size, type] : size;
}

@end

@interface TGPollFilePickerController () <UITableViewDataSource, UITableViewDelegate>
{
    int64_t _peerId;
    UITableView *_tableView;
    UILabel *_emptyLabel;
    NSArray *_savedEntries;
    NSArray *_chatEntries;
    NSArray *_deviceEntries;
    NSArray *_sections;
    SMetaDisposable *_savedDisposable;
    SMetaDisposable *_chatDisposable;
}

@end

@implementation TGPollFilePickerController

- (instancetype)initWithPeerId:(int64_t)peerId
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _savedEntries = @[];
        _chatEntries = @[];
        _deviceEntries = @[];
        _sections = @[];
        _savedDisposable = [[SMetaDisposable alloc] init];
        _chatDisposable = [[SMetaDisposable alloc] init];
        self.title = TGLocalized(@"CreatePoll.FileTitle");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
    }
    return self;
}

- (void)dealloc
{
    [_savedDisposable dispose];
    [_chatDisposable dispose];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
}

+ (NSArray *)entriesWithMessages:(NSArray *)messages
{
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (TGMessage *message in messages)
    {
        if (![message isKindOfClass:[TGMessage class]])
            continue;
        for (TGDocumentMediaAttachment *document in message.mediaAttachments)
        {
            if (![document isKindOfClass:[TGDocumentMediaAttachment class]] || document.documentId == 0 || [document isSticker] || [document isVoice] || [document isRoundVideo])
                continue;
            TGPollFileEntry *entry = [[TGPollFileEntry alloc] init];
            entry.name = [document fileName].length != 0 ? [document fileName] : @"file";
            entry.document = document;
            entry.size = document.size;
            entry.date = [NSDate dateWithTimeIntervalSince1970:message.date];
            [entries addObject:entry];
        }
    }
    return entries;
}

+ (void)appendFilesInDirectory:(NSString *)directory toEntries:(NSMutableArray *)entries
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    for (NSString *name in [fileManager contentsOfDirectoryAtPath:directory error:NULL])
    {
        bool isServiceFile = [@[@"tgs", @"webp", @"partial"] containsObject:name.pathExtension.lowercaseString];
        bool isPreview = [name hasSuffix:@"-thumb.jpg"] || [name hasPrefix:@"thumbnail"];
        if (isServiceFile || isPreview || [name characterAtIndex:0] == '.')
            continue;
        NSString *path = [directory stringByAppendingPathComponent:name];
        NSDictionary *attributes = [fileManager attributesOfItemAtPath:path error:NULL];
        if (![attributes[NSFileType] isEqual:NSFileTypeRegular] || [attributes[NSFileSize] longLongValue] <= 0)
            continue;
        TGPollFileEntry *entry = [[TGPollFileEntry alloc] init];
        entry.name = name;
        entry.path = path;
        entry.size = [attributes[NSFileSize] longLongValue];
        entry.date = attributes[NSFileModificationDate] ?: [NSDate distantPast];
        [entries addObject:entry];
    }
}

+ (NSArray *)deviceEntries
{
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    NSString *documentsPath = [TGAppDelegate documentsPath];
    [self appendFilesInDirectory:[documentsPath stringByAppendingPathComponent:@"Inbox"] toEntries:entries];

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *filesPath = [documentsPath stringByAppendingPathComponent:@"files"];
    for (NSString *name in [fileManager contentsOfDirectoryAtPath:filesPath error:NULL])
    {
        if ([name hasPrefix:@"image-"] || [name hasPrefix:@"video-"] || [name hasPrefix:@"."])
            continue;
        NSString *path = [filesPath stringByAppendingPathComponent:name];
        BOOL isDirectory = false;
        if ([fileManager fileExistsAtPath:path isDirectory:&isDirectory] && isDirectory)
            [self appendFilesInDirectory:path toEntries:entries];
    }

    [entries sortUsingComparator:^NSComparisonResult(TGPollFileEntry *first, TGPollFileEntry *second)
    {
        return [second.date compare:first.date];
    }];
    if (entries.count > TGPollDeviceFilesLimit)
        [entries removeObjectsInRange:NSMakeRange(TGPollDeviceFilesLimit, entries.count - TGPollDeviceFilesLimit)];
    return entries;
}

- (void)loadView
{
    [super loadView];

    TGPresentation *presentation = TGPresentation.current;
    self.view.backgroundColor = presentation.pallete.backgroundColor;

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = presentation.pallete.backgroundColor;
    if (presentation.pallete.collectionMenuSeparatorColor != nil)
        _tableView.separatorColor = presentation.pallete.collectionMenuSeparatorColor;
    _tableView.rowHeight = OGInterfaceMetric(52.0f);
    _tableView.dataSource = self;
    _tableView.delegate = self;
    if (iosMajorVersion() >= 11)
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_tableView];

    _emptyLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 20.0f, 20.0f)];
    _emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _emptyLabel.backgroundColor = [UIColor clearColor];
    _emptyLabel.font = TGSystemFontOfSize(15.0f);
    _emptyLabel.textColor = presentation.pallete.collectionMenuCommentColor;
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.text = TGLocalized(@"CreatePoll.FilesEmpty");
    _emptyLabel.hidden = true;
    [self.view addSubview:_emptyLabel];

    [self controllerInsetUpdated:UIEdgeInsetsZero];

    __weak TGPollFilePickerController *weakSelf = self;
    int64_t selfId = TGTelegraphInstance.clientUserId;
    [_savedDisposable setDisposable:[[[TGSharedMediaCacheSignals cachedMediaForPeerId:selfId itemType:TGSharedMediaCacheItemTypeFile important:false] deliverOn:[SQueue mainQueue]] startWithNext:^(id next)
    {
        __strong TGPollFilePickerController *strongSelf = weakSelf;
        if (strongSelf != nil && [next isKindOfClass:[NSArray class]])
        {
            strongSelf->_savedEntries = [TGPollFilePickerController entriesWithMessages:next];
            [strongSelf rebuildSections];
        }
    }]];
    if (_peerId != 0 && _peerId != selfId)
    {
        [_chatDisposable setDisposable:[[[TGSharedMediaCacheSignals cachedMediaForPeerId:_peerId itemType:TGSharedMediaCacheItemTypeFile important:false] deliverOn:[SQueue mainQueue]] startWithNext:^(id next)
        {
            __strong TGPollFilePickerController *strongSelf = weakSelf;
            if (strongSelf != nil && [next isKindOfClass:[NSArray class]])
            {
                strongSelf->_chatEntries = [TGPollFilePickerController entriesWithMessages:next];
                [strongSelf rebuildSections];
            }
        }]];
    }
    [[SQueue concurrentDefaultQueue] dispatch:^
    {
        NSArray *entries = [TGPollFilePickerController deviceEntries];
        TGDispatchOnMainThread(^
        {
            __strong TGPollFilePickerController *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                strongSelf->_deviceEntries = entries;
                [strongSelf rebuildSections];
            }
        });
    }];
}

- (void)rebuildSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    if (_deviceEntries.count != 0)
        [sections addObject:@[TGLocalized(@"CreatePoll.FilesDevice"), _deviceEntries]];
    if (_chatEntries.count != 0)
        [sections addObject:@[TGLocalized(@"CreatePoll.FilesChat"), _chatEntries]];
    if (_savedEntries.count != 0)
        [sections addObject:@[TGLocalized(@"CreatePoll.FilesSaved"), _savedEntries]];
    _sections = sections;
    _emptyLabel.hidden = sections.count != 0;
    [_tableView reloadData];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _tableView.contentInset = self.controllerInset;
    _tableView.scrollIndicatorInsets = self.controllerInset;
}

- (void)cancelPressed
{
    TGDismissViewController(self, true, nil);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)__unused tableView
{
    return (NSInteger)_sections.count;
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)section
{
    return (NSInteger)((NSArray *)_sections[section][1]).count;
}

- (NSString *)tableView:(UITableView *)__unused tableView titleForHeaderInSection:(NSInteger)section
{
    return _sections[section][0];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *identifier = @"TGPollFileCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil)
    {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
        TGPresentation *presentation = TGPresentation.current;
        cell.textLabel.font = TGSystemFontOfSize(16.0f);
        cell.textLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        cell.detailTextLabel.font = TGSystemFontOfSize(13.0f);
        if (presentation.pallete.collectionMenuTextColor != nil)
            cell.textLabel.textColor = presentation.pallete.collectionMenuTextColor;
        if (presentation.pallete.collectionMenuCommentColor != nil)
            cell.detailTextLabel.textColor = presentation.pallete.collectionMenuCommentColor;
        if (iosMajorVersion() >= 7)
            cell.backgroundColor = presentation.pallete.collectionMenuCellBackgroundColor ?: presentation.pallete.backgroundColor;
    }
    TGPollFileEntry *entry = _sections[indexPath.section][1][indexPath.row];
    cell.textLabel.text = entry.name;
    cell.detailTextLabel.text = [entry detailText];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    TGPollFileEntry *entry = _sections[indexPath.section][1][indexPath.row];
    void (^documentSelected)(TGDocumentMediaAttachment *) = _documentSelected;
    void (^fileSelected)(NSString *, NSString *) = _fileSelected;
    TGDismissViewController(self, true, nil);
    if (entry.document != nil)
    {
        if (documentSelected)
            documentSelected(entry.document);
    }
    else if (fileSelected)
        fileSelected(entry.path, entry.name);
}

@end
