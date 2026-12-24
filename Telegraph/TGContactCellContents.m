#import "TGContactCellContents.h"

#import "TGPresentation.h"

@interface TGContactCellContents ()

@property (nonatomic) NSString *validTitleFirst;
@property (nonatomic) NSString *validTitleSecond;
@property (nonatomic) int validTitleBoldMode;
@property (nonatomic) CGFloat validWidth;
@property (nonatomic) CGPoint validTitleOffset;
@property (nonatomic) bool validHighlighted;
@property (nonatomic) bool validMutualContact;

@end

@implementation TGContactCellContents

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        self.opaque = false;
        self.contentMode = UIViewContentModeLeft;
    }
    return self;
}

- (void)requestRedrawIfNeeded
{
    if (_validHighlighted != self.highlighted ||
        ABS(_validWidth - self.frame.size.width) > FLT_EPSILON ||
        !CGPointEqualToPoint(_validTitleOffset, _titleOffset) ||
        _validTitleBoldMode != _titleBoldMode ||
        _validMutualContact != _mutualContact ||
        ((_validTitleFirst == nil) != (_titleFirst != nil) || (_validTitleFirst != nil && ![_validTitleFirst isEqualToString:_titleFirst])) ||
        ((_validTitleSecond == nil) != (_titleSecond != nil) || (_validTitleSecond != nil && ![_validTitleSecond isEqualToString:_titleSecond])))
    {
        [self setNeedsDisplay];
    }
}

- (void)setHighlighted:(bool)highlighted
{
    _highlighted = highlighted;
    
    [self requestRedrawIfNeeded];
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    [self requestRedrawIfNeeded];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    [self setNeedsDisplay];
}

- (void)drawMutualBadgeInRect:(CGRect)rect context:(CGContextRef)context
{
    UIColor *color = _presentation.pallete.accentColor ?: UIColorRGB(0x007ee5);
    CGContextSaveGState(context);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, rect);
    CGFloat unit = rect.size.width / 10.0f;
    CGFloat x = rect.origin.x;
    CGFloat y = rect.origin.y;
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, MAX(1.0f, unit * 1.1f));
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, x + unit * 2.6f, y + unit * 3.8f);
    CGContextAddLineToPoint(context, x + unit * 7.2f, y + unit * 3.8f);
    CGContextMoveToPoint(context, x + unit * 5.8f, y + unit * 2.4f);
    CGContextAddLineToPoint(context, x + unit * 7.2f, y + unit * 3.8f);
    CGContextAddLineToPoint(context, x + unit * 5.8f, y + unit * 5.2f);
    CGContextMoveToPoint(context, x + unit * 7.4f, y + unit * 6.2f);
    CGContextAddLineToPoint(context, x + unit * 2.8f, y + unit * 6.2f);
    CGContextMoveToPoint(context, x + unit * 4.2f, y + unit * 4.8f);
    CGContextAddLineToPoint(context, x + unit * 2.8f, y + unit * 6.2f);
    CGContextAddLineToPoint(context, x + unit * 4.2f, y + unit * 7.6f);
    CGContextStrokePath(context);
    CGContextRestoreGState(context);
}

- (void)drawRect:(CGRect)__unused rect
{
    CGSize size = self.frame.size;
    
    _validTitleFirst = _titleFirst;
    _validTitleSecond = _titleSecond;
    _validTitleBoldMode = _titleBoldMode;
    _validWidth = size.width;
    _validTitleOffset = _titleOffset;
    _validHighlighted = self.highlighted;
    _validMutualContact = _mutualContact;
    
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    UIFont *titleFirstFont = (_titleBoldMode & 1) ? _titleBoldFont : _titleFont;
    UIFont *titleSecondFont = (_titleBoldMode & 2) ? _titleBoldFont : _titleFont;
    
    CGSize titleFirstSize = [_titleFirst sizeWithFont:titleFirstFont];
    CGFloat rightInset = _titleRightInset > 0.0f ? _titleRightInset : 8.0f;
    CGFloat badgeSize = _mutualContact ? MAX(10.0f, ceil(titleFirstFont.pointSize * 0.8f)) : 0.0f;
    CGFloat availableWidth = MAX(0.0f, size.width - _titleOffset.x - rightInset - (badgeSize > 0.0f ? badgeSize + 5.0f : 0.0f));
    titleFirstSize.width = MIN(titleFirstSize.width, MAX(0.0f, availableWidth - (_titleRightInset <= 0.0f || _titleSecond.length != 0 ? 11.0f : 0.0f)));
    
    CGSize titleSecondSize = [_titleSecond sizeWithFont:titleSecondFont];
    titleSecondSize.width = MIN(titleSecondSize.width, MAX(0.0f, availableWidth - titleFirstSize.width - 4.0f));
    
    bool invertsText = _highlighted && [TGPresentation classicTelegramStyle];
    if (invertsText)
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    else if (_isDisabled)
    {
        CGContextSetFillColorWithColor(context, (_presentation.pallete.secondaryTextColor ?: UIColorRGB(0xaeaeae)).CGColor);
    }
    else
        CGContextSetFillColorWithColor(context, (_titleColor ?: _presentation.pallete.textColor).CGColor);
    
    [_titleFirst drawInRect:CGRectMake(_titleOffset.x, _titleOffset.y, titleFirstSize.width, titleFirstSize.height) withFont:titleFirstFont lineBreakMode:NSLineBreakByTruncatingTail];
    
    [_titleSecond drawInRect:CGRectMake(_titleOffset.x + titleFirstSize.width + 4, _titleOffset.y, titleSecondSize.width, titleFirstSize.height) withFont:titleSecondFont];
    
    if (badgeSize > 0.0f)
    {
        CGFloat titleEnd = _titleOffset.x + titleFirstSize.width + (_titleSecond.length != 0 ? 4.0f + titleSecondSize.width : 0.0f);
        CGRect badgeRect = CGRectMake(floor(titleEnd + 5.0f), floor(_titleOffset.y + (titleFirstSize.height - badgeSize) / 2.0f), badgeSize, badgeSize);
        [self drawMutualBadgeInRect:badgeRect context:context];
    }
    
    if (_dateLabel != nil && !_dateLabel.hidden && _dateLabel.frame.size.width > FLT_EPSILON && _dateLabel.frame.size.height > FLT_EPSILON)
    {
        CGRect dateFrame = _dateLabel.frame;
        CGContextTranslateCTM(context, dateFrame.origin.x, dateFrame.origin.y);
        _dateLabel.highlighted = _highlighted;
        UIColor *dateColor = _dateLabel.textColor;
        if (invertsText)
            _dateLabel.textColor = [UIColor whiteColor];
        [_dateLabel drawRect:CGRectMake(0, 0, dateFrame.size.width, dateFrame.size.height)];
        if (invertsText)
            _dateLabel.textColor = dateColor;
    }
}

@end
