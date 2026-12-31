#import "TGPhotoPaintEyedropperView.h"

#import "LegacyComponentsInternal.h"
#import "TGImageUtils.h"
#import "../../../OnegramPlatform/OGPlatformGraphics.h"

#import <QuartzCore/QuartzCore.h>

const CGFloat TGPhotoPaintLoupeSide = 148.0f;
const CGFloat TGPhotoPaintLoupeOuterWidth = 12.0f;
const CGFloat TGPhotoPaintLoupeRingWidth = 5.0f;
const CGFloat TGPhotoPaintLoupeCellSide = 14.0f;
const NSInteger TGPhotoPaintLoupeVisibleCells = 9;

@interface TGPhotoPaintLoupeView : UIView

@property (nonatomic, strong) NSArray *colors;

@end

@implementation TGPhotoPaintLoupeView

- (instancetype)init
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, TGPhotoPaintLoupeSide, TGPhotoPaintLoupeSide)];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = false;
        self.userInteractionEnabled = false;
    }
    return self;
}

- (void)setColors:(NSArray *)colors
{
    _colors = colors;
    [self setNeedsDisplay];
}

- (UIColor *)selectedColor
{
    return _colors.count == 0 ? nil : _colors[_colors.count / 2];
}

- (void)drawRect:(CGRect)__unused rect
{
    UIColor *selectedColor = [self selectedColor];
    if (selectedColor == nil)
        return;
    
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect bounds = self.bounds;
    CGFloat inset = TGPhotoPaintLoupeOuterWidth + TGPhotoPaintLoupeRingWidth;
    CGRect contentRect = CGRectInset(bounds, inset, inset);
    CGFloat gridOrigin = CGRectGetMidX(bounds) - TGPhotoPaintLoupeCellSide * TGPhotoPaintLoupeVisibleCells / 2.0f;
    
    CGContextSaveGState(context);
    CGContextAddEllipseInRect(context, contentRect);
    CGContextClip(context);
    for (NSInteger index = 0; index < (NSInteger)_colors.count; index++)
    {
        CGFloat x = gridOrigin + TGPhotoPaintLoupeCellSide * (index % TGPhotoPaintLoupeVisibleCells);
        CGFloat y = gridOrigin + TGPhotoPaintLoupeCellSide * (index / TGPhotoPaintLoupeVisibleCells);
        CGContextSetFillColorWithColor(context, ((UIColor *)_colors[index]).CGColor);
        CGContextFillRect(context, CGRectMake(x, y, TGPhotoPaintLoupeCellSide, TGPhotoPaintLoupeCellSide));
    }
    CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:1.0f alpha:0.35f].CGColor);
    for (NSInteger line = 1; line < TGPhotoPaintLoupeVisibleCells; line++)
    {
        CGFloat offset = gridOrigin + TGPhotoPaintLoupeCellSide * line;
        CGContextFillRect(context, CGRectMake(offset, 0.0f, TGScreenPixel, bounds.size.height));
        CGContextFillRect(context, CGRectMake(0.0f, offset, bounds.size.width, TGScreenPixel));
    }
    CGContextRestoreGState(context);
    
    CGContextSetStrokeColorWithColor(context, selectedColor.CGColor);
    CGContextSetLineWidth(context, TGPhotoPaintLoupeOuterWidth);
    CGContextStrokeEllipseInRect(context, CGRectInset(bounds, TGPhotoPaintLoupeOuterWidth / 2.0f, TGPhotoPaintLoupeOuterWidth / 2.0f));
    
    CGFloat ringInset = TGPhotoPaintLoupeOuterWidth + TGPhotoPaintLoupeRingWidth / 2.0f;
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, TGPhotoPaintLoupeRingWidth);
    CGContextStrokeEllipseInRect(context, CGRectInset(bounds, ringInset, ringInset));
    
    CGFloat cellOrigin = CGRectGetMidX(bounds) - TGPhotoPaintLoupeCellSide / 2.0f;
    CGContextSetLineWidth(context, 3.0f);
    CGContextStrokeRect(context, CGRectInset(CGRectMake(cellOrigin, cellOrigin, TGPhotoPaintLoupeCellSide, TGPhotoPaintLoupeCellSide), -1.5f, -1.5f));
}

@end

@interface TGPhotoPaintEyedropperView ()
{
    CGRect _imageFrame;
    NSData *_pixels;
    NSInteger _pixelWidth;
    NSInteger _pixelHeight;
    TGPhotoPaintLoupeView *_loupeView;
    bool _finished;
}
@end

@implementation TGPhotoPaintEyedropperView

- (instancetype)initWithFrame:(CGRect)frame image:(UIImage *)image imageFrame:(CGRect)imageFrame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageFrame = imageFrame;
        _initialSize = frame.size;
        self.exclusiveTouch = true;
        [self readPixelsOfImage:image];
        
        _loupeView = [[TGPhotoPaintLoupeView alloc] init];
        _loupeView.center = CGPointMake(CGRectGetMidX(imageFrame), CGRectGetMidY(imageFrame));
        OGPlatformSetLayerShadow(_loupeView.layer, [UIColor blackColor], 0.4f, 10.0f, CGSizeZero);
        [self addSubview:_loupeView];
        [self updateColors];
        
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
        
        _loupeView.alpha = 0.0f;
        _loupeView.transform = CGAffineTransformMakeScale(0.2f, 0.2f);
        [UIView animateWithDuration:0.2 animations:^
        {
            _loupeView.alpha = 1.0f;
            _loupeView.transform = CGAffineTransformIdentity;
        }];
    }
    return self;
}

- (void)readPixelsOfImage:(UIImage *)image
{
    _pixelWidth = (NSInteger)CGImageGetWidth(image.CGImage);
    _pixelHeight = (NSInteger)CGImageGetHeight(image.CGImage);
    if (_pixelWidth == 0 || _pixelHeight == 0)
        return;
    
    NSMutableData *pixels = [[NSMutableData alloc] initWithLength:_pixelWidth * _pixelHeight * 4];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, _pixelWidth, _pixelHeight, 8, _pixelWidth * 4, colorSpace, kCGBitmapByteOrderDefault | kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
        return;
    CGContextDrawImage(context, CGRectMake(0.0f, 0.0f, _pixelWidth, _pixelHeight), image.CGImage);
    CGContextRelease(context);
    _pixels = pixels;
}

- (UIColor *)colorAtX:(NSInteger)x y:(NSInteger)y
{
    if (_pixels == nil || x < 0 || y < 0 || x >= _pixelWidth || y >= _pixelHeight)
        return [UIColor blackColor];
    const uint8_t *pixel = (const uint8_t *)_pixels.bytes + (y * _pixelWidth + x) * 4;
    return [UIColor colorWithRed:pixel[0] / 255.0f green:pixel[1] / 255.0f blue:pixel[2] / 255.0f alpha:1.0f];
}

- (void)updateColors
{
    CGPoint center = _loupeView.center;
    NSInteger centerX = (NSInteger)floor((center.x - _imageFrame.origin.x) / _imageFrame.size.width * _pixelWidth);
    NSInteger centerY = (NSInteger)floor((center.y - _imageFrame.origin.y) / _imageFrame.size.height * _pixelHeight);
    NSInteger radius = TGPhotoPaintLoupeVisibleCells / 2;
    NSMutableArray *colors = [[NSMutableArray alloc] initWithCapacity:TGPhotoPaintLoupeVisibleCells * TGPhotoPaintLoupeVisibleCells];
    for (NSInteger row = -radius; row <= radius; row++)
    {
        for (NSInteger column = -radius; column <= radius; column++)
            [colors addObject:[self colorAtX:centerX + column y:centerY + row]];
    }
    _loupeView.colors = colors;
}

- (void)moveLoupeToPoint:(CGPoint)point
{
    CGFloat x = MAX(CGRectGetMinX(_imageFrame), MIN(CGRectGetMaxX(_imageFrame) - 1.0f, point.x));
    CGFloat y = MAX(CGRectGetMinY(_imageFrame), MIN(CGRectGetMaxY(_imageFrame) - 1.0f, point.y));
    _loupeView.center = CGPointMake(x, y);
    [self updateColors];
}

- (void)handlePan:(UIPanGestureRecognizer *)gestureRecognizer
{
    if (_finished)
        return;
    if (gestureRecognizer.state == UIGestureRecognizerStateChanged)
    {
        CGPoint translation = [gestureRecognizer translationInView:self];
        [gestureRecognizer setTranslation:CGPointZero inView:self];
        [self moveLoupeToPoint:CGPointMake(_loupeView.center.x + translation.x, _loupeView.center.y + translation.y)];
    }
    else if (gestureRecognizer.state == UIGestureRecognizerStateEnded)
        [self pickColor];
}

- (void)handleTap:(UITapGestureRecognizer *)gestureRecognizer
{
    if (_finished)
        return;
    CGPoint location = [gestureRecognizer locationInView:self];
    if (CGRectContainsPoint(_imageFrame, location) && !CGRectContainsPoint(_loupeView.frame, location))
        [self moveLoupeToPoint:location];
    [self pickColor];
}

- (void)pickColor
{
    UIColor *color = [_loupeView selectedColor];
    if (color != nil && self.completed != nil)
        self.completed(color);
    [self dismiss];
}

- (void)dismiss
{
    if (_finished)
        return;
    _finished = true;
    self.userInteractionEnabled = false;
    [UIView animateWithDuration:0.2 animations:^
    {
        _loupeView.alpha = 0.0f;
        _loupeView.transform = CGAffineTransformMakeScale(0.2f, 0.2f);
    } completion:^(__unused BOOL finished)
    {
        [self removeFromSuperview];
    }];
}

@end
