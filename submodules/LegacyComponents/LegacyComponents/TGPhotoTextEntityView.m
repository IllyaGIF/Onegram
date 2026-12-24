#import "TGPhotoTextEntityView.h"

#import "TGColor.h"

#import "TGPaintUtils.h"
#import "../../../OnegramPlatform/OGPlatformUIKit.h"
#import <QuartzCore/QuartzCore.h>

const CGFloat TGPhotoTextSelectionViewHandleSide = 30.0f;

@interface TGPhotoTextView ()
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 32000
@property (nonatomic, assign) BOOL legacyShadowEnabled;
#endif
@end

@interface TGPhotoTextSelectionView () <UIGestureRecognizerDelegate>
{
    UIView *_leftHandle;
    UIView *_rightHandle;
    
    UIPanGestureRecognizer *_leftGestureRecognizer;
    UIPanGestureRecognizer *_rightGestureRecognizer;
}
@end


#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
@interface TGPhotoTextLayoutManager : NSLayoutManager

@property (nonatomic, strong) UIColor *strokeColor;
@property (nonatomic, assign) CGFloat strokeWidth;
@property (nonatomic, assign) CGPoint strokeOffset;

@end
#endif


@interface TGPhotoTextEntityView () <UITextViewDelegate>
{
    TGPaintSwatch *_swatch;
    TGPhotoPaintFont *_font;
    CGFloat _baseFontSize;
    CGFloat _maxWidth;
    bool _stroke;
    
    TGPhotoTextView *_textView;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    TGPhotoTextRenderView *_renderView;
#endif
}
@end

@implementation TGPhotoTextEntityView

- (instancetype)initWithEntity:(TGPhotoPaintTextEntity *)entity
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _entityUUID = entity.uuid;
        _baseFontSize = entity.baseFontSize;
        _font = entity.font;
        _maxWidth = entity.maxWidth;
        
        _textView = [[TGPhotoTextView alloc] initWithFrame:CGRectZero];
        _textView.clipsToBounds = false;
        _textView.backgroundColor = [UIColor clearColor];
        _textView.delegate = self;
        _textView.text = entity.text;
        _textView.textColor = entity.swatch.color;
        _textView.editable = false;
        _textView.selectable = false;
        _textView.contentInset = UIEdgeInsetsZero;
        _textView.showsHorizontalScrollIndicator = false;
        _textView.showsVerticalScrollIndicator = false;
        _textView.textContainerInset = UIEdgeInsetsZero;
        _textView.scrollsToTop = false;
        _textView.scrollEnabled = false;
        _textView.textContainerInset = UIEdgeInsetsZero;
        _textView.textAlignment = NSTextAlignmentCenter;
        _textView.minimumZoomScale = 1.0f;
        _textView.maximumZoomScale = 1.0f;
        _textView.keyboardAppearance = UIKeyboardAppearanceDark;
        _textView.autocorrectionType = UITextAutocorrectionTypeNo;
        OGPlatformDisableSpellChecking(_textView);
        _textView.font = [UIFont boldSystemFontOfSize:_baseFontSize];
        
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
        _renderView = [[TGPhotoTextRenderView alloc] initWithFrame:CGRectZero];
        _renderView.userInteractionEnabled = false;
        _renderView.text = entity.text;
        _renderView.font = _textView.font;
        _renderView.textWidth = _maxWidth;
        _textView.hidden = true;
#endif
        
        [self setSwatch:entity.swatch];
        [self setStroke:entity.stroke];
    
        [self addSubview:_textView];
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
        [self addSubview:_renderView];
#endif
    }
    return self;
}

- (bool)isEmpty
{
    return [_textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0;
}

- (TGPhotoPaintTextEntity *)entity
{
    TGPhotoPaintTextEntity *entity = [[TGPhotoPaintTextEntity alloc] initWithText:_textView.text font:_font swatch:_swatch baseFontSize:_baseFontSize maxWidth:_maxWidth stroke:_stroke];
    entity.uuid = _entityUUID;
    entity.angle = self.angle;
    entity.scale = self.scale;
    entity.position = self.center;
    
    return entity;
}

- (bool)isEditing
{
    return _textView.isFirstResponder;
}

- (void)beginEditing
{
    if (self.beganEditing != nil)
        self.beganEditing(self);
    
    _textView.editable = true;
    _textView.selectable = true;
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    _renderView.hidden = true;
    _textView.hidden = false;
#endif
    
    [_textView.window makeKeyWindow];
    [_textView becomeFirstResponder];
}

- (void)endEditing
{
    [_textView resignFirstResponder];
    _textView.editable = false;
    _textView.selectable = false;
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    _renderView.text = _textView.text;
    _textView.hidden = true;
    _renderView.hidden = false;
    [self sizeToFit];
#endif
    
    if (self.finishedEditing != nil)
        self.finishedEditing(self);
}

#pragma mark -

- (void)textViewDidChange:(UITextView *)__unused textView
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    _renderView.text = _textView.text;
#endif
    [self sizeToFit];
    [_textView setNeedsDisplay];
}

#pragma mark -

- (void)setSwatch:(TGPaintSwatch *)swatch
{
    _swatch = swatch;
    [self updateColor];
}

- (void)setFont:(TGPhotoPaintFont *)font
{
    _font = font;
    _textView.font = [UIFont boldSystemFontOfSize:_baseFontSize];
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    _renderView.font = _textView.font;
#endif
    [self sizeToFit];
}

- (void)setStroke:(bool)stroke
{
    _stroke = stroke;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 32000
    _textView.legacyShadowEnabled = !stroke;
    [_textView setNeedsDisplay];
#else
    if (stroke)
    {
        _textView.layer.shadowRadius = 0.0f;
        _textView.layer.shadowOpacity = 0.0f;
        _textView.layer.shadowOffset = CGSizeMake(0.0f, 0.0f);
        _textView.layer.shadowColor = [[UIColor clearColor] CGColor];
    }
    else
    {
        _textView.layer.shadowColor = [[UIColor blackColor] CGColor];
        _textView.layer.shadowOffset = CGSizeMake(0.0f, 4.0f);
        _textView.layer.shadowOpacity = 0.4f;
        _textView.layer.shadowRadius = 4.0f;
    }
#endif
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    _renderView.shadowEnabled = !stroke;
#endif
    
    [self updateColor];
    [self setNeedsLayout];
}

- (void)updateColor
{
    if (_stroke)
    {
        _textView.textColor = [UIColor whiteColor];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        _textView.strokeColor = _swatch.color;
#else
        _renderView.textColor = [UIColor whiteColor];
        _renderView.strokeColor = _swatch.color;
#endif
    }
    else
    {
        _textView.textColor = _swatch.color;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        _textView.strokeColor = nil;
#else
        _renderView.textColor = _swatch.color;
        _renderView.strokeColor = nil;
#endif
    }
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    CGFloat x = floor(_textView.font.pointSize / 2.2f);
    CGFloat y = floor(_textView.font.pointSize / 3.2f);
    if (self.selectionView != nil)
        return CGRectContainsPoint(CGRectInset(self.bounds, -(x + 10), -(y + 10)), point);
    else
        return [_textView pointInside:[_textView convertPoint:point fromView:self] withEvent:nil];
}

- (bool)precisePointInside:(CGPoint)point
{
    return [_textView pointInside:[_textView convertPoint:point fromView:self] withEvent:nil];
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    if (!_textView.isFirstResponder)
    {
        CGSize textSize = [_renderView textSize];
        return CGSizeMake(MAX(224, ceil(textSize.width) + 20.0f), ceil(textSize.height) + 20.0f + _textView.font.pointSize * _font.sizeCorrection);
    }
#endif
    CGSize result = [_textView sizeThatFits:CGSizeMake(_maxWidth, FLT_MAX)];
    result.width = MAX(224, ceil(result.width) + 20.0f);
    result.height = ceil(result.height) + 20.0f + _textView.font.pointSize * _font.sizeCorrection;
    return result;
}

- (void)sizeToFit
{
    CGPoint center = self.center;
    CGAffineTransform transform = self.transform;
    self.transform = CGAffineTransformIdentity;
    [super sizeToFit];
    self.center = center;
    self.transform = transform;
    
    if (self.entityChanged != nil)
        self.entityChanged(self);
}

- (CGRect)selectionBounds
{
    CGFloat x = floor(_textView.font.pointSize / 2.8f);
    CGFloat y = floor(_textView.font.pointSize / 4.0f);
    CGRect bounds = CGRectInset(self.bounds, -x, -y);
    CGSize size = CGSizeMake(bounds.size.width * self.scale, bounds.size.height * self.scale);
    return CGRectMake((self.bounds.size.width - size.width) / 2.0f, (self.bounds.size.height - size.height) / 2.0f, size.width, size.height);
}

- (TGPhotoPaintEntitySelectionView *)createSelectionView
{
    TGPhotoTextSelectionView *view = [[TGPhotoTextSelectionView alloc] init];
    view.entityView = self;
    return view;
}

- (void)layoutSubviews
{
    CGRect rect = self.bounds;
    CGFloat correction = _textView.font.pointSize * _font.sizeCorrection;
    rect.origin.y += correction;
    rect.size.height -= correction;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
    _renderView.frame = rect;
#endif
    rect = CGRectOffset(rect, 0.0f, 10.0f);
    
    _textView.frame = rect;
}

@end


@implementation TGPhotoTextSelectionView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        
        _leftHandle = [[UIView alloc] initWithFrame:CGRectMake(0, 0, TGPhotoTextSelectionViewHandleSide, TGPhotoTextSelectionViewHandleSide)];
        [self addSubview:_leftHandle];
        
        _leftGestureRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _leftGestureRecognizer.delegate = self;
        [_leftHandle addGestureRecognizer:_leftGestureRecognizer];
        
        _rightHandle = [[UIView alloc] initWithFrame:CGRectMake(0, 0, TGPhotoTextSelectionViewHandleSide, TGPhotoTextSelectionViewHandleSide)];
        [self addSubview:_rightHandle];
        
        _rightGestureRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _rightGestureRecognizer.delegate = self;
        [_rightHandle addGestureRecognizer:_rightGestureRecognizer];
    }
    return self;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    bool (^isTracking)(UIGestureRecognizer *) = ^bool (UIGestureRecognizer *recognizer)
    {
        return (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged);
    };
    
    if (self.entityView.shouldTouchEntity != nil && !self.entityView.shouldTouchEntity(self.entityView))
        return false;
    
    if (gestureRecognizer == _leftGestureRecognizer)
        return !isTracking(_rightGestureRecognizer);
    
    if (gestureRecognizer == _rightGestureRecognizer)
        return !isTracking(_leftGestureRecognizer);
    
    return true;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *view = [super hitTest:point withEvent:event];
    if (view == self)
        return nil;
    
    return view;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    return CGRectContainsPoint(CGRectInset(self.bounds, -10.0f, -10.0f), point);
}

- (bool)isTracking
{
    bool (^isTracking)(UIGestureRecognizer *) = ^bool (UIGestureRecognizer *recognizer)
    {
        return (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged);
    };
    
    return isTracking(_leftGestureRecognizer) || isTracking(_rightGestureRecognizer);
}

- (void)handlePan:(UIPanGestureRecognizer *)gestureRecognizer
{
    CGPoint parentLocation = [gestureRecognizer locationInView:self.superview];
    
    if (gestureRecognizer.state == UIGestureRecognizerStateChanged)
    {
        CGFloat deltaX = [gestureRecognizer translationInView:self].x;
        if (gestureRecognizer.view == _leftHandle)
            deltaX *= - 1;
        CGFloat scaleDelta = (self.bounds.size.width + deltaX * 2) / self.bounds.size.width;
        
        if (self.entityResized != nil)
            self.entityResized(scaleDelta);
        
        CGFloat angle = 0.0f;
        if (gestureRecognizer.view == _leftHandle)
            angle = atan2(self.center.y - parentLocation.y, self.center.x - parentLocation.x);
        if (gestureRecognizer.view == _rightHandle)
            angle = atan2(parentLocation.y - self.center.y, parentLocation.x - self.center.x);
        
        if (self.entityRotated != nil)
            self.entityRotated(angle);
        
        [gestureRecognizer setTranslation:CGPointZero inView:self];
    }
}

- (void)drawRect:(CGRect)rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGFloat space = 3.0f;
    CGFloat length = 3.0f;
    CGFloat thickness = 1;
    CGRect selectionBounds = CGRectInset(rect, 5.5f, 5.5f);
    
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetShadowWithColor(context, CGSizeZero, 2.5f, [UIColor colorWithWhite:0.0f alpha:0.3f].CGColor);
    
    CGPoint centerPoint = TGPaintCenterOfRect(rect);
    
    NSInteger xCount = (NSInteger)(floor(selectionBounds.size.width / (space + length)));
    CGFloat xGap = ceil(((selectionBounds.size.width - xCount * (space + length)) + space) / 2.0f);
    for (NSInteger i = 0; i < xCount; i++)
    {
        CGContextAddRect(context, CGRectMake(xGap + selectionBounds.origin.x + i * (length + space), selectionBounds.origin.y - thickness / 2.0f, length, thickness));
        
        CGContextAddRect(context, CGRectMake(xGap + selectionBounds.origin.x + i * (length + space), selectionBounds.origin.y + selectionBounds.size.height - thickness / 2.0f, length, thickness));
    }
    
    NSInteger yCount = (NSInteger)(floor(selectionBounds.size.height / (space + length)));
    CGFloat yGap = ceil(((selectionBounds.size.height - yCount * (space + length)) + space) / 2.0f);
    for (NSInteger i = 0; i < yCount; i++)
    {
        CGContextAddRect(context, CGRectMake(selectionBounds.origin.x - thickness / 2.0f, yGap + selectionBounds.origin.y + i * (length + space), thickness, length));
        
        CGContextAddRect(context, CGRectMake(selectionBounds.origin.x + selectionBounds.size.width - thickness / 2.0f, yGap + selectionBounds.origin.y + i * (length + space), thickness, length));
    }
    
    CGContextFillPath(context);
    
    CGContextSetFillColorWithColor(context, TGAccentColor().CGColor);
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, thickness);
    
    void (^drawEllipse)(CGPoint) = ^(CGPoint center)
    {
        CGContextSetShadowWithColor(context, CGSizeZero, 2.5f, [UIColor clearColor].CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(center.x - 4.5f, center.y - 4.5f, 9.0f, 9.0f));
        CGContextStrokeEllipseInRect(context, CGRectMake(center.x - 4.5f, center.y - 4.5f, 9.0f, 9.0f));
    };
    
    drawEllipse(CGPointMake(5.5f, centerPoint.y));
    drawEllipse(CGPointMake(rect.size.width - 5.5f, centerPoint.y));
}

- (void)layoutSubviews
{
    _leftHandle.frame = CGRectMake(-9.5f, floor((self.bounds.size.height - _leftHandle.frame.size.height) / 2.0f), _leftHandle.frame.size.width, _leftHandle.frame.size.height);
    _rightHandle.frame = CGRectMake(self.bounds.size.width - _rightHandle.frame.size.width + 9.5f, floor((self.bounds.size.height - _rightHandle.frame.size.height) / 2.0f), _rightHandle.frame.size.width, _rightHandle.frame.size.height);
}

@end


@implementation TGPhotoTextView

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
- (instancetype)initWithFrame:(CGRect)frame
{
    NSTextStorage *textStorage = [[NSTextStorage alloc] init];
    TGPhotoTextLayoutManager *layoutManager = [[TGPhotoTextLayoutManager alloc] init];
    
    NSTextContainer *container = [[NSTextContainer alloc] initWithSize:CGSizeMake(0.0f, CGFLOAT_MAX)];
    container.widthTracksTextView = true;
    [layoutManager addTextContainer:container];
    [textStorage addLayoutManager:layoutManager];
    
    return [self initWithFrame:frame textContainer:container];
}
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 32000
- (void)drawRect:(CGRect)rect
{
    if (self.legacyShadowEnabled)
    {
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSaveGState(context);
        CGContextSetShadowWithColor(context, CGSizeMake(0.0f, 4.0f), 4.0f, [[UIColor colorWithWhite:0.0f alpha:0.4f] CGColor]);
        [super drawRect:rect];
        CGContextRestoreGState(context);
    }
    else
    {
        [super drawRect:rect];
    }
}
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 32000
- (CGRect)caretRectForPosition:(UITextPosition *)position
{
    CGRect rect = [super caretRectForPosition:position];
    rect.size.width = rect.size.height / 25.0f;
    return rect;
}
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
- (CGFloat)strokeWidth
{
    return ((TGPhotoTextLayoutManager *)self.layoutManager).strokeWidth;
}

- (void)setStrokeWidth:(CGFloat)strokeWidth
{
    [(TGPhotoTextLayoutManager *)self.layoutManager setStrokeWidth:strokeWidth];
    [self setNeedsDisplay];
}

- (UIColor *)strokeColor
{
    return ((TGPhotoTextLayoutManager *)self.layoutManager).strokeColor;
}

- (void)setStrokeColor:(UIColor *)strokeColor
{
    [(TGPhotoTextLayoutManager *)self.layoutManager setStrokeColor:strokeColor];
    [self setNeedsDisplay];
}

- (CGPoint)strokeOffset
{
    return ((TGPhotoTextLayoutManager *)self.layoutManager).strokeOffset;
}

- (void)setStrokeOffset:(CGPoint)strokeOffset
{
    [(TGPhotoTextLayoutManager *)self.layoutManager setStrokeOffset:strokeOffset];
    [self setNeedsDisplay];
}
#endif

@end


#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
@implementation TGPhotoTextLayoutManager

- (void)showCGGlyphs:(const CGGlyph *)glyphBuffer positions:(const CGPoint *)glyphOrigins count:(NSUInteger)glyphCount font:(UIFont *)font matrix:(CGAffineTransform)textMatrix attributes:(NSDictionary *)attributes inContext:(CGContextRef)context
{
    if (self.strokeColor != nil)
    {
        CGContextSetStrokeColorWithColor(context, self.strokeColor.CGColor);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        
        CGFloat lineWidth = self.strokeWidth > FLT_EPSILON ? self.strokeWidth : floor(font.pointSize / 9.0f);
        CGContextSetLineWidth(context, lineWidth);
        CGContextSetTextDrawingMode(context, kCGTextStroke);
        
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, self.strokeOffset.x, self.strokeOffset.y);
        
        [super showCGGlyphs:glyphBuffer positions:glyphOrigins count:glyphCount font:font matrix:textMatrix attributes:attributes inContext:context];
        
        CGContextRestoreGState(context);
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextSetTextDrawingMode(context, kCGTextFill);
    }
    [super showCGGlyphs:glyphBuffer positions:glyphOrigins count:glyphCount font:font matrix:textMatrix attributes:attributes inContext:context];
}

@end
#endif


#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000

@implementation TGPhotoTextRenderView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = false;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setText:(NSString *)text
{
    _text = [text copy];
    [self setNeedsDisplay];
}

- (void)setFont:(UIFont *)font
{
    _font = font;
    [self setNeedsDisplay];
}

- (void)setTextColor:(UIColor *)textColor
{
    _textColor = textColor;
    [self setNeedsDisplay];
}

- (void)setStrokeColor:(UIColor *)strokeColor
{
    _strokeColor = strokeColor;
    [self setNeedsDisplay];
}

- (void)setStrokeWidth:(CGFloat)strokeWidth
{
    _strokeWidth = strokeWidth;
    [self setNeedsDisplay];
}

- (void)setStrokeOffset:(CGPoint)strokeOffset
{
    _strokeOffset = strokeOffset;
    [self setNeedsDisplay];
}

- (void)setShadowEnabled:(bool)shadowEnabled
{
    _shadowEnabled = shadowEnabled;
    [self setNeedsDisplay];
}

- (void)setTextWidth:(CGFloat)textWidth
{
    _textWidth = textWidth;
    [self setNeedsDisplay];
}

- (CGFloat)_effectiveTextWidth
{
    return _textWidth > FLT_EPSILON ? _textWidth : CGFLOAT_MAX;
}

- (CGFloat)_effectiveStrokeWidth
{
    if (_strokeColor == nil)
        return 0.0f;
    return _strokeWidth > FLT_EPSILON ? _strokeWidth : floor(_font.pointSize / 9.0f);
}

- (CGSize)textSize
{
    if (_font == nil)
        return CGSizeZero;
    
    NSString *text = _text.length != 0 ? _text : @" ";
    CGSize size = [text sizeWithFont:_font constrainedToSize:CGSizeMake([self _effectiveTextWidth], CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return CGSizeMake(ceil(size.width), ceil(size.height));
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
    CGSize textSize = [self textSize];
    CGFloat margin = ceil([self _effectiveStrokeWidth] / 2.0f + MAX(fabs(_strokeOffset.x), fabs(_strokeOffset.y)));
    return CGSizeMake(textSize.width + margin * 2.0f, textSize.height + margin * 2.0f);
}

- (void)drawRect:(CGRect)__unused rect
{
    if (_text.length == 0 || _font == nil)
        return;
    
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGSize bounds = self.bounds.size;
    CGSize textSize = [self textSize];
    CGFloat textWidth = MIN([self _effectiveTextWidth], MAX(bounds.width, textSize.width));
    CGRect textRect = CGRectMake(floor((bounds.width - textWidth) / 2.0f), floor((bounds.height - textSize.height) / 2.0f), textWidth, textSize.height);
    
    if (_strokeColor != nil)
    {
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, _strokeOffset.x, _strokeOffset.y);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextSetLineWidth(context, [self _effectiveStrokeWidth]);
        CGContextSetStrokeColorWithColor(context, _strokeColor.CGColor);
        CGContextSetTextDrawingMode(context, kCGTextStroke);
        [_text drawInRect:textRect withFont:_font lineBreakMode:NSLineBreakByWordWrapping alignment:NSTextAlignmentCenter];
        CGContextRestoreGState(context);
    }
    
    CGContextSaveGState(context);
    if (_shadowEnabled)
        CGContextSetShadowWithColor(context, CGSizeMake(0.0f, 4.0f), 4.0f, [UIColor colorWithWhite:0.0f alpha:0.4f].CGColor);
    CGContextSetTextDrawingMode(context, kCGTextFill);
    CGContextSetFillColorWithColor(context, (_textColor ?: [UIColor whiteColor]).CGColor);
    [_text drawInRect:textRect withFont:_font lineBreakMode:NSLineBreakByWordWrapping alignment:NSTextAlignmentCenter];
    CGContextRestoreGState(context);
}

@end

#endif
