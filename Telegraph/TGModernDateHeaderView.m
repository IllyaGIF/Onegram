#import "TGModernDateHeaderView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraphConversationMessageAssetsSource.h"

#import "TGPresentation.h"
#import "TGMessagesStyle.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

@interface TGModernDateHeaderView ()
{
    UILabel *_dateLabel;
    UILabel *_timeLabel;
    UIImageView *_backgroundImageView;
    
    int _date;
    CGSize _textSize;
    CGSize _timeSize;
    bool _messagesStyle;
    bool _glossyMessagesStyle;
    
    TGPresentation *_presentation;
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@end

@implementation TGModernDateHeaderView

+ (void)drawDate:(int)date forContainerWidth:(CGFloat)containerWidth inContext:(CGContextRef)context andBindBackgroundToContainer:(UIView *)__unused backgroundContainer atPosition:(CGPoint)__unused position presentation:(TGPresentation *)presentation
{
    static UIFont *font = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = TGBoldSystemFontOfSize(13.0f);
    });
    
    NSString *text = [TGDateUtils stringForDialogTime:date * 24 * 60 * 60];
    CGSize textSize = [text sizeWithFont:font];
    textSize.width = CGOdd(CGCeil(textSize.width));
    textSize.height = CGOdd(CGCeil(textSize.height));
    
    CGPoint textOrigin = CGPointMake(CGFloor((containerWidth - textSize.width) / 2), CGFloor((27.0f - textSize.height) / 2) + TGRetinaPixel);
    textOrigin.x = CGEven(textOrigin.x);
    
    UIImage *backgroundImage = presentation.images.chatSystemBackground;
    CGRect backgroundFrame = CGRectMake(textOrigin.x - 10, textOrigin.y - 2, textSize.width + 20, backgroundImage.size.height);
    OGPlatformDrawStretchableImage(backgroundImage, backgroundFrame, kCGBlendModeCopy);
    
    CGContextSetFillColorWithColor(context, presentation.pallete.chatSystemTextColor.CGColor);
    [text drawAtPoint:textOrigin withFont:font];
}

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:frame];
    if (self)
    {
        self.viewIdentifier = @"_date";
        _presentation = presentation;
        
        _backgroundImageView = [[UIImageView alloc] initWithImage:presentation.images.chatSystemBackground];
        [self addSubview:_backgroundImageView];
        
        _dateLabel = [[UILabel alloc] init];
        _dateLabel.transform = CGAffineTransformMakeRotation((float)M_PI);
        _dateLabel.textColor = presentation.pallete.chatSystemTextColor;
        _dateLabel.font = [TGPresentation classicTelegramStyle] ? [TGPresentation classicTelegramBoldFontOfSize:13.0f] : TGMediumSystemFontOfSize(13.0f);
        _dateLabel.textAlignment = NSTextAlignmentCenter;
        _dateLabel.backgroundColor = [UIColor clearColor];
        [self addSubview:_dateLabel];
        
        _date = INT_MIN;
        [self updateStyle];
        
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    CGRect titleFrame = _messagesStyle ? _dateLabel.frame : _backgroundImageView.frame;
    if (_pressed == nil || !CGRectContainsPoint(CGRectInset(titleFrame, -8.0f, -6.0f), point))
        return nil;
    return [super hitTest:point withEvent:event];
}

- (void)tapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateEnded && _pressed != nil)
        _pressed(_date);
}

- (void)updateStyle
{
    bool messagesStyle = [TGPresentation messagesStyle];
    bool glossyMessagesStyle = [TGPresentation glossyMessagesStyle];
    if (_messagesStyle == messagesStyle && _glossyMessagesStyle == glossyMessagesStyle)
        return;
    
    bool refreshesDate = _messagesStyle && messagesStyle && _date != INT_MIN;
    _messagesStyle = messagesStyle;
    _glossyMessagesStyle = glossyMessagesStyle;
    _backgroundImageView.hidden = messagesStyle;
    if (messagesStyle)
    {
        if (_timeLabel == nil)
        {
            _timeLabel = [[UILabel alloc] init];
            _timeLabel.transform = CGAffineTransformMakeRotation((float)M_PI);
            _timeLabel.backgroundColor = [UIColor clearColor];
            [self addSubview:_timeLabel];
        }
        _timeLabel.font = [TGMessagesStyle captionFont];
        _timeLabel.textColor = [TGMessagesStyle captionColor];
        _dateLabel.font = [TGMessagesStyle boldCaptionFont];
        _dateLabel.textColor = [TGMessagesStyle captionColor];
    }
    else
    {
        _dateLabel.font = [TGPresentation classicTelegramStyle] ? [TGPresentation classicTelegramBoldFontOfSize:13.0f] : TGMediumSystemFontOfSize(13.0f);
        _dateLabel.textColor = _presentation.pallete.chatSystemTextColor;
    }
    _dateLabel.shadowColor = glossyMessagesStyle ? [TGMessagesStyle captionShadowColor] : nil;
    _dateLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    _timeLabel.hidden = !messagesStyle || glossyMessagesStyle;
    if (refreshesDate)
    {
        int date = _date;
        _date = INT_MIN;
        [self setDate:date];
    }
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _backgroundImageView.image = presentation.images.chatSystemBackground;
    _dateLabel.textColor = presentation.pallete.chatSystemTextColor;
    [self updateStyle];
}

- (void)willBecomeRecycled
{
}

- (void)setDate:(int)date
{
    if (_date != date)
    {
        _date = date;
        
        if (_messagesStyle)
        {
            _dateLabel.text = _glossyMessagesStyle ? [TGMessagesStyle timestampTextForDate:_date] : [TGMessagesStyle dayTextForDate:_date];
            _timeLabel.text = [TGMessagesStyle timeTextForDate:_date];
            _textSize = OGPlatformSingleLineTextSize(_dateLabel.text, _dateLabel.font);
            _timeSize = OGPlatformSingleLineTextSize(_timeLabel.text, _timeLabel.font);
            _viewStateIdentifier = [[NSString alloc] initWithFormat:@"date/%d", _date];
            [self setNeedsLayout];
            return;
        }
        
        _dateLabel.text = [TGDateUtils stringForDialogTime:_date * 24 * 60 * 60];
        CGRect dateFrame = _dateLabel.frame;
        _textSize = dateFrame.size = [_dateLabel.text sizeWithFont:_dateLabel.font];
        dateFrame.size.width = CGOdd(CGCeil(dateFrame.size.width));
        dateFrame.size.height = CGOdd(CGCeil(dateFrame.size.height));
        _dateLabel.frame = dateFrame;
        
        _viewStateIdentifier = [[NSString alloc] initWithFormat:@"date/%d", _date];
        
        [self setNeedsLayout];
    }
}

- (int)date {
    return _date;
}

- (void)updateAssets
{
    _backgroundImageView.image = _presentation.images.chatSystemBackground;
}

- (void)layoutSubviews
{
    CGRect bounds = self.bounds;
    
    if (_glossyMessagesStyle)
    {
        CGSize dateSize = CGSizeMake(MIN(bounds.size.width, CGCeil(_textSize.width)), CGCeil(_textSize.height));
        _dateLabel.frame = CGRectMake(CGFloor((bounds.size.width - dateSize.width) / 2.0f), CGFloor((bounds.size.height - dateSize.height) / 2.0f), dateSize.width, dateSize.height);
        return;
    }
    
    if (_messagesStyle)
    {
        CGSize daySize = CGSizeMake(CGCeil(_textSize.width), CGCeil(_textSize.height));
        CGSize timeSize = CGSizeMake(CGCeil(_timeSize.width), CGCeil(_timeSize.height));
        CGFloat timeOriginX = CGFloor((bounds.size.width - daySize.width - [TGMessagesStyle timestampWordSpacing] - timeSize.width) / 2.0f);
        CGFloat baselineInset = [TGMessagesStyle timestampBaselineInset];
        _timeLabel.frame = CGRectMake(timeOriginX, TGScreenPixelFloor(baselineInset - timeSize.height + _timeLabel.font.ascender), timeSize.width, timeSize.height);
        _dateLabel.frame = CGRectMake(timeOriginX + timeSize.width + [TGMessagesStyle timestampWordSpacing], TGScreenPixelFloor(baselineInset - daySize.height + _dateLabel.font.ascender), daySize.width, daySize.height);
        return;
    }
    
    CGFloat dateOffset = iosMajorVersion() >= 7 ? -1.0f : -TGRetinaPixel;
    CGRect dateFrame = _dateLabel.frame;
    dateFrame.size = _textSize;
    dateFrame.size.width = CGOdd(CGCeil(dateFrame.size.width));
    dateFrame.size.height = CGOdd(CGCeil(dateFrame.size.height));
    dateFrame.origin = CGPointMake(CGFloor((bounds.size.width - dateFrame.size.width) / 2), CGFloor((bounds.size.height - dateFrame.size.height) / 2) + 1.0f + dateOffset);
    dateFrame.origin.x = CGEven(dateFrame.origin.x);
    _dateLabel.frame = dateFrame;
    
    CGRect backgroundFrame = CGRectMake(dateFrame.origin.x - 10, dateFrame.origin.y - 2 + (iosMajorVersion() >= 7 ? 0.0f : TGRetinaPixel), dateFrame.size.width + 20, _backgroundImageView.frame.size.height);
    _backgroundImageView.frame = backgroundFrame;
}

@end
