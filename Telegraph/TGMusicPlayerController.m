#import "TGMusicPlayerController.h"
#import "TGOnegramSleepTimer.h"
#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGLegacyComponentsContext.h"

#import "TGMusicPlayerFullView.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialBundle.h"
#import "TGMaterialMusicPlayerView.h"
#endif
#import "TGBrandedMusicPlayerController.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"

#import "TGPreparedLocalDocumentMessage.h"

#import "TGInterfaceManager.h"
#import "TGSharedMediaController.h"

#import "TGShareMenu.h"
#import "TGOnegramLyricsController.h"
#import "OGMusicBrowserController.h"
#import "OGTorrentAlbum.h"
#import "TGMusicPlayer.h"
#import "TGCustomActionSheet.h"
#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGSendMessageSignals.h"

#import "TGAudioMediaAttachment+Telegraph.h"

#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#endif

static char TGMusicPlayerLegacyOverlayKey;
static NSString *const TGMusicPlayerPluginActionPrefix = @"plugin:";

@interface TGMusicPlayerQueueEditorController : UITableViewController
{
    NSMutableArray *_items;
    NSArray *_titles;
    TGPresentation *_presentation;
}

- (instancetype)initWithItems:(NSArray *)items titles:(NSArray *)titles presentation:(TGPresentation *)presentation;

@end

@implementation TGMusicPlayerQueueEditorController

- (instancetype)initWithItems:(NSArray *)items titles:(NSArray *)titles presentation:(TGPresentation *)presentation
{
    self = [super initWithStyle:UITableViewStylePlain];
    if (self != nil)
    {
        _items = [[NSMutableArray alloc] initWithArray:items];
        _titles = [[NSMutableArray alloc] initWithArray:titles];
        _presentation = presentation;
        self.title = TGLocalized(@"OnegramPlayer.QueueReorder");
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(donePressed)];
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.tableView.editing = true;
    self.tableView.allowsSelectionDuringEditing = false;
    if (_presentation != nil)
    {
        self.tableView.backgroundColor = _presentation.pallete.backgroundColor;
        self.tableView.separatorColor = _presentation.pallete.separatorColor;
    }
}

- (void)donePressed
{
    TGDismissViewController(self.navigationController, true, nil);
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return (NSInteger)_items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"QueueCell"];
    if (cell == nil)
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"QueueCell"];
    cell.textLabel.text = indexPath.row < (NSInteger)_titles.count ? _titles[indexPath.row] : nil;
    cell.showsReorderControl = true;
    if (_presentation != nil)
    {
        cell.backgroundColor = _presentation.pallete.backgroundColor;
        cell.textLabel.textColor = _presentation.pallete.textColor;
        cell.textLabel.backgroundColor = [UIColor clearColor];
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)__unused tableView canMoveRowAtIndexPath:(NSIndexPath *)__unused indexPath
{
    return true;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)__unused tableView editingStyleForRowAtIndexPath:(NSIndexPath *)__unused indexPath
{
    return UITableViewCellEditingStyleDelete;
}

- (void)tableView:(UITableView *)__unused tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath
{
    NSUInteger from = (NSUInteger)sourceIndexPath.row;
    NSUInteger to = (NSUInteger)destinationIndexPath.row;
    if (from >= _items.count || to >= _items.count || from == to)
        return;
    id item = _items[from];
    [_items removeObjectAtIndex:from];
    [_items insertObject:item atIndex:to];
    NSMutableArray *titles = (NSMutableArray *)_titles;
    id title = titles[from];
    [titles removeObjectAtIndex:from];
    [titles insertObject:title atIndex:to];
    [TGTelegraphInstance.musicPlayer controlMoveQueuedItem:item beforeItem:to + 1 < _items.count ? _items[to + 1] : nil];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (editingStyle != UITableViewCellEditingStyleDelete || indexPath.row >= (NSInteger)_items.count)
        return;
    TGMusicPlayerItem *item = _items[indexPath.row];
    [_items removeObjectAtIndex:indexPath.row];
    [(NSMutableArray *)_titles removeObjectAtIndex:indexPath.row];
    [TGTelegraphInstance.musicPlayer controlRemoveQueuedItem:item];
    [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationFade];
}

@end

@interface TGMusicPlayerController () <UIGestureRecognizerDelegate>
{
    TGMusicPlayerFullView *_view;
    bool _musicTab;
#if ONEGRAM_MATERIAL
    TGMaterialMusicPlayerView *_materialView;
    __weak TGMaterialMusicPlayerMiniView *_transitionSource;
#endif
    SMetaDisposable *_statusDisposable;
    __unsafe_unretained UIViewController *_legacyPresentationHost;
    bool _usesNativeContainment;
}
@end

static bool TGMusicPlayerControllerUsesMaterialPlayer(void)
{
#if ONEGRAM_MATERIAL
    return [TGMaterialMusicPlayerView enabled];
#else
    return false;
#endif
}

@implementation TGMusicPlayerController

+ (void)presentFromNavigationController:(UINavigationController *)navigationController presentation:(TGPresentation *)presentation
{
    [self presentFromNavigationController:navigationController presentation:presentation transitionSource:nil];
}

+ (void)presentFromNavigationController:(UINavigationController *)navigationController presentation:(TGPresentation *)presentation transitionSource:(TGMaterialMusicPlayerMiniView *)transitionSource
{
    if (navigationController == nil)
        return;
    if ([TGPresentation brandedIOS6Style] && !TGMusicPlayerControllerUsesMaterialPlayer())
    {
        for (UIViewController *viewController in navigationController.viewControllers)
        {
            if ([viewController isKindOfClass:[TGBrandedMusicPlayerController class]])
                return;
        }
        [navigationController pushViewController:[[TGBrandedMusicPlayerController alloc] init] animated:true];
        return;
    }
    
    TGMusicPlayerController *controller = [[TGMusicPlayerController alloc] init];
    controller.presentation = presentation;
    controller->_musicTab = [OGMusicBrowserController musicTabVisibleInNavigationController:navigationController];
#if ONEGRAM_MATERIAL
    controller->_transitionSource = transitionSource;
#endif
    UIViewController *rootController = navigationController.parentViewController;
    if (rootController == nil)
        rootController = navigationController;
    [controller presentFromController:rootController];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.navigationBarShouldBeHidden = true;
        _statusDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_statusDisposable dispose];
}

- (void)loadView
{
    [super loadView];
    
    self.view.backgroundColor = [UIColor clearColor];
    
    __weak TGMusicPlayerController *weakSelf = self;
#if ONEGRAM_MATERIAL
    if ([TGMaterialMusicPlayerView enabled] && [TGMaterialBundle runtime] != nil)
    {
        _materialView = [[TGMaterialMusicPlayerView alloc] initWithFrame:self.view.bounds presentation:self.presentation];
        _materialView.transitionSource = _transitionSource;
        _materialView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _materialView.versionsPressed = ^(UIView *view, CGRect rect) { [OGMusicBrowserController presentTrackVersionsFromView:view rect:rect]; };
        _materialView.actionsPressed = ^
        {
            __strong TGMusicPlayerController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf sharePressed];
        };
        _materialView.dismissed = ^
        {
            __strong TGMusicPlayerController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf dismiss];
        };
        [self.view addSubview:_materialView];
        if (![self _updateControllerInset:false])
            [self controllerInsetUpdated:UIEdgeInsetsZero];
        return;
    }
#endif

    _view = [[TGMusicPlayerFullView alloc] initWithFrame:self.view.bounds context:[TGLegacyComponentsContext shared] presentation:self.presentation];
    _view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _view.musicTab = _musicTab;
    _view.versionsPressed = ^(UIView *view, CGRect rect) { [OGMusicBrowserController presentTrackVersionsFromView:view rect:rect]; };
    _view.sharePressed = ^
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf presentFullViewShare];
    };
    _view.searchPressed = ^(NSString *query)
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf openMusicSearch:query];
    };
    _view.dismissed = ^
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf dismiss];
    };
    _view.itemLongPressed = ^(TGMusicPlayerItem *item, bool queued)
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [TGMusicPlayerController presentQueueActionForItem:item queued:queued inController:strongSelf];
    };
    [self.view addSubview:_view];
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_view layoutSubviews];
}

- (void)openMusicSearch:(NSString *)query
{
    UIViewController *host = _legacyPresentationHost ?: self.parentViewController;
    if (host == nil || !self.view.window)
        return;
    [self dismissAnimated:false];
    [OGMusicBrowserController presentFromController:host query:query];
}

- (void)presentFromController:(UIViewController *)controller
{
    [controller.view endEditing:true];
    bool supportsContainment = iosMajorVersion() >= 5
        && [controller respondsToSelector:@selector(addChildViewController:)]
        && [self respondsToSelector:@selector(willMoveToParentViewController:)]
        && [self respondsToSelector:@selector(didMoveToParentViewController:)]
        && [self respondsToSelector:@selector(removeFromParentViewController)];
    if (supportsContainment)
    {
        for (UIViewController *child in controller.childViewControllers)
        {
            if ([child isKindOfClass:[TGMusicPlayerController class]])
                return;
        }
        _usesNativeContainment = true;
        [controller addChildViewController:self];
        self.view.frame = controller.view.bounds;
        self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [controller.view addSubview:self.view];
        [self didMoveToParentViewController:controller];
    }
    else
    {
        TGMusicPlayerController *previous = objc_getAssociatedObject(controller, &TGMusicPlayerLegacyOverlayKey);
        [previous dismiss];
        _legacyPresentationHost = controller;
        _usesNativeContainment = false;
        objc_setAssociatedObject(controller, &TGMusicPlayerLegacyOverlayKey, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        self.view.frame = controller.view.bounds;
        self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self viewWillAppear:false];
        [controller.view addSubview:self.view];
        [self viewDidAppear:false];
    }
}

- (void)dismiss
{
    if (_legacyPresentationHost != nil)
    {
        __attribute__((objc_precise_lifetime)) TGMusicPlayerController *keepAlive = self;
        UIViewController *host = _legacyPresentationHost;
        _legacyPresentationHost = nil;
        [keepAlive viewWillDisappear:false];
        [keepAlive.view removeFromSuperview];
        [keepAlive viewDidDisappear:false];
        objc_setAssociatedObject(host, &TGMusicPlayerLegacyOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    else if (_usesNativeContainment)
    {
        _usesNativeContainment = false;
        [self willMoveToParentViewController:nil];
        [self.view removeFromSuperview];
        [self removeFromParentViewController];
    }
    else
        [self.view removeFromSuperview];
}

- (void)dismissAnimated:(bool)animated
{
#if ONEGRAM_MATERIAL
    if (animated && _materialView != nil)
    {
        [_materialView dismissAnimated:true completion:nil];
        return;
    }
#endif
    if (animated)
        [_view dismissAnimated:true completion:nil];
    else
        [self dismiss];
}

#if ONEGRAM_MATERIAL
- (void)sharePressed
{
    __weak TGMusicPlayerController *weakSelf = self;
    [TGMusicPlayerController presentActionsInController:self statusDisposable:_statusDisposable sourceView:_materialView sourceRect:^CGRect
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        return strongSelf != nil ? strongSelf->_materialView.actionsSourceRect : CGRectZero;
    } dismiss:^
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf->_materialView dismissAnimated:true completion:nil];
    }];
}
#endif

- (void)presentFullViewShare
{
    __weak TGMusicPlayerController *weakSelf = self;
    [TGMusicPlayerController presentShareInController:self statusDisposable:_statusDisposable sourceView:_view sourceRect:^CGRect
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return CGRectZero;
        return [strongSelf->_view.shareButton convertRect:strongSelf->_view.shareButton.bounds toView:strongSelf->_view];
    } dismiss:^
    {
        __strong TGMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf->_view dismissAnimated:true completion:nil];
    }];
}

+ (void)presentActionsInController:(TGViewController *)controller statusDisposable:(SMetaDisposable *)statusDisposable sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect dismiss:(void (^)(void))dismiss
{
#if OG_PLUGINS_AVAILABLE
    if (OGPluginUIWants(OGPluginUIInterestPlayerMenu))
    {
        __weak TGViewController *weakController = controller;
        OGPluginUIPlayerMenuItemsAsync(^(NSArray *items)
        {
            __strong TGViewController *strongController = weakController;
            if (strongController.isViewLoaded && strongController.view.window != nil)
                [self presentActionsInController:strongController pluginItems:items statusDisposable:statusDisposable sourceView:sourceView sourceRect:sourceRect dismiss:dismiss];
        });
        return;
    }
#endif
    [self presentActionsInController:controller pluginItems:nil statusDisposable:statusDisposable sourceView:sourceView sourceRect:sourceRect dismiss:dismiss];
}

+ (void)presentActionsInController:(TGViewController *)controller pluginItems:(NSArray *)pluginItems statusDisposable:(SMetaDisposable *)statusDisposable sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect dismiss:(void (^)(void))dismiss
{
    TGActionSheetAction *search = [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramMusic.Menu") action:@"musicSearch"];
    search.disableAutomaticSheetDismiss = true;
    NSMutableArray *actions = [[NSMutableArray alloc] initWithArray:@[
        search,
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramLyrics.Title") action:@"lyrics"],
        [[TGActionSheetAction alloc] initWithTitle:[TGMusicPlayerController sleepTimerTitle] action:@"sleepTimer"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.Queue") action:@"queue"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramLyrics.Share") action:@"share"]
    ]];
    for (NSDictionary *item in pluginItems)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:item[@"title"] action:[TGMusicPlayerPluginActionPrefix stringByAppendingString:[item[@"id"] stringValue]]]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions menuController:nil advancedActionBlock:^(TGMenuSheetController *sheet, TGViewController *target, NSString *action)
    {
        if ([action isEqualToString:@"musicSearch"])
        {
            __weak TGViewController *weakTarget = target;
            sheet.didDismiss = ^(__unused bool manual)
            {
                TGViewController *presenter = weakTarget;
                if (!presenter.isViewLoaded || !presenter.view.window)
                    return;
                if ([presenter isKindOfClass:[TGMusicPlayerController class]])
                    [(TGMusicPlayerController *)presenter openMusicSearch:nil];
                else
                    [OGMusicBrowserController presentFromController:presenter];
            };
            [sheet dismissAnimated:true];
        }
        else if ([action isEqualToString:@"lyrics"])
        {
            UIViewController *presenter = target.parentViewController != nil || target.navigationController != nil ? target : TGAppDelegateInstance.rootController;
            [TGOnegramLyricsController presentFromController:presenter presentation:[TGPresentation current]];
        }
        else if ([action isEqualToString:@"sleepTimer"])
            [TGMusicPlayerController presentSleepTimerInController:target];
        else if ([action isEqualToString:@"queue"])
            [TGMusicPlayerController presentQueueInController:target];
        else if ([action isEqualToString:@"share"])
            [TGMusicPlayerController presentShareInController:target statusDisposable:statusDisposable sourceView:sourceView sourceRect:sourceRect dismiss:dismiss];
#if OG_PLUGINS_AVAILABLE
        else if ([action hasPrefix:TGMusicPlayerPluginActionPrefix])
            OGPluginUIPlayerMenuItemPressed([[action substringFromIndex:TGMusicPlayerPluginActionPrefix.length] intValue]);
#endif
    } target:controller] showInView:controller.view];
}

+ (NSString *)queueLabelForPosition:(NSUInteger)position
{
    if (position == 0)
        return nil;
    return position == 1 ? TGLocalized(@"OnegramPlayer.QueueNext") : [[NSString alloc] initWithFormat:TGLocalized(@"OnegramPlayer.QueuePosition"), (int)position];
}

+ (NSString *)queueTitleForItem:(TGMusicPlayerItem *)item
{
    if (item.performer.length != 0 && item.title.length != 0)
        return [[NSString alloc] initWithFormat:@"%@ — %@", item.performer, item.title];
    return item.title.length != 0 ? item.title : TGLocalized(@"OnegramPlayer.QueueUntitled");
}

+ (void)presentQueueActionForItem:(TGMusicPlayerItem *)item queued:(bool)queued inController:(TGViewController *)controller
{
    if (item == nil || controller == nil)
        return;
    NSArray *actions = @[
        queued ? [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.QueueRemove") action:@"remove" type:TGActionSheetActionTypeDestructive] : [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.QueuePlayNext") action:@"enqueue"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:[self queueTitleForItem:item] actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"enqueue"])
            [TGTelegraphInstance.musicPlayer controlEnqueueItem:item];
        else if ([action isEqualToString:@"remove"])
            [TGTelegraphInstance.musicPlayer controlRemoveQueuedItem:item];
    } target:controller] showInView:controller.view];
}

+ (void)presentQueueAdditionInController:(TGViewController *)controller playlist:(TGMusicPlayerPlaylist *)playlist queuedKeys:(NSArray *)queuedKeys
{
    __weak TGViewController *weakController = controller;
    [[[[TGTelegraphInstance.musicPlayer playingStatus] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
    {
        __strong TGViewController *strongController = weakController;
        if (strongController == nil)
            return;
        NSArray *ordered = status.orderType == TGMusicPlayerOrderTypeShuffle && playlist.shuffledItems.count != 0 ? playlist.shuffledItems : (status.orderType == TGMusicPlayerOrderTypeNewestFirst ? [[playlist.items reverseObjectEnumerator] allObjects] : playlist.items);
        NSUInteger startIndex = 0;
        NSUInteger index = 0;
        for (TGMusicPlayerItem *item in ordered)
        {
            if ([item.key isEqual:status.item.key])
            {
                startIndex = index + 1;
                break;
            }
            index++;
        }
        NSMutableArray *candidates = [[NSMutableArray alloc] init];
        for (NSUInteger offset = 0; offset < ordered.count && candidates.count < 25; offset++)
        {
            TGMusicPlayerItem *item = ordered[(startIndex + offset) % ordered.count];
            if ([item.key isEqual:status.item.key] || [queuedKeys containsObject:item.key])
                continue;
            [candidates addObject:item];
        }
        NSMutableArray *actions = [[NSMutableArray alloc] init];
        NSUInteger candidateIndex = 0;
        for (TGMusicPlayerItem *item in candidates)
        {
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[self queueTitleForItem:item] action:[[NSString alloc] initWithFormat:@"%d", (int)candidateIndex]]];
            candidateIndex++;
        }
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
        [[[TGCustomActionSheet alloc] initWithTitle:candidates.count != 0 ? TGLocalized(@"OnegramPlayer.QueueAddInfo") : TGLocalized(@"OnegramPlayer.QueueNothingToAdd") actions:actions actionBlock:^(__unused id target, NSString *action)
        {
            if ([action isEqualToString:@"cancel"])
                return;
            NSInteger selected = [action integerValue];
            if (selected >= 0 && selected < (NSInteger)candidates.count)
                [TGTelegraphInstance.musicPlayer controlEnqueueItem:candidates[(NSUInteger)selected]];
        } target:strongController] showInView:strongController.view];
    }];
}

+ (void)presentQueueInController:(TGViewController *)controller
{
    __weak TGViewController *weakController = controller;
    SSignal *playlistSignal = [[TGTelegraphInstance.musicPlayer playlist] take:1];
    [[[[[TGTelegraphInstance.musicPlayer queuedItemKeys] take:1] mapToSignal:^SSignal *(NSArray *keys)
    {
        return [playlistSignal map:^id(TGMusicPlayerPlaylist *playlist)
        {
            return playlist != nil ? @{@"keys": keys ?: @[], @"playlist": playlist} : @{@"keys": keys ?: @[]};
        }];
    }] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *values)
    {
        __strong TGViewController *strongController = weakController;
        if (strongController == nil)
            return;
        NSArray *keys = values[@"keys"];
        TGMusicPlayerPlaylist *playlist = values[@"playlist"];
        NSMutableArray *queuedItems = [[NSMutableArray alloc] init];
        for (id key in keys)
        {
            for (TGMusicPlayerItem *item in playlist.items)
            {
                if ([item.key isEqual:key])
                {
                    [queuedItems addObject:item];
                    break;
                }
            }
        }
        NSMutableArray *actions = [[NSMutableArray alloc] init];
        NSUInteger index = 0;
        for (TGMusicPlayerItem *item in queuedItems)
        {
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[self queueTitleForItem:item] action:[[NSString alloc] initWithFormat:@"%d", (int)index]]];
            index++;
        }
        if (playlist != nil && !playlist.voice && playlist.items.count > 1)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.QueueAdd") action:@"add"]];
        if (queuedItems.count > 1)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.QueueReorder") action:@"reorder"]];
        if (queuedItems.count != 0)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.QueueClear") action:@"clear" type:TGActionSheetActionTypeDestructive]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
        NSString *title = queuedItems.count != 0 ? TGLocalized(@"OnegramPlayer.QueueInfo") : TGLocalized(@"OnegramPlayer.QueueEmpty");
        [[[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(__unused id target, NSString *action)
        {
            if ([action isEqualToString:@"cancel"])
                return;
            if ([action isEqualToString:@"clear"])
            {
                [TGTelegraphInstance.musicPlayer controlClearQueue];
                return;
            }
            if ([action isEqualToString:@"reorder"])
            {
                __strong TGViewController *presenter = weakController;
                if (presenter == nil)
                    return;
                NSMutableArray *titles = [[NSMutableArray alloc] init];
                for (TGMusicPlayerItem *item in queuedItems)
                    [titles addObject:[TGMusicPlayerController queueTitleForItem:item] ?: @""];
                TGMusicPlayerQueueEditorController *editor = [[TGMusicPlayerQueueEditorController alloc] initWithItems:queuedItems titles:titles presentation:TGPresentation.current];
                UINavigationController *navigationController = [[UINavigationController alloc] initWithRootViewController:editor];
                TGPresentViewController(presenter, navigationController, true, nil);
                return;
            }
            if ([action isEqualToString:@"add"])
            {
                __strong TGViewController *presenter = weakController;
                if (presenter != nil)
                    [TGMusicPlayerController presentQueueAdditionInController:presenter playlist:playlist queuedKeys:keys];
                return;
            }
            NSInteger selected = [action integerValue];
            if (selected >= 0 && selected < (NSInteger)queuedItems.count)
                [TGTelegraphInstance.musicPlayer playMediaFromItem:queuedItems[(NSUInteger)selected]];
        } target:strongController] showInView:strongController.view];
    }];
}

+ (NSString *)sleepTimerTitle
{
    TGOnegramSleepTimer *timer = [TGOnegramSleepTimer instance];
    if (![timer isScheduled])
        return TGLocalized(@"OnegramPlayer.SleepTimer");
    if ([timer isUntilEndOfTrack])
        return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramPlayer.SleepTimerActive"), TGLocalized(@"OnegramPlayer.SleepTimerEndOfTrack")];
    int minutes = (int)ceil([timer remainingTime] / 60.0);
    return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramPlayer.SleepTimerActive"), [[NSString alloc] initWithFormat:TGLocalized(@"OnegramPlayer.SleepTimerMinutes"), MAX(1, minutes)]];
}

+ (void)presentSleepTimerInController:(TGViewController *)controller
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *minutes in @[@5, @15, @30, @45, @60, @90])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramPlayer.SleepTimerMinutes"), [minutes intValue]] action:[minutes stringValue]]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.SleepTimerEndOfTrack") action:@"endOfTrack"]];
    if ([[TGOnegramSleepTimer instance] isScheduled])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPlayer.SleepTimerOff") action:@"off" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramPlayer.SleepTimerInfo") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"off"])
            [[TGOnegramSleepTimer instance] cancel];
        else if ([action isEqualToString:@"endOfTrack"])
            [[TGOnegramSleepTimer instance] startUntilEndOfTrack];
        else
            [[TGOnegramSleepTimer instance] startWithDuration:[action intValue] * 60.0];
    } target:controller] showInView:controller.view];
}

+ (void)presentShareInController:(TGViewController *)controller statusDisposable:(SMetaDisposable *)statusDisposable sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect dismiss:(void (^)(void))dismiss
{
    __weak TGViewController *weakController = controller;
    __weak UIView *weakSourceView = sourceView;
    [statusDisposable setDisposable:[[[[TGTelegraphInstance.musicPlayer playingStatus] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status) {
        __strong TGViewController *strongController = weakController;
        __strong UIView *strongSourceView = weakSourceView;
        if (strongController == nil || strongSourceView == nil)
            return;
        
        NSString *path = nil;
        bool inSecretChat = false;
        if ([status.item.media isKindOfClass:[TGDocumentMediaAttachment class]])
        {
            TGDocumentMediaAttachment *document = status.item.media;
            inSecretChat = (document.documentId == 0 && document.accessHash == 0);
            if (document.documentId != 0)
            {
                path = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:document.documentId version:document.version] stringByAppendingPathComponent:[document safeFileName]];
            }
            else
            {
                path = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:document.localDocumentId version:document.version] stringByAppendingPathComponent:[document safeFileName]];
            }
        }
        else if ([status.item.media isKindOfClass:[TGAudioMediaAttachment class]])
        {
            TGAudioMediaAttachment *audio = status.item.media;
            path = [audio localFilePath];
        }
        
        void (^shareAction)(NSArray *, NSString *) = ^(NSArray *peerIds, NSString *caption)
        {
            if (![status.item.media isKindOfClass:[TGDocumentMediaAttachment class]])
                return;
            
            TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)status.item.media;
            [[TGShareSignals shareDocument:document toPeerIds:peerIds caption:caption] startWithNext:nil];
        };
        
        bool torrentReady = true;
        if ([status.item.media isKindOfClass:[OGTorrentTrack class]])
        {
            OGTorrentTrack *track = status.item.media;
            path = track.path;
            torrentReady = [[NSFileManager defaultManager] fileExistsAtPath:path];
            NSString *trackPath = path;
            NSString *title = status.item.title;
            NSString *performer = status.item.performer;
            int32_t duration = status.duration > FLT_EPSILON ? (int32_t)status.duration : status.item.duration;
            NSString *fileName = [[[NSString stringWithFormat:@"%@ - %@", performer.length ? performer : @"Unknown Artist", title.length ? title : @"Unknown Track"] stringByReplacingOccurrencesOfString:@"/" withString:@"-"] stringByAppendingPathExtension:trackPath.pathExtension];
            shareAction = ^(NSArray *peerIds, NSString *caption)
            {
                SSignal *ready = [[[track download] filter:^bool(NSNumber *progress)
                {
                    return progress.doubleValue >= 1.0;
                }] take:1];
                [[ready mapToSignal:^SSignal *(__unused id next)
                {
                    return [TGShareSignals shareAudioFileAtPath:trackPath fileName:fileName mimeType:track.mime title:title performer:performer duration:duration cover:track.cover toPeerIds:peerIds caption:caption];
                }] startWithNext:nil error:^(id error)
                {
                    TGLog(@"Sharing catalog track %@ failed: %@", trackPath, error);
                } completed:nil];
            };
        }
        if (inSecretChat)
            shareAction = nil;
        
        SSignal *externalSignal = path.length && (status.downloadedStatus.downloaded || ([status.item.media isKindOfClass:[OGTorrentTrack class]] && torrentReady)) ? [SSignal single:[NSURL fileURLWithPath:path]] : nil;
        
        [TGShareMenu presentInParentController:strongController menuController:nil buttonTitle:status.item.conversationId != 0 ? TGLocalized(@"SharedMedia.ViewInChat") : nil buttonAction:^
        {
            if (![status.item.key isKindOfClass:[NSNumber class]])
                return;
            
            int32_t messageId = [(NSNumber *)status.item.key intValue];
            [[TGInterfaceManager instance] navigateToConversationWithId:status.item.conversationId conversation:nil performActions:nil atMessage:@{ @"mid": @(messageId), @"useExisting": @true } clearStack:true openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
            
            if (dismiss != nil)
                dismiss();
        } shareAction:shareAction externalShareItemSignal:externalSignal sourceView:strongSourceView sourceRect:sourceRect barButtonItem:nil];
    }]];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation
{
    if (!TGIsPad())
        return interfaceOrientation == UIInterfaceOrientationPortrait;
    
    return [super shouldAutorotateToInterfaceOrientation:interfaceOrientation];
}

- (BOOL)shouldAutorotate
{
    if (!TGIsPad())
        return false;
    
    return [super shouldAutorotate];
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    if (!TGIsPad())
        return UIInterfaceOrientationMaskPortrait;
    
    return [super supportedInterfaceOrientations];
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation
{
    if (!TGIsPad())
        return UIInterfaceOrientationPortrait;
    
    return [super preferredInterfaceOrientationForPresentation];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    
    UIEdgeInsets safeAreaInset = self.controllerSafeAreaInset;
    _view.safeAreaInset = UIEdgeInsetsMake(self.controllerInset.top, safeAreaInset.left, safeAreaInset.bottom, safeAreaInset.right);
#if ONEGRAM_MATERIAL
    _materialView.safeAreaInset = UIEdgeInsetsMake(self.controllerInset.top, safeAreaInset.left, safeAreaInset.bottom, safeAreaInset.right);
#endif
}

@end
