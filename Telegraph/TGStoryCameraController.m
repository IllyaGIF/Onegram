#import "TGStoryCameraController.h"

#if !defined(ONEGRAM_ARMV6)

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <QuartzCore/QuartzCore.h>

static const CGFloat TGStoryCameraShutterSize = 78.0f;
static const CGFloat TGStoryCameraButtonSize = 44.0f;
static const NSTimeInterval TGStoryCameraHoldDelay = 0.25;

static UIImage *TGStoryCameraIcon(void (^drawing)(CGContextRef context))
{
    CGSize size = CGSizeMake(TGStoryCameraButtonSize, TGStoryCameraButtonSize);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0.0f alpha:0.35f].CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(2.0f, 2.0f, size.width - 4.0f, size.height - 4.0f));
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineCap(context, kCGLineCapRound);
    drawing(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGStoryCameraCloseIcon(void)
{
    return TGStoryCameraIcon(^(CGContextRef context)
    {
        CGContextSetLineWidth(context, 2.0f);
        CGContextMoveToPoint(context, 15.5f, 15.5f);
        CGContextAddLineToPoint(context, 28.5f, 28.5f);
        CGContextMoveToPoint(context, 28.5f, 15.5f);
        CGContextAddLineToPoint(context, 15.5f, 28.5f);
        CGContextStrokePath(context);
    });
}

static UIImage *TGStoryCameraGalleryIcon(void)
{
    return TGStoryCameraIcon(^(CGContextRef context)
    {
        CGRect rect = CGRectMake(12.25f, 14.25f, 19.5f, 15.5f);
        CGFloat radius = 3.0f;
        CGContextMoveToPoint(context, CGRectGetMinX(rect) + radius, CGRectGetMinY(rect));
        CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMaxY(rect), radius);
        CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMaxY(rect), radius);
        CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMinY(rect), radius);
        CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMinY(rect), radius);
        CGContextClosePath(context);
        CGContextStrokePath(context);
        CGContextMoveToPoint(context, 14.0f, 27.0f);
        CGContextAddLineToPoint(context, 18.5f, 22.0f);
        CGContextAddLineToPoint(context, 22.0f, 25.5f);
        CGContextAddLineToPoint(context, 25.0f, 23.0f);
        CGContextAddLineToPoint(context, 30.0f, 27.5f);
        CGContextStrokePath(context);
        CGContextFillEllipseInRect(context, CGRectMake(24.5f, 17.0f, 3.5f, 3.5f));
    });
}

static UIImage *TGStoryCameraFlipIcon(void)
{
    return TGStoryCameraIcon(^(CGContextRef context)
    {
        CGPoint center = CGPointMake(22.0f, 22.0f);
        CGFloat radius = 8.0f;
        CGContextAddArc(context, center.x, center.y, radius, (CGFloat)(-M_PI * 0.85), (CGFloat)(-M_PI * 0.1), 0);
        CGContextStrokePath(context);
        CGContextAddArc(context, center.x, center.y, radius, (CGFloat)(M_PI * 0.15), (CGFloat)(M_PI * 0.9), 0);
        CGContextStrokePath(context);
        CGContextMoveToPoint(context, 27.0f, 19.5f);
        CGContextAddLineToPoint(context, 32.5f, 19.5f);
        CGContextAddLineToPoint(context, 30.0f, 23.5f);
        CGContextClosePath(context);
        CGContextFillPath(context);
        CGContextMoveToPoint(context, 17.0f, 24.5f);
        CGContextAddLineToPoint(context, 11.5f, 24.5f);
        CGContextAddLineToPoint(context, 14.0f, 20.5f);
        CGContextClosePath(context);
        CGContextFillPath(context);
    });
}

static UIImage *TGStoryCameraFlashIcon(AVCaptureFlashMode mode)
{
    return TGStoryCameraIcon(^(CGContextRef context)
    {
        CGContextMoveToPoint(context, 24.0f, 11.0f);
        CGContextAddLineToPoint(context, 16.0f, 23.5f);
        CGContextAddLineToPoint(context, 21.5f, 23.5f);
        CGContextAddLineToPoint(context, 19.5f, 33.0f);
        CGContextAddLineToPoint(context, 28.0f, 20.0f);
        CGContextAddLineToPoint(context, 22.5f, 20.0f);
        CGContextClosePath(context);
        if (mode == AVCaptureFlashModeOn)
            CGContextFillPath(context);
        else
            CGContextStrokePath(context);
        if (mode == AVCaptureFlashModeOff)
        {
            CGContextSetLineWidth(context, 2.0f);
            CGContextMoveToPoint(context, 13.0f, 13.0f);
            CGContextAddLineToPoint(context, 31.0f, 31.0f);
            CGContextStrokePath(context);
        }
        else if (mode == AVCaptureFlashModeAuto)
        {
            CGContextSetLineWidth(context, 1.25f);
            CGContextMoveToPoint(context, 29.0f, 17.0f);
            CGContextAddLineToPoint(context, 31.5f, 10.5f);
            CGContextAddLineToPoint(context, 34.0f, 17.0f);
            CGContextMoveToPoint(context, 30.0f, 14.75f);
            CGContextAddLineToPoint(context, 33.0f, 14.75f);
            CGContextStrokePath(context);
        }
    });
}

static AVCaptureConnection *TGStoryCameraVideoConnection(AVCaptureOutput *output)
{
    for (AVCaptureConnection *connection in output.connections)
    {
        for (AVCaptureInputPort *port in connection.inputPorts)
        {
            if ([port.mediaType isEqualToString:AVMediaTypeVideo])
                return connection;
        }
    }
    return nil;
}

static AVCaptureDevice *TGStoryCameraDevice(AVCaptureDevicePosition position)
{
    for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo])
    {
        if (device.position == position)
            return device;
    }
    return nil;
}

@interface TGStoryCameraShutterView : UIControl
{
    CAShapeLayer *_ringLayer;
    CAShapeLayer *_progressLayer;
    CALayer *_innerLayer;
}

- (void)setRecording:(bool)recording;
- (void)startProgressWithDuration:(NSTimeInterval)duration;

@end

@implementation TGStoryCameraShutterView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = true;

        CGRect ringRect = CGRectInset(self.bounds, 3.0f, 3.0f);
        CGMutablePathRef ringPath = CGPathCreateMutable();
        CGPathAddEllipseInRect(ringPath, NULL, ringRect);

        _ringLayer = [[CAShapeLayer alloc] init];
        _ringLayer.frame = self.bounds;
        _ringLayer.path = ringPath;
        _ringLayer.fillColor = [UIColor clearColor].CGColor;
        _ringLayer.strokeColor = [UIColor whiteColor].CGColor;
        _ringLayer.lineWidth = 4.0f;
        [self.layer addSublayer:_ringLayer];
        CGPathRelease(ringPath);

        CGMutablePathRef progressPath = CGPathCreateMutable();
        CGPathAddArc(progressPath, NULL, CGRectGetMidX(ringRect), CGRectGetMidY(ringRect), ringRect.size.width / 2.0f, (CGFloat)(-M_PI_2), (CGFloat)(M_PI * 1.5), false);

        _progressLayer = [[CAShapeLayer alloc] init];
        _progressLayer.frame = self.bounds;
        _progressLayer.path = progressPath;
        _progressLayer.fillColor = [UIColor clearColor].CGColor;
        _progressLayer.strokeColor = [UIColor colorWithRed:1.0f green:0.23f blue:0.19f alpha:1.0f].CGColor;
        _progressLayer.lineWidth = 4.0f;
        _progressLayer.lineCap = kCALineCapRound;
        _progressLayer.strokeEnd = 0.0f;
        _progressLayer.hidden = true;
        [self.layer addSublayer:_progressLayer];
        CGPathRelease(progressPath);

        CGFloat innerSize = frame.size.width - 18.0f;
        _innerLayer = [[CALayer alloc] init];
        _innerLayer.bounds = CGRectMake(0.0f, 0.0f, innerSize, innerSize);
        _innerLayer.position = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
        _innerLayer.cornerRadius = innerSize / 2.0f;
        _innerLayer.backgroundColor = [UIColor whiteColor].CGColor;
        [self.layer addSublayer:_innerLayer];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _innerLayer.opacity = highlighted ? 0.7f : 1.0f;
}

- (void)setRecording:(bool)recording
{
    _innerLayer.backgroundColor = recording ? [UIColor colorWithRed:1.0f green:0.23f blue:0.19f alpha:1.0f].CGColor : [UIColor whiteColor].CGColor;
    _innerLayer.transform = recording ? CATransform3DMakeScale(0.6f, 0.6f, 1.0f) : CATransform3DIdentity;
    if (!recording)
    {
        [_progressLayer removeAllAnimations];
        _progressLayer.strokeEnd = 0.0f;
        _progressLayer.hidden = true;
    }
}

- (void)startProgressWithDuration:(NSTimeInterval)duration
{
    [_progressLayer removeAllAnimations];
    _progressLayer.hidden = false;
    _progressLayer.strokeEnd = 1.0f;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    animation.fromValue = @0.0f;
    animation.toValue = @1.0f;
    animation.duration = duration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [_progressLayer addAnimation:animation forKey:@"progress"];
}

@end

@interface TGStoryCameraController () <AVCaptureFileOutputRecordingDelegate>
{
    SQueue *_sessionQueue;
    AVCaptureSession *_session;
    AVCaptureDeviceInput *_sessionVideoInput;
    AVCaptureDevice *_currentDevice;
    AVCaptureStillImageOutput *_imageOutput;
    AVCaptureMovieFileOutput *_movieOutput;
    AVCaptureVideoPreviewLayer *_previewLayer;
    AVCaptureDevicePosition _position;
    AVCaptureFlashMode _flashMode;

    UIView *_previewView;
    UIView *_blinkView;
    UIView *_focusView;
    UIButton *_closeButton;
    UIButton *_flashButton;
    UIButton *_flipButton;
    UIButton *_galleryButton;
    TGStoryCameraShutterView *_shutterView;
    UILabel *_hintLabel;
    UILabel *_timeLabel;

    NSTimer *_holdTimer;
    NSTimer *_timeTimer;
    CFAbsoluteTime _recordingStartTime;
    bool _sessionConfigured;
    bool _hasMovieOutput;
    bool _shutterDown;
    bool _capturing;
    bool _recording;
    bool _stopRequested;
    bool _discardRecording;
    bool _finished;
    bool _statusBarWasHidden;
}

@end

@implementation TGStoryCameraController

+ (bool)isAvailable
{
    if (iosMajorVersion() < 4 || NSClassFromString(@"AVCaptureSession") == Nil)
        return false;
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera])
        return false;
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo] != nil;
}

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil)
    {
        _sessionQueue = [[SQueue alloc] init];
        _position = AVCaptureDevicePositionBack;
        _flashMode = AVCaptureFlashModeOff;
        _maximumVideoDuration = 60.0;
        self.wantsFullScreenLayout = true;
        self.modalPresentationStyle = UIModalPresentationFullScreen;

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationDidEnterBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_holdTimer invalidate];
    [_timeTimer invalidate];
    AVCaptureSession *session = _session;
    if (session != nil)
    {
        [_sessionQueue dispatch:^
        {
            if (session.isRunning)
                [session stopRunning];
        }];
    }
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation
{
    return interfaceOrientation == UIInterfaceOrientationPortrait;
}

- (BOOL)shouldAutorotate
{
    return false;
}

- (NSUInteger)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait;
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation
{
    return UIInterfaceOrientationPortrait;
}

- (BOOL)prefersStatusBarHidden
{
    return true;
}

- (UIButton *)buttonWithImage:(UIImage *)image action:(SEL)action
{
    UIButton *button = [[UIButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGStoryCameraButtonSize, TGStoryCameraButtonSize)];
    button.exclusiveTouch = true;
    [button setImage:image forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [UIColor blackColor];

    _previewView = [[UIView alloc] initWithFrame:self.view.bounds];
    _previewView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _previewView.backgroundColor = [UIColor blackColor];
    _previewView.clipsToBounds = true;
    [self.view addSubview:_previewView];
    [_previewView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(previewTapped:)]];

    _focusView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 70.0f, 70.0f)];
    _focusView.userInteractionEnabled = false;
    _focusView.backgroundColor = [UIColor clearColor];
    _focusView.layer.borderColor = [UIColor colorWithRed:1.0f green:0.8f blue:0.0f alpha:1.0f].CGColor;
    _focusView.layer.borderWidth = 1.0f;
    _focusView.alpha = 0.0f;
    [self.view addSubview:_focusView];

    _blinkView = [[UIView alloc] initWithFrame:self.view.bounds];
    _blinkView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _blinkView.userInteractionEnabled = false;
    _blinkView.backgroundColor = [UIColor blackColor];
    _blinkView.alpha = 0.0f;
    [self.view addSubview:_blinkView];

    _closeButton = [self buttonWithImage:TGStoryCameraCloseIcon() action:@selector(closeButtonPressed)];
    [self.view addSubview:_closeButton];

    _flashButton = [self buttonWithImage:TGStoryCameraFlashIcon(_flashMode) action:@selector(flashButtonPressed)];
    _flashButton.hidden = true;
    [self.view addSubview:_flashButton];

    _galleryButton = [self buttonWithImage:TGStoryCameraGalleryIcon() action:@selector(galleryButtonPressed)];
    [self.view addSubview:_galleryButton];

    _flipButton = [self buttonWithImage:TGStoryCameraFlipIcon() action:@selector(flipButtonPressed)];
    _flipButton.hidden = TGStoryCameraDevice(AVCaptureDevicePositionFront) == nil || TGStoryCameraDevice(AVCaptureDevicePositionBack) == nil;
    [self.view addSubview:_flipButton];

    _shutterView = [[TGStoryCameraShutterView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGStoryCameraShutterSize, TGStoryCameraShutterSize)];
    [_shutterView addTarget:self action:@selector(shutterTouchDown) forControlEvents:UIControlEventTouchDown];
    [_shutterView addTarget:self action:@selector(shutterTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.view addSubview:_shutterView];

    _hintLabel = [[UILabel alloc] init];
    _hintLabel.backgroundColor = [UIColor clearColor];
    _hintLabel.textColor = [UIColor whiteColor];
    _hintLabel.font = [UIFont systemFontOfSize:OGInterfaceFontSize(13.0f)];
    _hintLabel.textAlignment = UITextAlignmentCenter;
    _hintLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.5f];
    _hintLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    _hintLabel.text = TGLocalized(@"Camera.TapAndHoldForVideo");
    _hintLabel.hidden = true;
    [self.view addSubview:_hintLabel];

    _timeLabel = [[UILabel alloc] init];
    _timeLabel.backgroundColor = [UIColor clearColor];
    _timeLabel.textColor = [UIColor whiteColor];
    _timeLabel.font = [UIFont boldSystemFontOfSize:OGInterfaceFontSize(17.0f)];
    _timeLabel.textAlignment = UITextAlignmentCenter;
    _timeLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.5f];
    _timeLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    _timeLabel.hidden = true;
    [self.view addSubview:_timeLabel];

    [self layoutControls];
}

- (void)layoutControls
{
    CGSize size = self.view.bounds.size;
    CGFloat topInset = 10.0f;
    CGFloat bottomInset = 22.0f;

    _previewLayer.frame = _previewView.bounds;
    _closeButton.frame = CGRectMake(10.0f, topInset, TGStoryCameraButtonSize, TGStoryCameraButtonSize);
    _flashButton.frame = CGRectMake(size.width - TGStoryCameraButtonSize - 10.0f, topInset, TGStoryCameraButtonSize, TGStoryCameraButtonSize);
    _timeLabel.frame = CGRectMake(70.0f, topInset, size.width - 140.0f, TGStoryCameraButtonSize);

    CGFloat shutterY = size.height - bottomInset - TGStoryCameraShutterSize;
    _shutterView.frame = CGRectMake(CGFloor((size.width - TGStoryCameraShutterSize) / 2.0f), shutterY, TGStoryCameraShutterSize, TGStoryCameraShutterSize);
    CGFloat sideY = shutterY + CGFloor((TGStoryCameraShutterSize - TGStoryCameraButtonSize) / 2.0f);
    _galleryButton.frame = CGRectMake(28.0f, sideY, TGStoryCameraButtonSize, TGStoryCameraButtonSize);
    _flipButton.frame = CGRectMake(size.width - TGStoryCameraButtonSize - 28.0f, sideY, TGStoryCameraButtonSize, TGStoryCameraButtonSize);
    _hintLabel.frame = CGRectMake(10.0f, shutterY - 30.0f, size.width - 20.0f, 20.0f);
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutControls];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self layoutControls];

    _statusBarWasHidden = [UIApplication sharedApplication].statusBarHidden;
    [[UIApplication sharedApplication] setStatusBarHidden:true withAnimation:UIStatusBarAnimationFade];

    _discardRecording = false;
    [self startSession];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];

    [[UIApplication sharedApplication] setStatusBarHidden:_statusBarWasHidden withAnimation:UIStatusBarAnimationFade];

    [_holdTimer invalidate];
    _holdTimer = nil;
    _shutterDown = false;
    if (_recording && !_finished)
    {
        _discardRecording = true;
        [self stopRecording];
    }
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];

    AVCaptureSession *session = _session;
    [_sessionQueue dispatch:^
    {
        if (session.isRunning)
            [session stopRunning];
    }];
}

- (void)applicationDidEnterBackground:(NSNotification *)__unused notification
{
    [_holdTimer invalidate];
    _holdTimer = nil;
    _shutterDown = false;
    if (_recording)
        [self stopRecording];
}

#pragma mark - Session

- (void)startSession
{
    if (_session == nil)
    {
        _session = [[AVCaptureSession alloc] init];

        _previewLayer = [[AVCaptureVideoPreviewLayer alloc] initWithSession:_session];
        _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        _imageOutput = [[AVCaptureStillImageOutput alloc] init];
        _movieOutput = [[AVCaptureMovieFileOutput alloc] init];
    }
    if (_previewLayer.superlayer != _previewView.layer)
    {
        _previewLayer.frame = _previewView.bounds;
        [_previewView.layer addSublayer:_previewLayer];
    }

    AVCaptureSession *session = _session;
    AVCaptureStillImageOutput *imageOutput = _imageOutput;
    AVCaptureMovieFileOutput *movieOutput = _movieOutput;
    AVCaptureDevicePosition position = _position;
    NSTimeInterval maximumVideoDuration = _maximumVideoDuration;
    __weak TGStoryCameraController *weakSelf = self;
    [_sessionQueue dispatch:^
    {
        __strong TGStoryCameraController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;

        if (!strongSelf->_sessionConfigured)
        {
            strongSelf->_sessionConfigured = true;
            [session beginConfiguration];

            if ([session canSetSessionPreset:AVCaptureSessionPresetHigh])
                session.sessionPreset = AVCaptureSessionPresetHigh;

            AVCaptureDevice *videoDevice = TGStoryCameraDevice(position);
            if (videoDevice == nil)
                videoDevice = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
            AVCaptureDeviceInput *videoInput = videoDevice != nil ? [AVCaptureDeviceInput deviceInputWithDevice:videoDevice error:NULL] : nil;
            if (videoInput != nil && [session canAddInput:videoInput])
            {
                [session addInput:videoInput];
                strongSelf->_sessionVideoInput = videoInput;
            }

            AVCaptureDevice *audioDevice = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
            AVCaptureDeviceInput *audioInput = audioDevice != nil ? [AVCaptureDeviceInput deviceInputWithDevice:audioDevice error:NULL] : nil;
            if (audioInput != nil && [session canAddInput:audioInput])
                [session addInput:audioInput];

            imageOutput.outputSettings = @{AVVideoCodecKey: AVVideoCodecJPEG};
            if ([session canAddOutput:imageOutput])
                [session addOutput:imageOutput];

            if (maximumVideoDuration > DBL_EPSILON)
                movieOutput.maxRecordedDuration = CMTimeMakeWithSeconds(maximumVideoDuration, 600);
            if ([session canAddOutput:movieOutput])
                [session addOutput:movieOutput];

            [session commitConfiguration];
        }

        if (!session.isRunning)
            [session startRunning];

        bool hasMovieOutput = TGStoryCameraVideoConnection(movieOutput) != nil;
        AVCaptureDevice *device = strongSelf->_sessionVideoInput.device;
        TGDispatchOnMainThread(^
        {
            __strong TGStoryCameraController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_hasMovieOutput = hasMovieOutput;
            strongSelf->_currentDevice = device;
            strongSelf->_hintLabel.hidden = !hasMovieOutput || strongSelf->_recording;
            [strongSelf updateFlashButton];
        });
    }];
}

- (void)updateFlashButton
{
    AVCaptureDevice *device = _currentDevice;
    _flashButton.hidden = device == nil || !device.hasFlash || _recording;
    [_flashButton setImage:TGStoryCameraFlashIcon(_flashMode) forState:UIControlStateNormal];
}

- (void)applyFlashMode
{
    AVCaptureDevice *device = _currentDevice;
    AVCaptureFlashMode flashMode = _flashMode;
    if (device == nil)
        return;
    [_sessionQueue dispatch:^
    {
        if (!device.hasFlash || ![device isFlashModeSupported:flashMode])
            return;
        if ([device lockForConfiguration:NULL])
        {
            device.flashMode = flashMode;
            [device unlockForConfiguration];
        }
    }];
}

- (void)setTorchEnabled:(bool)enabled
{
    AVCaptureDevice *device = _currentDevice;
    if (device == nil)
        return;
    AVCaptureTorchMode torchMode = enabled ? AVCaptureTorchModeOn : AVCaptureTorchModeOff;
    [_sessionQueue dispatch:^
    {
        if (!device.hasTorch || ![device isTorchModeSupported:torchMode] || device.torchMode == torchMode)
            return;
        if ([device lockForConfiguration:NULL])
        {
            device.torchMode = torchMode;
            [device unlockForConfiguration];
        }
    }];
}

- (void)configureConnection:(AVCaptureConnection *)connection
{
    if (connection.isVideoOrientationSupported)
        connection.videoOrientation = AVCaptureVideoOrientationPortrait;
    if (connection.isVideoMirroringSupported)
        connection.videoMirrored = _sessionVideoInput.device.position == AVCaptureDevicePositionFront;
}

#pragma mark - Actions

- (void)closeButtonPressed
{
    if (_finished)
        return;
    if (_recording)
    {
        _discardRecording = true;
        [self stopRecording];
    }
    if (self.cancelPressed != nil)
        self.cancelPressed();
}

- (void)galleryButtonPressed
{
    if (_finished || _recording || _capturing)
        return;
    if (self.galleryPressed != nil)
        self.galleryPressed();
}

- (void)flashButtonPressed
{
    if (_recording || _capturing)
        return;
    if (_flashMode == AVCaptureFlashModeOff)
        _flashMode = AVCaptureFlashModeOn;
    else if (_flashMode == AVCaptureFlashModeOn)
        _flashMode = AVCaptureFlashModeAuto;
    else
        _flashMode = AVCaptureFlashModeOff;
    [self applyFlashMode];
    [self updateFlashButton];
}

- (void)flipButtonPressed
{
    if (_recording || _capturing || _finished)
        return;
    AVCaptureDevicePosition position = _position == AVCaptureDevicePositionBack ? AVCaptureDevicePositionFront : AVCaptureDevicePositionBack;
    AVCaptureDevice *device = TGStoryCameraDevice(position);
    if (device == nil)
        return;
    _position = position;
    _flipButton.userInteractionEnabled = false;

    [UIView animateWithDuration:0.15 animations:^
    {
        _blinkView.alpha = 1.0f;
    }];

    AVCaptureSession *session = _session;
    __weak TGStoryCameraController *weakSelf = self;
    [_sessionQueue dispatch:^
    {
        __strong TGStoryCameraController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;

        AVCaptureDeviceInput *previousInput = strongSelf->_sessionVideoInput;
        AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:NULL];
        if (input != nil)
        {
            [session beginConfiguration];
            if (previousInput != nil)
                [session removeInput:previousInput];
            session.sessionPreset = AVCaptureSessionPresetMedium;
            if ([session canAddInput:input])
            {
                [session addInput:input];
                strongSelf->_sessionVideoInput = input;
                if ([session canSetSessionPreset:AVCaptureSessionPresetHigh])
                    session.sessionPreset = AVCaptureSessionPresetHigh;
            }
            else if (previousInput != nil && [session canAddInput:previousInput])
            {
                [session addInput:previousInput];
                if ([session canSetSessionPreset:AVCaptureSessionPresetHigh])
                    session.sessionPreset = AVCaptureSessionPresetHigh;
            }
            [session commitConfiguration];
        }

        bool switched = input != nil && strongSelf->_sessionVideoInput == input;
        AVCaptureDevice *currentDevice = strongSelf->_sessionVideoInput.device;
        TGDispatchOnMainThread(^
        {
            __strong TGStoryCameraController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            if (!switched)
                strongSelf->_position = position == AVCaptureDevicePositionBack ? AVCaptureDevicePositionFront : AVCaptureDevicePositionBack;
            strongSelf->_currentDevice = currentDevice;
            strongSelf->_flipButton.userInteractionEnabled = true;
            [strongSelf applyFlashMode];
            [strongSelf updateFlashButton];
            [UIView animateWithDuration:0.25 animations:^
            {
                strongSelf->_blinkView.alpha = 0.0f;
            }];
        });
    }];
}

- (void)previewTapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateRecognized || _finished)
        return;
    CGPoint point = [recognizer locationInView:_previewView];
    CGSize size = _previewView.bounds.size;
    if (size.width < 1.0f || size.height < 1.0f)
        return;

    CGPoint devicePoint = CGPointMake(point.y / size.height, 1.0f - point.x / size.width);
    if (_position == AVCaptureDevicePositionFront)
        devicePoint.y = point.x / size.width;
    if ([_previewLayer respondsToSelector:@selector(captureDevicePointOfInterestForPoint:)])
        devicePoint = [_previewLayer captureDevicePointOfInterestForPoint:point];

    AVCaptureDevice *device = _currentDevice;
    if (device == nil)
        return;
    [_sessionQueue dispatch:^
    {
        if (![device lockForConfiguration:NULL])
            return;
        if (device.isFocusPointOfInterestSupported && [device isFocusModeSupported:AVCaptureFocusModeAutoFocus])
        {
            device.focusPointOfInterest = devicePoint;
            device.focusMode = AVCaptureFocusModeAutoFocus;
        }
        if (device.isExposurePointOfInterestSupported && [device isExposureModeSupported:AVCaptureExposureModeContinuousAutoExposure])
        {
            device.exposurePointOfInterest = devicePoint;
            device.exposureMode = AVCaptureExposureModeContinuousAutoExposure;
        }
        [device unlockForConfiguration];
    }];

    [_focusView.layer removeAllAnimations];
    _focusView.center = [self.view convertPoint:point fromView:_previewView];
    _focusView.transform = CGAffineTransformMakeScale(1.4f, 1.4f);
    _focusView.alpha = 1.0f;
    [UIView animateWithDuration:0.2 animations:^
    {
        _focusView.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished)
    {
        if (!finished)
            return;
        [UIView animateWithDuration:0.3 delay:0.6 options:0 animations:^
        {
            _focusView.alpha = 0.0f;
        } completion:nil];
    }];
}

#pragma mark - Shutter

- (void)shutterTouchDown
{
    if (_finished || _capturing || _recording)
        return;
    _shutterDown = true;
    [_holdTimer invalidate];
    _holdTimer = nil;
    if (_hasMovieOutput)
        _holdTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(holdTimerFired) interval:TGStoryCameraHoldDelay repeat:false];
}

- (void)holdTimerFired
{
    _holdTimer = nil;
    if (_shutterDown)
        [self startRecording];
}

- (void)shutterTouchUp
{
    if (!_shutterDown)
        return;
    _shutterDown = false;

    if (_recording)
    {
        [self stopRecording];
        return;
    }

    [_holdTimer invalidate];
    _holdTimer = nil;
    [self takePhoto];
}

- (void)takePhoto
{
    if (_finished || _capturing || _recording)
        return;
    AVCaptureStillImageOutput *imageOutput = _imageOutput;
    if (imageOutput == nil)
        return;
    _capturing = true;

    __weak TGStoryCameraController *weakSelf = self;
    void (^completion)(UIImage *) = ^(UIImage *image)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGStoryCameraController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_capturing = false;
            if (image == nil || strongSelf->_finished)
                return;
            strongSelf->_finished = true;
            strongSelf->_blinkView.alpha = 1.0f;
            [UIView animateWithDuration:0.3 animations:^
            {
                strongSelf->_blinkView.alpha = 0.0f;
            }];
            if (strongSelf.finishedWithImage != nil)
                strongSelf.finishedWithImage(image);
        });
    };

    [_sessionQueue dispatch:^
    {
        __strong TGStoryCameraController *strongSelf = weakSelf;
        AVCaptureConnection *connection = TGStoryCameraVideoConnection(imageOutput);
        if (strongSelf == nil || connection == nil || !connection.isEnabled || !connection.isActive)
        {
            completion(nil);
            return;
        }
        [strongSelf configureConnection:connection];
        [imageOutput captureStillImageAsynchronouslyFromConnection:connection completionHandler:^(CMSampleBufferRef sampleBuffer, NSError *error)
        {
            UIImage *image = nil;
            if (sampleBuffer != NULL && error == nil)
            {
                NSData *data = [AVCaptureStillImageOutput jpegStillImageNSDataRepresentation:sampleBuffer];
                if (data.length != 0)
                    image = [[UIImage alloc] initWithData:data];
            }
            completion(image);
        }];
    }];
}

- (void)setRecordingInterface:(bool)recording
{
    [_shutterView setRecording:recording];
    _timeLabel.hidden = !recording;
    _hintLabel.hidden = recording || !_hasMovieOutput;
    [UIView animateWithDuration:0.2 animations:^
    {
        CGFloat alpha = recording ? 0.0f : 1.0f;
        _galleryButton.alpha = alpha;
        _flipButton.alpha = alpha;
        _flashButton.alpha = alpha;
    }];
}

- (void)updateTimeLabel
{
    NSTimeInterval elapsed = _recordingStartTime > DBL_EPSILON ? CFAbsoluteTimeGetCurrent() - _recordingStartTime : 0.0;
    int seconds = (int)ceil(MAX(0.0, _maximumVideoDuration - elapsed));
    if (_maximumVideoDuration <= DBL_EPSILON)
        seconds = (int)elapsed;
    _timeLabel.text = [[NSString alloc] initWithFormat:@"%d:%02d", seconds / 60, seconds % 60];
}

- (void)startRecording
{
    if (_finished || _capturing || _recording)
        return;
    AVCaptureMovieFileOutput *movieOutput = _movieOutput;
    if (movieOutput == nil)
        return;

    _recording = true;
    _stopRequested = false;
    _discardRecording = false;
    _recordingStartTime = 0.0;
    [self setRecordingInterface:true];
    [self updateTimeLabel];
    if (_flashMode == AVCaptureFlashModeOn)
        [self setTorchEnabled:true];

    NSString *fileName = [[NSString alloc] initWithFormat:@"story-capture-%x%x.mov", (int)arc4random(), (int)arc4random()];
    NSURL *outputURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:fileName]];

    __weak TGStoryCameraController *weakSelf = self;
    [_sessionQueue dispatch:^
    {
        __strong TGStoryCameraController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        AVCaptureConnection *connection = TGStoryCameraVideoConnection(movieOutput);
        if (connection == nil || !connection.isEnabled || !connection.isActive)
        {
            TGDispatchOnMainThread(^
            {
                __strong TGStoryCameraController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf recordingEndedWithURL:nil];
            });
            return;
        }
        [strongSelf configureConnection:connection];
        [movieOutput startRecordingToOutputFileURL:outputURL recordingDelegate:strongSelf];
    }];
}

- (void)stopRecording
{
    _stopRequested = true;
    AVCaptureMovieFileOutput *movieOutput = _movieOutput;
    [_sessionQueue dispatch:^
    {
        if (movieOutput.isRecording)
            [movieOutput stopRecording];
    }];
}

- (void)recordingEndedWithURL:(NSURL *)outputURL
{
    _recording = false;
    _shutterDown = false;
    [_timeTimer invalidate];
    _timeTimer = nil;
    [self setTorchEnabled:false];
    [self setRecordingInterface:false];
    [self updateFlashButton];

    if (outputURL == nil)
        return;
    if (_discardRecording || _finished)
    {
        [[NSFileManager defaultManager] removeItemAtURL:outputURL error:NULL];
        return;
    }
    _finished = true;
    if (self.finishedWithVideoURL != nil)
        self.finishedWithVideoURL(outputURL);
}

- (void)captureOutput:(AVCaptureFileOutput *)__unused captureOutput didStartRecordingToOutputFileAtURL:(NSURL *)__unused fileURL fromConnections:(NSArray *)__unused connections
{
    __weak TGStoryCameraController *weakSelf = self;
    TGDispatchOnMainThread(^
    {
        __strong TGStoryCameraController *strongSelf = weakSelf;
        if (strongSelf == nil || !strongSelf->_recording)
            return;
        if (strongSelf->_stopRequested)
        {
            [strongSelf stopRecording];
            return;
        }
        strongSelf->_recordingStartTime = CFAbsoluteTimeGetCurrent();
        [strongSelf updateTimeLabel];
        if (strongSelf->_maximumVideoDuration > DBL_EPSILON)
            [strongSelf->_shutterView startProgressWithDuration:strongSelf->_maximumVideoDuration];
        [strongSelf->_timeTimer invalidate];
        strongSelf->_timeTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:strongSelf action:@selector(updateTimeLabel) interval:0.25 repeat:true];
    });
}

- (void)captureOutput:(AVCaptureFileOutput *)__unused captureOutput didFinishRecordingToOutputFileAtURL:(NSURL *)outputFileURL fromConnections:(NSArray *)__unused connections error:(NSError *)error
{
    bool success = error == nil;
    if (error != nil)
    {
        id finished = [error.userInfo objectForKey:AVErrorRecordingSuccessfullyFinishedKey];
        success = finished != nil && [finished boolValue];
    }

    __weak TGStoryCameraController *weakSelf = self;
    TGDispatchOnMainThread(^
    {
        __strong TGStoryCameraController *strongSelf = weakSelf;
        if (!success || strongSelf == nil)
        {
            if (outputFileURL != nil)
                [[NSFileManager defaultManager] removeItemAtURL:outputFileURL error:NULL];
            if (strongSelf != nil)
                [strongSelf recordingEndedWithURL:nil];
            return;
        }
        [strongSelf recordingEndedWithURL:outputFileURL];
    });
}

@end

#endif
