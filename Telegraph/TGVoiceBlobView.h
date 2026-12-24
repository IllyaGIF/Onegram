#import <UIKit/UIKit.h>

typedef struct {
    CGFloat min;
    CGFloat max;
} TGVoiceBlobRange;

static inline TGVoiceBlobRange TGVoiceBlobRangeMake(CGFloat min, CGFloat max)
{
    TGVoiceBlobRange range;
    range.min = min;
    range.max = max;
    return range;
}

@interface TGVoiceBlobView : UIView

@property (nonatomic, readonly) CGFloat presentationAudioLevel;
@property (nonatomic, readonly) bool isAnimating;
@property (nonatomic, copy) void (^scaleUpdated)(CGFloat level);

- (instancetype)initWithFrame:(CGRect)frame maxLevel:(CGFloat)maxLevel smallBlobRange:(TGVoiceBlobRange)smallBlobRange mediumBlobRange:(TGVoiceBlobRange)mediumBlobRange bigBlobRange:(TGVoiceBlobRange)bigBlobRange mediumAlpha:(CGFloat)mediumAlpha bigAlpha:(CGFloat)bigAlpha;

- (void)setColor:(UIColor *)color animated:(bool)animated;
- (void)updateLevel:(CGFloat)level immediately:(bool)immediately;
- (void)startAnimating:(bool)immediately;
- (void)stopAnimatingWithDuration:(NSTimeInterval)duration;

+ (bool)morphingEnabled;

@end
