#import "TGVoiceChatAnimationView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAnimatedStickerFrames.h"

@interface TGVoiceChatAnimationView ()
{
    TGAnimatedStickerFrames *_frames;
    NSUInteger _frameIndex;
    NSTimer *_timer;
    int32_t _generation;
}

@end

@implementation TGVoiceChatAnimationView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.layer.contentsGravity = kCAGravityResizeAspect;
    }
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
}

- (TGAnimatedStickerFrames *)framesForName:(NSString *)name
{
    NSString *path = [[NSBundle mainBundle] pathForResource:name ofType:@"tgs"];
    if (path == nil)
        path = [[NSBundle mainBundle] pathForResource:name ofType:@"json"];
    if (path == nil)
        return nil;
    CGFloat scale = TGScreenScaling();
    CGSize size = self.bounds.size;
    if (size.width <= 0.0f || size.height <= 0.0f)
        size = CGSizeMake(100.0f, 100.0f);
    return [TGAnimatedStickerFrames framesWithKey:[@"voicechat_" stringByAppendingString:name] filePath:path pixelSize:CGSizeMake(size.width * scale, size.height * scale)];
}

- (void)displayFrame:(NSUInteger)index
{
    CGImageRef image = [_frames copyImageForFrame:index];
    if (image == NULL)
        return;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    self.layer.contents = (__bridge id)image;
    [CATransaction commit];
    CGImageRelease(image);
}

- (void)stopTimer
{
    [_timer invalidate];
    _timer = nil;
    _isPlaying = false;
}

- (void)stop
{
    _generation++;
    [self stopTimer];
}

- (void)setStaticFrameOfAnimationNamed:(NSString *)name last:(bool)last
{
    [self stop];
    _currentName = name;
    _frames = [self framesForName:name];
    NSUInteger count = [_frames frameCount];
    if (count == 0)
        return;
    _frameIndex = last ? count - 1 : 0;
    [self displayFrame:_frameIndex];
}

- (void)showFirstFrameOfAnimationNamed:(NSString *)name
{
    [self setStaticFrameOfAnimationNamed:name last:false];
}

- (void)showLastFrameOfAnimationNamed:(NSString *)name
{
    [self setStaticFrameOfAnimationNamed:name last:true];
}

- (void)playAnimationNamed:(NSString *)name
{
    [self stop];
    _currentName = name;
    _frames = [self framesForName:name];
    if (_frames == nil)
        return;
    _frameIndex = 0;
    _isPlaying = true;
    [self displayFrame:0];

    int32_t generation = _generation;
    TGAnimatedStickerFrames *frames = _frames;
    __weak TGVoiceChatAnimationView *weakSelf = self;
    dispatch_async(TGAnimatedStickerRenderQueue(), ^
    {
        [frames renderRemainingFramesCancelled:^bool
        {
            __strong TGVoiceChatAnimationView *strongSelf = weakSelf;
            return strongSelf == nil || strongSelf->_generation != generation;
        }];
    });

    NSTimeInterval frameDuration = _frames.frameDuration > DBL_EPSILON ? _frames.frameDuration : 1.0 / 30.0;
    _timer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(timerEvent) interval:frameDuration repeat:true runLoopModes:NSRunLoopCommonModes];
}

- (void)timerEvent
{
    NSUInteger count = [_frames frameCount];
    if (count == 0)
    {
        [self finishPlayback];
        return;
    }
    NSUInteger nextIndex = _frameIndex + 1;
    if (nextIndex >= count)
    {
        [self finishPlayback];
        return;
    }
    _frameIndex = nextIndex;
    [self displayFrame:_frameIndex];
}

- (void)finishPlayback
{
    [self stopTimer];
    void (^completion)(void) = _completion;
    if (completion != nil)
        completion();
}

@end
