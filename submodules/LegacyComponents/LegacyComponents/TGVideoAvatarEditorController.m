#import "TGVideoAvatarEditorController.h"
#import "TGProgressSpinnerView.h"

#import "LegacyComponentsInternal.h"

#import "TGFont.h"
#import "TGImageUtils.h"
#import "TGMediaAsset.h"
#import "TGMediaAssetImageSignals.h"
#import "TGMediaPickerGalleryVideoScrubber.h"
#import "TGPhotoToolbarView.h"
#import "TGTimerTarget.h"
#import "TGVideoEditAdjustments.h"

#if !defined(ONEGRAM_ARMV6) && __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000

#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

static const NSTimeInterval TGVideoAvatarMaximumDuration = 9.9;
static const NSTimeInterval TGVideoAvatarCoverHoldDuration = 1.0;
static const CGFloat TGVideoAvatarCoverSide = 640.0f;
static const CGFloat TGVideoAvatarCoverPreviewSide = 34.0f;
static const CGFloat TGVideoAvatarToolbarHeight = 44.0f;
static const CGFloat TGVideoAvatarPromptHeight = 24.0f;
static const CGFloat TGVideoAvatarScrubberHeight = 68.0f;
static const CGFloat TGVideoAvatarMaximumZoom = 4.0f;

@interface TGVideoAvatarPlayerView : UIView

@end

@implementation TGVideoAvatarPlayerView

+ (Class)layerClass
{
    return [AVPlayerLayer class];
}

@end

@interface TGVideoAvatarEditorController () <UIScrollViewDelegate, TGMediaPickerGalleryVideoScrubberDelegate, TGMediaPickerGalleryVideoScrubberDataSource>
{
    TGMediaAsset *_asset;
    AVAsset *_videoAsset;
    CGSize _videoDimensions;
    NSTimeInterval _videoDuration;
    NSTimeInterval _coverTimestamp;
    
    UIScrollView *_scrollView;
    TGVideoAvatarPlayerView *_playerView;
    UIView *_dimmingView;
    CAShapeLayer *_dimmingLayer;
    TGActivityIndicatorView *_activityIndicator;
    TGMediaPickerGalleryVideoScrubber *_scrubberView;
    UILabel *_promptLabel;
    UIImageView *_coverPreviewView;
    TGPhotoToolbarView *_toolbarView;
    
    AVPlayer *_player;
    NSTimer *_positionTimer;
    AVAssetImageGenerator *_thumbnailGenerator;
    AVAssetImageGenerator *_coverPreviewGenerator;
    AVAssetImageGenerator *_coverGenerator;
    id<SDisposable> _assetDisposable;
    
    CGRect _cropFrame;
    CGFloat _baseScale;
    NSInteger _pauseGeneration;
    bool _scrubberLoaded;
    bool _finishing;
}

@end

@implementation TGVideoAvatarEditorController

+ (bool)isAvailable
{
    return iosMajorVersion() >= 5;
}

- (instancetype)initWithContext:(id<LegacyComponentsContext>)context asset:(TGMediaAsset *)asset
{
    self = [super initWithContext:context];
    if (self != nil)
    {
        _asset = asset;
        self.automaticallyManageScrollViewInsets = false;
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_assetDisposable dispose];
    [_positionTimer invalidate];
    [_player pause];
    [_thumbnailGenerator cancelAllCGImageGeneration];
    [_coverPreviewGenerator cancelAllCGImageGeneration];
    [_coverGenerator cancelAllCGImageGeneration];
    _scrollView.delegate = nil;
}

- (bool)navigationBarShouldBeHidden
{
    return true;
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
}

- (void)loadView
{
    [super loadView];
    
    self.view.backgroundColor = [UIColor blackColor];
    self.view.clipsToBounds = true;
    
    _scrollView = [[UIScrollView alloc] init];
    _scrollView.delegate = self;
    _scrollView.showsHorizontalScrollIndicator = false;
    _scrollView.showsVerticalScrollIndicator = false;
    _scrollView.alwaysBounceHorizontal = true;
    _scrollView.alwaysBounceVertical = true;
    _scrollView.maximumZoomScale = TGVideoAvatarMaximumZoom;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    if (iosMajorVersion() >= 11)
        _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
#endif
    [self.view addSubview:_scrollView];
    
    _playerView = [[TGVideoAvatarPlayerView alloc] init];
    [_scrollView addSubview:_playerView];
    
    _dimmingView = [[UIView alloc] init];
    _dimmingView.userInteractionEnabled = false;
    [self.view addSubview:_dimmingView];
    
    _dimmingLayer = [CAShapeLayer layer];
    _dimmingLayer.fillRule = kCAFillRuleEvenOdd;
    _dimmingLayer.fillColor = [UIColor colorWithWhite:0.0f alpha:0.7f].CGColor;
    [_dimmingView.layer addSublayer:_dimmingLayer];
    
    _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    [_activityIndicator startAnimating];
    [self.view addSubview:_activityIndicator];
    
    _scrubberView = [[TGMediaPickerGalleryVideoScrubber alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.frame.size.width, TGVideoAvatarScrubberHeight)];
    _scrubberView.dataSource = self;
    _scrubberView.delegate = self;
    _scrubberView.maximumLength = TGVideoAvatarMaximumDuration;
    _scrubberView.hidden = true;
    [self.view addSubview:_scrubberView];
    
    _promptLabel = [[UILabel alloc] init];
    _promptLabel.backgroundColor = [UIColor clearColor];
    _promptLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.6f];
    _promptLabel.font = TGSystemFontOfSize(13.0f);
    _promptLabel.textAlignment = NSTextAlignmentCenter;
    _promptLabel.adjustsFontSizeToFitWidth = true;
    _promptLabel.text = self.coverPrompt;
    _promptLabel.hidden = true;
    [self.view addSubview:_promptLabel];
    
    _toolbarView = [[TGPhotoToolbarView alloc] initWithBackButton:TGPhotoEditorBackButtonCancel doneButton:TGPhotoEditorDoneButtonCheck solidBackground:false];
    [_toolbarView setDoneButtonEnabled:false animated:false];
    __weak TGVideoAvatarEditorController *weakSelf = self;
    _toolbarView.cancelPressed = ^
    {
        __strong TGVideoAvatarEditorController *strongSelf = weakSelf;
        [strongSelf.navigationController popViewControllerAnimated:true];
    };
    _toolbarView.donePressed = ^
    {
        __strong TGVideoAvatarEditorController *strongSelf = weakSelf;
        [strongSelf finishEditing];
    };
    [self.view addSubview:_toolbarView];
    
    _coverPreviewView = [[UIImageView alloc] init];
    _coverPreviewView.contentMode = UIViewContentModeScaleAspectFill;
    _coverPreviewView.clipsToBounds = true;
    _coverPreviewView.layer.cornerRadius = TGVideoAvatarCoverPreviewSide / 2.0f;
    [self.view addSubview:_coverPreviewView];
    
    [self loadVideoAsset];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pausePlayback];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self startPlayback];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self updateLayout];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self updateLayout];
}

- (void)updateLayout
{
    if (![self isViewLoaded])
        return;
    CGSize size = self.view.bounds.size;
    UIEdgeInsets safeArea = self.controllerSafeAreaInset;
    CGFloat statusHeight = MAX(20.0f, safeArea.top);
    CGFloat contentWidth = size.width - safeArea.left - safeArea.right;
    
    CGFloat toolbarY = size.height - safeArea.bottom - TGVideoAvatarToolbarHeight;
    _toolbarView.frame = CGRectMake(safeArea.left, toolbarY, contentWidth, TGVideoAvatarToolbarHeight);
    _coverPreviewView.frame = CGRectMake(CGFloor((size.width - TGVideoAvatarCoverPreviewSide) / 2.0f), toolbarY + CGFloor((TGVideoAvatarToolbarHeight - TGVideoAvatarCoverPreviewSide) / 2.0f), TGVideoAvatarCoverPreviewSide, TGVideoAvatarCoverPreviewSide);
    _promptLabel.frame = CGRectMake(safeArea.left + 8.0f, toolbarY - TGVideoAvatarPromptHeight, contentWidth - 16.0f, TGVideoAvatarPromptHeight);
    
    CGRect scrubberFrame = CGRectMake(safeArea.left, CGRectGetMinY(_promptLabel.frame) - TGVideoAvatarScrubberHeight, contentWidth, TGVideoAvatarScrubberHeight);
    bool scrubberWidthChanged = ABS(scrubberFrame.size.width - _scrubberView.frame.size.width) > FLT_EPSILON;
    _scrubberView.frame = scrubberFrame;
    
    CGRect areaFrame = CGRectMake(0.0f, 0.0f, size.width, CGRectGetMinY(scrubberFrame));
    CGFloat cropSide = CGFloor(MIN(contentWidth, areaFrame.size.height - statusHeight));
    CGRect cropFrame = CGRectMake(CGFloor((size.width - cropSide) / 2.0f), statusHeight + CGFloor((areaFrame.size.height - statusHeight - cropSide) / 2.0f), cropSide, cropSide);
    _activityIndicator.center = CGPointMake(CGRectGetMidX(cropFrame), CGRectGetMidY(cropFrame));
    
    if (!CGRectEqualToRect(cropFrame, _cropFrame) || !CGRectEqualToRect(areaFrame, _scrollView.frame))
    {
        _cropFrame = cropFrame;
        _dimmingView.frame = areaFrame;
        UIBezierPath *path = [UIBezierPath bezierPathWithRect:_dimmingView.bounds];
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:cropFrame]];
        _dimmingLayer.path = path.CGPath;
        
        CGRect cropRect = [self videoCropRect];
        _scrollView.zoomScale = 1.0f;
        _scrollView.frame = areaFrame;
        _scrollView.contentInset = UIEdgeInsetsMake(cropFrame.origin.y, cropFrame.origin.x, areaFrame.size.height - CGRectGetMaxY(cropFrame), areaFrame.size.width - CGRectGetMaxX(cropFrame));
        [self layoutVideoWithCropRect:cropRect];
    }
    
    if (_videoAsset != nil && (scrubberWidthChanged || !_scrubberLoaded))
        [self reloadScrubber];
}

- (void)layoutVideoWithCropRect:(CGRect)cropRect
{
    CGFloat shortSide = MIN(_videoDimensions.width, _videoDimensions.height);
    if (shortSide < 1.0f || _cropFrame.size.width < 1.0f)
        return;
    
    _baseScale = _cropFrame.size.width / shortSide;
    CGSize contentSize = CGSizeMake(_videoDimensions.width * _baseScale, _videoDimensions.height * _baseScale);
    _playerView.frame = CGRectMake(0.0f, 0.0f, contentSize.width, contentSize.height);
    _scrollView.contentSize = contentSize;
    
    if (cropRect.size.width < 1.0f)
        cropRect = CGRectMake((_videoDimensions.width - shortSide) / 2.0f, (_videoDimensions.height - shortSide) / 2.0f, shortSide, shortSide);
    CGFloat zoom = MAX(1.0f, MIN(TGVideoAvatarMaximumZoom, shortSide / cropRect.size.width));
    _scrollView.zoomScale = zoom;
    _scrollView.contentOffset = CGPointMake(cropRect.origin.x * _baseScale * zoom - _cropFrame.origin.x, cropRect.origin.y * _baseScale * zoom - _cropFrame.origin.y);
}

- (CGRect)videoCropRect
{
    CGFloat scale = _baseScale * _scrollView.zoomScale;
    if (scale < FLT_EPSILON)
        return CGRectZero;
    CGPoint offset = _scrollView.contentOffset;
    UIEdgeInsets inset = _scrollView.contentInset;
    CGFloat side = MIN(_cropFrame.size.width / scale, MIN(_videoDimensions.width, _videoDimensions.height));
    CGFloat x = MAX(0.0f, MIN(_videoDimensions.width - side, (offset.x + inset.left) / scale));
    CGFloat y = MAX(0.0f, MIN(_videoDimensions.height - side, (offset.y + inset.top) / scale));
    return CGRectMake(CGFloor(x), CGFloor(y), CGFloor(side), CGFloor(side));
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)__unused scrollView
{
    return _playerView;
}

- (void)loadVideoAsset
{
    __weak TGVideoAvatarEditorController *weakSelf = self;
    _assetDisposable = [[[[TGMediaAssetImageSignals avAssetForVideoAsset:_asset allowNetworkAccess:true] filter:^bool(id value)
    {
        return [value isKindOfClass:[AVAsset class]];
    }] mapToSignal:^SSignal *(AVAsset *videoAsset)
    {
        return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
        {
            [videoAsset loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^
            {
                TGDispatchOnMainThread(^
                {
                    [subscriber putNext:videoAsset];
                    [subscriber putCompletion];
                });
            }];
            return nil;
        }];
    }] startWithNext:^(AVAsset *videoAsset)
    {
        [weakSelf setVideoAsset:videoAsset];
    } error:^(__unused id error)
    {
        TGDispatchOnMainThread(^
        {
            [weakSelf videoLoadingFailed];
        });
    } completed:nil];
}

- (void)videoLoadingFailed
{
    [_activityIndicator stopAnimating];
}

- (void)setVideoAsset:(AVAsset *)videoAsset
{
    AVAssetTrack *track = [videoAsset tracksWithMediaType:AVMediaTypeVideo].count == 0 ? nil : [[videoAsset tracksWithMediaType:AVMediaTypeVideo] objectAtIndex:0];
    NSTimeInterval duration = CMTimeGetSeconds(videoAsset.duration);
    CGSize dimensions = CGRectApplyAffineTransform((CGRect){CGPointZero, track.naturalSize}, track.preferredTransform).size;
    if (track == nil || !(duration > 0.0) || MIN(dimensions.width, dimensions.height) < 1.0f)
    {
        [self videoLoadingFailed];
        return;
    }
    
    _videoAsset = videoAsset;
    _videoDuration = duration;
    _videoDimensions = dimensions;
    
    AVMutableComposition *silentVideo = [AVMutableComposition composition];
    AVMutableCompositionTrack *silentTrack = [silentVideo addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid];
    [silentTrack insertTimeRange:CMTimeRangeMake(kCMTimeZero, videoAsset.duration) ofTrack:track atTime:kCMTimeZero error:NULL];
    silentTrack.preferredTransform = track.preferredTransform;
    
    AVPlayerItem *playerItem = [AVPlayerItem playerItemWithAsset:silentVideo];
    _player = [AVPlayer playerWithPlayerItem:playerItem];
    _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    ((AVPlayerLayer *)_playerView.layer).player = _player;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerItemDidPlayToEnd:) name:AVPlayerItemDidPlayToEndTimeNotification object:playerItem];
    
    [_activityIndicator stopAnimating];
    [self layoutVideoWithCropRect:CGRectZero];
    [_toolbarView setDoneButtonEnabled:true animated:true];
    _scrubberView.hidden = false;
    _promptLabel.hidden = false;
    [self reloadScrubber];
    [self updatePlaybackEnd];
    [self setCoverTimestamp:0.0];
    [self startPlayback];
}

- (void)reloadScrubber
{
    if (_scrubberView.frame.size.width < 1.0f)
        return;
    bool firstLoad = !_scrubberLoaded;
    _scrubberLoaded = true;
    _scrubberView.allowsTrimming = _videoDuration >= TGVideoEditMinimumTrimmableDuration;
    if (firstLoad)
    {
        _scrubberView.trimStartValue = 0.0;
        _scrubberView.trimEndValue = MIN(_videoDuration, TGVideoAvatarMaximumDuration);
        [_scrubberView setTrimApplied:_videoDuration > TGVideoAvatarMaximumDuration];
    }
    [_scrubberView layoutSubviews];
    [_scrubberView reloadData];
    if (firstLoad)
        [_scrubberView resetToStart];
}

#pragma mark - Playback

- (void)startPlayback
{
    if (_player == nil || _finishing || self.view.window == nil)
        return;
    _pauseGeneration++;
    [self seekToTimestamp:_scrubberView.trimStartValue];
    [_scrubberView setValue:_scrubberView.trimStartValue resetPosition:true];
    [_player play];
    [_scrubberView setIsPlaying:true];
    [_positionTimer invalidate];
    _positionTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(updateScrubberPosition) interval:0.25 repeat:true];
}

- (void)pausePlayback
{
    _pauseGeneration++;
    [_player pause];
    [_scrubberView setIsPlaying:false];
    [_positionTimer invalidate];
    _positionTimer = nil;
}

- (void)resumePlaybackAfterDelay
{
    NSInteger generation = _pauseGeneration;
    __weak TGVideoAvatarEditorController *weakSelf = self;
    TGDispatchAfter(TGVideoAvatarCoverHoldDuration, dispatch_get_main_queue(), ^
    {
        __strong TGVideoAvatarEditorController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_pauseGeneration == generation)
            [strongSelf startPlayback];
    });
}

- (void)updateScrubberPosition
{
    [_scrubberView setValue:CMTimeGetSeconds(_player.currentTime)];
}

- (void)updatePlaybackEnd
{
    _player.currentItem.forwardPlaybackEndTime = CMTimeMakeWithSeconds(_scrubberView.trimEndValue, NSEC_PER_SEC);
}

- (void)seekToTimestamp:(NSTimeInterval)timestamp
{
    [_player.currentItem seekToTime:CMTimeMakeWithSeconds(timestamp, NSEC_PER_SEC) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}

- (void)playerItemDidPlayToEnd:(NSNotification *)__unused notification
{
    TGDispatchOnMainThread(^
    {
        if (_positionTimer != nil)
            [self startPlayback];
    });
}

#pragma mark - Cover

- (AVAssetImageGenerator *)imageGeneratorWithMaximumSize:(CGSize)maximumSize
{
    AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:_videoAsset];
    generator.appliesPreferredTrackTransform = true;
    generator.maximumSize = maximumSize;
    return generator;
}

- (void)setCoverTimestamp:(NSTimeInterval)timestamp
{
    _coverTimestamp = MAX(_scrubberView.trimStartValue, MIN(_scrubberView.trimEndValue, timestamp));
    
    [_coverPreviewGenerator cancelAllCGImageGeneration];
    CGFloat side = TGVideoAvatarCoverPreviewSide * TGScreenScaling() * 2.0f;
    _coverPreviewGenerator = [self imageGeneratorWithMaximumSize:CGSizeMake(side, side)];
    __weak TGVideoAvatarEditorController *weakSelf = self;
    [_coverPreviewGenerator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:CMTimeMakeWithSeconds(_coverTimestamp, NSEC_PER_SEC)]] completionHandler:^(__unused CMTime requestedTime, CGImageRef imageRef, __unused CMTime actualTime, __unused AVAssetImageGeneratorResult result, __unused NSError *error)
    {
        UIImage *image = imageRef == NULL ? nil : [UIImage imageWithCGImage:imageRef];
        TGDispatchOnMainThread(^
        {
            __strong TGVideoAvatarEditorController *strongSelf = weakSelf;
            if (strongSelf != nil && image != nil)
                strongSelf->_coverPreviewView.image = image;
        });
    }];
}

+ (UIImage *)squareImageFromImage:(CGImageRef)imageRef cropRect:(CGRect)cropRect videoDimensions:(CGSize)videoDimensions
{
    CGFloat imageScale = (CGFloat)CGImageGetWidth(imageRef) / videoDimensions.width;
    CGFloat side = CGFloor(MIN(TGVideoAvatarCoverSide, cropRect.size.width * imageScale));
    if (side < 1.0f)
        return nil;
    CGFloat drawScale = side / cropRect.size.width;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), true, 1.0f);
    [[UIImage imageWithCGImage:imageRef] drawInRect:CGRectMake(-cropRect.origin.x * drawScale, -cropRect.origin.y * drawScale, videoDimensions.width * drawScale, videoDimensions.height * drawScale)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)finishEditing
{
    if (_videoAsset == nil || _finishing)
        return;
    _finishing = true;
    [self pausePlayback];
    [_toolbarView setDoneButtonEnabled:false animated:true];
    [_activityIndicator startAnimating];
    
    CGRect cropRect = [self videoCropRect];
    CGSize dimensions = _videoDimensions;
    CGFloat scale = MIN(1.0f, TGVideoAvatarCoverSide / MAX(1.0f, cropRect.size.width));
    _coverGenerator = [self imageGeneratorWithMaximumSize:CGSizeMake(ceil(dimensions.width * scale), ceil(dimensions.height * scale))];
    _coverGenerator.requestedTimeToleranceBefore = kCMTimeZero;
    _coverGenerator.requestedTimeToleranceAfter = kCMTimeZero;
    __weak TGVideoAvatarEditorController *weakSelf = self;
    [_coverGenerator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:CMTimeMakeWithSeconds(_coverTimestamp, NSEC_PER_SEC)]] completionHandler:^(__unused CMTime requestedTime, CGImageRef imageRef, __unused CMTime actualTime, __unused AVAssetImageGeneratorResult result, __unused NSError *error)
    {
        UIImage *coverImage = imageRef == NULL ? nil : [TGVideoAvatarEditorController squareImageFromImage:imageRef cropRect:cropRect videoDimensions:dimensions];
        TGDispatchOnMainThread(^
        {
            [weakSelf completeWithCoverImage:coverImage cropRect:cropRect];
        });
    }];
}

- (void)completeWithCoverImage:(UIImage *)coverImage cropRect:(CGRect)cropRect
{
    [_activityIndicator stopAnimating];
    if (coverImage == nil)
    {
        _finishing = false;
        [_toolbarView setDoneButtonEnabled:true animated:true];
        [self startPlayback];
        return;
    }
    NSTimeInterval trimStart = _scrubberView.trimStartValue;
    NSTimeInterval trimEnd = MIN(_scrubberView.trimEndValue, trimStart + TGVideoAvatarMaximumDuration);
    TGVideoEditAdjustments *adjustments = [TGVideoEditAdjustments editAdjustmentsWithOriginalSize:_videoDimensions cropRect:cropRect cropOrientation:UIImageOrientationUp cropLockedAspectRatio:1.0f cropMirrored:false trimStartValue:trimStart trimEndValue:trimEnd paintingData:nil sendAsGif:false preset:TGMediaVideoConversionPresetCompressedLow];
    if (self.completion != nil)
        self.completion(coverImage, _videoAsset, adjustments, MAX(0.0, _coverTimestamp - trimStart));
}

#pragma mark - Scrubber

- (NSTimeInterval)videoScrubberDuration:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
    return _videoDuration;
}

- (CGFloat)videoScrubberThumbnailAspectRatio:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
    return _videoDimensions.height < 1.0f ? 1.0f : _videoDimensions.width / _videoDimensions.height;
}

- (CGSize)videoScrubberOriginalSize:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber cropRect:(CGRect *)cropRect cropOrientation:(UIImageOrientation *)cropOrientation cropMirrored:(bool *)cropMirrored
{
    if (cropRect != NULL)
        *cropRect = CGRectMake(0.0f, 0.0f, _videoDimensions.width, _videoDimensions.height);
    if (cropOrientation != NULL)
        *cropOrientation = UIImageOrientationUp;
    if (cropMirrored != NULL)
        *cropMirrored = false;
    return _videoDimensions;
}

- (NSArray *)videoScrubber:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber evenlySpacedTimestamps:(NSInteger)count startingAt:(NSTimeInterval)startTimestamp endingAt:(NSTimeInterval)endTimestamp
{
    endTimestamp = MIN(endTimestamp, _videoDuration);
    if (count <= 0 || endTimestamp < startTimestamp)
        return nil;
    NSTimeInterval interval = (endTimestamp - startTimestamp) / count;
    NSMutableArray *timestamps = [[NSMutableArray alloc] init];
    for (NSInteger i = 0; i < count; i++)
        [timestamps addObject:@(startTimestamp + i * interval)];
    return timestamps;
}

- (void)videoScrubber:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber requestThumbnailImagesForTimestamps:(NSArray *)timestamps size:(CGSize)size isSummaryThumbnails:(bool)isSummaryThumbnails
{
    [_thumbnailGenerator cancelAllCGImageGeneration];
    if (timestamps.count == 0 || _videoAsset == nil)
        return;
    
    NSMutableArray *times = [[NSMutableArray alloc] init];
    for (NSNumber *timestamp in timestamps)
        [times addObject:[NSValue valueWithCMTime:CMTimeMakeWithSeconds(timestamp.doubleValue, NSEC_PER_SEC)]];
    
    AVAssetImageGenerator *generator = [self imageGeneratorWithMaximumSize:size];
    _thumbnailGenerator = generator;
    __weak TGVideoAvatarEditorController *weakSelf = self;
    [generator generateCGImagesAsynchronouslyForTimes:times completionHandler:^(CMTime requestedTime, CGImageRef imageRef, __unused CMTime actualTime, AVAssetImageGeneratorResult result, __unused NSError *error)
    {
        if (result == AVAssetImageGeneratorCancelled)
            return;
        UIImage *image = imageRef == NULL ? nil : [UIImage imageWithCGImage:imageRef];
        NSTimeInterval timestamp = CMTimeGetSeconds(requestedTime);
        TGDispatchOnMainThread(^
        {
            __strong TGVideoAvatarEditorController *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_thumbnailGenerator == generator)
                [strongSelf->_scrubberView setThumbnailImage:image forTimestamp:timestamp isSummaryThubmnail:isSummaryThumbnails];
        });
    }];
}

- (void)videoScrubberDidFinishRequestingThumbnails:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
}

- (void)videoScrubberDidCancelRequestingThumbnails:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
}

- (void)videoScrubberDidBeginScrubbing:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
    [self pausePlayback];
}

- (void)videoScrubber:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber valueDidChange:(NSTimeInterval)position
{
    [self seekToTimestamp:position];
}

- (void)videoScrubberDidEndScrubbing:(TGMediaPickerGalleryVideoScrubber *)videoScrubber
{
    [self setCoverTimestamp:videoScrubber.value];
    [self resumePlaybackAfterDelay];
}

- (void)videoScrubberDidBeginEditing:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
    [self pausePlayback];
}

- (void)videoScrubber:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber editingStartValueDidChange:(NSTimeInterval)startValue
{
    [self seekToTimestamp:startValue];
}

- (void)videoScrubber:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber editingEndValueDidChange:(NSTimeInterval)endValue
{
    [self seekToTimestamp:endValue];
}

- (void)videoScrubberDidEndEditing:(TGMediaPickerGalleryVideoScrubber *)__unused videoScrubber
{
    [self updatePlaybackEnd];
    [self setCoverTimestamp:_coverTimestamp];
    [self startPlayback];
}

@end

#else

@implementation TGVideoAvatarEditorController

+ (bool)isAvailable
{
    return false;
}

- (instancetype)initWithContext:(id<LegacyComponentsContext>)context asset:(TGMediaAsset *)__unused asset
{
    return [super initWithContext:context];
}

@end

#endif
