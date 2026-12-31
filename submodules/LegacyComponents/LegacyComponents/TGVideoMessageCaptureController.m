#import "TGVideoMessageCaptureController.h"

#import "LegacyComponentsInternal.h"

#import "TGCameraController.h"

#import "TGImageBlur.h"
#import "TGPhotoEditorUtils.h"
#import "TGTimerTarget.h"
#import "TGImageBlur.h"
#import "TGObserverProxy.h"

#import "TGMediaAssetImageSignals.h"

#import "TGModernButton.h"

#import "TGVideoCameraPipeline.h"
#import "PGCameraVolumeButtonHandler.h"

#import "TGVideoMessageControls.h"
#import "TGVideoMessageRingView.h"
#import "TGVideoMessageScrubber.h"
#import "TGModernGalleryVideoView.h"

#import "TGModernConversationInputMicButton.h"

#import "TGColor.h"
#import "TGImageUtils.h"
#import <QuartzCore/QuartzCore.h>
#import <AudioToolbox/AudioToolbox.h>

const NSTimeInterval TGVideoMessageMaximumDuration = 60.0;

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
static UIImage *OGVideoMessageFrameImage(NSURL *url, CGSize maximumSize, CMTime time)
{
    AVAsset *asset = [[AVURLAsset alloc] initWithURL:url options:nil];
    if (asset == nil)
        return nil;
    
    AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
    generator.maximumSize = maximumSize;
    generator.appliesPreferredTrackTransform = true;
    CGImageRef imageRef = [generator copyCGImageAtTime:time actualTime:NULL error:NULL];
    if (imageRef == NULL)
        return nil;
    
    UIImage *frameImage = [UIImage imageWithCGImage:imageRef];
    CGImageRelease(imageRef);
    return frameImage;
}
#endif

static UIImage *OGVideoMessageFlashImage(UIColor *color, bool enabled)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(30.0f, 30.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.7f);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextMoveToPoint(context, 16.5f, 4.0f);
    CGContextAddLineToPoint(context, 8.0f, 16.5f);
    CGContextAddLineToPoint(context, 14.5f, 16.5f);
    CGContextAddLineToPoint(context, 13.5f, 26.0f);
    CGContextAddLineToPoint(context, 22.0f, 13.5f);
    CGContextAddLineToPoint(context, 15.5f, 13.5f);
    CGContextClosePath(context);
    CGContextDrawPath(context, enabled ? kCGPathFillStroke : kCGPathStroke);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *OGVideoMessageBlackImage(CGSize size)
{
    UIGraphicsBeginImageContextWithOptions(size, true, 1.0f);
    [[UIColor blackColor] setFill];
    UIRectFill(CGRectMake(0.0f, 0.0f, size.width, size.height));
    UIImage *blackImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return blackImage;
}

typedef enum
{
    TGVideoMessageTransitionTypeUsual,
    TGVideoMessageTransitionTypeSimplified,
    TGVideoMessageTransitionTypeLegacy
} TGVideoMessageTransitionType;

@interface TGVideoMessageCaptureControllerWindow  : TGOverlayControllerWindow

@property (nonatomic, assign) CGRect controlsFrame;
@property (nonatomic, assign) bool locked;

@end

@implementation TGVideoMessageCaptureControllerAssets

- (instancetype)initWithSendImage:(UIImage *)sendImage slideToCancelImage:(UIImage *)slideToCancelImage actionDelete:(UIImage *)actionDelete {
    self = [super init];
    if (self != nil) {
        _sendImage = sendImage;
        _slideToCancelImage = slideToCancelImage;
        _actionDelete = actionDelete;
    }
    return self;
}

@end

@interface TGVideoMessageCaptureController () <TGVideoCameraPipelineDelegate, TGVideoMessageScrubberDataSource, TGVideoMessageScrubberDelegate>
{
    SQueue *_queue;
    
    AVCaptureDevicePosition _preferredPosition;
    TGVideoCameraPipeline *_capturePipeline;
    NSURL *_url;
    
    PGCameraVolumeButtonHandler *_buttonHandler;
    bool _autorotationWasEnabled;
    bool _dismissed;
    bool _locked;
    bool _positionChangeLocked;
    bool _alreadyStarted;
    bool _recordingActive;
    bool _finishing;
    
    CGRect _controlsFrame;
    TGVideoMessageControls *_controlsView;
    TGModernButton *_switchButton;
    TGModernButton *_flashButton;
    UISlider *_zoomSlider;
    UIView *_frontFlashView;
    bool _flashEnabled;
    bool _screenBrightened;
    CGFloat _initialScreenBrightness;
    
    UIView *_wrapperView;
    
    UIView *_blurView;
    
    UIView *_fadeView;
    UIView *_circleWrapperView;
    UIImageView *_shadowView;
    UIView *_circleView;
    UIView *_previewView;
    AVCaptureVideoPreviewLayer *_previewLayer;
    TGVideoMessageRingView *_ringView;
    
    UIView *_separatorView;
    
    UIImageView *_placeholderView;
    
    bool _automaticDismiss;
    NSTimeInterval _startTimestamp;
    NSTimer *_recordingTimer;
    
    NSTimeInterval _previousDuration;
    NSUInteger _audioRecordingDurationSeconds;
    NSUInteger _audioRecordingDurationMilliseconds;
    
    id _activityHolder;
    SMetaDisposable *_activityDisposable;
    
    SMetaDisposable *_currentAudioSession;
    SMetaDisposable *_notificationSoundsSuppression;
    bool _otherAudioPlaying;
    
    id _didEnterBackgroundObserver;
    
    bool _stopped;
    id _liveUploadData;
    UIImage *_thumbnailImage;
    NSDictionary *_thumbnails;
    NSTimeInterval _duration;
    AVPlayer *_player;
    id _didPlayToEndObserver;
    
    TGModernGalleryVideoView *_videoView;
    UIImageView *_muteView;
    bool _muted;
    
    SMetaDisposable *_thumbnailsDisposable;
    id<LegacyComponentsContext> _context;
    UIView *(^_transitionInView)();
    id<TGLiveUploadInterface> _liveUploadInterface;
    
	TGVideoMessageCaptureControllerAssets *_assets;
}

@property (nonatomic, copy) bool(^isAlreadyLocked)(void);

+ (UIImage *)startImage;
- (void)_beginAudioSession:(bool)speaker completion:(void (^)(void))completion;

@end

@implementation TGVideoMessageCaptureController

- (instancetype)initWithContext:(id<LegacyComponentsContext>)context assets:(TGVideoMessageCaptureControllerAssets *)assets transitionInView:(UIView *(^)())transitionInView parentController:(TGViewController *)parentController controlsFrame:(CGRect)controlsFrame isAlreadyLocked:(bool (^)(void))isAlreadyLocked liveUploadInterface:(id<TGLiveUploadInterface>)liveUploadInterface
{
    return [self initWithContext:context assets:assets transitionInView:transitionInView parentController:parentController controlsFrame:controlsFrame isAlreadyLocked:isAlreadyLocked liveUploadInterface:liveUploadInterface pallete:nil];
}

- (instancetype)initWithContext:(id<LegacyComponentsContext>)context assets:(TGVideoMessageCaptureControllerAssets *)assets transitionInView:(UIView *(^)())transitionInView parentController:(TGViewController *)parentController controlsFrame:(CGRect)controlsFrame isAlreadyLocked:(bool (^)(void))isAlreadyLocked liveUploadInterface:(id<TGLiveUploadInterface>)liveUploadInterface pallete:(TGModernConversationInputMicPallete *)pallete
{
    self = [super initWithContext:context];
    if (self != nil)
    {
        _context = context;
        _transitionInView = [transitionInView copy];
        self.isAlreadyLocked = isAlreadyLocked;
        _liveUploadInterface = liveUploadInterface;
        _assets = assets;
        _pallete = pallete;
        
        _url = [TGVideoMessageCaptureController tempOutputPath];
        _queue = [[SQueue alloc] init];
        
        _previousDuration = 0.0;
        _preferredPosition = AVCaptureDevicePositionFront;
        NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
        id lastCamera = [userDefaults boolForKey:@"Onegram.Media.RoundCameraRemember"] ? [userDefaults objectForKey:@"Onegram.Media.RoundCameraLast"] : nil;
        NSInteger preferredCamera = [lastCamera isKindOfClass:[NSNumber class]] ? [lastCamera integerValue] : [userDefaults integerForKey:@"Onegram.Media.RoundCamera"];
        if (preferredCamera > 0)
            _preferredPosition = AVCaptureDevicePositionBack;
        NSArray *videoDevices = [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo];
        if (videoDevices.count == 1)
            _preferredPosition = ((AVCaptureDevice *)[videoDevices objectAtIndex:0]).position;
        
        self.isImportant = true;
        _controlsFrame = controlsFrame;
        
        _activityDisposable = [[SMetaDisposable alloc] init];
        _currentAudioSession = [[SMetaDisposable alloc] init];
        _notificationSoundsSuppression = [[SMetaDisposable alloc] init];
        
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramApplicationWillResignActive:) name:UIApplicationWillResignActiveNotification object:nil];
        _didEnterBackgroundObserver = self;
#else
        __weak TGVideoMessageCaptureController *weakSelf = self;
        _didEnterBackgroundObserver = [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(__unused NSNotification *notification)
        {
            __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
            if (strongSelf != nil && !strongSelf->_stopped)
            {
                strongSelf->_automaticDismiss = true;
                strongSelf->_capturePipeline.renderingEnabled = false;
                [strongSelf dismiss:true];
            }
        }];
#endif
        
        _thumbnailsDisposable = [[SMetaDisposable alloc] init];
        
        TGVideoMessageCaptureControllerWindow *window = [[TGVideoMessageCaptureControllerWindow alloc] initWithManager:[_context makeOverlayWindowManager] parentController:parentController contentController:self keepKeyboard:true];
        window.windowLevel = 1000000000.0f - 0.001f;
        window.hidden = false;
        window.controlsFrame = controlsFrame;
    }
    return self;
}

- (void)dealloc
{
    [_notificationSoundsSuppression dispose];
    [_thumbnailsDisposable dispose];
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIApplicationWillResignActiveNotification object:nil];
#else
    [[NSNotificationCenter defaultCenter] removeObserver:_didEnterBackgroundObserver];
#endif
    [_activityDisposable dispose];
    id<SDisposable> currentAudioSession = _currentAudioSession;
    [_queue dispatch:^{
         [currentAudioSession dispose];
    }];
}


#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
- (void)onegramApplicationWillResignActive:(NSNotification *)notification
{
    if (!_stopped)
    {
        _automaticDismiss = true;
        _capturePipeline.renderingEnabled = false;
        [self dismiss:true];
    }
}
#endif

+ (NSURL *)tempOutputPath
{
    return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"cam_%x.mp4", (int)arc4random()]]];
}

- (void)loadView
{
    [super loadView];
    
    self.view.backgroundColor = [UIColor clearColor];
    
    CGRect wrapperFrame = TGIsPad() ? CGRectMake(0.0f, 0.0f, self.view.frame.size.width, CGRectGetMaxY(_controlsFrame)): CGRectMake(0.0f, 0.0f, self.view.frame.size.width, CGRectGetMinY(_controlsFrame));
    
    _wrapperView = [[UIView alloc] initWithFrame:wrapperFrame];
    _wrapperView.clipsToBounds = true;
    [self.view addSubview:_wrapperView];
    
    UIColor *curtainColor = [UIColor whiteColor];
    if (self.pallete != nil && self.pallete.isDark)
        curtainColor = [UIColor blackColor];
    
    TGVideoMessageTransitionType type = [self _transitionType];
    CGRect fadeFrame = CGRectMake(0.0f, 0.0f, _wrapperView.frame.size.width, _wrapperView.frame.size.height);
    if (type != TGVideoMessageTransitionTypeLegacy)
    {
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 80000
        if (type == TGVideoMessageTransitionTypeSimplified)
#endif
        _blurView = [[UIView alloc] initWithFrame:CGRectZero];
        [_wrapperView addSubview:_blurView];
        
        if (type == TGVideoMessageTransitionTypeSimplified)
        {
            _blurView.alpha = 0.0f;
        }
        else
        {
            _fadeView = [[UIView alloc] initWithFrame:fadeFrame];
            _fadeView.alpha = 0.0f;
            _fadeView.backgroundColor = [curtainColor colorWithAlphaComponent:0.4f];
            [_wrapperView addSubview:_fadeView];
        }
    }
    else
    {
        _fadeView = [[UIView alloc] initWithFrame:fadeFrame];
        _fadeView.alpha = 0.0f;
        _fadeView.backgroundColor = [curtainColor colorWithAlphaComponent:0.6f];
        [_wrapperView addSubview:_fadeView];
    }
    
    _frontFlashView = [[UIView alloc] initWithFrame:fadeFrame];
    _frontFlashView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _frontFlashView.backgroundColor = [UIColor whiteColor];
    _frontFlashView.userInteractionEnabled = false;
    _frontFlashView.alpha = 0.0f;
    [_wrapperView addSubview:_frontFlashView];
    
    _circleWrapperView = [[UIView alloc] initWithFrame:CGRectMake((_wrapperView.frame.size.width - 216.0f - 38.0f) / 2.0f, _wrapperView.frame.size.height + 100.0f, 216.0f + 38.0f, 216.0f + 38.0f)];
    _circleWrapperView.alpha = 0.0f;
    _circleWrapperView.clipsToBounds = false;
    [_wrapperView addSubview:_circleWrapperView];
    
    _shadowView = [[UIImageView alloc] initWithImage:TGComponentsImageNamed(@"VideoMessageShadow")];
    _shadowView.frame = _circleWrapperView.bounds;
    [_circleWrapperView addSubview:_shadowView];
    
    _circleView = [[UIView alloc] initWithFrame:CGRectInset(_circleWrapperView.bounds, 19.0f, 19.0f)];
    _circleView.clipsToBounds = true;
    _circleView.layer.cornerRadius = _circleView.frame.size.width / 2.0f;
    [_circleWrapperView addSubview:_circleView];
    
    _placeholderView = [[UIImageView alloc] initWithFrame:_circleView.bounds];
    _placeholderView.backgroundColor = [UIColor blackColor];
    _placeholderView.image = [TGVideoMessageCaptureController startImage];
    [_circleView addSubview:_placeholderView];
    
    if (iosMajorVersion() >= 11)
    {
        _shadowView.accessibilityIgnoresInvertColors = true;
        _placeholderView.accessibilityIgnoresInvertColors = true;
    }
    
    _ringView = [[TGVideoMessageRingView alloc] initWithFrame:CGRectMake((_circleWrapperView.frame.size.width - 234.0f) / 2.0f, (_circleWrapperView.frame.size.height - 234.0f) / 2.0f, 234.0f, 234.0f)];
    _ringView.accentColor = self.pallete != nil ? self.pallete.buttonColor : TGAccentColor();
    [_circleWrapperView addSubview:_ringView];
    
    CGRect controlsFrame = _controlsFrame;
    CGFloat height = TGIsPad() ? 56.0f : 45.0f;
    controlsFrame.origin.y = CGRectGetMaxY(controlsFrame) - height;
    controlsFrame.size.height = height;
    
    _controlsView = [[TGVideoMessageControls alloc] initWithFrame:controlsFrame assets:_assets];
    _controlsView.pallete = self.pallete;
    _controlsView.clipsToBounds = true;
    _controlsView.parent = self;
    _controlsView.isAlreadyLocked = self.isAlreadyLocked;
    _controlsView.controlsHeight = _controlsFrame.size.height;
    
    __weak TGVideoMessageCaptureController *weakSelf = self;
    _controlsView.cancel = ^
    {
        __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_automaticDismiss = true;
            [strongSelf dismiss:true];
            
            if (strongSelf.onCancel != nil)
                strongSelf.onCancel();
        }
    };
    _controlsView.deletePressed = ^
    {
        __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_automaticDismiss = true;
            [strongSelf dismiss:true];
            
            if (strongSelf.onCancel != nil)
                strongSelf.onCancel();

        };
    };
    _controlsView.sendPressed = ^
    {
        __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            [strongSelf sendPressed];
        };
    };
    [self.view addSubview:_controlsView];
    
    _separatorView = [[UIView alloc] initWithFrame:CGRectMake(_controlsView.frame.origin.x, _controlsFrame.origin.y - TGScreenPixel, _controlsView.frame.size.width, TGScreenPixel)];
    _separatorView.backgroundColor = self.pallete != nil ? self.pallete.borderColor : UIColorRGB(0xb2b2b2);
    _separatorView.userInteractionEnabled = false;
    [self.view addSubview:_separatorView];
    
    if ([TGVideoCameraPipeline cameraPositionChangeAvailable])
    {
        UIImage *switchImage = TGComponentsImageNamed(@"VideoRecordPositionSwitch");
        if (self.pallete != nil)
            switchImage = TGTintedImage(switchImage, self.pallete.buttonColor);
        
        _switchButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 44.0f, 44.0f)];
        _switchButton.alpha = 0.0f;
        _switchButton.adjustsImageWhenHighlighted = false;
        _switchButton.adjustsImageWhenDisabled = false;
        [_switchButton setImage:switchImage forState:UIControlStateNormal];
        [_switchButton addTarget:self action:@selector(changeCameraPosition) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:_switchButton];
    }
    
    if (!TGIsPad())
    {
        _flashButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 44.0f, 44.0f)];
        _flashButton.alpha = 0.0f;
        _flashButton.adjustsImageWhenHighlighted = false;
        _flashButton.adjustsImageWhenDisabled = false;
        [_flashButton addTarget:self action:@selector(flashPressed) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:_flashButton];
        [self updateFlashButton];
    }
    
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"Onegram.Media.RoundZoom"] && [TGVideoCameraPipeline zoomAvailableForPosition:AVCaptureDevicePositionBack])
    {
        _zoomSlider = [[UISlider alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 200.0f, 34.0f)];
        _zoomSlider.alpha = 0.0f;
        [_zoomSlider addTarget:self action:@selector(zoomSliderChanged) forControlEvents:UIControlEventValueChanged];
        [self.view addSubview:_zoomSlider];
    }
    
    void (^voidBlock)(void) = ^{};
    _buttonHandler = [[PGCameraVolumeButtonHandler alloc] initWithUpButtonPressedBlock:voidBlock upButtonReleasedBlock:voidBlock downButtonPressedBlock:voidBlock downButtonReleasedBlock:voidBlock];
    
    [self configureCamera];
}

- (TGVideoMessageTransitionType)_transitionType
{
    static dispatch_once_t onceToken;
    static TGVideoMessageTransitionType type;
    dispatch_once(&onceToken, ^
    {
        CGSize screenSize = TGScreenSize();
        if (iosMajorVersion() < 8 || (NSInteger)screenSize.height == 480)
            type = TGVideoMessageTransitionTypeLegacy;
        else if (iosMajorVersion() == 8)
            type = TGVideoMessageTransitionTypeSimplified;
        else
            type = TGVideoMessageTransitionTypeUsual;
    });
    
    return type;
}

- (void)setupPreviewView
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [_previewLayer removeFromSuperlayer];
    _previewLayer.session = nil;
#endif
    [_previewView removeFromSuperview];
    _previewView = [[UIView alloc] initWithFrame:_circleView.bounds];
    _previewView.clipsToBounds = true;
    [_circleView insertSubview:_previewView belowSubview:_placeholderView];
    
    if (iosMajorVersion() >= 11)
        _previewView.accessibilityIgnoresInvertColors = true;

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    _previewLayer = [_capturePipeline previewLayer];
    _previewLayer.frame = _previewView.bounds;
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    if (_previewLayer.orientationSupported)
        _previewLayer.orientation = (AVCaptureVideoOrientation)self.interfaceOrientation;
    if (_previewLayer.mirroringSupported)
    {
        _previewLayer.automaticallyAdjustsMirroring = false;
        _previewLayer.mirrored = _preferredPosition == AVCaptureDevicePositionFront;
    }
    [_previewView.layer addSublayer:_previewLayer];
#endif
}

- (void)_transitionIn
{
    TGVideoMessageTransitionType type = [self _transitionType];
    if (type == TGVideoMessageTransitionTypeUsual)
    {
        UIView *rootView = _transitionInView();
        rootView.superview.backgroundColor = [UIColor whiteColor];
        
        [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
            _blurView.alpha = 1.0f;
            _fadeView.alpha = 1.0f;
        } completion:nil];
    }
    else if (type == TGVideoMessageTransitionTypeSimplified)
    {
        [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
             _blurView.alpha = 1.0f;
        } completion:nil];
    }
    else
    {
        [UIView animateWithDuration:0.25 animations:^
        {
            _fadeView.alpha = 1.0f;
        }];
    }
}

- (void)_transitionOut
{
    TGVideoMessageTransitionType type = [self _transitionType];
    if (type == TGVideoMessageTransitionTypeUsual)
    {
        [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
            _blurView.alpha = 0.0f;
            _fadeView.alpha = 0.0f;
         } completion:nil];
    }
    else if (type == TGVideoMessageTransitionTypeSimplified)
    {
        [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^
        {
            _blurView.alpha = 0.0f;
        } completion:nil];
    }
    else
    {
        [UIView animateWithDuration:0.15 animations:^
        {
            _fadeView.alpha = 0.0f;
        }];
    }
}

- (void)viewWillAppear:(BOOL)animated
{
    if (self.ignoreAppearEvents) {
        return;
    }
    
    [super viewWillAppear:animated];
    
    _capturePipeline.renderingEnabled = true;
    [_notificationSoundsSuppression setDisposable:[[LegacyComponentsGlobals provider] suppressNotificationSoundsForCapture]];
    
    _startTimestamp = CFAbsoluteTimeGetCurrent();
    
    [_controlsView setShowRecordingInterface:true velocity:0.0f];
    
    [[[LegacyComponentsGlobals provider] applicationInstance] setIdleTimerDisabled:true];
    
    [self _transitionIn];
    
    __weak TGVideoMessageCaptureController *weakSelf = self;
    [[LegacyComponentsGlobals provider] prepareAudioForVideoCapture:^{
        TGDispatchOnMainThread(^{
            TGVideoMessageCaptureController *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf->_finishing || strongSelf->_stopped)
                return;
            [strongSelf _beginAudioSession:false completion:^{
                TGDispatchOnMainThread(^{
                    if (strongSelf->_finishing || strongSelf->_stopped)
                    {
                        [strongSelf _endAudioSession];
                        return;
                    }
                    [strongSelf->_capturePipeline startRunning];
                });
            }];
        });
    }];
}

- (void)viewDidAppear:(BOOL)animated
{
    if (self.ignoreAppearEvents) {
        return;
    }
    [super viewDidAppear:animated];
    
    _autorotationWasEnabled = [TGViewController autorotationAllowed];
    [TGViewController disableAutorotation];
    
    _circleWrapperView.transform = CGAffineTransformMakeScale(0.3f, 0.3f);
    
    CGPoint targetPosition = CGPointMake(_wrapperView.frame.size.width / 2.0f, _wrapperView.frame.size.height / 2.0f - _controlsView.frame.size.height);
    switch (self.interfaceOrientation)
    {
        case UIInterfaceOrientationLandscapeLeft:
            targetPosition.x = MIN(_wrapperView.frame.size.width - _circleWrapperView.bounds.size.width / 2.0f - 20.0f, _wrapperView.frame.size.width / 4.0f * 3.0f);
            targetPosition.y = self.view.frame.size.height / 2.0f;
            break;
            
        case UIInterfaceOrientationLandscapeRight:
            targetPosition.x = MAX(_circleWrapperView.bounds.size.width / 2.0f + 20.0f, _wrapperView.frame.size.width / 4.0f);
            targetPosition.y = self.view.frame.size.height / 2.0f;
            break;
            
        default:
            if (self.view.frame.size.height > self.view.frame.size.width && fabs(_wrapperView.frame.size.height - self.view.frame.size.height) < 50.0f)
                targetPosition.y = _wrapperView.frame.size.height / 3.0f - 20.0f;
            
            targetPosition.y = MAX(_circleWrapperView.bounds.size.height / 2.0f + 40.0f, targetPosition.y);
                
            break;
    }
    
    [UIView animateWithDuration:0.5 delay:0.0 usingSpringWithDamping:0.8f initialSpringVelocity:0.2f options:kNilOptions animations:^
    {
        _circleWrapperView.center = targetPosition;
        _circleWrapperView.transform = CGAffineTransformIdentity;
    } completion:nil];
    
    [UIView animateWithDuration:0.2 animations:^
    {
        _circleWrapperView.alpha = 1.0f;
    } completion:nil];
}

- (void)viewWillLayoutSubviews
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [super viewWillLayoutSubviews];
#endif
    
    CGRect fadeFrame = TGIsPad() ? self.view.bounds : CGRectMake(0.0f, 0.0f, _wrapperView.frame.size.width, _wrapperView.frame.size.height);
    _blurView.frame = fadeFrame;
}

- (void)willRotateToInterfaceOrientation:(UIInterfaceOrientation)__unused toInterfaceOrientation duration:(NSTimeInterval)__unused duration
{
    if (TGIsPad())
    {
        _automaticDismiss = true;
        [self dismiss:true];
    }
}

- (void)dismissImmediately
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_previewLayer != nil)
    {
        [_previewLayer removeFromSuperlayer];
        _previewLayer = nil;
    }
#endif
    if (_previewView != nil)
    {
        [_previewView removeFromSuperview];
        _previewView = nil;
    }

    [super dismiss];
    
    [[[LegacyComponentsGlobals provider] applicationInstance] setIdleTimerDisabled:false];
    [_capturePipeline stopRunningWithCompletion:^
    {
        [self _endAudioSession];
    }];
    
    if (_autorotationWasEnabled)
        [TGViewController enableAutorotation];
    
    if (_didDismiss) {
        _didDismiss();
    }
}

- (void)dismiss
{
    [self dismiss:true];
}

- (void)dismiss:(bool)cancelled
{
    if (_finishing)
        return;
    _finishing = true;
    [self stopRecordingTimer];
    _dismissed = cancelled;
    
    if (self.onDismiss != nil)
        self.onDismiss(_automaticDismiss);
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_player != nil)
        [_player pause];
#endif
    
    self.view.backgroundColor = [UIColor clearColor];
    self.view.userInteractionEnabled = false;
    
    [UIView animateWithDuration:0.15 animations:^
    {
        _circleWrapperView.alpha = 0.0f;
        _switchButton.alpha = 0.0f;
        _flashButton.alpha = 0.0f;
        _zoomSlider.alpha = 0.0f;
    }];
    [self disableFlash];
    
    [self _transitionOut];
    
    [_controlsView setShowRecordingInterface:false velocity:0.0f];
    
    TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
    {
        [self dismissImmediately];
    });
}

- (void)complete
{
    if (_stopped)
        return;
    
    [_activityDisposable dispose];
    [self stopRecording];
    
    [self dismiss:false];
}

- (void)buttonInteractionUpdate:(CGPoint)value
{
    [_controlsView buttonInteractionUpdate:value];
}

- (void)setLocked
{
    if ([self.view.window isKindOfClass:[TGVideoMessageCaptureControllerWindow class]]) {
        ((TGVideoMessageCaptureControllerWindow *)self.view.window).locked = true;
    }
    [_controlsView setLocked];
}

- (bool)stop
{
    if (!_capturePipeline.isRecording)
        return false;
    
    if ([self.view.window isKindOfClass:[TGVideoMessageCaptureControllerWindow class]]) {
        ((TGVideoMessageCaptureControllerWindow *)self.view.window).locked = false;
    }
    _stopped = true;
    _switchButton.userInteractionEnabled = false;
    _flashButton.userInteractionEnabled = false;
    _zoomSlider.userInteractionEnabled = false;
    [self disableFlash];
    
    [_activityDisposable dispose];
    [self stopRecording];
    return true;
}

- (void)sendPressed
{
    [self finishWithURL:_url dimensions:CGSizeMake(240.0f, 240.0f) duration:_duration liveUploadData:_liveUploadData thumbnailImage:_thumbnailImage];
    
    _automaticDismiss = true;
    [self dismiss:false];
}

- (void)unmutePressed
{
    [self _updateMuted:false];
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [[SQueue concurrentDefaultQueue] dispatch:^
    {
        _player.muted = false;
        
        [self _seekToPosition:_controlsView.scrubberView.trimStartValue];
    }];
#endif
}

- (void)_stop
{
    [_controlsView setStopped];
    [UIView animateWithDuration:0.2 animations:^
    {
        _switchButton.alpha = 0.0f;
        _flashButton.alpha = 0.0f;
        _zoomSlider.alpha = 0.0f;
        _ringView.alpha = 0.0f;
    } completion:^(__unused BOOL finished)
    {
        _ringView.hidden = true;
        _switchButton.hidden = true;
        _flashButton.hidden = true;
        _zoomSlider.hidden = true;
    }];
}

- (UIImage *)systemUnmuteButton {
    static UIImage *image = nil;
    if (image == nil)
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0f, 24.0f), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        
        UIColor *color = UIColorRGBA(0x000000, 0.4f);
        
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, 24.0f, 24.0f));
        
        UIImage *iconImage = TGComponentsImageNamed(@"VideoMessageMutedIcon.png");
        [iconImage drawAtPoint:CGPointMake(CGFloor((24.0f - iconImage.size.width) / 2.0f), CGFloor((24.0f - iconImage.size.height) / 2.0f))];
        
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    return image;
}

- (void)setupVideoView
{
    _controlsView.scrubberView.trimStartValue = 0.0;
    _controlsView.scrubberView.trimEndValue = _duration;
    [_controlsView.scrubberView setTrimApplied:false];
    [_controlsView.scrubberView reloadData];
    
    UIView *previewContainer = _previewView;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    _player = [[AVPlayer alloc] initWithURL:_url];
    _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    _player.muted = true;
    
    _didPlayToEndObserver = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(playerItemDidPlayToEndTime:) name:AVPlayerItemDidPlayToEndTimeNotification object:_player.currentItem];
    
    _videoView = [[TGModernGalleryVideoView alloc] initWithFrame:previewContainer.frame player:_player];
    [previewContainer.superview insertSubview:_videoView belowSubview:previewContainer];
    
    UITapGestureRecognizer *gestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(unmutePressed)];
    [_videoView addGestureRecognizer:gestureRecognizer];
    
    _muted = true;
    _muteView = [[UIImageView alloc] initWithImage:[self systemUnmuteButton]];
    _muteView.frame = CGRectMake(floor(CGRectGetMidX(_circleView.bounds) - 12.0f), CGRectGetMaxY(_circleView.bounds) - 24.0f - 8.0f, 24.0f, 24.0f);
    [previewContainer.superview addSubview:_muteView];
    
    [_player play];
#else
    UIImageView *videoImageView = [[UIImageView alloc] initWithFrame:previewContainer.frame];
    videoImageView.image = _thumbnailImage != nil ? _thumbnailImage : [TGVideoMessageCaptureController startImage];
    videoImageView.contentMode = UIViewContentModeScaleAspectFill;
    videoImageView.clipsToBounds = true;
    [previewContainer.superview insertSubview:videoImageView belowSubview:previewContainer];
#endif
    
    [UIView animateWithDuration:0.1 delay:0.1 options:kNilOptions animations:^
    {
        previewContainer.alpha = 0.0f;
    } completion:nil];
}

- (void)_updateMuted:(bool)muted
{
    if (muted == _muted)
        return;
    
    _muted = muted;
    
    UIView *muteButtonView = _muteView;
    [muteButtonView.layer removeAllAnimations];
    
    if ((muteButtonView.transform.a < 0.3f || muteButtonView.transform.a > 1.0f) || muteButtonView.alpha < FLT_EPSILON)
    {
        muteButtonView.transform = CGAffineTransformMakeScale(0.001f, 0.001f);
        muteButtonView.alpha = 0.0f;
    }
    
    [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | 7 << 16 animations:^
    {
        muteButtonView.transform = muted ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.001f, 0.001f);
    } completion:nil];
    
    [UIView animateWithDuration:0.2 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        muteButtonView.alpha = muted ? 1.0f : 0.0f;
    } completion:nil];
}

- (void)_seekToPosition:(NSTimeInterval)position
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    CMTime targetTime = CMTimeMakeWithSeconds(MIN(position, _duration - 0.1), NSEC_PER_SEC);
    [_player.currentItem seekToTime:targetTime toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
#else
    (void)position;
#endif
}

- (void)playerItemDidPlayToEndTime:(NSNotification *)__unused notification
{
    [self _seekToPosition:_controlsView.scrubberView.trimStartValue];
    
    TGDispatchOnMainThread(^
    {
        [self _updateMuted:true];
        
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        [[SQueue concurrentDefaultQueue] dispatch:^
        {
            _player.muted = true;
        }];
#endif
    });
}

#pragma mark -

- (void)updateFlashButton
{
    UIColor *color = self.pallete != nil ? self.pallete.buttonColor : TGAccentColor();
    [_flashButton setImage:OGVideoMessageFlashImage(color, _flashEnabled) forState:UIControlStateNormal];
    _flashButton.enabled = _preferredPosition == AVCaptureDevicePositionFront || [TGVideoCameraPipeline torchAvailableForPosition:_preferredPosition];
    _flashButton.hidden = !_flashButton.enabled;
}

- (void)flashPressed
{
    if (_finishing || _stopped)
        return;
    _flashEnabled = !_flashEnabled;
    [self updateFlashButton];
    [self applyFlash];
}

- (void)applyFlash
{
    bool frontCamera = _preferredPosition == AVCaptureDevicePositionFront;
    [_capturePipeline setTorchEnabled:_flashEnabled && !frontCamera];
    [self setScreenFlashEnabled:_flashEnabled && frontCamera];
}

- (void)disableFlash
{
    if (!_flashEnabled)
        return;
    _flashEnabled = false;
    [self applyFlash];
}

- (void)setScreenFlashEnabled:(bool)enabled
{
    [UIView animateWithDuration:0.2 animations:^
    {
        _frontFlashView.alpha = enabled ? 1.0f : 0.0f;
    }];
    
    UIScreen *screen = [UIScreen mainScreen];
    if (_screenBrightened == enabled || ![screen respondsToSelector:@selector(setBrightness:)])
        return;
    _screenBrightened = enabled;
    if (enabled)
        _initialScreenBrightness = screen.brightness;
    screen.brightness = enabled ? 1.0f : _initialScreenBrightness;
}

- (void)zoomSliderChanged
{
    [_capturePipeline setZoomLevel:_zoomSlider.value];
}

- (void)layoutZoomSlider
{
    CGRect circleFrame = [self.view convertRect:_circleWrapperView.frame fromView:_wrapperView];
    CGFloat lowestY = _controlsFrame.origin.y - 44.0f - 7.0f - _zoomSlider.frame.size.height;
    CGRect frame = _zoomSlider.frame;
    frame.origin.x = CGFloor(CGRectGetMidX(circleFrame) - frame.size.width / 2.0f);
    frame.origin.y = MIN(lowestY, CGFloor(CGRectGetMaxY(circleFrame) - 3.0f));
    _zoomSlider.frame = frame;
}

- (void)changeCameraPosition
{
    if (_positionChangeLocked)
        return;
    
    _preferredPosition = (_preferredPosition == AVCaptureDevicePositionFront) ? AVCaptureDevicePositionBack : AVCaptureDevicePositionFront;
    [[NSUserDefaults standardUserDefaults] setInteger:_preferredPosition == AVCaptureDevicePositionBack ? 1 : 0 forKey:@"Onegram.Media.RoundCameraLast"];
    
    _ringView.alpha = 0.0f;
    
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [UIView transitionWithView:_circleWrapperView duration:0.4f options:UIViewAnimationOptionTransitionFlipFromLeft | UIViewAnimationOptionCurveEaseOut animations:^
        {
            _placeholderView.hidden = false;
        } completion:^(__unused BOOL finished)
        {
            _ringView.alpha = 1.0f;
            [self captureStarted];
        }];
        
        _zoomSlider.alpha = 0.0f;
        _zoomSlider.value = 0.0f;
        [_capturePipeline setCameraPosition:_preferredPosition];
        if (_zoomSlider != nil)
            [_capturePipeline setZoomLevel:0.0f];
        [self updateFlashButton];
        [self applyFlash];
        
        _positionChangeLocked = true;
        TGDispatchAfter(1.0, dispatch_get_main_queue(), ^
        {
            _positionChangeLocked = false;
        });
    });
}

#pragma mark -

- (void)startRecording
{
    [_buttonHandler ignoreEventsFor:1.0f andDisable:false];
    [_capturePipeline startRecording:_url preset:TGMediaVideoConversionPresetVideoMessage liveUpload:true];
    
}

- (void)stopRecording
{
    [_capturePipeline stopRecording];
    [_buttonHandler ignoreEventsFor:1.0f andDisable:true];
}

- (void)finishWithURL:(NSURL *)url dimensions:(CGSize)dimensions duration:(NSTimeInterval)duration liveUploadData:(id )liveUploadData thumbnailImage:(UIImage *)thumbnailImage
{
    if (duration < 1.0)
        _dismissed = true;

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (thumbnailImage == nil && url != nil)
        thumbnailImage = OGVideoMessageFrameImage(url, CGSizeMake(240.0f, 240.0f), duration > 0.1 ? CMTimeMakeWithSeconds(0.1, 30) : kCMTimeZero);
#endif

    if (thumbnailImage == nil)
        thumbnailImage = [TGVideoMessageCaptureController startImage];

    if (thumbnailImage == nil)
        thumbnailImage = OGVideoMessageBlackImage(CGSizeMake(240.0f, 240.0f));
    
    CGFloat minSize = MIN(thumbnailImage.size.width, thumbnailImage.size.height);
    CGFloat maxSize = MAX(thumbnailImage.size.width, thumbnailImage.size.height);
    
    UIImage *image = TGPhotoEditorCrop(thumbnailImage, nil, UIImageOrientationUp, 0.0f, CGRectMake((maxSize - minSize) / 2.0f, 0.0f, minSize, minSize), false, CGSizeMake(240.0f, 240.0f), thumbnailImage.size, true) ?: thumbnailImage;
    
    NSDictionary *fileDictionary = [[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:NULL];
    NSUInteger fileSize = (NSUInteger)[fileDictionary fileSize];
    
    UIImage *startImage = TGSecretBlurredAttachmentImage(image, image.size, NULL, false, 0);
    [TGVideoMessageCaptureController saveStartImage:startImage];
    
    TGVideoEditAdjustments *adjustments = nil;
    if (_stopped)
    {
        NSTimeInterval trimStartValue = _controlsView.scrubberView.trimStartValue;
        NSTimeInterval trimEndValue = _controlsView.scrubberView.trimEndValue;
        
        if (trimStartValue > DBL_EPSILON || trimEndValue < _duration - DBL_EPSILON)
        {
            adjustments = [TGVideoEditAdjustments editAdjustmentsWithOriginalSize:dimensions cropRect:CGRectMake(0.0f, 0.0f, dimensions.width, dimensions.height) cropOrientation:UIImageOrientationUp cropLockedAspectRatio:1.0 cropMirrored:false trimStartValue:trimStartValue trimEndValue:trimEndValue paintingData:nil sendAsGif:false preset:TGMediaVideoConversionPresetVideoMessage];
            
            duration = trimEndValue - trimStartValue;
        }
        
        if (trimStartValue > DBL_EPSILON)
        {
            bool generatedImage = false;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
            UIImage *trimmedFrame = OGVideoMessageFrameImage(url, dimensions, CMTimeMakeWithSeconds(trimStartValue, 24));
            if (trimmedFrame != nil)
            {
                image = trimmedFrame;
                generatedImage = true;
            }
#endif
            if (!generatedImage) {
                NSArray *thumbnail = [self thumbnailsForTimestamps:@[@(trimStartValue)]];
                if ([thumbnail count] != 0)
                    image = [thumbnail objectAtIndex:0];
            }
        }
    }
    
    if (!_dismissed && self.finishedWithVideo != nil)
        self.finishedWithVideo(url, image, fileSize, duration, dimensions, liveUploadData, adjustments);
    else
        [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
}

- (UIImageOrientation)orientationForThumbnailWithTransform:(CGAffineTransform)transform mirrored:(bool)mirrored
{
    CGFloat angle = atan2(transform.b, transform.a);
    NSInteger degrees =  (360 + (NSInteger)TGRadiansToDegrees(angle)) % 360;
    
    switch (degrees)
    {
        case 90:
            return mirrored ? UIImageOrientationLeft : UIImageOrientationRight;
            break;
            
        case 180:
            return UIImageOrientationDown;
            break;
            
        case 270:
            return mirrored ? UIImageOrientationLeft : UIImageOrientationRight;
            
        default:
            break;
    }
    
    return UIImageOrientationUp;
}

#pragma mark -

- (void)startRecordingTimer
{
    [_controlsView recordingStarted];
    [_controlsView setDurationString:@"0:00,00"];
    
    _audioRecordingDurationSeconds = 0;
    _audioRecordingDurationMilliseconds = 0.0;
    _recordingTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(timerEvent) interval:2.0 / 60.0 repeat:false];
}

- (void)timerEvent
{
    if (_recordingTimer != nil)
    {
        [_recordingTimer invalidate];
        _recordingTimer = nil;
    }
    
    NSTimeInterval recordingDuration = _capturePipeline.videoDuration;
    if (isnan(recordingDuration))
        recordingDuration = 0.0;
    
    if (recordingDuration < _previousDuration)
        recordingDuration = _previousDuration;
    
    if (recordingDuration > _previousDuration)
        [_ringView setValue:recordingDuration / TGVideoMessageMaximumDuration];
    _previousDuration = recordingDuration;
    NSUInteger currentDurationSeconds = (NSUInteger)recordingDuration;
    NSUInteger currentDurationMilliseconds = (int)(recordingDuration * 100.0f) % 100;
    if (currentDurationSeconds != _audioRecordingDurationSeconds || currentDurationMilliseconds != _audioRecordingDurationMilliseconds)
    {
        _audioRecordingDurationSeconds = currentDurationSeconds;
        _audioRecordingDurationMilliseconds = currentDurationMilliseconds;
        [_controlsView setDurationString:[[NSString alloc] initWithFormat:@"%d:%02d,%02d", (int)_audioRecordingDurationSeconds / 60, (int)_audioRecordingDurationSeconds % 60, (int)_audioRecordingDurationMilliseconds]];
    }
    _recordingTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(timerEvent) interval:2.0 / 60.0 repeat:false];

    if (recordingDuration >= TGVideoMessageMaximumDuration)
    {
        [_recordingTimer invalidate];
        _recordingTimer = nil;
        
        _automaticDismiss = true;
        [self stop];
        
        if (self.onStop != nil)
            self.onStop();
    }
}

- (void)stopRecordingTimer
{
    if (_recordingTimer != nil)
    {
        [_recordingTimer invalidate];
        _recordingTimer = nil;
    }
}

#pragma mark -

- (void)captureStarted
{
    if (_finishing || _stopped)
        return;
    bool firstTime = !_alreadyStarted;
    _alreadyStarted = true;
    
    _switchButton.frame = CGRectMake(11.0f, _controlsFrame.origin.y - _switchButton.frame.size.height - 7.0f, _switchButton.frame.size.width, _switchButton.frame.size.height);
    
    _flashButton.frame = CGRectMake(_switchButton == nil ? 11.0f : CGRectGetMaxX(_switchButton.frame) + 7.0f, _controlsFrame.origin.y - _flashButton.frame.size.height - 7.0f, _flashButton.frame.size.width, _flashButton.frame.size.height);
    
    [self layoutZoomSlider];
    
    NSTimeInterval delay = firstTime ? 0.1 : 0.2;
    [UIView animateWithDuration:0.3 delay:delay options:kNilOptions animations:^
    {
        _placeholderView.alpha = 0.0f;
        _switchButton.alpha = 1.0f;
        _flashButton.alpha = 1.0f;
        _zoomSlider.alpha = _preferredPosition == AVCaptureDevicePositionBack ? 1.0f : 0.0f;
    } completion:^(__unused BOOL finished)
    {
        _placeholderView.hidden = true;
        _placeholderView.alpha = 1.0f;
    }];
    
    if (firstTime)
    {
        [self startRecording];
    }
}

- (void)stopCapture
{
    [_capturePipeline stopRunning];
}

- (void)configureCamera
{
    _capturePipeline = [[TGVideoCameraPipeline alloc] initWithDelegate:self position:_preferredPosition callbackQueue:dispatch_get_main_queue() liveUploadInterface:_liveUploadInterface];
    _capturePipeline.orientation = (AVCaptureVideoOrientation)self.interfaceOrientation;
    
    __weak TGVideoMessageCaptureController *weakSelf = self;
    _capturePipeline.micLevel = ^(CGFloat level)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf.micLevel != nil)
                strongSelf.micLevel(level);
        });
    };
}

#pragma mark -

- (bool)capturePipelineDidPrepareToStartRunning:(TGVideoCameraPipeline *)capturePipeline
{
    if (_finishing || _stopped || capturePipeline != _capturePipeline)
        return false;
    [self setupPreviewView];
    return true;
}

- (void)capturePipelineDidStartRunning:(TGVideoCameraPipeline *)__unused capturePipeline
{
    if (_finishing)
        return;
    if (_previewView == nil)
        [self setupPreviewView];
    [self captureStarted];
}

- (void)capturePipeline:(TGVideoCameraPipeline *)__unused capturePipeline didStopRunningWithError:(NSError *)error
{
    [self captureFailedWithError:error];
}



- (void)capturePipelineRecordingDidStart:(TGVideoCameraPipeline *)__unused capturePipeline
{
    if (_finishing || _stopped)
        return;
    _recordingActive = true;
    [self startRecordingTimer];
    __weak TGVideoMessageCaptureController *weakSelf = self;
    [_activityDisposable setDisposable:[[[SSignal complete] delay:0.3 onQueue:[SQueue mainQueue]] startWithNext:nil error:nil completed:^{
        __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_requestActivityHolder) {
            strongSelf->_activityHolder = strongSelf->_requestActivityHolder();
        }
    }]];
}

- (void)capturePipelineRecordingWillStop:(TGVideoCameraPipeline *)__unused capturePipeline
{
}

- (void)capturePipelineRecordingDidStop:(TGVideoCameraPipeline *)__unused capturePipeline duration:(NSTimeInterval)duration liveUploadData:(id)liveUploadData thumbnailImage:(UIImage *)thumbnailImage thumbnails:(NSDictionary *)thumbnails
{
    _recordingActive = false;
    if (_finishing && _dismissed)
        return;
    if (_stopped && duration > 0.33)
    {
        _duration = duration;
        _liveUploadData = liveUploadData;
        _thumbnailImage = thumbnailImage;
        _thumbnails = thumbnails;
        [_capturePipeline stopRunningWithCompletion:^{
            [self _endAudioSessionWithCompletion:^{
                TGDispatchOnMainThread(^{
                    if (_finishing || _dismissed)
                        return;
                    [self _stop];
                    [self setupVideoView];
                });
            }];
        }];
    }
    else
    {
        [self finishWithURL:_url dimensions:CGSizeMake(240.0f, 240.0f) duration:duration liveUploadData:liveUploadData thumbnailImage:thumbnailImage];
    }
}

- (void)capturePipeline:(TGVideoCameraPipeline *)__unused capturePipeline recordingDidFailWithError:(NSError *)error
{
    [self captureFailedWithError:error];
}

- (void)captureFailedWithError:(NSError *)error
{
    TGLegacyLog(@"VIDEOMESSAGE capture failed: %@", error);
    if (_finishing)
        return;
    _recordingActive = false;
    _automaticDismiss = true;
    [self stopRecordingTimer];
    [self dismiss:true];
    TGDispatchAfter(0.35, dispatch_get_main_queue(), ^
    {
        [[[UIAlertView alloc] initWithTitle:nil message:TGLocalized(@"Login.UnknownError") delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
    });
}

#pragma mark - 

- (void)_beginAudioSession:(bool)speaker completion:(void (^)(void))completion
{
    [_queue dispatch:^
    {
        if (iosMajorVersion() < 7)
        {
            if (completion != nil)
                completion();
            return;
        }
        UInt32 otherAudioPlaying = 0;
        UInt32 otherAudioPlayingSize = sizeof(otherAudioPlaying);
        OSStatus otherAudioPlayingStatus = AudioSessionGetProperty(kAudioSessionProperty_OtherAudioIsPlaying, &otherAudioPlayingSize, &otherAudioPlaying);
        if (otherAudioPlayingStatus == noErr)
            _otherAudioPlaying = otherAudioPlaying != 0;
        else
        {
            AVAudioSession *audioSession = [AVAudioSession sharedInstance];
            SEL selector = @selector(isOtherAudioPlaying);
            if ([audioSession respondsToSelector:selector])
            {
                BOOL (*implementation)(id, SEL) = (BOOL (*)(id, SEL))[audioSession methodForSelector:selector];
                _otherAudioPlaying = implementation != NULL ? implementation(audioSession, selector) : false;
            }
            else
            {
                _otherAudioPlaying = false;
            }
        }
        
        __weak TGVideoMessageCaptureController *weakSelf = self;
        id<SDisposable> disposable = [[LegacyComponentsGlobals provider] requestRecordingAudioSession:speaker ? TGAudioSessionTypePlayAndRecordHeadphones : TGAudioSessionTypePlayAndRecord interrupted:^
        {
            TGDispatchOnMainThread(^{
                __strong TGVideoMessageCaptureController *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    if (!strongSelf->_recordingActive) {
                        return;
                    }
                    strongSelf->_automaticDismiss = true;
                    [strongSelf complete];
                }
            });
        }];
        [_currentAudioSession setDisposable:disposable];
        if (completion != nil)
            completion();
    }];
}

- (void)_endAudioSession
{
    [self _endAudioSessionWithCompletion:nil];
}

- (void)_endAudioSessionWithCompletion:(void (^)(void))completion
{
    id<SDisposable> currentAudioSession = _currentAudioSession;
    SMetaDisposable *notificationSoundsSuppression = _notificationSoundsSuppression;
    [_queue dispatch:^
    {
        [currentAudioSession dispose];
        [notificationSoundsSuppression setDisposable:nil];
        if (completion != nil)
            completion();
    }];
}

#pragma mark -

static UIImage *startImage = nil;

+ (NSString *)_startImagePath
{
    return [[[LegacyComponentsGlobals provider] dataCachePath] stringByAppendingPathComponent:@"startImage.jpg"];
}

+ (UIImage *)startImage
{
    if (startImage == nil)
        startImage = [UIImage imageWithContentsOfFile:[self _startImagePath]] ? : TGComponentsImageNamed (@"VideoMessagePlaceholder.jpg");
    
    return startImage;
}

+ (void)saveStartImage:(UIImage *)image
{
    if (image == nil)
        return;
    
    [self clearStartImage];
    
    startImage = image;
    
    NSData *data = UIImageJPEGRepresentation(image, 0.8f);
    [data writeToFile:[self _startImagePath] atomically:true];
}

+ (void)clearStartImage
{
    startImage = nil;
    [[NSFileManager defaultManager] removeItemAtPath:[self _startImagePath] error:NULL];
}

+ (void)requestCameraAccess:(void (^)(bool granted, bool wasNotDetermined))resultBlock
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    if (resultBlock != nil)
        resultBlock(true, false);
    return;
#else
    if (iosMajorVersion() < 7)
    {
        if (resultBlock != nil)
            resultBlock(true, false);
        return;
    }
    
    bool wasNotDetermined = ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] == AVAuthorizationStatusNotDetermined);
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted)
    {
        TGDispatchOnMainThread(^
        {
            if (resultBlock != nil)
                resultBlock(granted, wasNotDetermined);
        });
    }];
#endif
}

+ (void)requestMicrophoneAccess:(void (^)(bool granted, bool wasNotDetermined))resultBlock
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    if (resultBlock != nil)
        resultBlock(true, false);
    return;
#else
    if (iosMajorVersion() < 7)
    {
        if (resultBlock != nil)
            resultBlock(true, false);
        return;
    }
    
    bool wasNotDetermined = ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusNotDetermined);
    [[AVAudioSession sharedInstance] requestRecordPermission:^(BOOL granted)
    {
        TGDispatchOnMainThread(^
        {
            if (resultBlock != nil)
                resultBlock(granted, wasNotDetermined);
        });
    }];
#endif
}

#pragma mark - Scrubbing

- (NSTimeInterval)videoScrubberDuration:(TGVideoMessageScrubber *)__unused videoScrubber
{
    return _duration;
}

- (void)videoScrubberDidBeginScrubbing:(TGVideoMessageScrubber *)__unused videoScrubber
{
}

- (void)videoScrubberDidEndScrubbing:(TGVideoMessageScrubber *)__unused videoScrubber
{
}

- (void)videoScrubber:(TGVideoMessageScrubber *)__unused videoScrubber valueDidChange:(NSTimeInterval)__unused position
{
}

#pragma mark - Trimming

- (void)videoScrubberDidBeginEditing:(TGVideoMessageScrubber *)__unused videoScrubber
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [_player pause];
#endif
}

- (void)videoScrubberDidEndEditing:(TGVideoMessageScrubber *)videoScrubber endValueChanged:(bool)endValueChanged
{
    [self updatePlayerRange:videoScrubber.trimEndValue];
    
    if (endValueChanged)
        [self _seekToPosition:videoScrubber.trimStartValue];
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [_player play];
#endif
}

- (void)videoScrubber:(TGVideoMessageScrubber *)__unused videoScrubber editingStartValueDidChange:(NSTimeInterval)startValue
{
    [self _seekToPosition:startValue];
}

- (void)videoScrubber:(TGVideoMessageScrubber *)__unused videoScrubber editingEndValueDidChange:(NSTimeInterval)endValue
{
   [self _seekToPosition:endValue];
}

- (void)updatePlayerRange:(NSTimeInterval)trimEndValue
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    _player.currentItem.forwardPlaybackEndTime = CMTimeMakeWithSeconds(trimEndValue, NSEC_PER_SEC);
#else
    (void)trimEndValue;
#endif
}

#pragma mark - Thumbnails

- (CGFloat)videoScrubberThumbnailAspectRatio:(TGVideoMessageScrubber *)__unused videoScrubber
{
    return 1.0f;
}

- (NSArray *)videoScrubber:(TGVideoMessageScrubber *)videoScrubber evenlySpacedTimestamps:(NSInteger)count startingAt:(NSTimeInterval)startTimestamp endingAt:(NSTimeInterval)endTimestamp
{
    if (endTimestamp < startTimestamp)
        return nil;
    
    if (count == 0)
        return nil;
    
    NSTimeInterval duration = [self videoScrubberDuration:videoScrubber];
    if (endTimestamp > duration)
        endTimestamp = duration;
    
    NSTimeInterval interval = (endTimestamp - startTimestamp) / count;
    
    NSMutableArray *timestamps = [[NSMutableArray alloc] init];
    for (NSInteger i = 0; i < count; i++)
        [timestamps addObject:@(startTimestamp + i * interval)];
    
    return timestamps;
}

- (NSArray *)thumbnailsForTimestamps:(NSArray *)timestamps
{
    NSArray *thumbnailTimestamps = [_thumbnails.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *thumbnails = [[NSMutableArray alloc] init];
    
    __block NSUInteger i = 1;
    [timestamps enumerateObjectsUsingBlock:^(NSNumber *timestampVal, __unused NSUInteger index, __unused BOOL *stop)
    {
        NSTimeInterval timestamp = timestampVal.doubleValue;
        NSNumber *closestTimestamp = [self closestTimestampForTimestamp:timestamp timestamps:thumbnailTimestamps start:i finalIndex:&i];
        
        [thumbnails addObject:_thumbnails[closestTimestamp]];
    }];
    
    return thumbnails;
}

- (NSNumber *)closestTimestampForTimestamp:(NSTimeInterval)timestamp timestamps:(NSArray *)timestamps start:(NSUInteger)start finalIndex:(NSUInteger *)finalIndex
{
    NSTimeInterval leftTimestamp = [timestamps[start - 1] doubleValue];
    NSTimeInterval rightTimestamp = [timestamps[start] doubleValue];
    
    if (fabs(leftTimestamp - timestamp) < fabs(rightTimestamp - timestamp))
    {
        *finalIndex = start;
        return timestamps[start - 1];
    }
    else
    {
        if (start == timestamps.count - 1)
        {
            *finalIndex = start;
            return timestamps[start];
        }
        
        return [self closestTimestampForTimestamp:timestamp timestamps:timestamps start:start + 1 finalIndex:finalIndex];
    }
}

- (void)videoScrubber:(TGVideoMessageScrubber *)__unused videoScrubber requestThumbnailImagesForTimestamps:(NSArray *)timestamps size:(CGSize)__unused size isSummaryThumbnails:(bool)isSummaryThumbnails
{
    if (timestamps.count == 0)
        return;
    
    NSArray *thumbnails = [self thumbnailsForTimestamps:timestamps];
    [thumbnails enumerateObjectsUsingBlock:^(UIImage *image, NSUInteger index, __unused BOOL *stop)
    {
        if (index < timestamps.count)
            [_controlsView.scrubberView setThumbnailImage:image forTimestamp:[timestamps[index] doubleValue] isSummaryThubmnail:isSummaryThumbnails];
    }];
}

- (void)videoScrubberDidFinishRequestingThumbnails:(TGVideoMessageScrubber *)__unused videoScrubber
{
    [_controlsView showScrubberView];
}

- (void)videoScrubberDidCancelRequestingThumbnails:(TGVideoMessageScrubber *)__unused videoScrubber
{
}

- (CGSize)videoScrubberOriginalSize:(TGVideoMessageScrubber *)__unused videoScrubber cropRect:(CGRect *)cropRect cropOrientation:(UIImageOrientation *)cropOrientation cropMirrored:(bool *)cropMirrored
{
    if (cropRect != NULL)
        *cropRect = CGRectMake(0.0f, 0.0f, 240.0f, 240.0f);
    
    if (cropOrientation != NULL)
    {
        if (UIInterfaceOrientationIsPortrait(self.interfaceOrientation))
            *cropOrientation = UIImageOrientationUp;
        else if (self.interfaceOrientation == UIInterfaceOrientationLandscapeLeft)
            *cropOrientation = UIImageOrientationRight;
        else if (self.interfaceOrientation == UIInterfaceOrientationLandscapeRight)
            *cropOrientation = UIImageOrientationLeft;
    }
    
    if (cropMirrored != NULL)
        *cropMirrored = false;
    
    return CGSizeMake(240.0f, 240.0f);
}

@end


@implementation TGVideoMessageCaptureControllerWindow

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    bool flag = [super pointInside:point withEvent:event];
    if (_locked)
    {
        if (point.x >= self.frame.size.width - 60.0f && point.y >= self.controlsFrame.origin.y && point.y < CGRectGetMaxY(self.controlsFrame))
            return false;
    }
    return flag;
}

@end
