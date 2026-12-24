#import "TGModernGalleryVideoItemView.h"
#import "TGOnegramSettings.h"
#import "TGOnegramSubtitles.h"
#import "TGDatabase.h"
#import "TGSharedMediaCacheSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
#import <MediaPlayer/MediaPlayer.h>
#else
#import <AVFoundation/AVFoundation.h>
#endif

#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"

#import "TGModernGalleryVideoItem.h"

#import "TGVideoDownloadActor.h"

#import "TGModernGalleryVideoScrubbingInterfaceView.h"
#import "TGModernGalleryRotationGestureRecognizer.h"
#import "TGModernGalleryVideoFooterView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryVideoView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryVideoContentView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryDefaultFooterView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGDoubleTapGestureRecognizer.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGObserverProxy.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageImageViewOverlayView.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

#import "TGDownloadManager.h"

#import "TGAudioSessionManager.h"

#import "TGPreparedLocalDocumentMessage.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import <objc/message.h>

static void *TGOnegramGalleryVolumeContext = &TGOnegramGalleryVolumeContext;
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

@interface TGModernGalleryVideoItemView () <TGDoubleTapGestureRecognizerDelegate, ASWatcher>
{
    UIView *_containerView;
    TGModernGalleryVideoContentView *_contentView;
    UIView *_playerView;
    TGModernGalleryVideoView *_videoView;
    
    CGFloat _playerLayerRotation;
    NSUInteger _currentLoopCount;
    
    TGModernButton *_actionButton;
    TGMessageImageViewOverlayView *_progressView;
    
    bool _mediaAvailable;
    bool _downloading;
    int32_t _transactionId;
    
    TGModernGalleryVideoScrubbingInterfaceView *_scrubbingInterfaceView;
    TGModernGalleryVideoFooterView *_footerView;
    
    NSTimer *_positionTimer;
    NSTimer *_videoFlickerTimer;
    
    TGObserverProxy *_didPlayToEndObserver;
    
    NSTimeInterval _duration;
    
    SMetaDisposable *_currentAudioSession;
    bool _autoplayAfterDownload;
    bool _ogObservingVolume;
    NSString *_ogVideoPath;
    id _ogPictureInPictureController;
    id _ogDocumentController;
    TGOnegramSubtitles *_ogExternalSubtitles;
    UILabel *_ogSubtitleLabel;
    id _ogSubtitlePicker;
    int32_t _ogSubtitleGeneration;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    NSTimeInterval _legacyPlaybackPosition;
    NSDate *_legacyPlaybackStartDate;
    bool _legacyIgnoringFinish;
#endif
}

@property (nonatomic, strong) ASHandle *actionHandle;

@property (nonatomic) bool isPlaying;
@property (nonatomic) bool isScrubbing;

- (void)og_updateSubtitleText:(NSTimeInterval)time;

@end

@implementation TGModernGalleryVideoItemView

- (UIImage *)playButtonImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        const CGFloat diameter = 50.0f;
        
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        
        const CGFloat width = 20.0f;
        const CGFloat height = width + 4.0f;
        const CGFloat offset = 3.0f;
        
        CGContextSetBlendMode(context, kCGBlendModeCopy);
        
        CGContextSetFillColorWithColor(context, UIColorRGBA(0xffffffff, 1.0f).CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, diameter, diameter));
        
        CGContextBeginPath(context);
        CGContextMoveToPoint(context, offset + CGFloor((diameter - width) / 2.0f), CGFloor((diameter - height) / 2.0f));
        CGContextAddLineToPoint(context, offset + CGFloor((diameter - width) / 2.0f) + width, CGFloor(diameter / 2.0f));
        CGContextAddLineToPoint(context, offset + CGFloor((diameter - width) / 2.0f), CGFloor((diameter + height) / 2.0f));
        CGContextClosePath(context);
        CGContextSetFillColorWithColor(context, UIColorRGBA(0x727272, 1.0f).CGColor);
        CGContextFillPath(context);
        
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        _currentAudioSession = [[SMetaDisposable alloc] init];
        
        _containerView = [[TGModernGalleryVideoContentView alloc] initWithFrame:(CGRect){CGPointZero, frame.size}];
        [self addSubview:_containerView];
        
        TGDoubleTapGestureRecognizer *recognizer = [[TGDoubleTapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTapGesture:)];
        recognizer.consumeSingleTap = true;
        recognizer.avoidControls = true;
        [self addGestureRecognizer:recognizer];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(og_applicationDidEnterBackground:) name:@"UIApplicationDidEnterBackgroundNotification" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(og_applicationWillResignActive:) name:@"UIApplicationWillResignActiveNotification" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(og_audioRouteChanged:) name:@"AVAudioSessionRouteChangeNotification" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(og_audioInterrupted:) name:@"AVAudioSessionInterruptionNotification" object:nil];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (iosMajorVersion() >= 4)
            [self addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(og_frameLongPress:)]];
        if (iosMajorVersion() >= 9)
        {
            UISwipeGestureRecognizer *pipSwipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(og_pictureInPictureSwipe:)];
            pipSwipe.direction = UISwipeGestureRecognizerDirectionUp;
            pipSwipe.numberOfTouchesRequired = 2;
            [self addGestureRecognizer:pipSwipe];
        }
#endif
        
        _contentView = [[TGModernGalleryVideoContentView alloc] init];
        [_containerView addSubview:_contentView];
        
        _imageView = [[TGImageView alloc] init];
        _imageView.contentMode = UIViewContentModeScaleToFill;
        [_contentView addSubview:_imageView];
        
        _playerView = [[UIView alloc] init];
        [_contentView addSubview:_playerView];
        
        _actionButton = [[TGModernButton alloc] initWithFrame:(CGRect){CGPointZero, {50.0f, 50.0f}}];
        _actionButton.modernHighlight = true; 
        
        CGFloat circleDiameter = 50.0f;
        static UIImage *highlightImage = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            UIGraphicsBeginImageContextWithOptions(CGSizeMake(circleDiameter, circleDiameter), false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            CGContextSetFillColorWithColor(context, UIColorRGBA(0x000000, 0.4f).CGColor);
            CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, circleDiameter, circleDiameter));
            highlightImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        });
        
        _actionButton.highlightImage = highlightImage;
        
        _progressView = [[TGMessageImageViewOverlayView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 50.0f, 50.0f)];
        _progressView.userInteractionEnabled = false;
        [_actionButton addSubview:_progressView];
        
        [_actionButton addTarget:self action:@selector(playPressed) forControlEvents:UIControlEventTouchUpInside];
        
        _contentView.button = _actionButton;
        [_contentView addSubview:_actionButton];
        
        _scrubbingInterfaceView = [[TGModernGalleryVideoScrubbingInterfaceView alloc] init];
        __weak TGModernGalleryVideoItemView *weakSelf = self;
        _scrubbingInterfaceView.scrubbingBegan = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf pausePressed];
                [strongSelf setIsScrubbing:true];
            }
        };
        _scrubbingInterfaceView.scrubbingChanged = ^(CGFloat position)
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
                [strongSelf seekToPlaybackPosition:strongSelf->_duration * position];
#else
                NSTimeInterval positionSeconds = CMTimeGetSeconds(strongSelf.player.currentItem.duration) * position;
                [strongSelf.player.currentItem seekToTime:CMTimeMake((int64_t)(positionSeconds * 1000.0), 1000.0)];
#endif
            }
        };
        _scrubbingInterfaceView.scrubbingCancelled = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf setIsScrubbing:false];
                [strongSelf play];
            }
        };
        _scrubbingInterfaceView.scrubbingFinished = ^(CGFloat position)
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
                [strongSelf seekToPlaybackPosition:strongSelf->_duration * position];
#else
                NSTimeInterval positionSeconds = CMTimeGetSeconds(strongSelf.player.currentItem.duration) * position;
                [strongSelf.player.currentItem seekToTime:CMTimeMake((int64_t)(positionSeconds * 1000.0), 1000.0)];
#endif
                
                [strongSelf setIsScrubbing:false];
                [strongSelf play];
            }
        };
        
        _footerView = [[TGModernGalleryVideoFooterView alloc] init];
        _footerView.playPressed = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            [strongSelf playPressed];
        };
        _footerView.pausePressed = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            [strongSelf pausePressed];
        };
        _footerView.backwardPressed = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            [strongSelf backwardPressed];
        };
        _footerView.forwardPressed = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            [strongSelf forwardPressed];
        };
        
        TGModernGalleryRotationGestureRecognizer *rotationRecognizer = [[TGModernGalleryRotationGestureRecognizer alloc] initWithTarget:self action:@selector(rotationGesture:)];
        rotationRecognizer.cancelsTouchesInView = false;
        [self addGestureRecognizer:rotationRecognizer];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:@"UIApplicationDidEnterBackgroundNotification" object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:@"UIApplicationWillResignActiveNotification" object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:@"AVAudioSessionRouteChangeNotification" object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:@"AVAudioSessionInterruptionNotification" object:nil];
    [self stop];
    
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
    
    [_currentAudioSession dispose];
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    CGAffineTransform transform = _containerView.transform;
    _containerView.transform = CGAffineTransformIdentity;
    _containerView.frame = (CGRect){CGPointZero, frame.size};
    _containerView.transform = transform;
    
    _contentView.frame = (CGRect){CGPointZero, frame.size};
}

- (void)prepareForRecycle
{
    [super prepareForRecycle];
    
    [ActionStageInstance() removeWatcher:self];
    
    [self cleanupCurrentPlayer];
    
    _currentLoopCount = 0;
    
    [_imageView reset];
    
    [_videoFlickerTimer invalidate];
    _videoFlickerTimer = nil;
    
    _videoView.alpha = 1.0f;
    
    [_positionTimer invalidate];
    _positionTimer = nil;
    
    _playerLayerRotation = 0.0f;
    _containerView.transform = CGAffineTransformIdentity;
    _actionButton.transform = CGAffineTransformIdentity;
    
    self.isPlaying = false;
    _autoplayAfterDownload = false;
    
    if ([self footerView] == _footerView)
        [self footerView].hidden = true;
}

- (void)cleanupCurrentPlayer
{
    [self stop];
    
    _videoDimensions = CGSizeZero;
    
    [_imageView reset];
}

- (void)stop
{
    if (_player != nil)
    {
        _didPlayToEndObserver = nil;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
        _legacyIgnoringFinish = true;
        [_player stop];
        _legacyPlaybackPosition = 0.0;
        _legacyPlaybackStartDate = nil;
#else
        [self og_stopVolumeObserving];
        if (_ogPictureInPictureController != nil && [_ogPictureInPictureController respondsToSelector:@selector(stopPictureInPicture)])
            ((void (*)(id, SEL))objc_msgSend)(_ogPictureInPictureController, @selector(stopPictureInPicture));
        _ogPictureInPictureController = nil;
        [_player pause];
        [_player replaceCurrentItemWithPlayerItem:nil];
#endif
        _player = nil;
    }
    
    if (_videoView != nil)
    {
        SMetaDisposable *currentAudioSession = _currentAudioSession;
        if (currentAudioSession)
        {
            _videoView.deallocBlock = ^
            {
                [[SQueue concurrentDefaultQueue] dispatch:^
                {
                    [currentAudioSession setDisposable:nil];
                }];
            };
        }
        [_videoView cleanupPlayer];
        [_videoView removeFromSuperview];
        _videoView = nil;
    }
    
    [_positionTimer invalidate];
    _positionTimer = nil;
    
    self.isPlaying = false;
    [self updatePosition:false forceZero:true];
}

- (void)stopForOutTransition
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_player != nil && _videoView != nil && iosMajorVersion() >= 8)
    {
        [_player pause];
        
        UIView *snapshotView = [_videoView snapshotViewAfterScreenUpdates:false];
        [_videoView.superview insertSubview:snapshotView aboveSubview:_videoView];
    }
#endif
    
    [_actionButton removeFromSuperview];
    [self stop];
}

- (void)_joinDownload
{
    id media = ((TGModernGalleryVideoItem *)self.item).media;
    if (media == nil)
        return;
    
    if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
        TGVideoMediaAttachment *videoAttachment = media;
        [ActionStageInstance() dispatchOnStageQueue:^
        {
            NSString *url = [videoAttachment.videoInfo urlWithQuality:1 actualQuality:NULL actualSize:NULL];
            NSString *path = [[NSString alloc] initWithFormat:@"/as/media/video/(%@)", url];
            if ([ActionStageInstance() requestActorStateNow:path])
            {
                TGDispatchOnMainThread(^
                {
                    _downloading = true;
                    [self setProgressVisible:true value:0.0f animated:false];
                });
                
                [ActionStageInstance() requestActor:path options:nil watcher:self];
            }
        }];
    } else if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
        TGDocumentMediaAttachment *document = media;
        [ActionStageInstance() dispatchOnStageQueue:^
        {
            NSString *path = [NSString stringWithFormat:@"/tg/media/document/(%d:%" PRId64 ":%@)", document.datacenterId, document.documentId, document.documentUri.length != 0 ? document.documentUri : @""];
            
            if ([ActionStageInstance() requestActorStateNow:path])
            {
                TGDispatchOnMainThread(^
                {
                    _downloading = true;
                    [self setProgressVisible:true value:0.0f animated:false];
                });
                
                [ActionStageInstance() requestActor:path options:@{@"documentAttachment": document} watcher:self];
            }
        }];
    }
}

- (void)_cancelDownload
{
    [ActionStageInstance() removeWatcher:self];
    
    id media = ((TGModernGalleryVideoItem *)self.item).media;
    
    if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
        TGDocumentMediaAttachment *document = media;
        
        if (document.documentId != 0) {
            id itemId = [[TGMediaId alloc] initWithType:3 itemId:document.documentId];
            [[TGDownloadManager instance] cancelItem:itemId];
        } else if (document.localDocumentId != 0 && document.documentUri.length != 0) {
            id itemId = [[TGMediaId alloc] initWithType:3 itemId:document.localDocumentId];
            [[TGDownloadManager instance] cancelItem:itemId];
        }
    } else if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
        TGVideoMediaAttachment *videoAttachment = media;
        
        id itemId = [[TGMediaId alloc] initWithType:1 itemId:videoAttachment.videoId];
        [[TGDownloadManager instance] cancelItem:itemId];
    }
    
    TGDispatchOnMainThread(^
    {
        _downloading = false;
        [self setProgressVisible:false value:0.0f animated:false];
    });
}

- (void)_requestDownload
{
    id media = ((TGModernGalleryVideoItem *)self.item).media;
    
    if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
        TGDocumentMediaAttachment *document = media;
        NSString *path = [NSString stringWithFormat:@"/tg/media/document/(%d:%" PRId64 ":%@)", document.datacenterId, document.documentId, document.documentUri.length != 0 ? document.documentUri : @""];
        [ActionStageInstance() requestActor:path options:@{@"documentAttachment": document} watcher:self];
    } else if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
        TGVideoMediaAttachment *videoAttachment = media;
        NSString *url = [videoAttachment.videoInfo urlWithQuality:1 actualQuality:NULL actualSize:NULL];
        
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
        dict[@"videoAttachment"] = videoAttachment;
        if (((TGModernGalleryVideoItem *)self.item).videoDownloadArguments != nil)
            dict[@"additionalOptions"] = ((TGModernGalleryVideoItem *)self.item).videoDownloadArguments;
        
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/as/media/video/(%@)", url] options:dict watcher:self];
    }
    
    TGDispatchOnMainThread(^
    {
        _downloading = true;
        [self setProgressVisible:true value:0.0f animated:false];
    });
}

- (void)setItem:(TGModernGalleryVideoItem *)item synchronously:(bool)synchronously
{
    _transactionId++;
    _ogSubtitleGeneration++;
    _ogExternalSubtitles = nil;
    [self og_updateSubtitleText:0.0];
    
    [super setItem:item synchronously:synchronously];
    
    [self cleanupCurrentPlayer];
    
    if ([self footerView] == _footerView)
        [self footerView].hidden = true;
    
    CGSize dimensions = CGSizeZero;
    NSTimeInterval duration = 0.0;
    NSString *videoPath = nil;
    
    id media = ((TGModernGalleryVideoItem *)self.item).media;
    
    if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
        TGVideoMediaAttachment *videoAttachment = media;
        dimensions = videoAttachment.dimensions;
        duration = videoAttachment.duration;
        videoPath = [TGVideoDownloadActor localPathForVideoUrl:[videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL]];
    } else if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
        TGDocumentMediaAttachment *document = media;
        dimensions = document.pictureSize;
        for (id attribute in document.attributes) {
            if ([attribute isKindOfClass:[TGDocumentAttributeVideo class]]) {
                duration = ((TGDocumentAttributeVideo *)attribute).duration;
            }
        }
        NSString *documentPath = document.localDocumentId != 0 ? [TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:document.localDocumentId version:document.version] : [TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:document.documentId version:document.version];
        NSString *legacyVideoFilePath = [documentPath stringByAppendingPathComponent:[document safeFileName]];
        videoPath = legacyVideoFilePath;
        if (![videoPath.pathExtension isEqualToString:@"mp4"] && ![videoPath.pathExtension isEqualToString:@"mp4"]) {
            NSString *movPath = [videoPath stringByAppendingString:@".mov"];
            [[NSFileManager defaultManager] linkItemAtPath:movPath toPath:[document safeFileName] error:NULL];
            videoPath = movPath;
        }
    }
    
    _footerView.duration = duration;
    [_scrubbingInterfaceView setDuration:duration currentTime:0.0 isPlaying:false isPlayable:false animated:false];
    
    if (videoPath != nil)
    {
        _videoDimensions = dimensions;
        
        _duration = duration;
        
        [_imageView loadUri:item.previewUri withOptions:@{TGImageViewOptionSynchronous: @(synchronously)}];
        
        int32_t transactionId = _transactionId;
        __weak TGModernGalleryVideoItemView *weakSelf = self;
        dispatch_block_t checkMediaAvailability = ^
        {
            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                if ([[NSFileManager defaultManager] fileExistsAtPath:videoPath isDirectory:NULL])
                {
                    TGDispatchOnMainThread(^
                    {
                        if (strongSelf->_transactionId == transactionId)
                            [strongSelf setMediaAvailable:true];
                    });
                }
                else
                {
                    TGDispatchOnMainThread(^
                    {
                        if (strongSelf->_transactionId == transactionId)
                        {
                            [strongSelf setMediaAvailable:false];
                            [strongSelf _joinDownload];
                        }
                    });
                }
            }
        };
        
        if (synchronously)
            checkMediaAvailability();
        else
            [ActionStageInstance() dispatchOnStageQueue:checkMediaAvailability];
        
        [self layoutSubviews];
    }
}

- (void)setMediaAvailable:(bool)mediaAvailable
{
    _mediaAvailable = mediaAvailable;
    
    if (_mediaAvailable)
        [_progressView setPlay];
    else
        [_progressView setDownload];
}

- (void)play
{
    [self playPressed];
}

- (void)loadAndPlay
{
    if (!_mediaAvailable)
        _autoplayAfterDownload = true;
    
    [self playPressed];
}

- (void)_willPlay
{
}

- (void)hidePlayButton
{
    _actionButton.hidden = true;
}

- (void)playPressed
{
    if (_mediaAvailable)
    {
        [self _willPlay];
        
        CGSize dimensions = CGSizeZero;
        NSTimeInterval duration = 0.0;
        NSString *videoPath = nil;
        
        id media = ((TGModernGalleryVideoItem *)self.item).media;
        
        if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
            TGVideoMediaAttachment *videoAttachment = media;
            dimensions = videoAttachment.dimensions;
            duration = videoAttachment.duration;
            videoPath = [TGVideoDownloadActor localPathForVideoUrl:[videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL]];
        } else if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
            TGDocumentMediaAttachment *document = media;
            dimensions = document.pictureSize;
            for (id attribute in document.attributes) {
                if ([attribute isKindOfClass:[TGDocumentAttributeVideo class]]) {
                    duration = ((TGDocumentAttributeVideo *)attribute).duration;
                }
            }
            NSString *documentPath = document.localDocumentId != 0 ? [TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:document.localDocumentId version:document.version] : [TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:document.documentId version:document.version];
            NSString *legacyVideoFilePath = [documentPath stringByAppendingPathComponent:[document safeFileName]];
            videoPath = legacyVideoFilePath;
            if (![videoPath.pathExtension isEqualToString:@"mp4"] && ![videoPath.pathExtension isEqualToString:@"mp4"]) {
                NSString *movPath = [videoPath stringByAppendingString:@".mov"];
                [[NSFileManager defaultManager] linkItemAtPath:movPath toPath:[document safeFileName] error:NULL];
                videoPath = movPath;
            }
        }
        
        if (_player == nil)
        {
            if (videoPath != nil)
            {
                _videoDimensions = dimensions;
                
                __weak TGModernGalleryVideoItemView *weakSelf = self;
                SMetaDisposable *currentAudioSession = _currentAudioSession;
                [[SQueue concurrentDefaultQueue] dispatch:^
                {
                    [currentAudioSession setDisposable:[[TGAudioSessionManager instance] requestSessionWithType:TGAudioSessionTypePlayVideo interrupted:^
                    {
                        TGDispatchOnMainThread(^
                        {
                            __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
                            if (strongSelf != nil)
                                [strongSelf pausePressed];
                        });
                    }]];
                }];
                
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
                _legacyPlaybackPosition = 0.0;
                _legacyIgnoringFinish = false;
                _player = [[MPMoviePlayerController alloc] initWithContentURL:[NSURL fileURLWithPath:videoPath]];
                _player.movieControlMode = MPMovieControlModeDefault;
                _player.scalingMode = MPMovieScalingModeAspectFit;
                _didPlayToEndObserver = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(playerItemDidPlayToEndTime:) name:MPMoviePlayerPlaybackDidFinishNotification object:_player];
#else
                _player = [[AVPlayer alloc] initWithURL:[NSURL fileURLWithPath:videoPath]];
                _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
                _ogVideoPath = videoPath;
                [self og_applyInitialMute];
                _didPlayToEndObserver = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(playerItemDidPlayToEndTime:) name:AVPlayerItemDidPlayToEndTimeNotification object:[_player currentItem]];
                
                if (_videoView != nil)
                    [_videoView removeFromSuperview];
                
                _videoView = [[TGModernGalleryVideoView alloc] initWithFrame:_playerView.bounds player:_player];
                _videoView.frame = _playerView.bounds;
                _videoView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                if (_videoDimensions.width > FLT_EPSILON && _videoDimensions.height > FLT_EPSILON) {
                    _videoView.playerLayer.videoGravity = AVLayerVideoGravityResize;
                } else {
                    _videoView.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
                }
                
                _videoView.playerLayer.opaque = false;
                _videoView.playerLayer.backgroundColor = nil;
                [_playerView addSubview:_videoView];
                [self og_setupPictureInPicture];
                _videoView.alpha = 0.0f;
                _videoFlickerTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(videoFlickerTimerEvent) interval:0.1 repeat:false];
#endif
                
                self.isPlaying = true;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
                _legacyPlaybackStartDate = [NSDate date];
#endif
                [_player play];
                
                _positionTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(positionTimerEvent) interval:0.25 repeat:true];
                [self positionTimerEvent];
                
                [self layoutSubviews];
                
                if ([self footerView] == _footerView)
                    [self footerView].hidden = false;
                [self setDefaultFooterHidden:true];
            }
        }
        else
        {
            self.isPlaying = true;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
            _legacyIgnoringFinish = false;
            _player.initialPlaybackTime = _legacyPlaybackPosition;
            _legacyPlaybackStartDate = [NSDate date];
#endif
            [_player play];
            
            [_positionTimer invalidate];
            _positionTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(positionTimerEvent) interval:0.25 repeat:true];
            [self positionTimerEvent];
        }
    }
    else if (_downloading)
        [self _cancelDownload];
    else
        [self _requestDownload];
}

- (void)setDefaultFooterHidden:(bool)hidden
{
    if ([[self defaultFooterView] respondsToSelector:@selector(setContentHidden:)])
        [[self defaultFooterView] setContentHidden:hidden];
    else
        [self defaultFooterView].hidden = hidden;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
- (NSTimeInterval)currentPlaybackPosition
{
    NSTimeInterval position = _legacyPlaybackPosition;
    if (_legacyPlaybackStartDate != nil && self.isPlaying)
        position += -[_legacyPlaybackStartDate timeIntervalSinceNow];
    if (_duration > DBL_EPSILON)
        position = MIN(position, _duration);
    return MAX(0.0, position);
}

- (void)seekToPlaybackPosition:(NSTimeInterval)position
{
    if (_duration > DBL_EPSILON)
        position = MIN(position, _duration);
    _legacyPlaybackPosition = MAX(0.0, position);
    if (_player == nil)
        return;

    bool resume = self.isPlaying;
    _legacyIgnoringFinish = true;
    [_player stop];
    _player.initialPlaybackTime = _legacyPlaybackPosition;
    if (resume)
    {
        _legacyIgnoringFinish = false;
        _legacyPlaybackStartDate = [NSDate date];
        [_player play];
    }
}
#endif

- (void)pausePressed
{
    self.isPlaying = false;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    _legacyPlaybackPosition = [self currentPlaybackPosition];
    _legacyPlaybackStartDate = nil;
    _legacyIgnoringFinish = true;
    [_player stop];
#else
    [_player pause];
#endif
    
    [_positionTimer invalidate];
    _positionTimer = nil;
    
    [self updatePosition:false forceZero:false];
    
    _actionButton.hidden = true;
}

+ (NSTimeInterval)og_seekInterval
{
    static const NSTimeInterval intervals[] = {5.0, 10.0, 15.0, 30.0};
    NSInteger index = [TGOnegramSettings integerForKey:TGOnegramSettingMediaSeekInterval];
    if (index < 0 || index > 3)
        index = 2;
    return intervals[index];
}

- (void)og_seekBy:(NSTimeInterval)delta
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    [self seekToPlaybackPosition:MAX(0.0, MIN(_duration, [self currentPlaybackPosition] + delta))];
#else
    if (self.player.currentItem == nil)
        return;
    NSTimeInterval duration = CMTimeGetSeconds(self.player.currentItem.duration);
    NSTimeInterval positionSeconds = MAX(0.0, CMTimeGetSeconds(self.player.currentItem.currentTime) + delta);
    if (!isnan(duration) && duration > 0.0)
        positionSeconds = MIN(duration, positionSeconds);
    [self.player.currentItem seekToTime:CMTimeMake((int64_t)(positionSeconds * 1000.0), 1000)];
#endif
}

- (void)backwardPressed
{
    [self og_seekBy:-[TGModernGalleryVideoItemView og_seekInterval]];
}

- (void)forwardPressed
{
    [self og_seekBy:[TGModernGalleryVideoItemView og_seekInterval]];
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
- (UIImage *)og_currentFrame
{
    AVPlayerItem *item = self.player.currentItem;
    if (item.asset == nil)
        return nil;
    AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:item.asset];
    generator.appliesPreferredTrackTransform = true;
    if ([generator respondsToSelector:@selector(setRequestedTimeToleranceBefore:)])
    {
        generator.requestedTimeToleranceBefore = kCMTimeZero;
        generator.requestedTimeToleranceAfter = kCMTimeZero;
    }
    NSError *error = nil;
    CGImageRef imageRef = [generator copyCGImageAtTime:item.currentTime actualTime:NULL error:&error];
    if (imageRef == NULL)
    {
        TGLog(@"[Onegram] frame capture failed: %@", error);
        return nil;
    }
    UIImage *image = [UIImage imageWithCGImage:imageRef];
    CGImageRelease(imageRef);
    return image;
}

- (bool)og_playerSupportsMuting
{
    return [_player respondsToSelector:@selector(setMuted:)] && [_player respondsToSelector:@selector(isMuted)];
}

- (void)og_applyInitialMute
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingMediaVideoStartMuted] || ![self og_playerSupportsMuting])
        return;
    _player.muted = true;
    [self og_startVolumeObserving];
}

- (void)og_startVolumeObserving
{
    AVAudioSession *session = [AVAudioSession sharedInstance];
    if (_ogObservingVolume || ![session respondsToSelector:@selector(outputVolume)])
        return;
    [session addObserver:self forKeyPath:@"outputVolume" options:0 context:TGOnegramGalleryVolumeContext];
    _ogObservingVolume = true;
}

- (void)og_stopVolumeObserving
{
    if (!_ogObservingVolume)
        return;
    [[AVAudioSession sharedInstance] removeObserver:self forKeyPath:@"outputVolume" context:TGOnegramGalleryVolumeContext];
    _ogObservingVolume = false;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context != TGOnegramGalleryVolumeContext)
    {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    __weak TGModernGalleryVideoItemView *weakSelf = self;
    TGDispatchOnMainThread(^
    {
        __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf og_stopVolumeObserving];
        if ([strongSelf og_playerSupportsMuting])
            strongSelf->_player.muted = false;
    });
}

- (Class)og_pictureInPictureClass
{
    Class pipClass = NSClassFromString(@"AVPictureInPictureController");
    if (pipClass == nil || ![pipClass respondsToSelector:@selector(isPictureInPictureSupported)])
        return nil;
    if (!((BOOL (*)(id, SEL))objc_msgSend)(pipClass, @selector(isPictureInPictureSupported)))
        return nil;
    return pipClass;
}

- (void)og_setupPictureInPicture
{
    Class pipClass = [self og_pictureInPictureClass];
    if (pipClass == nil || _videoView.playerLayer == nil)
        return;
    id controller = ((id (*)(id, SEL, id))objc_msgSend)([pipClass alloc], @selector(initWithPlayerLayer:), _videoView.playerLayer);
    if (controller == nil)
        return;
    SEL automaticSelector = NSSelectorFromString(@"setCanStartPictureInPictureAutomaticallyFromInline:");
    if ([controller respondsToSelector:automaticSelector])
        ((void (*)(id, SEL, BOOL))objc_msgSend)(controller, automaticSelector, [TGOnegramSettings boolForKey:TGOnegramSettingMediaVideoAutoPiP]);
    _ogPictureInPictureController = controller;
}

- (bool)og_pictureInPictureActive
{
    return _ogPictureInPictureController != nil && ((BOOL (*)(id, SEL))objc_msgSend)(_ogPictureInPictureController, @selector(isPictureInPictureActive));
}

- (void)og_pictureInPictureSwipe:(UISwipeGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateEnded || ![TGOnegramSettings boolForKey:TGOnegramSettingMediaPiPSwipe] || [self og_pictureInPictureActive])
        return;
    if (_ogPictureInPictureController == nil)
        [self og_setupPictureInPicture];
    [self og_togglePictureInPicture];
}

- (void)og_togglePictureInPicture
{
    if (_ogPictureInPictureController == nil)
        return;
    if ([self og_pictureInPictureActive])
        ((void (*)(id, SEL))objc_msgSend)(_ogPictureInPictureController, @selector(stopPictureInPicture));
    else
    {
        if (!_isPlaying)
            [self playPressed];
        ((void (*)(id, SEL))objc_msgSend)(_ogPictureInPictureController, @selector(startPictureInPicture));
    }
}

- (AVMediaSelectionGroup *)og_subtitleGroup
{
    AVAsset *asset = _player.currentItem.asset;
    if (![asset respondsToSelector:@selector(mediaSelectionGroupForMediaCharacteristic:)])
        return nil;
    AVMediaSelectionGroup *group = [asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
    return group.options.count != 0 ? group : nil;
}

- (void)og_applyExternalSubtitlesData:(NSData *)data
{
    TGOnegramSubtitles *subtitles = [TGOnegramSubtitles subtitlesWithData:data];
    if (subtitles == nil)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGallery.SubtitlesInvalid") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    AVMediaSelectionGroup *group = [self og_subtitleGroup];
    if (group != nil)
        [_player.currentItem selectMediaOption:nil inMediaSelectionGroup:group];
    _ogExternalSubtitles = subtitles;
    [self updatePosition:false forceZero:false];
}

- (void)og_loadChatSubtitleFiles:(void (^)(NSArray *files))completion
{
    id item = self.item;
    int64_t peerId = [item respondsToSelector:@selector(peerId)] ? ((int64_t (*)(id, SEL))objc_msgSend)(item, @selector(peerId)) : 0;
    if (peerId == 0)
    {
        completion(@[]);
        return;
    }
    [TGDatabaseInstance() cachedMediaForPeerId:peerId itemType:TGSharedMediaCacheItemTypeFile limit:2048 important:false completion:^(NSArray *messages, __unused bool indexDownloaded)
    {
        NSMutableArray *files = [[NSMutableArray alloc] init];
        NSMutableSet *seenPaths = [[NSMutableSet alloc] init];
        for (TGMessage *message in messages)
        {
            for (id attachment in message.mediaAttachments)
            {
                if (![attachment isKindOfClass:[TGDocumentMediaAttachment class]])
                    continue;
                TGDocumentMediaAttachment *document = attachment;
                if (![TGOnegramSubtitles isSubtitleFileName:document.fileName])
                    continue;
                NSString *directory = document.documentId != 0 ? [TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:document.documentId version:document.version] : [TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:document.localDocumentId version:document.version];
                NSString *path = [directory stringByAppendingPathComponent:[document safeFileName]];
                if (path.length == 0 || [seenPaths containsObject:path] || ![[NSFileManager defaultManager] fileExistsAtPath:path])
                    continue;
                [seenPaths addObject:path];
                [files addObject:@{@"title": document.fileName ?: path.lastPathComponent, @"path": path}];
                if (files.count >= 8)
                    break;
            }
            if (files.count >= 8)
                break;
        }
        TGDispatchOnMainThread(^
        {
            completion(files);
        });
    } buildIndex:false isCancelled:nil];
}

- (bool)og_documentPickerAvailable
{
    return OGPlatformSupportsDocumentPicker();
}

- (void)og_presentSubtitleFilePicker
{
    Class pickerClass = NSClassFromString(@"UIDocumentPickerViewController");
    if (pickerClass == nil || !OGPlatformSupportsDocumentPicker())
        return;
    UIViewController *presenter = self.window.rootViewController;
    while (presenter.presentedViewController != nil)
        presenter = presenter.presentedViewController;
    if (presenter == nil)
        return;
    id picker = ((id (*)(id, SEL, NSArray *, NSInteger))objc_msgSend)([pickerClass alloc], NSSelectorFromString(@"initWithDocumentTypes:inMode:"), @[@"public.data", @"public.text"], 0);
    if (picker == nil)
        return;
    _ogSubtitlePicker = picker;
    ((void (*)(id, SEL, id))objc_msgSend)(picker, NSSelectorFromString(@"setDelegate:"), self);
    [presenter presentViewController:picker animated:true completion:nil];
}

- (void)og_pickedSubtitleURL:(NSURL *)url
{
    _ogSubtitlePicker = nil;
    if (url == nil)
        return;
    bool accessing = [url respondsToSelector:NSSelectorFromString(@"startAccessingSecurityScopedResource")] && ((BOOL (*)(id, SEL))objc_msgSend)(url, NSSelectorFromString(@"startAccessingSecurityScopedResource"));
    NSData *data = [[NSData alloc] initWithContentsOfURL:url];
    if (accessing)
        ((void (*)(id, SEL))objc_msgSend)(url, NSSelectorFromString(@"stopAccessingSecurityScopedResource"));
    [self og_applyExternalSubtitlesData:data];
}

- (void)documentPicker:(id)__unused controller didPickDocumentAtURL:(NSURL *)url
{
    [self og_pickedSubtitleURL:url];
}

- (void)documentPicker:(id)__unused controller didPickDocumentsAtURLs:(NSArray *)urls
{
    [self og_pickedSubtitleURL:urls.firstObject];
}

- (void)documentPickerWasCancelled:(id)__unused controller
{
    _ogSubtitlePicker = nil;
}

- (void)og_presentSubtitleOptions
{
    __weak TGModernGalleryVideoItemView *weakSelf = self;
    int32_t generation = _ogSubtitleGeneration;
    [self og_loadChatSubtitleFiles:^(NSArray *files)
    {
        __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_ogSubtitleGeneration == generation)
            [strongSelf og_presentSubtitleOptionsWithChatFiles:files];
    }];
}

- (void)og_presentSubtitleOptionsWithChatFiles:(NSArray *)chatFiles
{
    AVMediaSelectionGroup *group = [self og_subtitleGroup];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGallery.SubtitlesOff") action:@"off"]];
    for (NSUInteger fileIndex = 0; fileIndex < chatFiles.count; fileIndex++)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:chatFiles[fileIndex][@"title"] action:[[NSString alloc] initWithFormat:@"file:%d", (int)fileIndex]]];
    if ([self og_documentPickerAvailable])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGallery.SubtitlesChooseFile") action:@"pick"]];
    NSInteger index = 0;
    for (AVMediaSelectionOption *option in group.options)
    {
        NSString *displayName = [option respondsToSelector:NSSelectorFromString(@"displayName")] ? [option valueForKey:@"displayName"] : nil;
        NSString *title = [displayName isKindOfClass:[NSString class]] && displayName.length != 0 ? displayName : [[NSString alloc] initWithFormat:@"%d", (int)(index + 1)];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:title action:[[NSString alloc] initWithFormat:@"%d", (int)index]]];
        index++;
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    if (actions.count == 2 && group == nil)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGallery.SubtitlesNone") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    __weak TGModernGalleryVideoItemView *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramGallery.Subtitles") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
        if (strongSelf == nil || [action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"pick"])
        {
            [strongSelf og_presentSubtitleFilePicker];
            return;
        }
        if ([action hasPrefix:@"file:"])
        {
            NSInteger fileIndex = [[action substringFromIndex:5] integerValue];
            if (fileIndex >= 0 && fileIndex < (NSInteger)chatFiles.count)
                [strongSelf og_applyExternalSubtitlesData:[[NSData alloc] initWithContentsOfFile:chatFiles[fileIndex][@"path"]]];
            return;
        }
        if ([action isEqualToString:@"off"])
        {
            strongSelf->_ogExternalSubtitles = nil;
            [strongSelf og_updateSubtitleText:0.0];
        }
        AVMediaSelectionGroup *currentGroup = [strongSelf og_subtitleGroup];
        if (currentGroup == nil)
            return;
        if (![action isEqualToString:@"off"])
        {
            strongSelf->_ogExternalSubtitles = nil;
            [strongSelf og_updateSubtitleText:0.0];
        }
        AVMediaSelectionOption *option = nil;
        if (![action isEqualToString:@"off"])
        {
            NSInteger optionIndex = [action integerValue];
            if (optionIndex >= 0 && optionIndex < (NSInteger)currentGroup.options.count)
                option = currentGroup.options[optionIndex];
        }
        [strongSelf->_player.currentItem selectMediaOption:option inMediaSelectionGroup:currentGroup];
    } target:self] showInView:self];
}

- (void)og_openInExternalPlayer
{
    if (_ogVideoPath.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:_ogVideoPath])
        return;
    NSString *path = _ogVideoPath;
    if (path.pathExtension.length == 0)
    {
        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:@"onegram-open"];
        [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:NULL];
        NSString *linkedPath = [directory stringByAppendingPathComponent:@"video.mp4"];
        [[NSFileManager defaultManager] removeItemAtPath:linkedPath error:NULL];
        NSError *error = nil;
        if (![[NSFileManager defaultManager] linkItemAtPath:path toPath:linkedPath error:&error] && ![[NSFileManager defaultManager] copyItemAtPath:path toPath:linkedPath error:&error])
        {
            TGLog(@"[Onegram] external player link failed: %@", error);
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGallery.Failed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            return;
        }
        path = linkedPath;
    }
    if (_isPlaying)
        [self pausePressed];
    Class documentControllerClass = NSClassFromString(@"UIDocumentInteractionController");
    _ogDocumentController = documentControllerClass == nil ? nil : ((id (*)(id, SEL, NSURL *))objc_msgSend)(documentControllerClass, NSSelectorFromString(@"interactionControllerWithURL:"), [NSURL fileURLWithPath:path]);
    if (_ogDocumentController == nil || !((BOOL (*)(id, SEL, CGRect, UIView *, BOOL))objc_msgSend)(_ogDocumentController, NSSelectorFromString(@"presentOpenInMenuFromRect:inView:animated:"), self.bounds, self, YES))
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGallery.NoExternalPlayer") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)og_frameLongPress:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan || self.player.currentItem == nil)
        return;
    __weak TGModernGalleryVideoItemView *weakSelf = self;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGallery.CopyFrame") action:@"copy"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGallery.SaveFrame") action:@"save"]];
    if ([self og_playerSupportsMuting])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:_player.muted ? TGLocalized(@"OnegramGallery.SoundOn") : TGLocalized(@"OnegramGallery.SoundOff") action:@"mute"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGallery.Subtitles") action:@"subtitles"]];
    if (_ogPictureInPictureController != nil)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[self og_pictureInPictureActive] ? TGLocalized(@"OnegramGallery.StopPiP") : TGLocalized(@"OnegramGallery.StartPiP") action:@"pip"]];
    if (_ogVideoPath.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramGallery.OpenExternal") action:@"external"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGModernGalleryVideoItemView *strongSelf = weakSelf;
        if (strongSelf == nil || [action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"mute"])
        {
            [strongSelf og_stopVolumeObserving];
            strongSelf->_player.muted = !strongSelf->_player.muted;
            return;
        }
        if ([action isEqualToString:@"subtitles"])
        {
            [strongSelf og_presentSubtitleOptions];
            return;
        }
        if ([action isEqualToString:@"pip"])
        {
            [strongSelf og_togglePictureInPicture];
            return;
        }
        if ([action isEqualToString:@"external"])
        {
            [strongSelf og_openInExternalPlayer];
            return;
        }
        UIImage *frame = [strongSelf og_currentFrame];
        if (frame == nil)
        {
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGallery.Failed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            return;
        }
        if ([action isEqualToString:@"copy"])
            [UIPasteboard generalPasteboard].image = frame;
        else
            UIImageWriteToSavedPhotosAlbum(frame, nil, NULL, NULL);
        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
        [progressWindow dismissWithSuccess];
    } target:self] showInView:self];
}
#endif

- (void)og_applicationDidEnterBackground:(NSNotification *)__unused notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if ([self og_pictureInPictureActive])
        return;
#endif
    if (_isPlaying && [TGOnegramSettings boolForKey:TGOnegramSettingMediaPauseVideoOnMinimize])
        [self pausePressed];
}

- (void)og_applicationWillResignActive:(NSNotification *)__unused notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if ([self og_pictureInPictureActive])
        return;
#endif
    if (_isPlaying && [TGOnegramSettings boolForKey:TGOnegramSettingMediaPauseVideoOnMinimize])
        [self pausePressed];
}

- (void)og_audioRouteChanged:(NSNotification *)notification
{
    NSNumber *reason = notification.userInfo[@"AVAudioSessionRouteChangeReasonKey"];
    if (![reason isKindOfClass:[NSNumber class]] || [reason unsignedIntegerValue] != 2)
        return;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (self->_isPlaying && [TGOnegramSettings boolForKey:TGOnegramSettingMediaPauseVideoOnMinimize])
            [self pausePressed];
    });
}

- (void)og_audioInterrupted:(NSNotification *)notification
{
    NSNumber *type = notification.userInfo[@"AVAudioSessionInterruptionTypeKey"];
    if (![type isKindOfClass:[NSNumber class]] || [type unsignedIntegerValue] != 1)
        return;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (self->_isPlaying)
            [self pausePressed];
    });
}

- (void)playerItemDidPlayToEndTime:(NSNotification *)notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    if (_legacyIgnoringFinish)
        return;
#endif
    _currentLoopCount++;
    
    if ([self shouldLoopVideo:_currentLoopCount])
    {
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
        _legacyPlaybackPosition = 0.0;
        _legacyPlaybackStartDate = [NSDate date];
        _player.initialPlaybackTime = 0.0;
        [_player play];
#else
        AVPlayerItem *p = [notification object];
        [p seekToTime:kCMTimeZero];
#endif
    }
    else
    {
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
        _legacyPlaybackPosition = 0.0;
        _legacyPlaybackStartDate = nil;
#else
        [_player pause];
        AVPlayerItem *p = [notification object];
        [p seekToTime:kCMTimeZero];
#endif
        
        [_positionTimer invalidate];
        _positionTimer = nil;
        
        self.isPlaying = false;
        [self updatePosition:false forceZero:true];
    }
}

- (bool)shouldLoopVideo:(NSUInteger)__unused currentLoopCount
{
    return false;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    if (_videoDimensions.width > FLT_EPSILON && _videoDimensions.height > FLT_EPSILON)
    {
        CGSize fittedSize = TGFitSize(TGFillSize(_videoDimensions, self.bounds.size), self.bounds.size);
        
        CGFloat normalizedRotation = CGFloor(_playerLayerRotation / (CGFloat)M_PI) * (CGFloat)M_PI;
        
        if (ABS(_playerLayerRotation - normalizedRotation) > FLT_EPSILON)
        {
            fittedSize = TGFitSize(TGFillSize(_videoDimensions, CGSizeMake(self.bounds.size.height, self.bounds.size.width)), CGSizeMake(self.bounds.size.height, self.bounds.size.width));
        }
        
        CGRect playerFrame = CGRectMake(CGFloor((self.bounds.size.width - fittedSize.width) / 2.0f), CGFloor((self.bounds.size.height - fittedSize.height) / 2.0f), fittedSize.width, fittedSize.height);
        CGRect playerBounds = playerFrame;
        
        if (!CGRectEqualToRect(_imageView.frame, playerBounds))
        {
            _playerView.frame = playerBounds;
            _videoView.frame = (CGRect){CGPointZero, playerBounds.size};
            _imageView.frame = playerBounds;
        }
    }
    else
    {
        CGSize fittedSize = self.bounds.size;
        
        CGRect playerFrame = CGRectMake(CGFloor((self.bounds.size.width - fittedSize.width) / 2.0f), CGFloor((self.bounds.size.height - fittedSize.height) / 2.0f), fittedSize.width, fittedSize.height);
        CGRect playerBounds = playerFrame;
        
        if (!CGRectEqualToRect(_imageView.frame, playerBounds))
        {
            _playerView.frame = playerBounds;
            _videoView.frame = (CGRect){CGPointZero, playerBounds.size};
            _imageView.frame = playerBounds;
        }
    }
}

- (UIView *)footerView
{
    return _footerView;
}

- (CGFloat)normalizeAngle:(CGFloat)angle
{
    return angle;
    
}

- (void)rotationGesture:(UIRotationGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateChanged)
    {
        _containerView.transform = CGAffineTransformMakeRotation([self normalizeAngle:_playerLayerRotation + [recognizer rotation]]);
        _actionButton.transform = CGAffineTransformMakeRotation(-[self normalizeAngle:_playerLayerRotation + [recognizer rotation]]);
    }
    else if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        CGFloat tempAngle = [self normalizeAngle:_playerLayerRotation + [recognizer rotation]];
        CGFloat angle = CGFloor(tempAngle / (CGFloat)M_2_PI) * (CGFloat)M_2_PI;
        
        _playerLayerRotation = CGFloor((angle + (CGFloat)M_PI_4) / (CGFloat)M_PI_2) * (CGFloat)M_PI_2;
        
        [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
        {
            _containerView.transform = CGAffineTransformMakeRotation(_playerLayerRotation);
            _actionButton.transform = CGAffineTransformMakeRotation(-_playerLayerRotation);
            [self layoutSubviews];
        } completion:nil];
    }
    else if (recognizer.state == UIGestureRecognizerStateFailed)
    {
        [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
        {
            _containerView.transform = CGAffineTransformMakeRotation(_playerLayerRotation);
            _actionButton.transform = CGAffineTransformMakeRotation(-_playerLayerRotation);
            [self layoutSubviews];
        } completion:nil];
    }
}

- (void)setIsPlaying:(bool)isPlaying
{
    _isPlaying = isPlaying;
    
    _actionButton.hidden = _isPlaying || _isScrubbing;
    _footerView.isPlaying = _isPlaying;
}

- (void)setIsScrubbing:(bool)isScrubbing
{
    _isScrubbing = isScrubbing;
    
    _actionButton.hidden = _isPlaying || _isScrubbing;
}

- (void)videoFlickerTimerEvent
{
    [_videoFlickerTimer invalidate];
    _videoFlickerTimer = nil;
    
    _videoView.alpha = 1.0f;
}

- (void)positionTimerEvent
{
    [self updatePosition:true forceZero:false];
}

- (void)og_updateSubtitleText:(NSTimeInterval)time
{
    NSString *text = [_ogExternalSubtitles textAtTime:time];
    if (text.length == 0)
    {
        _ogSubtitleLabel.hidden = true;
        return;
    }
    if (_ogSubtitleLabel == nil)
    {
        _ogSubtitleLabel = [[UILabel alloc] init];
        _ogSubtitleLabel.backgroundColor = [UIColor clearColor];
        _ogSubtitleLabel.textColor = [UIColor whiteColor];
        _ogSubtitleLabel.font = [UIFont boldSystemFontOfSize:OGInterfaceFontSize(17.0f)];
        _ogSubtitleLabel.numberOfLines = 0;
        _ogSubtitleLabel.textAlignment = NSTextAlignmentCenter;
        _ogSubtitleLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.9f];
        _ogSubtitleLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        _ogSubtitleLabel.userInteractionEnabled = false;
        [self addSubview:_ogSubtitleLabel];
    }
    _ogSubtitleLabel.hidden = false;
    if (![_ogSubtitleLabel.text isEqualToString:text])
        _ogSubtitleLabel.text = text;
    CGFloat width = self.bounds.size.width - 32.0f;
    CGSize size = [_ogSubtitleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    size.width = MIN(width, ceil(size.width));
    size.height = ceil(size.height);
    _ogSubtitleLabel.frame = CGRectMake(floor((self.bounds.size.width - size.width) / 2.0f), self.bounds.size.height - 104.0f - size.height, size.width, size.height);
    [self bringSubviewToFront:_ogSubtitleLabel];
}

- (void)updatePosition:(bool)animated forceZero:(bool)forceZero
{
    NSTimeInterval duration = _duration;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    NSTimeInterval currentTime = forceZero ? 0.0 : [self currentPlaybackPosition];
#else
    NSTimeInterval actualDuration = CMTimeGetSeconds(_player.currentItem.duration);
    if (actualDuration > 0.1f)
        duration = actualDuration;
    NSTimeInterval currentTime = forceZero ? 0.0 : CMTimeGetSeconds(_player.currentItem.currentTime);
#endif
    [_scrubbingInterfaceView setDuration:duration currentTime:currentTime isPlaying:_isPlaying isPlayable:_player != nil animated:animated];
    [self og_updateSubtitleText:currentTime];
}

- (void)doubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        if (recognizer.doubleTapped)
        {
            if (_player != nil)
            {
                bool forward = [recognizer locationInView:self].x > self.bounds.size.width / 2.0f;
                NSTimeInterval interval = [TGModernGalleryVideoItemView og_seekInterval];
                [self og_seekBy:forward ? interval : -interval];
            }
        }
        else
        {
            id<TGModernGalleryItemViewDelegate> delegate = self.delegate;
            if ([delegate respondsToSelector:@selector(itemViewDidRequestInterfaceShowHide:)])
                [delegate itemViewDidRequestInterfaceShowHide:self];
        }
    }
}

- (UIView *)transitionView
{
    return _contentView;
}

- (CGRect)transitionViewContentRect
{
    return [_contentView convertRect:_playerView.bounds fromView:_playerView];
}

- (void)setFocused:(bool)isFocused
{
    if (!isFocused)
    {
        if ([self footerView] == _footerView)
            [self footerView].hidden = true;
        [self setDefaultFooterHidden:false];
    }
}

- (void)setIsVisible:(bool)isVisible
{
    [super setIsVisible:isVisible];
    
    if (!isVisible && _player != nil)
        [self stop];
}

- (void)setProgressVisible:(bool)progressVisible value:(float)value animated:(bool)animated
{
    if (progressVisible)
        [_progressView setProgress:value cancelEnabled:true animated:animated];
    else if (_mediaAvailable)
        [_progressView setPlay];
    else
        [_progressView setDownload];
}

- (void)actorMessageReceived:(NSString *)path messageType:(NSString *)messageType message:(id)message
{
    if ([path hasPrefix:@"/as/media/video/"] || [path hasPrefix:@"/tg/media/document/"])
    {
        if ([messageType isEqualToString:@"progress"])
        {
            float progress = [message floatValue];
            TGDispatchOnMainThread(^
            {
                [self setProgressVisible:true value:progress animated:true];
            });
        }
    }
}

- (void)actorCompleted:(int)status path:(NSString *)path result:(id)__unused result
{
    if ([path hasPrefix:@"/as/media/video/"] || [path hasPrefix:@"/tg/media/document/"])
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            if (status == ASStatusSuccess)
            {
                _downloading = false;
                _mediaAvailable = true;
                
                [self setProgressVisible:false value:1.0f animated:false];
                
                [_imageView loadUri:((TGModernGalleryVideoItem *)self.item).previewUri withOptions:@{TGImageViewOptionKeepCurrentImageAsPlaceholder: @true}];
                
                if (_autoplayAfterDownload)
                {
                    _autoplayAfterDownload = false;
                    [self playPressed];
                }
            }
            else
            {
                _downloading = false;
                _autoplayAfterDownload = false;
                [self setProgressVisible:false value:0.0f animated:false];
            }
        });
    }
}

@end
