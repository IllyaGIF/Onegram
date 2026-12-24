#import "TGPeerColorPickerCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPeerAppearanceSignals.h"
#import "TGPresentation.h"

static const CGFloat TGPeerColorPickerItemSide = 40.0f;
static const CGFloat TGPeerColorPickerMinSpacing = 8.0f;
static const CGFloat TGPeerColorPickerVerticalInset = 12.0f;
static const CGFloat TGPeerColorPickerRowSpacing = 10.0f;

static NSUInteger TGPeerColorPickerColumns(CGFloat width) {
    return (NSUInteger)MAX(1.0f, CGFloor((width - 30.0f + TGPeerColorPickerMinSpacing) / (TGPeerColorPickerItemSide + TGPeerColorPickerMinSpacing)));
}

@interface TGPeerColorPickerCanvas : UIView

@property (nonatomic, strong) NSArray *options;
@property (nonatomic) int32_t selectedColorId;
@property (nonatomic) int32_t currentLevel;
@property (nonatomic) bool broadcast;
@property (nonatomic) bool dark;
@property (nonatomic, strong) UIColor *backgroundFillColor;

- (CGRect)frameForIndex:(NSUInteger)index;

@end

@implementation TGPeerColorPickerCanvas

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (CGFloat)spacing {
    NSUInteger columns = TGPeerColorPickerColumns(self.bounds.size.width);
    if (columns <= 1)
        return TGPeerColorPickerMinSpacing;
    return CGFloor((self.bounds.size.width - 30.0f - columns * TGPeerColorPickerItemSide) / (columns - 1));
}

- (CGRect)frameForIndex:(NSUInteger)index {
    NSUInteger columns = TGPeerColorPickerColumns(self.bounds.size.width);
    NSUInteger row = index / columns;
    NSUInteger column = index % columns;
    CGFloat spacing = [self spacing];
    return CGRectMake(15.0f + column * (TGPeerColorPickerItemSide + spacing), TGPeerColorPickerVerticalInset + row * (TGPeerColorPickerItemSide + TGPeerColorPickerRowSpacing), TGPeerColorPickerItemSide, TGPeerColorPickerItemSide);
}

- (void)drawLockInContext:(CGContextRef)context center:(CGPoint)center {
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGRect body = CGRectMake(center.x - 5.0f, center.y - 1.0f, 10.0f, 8.0f);
    CGContextFillRect(context, body);
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 1.8f);
    CGContextAddArc(context, center.x, center.y - 2.0f, 3.2f, (CGFloat)M_PI, 0.0f, false);
    CGContextAddLineToPoint(context, center.x + 3.2f, center.y);
    CGContextMoveToPoint(context, center.x - 3.2f, center.y - 2.0f);
    CGContextAddLineToPoint(context, center.x - 3.2f, center.y);
    CGContextStrokePath(context);
}

- (void)drawRect:(CGRect)__unused rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    NSUInteger index = 0;
    for (TGPeerColorOption *option in _options) {
        CGRect frame = [self frameForIndex:index];
        index++;
        
        NSArray *colors = [option colorsForDark:_dark];
        if (colors.count == 0)
            continue;
        
        bool selected = option.colorId == _selectedColorId;
        CGRect circle = selected ? CGRectInset(frame, 5.0f, 5.0f) : frame;
        
        if (selected) {
            CGContextSetStrokeColorWithColor(context, UIColorRGB((uint32_t)[colors[0] intValue] & 0xffffff).CGColor);
            CGContextSetLineWidth(context, 2.0f);
            CGContextStrokeEllipseInRect(context, CGRectInset(frame, 1.0f, 1.0f));
        }
        
        CGContextSaveGState(context);
        CGContextAddEllipseInRect(context, circle);
        CGContextClip(context);
        
        CGContextSetFillColorWithColor(context, UIColorRGB((uint32_t)[colors[0] intValue] & 0xffffff).CGColor);
        CGContextFillRect(context, circle);
        
        if (colors.count >= 2) {
            CGContextSetFillColorWithColor(context, UIColorRGB((uint32_t)[colors[1] intValue] & 0xffffff).CGColor);
            CGContextMoveToPoint(context, CGRectGetMaxX(circle), CGRectGetMinY(circle));
            CGContextAddLineToPoint(context, CGRectGetMaxX(circle), CGRectGetMaxY(circle));
            CGContextAddLineToPoint(context, CGRectGetMinX(circle), CGRectGetMaxY(circle));
            CGContextClosePath(context);
            CGContextFillPath(context);
        }
        
        if (colors.count >= 3) {
            CGFloat side = circle.size.width * 0.42f;
            CGRect inner = CGRectMake(CGRectGetMidX(circle) - side / 2.0f, CGRectGetMidY(circle) - side / 2.0f, side, side);
            CGContextTranslateCTM(context, CGRectGetMidX(inner), CGRectGetMidY(inner));
            CGContextRotateCTM(context, (CGFloat)M_PI_4);
            CGContextSetFillColorWithColor(context, UIColorRGB((uint32_t)[colors[2] intValue] & 0xffffff).CGColor);
            CGContextFillRect(context, CGRectMake(-side / 2.0f, -side / 2.0f, side, side));
        }
        
        CGContextRestoreGState(context);
        
        int32_t minLevel = [option minLevelForBroadcast:_broadcast];
        if (minLevel > _currentLevel && !selected) {
            CGRect badge = CGRectMake(CGRectGetMaxX(frame) - 16.0f, CGRectGetMaxY(frame) - 16.0f, 18.0f, 18.0f);
            CGContextSetFillColorWithColor(context, _backgroundFillColor.CGColor);
            CGContextFillEllipseInRect(context, CGRectInset(badge, -1.5f, -1.5f));
            CGContextSetFillColorWithColor(context, UIColorRGB(0x8e8e93).CGColor);
            CGContextFillEllipseInRect(context, badge);
            [self drawLockInContext:context center:CGPointMake(CGRectGetMidX(badge), CGRectGetMidY(badge))];
        }
    }
}

@end

@interface TGPeerColorPickerCollectionItemView () {
    TGPeerColorPickerCanvas *_canvas;
}

@end

@implementation TGPeerColorPickerCollectionItemView

+ (CGFloat)heightForOptionCount:(NSUInteger)count width:(CGFloat)width {
    NSUInteger columns = TGPeerColorPickerColumns(width - ([TGPresentation classicThemeStyle] ? 20.0f : 0.0f));
    NSUInteger rows = MAX((NSUInteger)1, (count + columns - 1) / columns);
    return TGPeerColorPickerVerticalInset * 2.0f + rows * TGPeerColorPickerItemSide + (rows - 1) * TGPeerColorPickerRowSpacing;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _canvas = [[TGPeerColorPickerCanvas alloc] initWithFrame:self.bounds];
        [self.contentView addSubview:_canvas];
        
        [_canvas addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapGesture:)]];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation {
    [super setPresentation:presentation];
    
    _canvas.dark = presentation.pallete.isDark;
    _canvas.backgroundFillColor = presentation.pallete.collectionMenuCellBackgroundColor;
    [_canvas setNeedsDisplay];
}

- (void)setOptions:(NSArray *)options selectedColorId:(int32_t)selectedColorId currentLevel:(int32_t)currentLevel broadcast:(bool)broadcast {
    _canvas.options = options;
    _canvas.selectedColorId = selectedColorId;
    _canvas.currentLevel = currentLevel;
    _canvas.broadcast = broadcast;
    [_canvas setNeedsDisplay];
}

- (void)tapGesture:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateRecognized)
        return;
    CGPoint location = [recognizer locationInView:_canvas];
    for (NSUInteger i = 0; i < _canvas.options.count; i++) {
        if (CGRectContainsPoint(CGRectInset([_canvas frameForIndex:i], -4.0f, -4.0f), location)) {
            if (_optionSelected != nil)
                _optionSelected(_canvas.options[i]);
            return;
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    CGFloat classicInset = [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
    CGRect frame = CGRectMake(classicInset + self.safeAreaInset.left, 0.0f, self.bounds.size.width - classicInset * 2.0f - self.safeAreaInset.left - self.safeAreaInset.right, self.bounds.size.height);
    if (!CGSizeEqualToSize(_canvas.frame.size, frame.size))
        [_canvas setNeedsDisplay];
    _canvas.frame = frame;
}

@end
