#import "TGQRCodeScanController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../OnegramPlatform/OGPlatformQRCode.h"
#import "TGApplication.h"

#import <QuartzCore/QuartzCore.h>

#if !defined(ONEGRAM_ARMV6)
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#endif

static const CGFloat TGQRCodeScanCornerRadius = 18.0f;
static const CGFloat TGQRCodeScanBracketLength = 34.0f;
static const NSTimeInterval TGQRCodeScanLostTimeout = 0.6;

static CGPoint TGQRCodeScanUnit(CGPoint from, CGPoint to)
{
    CGFloat dx = to.x - from.x;
    CGFloat dy = to.y - from.y;
    CGFloat length = (CGFloat)sqrt(dx * dx + dy * dy);
    if (length < 0.001f)
        return CGPointZero;
    return CGPointMake(dx / length, dy / length);
}

static CGFloat TGQRCodeScanDistance(CGPoint a, CGPoint b)
{
    CGFloat dx = b.x - a.x;
    CGFloat dy = b.y - a.y;
    return (CGFloat)sqrt(dx * dx + dy * dy);
}

static CGPathRef TGQRCodeScanCreatePath(const CGPoint *corners, bool brackets)
{
    CGFloat shortestEdge = CGFLOAT_MAX;
    for (int index = 0; index < 4; index++)
        shortestEdge = MIN(shortestEdge, TGQRCodeScanDistance(corners[index], corners[(index + 1) % 4]));
    CGFloat radius = MIN(TGQRCodeScanCornerRadius, shortestEdge / 4.0f);
    CGFloat bracketLength = MIN(TGQRCodeScanBracketLength, shortestEdge / 2.5f);
    CGMutablePathRef path = CGPathCreateMutable();
    for (int index = 0; index < 4; index++)
    {
        CGPoint corner = corners[index];
        CGPoint previous = corners[(index + 3) % 4];
        CGPoint next = corners[(index + 1) % 4];
        if (brackets)
        {
            CGPoint toPrevious = TGQRCodeScanUnit(corner, previous);
            CGPoint toNext = TGQRCodeScanUnit(corner, next);
            CGPathMoveToPoint(path, NULL, corner.x + toPrevious.x * bracketLength, corner.y + toPrevious.y * bracketLength);
            CGPathAddArcToPoint(path, NULL, corner.x, corner.y, corner.x + toNext.x * bracketLength, corner.y + toNext.y * bracketLength, radius);
            CGPathAddLineToPoint(path, NULL, corner.x + toNext.x * bracketLength, corner.y + toNext.y * bracketLength);
        }
        else
        {
            CGPoint middle = CGPointMake((previous.x + corner.x) / 2.0f, (previous.y + corner.y) / 2.0f);
            if (index == 0)
                CGPathMoveToPoint(path, NULL, middle.x, middle.y);
            else
                CGPathAddLineToPoint(path, NULL, middle.x, middle.y);
            CGPathAddArcToPoint(path, NULL, corner.x, corner.y, next.x, next.y, radius);
        }
    }
    if (!brackets)
        CGPathCloseSubpath(path);
    return path;
}

#if !defined(ONEGRAM_ARMV6)
@interface TGQRCodeScanController () <AVCaptureVideoDataOutputSampleBufferDelegate>
#else
@interface TGQRCodeScanController ()
#endif
{
    NSString *_titleText;
    NSString *_hintText;
    NSString *_invalidHintText;
    
    UIView *_previewView;
    CAShapeLayer *_dimLayer;
    CAShapeLayer *_frameLayer;
    UILabel *_titleLabel;
    UILabel *_hintLabel;
    UILabel *_invalidLabel;
    TGModernButton *_cancelButton;
    TGModernButton *_torchButton;
    
    CGPoint _currentCorners[4];
    bool _tracking;
    bool _finished;
    NSString *_reportedPayload;
    bool _statusBarWasHidden;
    NSTimer *_lostTimer;
    NSTimer *_invalidTimer;
    
#if !defined(ONEGRAM_ARMV6)
    AVCaptureSession *_session;
    AVCaptureDevice *_device;
    AVCaptureVideoPreviewLayer *_previewLayer;
    AVCaptureVideoDataOutput *_videoOutput;
    dispatch_queue_t _videoQueue;
    OGPlatformQRCodeDetector *_detector;
#endif
}

@end

@implementation TGQRCodeScanController

+ (bool)isAvailable
{
#if defined(ONEGRAM_ARMV6)
    return false;
#else
    if (NSClassFromString(@"AVCaptureVideoDataOutput") == nil)
        return false;
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo] != nil;
#endif
}

- (instancetype)initWithTitle:(NSString *)title hint:(NSString *)hint invalidHint:(NSString *)invalidHint
{
    self = [super init];
    if (self != nil)
    {
        _titleText = title;
        _hintText = hint;
        _invalidHintText = invalidHint;
        self.wantsFullScreenLayout = true;
#if !defined(ONEGRAM_ARMV6)
        _videoQueue = dispatch_queue_create("org.onegram.qrscan", DISPATCH_QUEUE_SERIAL);
        _detector = [[OGPlatformQRCodeDetector alloc] init];
#endif
    }
    return self;
}

- (void)dealloc
{
    [_lostTimer invalidate];
    [_invalidTimer invalidate];
#if !defined(ONEGRAM_ARMV6)
    [_session stopRunning];
#if !OS_OBJECT_USE_OBJC
    if (_videoQueue != NULL)
        dispatch_release(_videoQueue);
#endif
#endif
}

- (UILabel *)overlayLabelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor whiteColor];
    label.font = font;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.35f];
    label.shadowOffset = CGSizeMake(0.0f, 1.0f);
    return label;
}

- (TGModernButton *)overlayButtonWithTitle:(NSString *)title action:(SEL)action
{
    TGModernButton *button = [[TGModernButton alloc] init];
    button.modernHighlight = true;
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.titleLabel.font = TGMediumSystemFontOfSize(17.0f);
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
    [self.view addSubview:_previewView];
    
    _dimLayer = [CAShapeLayer layer];
    _dimLayer.fillColor = [UIColor colorWithWhite:0.0f alpha:0.55f].CGColor;
    _dimLayer.fillRule = kCAFillRuleEvenOdd;
    [self.view.layer addSublayer:_dimLayer];
    
    _frameLayer = [CAShapeLayer layer];
    _frameLayer.fillColor = [UIColor clearColor].CGColor;
    _frameLayer.strokeColor = [UIColor whiteColor].CGColor;
    _frameLayer.lineWidth = 4.0f;
    _frameLayer.lineCap = kCALineCapRound;
    _frameLayer.lineJoin = kCALineJoinRound;
    [self.view.layer addSublayer:_frameLayer];
    
    _titleLabel = [self overlayLabelWithFont:TGBoldSystemFontOfSize(22.0f)];
    _titleLabel.text = _titleText;
    [self.view addSubview:_titleLabel];
    
    _hintLabel = [self overlayLabelWithFont:TGSystemFontOfSize(15.0f)];
    _hintLabel.text = _hintText;
    [self.view addSubview:_hintLabel];
    
    _invalidLabel = [self overlayLabelWithFont:TGMediumSystemFontOfSize(15.0f)];
    _invalidLabel.text = _invalidHintText;
    _invalidLabel.alpha = 0.0f;
    [self.view addSubview:_invalidLabel];
    
    _cancelButton = [self overlayButtonWithTitle:TGLocalized(@"Common.Cancel") action:@selector(cancelPressed)];
    [self.view addSubview:_cancelButton];
    
    _torchButton = [self overlayButtonWithTitle:TGLocalized(@"QRScan.TorchOn") action:@selector(torchPressed)];
    _torchButton.hidden = true;
    [self.view addSubview:_torchButton];
    
#if !defined(ONEGRAM_ARMV6)
    [self setupCapture];
#endif
    [self layoutOverlay];
}

#if !defined(ONEGRAM_ARMV6)
- (void)setupCapture
{
    _device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (_device == nil)
        return;
    NSError *error = nil;
    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:_device error:&error];
    if (input == nil)
        return;
    
    _session = [[AVCaptureSession alloc] init];
    if ([_session canSetSessionPreset:AVCaptureSessionPreset640x480])
        _session.sessionPreset = AVCaptureSessionPreset640x480;
    if (![_session canAddInput:input])
    {
        _session = nil;
        return;
    }
    [_session addInput:input];
    
    AVCaptureVideoDataOutput *output = [[AVCaptureVideoDataOutput alloc] init];
    output.alwaysDiscardsLateVideoFrames = true;
    NSNumber *planarFormat = @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
    NSNumber *format = [output.availableVideoCVPixelFormatTypes containsObject:planarFormat] ? planarFormat : @(kCVPixelFormatType_32BGRA);
    output.videoSettings = @{ (__bridge NSString *)kCVPixelBufferPixelFormatTypeKey: format };
    [output setSampleBufferDelegate:self queue:_videoQueue];
    if (![_session canAddOutput:output])
    {
        _session = nil;
        return;
    }
    [_session addOutput:output];
    _videoOutput = output;
    
    if ([_device lockForConfiguration:NULL])
    {
        if ([_device isFocusModeSupported:AVCaptureFocusModeContinuousAutoFocus])
            _device.focusMode = AVCaptureFocusModeContinuousAutoFocus;
        [_device unlockForConfiguration];
    }
    
    _previewLayer = [[AVCaptureVideoPreviewLayer alloc] initWithSession:_session];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _previewLayer.frame = _previewView.bounds;
    [_previewView.layer addSublayer:_previewLayer];
    
    _torchButton.hidden = !_device.hasTorch;
}
#endif

- (CGFloat)textBottom
{
    CGRect bounds = self.view.bounds;
    CGFloat textWidth = bounds.size.width - 48.0f;
    CGSize hintSize = [_hintLabel.text sizeWithFont:_hintLabel.font constrainedToSize:CGSizeMake(textWidth, 100.0f) lineBreakMode:NSLineBreakByWordWrapping];
    return 54.0f + 28.0f + 6.0f + CGCeil(hintSize.height);
}

- (CGRect)scanFrame
{
    CGRect bounds = self.view.bounds;
    CGFloat top = [self textBottom] + 20.0f;
    CGFloat bottom = bounds.size.height - 72.0f - 16.0f;
    CGFloat side = CGFloor(MIN(MIN(bounds.size.width, bounds.size.height) * 0.72f, bottom - top));
    side = MAX(120.0f, side);
    CGFloat y = top + MAX(0.0f, CGFloor((bottom - top - side) / 2.0f));
    return CGRectMake(CGFloor((bounds.size.width - side) / 2.0f), y, side, side);
}

- (void)defaultCorners:(CGPoint *)corners
{
    CGRect frame = [self scanFrame];
    corners[0] = CGPointMake(CGRectGetMinX(frame), CGRectGetMinY(frame));
    corners[1] = CGPointMake(CGRectGetMaxX(frame), CGRectGetMinY(frame));
    corners[2] = CGPointMake(CGRectGetMaxX(frame), CGRectGetMaxY(frame));
    corners[3] = CGPointMake(CGRectGetMinX(frame), CGRectGetMaxY(frame));
}

- (void)applyCorners:(const CGPoint *)corners animated:(bool)animated
{
    memcpy(_currentCorners, corners, sizeof(_currentCorners));
    CGPathRef holePath = TGQRCodeScanCreatePath(corners, false);
    CGMutablePathRef dimPath = CGPathCreateMutable();
    CGPathAddRect(dimPath, NULL, self.view.bounds);
    CGPathAddPath(dimPath, NULL, holePath);
    CGPathRef bracketPath = TGQRCodeScanCreatePath(corners, true);
    
    if (animated)
    {
        CABasicAnimation *dimAnimation = [CABasicAnimation animationWithKeyPath:@"path"];
        CGPathRef dimFromPath = ((CAShapeLayer *)_dimLayer.presentationLayer).path ?: _dimLayer.path;
        dimAnimation.fromValue = (__bridge id)dimFromPath;
        dimAnimation.toValue = (__bridge id)dimPath;
        dimAnimation.duration = 0.2;
        dimAnimation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_dimLayer addAnimation:dimAnimation forKey:@"path"];
        
        CABasicAnimation *frameAnimation = [CABasicAnimation animationWithKeyPath:@"path"];
        CGPathRef frameFromPath = ((CAShapeLayer *)_frameLayer.presentationLayer).path ?: _frameLayer.path;
        frameAnimation.fromValue = (__bridge id)frameFromPath;
        frameAnimation.toValue = (__bridge id)bracketPath;
        frameAnimation.duration = 0.2;
        frameAnimation.timingFunction = dimAnimation.timingFunction;
        [_frameLayer addAnimation:frameAnimation forKey:@"path"];
    }
    
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _dimLayer.path = dimPath;
    _frameLayer.path = bracketPath;
    [CATransaction commit];
    
    CGPathRelease(holePath);
    CGPathRelease(dimPath);
    CGPathRelease(bracketPath);
}

- (void)layoutOverlay
{
    CGRect bounds = self.view.bounds;
#if !defined(ONEGRAM_ARMV6)
    _previewLayer.frame = _previewView.bounds;
#endif
    _dimLayer.frame = bounds;
    _frameLayer.frame = bounds;
    if (!_tracking)
    {
        CGPoint corners[4];
        [self defaultCorners:corners];
        [self applyCorners:corners animated:false];
    }
    
    CGRect frame = [self scanFrame];
    CGFloat textWidth = bounds.size.width - 48.0f;
    _titleLabel.frame = CGRectMake(24.0f, 54.0f, textWidth, 28.0f);
    CGFloat hintTop = CGRectGetMaxY(_titleLabel.frame) + 6.0f;
    _hintLabel.frame = CGRectMake(24.0f, hintTop, textWidth, [self textBottom] - hintTop);
    _invalidLabel.frame = CGRectMake(24.0f, CGRectGetMaxY(frame) + 12.0f, textWidth, 40.0f);
    
    _cancelButton.frame = CGRectMake(8.0f, 8.0f, 90.0f, 36.0f);
    _torchButton.frame = CGRectMake(CGFloor((bounds.size.width - 200.0f) / 2.0f), bounds.size.height - 72.0f, 200.0f, 44.0f);
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutOverlay];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    _statusBarWasHidden = [UIApplication sharedApplication].statusBarHidden;
    if (iosMajorVersion() < 7)
        [(TGApplication *)[UIApplication sharedApplication] forceSetStatusBarHidden:true withAnimation:animated ? UIStatusBarAnimationFade : UIStatusBarAnimationNone];
    else
    {
        SEL updateSelector = NSSelectorFromString(@"setNeedsStatusBarAppearanceUpdate");
        if ([self respondsToSelector:updateSelector])
            ((void (*)(id, SEL))[self methodForSelector:updateSelector])(self, updateSelector);
    }
    [self layoutOverlay];
#if !defined(ONEGRAM_ARMV6)
    [_videoOutput setSampleBufferDelegate:self queue:_videoQueue];
    dispatch_async(_videoQueue, ^
    {
        [_session startRunning];
    });
#endif
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    if (iosMajorVersion() < 7)
        [(TGApplication *)[UIApplication sharedApplication] forceSetStatusBarHidden:_statusBarWasHidden withAnimation:animated ? UIStatusBarAnimationFade : UIStatusBarAnimationNone];
    [self setTorchEnabled:false];
#if !defined(ONEGRAM_ARMV6)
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
#if !defined(ONEGRAM_ARMV6)
    [_videoOutput setSampleBufferDelegate:nil queue:NULL];
#endif
}

- (BOOL)prefersStatusBarHidden
{
    return true;
}

- (BOOL)shouldAutorotate
{
    return false;
}

- (NSUInteger)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait;
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation
{
    return interfaceOrientation == UIInterfaceOrientationPortrait;
}

- (void)setTorchEnabled:(bool)enabled
{
#if !defined(ONEGRAM_ARMV6)
    if (!_device.hasTorch)
        return;
    AVCaptureTorchMode mode = enabled ? AVCaptureTorchModeOn : AVCaptureTorchModeOff;
    if (_device.torchMode == mode || ![_device isTorchModeSupported:mode])
        return;
    if ([_device lockForConfiguration:NULL])
    {
        _device.torchMode = mode;
        [_device unlockForConfiguration];
    }
    [_torchButton setTitle:TGLocalized(enabled ? @"QRScan.TorchOff" : @"QRScan.TorchOn") forState:UIControlStateNormal];
#endif
}

- (void)torchPressed
{
#if !defined(ONEGRAM_ARMV6)
    [self setTorchEnabled:_device.torchMode != AVCaptureTorchModeOn];
#endif
}

- (void)cancelPressed
{
    if (_finished)
        return;
    _finished = true;
    if (_completion != nil)
        _completion(nil);
}

#if !defined(ONEGRAM_ARMV6)
- (void)captureOutput:(AVCaptureOutput *)__unused output didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer fromConnection:(AVCaptureConnection *)__unused connection
{
    CVImageBufferRef imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (imageBuffer == NULL)
        return;
    CVPixelBufferLockBaseAddress(imageBuffer, kCVPixelBufferLock_ReadOnly);
    NSArray *detections = nil;
    int width = 0;
    int height = 0;
    if (CVPixelBufferIsPlanar(imageBuffer))
    {
        width = (int)CVPixelBufferGetWidthOfPlane(imageBuffer, 0);
        height = (int)CVPixelBufferGetHeightOfPlane(imageBuffer, 0);
        detections = [_detector detectInGrayscalePixels:(const uint8_t *)CVPixelBufferGetBaseAddressOfPlane(imageBuffer, 0) width:width height:height bytesPerRow:CVPixelBufferGetBytesPerRowOfPlane(imageBuffer, 0)];
    }
    else
    {
        width = (int)CVPixelBufferGetWidth(imageBuffer);
        height = (int)CVPixelBufferGetHeight(imageBuffer);
        size_t bytesPerRow = CVPixelBufferGetBytesPerRow(imageBuffer);
        const uint8_t *source = (const uint8_t *)CVPixelBufferGetBaseAddress(imageBuffer);
        NSMutableData *gray = [[NSMutableData alloc] initWithLength:(NSUInteger)(width * height)];
        uint8_t *target = gray.mutableBytes;
        for (int row = 0; row < height; row++)
        {
            const uint8_t *pixel = source + (size_t)row * bytesPerRow;
            for (int column = 0; column < width; column++)
            {
                target[row * width + column] = (uint8_t)((pixel[0] * 29 + pixel[1] * 150 + pixel[2] * 77) >> 8);
                pixel += 4;
            }
        }
        detections = [_detector detectInGrayscalePixels:target width:width height:height bytesPerRow:(size_t)width];
    }
    CVPixelBufferUnlockBaseAddress(imageBuffer, kCVPixelBufferLock_ReadOnly);
    
    OGPlatformQRCodeDetection *detection = detections.count == 0 ? nil : detections[0];
    for (OGPlatformQRCodeDetection *candidate in detections)
    {
        if (_payloadFilter == nil || _payloadFilter(candidate.payload))
        {
            detection = candidate;
            break;
        }
    }
    if (detection == nil)
        return;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [self handleDetection:detection frameWidth:width frameHeight:height];
    });
}
#endif

- (CGPoint)viewPointForFramePoint:(CGPoint)point frameWidth:(int)frameWidth frameHeight:(int)frameHeight
{
    CGSize bounds = _previewView.bounds.size;
    CGFloat portraitWidth = (CGFloat)frameHeight;
    CGFloat portraitHeight = (CGFloat)frameWidth;
    CGFloat u = 1.0f - point.y / (CGFloat)frameHeight;
    CGFloat v = point.x / (CGFloat)frameWidth;
    CGFloat scale = MAX(bounds.width / portraitWidth, bounds.height / portraitHeight);
    CGFloat displayWidth = portraitWidth * scale;
    CGFloat displayHeight = portraitHeight * scale;
    CGPoint origin = CGPointMake((bounds.width - displayWidth) / 2.0f, (bounds.height - displayHeight) / 2.0f);
    CGPoint result = CGPointMake(origin.x + u * displayWidth, origin.y + v * displayHeight);
    return [self.view convertPoint:result fromView:_previewView];
}

- (void)handleDetection:(OGPlatformQRCodeDetection *)detection frameWidth:(int)frameWidth frameHeight:(int)frameHeight
{
    if (_finished || !self.isViewLoaded)
        return;
    
    CGPoint corners[4] = {
        [self viewPointForFramePoint:detection.topLeft frameWidth:frameWidth frameHeight:frameHeight],
        [self viewPointForFramePoint:detection.topRight frameWidth:frameWidth frameHeight:frameHeight],
        [self viewPointForFramePoint:detection.bottomRight frameWidth:frameWidth frameHeight:frameHeight],
        [self viewPointForFramePoint:detection.bottomLeft frameWidth:frameWidth frameHeight:frameHeight]
    };
    CGPoint center = CGPointMake((corners[0].x + corners[1].x + corners[2].x + corners[3].x) / 4.0f, (corners[0].y + corners[1].y + corners[2].y + corners[3].y) / 4.0f);
    for (int index = 0; index < 4; index++)
        corners[index] = CGPointMake(center.x + (corners[index].x - center.x) * 1.12f, center.y + (corners[index].y - center.y) * 1.12f);
    
    _tracking = true;
    [self applyCorners:corners animated:true];
    
    [_lostTimer invalidate];
    _lostTimer = [NSTimer scheduledTimerWithTimeInterval:TGQRCodeScanLostTimeout target:self selector:@selector(trackingLost) userInfo:nil repeats:false];
    
    NSString *payload = detection.payload;
    if (_payloadAssembler != nil)
    {
        NSString *progress = nil;
        payload = _payloadAssembler(payload, &progress);
        if (payload == nil)
        {
            _frameLayer.strokeColor = TGAccentColor().CGColor;
            if (progress.length != 0 && ![_hintLabel.text isEqualToString:progress])
            {
                _hintLabel.text = progress;
                [self layoutOverlay];
            }
            return;
        }
    }

    bool accepted = _payloadFilter == nil || _payloadFilter(payload);
    if (!accepted)
    {
        _frameLayer.strokeColor = [UIColor whiteColor].CGColor;
        [self showInvalidHint];
        return;
    }
    
    if (_scansContinuously)
    {
        _frameLayer.strokeColor = TGAccentColor().CGColor;
        if ([_reportedPayload isEqualToString:payload])
            return;
        _reportedPayload = payload;
        if (_completion != nil)
            _completion(payload);
        return;
    }
    
    _finished = true;
    [_lostTimer invalidate];
    _lostTimer = nil;
    _frameLayer.strokeColor = TGAccentColor().CGColor;
#if !defined(ONEGRAM_ARMV6)
    AVCaptureSession *session = _session;
    dispatch_async(_videoQueue, ^
    {
        [session stopRunning];
    });
#endif
    __weak TGQRCodeScanController *weakSelf = self;
    TGDispatchAfter(0.35, dispatch_get_main_queue(), ^
    {
        __strong TGQRCodeScanController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_completion != nil)
            strongSelf->_completion(payload);
    });
}

- (void)showInvalidHint
{
    if (_invalidHintText.length == 0)
        return;
    [_invalidTimer invalidate];
    [UIView animateWithDuration:0.2 animations:^
    {
        _invalidLabel.alpha = 1.0f;
    }];
    _invalidTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(hideInvalidHint) userInfo:nil repeats:false];
}

- (void)hideInvalidHint
{
    _invalidTimer = nil;
    [UIView animateWithDuration:0.2 animations:^
    {
        _invalidLabel.alpha = 0.0f;
    }];
}

- (void)trackingLost
{
    _lostTimer = nil;
    if (_finished)
        return;
    _tracking = false;
    _reportedPayload = nil;
    if (_scansContinuously)
        _frameLayer.strokeColor = [UIColor whiteColor].CGColor;
    CGPoint corners[4];
    [self defaultCorners:corners];
    [self applyCorners:corners animated:true];
}

@end
