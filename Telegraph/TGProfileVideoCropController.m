#import "TGProfileVideoCropController.h"

#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGVideoEditAdjustments.h"

#if !defined(ONEGRAM_ARMV6)

static const NSTimeInterval TGProfileVideoMaximumDuration = 10.0;
static const CGFloat TGProfileVideoMaximumZoom = 4.0f;
static const CGFloat TGProfileVideoButtonHeight = 44.0f;
static const CGFloat TGProfileVideoButtonWidth = 120.0f;
static const CGFloat TGProfileVideoFrameWidth = 1.0f;

@interface TGProfileVideoCropController () <UIScrollViewDelegate>
{
    AVAsset *_asset;
    CGSize _videoSize;
    void (^_completion)(TGVideoEditAdjustments *adjustments);
    AVPlayer *_player;
    AVPlayerLayer *_playerLayer;
    UIScrollView *_scrollView;
    UIView *_videoView;
    TGModernButton *_cancelButton;
    TGModernButton *_doneButton;
    CGFloat _laidOutSide;
}

@end

@implementation TGProfileVideoCropController

+ (CGSize)displaySizeOfAsset:(AVAsset *)asset
{
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    CGSize size = CGRectApplyAffineTransform((CGRect){CGPointZero, track.naturalSize}, track.preferredTransform).size;
    return CGSizeMake((CGFloat)fabs(size.width), (CGFloat)fabs(size.height));
}

+ (bool)canCropAsset:(AVAsset *)asset
{
    CGSize size = [self displaySizeOfAsset:asset];
    return size.width >= 1.0f && size.height >= 1.0f && CMTimeGetSeconds(asset.duration) > 0.0;
}

- (instancetype)initWithAsset:(AVAsset *)asset completion:(void (^)(TGVideoEditAdjustments *adjustments))completion
{
    self = [super init];
    if (self != nil)
    {
        _asset = asset;
        _videoSize = [TGProfileVideoCropController displaySizeOfAsset:asset];
        _completion = [completion copy];
        self.wantsFullScreenLayout = true;
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _scrollView.delegate = nil;
    [_player pause];
}

- (TGModernButton *)buttonWithTitle:(NSString *)title font:(UIFont *)font action:(SEL)action
{
    TGModernButton *button = [[TGModernButton alloc] init];
    button.titleLabel.font = font;
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:button];
    return button;
}

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [UIColor blackColor];

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.delegate = self;
    _scrollView.minimumZoomScale = 1.0f;
    _scrollView.maximumZoomScale = TGProfileVideoMaximumZoom;
    _scrollView.showsHorizontalScrollIndicator = false;
    _scrollView.showsVerticalScrollIndicator = false;
    _scrollView.layer.borderColor = [UIColor whiteColor].CGColor;
    _scrollView.layer.borderWidth = TGProfileVideoFrameWidth;
    [self.view addSubview:_scrollView];

    _videoView = [[UIView alloc] init];
    [_scrollView addSubview:_videoView];

    AVPlayerItem *playerItem = [AVPlayerItem playerItemWithAsset:_asset];
    _player = [AVPlayer playerWithPlayerItem:playerItem];
    _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    if ([_player respondsToSelector:@selector(setMuted:)])
        _player.muted = true;
    _playerLayer = [AVPlayerLayer playerLayerWithPlayer:_player];
    _playerLayer.videoGravity = AVLayerVideoGravityResize;
    [_videoView.layer addSublayer:_playerLayer];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playbackEnded:) name:AVPlayerItemDidPlayToEndTimeNotification object:playerItem];

    _cancelButton = [self buttonWithTitle:TGLocalized(@"Common.Cancel") font:TGSystemFontOfSize(17.0f) action:@selector(cancelPressed)];
    _doneButton = [self buttonWithTitle:TGLocalized(@"Common.Done") font:TGMediumSystemFontOfSize(17.0f) action:@selector(donePressed)];
    [self layoutInterface];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutInterface];
}

- (void)layoutInterface
{
    CGSize size = self.view.bounds.size;
    CGFloat bottomInset = self.controllerSafeAreaInset.bottom;
    CGFloat availableHeight = size.height - TGProfileVideoButtonHeight - bottomInset;
    CGFloat buttonY = size.height - TGProfileVideoButtonHeight - bottomInset;
    _cancelButton.frame = CGRectMake(0.0f, buttonY, TGProfileVideoButtonWidth, TGProfileVideoButtonHeight);
    _doneButton.frame = CGRectMake(size.width - TGProfileVideoButtonWidth, buttonY, TGProfileVideoButtonWidth, TGProfileVideoButtonHeight);

    CGFloat side = MIN(size.width, availableHeight);
    CGRect scrollFrame = CGRectMake(CGFloor((size.width - side) / 2.0f), CGFloor((availableHeight - side) / 2.0f), side, side);
    if (side == _laidOutSide)
    {
        _scrollView.frame = scrollFrame;
        return;
    }
    _laidOutSide = side;
    _scrollView.zoomScale = 1.0f;
    _scrollView.frame = scrollFrame;
    CGFloat scale = [self baseScale];
    CGSize contentSize = CGSizeMake(_videoSize.width * scale, _videoSize.height * scale);
    _videoView.frame = (CGRect){CGPointZero, contentSize};
    _playerLayer.frame = _videoView.bounds;
    _scrollView.contentSize = contentSize;
    _scrollView.contentOffset = CGPointMake((contentSize.width - side) / 2.0f, (contentSize.height - side) / 2.0f);
}

- (CGFloat)baseScale
{
    return _laidOutSide / MIN(_videoSize.width, _videoSize.height);
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)__unused scrollView
{
    return _videoView;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_player play];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [_player pause];
}

- (void)playbackEnded:(NSNotification *)__unused notification
{
    [_player seekToTime:kCMTimeZero];
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait;
}

- (CGRect)cropRect
{
    CGFloat scale = [self baseScale] * _scrollView.zoomScale;
    CGFloat side = MIN(_laidOutSide / scale, MIN(_videoSize.width, _videoSize.height));
    CGFloat originX = MAX(0.0f, MIN(_videoSize.width - side, _scrollView.contentOffset.x / scale));
    CGFloat originY = MAX(0.0f, MIN(_videoSize.height - side, _scrollView.contentOffset.y / scale));
    return CGRectMake(CGFloor(originX), CGFloor(originY), CGFloor(side), CGFloor(side));
}

- (void)cancelPressed
{
    TGDismissViewController(self, true, nil);
}

- (void)donePressed
{
    NSTimeInterval duration = MIN(TGProfileVideoMaximumDuration, CMTimeGetSeconds(_asset.duration));
    TGVideoEditAdjustments *adjustments = [TGVideoEditAdjustments editAdjustmentsWithOriginalSize:_videoSize cropRect:[self cropRect] cropOrientation:UIImageOrientationUp cropLockedAspectRatio:1.0f cropMirrored:false trimStartValue:0.0 trimEndValue:duration paintingData:nil sendAsGif:false preset:TGMediaVideoConversionPresetCompressedMedium];
    void (^completion)(TGVideoEditAdjustments *) = _completion;
    _completion = nil;
    TGDismissViewController(self, true, nil);
    if (completion != nil)
        completion(adjustments);
}

@end

#else

@implementation TGProfileVideoCropController

+ (bool)canCropAsset:(AVAsset *)__unused asset
{
    return false;
}

- (instancetype)initWithAsset:(AVAsset *)__unused asset completion:(void (^)(TGVideoEditAdjustments *adjustments))__unused completion
{
    return [super init];
}

@end

#endif
