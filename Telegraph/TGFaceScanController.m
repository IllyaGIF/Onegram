#import "TGFaceScanController.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#if defined(__arm64__)
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#endif

#import "TGAccessChecker.h"
#import "TGAgeModel.h"
#import "TGFaceAgeAnalyzer.h"
#import "TGFaceScanFrameView.h"
#import "TGPrivacyInterface.h"

static const NSInteger TGFaceScanSegmentCount = 16;
static const double TGFaceScanMotionThreshold = 0.07;
static const double TGFaceScanMinimumPoseChange = 0.02;
static const double TGFaceScanCenterDistance = 0.24;
static const NSTimeInterval TGFaceScanSegmentDwellTime = 0.05;
static const NSTimeInterval TGFaceScanPositioningTime = 1.0;
static const NSTimeInterval TGFaceScanCompletionDelay = 0.3;
static const NSTimeInterval TGFaceScanResultDelay = 1.0;
static const NSTimeInterval TGFaceScanTransitionDuration = 0.3;
static const CGFloat TGFaceScanCircleRadius = 130.0f;
static const CGFloat TGFaceScanFrameSide = 292.0f;
static const CGFloat TGFaceScanTopOffset = 212.0f;
static const CGFloat TGFaceScanCutoutCornerRadius = 20.0f;

typedef enum {
    TGFaceScanStateWaitingForFace,
    TGFaceScanStatePositioning,
    TGFaceScanStateReadyToStart,
    TGFaceScanStateTracking,
    TGFaceScanStateCompleted
} TGFaceScanState;

#if defined(__arm64__)
@interface TGFaceScanController () <AVCaptureVideoDataOutputSampleBufferDelegate>
#else
@interface TGFaceScanController ()
#endif
{
    void (^_completion)(int32_t age);
    TGFaceScanState _state;
    TGFaceAgeAnalyzer *_analyzer;
    SMetaDisposable *_modelDisposable;
    NSMutableSet *_completedSegments;
    NSMutableArray *_ages;
    TGFacePose *_centerPose;
    TGFacePose *_lastPose;
    NSInteger _currentSegment;
    NSTimer *_positioningTimer;
    NSTimer *_segmentTimer;

    UIView *_previewView;
    CAShapeLayer *_dimLayer;
    TGFaceScanFrameView *_frameView;
    UILabel *_instructionLabel;
    TGModernButton *_cancelButton;

#if defined(__arm64__)
    AVCaptureSession *_session;
    AVCaptureVideoPreviewLayer *_previewLayer;
    AVCaptureVideoDataOutput *_videoOutput;
    dispatch_queue_t _videoQueue;
#endif
}

@end

@implementation TGFaceScanController

#if defined(__arm64__)
+ (AVCaptureDevice *)frontCamera
{
    for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo])
    {
        if (device.position == AVCaptureDevicePositionFront)
            return device;
    }
    return nil;
}
#endif

+ (bool)isSupported
{
#if defined(__arm64__)
    return [TGFaceAgeAnalyzer isSupported] && [self frontCamera] != nil;
#else
    return false;
#endif
}

+ (void)presentFromController:(UIViewController *)controller completion:(void (^)(int32_t age))completion
{
#if defined(__arm64__)
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted)
    {
        TGDispatchOnMainThread(^
        {
            if (!granted)
            {
                [[[TGAccessChecker alloc] init] checkCameraAuthorizationStatusForIntent:TGCameraAccessIntentDefault alertDismissCompletion:nil];
                return;
            }
            TGFaceScanController *scanController = [[TGFaceScanController alloc] initWithCompletion:completion];
            scanController.modalPresentationStyle = UIModalPresentationFullScreen;
            [controller presentViewController:scanController animated:true completion:nil];
        });
    }];
#endif
}

- (instancetype)initWithCompletion:(void (^)(int32_t age))completion
{
    self = [super init];
    if (self != nil)
    {
        _completion = [completion copy];
        _completedSegments = [[NSMutableSet alloc] init];
        _ages = [[NSMutableArray alloc] init];
        _currentSegment = NSNotFound;
        _analyzer = [[TGFaceAgeAnalyzer alloc] init];
        _modelDisposable = [[SMetaDisposable alloc] init];
#if defined(__arm64__)
        _videoQueue = dispatch_queue_create("org.onegram.facescan", DISPATCH_QUEUE_SERIAL);
#endif
        [self loadModel];
    }
    return self;
}

- (void)dealloc
{
    [_modelDisposable dispose];
    [_positioningTimer invalidate];
    [_segmentTimer invalidate];
}

- (void)loadModel
{
    TGFaceAgeAnalyzer *analyzer = _analyzer;
    SSignal *loaded = [[TGAgeModel modelPath] mapToSignal:^SSignal *(NSString *path)
    {
        return [[SSignal defer:^SSignal *
        {
            return [analyzer loadModelAtPath:path] ? [SSignal complete] : [SSignal fail:nil];
        }] startOn:[SQueue concurrentDefaultQueue]];
    }];
    __weak TGFaceScanController *weakSelf = self;
    [_modelDisposable setDisposable:[[loaded deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGFaceScanController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf cancelPressed];
        [TGPrivacyInterface presentNotice:TGLocalized(@"Login.UnknownError")];
    } completed:nil]];
}

#pragma mark - Interface

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [UIColor blackColor];

    _previewView = [[UIView alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:_previewView];

    _dimLayer = [CAShapeLayer layer];
    _dimLayer.fillColor = [UIColor blackColor].CGColor;
    _dimLayer.fillRule = kCAFillRuleEvenOdd;
    [self.view.layer addSublayer:_dimLayer];

    _frameView = [[TGFaceScanFrameView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGFaceScanFrameSide, TGFaceScanFrameSide)];
    [self.view addSubview:_frameView];

    _instructionLabel = [[UILabel alloc] init];
    _instructionLabel.backgroundColor = [UIColor clearColor];
    _instructionLabel.font = TGMediumSystemFontOfSize(20.0f);
    _instructionLabel.textColor = [UIColor whiteColor];
    _instructionLabel.textAlignment = NSTextAlignmentCenter;
    _instructionLabel.numberOfLines = 3;
    [self.view addSubview:_instructionLabel];

    _cancelButton = [[TGModernButton alloc] init];
    _cancelButton.titleLabel.font = TGSystemFontOfSize(17.0f);
    [_cancelButton setTitle:TGLocalized(@"Common.Cancel") forState:UIControlStateNormal];
    [_cancelButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_cancelButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_cancelButton];

#if defined(__arm64__)
    [self setupCapture];
#endif
    [self updateInterface];
}

- (bool)showsCircle
{
    return _state == TGFaceScanStateReadyToStart || _state == TGFaceScanStateTracking || _state == TGFaceScanStateCompleted;
}

- (CGPoint)scanCenter
{
    CGSize size = self.view.bounds.size;
    CGFloat lowestCenter = size.height - TGFaceScanFrameSide / 2.0f - 150.0f;
    return CGPointMake(CGFloor(size.width / 2.0f), MAX(TGFaceScanFrameSide / 2.0f + 20.0f, MIN(TGFaceScanTopOffset, lowestCenter)));
}

- (void)updateInterface
{
    TGFaceScanFrameState frameState = _state == TGFaceScanStateCompleted ? TGFaceScanFrameStateSuccess : ([self showsCircle] ? TGFaceScanFrameStateSegments : TGFaceScanFrameStateViewFinder);
    [_frameView setState:frameState completedSegments:_completedSegments];
    if (_state == TGFaceScanStateCompleted)
        _instructionLabel.text = @"";
    else
        _instructionLabel.text = [self showsCircle] ? TGLocalized(@"FaceScan.Instruction.Rotate") : TGLocalized(@"FaceScan.Instruction.Position");
    _cancelButton.alpha = _state == TGFaceScanStateCompleted ? 0.0f : 1.0f;
    [self layoutInterfaceAnimated:true];
}

- (void)layoutInterfaceAnimated:(bool)animated
{
    CGRect bounds = self.view.bounds;
    CGPoint center = [self scanCenter];
    _frameView.center = center;
    CGFloat textWidth = bounds.size.width - 32.0f;
    CGSize textSize = [_instructionLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    _instructionLabel.frame = CGRectMake(16.0f, center.y + TGFaceScanFrameSide / 2.0f + 40.0f, textWidth, CGCeil(textSize.height));
    CGFloat bottomInset = self.controllerSafeAreaInset.bottom;
    _cancelButton.frame = CGRectMake(CGFloor((bounds.size.width - 200.0f) / 2.0f), bounds.size.height - 44.0f - 12.0f - bottomInset, 200.0f, 44.0f);

#if defined(__arm64__)
    _previewView.frame = CGRectMake(0.0f, center.y - bounds.size.height / 2.0f, bounds.size.width, bounds.size.height);
    _previewLayer.frame = _previewView.bounds;
#endif

    CGFloat halfSide = TGFaceScanCircleRadius;
    CGRect cutout = CGRectMake(center.x - halfSide, center.y - halfSide, halfSide * 2.0f, halfSide * 2.0f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:bounds];
    [path appendPath:[UIBezierPath bezierPathWithRoundedRect:cutout cornerRadius:[self showsCircle] ? halfSide : TGFaceScanCutoutCornerRadius]];
    if (animated && _dimLayer.path != NULL)
    {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"path"];
        animation.fromValue = (__bridge id)_dimLayer.path;
        animation.toValue = (__bridge id)path.CGPath;
        animation.duration = TGFaceScanTransitionDuration;
        [_dimLayer addAnimation:animation forKey:@"path"];
    }
    _dimLayer.path = path.CGPath;
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    [self layoutInterfaceAnimated:false];
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait;
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
}

- (void)cancelPressed
{
    [self stop];
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)stop
{
    [_positioningTimer invalidate];
    [_segmentTimer invalidate];
#if defined(__arm64__)
    [_videoOutput setSampleBufferDelegate:nil queue:NULL];
    AVCaptureSession *session = _session;
    dispatch_async(_videoQueue, ^
    {
        [session stopRunning];
    });
#endif
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    [self stop];
}

#pragma mark - Camera

#if defined(__arm64__)
- (void)setupCapture
{
    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:[TGFaceScanController frontCamera] error:NULL];
    AVCaptureSession *session = [[AVCaptureSession alloc] init];
    AVCaptureVideoDataOutput *output = [[AVCaptureVideoDataOutput alloc] init];
    if (input == nil || ![session canAddInput:input] || ![session canAddOutput:output])
        return;
    [session beginConfiguration];
    session.sessionPreset = AVCaptureSessionPresetHigh;
    [session addInput:input];
    output.alwaysDiscardsLateVideoFrames = true;
    [output setSampleBufferDelegate:self queue:_videoQueue];
    [session addOutput:output];
    [session commitConfiguration];
    _session = session;
    _videoOutput = output;
    _previewLayer = [[AVCaptureVideoPreviewLayer alloc] initWithSession:session];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    [_previewView.layer addSublayer:_previewLayer];
    dispatch_async(_videoQueue, ^
    {
        [session startRunning];
    });
}

- (void)captureOutput:(AVCaptureOutput *)__unused output didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer fromConnection:(AVCaptureConnection *)__unused connection
{
    CVPixelBufferRef pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (pixelBuffer == NULL)
        return;
    __weak TGFaceScanController *weakSelf = self;
    [_analyzer analyzePixelBuffer:pixelBuffer faceDetected:^(bool visible, TGFacePose *pose)
    {
        TGDispatchOnMainThread(^
        {
            [weakSelf faceVisible:visible pose:pose];
        });
    } ageEstimated:^(double age)
    {
        TGDispatchOnMainThread(^
        {
            [weakSelf addAge:age];
        });
    }];
}
#endif

#pragma mark - Tracking

- (void)addAge:(double)age
{
    [_ages addObject:@(age)];
}

- (void)faceVisible:(bool)visible pose:(TGFacePose *)pose
{
    if (!visible)
    {
        if (_state == TGFaceScanStateTracking || _state == TGFaceScanStateReadyToStart)
            [self resetTracking];
        return;
    }
    if (pose == nil)
        return;
    double distance = hypot(pose.center.x - 0.5, pose.center.y - 0.5);
    if (distance >= TGFaceScanCenterDistance)
    {
        if (_state == TGFaceScanStateTracking)
            [self resetTracking];
        return;
    }
    if (_state == TGFaceScanStateWaitingForFace)
    {
        _state = TGFaceScanStatePositioning;
        _positioningTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(positioningFinished) interval:TGFaceScanPositioningTime repeat:false];
    }
    else if (_state == TGFaceScanStateReadyToStart)
    {
        _centerPose = pose;
        _state = TGFaceScanStateTracking;
    }
    else if (_state == TGFaceScanStateTracking)
        [self trackPose:pose];
}

- (void)positioningFinished
{
    _positioningTimer = nil;
    _state = TGFaceScanStateReadyToStart;
    [self updateInterface];
}

- (void)trackPose:(TGFacePose *)pose
{
    if (_lastPose != nil && fabs(pose.yaw - _lastPose.yaw) < TGFaceScanMinimumPoseChange && fabs(pose.pitch - _lastPose.pitch) < TGFaceScanMinimumPoseChange)
        return;
    _lastPose = pose;
    double yaw = pose.yaw - _centerPose.yaw;
    double pitch = pose.pitch - _centerPose.pitch;
    if (hypot(yaw, pitch) <= TGFaceScanMotionThreshold)
        return;
    double normalizedAngle = (atan2(-yaw, pitch) + M_PI) / (2.0 * M_PI);
    NSInteger segment = (NSInteger)(normalizedAngle * TGFaceScanSegmentCount) % TGFaceScanSegmentCount;
    if (_currentSegment == segment)
        return;
    _currentSegment = segment;
    [_segmentTimer invalidate];
    _segmentTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(fillCurrentSegment) interval:TGFaceScanSegmentDwellTime repeat:false];
}

- (void)fillCurrentSegment
{
    _segmentTimer = nil;
    if (_state != TGFaceScanStateTracking || _currentSegment == NSNotFound || [_completedSegments containsObject:@(_currentSegment)])
        return;
    [_completedSegments addObject:@(_currentSegment)];
    [self updateInterface];
    if ((NSInteger)_completedSegments.count >= TGFaceScanSegmentCount)
        [self performSelector:@selector(circleCompleted) withObject:nil afterDelay:TGFaceScanCompletionDelay];
}

- (void)circleCompleted
{
    if ((NSInteger)_completedSegments.count < TGFaceScanSegmentCount)
        return;
    _state = TGFaceScanStateCompleted;
    [self updateInterface];
    [self performSelector:@selector(reportAge) withObject:nil afterDelay:TGFaceScanResultDelay];
}

- (void)reportAge
{
    if (_ages.count == 0)
    {
        [_completedSegments removeAllObjects];
        _currentSegment = NSNotFound;
        _state = TGFaceScanStateTracking;
        [self updateInterface];
        return;
    }
    int32_t averageAge = [[_ages valueForKeyPath:@"@avg.self"] intValue];
    void (^completion)(int32_t) = _completion;
    _completion = nil;
    [self stop];
    [self.presentingViewController dismissViewControllerAnimated:true completion:^
    {
        if (completion != nil)
            completion(averageAge);
    }];
}

- (void)resetTracking
{
    [_positioningTimer invalidate];
    [_segmentTimer invalidate];
    _positioningTimer = nil;
    _segmentTimer = nil;
    _state = TGFaceScanStateWaitingForFace;
    [_completedSegments removeAllObjects];
    _currentSegment = NSNotFound;
    _centerPose = nil;
    _lastPose = nil;
    [self updateInterface];
}

@end
