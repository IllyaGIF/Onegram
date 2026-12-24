#import "TGMaterialPlayerCoverView.h"

#import <QuartzCore/QuartzCore.h>

#import "TGMaterialPlayerGlyphs.h"

@interface TGMaterialPlayerCoverView ()
{
    UIImageView *_imageView;
    CAShapeLayer *_noteLayer;
}

@end

@implementation TGMaterialPlayerCoverView

- (instancetype)initWithNoteSize:(CGFloat)noteSize cornerRadius:(CGFloat)cornerRadius
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.layer.cornerRadius = cornerRadius;
        self.clipsToBounds = true;
        self.userInteractionEnabled = false;

        _noteLayer = [CAShapeLayer layer];
        _noteLayer.path = TGMaterialPlayerGlyphPath(TGMaterialPlayerGlyphNote(), noteSize);
        _noteLayer.bounds = CGRectMake(0.0f, 0.0f, noteSize, noteSize);
        _noteLayer.fillColor = [UIColor clearColor].CGColor;
        _noteLayer.lineWidth = 2.0f * noteSize / 24.0f;
        _noteLayer.lineCap = kCALineCapRound;
        _noteLayer.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:_noteLayer];

        _imageView = [[UIImageView alloc] init];
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        _imageView.clipsToBounds = true;
        [self addSubview:_imageView];
    }
    return self;
}

- (void)setPlaceholderColor:(UIColor *)placeholderColor noteColor:(UIColor *)noteColor
{
    self.backgroundColor = placeholderColor;
    _noteLayer.strokeColor = noteColor.CGColor;
}

- (void)setImage:(UIImage *)image
{
    _imageView.image = image;
    _noteLayer.hidden = image != nil;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _imageView.frame = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _noteLayer.position = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    [CATransaction commit];
}

@end
