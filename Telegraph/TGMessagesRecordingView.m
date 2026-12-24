#import "TGMessagesRecordingView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessagesStyle.h"
#import "TGPresentationAssets.h"

static const CGFloat TGMessagesRecordingWaveformHeight = 29.0f;
static const CGFloat TGMessagesRecordingBarWidth = 2.0f;
static const CGFloat TGMessagesRecordingBarIncrement = 3.0f;
static const CGFloat TGMessagesRecordingTimeInset = 8.0f;
static const CGFloat TGMessagesRecordingContentSpacing = 6.0f;
static const CGFloat TGMessagesRecordingDeleteInset = 3.0f;
static const CGFloat TGMessagesRecordingLeadingInset = 12.0f;
static const CGFloat TGMessagesRecordingMaximumPower = 32767.0f;
static const CGFloat TGMessagesRecordingMinimumDecibels = -50.0f;
static const CFTimeInterval TGMessagesRecordingLevelInterval = 0.05;

@interface TGMessagesPowerLevelsView : UIView
{
    NSMutableArray *_powerLevels;
}

- (void)addPowerLevel:(CGFloat)powerLevel;

@end

@implementation TGMessagesPowerLevelsView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _powerLevels = [[NSMutableArray alloc] init];
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (NSUInteger)maximumLevelCount
{
    return (NSUInteger)ceil(MAX(0.0f, self.bounds.size.width) / TGMessagesRecordingBarIncrement);
}

- (void)addPowerLevel:(CGFloat)powerLevel
{
    [_powerLevels addObject:@(powerLevel)];
    NSUInteger maximumCount = [self maximumLevelCount];
    if (_powerLevels.count > maximumCount)
        [_powerLevels removeObjectsInRange:NSMakeRange(0, _powerLevels.count - maximumCount)];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)__unused rect
{
    CGSize size = self.bounds.size;
    CGFloat minimumPower = (CGFloat)pow(10.0, TGMessagesRecordingMinimumDecibels / 20.0) * TGMessagesRecordingMaximumPower;
    CGFloat maximumLogarithm = (CGFloat)log(TGMessagesRecordingMaximumPower - minimumPower);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGFloat x = size.width - TGMessagesRecordingBarWidth;
    for (NSNumber *powerLevel in [_powerLevels reverseObjectEnumerator])
    {
        CGFloat power = [powerLevel floatValue] - minimumPower;
        CGFloat level = power > 1.0f ? MIN(1.0f, (CGFloat)log(power) / maximumLogarithm) : 0.0f;
        CGFloat height = MAX(1.0f, size.height * level);
        CGContextFillRect(context, CGRectMake(x, (size.height - height) / 2.0f, TGMessagesRecordingBarWidth, height));
        x -= TGMessagesRecordingBarIncrement;
    }
}

@end

@interface TGMessagesRecordingView ()
{
    UIImageView *_bubbleView;
    TGMessagesPowerLevelsView *_powerLevelsView;
    UILabel *_timeLabel;
    int _displayedSeconds;
    CGFloat _pendingPowerLevel;
    CFTimeInterval _lastLevelTime;
}

@end

@implementation TGMessagesRecordingView

+ (CGFloat)height
{
    return [TGMessagesStyle minimumBubbleHeight];
}

+ (UIImage *)deleteImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(29.0f, 29.0f), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, 29.0f, 29.0f));
        CGContextSetBlendMode(context, kCGBlendModeClear);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineWidth(context, 2.0f);
        CGContextMoveToPoint(context, 9.75f, 9.75f);
        CGContextAddLineToPoint(context, 19.25f, 19.25f);
        CGContextMoveToPoint(context, 19.25f, 9.75f);
        CGContextAddLineToPoint(context, 9.75f, 19.25f);
        CGContextStrokePath(context);
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

- (instancetype)initWithWaveformView:(UIView *)waveformView
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _bubbleView = [[UIImageView alloc] initWithImage:[TGPresentationAssets messagesBubbleImageWithColor:UIColorRGB(0xacb3bd) outgoing:true hasTail:true narrow:false]];
        [self addSubview:_bubbleView];

        _waveformView = waveformView;
        [self addSubview:_waveformView];

        _timeLabel = [[UILabel alloc] init];
        _timeLabel.backgroundColor = [UIColor clearColor];
        _timeLabel.textColor = [UIColor whiteColor];
        _timeLabel.font = [TGMessagesStyle audioTimeFont];
        _timeLabel.text = [TGMessagesStyle audioTimeTextForSeconds:0];
        [self addSubview:_timeLabel];
    }
    return self;
}

- (instancetype)initForRecording
{
    TGMessagesPowerLevelsView *powerLevelsView = [[TGMessagesPowerLevelsView alloc] init];
    self = [self initWithWaveformView:powerLevelsView];
    if (self != nil)
        _powerLevelsView = powerLevelsView;
    return self;
}

- (instancetype)initWithRecordedWaveformView:(UIView *)waveformView
{
    self = [self initWithWaveformView:waveformView];
    if (self != nil)
    {
        _deleteButton = [[UIButton alloc] init];
        [_deleteButton setImage:[TGMessagesRecordingView deleteImage] forState:UIControlStateNormal];
        [self addSubview:_deleteButton];
    }
    return self;
}

- (void)setDuration:(NSTimeInterval)duration
{
    int seconds = (int)duration;
    if (_displayedSeconds == seconds)
        return;
    _displayedSeconds = seconds;
    _timeLabel.text = [TGMessagesStyle audioTimeTextForSeconds:seconds];
    [self setNeedsLayout];
}

- (void)addPowerLevel:(CGFloat)powerLevel
{
    _pendingPowerLevel = MAX(_pendingPowerLevel, powerLevel);
    CFTimeInterval currentTime = CACurrentMediaTime();
    if (currentTime - _lastLevelTime < TGMessagesRecordingLevelInterval)
        return;
    _lastLevelTime = currentTime;
    [_powerLevelsView addPowerLevel:_pendingPowerLevel];
    _pendingPowerLevel = 0.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    _bubbleView.frame = self.bounds;
    CGFloat bodyWidth = size.width - [TGMessagesStyle bubbleTailWidth];

    CGSize timeSize = [_timeLabel sizeThatFits:CGSizeZero];
    timeSize = CGSizeMake((CGFloat)ceil(timeSize.width), (CGFloat)ceil(timeSize.height));
    CGFloat timeX = bodyWidth - TGMessagesRecordingTimeInset - timeSize.width;
    _timeLabel.frame = CGRectMake(timeX, TGScreenPixelFloor((size.height - timeSize.height) / 2.0f), timeSize.width, timeSize.height);

    CGFloat waveformX = TGMessagesRecordingLeadingInset;
    if (_deleteButton != nil)
    {
        CGSize deleteSize = [_deleteButton imageForState:UIControlStateNormal].size;
        _deleteButton.frame = CGRectMake(TGMessagesRecordingDeleteInset, TGScreenPixelFloor((size.height - deleteSize.height) / 2.0f), deleteSize.width, deleteSize.height);
        waveformX = CGRectGetMaxX(_deleteButton.frame) + TGMessagesRecordingContentSpacing;
    }
    _waveformView.frame = CGRectMake(waveformX, TGScreenPixelFloor((size.height - TGMessagesRecordingWaveformHeight) / 2.0f), MAX(0.0f, timeX - TGMessagesRecordingContentSpacing - waveformX), TGMessagesRecordingWaveformHeight);
}

@end
