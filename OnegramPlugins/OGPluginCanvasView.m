#import "OGPluginUI.h"

#if OG_PLUGINS_AVAILABLE

#import <QuartzCore/QuartzCore.h>
#import <ImageIO/ImageIO.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static NSInteger OGCanvasClosest(uint32_t color, const int *red, const int *green, const int *blue, NSUInteger count)
{
    int r = (color >> 16) & 255, g = (color >> 8) & 255, b = color & 255;
    int best = INT32_MAX;
    NSInteger chosen = 0;
    for (NSUInteger index = 0; index < count; index++)
    {
        int dr = r - red[index], dg = g - green[index], db = b - blue[index];
        int distance = dr * dr + dg * dg + db * db;
        if (distance < best)
        {
            best = distance;
            chosen = index;
        }
    }
    return chosen;
}

static NSDictionary *OGCanvasProcessedGuide(NSData *data, NSUInteger side, NSUInteger colors)
{
    if (data.length == 0 || data.length > 100663296 || side < 4 || side > 384 || colors < 2 || colors > 64)
        return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source == NULL)
        return nil;
    NSDictionary *options = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                               (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                               (id)kCGImageSourceThumbnailMaxPixelSize: @384 };
    CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (thumb == NULL)
        return nil;
    size_t originalWidth = CGImageGetWidth(thumb), originalHeight = CGImageGetHeight(thumb);
    if (originalWidth == 0 || originalHeight == 0)
    {
        CGImageRelease(thumb);
        return nil;
    }
    size_t width = originalWidth >= originalHeight ? side : MAX(1, (originalWidth * side * 2 + originalHeight) / (originalHeight * 2));
    size_t height = originalHeight >= originalWidth ? MAX(1, (originalHeight * side * 2 + originalWidth) / (originalWidth * 2)) : side;
    NSMutableData *output = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(output.mutableBytes, width, height, 8, width * 4, colorSpace,
                                                kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colorSpace);
    if (bitmap == NULL)
    {
        CGImageRelease(thumb);
        return nil;
    }
    CGContextSetInterpolationQuality(bitmap, kCGInterpolationNone);
    CGContextDrawImage(bitmap, CGRectMake(0, 0, width, height), thumb);
    CGImageRelease(thumb);
    uint32_t *pixels = output.mutableBytes;
    int histogram[4096] = {0};
    for (size_t index = 0; index < width * height; index++)
    {
        uint32_t color = pixels[index];
        if (color >> 24)
            histogram[((color >> 4) & 15) | ((color >> 8) & 240) | ((color >> 12) & 3840)]++;
    }
    int keys[64] = {0}, ranks[64] = {0};
    NSUInteger found = 0;
    for (int bin = 0; bin < 4096; bin++)
    {
        int amount = histogram[bin];
        if (!amount || (found == colors && amount <= ranks[colors - 1]))
            continue;
        NSInteger position = MIN(found, colors - 1);
        while (position > 0 && amount > ranks[position - 1])
        {
            if ((NSUInteger)position < colors)
            {
                ranks[position] = ranks[position - 1];
                keys[position] = keys[position - 1];
            }
            position--;
        }
        ranks[position] = amount;
        keys[position] = bin;
        if (found < colors)
            found++;
    }
    int red[64] = {0}, green[64] = {0}, blue[64] = {0};
    for (NSUInteger index = 0; index < found; index++)
    {
        red[index] = ((keys[index] >> 8) & 15) * 17;
        green[index] = ((keys[index] >> 4) & 15) * 17;
        blue[index] = (keys[index] & 15) * 17;
    }
    for (NSUInteger iteration = 0; iteration < 2 && found; iteration++)
    {
        uint64_t sumsR[64] = {0}, sumsG[64] = {0}, sumsB[64] = {0};
        NSUInteger amounts[64] = {0};
        for (size_t index = 0; index < width * height; index++)
        {
            uint32_t color = pixels[index];
            if (color >> 24)
            {
                NSInteger nearest = OGCanvasClosest(color, red, green, blue, found);
                sumsR[nearest] += (color >> 16) & 255;
                sumsG[nearest] += (color >> 8) & 255;
                sumsB[nearest] += color & 255;
                amounts[nearest]++;
            }
        }
        for (NSUInteger index = 0; index < found; index++)
            if (amounts[index])
            {
                red[index] = sumsR[index] / amounts[index];
                green[index] = sumsG[index] / amounts[index];
                blue[index] = sumsB[index] / amounts[index];
            }
    }
    NSMutableArray *palette = [NSMutableArray arrayWithCapacity:found];
    for (NSUInteger index = 0; index < found; index++)
        [palette addObject:@(0xff000000 | (red[index] << 16) | (green[index] << 8) | blue[index])];
    for (size_t index = 0; index < width * height && found; index++)
    {
        uint32_t color = pixels[index];
        if (color >> 24)
        {
            NSInteger nearest = OGCanvasClosest(color, red, green, blue, found);
            pixels[index] = (color & 0xff000000) | (red[nearest] << 16) | (green[nearest] << 8) | blue[nearest];
        }
    }
    CGImageRef result = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    if (result == NULL)
        return nil;
    UIImage *image = [UIImage imageWithCGImage:result];
    CGImageRelease(result);
    return @{ @"image": image, @"pixels": output, @"palette": palette,
              @"width": @(width), @"height": @(height) };
}

static UIImage *OGCanvasArrow(BOOL forward)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(26, 26), NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 2.5);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    if (forward)
    {
        CGContextMoveToPoint(context, 18, 7);
        CGContextAddLineToPoint(context, 23, 12);
        CGContextAddLineToPoint(context, 18, 17);
        CGContextMoveToPoint(context, 23, 12);
        CGContextAddLineToPoint(context, 11, 12);
        CGContextAddCurveToPoint(context, 4, 12, 4, 20, 11, 20);
    }
    else
    {
        CGContextMoveToPoint(context, 8, 7);
        CGContextAddLineToPoint(context, 3, 12);
        CGContextAddLineToPoint(context, 8, 17);
        CGContextMoveToPoint(context, 3, 12);
        CGContextAddLineToPoint(context, 15, 12);
        CGContextAddCurveToPoint(context, 22, 12, 22, 20, 15, 20);
    }
    CGContextStrokePath(context);
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

@class OGPluginCanvasPad;

@protocol OGPluginCanvasPadDelegate <NSObject>
- (void)canvasPadChanged:(OGPluginCanvasPad *)pad;
- (void)canvasPadPickedColor:(OGPluginCanvasPad *)pad;
@end

@interface OGPluginCanvasPad : UIView <UIGestureRecognizerDelegate>
{
    CGImageRef _cachedImage;
}

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) NSArray *palette;
@property (nonatomic, assign) NSUInteger side;
@property (nonatomic, assign) uint32_t *pixels;
@property (nonatomic, assign) CGFloat zoom;
@property (nonatomic, assign) CGPoint offset;
@property (nonatomic, assign) NSInteger tool;
@property (nonatomic, assign) NSInteger color;
@property (nonatomic, strong) NSMutableArray *history;
@property (nonatomic, strong) NSMutableArray *redoHistory;
@property (nonatomic, assign) uint8_t *dirty;
@property (nonatomic, assign) NSUInteger dirtyCount;
@property (nonatomic, assign) CGPoint lastCell;
@property (nonatomic, assign) BOOL drawing;
@property (nonatomic, assign) BOOL moving;
@property (nonatomic, assign) BOOL handMoved;
@property (nonatomic, assign) CGPoint handStart;
@property (nonatomic, assign) CGPoint lastTouch;
@property (nonatomic, assign) NSInteger originX;
@property (nonatomic, assign) NSInteger originY;
@property (nonatomic, strong) NSArray *ownedCells;
@property (nonatomic, assign) uint32_t sampled;
@property (nonatomic, assign) BOOL sampledActive;
@property (nonatomic, strong) UIImage *guide;
@property (nonatomic, assign) NSInteger guideX;
@property (nonatomic, assign) NSInteger guideY;
@property (nonatomic, assign) NSUInteger guideSide;
@property (nonatomic, assign) CGFloat guideAlpha;
@property (nonatomic, assign) NSUInteger guideWidth;
@property (nonatomic, assign) NSUInteger guideHeight;
@property (nonatomic, strong) NSData *guidePixels;
@property (nonatomic, assign) id<OGPluginCanvasPadDelegate> canvasDelegate;

- (void)loadPixels:(NSData *)pixels;
- (void)undo;
- (void)redo;
- (void)commitChanges;

@end

@implementation OGPluginCanvasPad

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
        self.multipleTouchEnabled = YES;
        self.contentMode = UIViewContentModeRedraw;
        self.zoom = 1;
        self.history = [NSMutableArray array];
        self.redoHistory = [NSMutableArray array];
        UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinch:)];
        pinch.delegate = self;
        [self addGestureRecognizer:pinch];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
        pan.minimumNumberOfTouches = 2;
        pan.maximumNumberOfTouches = 2;
        pan.delegate = self;
        [self addGestureRecognizer:pan];
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
        hold.minimumPressDuration = 0.55;
        hold.delegate = self;
        [self addGestureRecognizer:hold];
    }
    return self;
}

- (void)dealloc
{
    if (_cachedImage != NULL)
        CGImageRelease(_cachedImage);
    if (_pixels != NULL)
        free(_pixels);
    if (_dirty != NULL)
        free(_dirty);
}

- (void)setSide:(NSUInteger)side
{
    if (side < 4 || side > 384)
        return;
    if (_side == side)
        return;
    uint32_t *storage = calloc(side * side, sizeof(uint32_t));
    uint8_t *dirty = calloc(side * side, sizeof(uint8_t));
    if (storage == NULL || dirty == NULL)
    {
        free(storage);
        free(dirty);
        return;
    }
    if (_pixels != NULL)
        free(_pixels);
    if (_cachedImage != NULL)
    {
        CGImageRelease(_cachedImage);
        _cachedImage = NULL;
    }
    if (_dirty != NULL)
        free(_dirty);
    _pixels = storage;
    _dirty = dirty;
    _dirtyCount = 0;
    _side = side;
    [self.history removeAllObjects];
    [self.redoHistory removeAllObjects];
    [self setNeedsDisplay];
}

- (void)loadPixels:(NSData *)pixels
{
    if (_pixels == NULL || ![pixels isKindOfClass:[NSData class]] || pixels.length != _side * _side * sizeof(uint32_t))
        return;
    memcpy(_pixels, pixels.bytes, pixels.length);
    if (_cachedImage != NULL)
    {
        CGImageRelease(_cachedImage);
        _cachedImage = NULL;
    }
    [self.history removeAllObjects];
    [self.redoHistory removeAllObjects];
    memset(_dirty, 0, _side * _side);
    _dirtyCount = 0;
    [self.canvasDelegate canvasPadChanged:self];
    [self setNeedsDisplay];
}

- (CGFloat)cellSize
{
    return MAX(1, MIN(self.bounds.size.width, self.bounds.size.height) / MAX(1, _side) * _zoom);
}

- (CGPoint)cellAt:(CGPoint)point
{
    CGFloat size = [self cellSize];
    CGFloat width = _side * size;
    CGFloat left = (self.bounds.size.width - width) * 0.5 + _offset.x;
    CGFloat top = (self.bounds.size.height - width) * 0.5 + _offset.y;
    return CGPointMake(floor((point.x - left) / size), floor((point.y - top) / size));
}

- (void)drawRect:(CGRect)rect
{
    if (_pixels == NULL || _side == 0)
        return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat size = [self cellSize];
    CGFloat width = _side * size;
    CGRect target = CGRectMake((self.bounds.size.width - width) * 0.5 + _offset.x,
                               (self.bounds.size.height - width) * 0.5 + _offset.y, width, width);
    CGContextSetRGBFillColor(context, 1, 1, 1, 1);
    CGContextFillRect(context, target);
    if (_cachedImage == NULL)
    {
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGBitmapInfo info = kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst;
        CGContextRef bitmap = CGBitmapContextCreate(_pixels, _side, _side, 8, _side * 4, colorSpace, info);
        CGColorSpaceRelease(colorSpace);
        if (bitmap != NULL)
        {
            _cachedImage = CGBitmapContextCreateImage(bitmap);
            CGContextRelease(bitmap);
        }
    }
    if (_cachedImage != NULL)
    {
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, 0, self.bounds.size.height);
        CGContextScaleCTM(context, 1, -1);
        CGContextSetInterpolationQuality(context, kCGInterpolationNone);
        CGContextDrawImage(context, CGRectMake(target.origin.x, self.bounds.size.height - CGRectGetMaxY(target), width, width), _cachedImage);
        CGContextRestoreGState(context);
    }
    if (self.guide != nil && self.guideAlpha > 0)
    {
        CGContextSaveGState(context);
        CGContextClipToRect(context, target);
        CGContextSetAlpha(context, self.guideAlpha);
        CGContextSetInterpolationQuality(context, kCGInterpolationNone);
        [self.guide drawInRect:CGRectMake(target.origin.x + self.guideX * size,
                                         target.origin.y + self.guideY * size,
                                         self.guideWidth * size, self.guideHeight * size)];
        CGContextRestoreGState(context);
    }
    if (self.ownedCells.count)
    {
        CGContextSaveGState(context);
        CGContextClipToRect(context, target);
        CGContextSetRGBFillColor(context, 0.18, 0.62, 1, 0.34);
        for (NSArray *cell in self.ownedCells)
        {
            if (![cell isKindOfClass:[NSArray class]] || cell.count < 2)
                continue;
            NSInteger x = [cell[0] integerValue], y = [cell[1] integerValue];
            if (x >= 0 && y >= 0 && x < (NSInteger)_side && y < (NSInteger)_side)
                CGContextFillRect(context, CGRectMake(target.origin.x + x * size, target.origin.y + y * size, size, size));
        }
        CGContextRestoreGState(context);
    }
    if (size >= 9)
    {
        CGContextSaveGState(context);
        CGContextClipToRect(context, CGRectIntersection(target, self.bounds));
        CGContextSetLineWidth(context, 0.5);
        CGContextSetRGBStrokeColor(context, 0, 0, 0, 0.18);
        for (NSUInteger index = 0; index <= _side; index++)
        {
            CGFloat x = target.origin.x + index * size;
            CGFloat y = target.origin.y + index * size;
            CGContextMoveToPoint(context, x, target.origin.y);
            CGContextAddLineToPoint(context, x, CGRectGetMaxY(target));
            CGContextMoveToPoint(context, target.origin.x, y);
            CGContextAddLineToPoint(context, CGRectGetMaxX(target), y);
        }
        CGContextStrokePath(context);
        CGContextRestoreGState(context);
    }
}

- (void)pinch:(UIPinchGestureRecognizer *)gesture
{
    if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged)
    {
        CGFloat updated = MAX(0.5, MIN(24, _zoom * gesture.scale));
        CGPoint center = [gesture locationInView:self];
        CGFloat ratio = updated / _zoom;
        CGPoint origin = CGPointMake(self.bounds.size.width * 0.5 + _offset.x,
                                     self.bounds.size.height * 0.5 + _offset.y);
        _offset = CGPointMake(_offset.x + (center.x - origin.x) * (1 - ratio),
                              _offset.y + (center.y - origin.y) * (1 - ratio));
        _zoom = updated;
        gesture.scale = 1;
        [self setNeedsDisplay];
    }
    if (gesture.state == UIGestureRecognizerStateEnded)
    {
        CGPoint focus = [gesture locationInView:self];
        CGFloat span = MIN(self.bounds.size.width, self.bounds.size.height);
        CGPoint cell = [self cellAt:focus];
        NSUInteger newSide = MAX(8, MIN(384, (NSUInteger)lround(_side / MAX(0.5, _zoom))));
        CGFloat newSize = span / MAX(1, newSide);
        NSInteger left = _originX + lround(cell.x - (focus.x - (self.bounds.size.width - span) * 0.5) / newSize);
        NSInteger top = _originY + lround(cell.y - (focus.y - (self.bounds.size.height - span) * 0.5) / newSize);
        _zoom = 1;
        _offset = CGPointZero;
        [self requestViewportX:left y:top side:newSide];
    }
}

- (void)pan:(UIPanGestureRecognizer *)gesture
{
    CGPoint movement = [gesture translationInView:self];
    _offset = CGPointMake(_offset.x + movement.x, _offset.y + movement.y);
    [gesture setTranslation:CGPointZero inView:self];
    [self setNeedsDisplay];
    if (gesture.state == UIGestureRecognizerStateEnded)
        [self finishPanning];
}

- (void)requestViewportX:(NSInteger)x y:(NSInteger)y side:(NSUInteger)side
{
    if (side == _side && x == _originX && y == _originY)
        return;
    [self commitChanges];
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"",
                                @"viewport": @[@(x), @(y), @(side)] });
}

- (void)finishPanning
{
    CGPoint middle = CGPointMake(self.bounds.size.width * 0.5, self.bounds.size.height * 0.5);
    CGPoint cell = [self cellAt:middle];
    NSInteger x = _originX + lround(cell.x - _side * 0.5);
    NSInteger y = _originY + lround(cell.y - _side * 0.5);
    _offset = CGPointZero;
    [self requestViewportX:x y:y side:_side];
    [self setNeedsDisplay];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other
{
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch
{
    return ![gesture isKindOfClass:[UILongPressGestureRecognizer class]] || _tool == 3;
}

- (void)hold:(UILongPressGestureRecognizer *)gesture
{
    if (gesture.state != UIGestureRecognizerStateBegan || _tool != 3)
        return;
    CGPoint cell = [self cellAt:[gesture locationInView:self]];
    if (cell.x >= 0 && cell.y >= 0 && cell.x < _side && cell.y < _side)
        OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"",
                                    @"link": @[@(_originX + (NSInteger)cell.x), @(_originY + (NSInteger)cell.y)] });
}

- (void)remember
{
    if (_pixels == NULL)
        return;
    [self.history addObject:[NSData dataWithBytes:_pixels length:_side * _side * sizeof(uint32_t)]];
    [self.redoHistory removeAllObjects];
    if (self.history.count > 8)
        [self.history removeObjectAtIndex:0];
}

- (void)putX:(NSInteger)x y:(NSInteger)y color:(uint32_t)color
{
    if (_pixels == NULL || x < 0 || y < 0 || x >= (NSInteger)_side || y >= (NSInteger)_side)
        return;
    NSUInteger index = y * _side + x;
    if (_pixels[index] == color)
        return;
    if (_cachedImage != NULL)
    {
        CGImageRelease(_cachedImage);
        _cachedImage = NULL;
    }
    _pixels[index] = color;
    if (!_dirty[index])
    {
        _dirty[index] = 1;
        _dirtyCount++;
    }
}

- (void)drawTo:(CGPoint)cell
{
    NSInteger x = (NSInteger)cell.x;
    NSInteger y = (NSInteger)cell.y;
    NSInteger dx = labs(x - (NSInteger)_lastCell.x);
    NSInteger dy = labs(y - (NSInteger)_lastCell.y);
    NSInteger steps = MAX(dx, dy);
    uint32_t color = _sampledActive ? _sampled :
                     (_color >= 0 && _color < (NSInteger)_palette.count ? [_palette[_color] unsignedIntValue] : 0xff000000);
    for (NSInteger step = 0; step <= steps; step++)
    {
        NSInteger px = steps ? (NSInteger)round(_lastCell.x + (cell.x - _lastCell.x) * step / steps) : x;
        NSInteger py = steps ? (NSInteger)round(_lastCell.y + (cell.y - _lastCell.y) * step / steps) : y;
        [self putX:px y:py color:color];
    }
    _lastCell = cell;
    [self setNeedsDisplay];
}

- (void)fillAt:(CGPoint)cell
{
    NSInteger x = (NSInteger)cell.x;
    NSInteger y = (NSInteger)cell.y;
    if (x < 0 || y < 0 || x >= (NSInteger)_side || y >= (NSInteger)_side)
        return;
    uint32_t chosen = _sampledActive ? _sampled :
                      (_color >= 0 && _color < (NSInteger)_palette.count ? [_palette[_color] unsignedIntValue] : 0xff000000);
    uint32_t original = _pixels[y * _side + x];
    if (chosen == original)
        return;
    NSUInteger capacity = _side * _side;
    NSUInteger *queue = malloc(capacity * sizeof(NSUInteger));
    if (queue == NULL)
        return;
    NSUInteger head = 0, tail = 0;
    NSUInteger start = y * _side + x;
    queue[tail++] = start;
    [self putX:x y:y color:chosen];
    while (head < tail)
    {
        NSUInteger index = queue[head++];
        NSInteger px = index % _side, py = index / _side;
        NSInteger nx[4] = {px - 1, px + 1, px, px};
        NSInteger ny[4] = {py, py, py - 1, py + 1};
        for (int direction = 0; direction < 4; direction++)
        {
            if (nx[direction] < 0 || ny[direction] < 0 || nx[direction] >= (NSInteger)_side || ny[direction] >= (NSInteger)_side)
                continue;
            NSUInteger adjacent = ny[direction] * _side + nx[direction];
            if (_pixels[adjacent] != original)
                continue;
            [self putX:nx[direction] y:ny[direction] color:chosen];
            queue[tail++] = adjacent;
        }
    }
    free(queue);
    [self setNeedsDisplay];
}

- (void)commitChanges
{
    if (_dirtyCount == 0)
        return;
    uint32_t batch[512 * 3];
    NSUInteger count = 0;
    for (NSUInteger index = 0; index < _side * _side; index++)
    {
        if (!_dirty[index])
            continue;
        batch[count * 3] = index % _side;
        batch[count * 3 + 1] = index / _side;
        batch[count * 3 + 2] = _pixels[index];
        _dirty[index] = 0;
        count++;
        if (count == 512)
        {
            OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"",
                                        @"dots": [NSData dataWithBytes:batch length:count * 12] });
            count = 0;
        }
    }
    if (count)
        OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"",
                                    @"dots": [NSData dataWithBytes:batch length:count * 12] });
    _dirtyCount = 0;
    [self.canvasDelegate canvasPadChanged:self];
}

- (void)undo
{
    NSData *previous = [self.history lastObject];
    if (previous == nil || previous.length != _side * _side * sizeof(uint32_t))
        return;
    [self.redoHistory addObject:[NSData dataWithBytes:_pixels length:_side * _side * sizeof(uint32_t)]];
    if (self.redoHistory.count > 8)
        [self.redoHistory removeObjectAtIndex:0];
    const uint32_t *old = previous.bytes;
    for (NSUInteger y = 0; y < _side; y++)
        for (NSUInteger x = 0; x < _side; x++)
            if (_pixels[y * _side + x] != old[y * _side + x])
                [self putX:x y:y color:old[y * _side + x]];
    [self.history removeLastObject];
    [self setNeedsDisplay];
    [self commitChanges];
}

- (void)redo
{
    NSData *next = [self.redoHistory lastObject];
    if (next == nil || next.length != _side * _side * sizeof(uint32_t))
        return;
    [self.history addObject:[NSData dataWithBytes:_pixels length:_side * _side * sizeof(uint32_t)]];
    if (self.history.count > 8)
        [self.history removeObjectAtIndex:0];
    const uint32_t *future = next.bytes;
    for (NSUInteger y = 0; y < _side; y++)
        for (NSUInteger x = 0; x < _side; x++)
            if (_pixels[y * _side + x] != future[y * _side + x])
                [self putX:x y:y color:future[y * _side + x]];
    [self.redoHistory removeLastObject];
    [self setNeedsDisplay];
    [self commitChanges];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event
{
    if (event.allTouches.count > 1 || _pixels == NULL)
        return;
    UITouch *touch = [touches anyObject];
    if (_tool == 3)
    {
        _moving = YES;
        _lastTouch = [touch locationInView:self];
        _handStart = _lastTouch;
        _handMoved = NO;
        return;
    }
    CGPoint cell = [self cellAt:[touch locationInView:self]];
    if (cell.x < 0 || cell.y < 0 || cell.x >= _side || cell.y >= _side)
        return;
    if (_tool == 2)
    {
        uint32_t value = _pixels[(NSUInteger)cell.y * _side + (NSUInteger)cell.x];
        _sampled = value;
        _sampledActive = YES;
        _tool = 0;
        OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"picked": @(value) });
        [self.canvasDelegate canvasPadPickedColor:self];
        return;
    }
    [self remember];
    _drawing = YES;
    _lastCell = cell;
    if (_tool == 1)
    {
        [self fillAt:cell];
        _drawing = NO;
        [self commitChanges];
    }
    else
        [self drawTo:cell];
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event
{
    if (_moving && event.allTouches.count == 1)
    {
        CGPoint point = [[touches anyObject] locationInView:self];
        if (hypot(point.x - _handStart.x, point.y - _handStart.y) > 10)
            _handMoved = YES;
        _offset = CGPointMake(_offset.x + point.x - _lastTouch.x, _offset.y + point.y - _lastTouch.y);
        _lastTouch = point;
        [self setNeedsDisplay];
        return;
    }
    if (!_drawing || event.allTouches.count > 1)
        return;
    [self drawTo:[self cellAt:[[touches anyObject] locationInView:self]]];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event
{
    if (_moving && !_handMoved && event.allTouches.count == 1)
    {
        CGPoint cell = [self cellAt:[[touches anyObject] locationInView:self]];
        if (cell.x >= 0 && cell.y >= 0 && cell.x < _side && cell.y < _side)
            OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"",
                                        @"inspect": @[@(_originX + (NSInteger)cell.x), @(_originY + (NSInteger)cell.y)] });
    }
    if (_moving && _handMoved)
        [self finishPanning];
    _moving = NO;
    if (_drawing)
    {
        [self drawTo:[self cellAt:[[touches anyObject] locationInView:self]]];
        _drawing = NO;
        [self commitChanges];
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event
{
    _moving = NO;
    if (_drawing)
    {
        _drawing = NO;
        [self commitChanges];
    }
}

@end

@interface OGPluginCanvasController : UIViewController <OGPluginCanvasPadDelegate, UIAlertViewDelegate>

@property (nonatomic, strong) OGPluginCanvasPad *pad;
@property (nonatomic, strong) NSArray *labels;
@property (nonatomic, copy) NSDictionary *texts;
@property (nonatomic, strong) UIView *toolbar;
@property (nonatomic, strong) UIScrollView *swatches;
@property (nonatomic, strong) UIView *customSwatches;
@property (nonatomic, strong) NSMutableArray *savedColors;
@property (nonatomic, strong) UIScrollView *guideSwatches;
@property (nonatomic, strong) UIButton *guideToggle;
@property (nonatomic, strong) NSArray *guidePalette;
@property (nonatomic, assign) BOOL guideExpanded;
@property (nonatomic, assign) CGFloat guideOpacity;
@property (nonatomic, assign) NSUInteger guideGeneration;
@property (nonatomic, strong) NSData *guideSource;
@property (nonatomic, strong) NSDictionary *guideCache;
@property (nonatomic, assign) NSUInteger guideCachedSide;
@property (nonatomic, assign) NSUInteger guideCachedColors;
@property (nonatomic, assign) NSInteger paletteAlertSlot;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *shopButton;
@property (nonatomic, strong) UIButton *overlayButton;
@property (nonatomic, strong) UIView *ownerPanel;
@property (nonatomic, strong) UILabel *ownerLabel;
@property (nonatomic, strong) UIButton *ownerBlock;
@property (nonatomic, assign) NSInteger ownerID;
@property (nonatomic, assign) BOOL ownerBlocked;

- (void)dismissCanvas;
- (void)replacePixels:(NSData *)pixels;
- (void)replaceViewport:(NSDictionary *)description;
- (void)replaceGuide:(NSDictionary *)description;
- (void)showOwner:(NSDictionary *)owner;
- (void)updateStatus:(NSString *)status;
- (void)replaceSavedPalette:(NSArray *)colors;
- (void)refreshGuidePalette;

@end

@implementation OGPluginCanvasController

- (void)loadView
{
    UIView *view = [[UIView alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.view = view;
    self.pad = [[OGPluginCanvasPad alloc] initWithFrame:view.bounds];
    self.pad.identifier = self.identifier;
    [view addSubview:self.pad];
    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.statusLabel.backgroundColor = [UIColor clearColor];
    self.statusLabel.textColor = [UIColor colorWithWhite:0.82 alpha:1];
    self.statusLabel.font = [UIFont systemFontOfSize:11];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    [view addSubview:self.statusLabel];
    self.swatches = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.swatches.showsHorizontalScrollIndicator = NO;
    [view addSubview:self.swatches];
    self.customSwatches = [[UIView alloc] initWithFrame:CGRectZero];
    [view addSubview:self.customSwatches];
    self.guideSwatches = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.guideSwatches.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.85];
    self.guideSwatches.layer.cornerRadius = 8;
    self.guideSwatches.showsVerticalScrollIndicator = NO;
    [view addSubview:self.guideSwatches];
    self.guideToggle = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    [self.guideToggle addTarget:self action:@selector(toggleGuide) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:self.guideToggle];
    self.pad.canvasDelegate = self;
    self.toolbar = [[UIView alloc] initWithFrame:CGRectZero];
    self.toolbar.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1];
    [view addSubview:self.toolbar];
    for (NSUInteger index = 0; index < self.labels.count; index++)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        [button setTitle:self.labels[index] forState:UIControlStateNormal];
        button.tag = index;
        button.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        if (index == 4 || (self.labels.count >= 7 && index == 5))
        {
            [button setTitle:nil forState:UIControlStateNormal];
            [button setImage:OGCanvasArrow(index == 5) forState:UIControlStateNormal];
        }
        [button addTarget:self action:@selector(selectTool:) forControlEvents:UIControlEventTouchUpInside];
        [self.toolbar addSubview:button];
    }
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat slot = (bounds.size.width - 12) / 8;
    CGFloat paletteHeight = slot * 3;
    CGFloat canvasTop = 106 + paletteHeight;
    self.pad.frame = CGRectMake(0, canvasTop, bounds.size.width, MAX(1, bounds.size.height - canvasTop - 56));
    self.statusLabel.frame = CGRectMake(6, 42, bounds.size.width - 12, 18);
    self.swatches.frame = CGRectMake(0, 60, bounds.size.width, 46);
    self.customSwatches.frame = CGRectMake(0, 106, bounds.size.width, paletteHeight);
    self.toolbar.frame = CGRectMake(0, bounds.size.height - 56, bounds.size.width, 56);
    CGFloat topButtonWidth = MAX(40, (bounds.size.width - 82) * 0.5);
    self.shopButton.frame = CGRectMake(70, 4, topButtonWidth, 36);
    self.overlayButton.frame = CGRectMake(70 + topButtonWidth, 4, topButtonWidth, 36);
    self.ownerPanel.frame = CGRectMake(8, MAX(110, CGRectGetMaxY(self.pad.frame) - 94),
                                       MAX(1, bounds.size.width - 16), 90);
    self.ownerLabel.frame = CGRectMake(10, 7, MAX(1, self.ownerPanel.bounds.size.width - 20), 45);
    self.ownerBlock.frame = CGRectMake(10, 54, MAX(1, self.ownerPanel.bounds.size.width - 20), 32);
    self.guideToggle.frame = CGRectMake(bounds.size.width - 43, canvasTop + 4, 38, 38);
    self.guideSwatches.frame = CGRectMake(bounds.size.width - 62, canvasTop + 45, 57,
                                         MAX(1, CGRectGetMaxY(self.pad.frame) - canvasTop - 49));
    for (UIButton *button in self.customSwatches.subviews)
        button.frame = CGRectMake(6 + (button.tag % 8) * slot + 2,
                                  (button.tag / 8) * slot + 2, slot - 4, slot - 4);
    CGFloat width = bounds.size.width / MAX(1, self.toolbar.subviews.count);
    for (NSUInteger index = 0; index < self.toolbar.subviews.count; index++)
        [self.toolbar.subviews[index] setFrame:CGRectMake(index * width, 0, width, 56)];
}

- (void)refreshSwatches
{
    for (UIView *view in [self.swatches.subviews copy])
        [view removeFromSuperview];
    for (NSUInteger index = 0; index < self.pad.palette.count; index++)
    {
        uint32_t color = [self.pad.palette[index] unsignedIntValue];
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.frame = CGRectMake(7 + index * 42, 6, 34, 34);
        button.backgroundColor = color == 0 ? [UIColor clearColor] : [UIColor colorWithRed:((color >> 16) & 255) / 255.0
                                                                                      green:((color >> 8) & 255) / 255.0
                                                                                       blue:(color & 255) / 255.0 alpha:1];
        if (color == 0)
            [button setTitle:@"⌫" forState:UIControlStateNormal];
        button.layer.borderColor = [UIColor whiteColor].CGColor;
        button.layer.borderWidth = index == (NSUInteger)self.pad.color ? 3 : 0.5;
        button.layer.cornerRadius = 6;
        button.tag = index;
        [button addTarget:self action:@selector(selectColor:) forControlEvents:UIControlEventTouchUpInside];
        [self.swatches addSubview:button];
    }
    self.swatches.contentSize = CGSizeMake(14 + self.pad.palette.count * 42, 46);
    for (UIView *view in [self.customSwatches.subviews copy])
        [view removeFromSuperview];
    CGFloat slot = (self.view.bounds.size.width - 12) / 8;
    for (NSInteger index = 0; index < 17; index++)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = index;
        button.frame = CGRectMake(6 + (index % 8) * slot + 2, (index / 8) * slot + 2,
                                  slot - 4, slot - 4);
        uint32_t color = index >= 2 && index - 2 < (NSInteger)self.savedColors.count ?
                         [self.savedColors[index - 2] unsignedIntValue] : 0;
        if (color)
            button.backgroundColor = [UIColor colorWithRed:((color >> 16) & 255) / 255.0
                                                   green:((color >> 8) & 255) / 255.0
                                                    blue:(color & 255) / 255.0 alpha:1];
        else
            button.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1];
        if (index == 0)
            [button setTitle:@"RGB" forState:UIControlStateNormal];
        else if (index == 1)
            [button setTitle:@"◎" forState:UIControlStateNormal];
        else if (!color)
            [button setTitle:@"+" forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        button.layer.cornerRadius = 6;
        button.layer.borderColor = [UIColor colorWithWhite:0.78 alpha:1].CGColor;
        button.layer.borderWidth = color && self.pad.sampledActive && self.pad.sampled == color ? 3 : 0.5;
        [button addTarget:self action:@selector(selectSavedColor:) forControlEvents:UIControlEventTouchUpInside];
        if (index >= 2)
        {
            UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(editSavedColor:)];
            [button addGestureRecognizer:press];
        }
        [self.customSwatches addSubview:button];
    }
}

- (void)selectColor:(UIButton *)button
{
    self.pad.color = button.tag;
    self.pad.sampledActive = NO;
    self.pad.tool = 0;
    [self refreshSwatches];
}

- (void)selectSavedColor:(UIButton *)button
{
    if (button.tag == 1)
    {
        self.pad.tool = 2;
        return;
    }
    NSInteger slot = button.tag == 0 ? [self firstEmptyColor] : button.tag - 2;
    if (slot < 0 || slot >= (NSInteger)self.savedColors.count)
        return;
    uint32_t color = [self.savedColors[slot] unsignedIntValue];
    if (button.tag == 0 || !color)
    {
        [self showColorEditor:slot];
        return;
    }
    [self useCustomColor:color];
}

- (NSInteger)firstEmptyColor
{
    for (NSUInteger index = 0; index < self.savedColors.count; index++)
        if (![self.savedColors[index] unsignedIntValue])
            return index;
    return 0;
}

- (void)useCustomColor:(uint32_t)color
{
    self.pad.sampled = color | 0xff000000;
    self.pad.sampledActive = YES;
    self.pad.tool = 0;
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"picked": @(self.pad.sampled) });
    [self refreshSwatches];
}

- (void)editSavedColor:(UILongPressGestureRecognizer *)gesture
{
    if (gesture.state == UIGestureRecognizerStateBegan && [gesture.view isKindOfClass:[UIButton class]])
        [self showColorEditor:((UIButton *)gesture.view).tag - 2];
}

- (NSString *)text:(NSString *)key fallback:(NSString *)fallback
{
    NSString *value = self.texts[key];
    return [value isKindOfClass:[NSString class]] && value.length != 0 ? value : fallback;
}

- (void)showColorEditor:(NSInteger)slot
{
    if (slot < 0 || slot >= (NSInteger)self.savedColors.count)
        return;
    self.paletteAlertSlot = slot;
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:[self text:@"color" fallback:@"Custom color"]
                                                    message:[self text:@"color_hint" fallback:@"RGB hex (RRGGBB)"]
                                                   delegate:self cancelButtonTitle:[self text:@"cancel" fallback:@"Cancel"]
                                          otherButtonTitles:[self text:@"save" fallback:@"Save"], nil];
    alert.alertViewStyle = UIAlertViewStylePlainTextInput;
    UITextField *field = [alert textFieldAtIndex:0];
    field.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    uint32_t color = [self.savedColors[slot] unsignedIntValue];
    field.text = color ? [NSString stringWithFormat:@"%06X", color & 0xffffff] : @"";
    [alert show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex
{
    if (buttonIndex != 1)
        return;
    NSString *input = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([input hasPrefix:@"#"])
        input = [input substringFromIndex:1];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if (input.length != 6 || [input rangeOfCharacterFromSet:invalid].location != NSNotFound)
    {
        [[[UIAlertView alloc] initWithTitle:[self text:@"color_invalid" fallback:@"Invalid RGB"]
                                    message:[self text:@"color_invalid_hint" fallback:@"Enter six hexadecimal digits"]
                                   delegate:nil cancelButtonTitle:[self text:@"ok" fallback:@"OK"] otherButtonTitles:nil] show];
        return;
    }
    uint32_t color = 0xff000000 | (uint32_t)strtoul(input.UTF8String, NULL, 16);
    NSInteger slot = self.paletteAlertSlot;
    if (slot < 0 || slot >= (NSInteger)self.savedColors.count)
        return;
    self.savedColors[slot] = @(color);
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"paletteSlot": @(slot),
                                @"paletteColor": @(color) });
    [self useCustomColor:color];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    closeButton.frame = CGRectMake(8, 4, 56, 36);
    [closeButton setTitle:@"×" forState:UIControlStateNormal];
    [closeButton addTarget:self action:@selector(dismissCanvas) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:closeButton];
    self.shopButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.shopButton setTitle:@"Shop" forState:UIControlStateNormal];
    self.shopButton.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.shopButton addTarget:self action:@selector(openShop) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.shopButton];
    self.overlayButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.overlayButton setTitle:@"Overlay" forState:UIControlStateNormal];
    self.overlayButton.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.overlayButton addTarget:self action:@selector(openOverlay) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.overlayButton];
    self.ownerPanel = [[UIView alloc] initWithFrame:CGRectZero];
    self.ownerPanel.backgroundColor = [UIColor colorWithWhite:0.07 alpha:0.95];
    self.ownerPanel.layer.cornerRadius = 12;
    self.ownerPanel.hidden = YES;
    self.ownerLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.ownerLabel.numberOfLines = 2;
    self.ownerLabel.font = [UIFont systemFontOfSize:13];
    self.ownerLabel.textColor = [UIColor whiteColor];
    [self.ownerPanel addSubview:self.ownerLabel];
    self.ownerBlock = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    [self.ownerBlock addTarget:self action:@selector(blockOwner) forControlEvents:UIControlEventTouchUpInside];
    [self.ownerPanel addSubview:self.ownerBlock];
    [self.view addSubview:self.ownerPanel];
    self.guideToggle.hidden = YES;
    self.guideSwatches.hidden = YES;
}

- (void)toggleGuide
{
    self.guideExpanded = !self.guideExpanded;
    self.pad.guideAlpha = self.guideExpanded ? self.guideOpacity : 0;
    self.guideSwatches.hidden = !self.guideExpanded;
    [self.guideToggle setTitle:self.guideExpanded ? @"◉" : @"○" forState:UIControlStateNormal];
    [self.pad setNeedsDisplay];
}

- (void)canvasPadChanged:(OGPluginCanvasPad *)pad
{
    [self refreshGuidePalette];
}

- (void)canvasPadPickedColor:(OGPluginCanvasPad *)pad
{
    [self refreshSwatches];
}

- (void)selectGuideColor:(UIButton *)button
{
    NSInteger index = button.tag;
    if (index >= 0 && index < (NSInteger)self.guidePalette.count)
        [self useCustomColor:[self.guidePalette[index] unsignedIntValue]];
}

- (void)refreshGuidePalette
{
    for (UIView *view in [self.guideSwatches.subviews copy])
        [view removeFromSuperview];
    NSUInteger width = self.pad.guideWidth, height = self.pad.guideHeight;
    NSData *data = self.pad.guidePixels;
    NSArray *palette = self.guidePalette;
    if (width == 0 || height == 0 || data.length != width * height * 4 || palette.count == 0)
    {
        self.guideToggle.hidden = YES;
        self.guideSwatches.hidden = YES;
        return;
    }
    self.guideToggle.hidden = NO;
    self.guideSwatches.hidden = !self.guideExpanded;
    [self.guideToggle setTitle:self.guideExpanded ? @"◉" : @"○" forState:UIControlStateNormal];
    NSUInteger counts[64] = {0};
    uint32_t keys[64] = {0};
    NSUInteger count = MIN(64, palette.count);
    for (NSUInteger index = 0; index < count; index++)
        keys[index] = [palette[index] unsignedIntValue] | 0xff000000;
    const uint32_t *guide = data.bytes;
    for (NSUInteger y = 0; y < height; y++)
    {
        for (NSUInteger x = 0; x < width; x++)
        {
            uint32_t target = guide[y * width + x];
            if (!(target >> 24))
                continue;
            NSInteger realX = self.pad.guideX + x, realY = self.pad.guideY + y;
            uint32_t actual = realX >= 0 && realY >= 0 && realX < (NSInteger)self.pad.side &&
                              realY < (NSInteger)self.pad.side && self.pad.pixels != NULL ?
                              self.pad.pixels[realY * self.pad.side + realX] : 0;
            if ((actual ? actual | 0xff000000 : 0) == (target | 0xff000000))
                continue;
            for (NSUInteger index = 0; index < count; index++)
                if (keys[index] == (target | 0xff000000))
                {
                    counts[index]++;
                    break;
                }
        }
    }
    for (NSUInteger index = 0; index < count; index++)
    {
        uint32_t color = keys[index];
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = index;
        button.frame = CGRectMake(5, index * 50 + 5, 47, 43);
        button.backgroundColor = [UIColor colorWithRed:((color >> 16) & 255) / 255.0
                                                green:((color >> 8) & 255) / 255.0
                                                 blue:(color & 255) / 255.0 alpha:1];
        button.layer.cornerRadius = 5;
        button.layer.borderWidth = 1;
        button.layer.borderColor = [UIColor whiteColor].CGColor;
        [button setTitle:[NSString stringWithFormat:@"%lu", (unsigned long)counts[index]] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont boldSystemFontOfSize:11];
        [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        button.titleLabel.shadowColor = [UIColor blackColor];
        button.titleLabel.shadowOffset = CGSizeMake(1, 1);
        [button addTarget:self action:@selector(selectGuideColor:) forControlEvents:UIControlEventTouchUpInside];
        [self.guideSwatches addSubview:button];
    }
    self.guideSwatches.contentSize = CGSizeMake(57, count * 50 + 5);
}

- (void)openShop
{
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"shop": @YES });
}

- (void)openOverlay
{
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"overlay": @YES });
}

- (void)blockOwner
{
    if (_ownerID > 0)
        OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"blockUser": @(_ownerID),
                                    @"blocked": @(!_ownerBlocked) });
}

- (void)showOwner:(NSDictionary *)owner
{
    if (![owner isKindOfClass:[NSDictionary class]])
        return;
    self.pad.ownedCells = [owner[@"cells"] isKindOfClass:[NSArray class]] ? owner[@"cells"] : nil;
    [self.pad setNeedsDisplay];
    NSInteger uid = [owner[@"uid"] integerValue];
    self.ownerID = uid;
    self.ownerPanel.hidden = uid <= 0;
    if (uid <= 0)
        return;
    self.ownerBlocked = [owner[@"blocked"] boolValue];
    NSString *name = [owner[@"name"] isKindOfClass:[NSString class]] ? owner[@"name"] : @"";
    NSString *when = [owner[@"when"] isKindOfClass:[NSString class]] ? owner[@"when"] : @"";
    self.ownerLabel.text = [NSString stringWithFormat:@"%@ (%ld)\n%@", name, (long)uid, when];
    self.ownerBlock.hidden = ![owner[@"canBlock"] boolValue];
    NSString *block = [owner[@"blockLabel"] isKindOfClass:[NSString class]] ? owner[@"blockLabel"] : @"Block";
    NSString *unblock = [owner[@"unblockLabel"] isKindOfClass:[NSString class]] ? owner[@"unblockLabel"] : @"Unblock";
    [self.ownerBlock setTitle:self.ownerBlocked ? unblock : block forState:UIControlStateNormal];
}

- (void)updateStatus:(NSString *)status
{
    if ([status isKindOfClass:[NSString class]])
        self.statusLabel.text = status;
}

- (void)replaceSavedPalette:(NSArray *)colors
{
    if (![colors isKindOfClass:[NSArray class]] || colors.count != 15)
        return;
    self.savedColors = [colors mutableCopy];
    [self refreshSwatches];
}

- (void)selectTool:(UIButton *)button
{
    BOOL seven = self.labels.count >= 7;
    if (button.tag == 4)
        [self.pad undo];
    else if (button.tag == 5 && seven)
        [self.pad redo];
    else if (button.tag == (seven ? 6 : 5))
        OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"send": @YES });
    else
        self.pad.tool = button.tag;
}

- (void)dismissCanvas
{
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"closed": @YES });
    if ([self respondsToSelector:@selector(dismissViewControllerAnimated:completion:)])
        [self dismissViewControllerAnimated:YES completion:nil];
    else
        [self dismissModalViewControllerAnimated:YES];
}

- (void)replacePixels:(NSData *)pixels
{
    [self.pad loadPixels:pixels];
}

- (void)replaceViewport:(NSDictionary *)description
{
    NSUInteger side = [description[@"side"] unsignedIntegerValue];
    NSData *pixels = description[@"pixels"];
    if (side < 4 || side > 384 || ![pixels isKindOfClass:[NSData class]] || pixels.length != side * side * 4)
        return;
    self.pad.originX = [description[@"originX"] integerValue];
    self.pad.originY = [description[@"originY"] integerValue];
    self.pad.zoom = 1;
    self.pad.offset = CGPointZero;
    self.pad.side = side;
    [self.pad loadPixels:pixels];
}

- (void)replaceGuide:(NSDictionary *)description
{
    self.guideGeneration++;
    NSUInteger generation = self.guideGeneration;
    NSData *data = description[@"guide"];
    if ([data isKindOfClass:[NSData class]] && data.length > 0 && data.length <= 100663296)
    {
        NSUInteger side = MAX(4, MIN(384, [description[@"guideSide"] unsignedIntegerValue]));
        NSUInteger colors = MAX(2, MIN(64, [description[@"guideColors"] unsignedIntegerValue]));
        NSInteger x = [description[@"guideX"] integerValue], y = [description[@"guideY"] integerValue];
        CGFloat opacity = MAX(0, MIN(1, [description[@"guideAlpha"] doubleValue]));
        if (side == self.guideCachedSide && colors == self.guideCachedColors &&
            [self.guideSource isEqualToData:data] && self.guideCache != nil)
        {
            self.pad.guideX = x;
            self.pad.guideY = y;
            self.guideOpacity = opacity;
            self.pad.guideAlpha = self.guideExpanded ? opacity : 0;
            [self refreshGuidePalette];
            [self.pad setNeedsDisplay];
            return;
        }
        self.guideSource = data;
        self.guideCachedSide = side;
        self.guideCachedColors = colors;
        self.guideCache = nil;
        self.pad.guide = nil;
        self.pad.guideAlpha = 0;
        self.pad.guidePixels = nil;
        self.pad.guideWidth = 0;
        self.pad.guideHeight = 0;
        self.guidePalette = nil;
        [self refreshGuidePalette];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSDictionary *processed = OGCanvasProcessedGuide(data, side, colors);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != self.guideGeneration || processed == nil)
                    return;
                self.guideCache = processed;
                self.pad.guide = processed[@"image"];
                self.pad.guidePixels = processed[@"pixels"];
                self.pad.guideWidth = [processed[@"width"] unsignedIntegerValue];
                self.pad.guideHeight = [processed[@"height"] unsignedIntegerValue];
                self.pad.guideX = x;
                self.pad.guideY = y;
                self.guideOpacity = opacity;
                self.pad.guideAlpha = self.guideExpanded ? opacity : 0;
                self.guidePalette = processed[@"palette"];
                [self refreshGuidePalette];
                [self.pad setNeedsDisplay];
            });
        });
    }
    else
    {
        self.guideSource = nil;
        self.guideCache = nil;
        self.pad.guide = nil;
        self.pad.guidePixels = nil;
        self.pad.guideWidth = 0;
        self.pad.guideHeight = 0;
        self.guidePalette = nil;
        self.pad.guideAlpha = 0;
        [self refreshGuidePalette];
    }
    [self.pad setNeedsDisplay];
}

@end

@interface OGCanvasTemplateController : UIViewController

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *templateName;
@property (nonatomic, copy) NSString *details;
@property (nonatomic, strong) NSData *imageData;
@property (nonatomic, strong) NSArray *actions;
@property (nonatomic, strong) UIImageView *preview;
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UILabel *summary;
@property (nonatomic, strong) UIView *buttons;
@property (nonatomic, assign) NSUInteger side;
@property (nonatomic, assign) NSUInteger colors;

- (void)dismissCanvas;

@end

@implementation OGCanvasTemplateController

- (void)loadView
{
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    view.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1];
    self.view = view;
    self.heading = [[UILabel alloc] initWithFrame:CGRectZero];
    self.heading.text = self.templateName;
    self.heading.textColor = [UIColor whiteColor];
    self.heading.font = [UIFont boldSystemFontOfSize:20];
    self.heading.textAlignment = NSTextAlignmentCenter;
    [view addSubview:self.heading];
    self.preview = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.preview.contentMode = UIViewContentModeScaleAspectFit;
    self.preview.layer.magnificationFilter = kCAFilterNearest;
    self.preview.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1];
    self.preview.layer.cornerRadius = 8;
    self.preview.layer.masksToBounds = YES;
    [view addSubview:self.preview];
    self.summary = [[UILabel alloc] initWithFrame:CGRectZero];
    self.summary.text = self.details;
    self.summary.numberOfLines = 0;
    self.summary.textColor = [UIColor colorWithWhite:0.76 alpha:1];
    self.summary.font = [UIFont systemFontOfSize:13];
    self.summary.textAlignment = NSTextAlignmentCenter;
    [view addSubview:self.summary];
    self.buttons = [[UIView alloc] initWithFrame:CGRectZero];
    [view addSubview:self.buttons];
    for (NSUInteger index = 0; index < self.actions.count; index++)
    {
        NSDictionary *action = self.actions[index];
        if (![action isKindOfClass:[NSDictionary class]])
            continue;
        UIButton *button = [UIButton buttonWithType:UIButtonTypeRoundedRect];
        [button setTitle:action[@"title"] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        button.tag = index;
        [button addTarget:self action:@selector(performAction:) forControlEvents:UIControlEventTouchUpInside];
        [self.buttons addSubview:button];
    }
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    self.heading.frame = CGRectMake(54, 15, bounds.size.width - 108, 42);
    CGFloat previewBottom = MAX(150, bounds.size.height - 192);
    self.preview.frame = CGRectMake(16, 60, MAX(1, bounds.size.width - 32), previewBottom - 60);
    self.summary.frame = CGRectMake(14, previewBottom + 5, bounds.size.width - 28, 65);
    self.buttons.frame = CGRectMake(8, bounds.size.height - 118, bounds.size.width - 16, 112);
    CGFloat height = 112.0 / MAX(1, self.buttons.subviews.count);
    for (NSUInteger index = 0; index < self.buttons.subviews.count; index++)
        [self.buttons.subviews[index] setFrame:CGRectMake(0, index * height,
                                                         self.buttons.bounds.size.width, height)];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    close.frame = CGRectMake(8, 17, 42, 36);
    [close setTitle:@"×" forState:UIControlStateNormal];
    [close addTarget:self action:@selector(dismissCanvas) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];
    NSData *data = self.imageData;
    NSUInteger side = self.side, colors = self.colors;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSDictionary *processed = OGCanvasProcessedGuide(data, side, colors);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.preview.image = processed[@"image"];
        });
    });
}

- (void)performAction:(UIButton *)button
{
    if (button.tag < 0 || button.tag >= (NSInteger)self.actions.count)
        return;
    NSDictionary *action = self.actions[button.tag];
    NSString *name = action[@"name"];
    if (![name isKindOfClass:[NSString class]])
        return;
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"templateAction": name });
    [self dismissCanvas];
}

- (void)dismissCanvas
{
    OGPluginUIEmitCanvasEvent(@{ @"id": self.identifier ?: @"", @"closed": @YES });
    if ([self respondsToSelector:@selector(dismissViewControllerAnimated:completion:)])
        [self dismissViewControllerAnimated:YES completion:nil];
    else
        [self dismissModalViewControllerAnimated:YES];
}

@end

@interface OGPluginSDKCanvas : NSObject

+ (UIViewController *)presentWithDescription:(NSDictionary *)description;
+ (NSData *)jpegFromImageData:(NSData *)data;
+ (UIViewController *)presentTemplateWithDescription:(NSDictionary *)description;

@end

@implementation OGPluginSDKCanvas

+ (UIViewController *)presentTemplateWithDescription:(NSDictionary *)description
{
    if (![NSThread isMainThread] || ![description isKindOfClass:[NSDictionary class]])
        return nil;
    NSData *data = description[@"image"];
    if (![data isKindOfClass:[NSData class]] || data.length == 0 || data.length > 100663296)
        return nil;
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    UIViewController *host = window.rootViewController;
    if (host == nil)
        return nil;
    while (host.presentedViewController != nil)
        host = host.presentedViewController;
    OGCanvasTemplateController *controller = [[OGCanvasTemplateController alloc] init];
    controller.identifier = description[@"id"];
    controller.imageData = data;
    controller.templateName = description[@"name"];
    controller.details = description[@"details"];
    controller.actions = description[@"actions"];
    controller.side = MAX(4, MIN(384, [description[@"side"] unsignedIntegerValue]));
    controller.colors = MAX(2, MIN(64, [description[@"colors"] unsignedIntegerValue]));
    if ([host respondsToSelector:@selector(presentViewController:animated:completion:)])
        [host presentViewController:controller animated:YES completion:nil];
    else
        [host presentModalViewController:controller animated:YES];
    return controller;
}

+ (NSData *)jpegFromImageData:(NSData *)data
{
    if (![NSThread isMainThread] || ![data isKindOfClass:[NSData class]] || data.length > 100663296)
        return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source == NULL)
        return nil;
    NSDictionary *options = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                               (id)kCGImageSourceThumbnailMaxPixelSize: @384 };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (image == NULL)
        return nil;
    UIImage *bitmap = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    return UIImageJPEGRepresentation(bitmap, 0.88);
}

+ (UIViewController *)presentWithDescription:(NSDictionary *)description
{
    if (![NSThread isMainThread] || ![description isKindOfClass:[NSDictionary class]])
        return nil;
    NSInteger side = [description[@"side"] integerValue];
    if (side < 4 || side > 384 || ![description[@"pixels"] isKindOfClass:[NSData class]] ||
        [description[@"pixels"] length] != (NSUInteger)(side * side * 4))
        return nil;
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    UIViewController *host = window.rootViewController;
    if (host == nil)
        return nil;
    while (host.presentedViewController != nil)
        host = host.presentedViewController;
    OGPluginCanvasController *controller = [[OGPluginCanvasController alloc] init];
    controller.identifier = description[@"id"];
    controller.labels = description[@"tools"];
    controller.guideExpanded = YES;
    NSMutableArray *savedColors = [NSMutableArray arrayWithCapacity:15];
    NSArray *provided = description[@"savedPalette"];
    for (NSUInteger index = 0; index < 15; index++)
        [savedColors addObject:[provided isKindOfClass:[NSArray class]] && provided.count > index &&
                                [provided[index] isKindOfClass:[NSNumber class]] ? provided[index] : @0];
    controller.savedColors = savedColors;
    [controller view];
    controller.pad.side = side;
    controller.pad.palette = description[@"palette"];
    controller.pad.color = [description[@"color"] integerValue];
    controller.pad.originX = [description[@"originX"] integerValue];
    controller.pad.originY = [description[@"originY"] integerValue];
    [controller.pad loadPixels:description[@"pixels"]];
    [controller replaceGuide:description];
    NSDictionary *labels = description[@"labels"];
    if ([labels isKindOfClass:[NSDictionary class]])
    {
        controller.texts = labels;
        if ([labels[@"shop"] isKindOfClass:[NSString class]])
            [controller.shopButton setTitle:labels[@"shop"] forState:UIControlStateNormal];
        if ([labels[@"overlay"] isKindOfClass:[NSString class]])
            [controller.overlayButton setTitle:labels[@"overlay"] forState:UIControlStateNormal];
    }
    [controller refreshSwatches];
    if ([host respondsToSelector:@selector(presentViewController:animated:completion:)])
        [host presentViewController:controller animated:YES completion:nil];
    else
        [host presentModalViewController:controller animated:YES];
    return controller;
}

@end

#endif
