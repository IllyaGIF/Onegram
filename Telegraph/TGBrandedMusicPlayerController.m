#import "OGTorrentAlbum.h"
#import "OGMusicBrowserController.h"
#import "OGMediaBitrateIndicatorView.h"
#import "../OnegramPlatform/OGPlatformInterfaceScale.h"
#import "TGBrandedMusicPlayerController.h"

#import <QuartzCore/QuartzCore.h>

#import "TGMusicPlayerController.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGMusicPlayerPlaylist.h"
#import "TGBrandedPlayerStyle.h"
#import "TGBrandedPlayerStyleEditorView.h"
#import "TGOnegramSettings.h"
#import "TGPlayerStyleEditorPresenter.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Player/OGMusicPlayerScreenView.h"

static NSString *TGBrandedMusicPlayerDurationText(int32_t seconds)
{
    seconds = MAX(0, seconds);
    return [[NSString alloc] initWithFormat:@"%d:%02d", seconds / 60, seconds % 60];
}

static CGFloat TGBrandedMusicPlayerControlsScale(NSInteger size)
{
    if (size == 0)
        return 0.85f;
    return size == 1 ? 1.0f : 1.12f;
}

static NSString *TGBrandedMusicPlayerItemTitle(TGMusicPlayerItem *item)
{
    NSString *title = item.title.length != 0 ? item.title : @"Unknown Track";
    NSString *performer = item.performer.length != 0 ? item.performer : @"Unknown Artist";
    return [[NSString alloc] initWithFormat:@"%@ - %@", performer, title];
}

@interface TGBrandedMusicPlayerController ()
{
    OGMusicPlayerScreenView *_screenView;
    id<SDisposable> _statusDisposable;
    id<SDisposable> _playlistDisposable;
    SMetaDisposable *_actionsDisposable;
    TGMusicPlayerStatus *_status;
    OGMediaBitrateIndicatorView *_bitrateView;
    TGMusicPlayerPlaylist *_playlist;
    NSArray *_orderedItems;
    NSArray *_queuedKeys;
    id<SDisposable> _queueDisposable;
    bool _reversedOrder;
    STimer *_progressTimer;
    bool _scrolledToCurrentItem;
    TGBrandedPlayerStyle *_style;
    TGPlayerStyleEditorPresenter *_editorPresenter;
    SMetaDisposable *_coverDisposable;
    id<NSObject, NSCopying> _coverKey;
    bool _styleUpdateScheduled;
}
@end

@implementation TGBrandedMusicPlayerController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.navigationBarShouldBeHidden = true;
        _actionsDisposable = [[SMetaDisposable alloc] init];
        _coverDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_statusDisposable dispose];
    [_playlistDisposable dispose];
    [_queueDisposable dispose];
    [_actionsDisposable dispose];
    [_coverDisposable dispose];
    [_progressTimer invalidate];
}

- (void)downloadPressed
{
    [TGMusicPlayer toggleDownloadForItem:_status.item];
}

- (void)updateDownload
{
    OGTorrentTrack *track = [TGMusicPlayer manualDownloadForItem:_status.item];
    UIButton *button = _screenView.downloadButton;
    button.hidden = track == nil;
    if (track) {
        bool saving = track.saveProgress != nil;
        [button setTitle:saving ? @"■" : @"↓" forState:UIControlStateNormal];
        button.accessibilityLabel = TGLocalized(saving ? @"OnegramMusic.CancelDownload" : @"OnegramMusic.Download");
    }
    [_screenView setNeedsLayout];
}

- (void)loadView
{
    [super loadView];

    _screenView = [[OGMusicPlayerScreenView alloc] initWithFrame:self.view.bounds theme:[OGTheme brandedTheme]];
    _screenView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _screenView.title = TGLocalized(@"MusicPlayer.WindowTitle");
    _screenView.backTitle = TGLocalized(@"Common.Back");
    [self.view addSubview:_screenView];
    [self applyStyle];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];

    _bitrateView = [[OGMediaBitrateIndicatorView alloc] init];
    _bitrateView.font = [UIFont boldSystemFontOfSize:OGInterfaceFontSize(12.0f)];
    _screenView.progressAccessoryView = _bitrateView;

    __weak TGBrandedMusicPlayerController *weakSelf = self;
    [_screenView.downloadButton addTarget:self action:@selector(downloadPressed) forControlEvents:UIControlEventTouchUpInside];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateDownload) name:OGTorrentAlbumSavesChanged object:nil];
    _screenView.versionsPressed = ^(UIView *view, CGRect rect) { [OGMusicBrowserController presentTrackVersionsFromView:view rect:rect]; };
    _screenView.backPressed = ^
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf dismissWindow];
    };
    _screenView.playPausePressed = ^
    {
        [TGTelegraphInstance.musicPlayer controlPlayPause];
    };
    _screenView.previousPressed = ^
    {
        [TGTelegraphInstance.musicPlayer controlPrevious];
    };
    _screenView.nextPressed = ^
    {
        [TGTelegraphInstance.musicPlayer controlNext];
    };
    _screenView.orderPressed = ^
    {
        [TGTelegraphInstance.musicPlayer controlOrder];
    };
    _screenView.repeatPressed = ^
    {
        [TGTelegraphInstance.musicPlayer controlRepeat];
    };
    _screenView.rowSelected = ^(NSUInteger index)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil && index < strongSelf->_orderedItems.count)
            [TGTelegraphInstance.musicPlayer playMediaFromItem:strongSelf->_orderedItems[index]];
    };
    _screenView.rowLongPressed = ^(NSUInteger index)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf == nil || index >= strongSelf->_orderedItems.count)
            return;
        TGMusicPlayerItem *item = strongSelf->_orderedItems[index];
        if ([item.key isEqual:strongSelf->_status.item.key])
            return;
        [TGMusicPlayerController presentQueueActionForItem:item queued:[strongSelf->_queuedKeys containsObject:item.key] inController:strongSelf];
    };
    _screenView.actionsRequested = ^
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        UIView *displayView = strongSelf->_screenView.displayView;
        __weak UIView *weakDisplayView = displayView;
        [TGMusicPlayerController presentActionsInController:strongSelf statusDisposable:strongSelf->_actionsDisposable sourceView:strongSelf->_screenView sourceRect:^CGRect
        {
            __strong TGBrandedMusicPlayerController *innerSelf = weakSelf;
            __strong UIView *strongDisplayView = weakDisplayView;
            if (innerSelf == nil || strongDisplayView == nil)
                return CGRectZero;
            return [strongDisplayView convertRect:strongDisplayView.bounds toView:innerSelf->_screenView];
        } dismiss:nil];
    };
    _screenView.scrubbingBegan = ^
    {
        [TGTelegraphInstance.musicPlayer controlPause];
    };
    _screenView.scrubbingFinished = ^(CGFloat progress)
    {
        [TGTelegraphInstance.musicPlayer controlSeekToPosition:progress];
        [TGTelegraphInstance.musicPlayer controlPlay];
    };
    _screenView.scrubbingCancelled = ^
    {
        [TGTelegraphInstance.musicPlayer controlPlay];
    };

    _statusDisposable = [[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf setStatus:status];
    }];
    _playlistDisposable = [[TGTelegraphInstance.musicPlayer playlist] startWithNext:^(TGMusicPlayerPlaylist *playlist)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf setPlaylist:playlist];
    }];

    _queueDisposable = [[TGTelegraphInstance.musicPlayer queuedItemKeys] startWithNext:^(NSArray *keys)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_queuedKeys = keys;
            [strongSelf updateRows];
        }
    }];

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)settingsChanged:(NSNotification *)notification
{
    if (_styleUpdateScheduled || ![TGBrandedPlayerStyle affectedByNotification:notification])
        return;
    _styleUpdateScheduled = true;
    __weak TGBrandedMusicPlayerController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [weakSelf applyStyle];
    });
}

- (void)applyStyle
{
    _styleUpdateScheduled = false;
    _style = [TGBrandedPlayerStyle currentStyle];

    OGMusicPlayerScreenStyle *screenStyle = [[OGMusicPlayerScreenStyle alloc] init];
    screenStyle.displayColor = _style.display;
    screenStyle.coverInDisplay = _style.displayCover;
    screenStyle.coverInCenter = _style.center == TGBrandedPlayerCenterCover;
    screenStyle.titleLeading = _style.titleAlign != 0;
    screenStyle.knobHidden = !_style.knob;
    screenStyle.modesHidden = !_style.showModes;
    screenStyle.volumeHidden = !_style.showVolume;
    screenStyle.rowIconHidden = !_style.showRowIcon;
    screenStyle.rowDurationHidden = !_style.showRowDuration;
    screenStyle.controlsScale = TGBrandedMusicPlayerControlsScale(_style.controlsSize);
    _screenView.style = screenStyle;
    [self updateCover];
    [self updateProgress];
}

- (void)updateCover
{
    bool coverShown = _style.displayCover || _style.center == TGBrandedPlayerCenterCover;
    TGMusicPlayerItem *item = coverShown ? _status.item : nil;
    if (TGObjectCompare(item.key, _coverKey))
        return;
    _coverKey = item.key;
    if (item == nil)
    {
        [_coverDisposable setDisposable:nil];
        _screenView.coverImage = nil;
        return;
    }
    __weak TGBrandedMusicPlayerController *weakSelf = self;
    SSignal *artwork = [[TGMusicPlayerItemSignals albumArtForItem:item thumbnail:false] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:TGImageNamed(@"MusicPlayerAlbumArtPlaceholder")];
    }];
    [_coverDisposable setDisposable:[[artwork deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil && [image isKindOfClass:[UIImage class]])
            strongSelf->_screenView.coverImage = image;
    }]];
}

- (UIEdgeInsets)editorSafeAreaInset
{
    UIEdgeInsets safeAreaInset = self.controllerSafeAreaInset;
    return UIEdgeInsetsMake(self.controllerInset.top, safeAreaInset.left, safeAreaInset.bottom, safeAreaInset.right);
}

- (void)presentStyleEditor
{
    if (_editorPresenter != nil || !self.isViewLoaded)
        return;
    TGBrandedPlayerStyleEditorView *editorView = [[TGBrandedPlayerStyleEditorView alloc] initWithPresentation:[TGPresentation current]];
    UIViewAutoresizing autoresizingMask = _screenView.autoresizingMask;
    _screenView.autoresizingMask = UIViewAutoresizingNone;
    _editorPresenter = [[TGPlayerStyleEditorPresenter alloc] initWithContainerView:self.view previewView:_screenView overlayView:nil editorView:editorView];
    _editorPresenter.safeAreaInset = [self editorSafeAreaInset];
    [_editorPresenter setBackdropColor:editorView.palette[OGMaterialPaletteSurfaceLow] borderColor:editorView.palette[OGMaterialPaletteOutlineVariant]];
    __weak TGBrandedMusicPlayerController *weakSelf = self;
    _editorPresenter.elementAtPoint = ^NSString *(CGPoint point)
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return nil;
        switch ([strongSelf->_screenView elementAtPoint:point])
        {
            case OGMusicPlayerScreenElementDisplay:
                return TGBrandedPlayerElementDisplay;
            case OGMusicPlayerScreenElementCenter:
                return TGBrandedPlayerElementCenter;
            case OGMusicPlayerScreenElementControls:
                return TGBrandedPlayerElementControls;
            case OGMusicPlayerScreenElementNone:
                return nil;
        }
        return nil;
    };
    _editorPresenter.didDismiss = ^
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_editorPresenter = nil;
        strongSelf->_screenView.autoresizingMask = autoresizingMask;
    };
    [_editorPresenter present];
}

- (void)layoutControllerForSize:(CGSize)size duration:(NSTimeInterval)duration
{
    [super layoutControllerForSize:size duration:duration];
    [_editorPresenter layout];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self updateProgressTimer];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    [_progressTimer invalidate];
    _progressTimer = nil;
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _screenView.contentInsets = UIEdgeInsetsMake(self.controllerInset.top, 0.0f, self.controllerSafeAreaInset.bottom, 0.0f);
    _editorPresenter.safeAreaInset = [self editorSafeAreaInset];
}

- (void)dismissWindow
{
    UINavigationController *navigationController = self.navigationController;
    if (navigationController == nil)
        return;
    if (navigationController.topViewController == self)
    {
        [navigationController popViewControllerAnimated:true];
        return;
    }
    NSMutableArray *viewControllers = [[NSMutableArray alloc] initWithArray:navigationController.viewControllers];
    [viewControllers removeObject:self];
    [navigationController setViewControllers:viewControllers animated:false];
}

- (void)setPlaylist:(TGMusicPlayerPlaylist *)playlist
{
    if (playlist.voice)
    {
        [self dismissWindow];
        return;
    }

    _playlist = playlist;
    [self updateRows];
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerStatus *previousStatus = _status;
    _status = status;

    if (status.item == nil)
    {
        if (previousStatus.item != nil)
            [self dismissWindow];
        return;
    }

    bool downloaded = status.downloadedStatus.downloaded && !previousStatus.downloadedStatus.downloaded;
    if (downloaded)
        _coverKey = nil;
    [self updateCover];

    if (![status.item.key isEqual:previousStatus.item.key])
    {
        [self updateDownload];
        _screenView.trackTitle = TGBrandedMusicPlayerItemTitle(status.item);
        _bitrateView.mediaBitrate = [TGMusicPlayer mediaBitrateForItem:status.item];
        _bitrateView.rateProvider = ^double
        {
            return [TGTelegraphInstance.musicPlayer currentStreamDownloadRate];
        };
    }

    if (status.item != previousStatus.item || status.duration != previousStatus.duration)
        _screenView.formatTitle = [TGMusicPlayer formatForStatus:status];
    _screenView.paused = status.paused;
    _screenView.controlsEnabled = status.downloadedStatus.playable;

    switch (status.orderType)
    {
        case TGMusicPlayerOrderTypeOldestFirst:
            _screenView.order = OGMusicPlayerScreenOrderNormal;
            break;
        case TGMusicPlayerOrderTypeNewestFirst:
            _screenView.order = OGMusicPlayerScreenOrderReversed;
            break;
        case TGMusicPlayerOrderTypeShuffle:
            _screenView.order = OGMusicPlayerScreenOrderShuffled;
            break;
    }

    switch (status.repeatType)
    {
        case TGMusicPlayerRepeatTypeNone:
            _screenView.repeat = OGMusicPlayerScreenRepeatNone;
            break;
        case TGMusicPlayerRepeatTypeAll:
            _screenView.repeat = OGMusicPlayerScreenRepeatAll;
            break;
        case TGMusicPlayerRepeatTypeOne:
        case TGMusicPlayerRepeatTypeOnce:
            _screenView.repeat = OGMusicPlayerScreenRepeatOne;
            break;
    }

    if ((status.orderType == TGMusicPlayerOrderTypeNewestFirst) != _reversedOrder)
        [self updateRows];

    [self updateProgress];
    [self updateProgressTimer];
    [self scrollToCurrentItemIfNeeded];
}

- (void)updateRows
{
    _reversedOrder = _status.orderType == TGMusicPlayerOrderTypeNewestFirst;
    NSArray *items = _playlist.items;
    _orderedItems = _reversedOrder ? [[items reverseObjectEnumerator] allObjects] : items;

    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:_orderedItems.count];
    for (TGMusicPlayerItem *item in _orderedItems)
    {
        OGMusicPlayerScreenRow *row = [[OGMusicPlayerScreenRow alloc] init];
        row.title = TGBrandedMusicPlayerItemTitle(item);
        NSUInteger queuePosition = [_queuedKeys indexOfObject:item.key];
        NSString *durationText = TGBrandedMusicPlayerDurationText(item.duration);
        row.durationText = queuePosition == NSNotFound ? durationText : [[NSString alloc] initWithFormat:@"%@ · %@", [TGMusicPlayerController queueLabelForPosition:queuePosition + 1], durationText];
        [rows addObject:row];
    }
    _screenView.rows = rows;
    [self scrollToCurrentItemIfNeeded];
}

- (void)scrollToCurrentItemIfNeeded
{
    if (_scrolledToCurrentItem || _status.item == nil || _orderedItems.count == 0)
        return;

    NSUInteger index = 0;
    for (TGMusicPlayerItem *item in _orderedItems)
    {
        if ([item.key isEqual:_status.item.key])
        {
            _scrolledToCurrentItem = true;
            [_screenView scrollToRowAtIndex:index animated:false];
            return;
        }
        index++;
    }
}

- (void)updateProgress
{
    TGMusicPlayerStatus *status = _status;
    if (status == nil || _screenView.scrubbing)
        return;

    CGFloat offset = status.offset;
    if (!status.paused && status.duration > FLT_EPSILON)
        offset = MIN(1.0f, status.offset + (CGFloat)((CACurrentMediaTime() - status.timestamp) / status.duration));

    bool playable = status.downloadedStatus.playable;
    [_screenView setProgress:playable ? offset : status.downloadedStatus.progress knobVisible:playable];
    _screenView.trackSubtitle = [self timeTextForOffset:offset];
}

- (NSString *)timeTextForOffset:(CGFloat)offset
{
    int32_t duration = (int32_t)_status.duration;
    int32_t elapsed = (int32_t)(offset * _status.duration);
    switch (_style.time)
    {
        case TGBrandedPlayerTimeRemaining:
            return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramPlayerStyle.RemainingTimeFormat"), TGBrandedMusicPlayerDurationText(duration - elapsed)];
        case TGBrandedPlayerTimeBoth:
            return [[NSString alloc] initWithFormat:@"%@ / %@", TGBrandedMusicPlayerDurationText(elapsed), TGBrandedMusicPlayerDurationText(duration)];
        case TGBrandedPlayerTimeElapsed:
            break;
    }
    return [[NSString alloc] initWithFormat:TGLocalized(@"MusicPlayer.ElapsedTime"), TGBrandedMusicPlayerDurationText(elapsed)];
}

- (void)updateProgressTimer
{
    bool running = _status != nil && (!_status.paused || _status.downloadedStatus.downloading) && self.isViewLoaded && self.view.window != nil;
    if (!running)
    {
        [_progressTimer invalidate];
        _progressTimer = nil;
        return;
    }
    if (_progressTimer != nil)
        return;

    __weak TGBrandedMusicPlayerController *weakSelf = self;
    _progressTimer = [[STimer alloc] initWithTimeout:0.25 repeat:true completion:^
    {
        __strong TGBrandedMusicPlayerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf updateProgress];
    } queue:[SQueue mainQueue]];
    [_progressTimer start];
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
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

@end
