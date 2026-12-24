#import "TGOnegramDownloadsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryController.h"

#import "TGOnegramDownloads.h"
#import "TGOnegramDownloadCollectionItem.h"
#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGInterfaceManager.h"
#import "TGLegacyComponentsContext.h"
#import "TGPresentation.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGCacheController.h"
#import "TGApplicationPackageMenu.h"
#import "TGDocumentController.h"
#import "TGForwardTargetController.h"
#import "TGGenericPeerMediaGalleryModel.h"
#import "TGGenericPeerPlaylistSignals.h"
#import "TGMusicPlayer.h"

@interface TGOnegramDownloadsController () <TGSearchBarDelegate>
{
    id<SDisposable> _snapshotDisposable;
    TGOnegramDownloadsSnapshot *_snapshot;
    TGSearchBar *_searchBar;
    NSString *_query;
    bool _searchBarVisible;
    NSArray *_displayedLayout;
    NSMutableDictionary *_collectionItemsByKey;
    TGGenericPeerMediaGalleryModel *_galleryModel;
}

@end

@implementation TGOnegramDownloadsController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramDownloads.Title")];
    if (self != nil)
    {
        _collectionItemsByKey = [[NSMutableDictionary alloc] init];

        __weak TGOnegramDownloadsController *weakSelf = self;
        _snapshotDisposable = [[[[TGOnegramDownloads instance] snapshots] deliverOn:[SQueue mainQueue]] startWithNext:^(TGOnegramDownloadsSnapshot *snapshot)
        {
            __strong TGOnegramDownloadsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setSnapshot:snapshot];
        }];
    }
    return self;
}

- (void)dealloc
{
    [_snapshotDisposable dispose];
    _searchBar.delegate = nil;
}

- (void)loadView
{
    [super loadView];

    _searchBar = [[TGSearchBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.frame.size.width, [TGSearchBar searchBarBaseHeight]) style:TGSearchBarStyleLightPlain];
    _searchBar.pallete = self.presentation.searchBarPallete;
    _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _searchBar.safeAreaInset = [self controllerSafeAreaInset];
    _searchBar.placeholder = TGLocalized(@"OnegramDownloads.Search");
    _searchBar.delegate = self;
    _searchBar.hidden = true;
    [self.view addSubview:_searchBar];

    [self updateSearchBarVisibility];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];

    [[TGOnegramDownloads instance] refresh];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [_searchBar resignFirstResponder];

    [super viewWillDisappear:animated];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    _searchBar.pallete = presentation.searchBarPallete;
}

- (CGFloat)searchBarInset
{
    return _searchBarVisible ? [TGSearchBar searchBarBaseHeight] : 0.0f;
}

- (void)layoutSearchBar
{
    CGFloat inset = [self searchBarInset];
    _searchBar.safeAreaInset = [self controllerSafeAreaInset];
    _searchBar.frame = CGRectMake(0.0f, self.controllerInset.top + TGScreenPixel - inset, self.view.frame.size.width, [TGSearchBar searchBarBaseHeight]);
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];

    if ([self isViewLoaded])
        [self layoutSearchBar];
}

- (void)updateSearchBarVisibility
{
    if (![self isViewLoaded])
        return;

    bool visible = _query.length != 0 || (_snapshot != nil && ![_snapshot isEmpty]);
    if (visible == _searchBarVisible)
        return;
    _searchBarVisible = visible;
    _searchBar.hidden = !visible;
    [self setExplicitTableInset:UIEdgeInsetsMake(-(TGScreenPixel) + [self searchBarInset], 0.0f, 0.0f, 0.0f)];
    [self layoutSearchBar];
}

- (void)updateBarButton
{
    if (_snapshot.recentItems.count == 0)
        [self setRightBarButtonItem:nil];
    else if (self.navigationItem.rightBarButtonItem == nil)
        [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"OnegramDownloads.Clear") style:UIBarButtonItemStylePlain target:self action:@selector(clearPressed)]];
}

#pragma mark - Content

- (NSArray *)filteredItems:(NSArray *)items
{
    if (_query.length == 0)
        return items ?: @[];
    NSMutableArray *filtered = [[NSMutableArray alloc] init];
    for (TGOnegramDownloadItem *item in items)
    {
        if ([item matchesQuery:_query])
            [filtered addObject:item];
    }
    return filtered;
}

- (NSArray *)layoutForDownloadingItems:(NSArray *)downloadingItems recentItems:(NSArray *)recentItems
{
    NSMutableArray *layout = [[NSMutableArray alloc] init];
    for (TGOnegramDownloadItem *item in downloadingItems)
        [layout addObject:[@"d" stringByAppendingString:item.key]];
    if (downloadingItems.count != 0)
        [layout addObject:[_snapshot hasRunningItems] ? @"pause" : @"resume"];
    for (TGOnegramDownloadItem *item in recentItems)
        [layout addObject:[@"r" stringByAppendingString:item.key]];
    return layout;
}

- (void)setSnapshot:(TGOnegramDownloadsSnapshot *)snapshot
{
    _snapshot = snapshot;
    [self updateBarButton];
    [self updateSearchBarVisibility];

    if (![self isViewLoaded])
        return;

    NSArray *downloadingItems = [self filteredItems:snapshot.downloadingItems];
    NSArray *recentItems = [self filteredItems:snapshot.recentItems];
    if (_displayedLayout == nil || ![_displayedLayout isEqualToArray:[self layoutForDownloadingItems:downloadingItems recentItems:recentItems]])
    {
        [self rebuild];
        return;
    }

    for (NSArray *items in @[downloadingItems, recentItems])
    {
        for (TGOnegramDownloadItem *item in items)
        {
            TGOnegramDownloadCollectionItem *collectionItem = _collectionItemsByKey[item.key];
            if (collectionItem.downloadItem != item)
                [collectionItem setDownloadItem:item animated:true];
        }
    }
}

- (TGOnegramDownloadCollectionItem *)collectionItemForDownloadItem:(TGOnegramDownloadItem *)downloadItem
{
    __weak TGOnegramDownloadsController *weakSelf = self;
    TGOnegramDownloadCollectionItem *collectionItem = [[TGOnegramDownloadCollectionItem alloc] initWithDownloadItem:downloadItem];
    collectionItem.pressed = ^(TGOnegramDownloadItem *item)
    {
        [weakSelf itemPressed:item];
    };
    collectionItem.longPressed = ^(TGOnegramDownloadItem *item)
    {
        [weakSelf itemLongPressed:item];
    };
    _collectionItemsByKey[downloadItem.key] = collectionItem;
    return collectionItem;
}

- (NSArray *)buildSections
{
    [_collectionItemsByKey removeAllObjects];
    _displayedLayout = nil;
    if (_snapshot == nil)
        return @[];

    NSArray *downloadingItems = [self filteredItems:_snapshot.downloadingItems];
    NSArray *recentItems = [self filteredItems:_snapshot.recentItems];
    _displayedLayout = [self layoutForDownloadingItems:downloadingItems recentItems:recentItems];

    if (downloadingItems.count == 0 && recentItems.count == 0)
        return @[[self sectionWithHeader:nil items:@[[[TGCommentCollectionItem alloc] initWithText:TGLocalized(_query.length != 0 ? @"OnegramDownloads.NoResults" : @"OnegramDownloads.Empty")]] footer:nil]];

    NSMutableArray *sections = [[NSMutableArray alloc] init];
    if (downloadingItems.count != 0)
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (TGOnegramDownloadItem *item in downloadingItems)
            [items addObject:[self collectionItemForDownloadItem:item]];
        TGButtonCollectionItem *toggleItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized([_snapshot hasRunningItems] ? @"OnegramDownloads.PauseAll" : @"OnegramDownloads.ResumeAll") action:@selector(toggleAllPressed)];
        toggleItem.deselectAutomatically = true;
        [items addObject:toggleItem];
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramDownloads.DownloadingHeader") items:items footer:nil]];
    }
    if (recentItems.count != 0)
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (TGOnegramDownloadItem *item in recentItems)
            [items addObject:[self collectionItemForDownloadItem:item]];
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramDownloads.RecentHeader") items:items footer:nil]];
    }
    return sections;
}

#pragma mark - Actions

- (void)toggleAllPressed
{
    if ([_snapshot hasRunningItems])
        [[TGOnegramDownloads instance] pauseAll];
    else
        [[TGOnegramDownloads instance] resumeAll];
}

- (void)clearPressed
{
    [_searchBar resignFirstResponder];

    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.ManageStorage") action:@"storage"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.ClearList") action:@"clear" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramDownloads.ClearConfirmation") actions:actions actionBlock:^(TGOnegramDownloadsController *controller, NSString *action)
    {
        if ([action isEqualToString:@"storage"])
            [controller.navigationController pushViewController:[[TGCacheController alloc] init] animated:true];
        else if ([action isEqualToString:@"clear"])
            [[TGOnegramDownloads instance] clearRecent];
    } target:self] showInView:self.view];
}

- (void)itemPressed:(TGOnegramDownloadItem *)item
{
    switch (item.state)
    {
        case TGOnegramDownloadStateDownloading:
            [[TGOnegramDownloads instance] pauseItem:item];
            break;
        case TGOnegramDownloadStatePaused:
            [[TGOnegramDownloads instance] resumeItem:item];
            break;
        case TGOnegramDownloadStateMissing:
            [[TGOnegramDownloads instance] startItem:item];
            break;
        case TGOnegramDownloadStateAvailable:
            [self openItem:item];
            break;
    }
}

- (void)itemLongPressed:(TGOnegramDownloadItem *)item
{
    [_searchBar resignFirstResponder];

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    switch (item.state)
    {
        case TGOnegramDownloadStateDownloading:
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.Pause") action:@"pause"]];
            break;
        case TGOnegramDownloadStatePaused:
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.Resume") action:@"resume"]];
            break;
        case TGOnegramDownloadStateMissing:
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.Download") action:@"download"]];
            break;
        case TGOnegramDownloadStateAvailable:
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.Open") action:@"open"]];
            break;
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"SharedMedia.ViewInChat") action:@"view"]];
    if ([item isInProgress])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.CancelDownload") action:@"cancelDownload" type:TGActionSheetActionTypeDestructive]];
    else
    {
        if (item.forwardable)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuForward") action:@"forward"]];
        if (item.state == TGOnegramDownloadStateAvailable)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.DeleteFromCache") action:@"deleteCached" type:TGActionSheetActionTypeDestructive]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramDownloads.RemoveFromList") action:@"remove" type:TGActionSheetActionTypeDestructive]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    [[[TGCustomActionSheet alloc] initWithTitle:item.title actions:actions actionBlock:^(TGOnegramDownloadsController *controller, NSString *action)
    {
        TGOnegramDownloads *downloads = [TGOnegramDownloads instance];
        if ([action isEqualToString:@"pause"])
            [downloads pauseItem:item];
        else if ([action isEqualToString:@"resume"])
            [downloads resumeItem:item];
        else if ([action isEqualToString:@"download"])
            [downloads startItem:item];
        else if ([action isEqualToString:@"open"])
            [controller openItem:item];
        else if ([action isEqualToString:@"view"])
            [controller showItemInChat:item];
        else if ([action isEqualToString:@"cancelDownload"])
            [downloads cancelItem:item];
        else if ([action isEqualToString:@"forward"])
            [controller forwardItem:item];
        else if ([action isEqualToString:@"deleteCached"])
            [downloads deleteCachedFileOfItem:item];
        else if ([action isEqualToString:@"remove"])
            [downloads removeItem:item];
    } target:self] showInView:self.view];
}

- (void)showItemInChat:(TGOnegramDownloadItem *)item
{
    [[TGInterfaceManager instance] navigateToConversationWithId:item.peerId conversation:nil performActions:nil atMessage:@{@"mid": @(item.messageId)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
}

- (void)forwardItem:(TGOnegramDownloadItem *)item
{
    if (item.message == nil)
        return;

    TGForwardTargetController *forwardController = [[TGForwardTargetController alloc] initWithForwardMessages:@[item.message] sendMessages:nil shareLink:nil showSecretChats:true];
    forwardController.skipConfirmation = true;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:forwardController];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)openItem:(TGOnegramDownloadItem *)item
{
    [_searchBar resignFirstResponder];

    if ([item.media isKindOfClass:[TGVideoMediaAttachment class]])
    {
        if (item.message == nil)
            return;
        TGModernGalleryController *galleryController = [[TGModernGalleryController alloc] initWithContext:[TGLegacyComponentsContext shared]];
        TGGenericPeerMediaGalleryModel *model = [[TGGenericPeerMediaGalleryModel alloc] initWithPeerId:item.peerId allowActions:item.forwardable messages:@[item.message] atMessageId:item.messageId];
        model.disableDelete = true;
        galleryController.model = model;
        _galleryModel = model;
        __weak TGOnegramDownloadsController *weakSelf = self;
        galleryController.completedTransitionOut = ^
        {
            __strong TGOnegramDownloadsController *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_galleryModel == model)
                strongSelf->_galleryModel = nil;
        };
        TGOverlayControllerWindow *controllerWindow = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:self contentController:galleryController];
        controllerWindow.hidden = false;
        return;
    }

    TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)item.media;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
        {
            [TGTelegraphInstance.musicPlayer setPlaylist:[TGGenericPeerPlaylistSignals playlistForPeerId:item.peerId important:false atMessageId:item.messageId voice:false] initialItemKey:@(item.messageId) metadata:nil];
            return;
        }
    }

    if (item.filePath.length == 0)
        return;
    int32_t messageId = item.messageId;
    CGRect sourceRect = CGRectMake(CGFloor(self.view.bounds.size.width / 2.0f), CGFloor(self.view.bounds.size.height / 2.0f), 1.0f, 1.0f);
    __weak TGOnegramDownloadsController *weakSelf = self;
    if ([TGApplicationPackageMenu presentForFileAtPath:item.filePath document:document inView:self.view sourceRect:sourceRect openInOtherApplication:^(NSURL *packageURL)
    {
        __strong TGOnegramDownloadsController *strongSelf = weakSelf;
        [strongSelf openDocumentAtURL:packageURL messageId:messageId];
    }])
        return;
    [self openDocumentAtURL:[NSURL fileURLWithPath:item.filePath] messageId:messageId];
}

- (void)openDocumentAtURL:(NSURL *)url messageId:(int32_t)messageId
{
    TGDocumentController *documentController = [[TGDocumentController alloc] initWithURL:url messageId:messageId];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone)
        [self.navigationController pushViewController:documentController animated:true];
    else if (iosMajorVersion() >= 8)
    {
        documentController.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:documentController animated:false completion:nil];
    }
    else
    {
        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[documentController]];
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:navigationController animated:true completion:nil];
    }
}

#pragma mark - Search

- (void)setQuery:(NSString *)query
{
    NSString *normalized = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (TGStringCompare(normalized, _query))
        return;
    _query = normalized;
    [self updateSearchBarVisibility];
    [self rebuild];
}

- (void)searchBarTextDidBeginEditing:(UISearchBar *)__unused searchBar
{
    [_searchBar setShowsCancelButton:true animated:true];
}

- (void)searchBar:(UISearchBar *)__unused searchBar textDidChange:(NSString *)searchText
{
    [self setQuery:searchText];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)__unused searchBar
{
    [_searchBar resignFirstResponder];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)__unused searchBar
{
    [_searchBar resignFirstResponder];
    [_searchBar setText:@""];
    [_searchBar setShowsCancelButton:false animated:true];
    [self setQuery:nil];
}

- (void)searchBar:(TGSearchBar *)__unused searchBar willChangeHeight:(CGFloat)__unused newHeight
{
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView
{
    [_searchBar resignFirstResponder];
}

@end
