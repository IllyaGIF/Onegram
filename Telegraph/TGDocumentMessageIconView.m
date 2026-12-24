#import "TGDocumentMessageIconView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessageImageView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMessageImageViewOverlayView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGPresentation.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGSurfaceRenderer.h"

@interface TGMessagesMediaButtonView : UIView

@property (nonatomic, strong) UIColor *color;
@property (nonatomic) int overlayType;
@property (nonatomic) CGFloat progress;
@property (nonatomic, strong) NSString *fileName;

@end

@implementation TGMessagesMediaButtonView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = false;
        self.userInteractionEnabled = false;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setColor:(UIColor *)color
{
    if ([_color isEqual:color])
        return;
    _color = color;
    [self setNeedsDisplay];
}

- (void)setOverlayType:(int)overlayType
{
    if (_overlayType == overlayType)
        return;
    _overlayType = overlayType;
    [self setNeedsDisplay];
}

- (void)setProgress:(CGFloat)progress
{
    progress = CGFloor(MAX(0.0f, MIN(1.0f, progress)) * 160.0f) / 160.0f;
    if (ABS(_progress - progress) < FLT_EPSILON)
        return;
    _progress = progress;
    [self setNeedsDisplay];
}

- (void)setFileName:(NSString *)fileName
{
    if (TGStringCompare(_fileName, fileName))
        return;
    _fileName = fileName;
    [self setNeedsDisplay];
}

- (void)drawDocumentInContext:(CGContextRef)context
{
    static const CGFloat fold = 10.0f;
    CGSize size = self.bounds.size;
    CGRect page = CGRectMake(CGFloor((size.width - 34.0f) / 2.0f) + 0.5f, 0.5f, 33.0f, size.height - 1.0f);
    CGFloat right = CGRectGetMaxX(page);
    
    CGContextSetLineWidth(context, 1.0f);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetStrokeColorWithColor(context, UIColorRGB(0xb2b2b2).CGColor);
    CGContextMoveToPoint(context, page.origin.x, page.origin.y);
    CGContextAddLineToPoint(context, right - fold, page.origin.y);
    CGContextAddLineToPoint(context, right, page.origin.y + fold);
    CGContextAddLineToPoint(context, right, CGRectGetMaxY(page));
    CGContextAddLineToPoint(context, page.origin.x, CGRectGetMaxY(page));
    CGContextClosePath(context);
    CGContextDrawPath(context, kCGPathFillStroke);
    CGContextMoveToPoint(context, right - fold, page.origin.y);
    CGContextAddLineToPoint(context, right - fold, page.origin.y + fold);
    CGContextAddLineToPoint(context, right, page.origin.y + fold);
    CGContextStrokePath(context);
    
    NSString *extension = [[_fileName pathExtension] uppercaseString];
    if (extension.length == 0 || extension.length > 5)
        return;
    UIFont *font = [UIFont boldSystemFontOfSize:extension.length > 4 ? 8.0f : 10.0f];
    CGSize textSize = OGPlatformSingleLineTextSize(extension, font);
    CGContextSetFillColorWithColor(context, UIColorRGB(0x8e8e93).CGColor);
    OGPlatformDrawSingleLineText(extension, font, CGPointMake(CGFloor(CGRectGetMidX(page) - textSize.width / 2.0f), CGFloor((size.height + fold - textSize.height) / 2.0f)));
}

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (_fileName.length != 0 && _overlayType != TGMessageImageViewOverlayProgress)
    {
        [self drawDocumentInContext:context];
        return;
    }
    
    CGFloat scale = self.bounds.size.width / 29.0f;
    CGContextScaleCTM(context, scale, scale);
    CGContextSetStrokeColorWithColor(context, _color.CGColor);
    CGContextSetFillColorWithColor(context, _color.CGColor);
    CGContextSetLineWidth(context, 1.0f);
    CGContextStrokeEllipseInRect(context, CGRectMake(0.5f, 0.5f, 28.0f, 28.0f));
    
    if (_progress > FLT_EPSILON)
    {
        CGContextSetLineWidth(context, 3.0f);
        CGContextAddArc(context, 14.5f, 14.5f, 13.0f, (CGFloat)-M_PI_2, (CGFloat)(-M_PI_2 + M_PI * 2.0 * _progress), 0);
        CGContextStrokePath(context);
    }
    
    if (_overlayType == TGMessageImageViewOverlayPauseMedia)
    {
        CGContextFillRect(context, CGRectMake(9.5f, 9.0f, 4.0f, 11.0f));
        CGContextFillRect(context, CGRectMake(15.5f, 9.0f, 4.0f, 11.0f));
    }
    else if (_overlayType == TGMessageImageViewOverlayDownload)
    {
        CGContextSetLineWidth(context, 1.5f);
        CGContextMoveToPoint(context, 14.5f, 8.0f);
        CGContextAddLineToPoint(context, 14.5f, 20.0f);
        CGContextMoveToPoint(context, 9.5f, 15.0f);
        CGContextAddLineToPoint(context, 14.5f, 20.0f);
        CGContextAddLineToPoint(context, 19.5f, 15.0f);
        CGContextStrokePath(context);
    }
    else if (_overlayType == TGMessageImageViewOverlayProgress)
    {
        CGContextFillRect(context, CGRectMake(10.5f, 10.5f, 8.0f, 8.0f));
    }
    else
    {
        CGContextMoveToPoint(context, 10.5f, 8.0f);
        CGContextAddLineToPoint(context, 21.5f, 14.5f);
        CGContextAddLineToPoint(context, 10.5f, 21.0f);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
}

@end

@interface TGDocumentMessageIconView ()
{
    UILabel *_extensionLabel;
    
    TGModernButton *_buttonView;
    TGMessageImageViewOverlayView *_overlayView;
    UIImageView *_brandedMediaButtonView;
    TGMessagesMediaButtonView *_messagesMediaButtonView;
    
    CGFloat _progress;
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@end

@implementation TGDocumentMessageIconView

static UIImage *TGBrandedMediaButtonImage(CGFloat diameter, bool paused)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (ABS(diameter - 20.0f) < FLT_EPSILON)
    {
        OGTheme *theme = [OGTheme brandedTheme];
        CGSize size = CGSizeMake(diameter, diameter);
        UIImage *background = [theme.surfaceRenderer imageWithStyle:theme.conversationAppearance.voiceButtonSurfaceStyle size:size bodyFrame:CGRectMake(0.0f, 0.0f, diameter, diameter)];
        [background drawAtPoint:CGPointZero];
    }
    else
    {
        CGRect bounds = CGRectMake(0.5f, 0.5f, diameter - 1.0f, diameter - 1.0f);
        CGContextSaveGState(context);
        CGContextAddEllipseInRect(context, bounds);
        CGContextClip(context);
        NSArray *bodyColors = @[[UIColor colorWithRed:0.67f green:0.86f blue:1.0f alpha:1.0f], [UIColor colorWithRed:0.19f green:0.69f blue:0.96f alpha:1.0f], [UIColor colorWithRed:0.03f green:0.58f blue:0.89f alpha:1.0f]];
        const CGFloat bodyLocations[] = {0.0f, 0.48f, 1.0f};
        OGPlatformDrawGradient(context, CGPointZero, CGPointMake(0.0f, diameter), bodyColors, bodyLocations);
        CGContextRestoreGState(context);

        CGContextSaveGState(context);
        CGContextAddEllipseInRect(context, CGRectMake(2.0f, 1.5f, diameter - 4.0f, diameter * 0.53f));
        CGContextClip(context);
        OGPlatformDrawGradient(context, CGPointMake(0.0f, 1.0f), CGPointMake(0.0f, diameter * 0.53f), @[UIColorRGBA(0xffffff, 0.72f), UIColorRGBA(0xffffff, 0.10f)], NULL);
        CGContextRestoreGState(context);

        CGContextSetStrokeColorWithColor(context, UIColorRGBA(0x4d8db8, 0.70f).CGColor);
        CGContextSetLineWidth(context, 1.0f);
        CGContextStrokeEllipseInRect(context, bounds);

    }

    CGContextSaveGState(context);
    CGContextSetShadowWithColor(context, CGSizeMake(0.0f, 1.0f), 0.5f, UIColorRGBA(0x000000, 0.25f).CGColor);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    if (!paused)
    {
        CGFloat glyphWidth = CGFloor(diameter * 0.30f);
        CGFloat glyphHeight = CGFloor(diameter * 0.40f);
        CGFloat x = CGFloor((diameter - glyphWidth) / 2.0f) + 1.0f;
        CGFloat y = CGFloor((diameter - glyphHeight) / 2.0f);
        CGContextBeginPath(context);
        CGContextMoveToPoint(context, x, y);
        CGContextAddLineToPoint(context, x + glyphWidth, y + glyphHeight / 2.0f);
        CGContextAddLineToPoint(context, x, y + glyphHeight);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
    else
    {
        CGFloat barWidth = MAX(3.0f, CGFloor(diameter * 0.11f));
        CGFloat barHeight = CGFloor(diameter * 0.38f);
        CGFloat gap = MAX(3.0f, CGFloor(diameter * 0.10f));
        CGFloat totalWidth = barWidth * 2.0f + gap;
        CGFloat x = CGFloor((diameter - totalWidth) / 2.0f);
        CGFloat y = CGFloor((diameter - barHeight) / 2.0f);
        CGContextFillRect(context, CGRectMake(x, y, barWidth, barHeight));
        CGContextFillRect(context, CGRectMake(x + barWidth + gap, y, barWidth, barHeight));
    }
    CGContextRestoreGState(context);

    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)updateMessagesMediaButton
{
    if (_buttonView == nil)
        return;
    
    bool displaysButton = [TGPresentation messagesStyle];
    if (displaysButton && _messagesMediaButtonView == nil)
    {
        _messagesMediaButtonView = [[TGMessagesMediaButtonView alloc] initWithFrame:_buttonView.bounds];
        [_buttonView addSubview:_messagesMediaButtonView];
    }
    _messagesMediaButtonView.hidden = !displaysButton;
    if (![TGPresentation brandedIOS6Style])
        _overlayView.hidden = displaysButton;
    if (!displaysButton)
        return;
    
    _messagesMediaButtonView.frame = _buttonView.bounds;
    _messagesMediaButtonView.color = _incoming ? _presentation.pallete.chatIncomingAccentColor : _presentation.pallete.chatOutgoingAccentColor;
    _messagesMediaButtonView.overlayType = _overlayType;
    _messagesMediaButtonView.fileName = _fileName;
    _messagesMediaButtonView.progress = _overlayType == TGMessageImageViewOverlayProgress ? _progress : ((_overlayType == TGMessageImageViewOverlayPlayMedia || _overlayType == TGMessageImageViewOverlayPauseMedia) ? _playbackProgress : 0.0f);
}

- (void)setPlaybackProgress:(CGFloat)playbackProgress
{
    _playbackProgress = playbackProgress;
    [self updateMessagesMediaButton];
}

- (void)updateBrandedMediaButton
{
    [self updateMessagesMediaButton];
    if (![TGPresentation brandedIOS6Style])
        return;

    if (_brandedMediaButtonView == nil)
    {
        _brandedMediaButtonView = [[UIImageView alloc] initWithFrame:_buttonView.frame];
        _brandedMediaButtonView.userInteractionEnabled = false;
        [self addSubview:_brandedMediaButtonView];
    }

    bool brandedMedia = _overlayType == TGMessageImageViewOverlayPlayMedia || _overlayType == TGMessageImageViewOverlayPauseMedia;
    _brandedMediaButtonView.hidden = !brandedMedia;
    _overlayView.hidden = brandedMedia;
    if (!brandedMedia)
        return;

    _brandedMediaButtonView.frame = _buttonView.frame;
    _brandedMediaButtonView.image = TGBrandedMediaButtonImage(MIN(_buttonView.bounds.size.width, _buttonView.bounds.size.height), _overlayType == TGMessageImageViewOverlayPauseMedia);
    [self bringSubviewToFront:_brandedMediaButtonView];
}

static UIImage *highlightImageForDiameter(CGFloat diameter) {
    static NSMutableDictionary *dict = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dict = [[NSMutableDictionary alloc] init];
    });
    UIImage *cachedImage = dict[@((int)diameter)];
    if (cachedImage != nil) {
        return cachedImage;
    } else {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, UIColorRGBA(0x000000, 0.2f).CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, diameter, diameter));
        cachedImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (cachedImage != nil) {
            dict[@((int)diameter)] = cachedImage;
        }
        return cachedImage;
    }
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _extensionLabel = [[UILabel alloc] init];
        _extensionLabel.backgroundColor = [UIColor clearColor];
        _extensionLabel.opaque = false;
        _extensionLabel.textColor = TGAccentColor();
        _extensionLabel.font = TGSystemFontOfSize(19.0f);
        [self addSubview:_extensionLabel];
        
        _diameter = 44.0f;
        
        _buttonView = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _diameter, _diameter)];
        _buttonView.exclusiveTouch = true;
        _buttonView.modernHighlight = true;
        [_buttonView addTarget:self action:@selector(actionButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        
        _overlayView = [[TGMessageImageViewOverlayView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _diameter, _diameter)];
        [_overlayView setRadius:_diameter];
        _overlayView.userInteractionEnabled = false;
        [_buttonView addSubview:_overlayView];
        
        _buttonView.highlightImage = highlightImageForDiameter(_diameter);
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _overlayView.incomingColor = presentation.pallete.chatIncomingButtonColor;
    _overlayView.outgoingColor = [TGPresentation brandedIOS6Style] ? [UIColor whiteColor] : presentation.pallete.chatOutgoingButtonColor;
    _overlayView.incomingIconColor = presentation.pallete.chatIncomingButtonIconColor;
    _overlayView.outgoingIconColor = [TGPresentation brandedIOS6Style] ? UIColorRGB(0x609bd5) : presentation.pallete.chatOutgoingButtonIconColor;
    _extensionLabel.textColor = (!_incoming && [TGPresentation brandedIOS6Style]) ? [UIColor whiteColor] : TGAccentColor();
    [self updateBrandedMediaButton];
}

- (void)willBecomeRecycled
{
}

- (void)setDiameter:(CGFloat)diameter {
    if (ABS(_diameter - diameter) > FLT_EPSILON) {
        _diameter = diameter;
        [_overlayView setRadius:diameter];
        
        _buttonView.highlightImage = highlightImageForDiameter(_diameter);
        
        CGRect frame = self.frame;
        CGRect buttonFrame = _buttonView.frame;
        buttonFrame.size.width = diameter;
        buttonFrame.size.height = diameter;
        buttonFrame.origin = CGPointMake(CGFloor(frame.size.width - buttonFrame.size.width) / 2.0f, CGFloor(frame.size.height - buttonFrame.size.height) / 2.0f);
        if (!CGRectEqualToRect(_buttonView.frame, buttonFrame))
        {
            _buttonView.frame = buttonFrame;
        }
        [self updateBrandedMediaButton];
    }
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    _extensionLabel.frame = CGRectMake(CGFloor((frame.size.width - _extensionLabel.bounds.size.width) / 2.0f), CGFloor((frame.size.height - _extensionLabel.bounds.size.height) / 2.0f), _extensionLabel.bounds.size.width, _extensionLabel.bounds.size.height);
    
    CGRect buttonFrame = _buttonView.frame;
    buttonFrame.origin = CGPointMake(CGFloor(frame.size.width - buttonFrame.size.width) / 2.0f, CGFloor(frame.size.height - buttonFrame.size.height) / 2.0f);
    if (!CGRectEqualToRect(_buttonView.frame, buttonFrame))
    {
        _buttonView.frame = buttonFrame;
    }
    [self updateBrandedMediaButton];
}

- (void)setIncoming:(bool)incoming
{
    _incoming = incoming;
    _extensionLabel.textColor = (!incoming && [TGPresentation brandedIOS6Style]) ? [UIColor whiteColor] : TGAccentColor();
    
    [_overlayView setOverlayStyle:incoming ? TGMessageImageViewOverlayStyleIncoming : TGMessageImageViewOverlayStyleOutgoing];
    [self updateMessagesMediaButton];
}

- (void)setFileName:(NSString *)fileName
{
    if (!TGStringCompare(_fileName, fileName))
    {
        _fileName = fileName;
        [self updateMessagesMediaButton];
        
        _extensionLabel.text = [fileName pathExtension];
        CGSize labelSize = [_extensionLabel sizeThatFits:CGSizeMake(65.0f, 1000.0f)];
        _extensionLabel.frame = CGRectMake(CGFloor((self.frame.size.width - labelSize.width) / 2.0f), CGFloor((self.frame.size.height - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
    }
}

- (void)setOverlayType:(int)overlayType
{
    [self setOverlayType:overlayType animated:false];
}

- (void)setOverlayType:(int)overlayType animated:(bool)animated
{
    if (_overlayType != overlayType)
    {
        _overlayType = overlayType;
        
        switch (_overlayType)
        {
            case TGMessageImageViewOverlayDownload:
            {
                if (_buttonView.superview == nil)
                {
                    [self addSubview:_buttonView];
                }
                
                _buttonView.alpha = 1.0f;
                _extensionLabel.alpha = 0.0f;
                
                [_overlayView setDownload];
                
                break;
            }
            case TGMessageImageViewOverlayPlay:
            {
                if (_buttonView.superview == nil)
                {
                    [self addSubview:_buttonView];
                }
                
                _buttonView.alpha = 1.0f;
                _extensionLabel.alpha = 0.0f;
                
                [_overlayView setPlay];
                
                break;
            }
            case TGMessageImageViewOverlayPlayMedia:
            {
                if (_buttonView.superview == nil)
                {
                    [self addSubview:_buttonView];
                }
                
                _buttonView.alpha = 1.0f;
                _extensionLabel.alpha = 0.0f;
                
                [_overlayView setPlayMedia];
                
                break;
            }
            case TGMessageImageViewOverlayPauseMedia:
            {
                if (_buttonView.superview == nil)
                {
                    [self addSubview:_buttonView];
                }
                
                _buttonView.alpha = 1.0f;
                _extensionLabel.alpha = 0.0f;
                
                [_overlayView setPauseMedia];
                
                break;
            }
            case TGMessageImageViewOverlayProgress:
            {
                if (_buttonView.superview == nil)
                {
                    [self addSubview:_buttonView];
                }
                
                _buttonView.alpha = 1.0f;
                _extensionLabel.alpha = 0.0f;
                
                [_overlayView setProgress:_progress animated:false];
                
                break;
            }
            case TGMessageImageViewOverlayNone:
            default:
            {
                if (_buttonView.superview != nil)
                {
                    if (animated)
                    {
                        [UIView animateWithDuration:0.2 animations:^
                         {
                             _buttonView.alpha = 0.0f;
                             _extensionLabel.alpha = 1.0f;
                         } completion:^(BOOL finished)
                         {
                             if (finished)
                             {
                                 [_buttonView removeFromSuperview];
                             }
                         }];
                    }
                    else
                    {
                        [_buttonView removeFromSuperview];
                        _extensionLabel.alpha = 1.0f;
                    }
                }
                
                break;
            }
        }
    }
    else if (_overlayType == TGMessageImageViewOverlayProgress)
    {
        [_overlayView setProgress:_progress animated:false];
    }
    [self updateBrandedMediaButton];
}

- (void)setProgress:(CGFloat)progress
{
    [self setProgress:progress animated:false];
}

- (void)setProgress:(CGFloat)progress animated:(bool)animated
{
    if (ABS(_progress - progress) > FLT_EPSILON)
    {
        _progress = progress;
        
        if (_overlayType == TGMessageImageViewOverlayProgress)
            [_overlayView setProgress:progress animated:animated];
        [self updateMessagesMediaButton];
    }
}

- (void)actionButtonPressed
{
    TGMessageImageViewActionType action = TGMessageImageViewActionDownload;
    
    switch (_overlayType)
    {
        case TGMessageImageViewOverlayDownload:
        {
            action = TGMessageImageViewActionDownload;
            break;
        }
        case TGMessageImageViewOverlayProgress:
        {
            action = TGMessageImageViewActionCancelDownload;
            break;
        }
        case TGMessageImageViewOverlayPlay:
        case TGMessageImageViewOverlayPlayMedia:
        case TGMessageImageViewOverlayPauseMedia:
        {
            action = TGMessageImageViewActionPlay;
            break;
        }
        default:
            break;
    }
    
    id<TGMessageImageViewDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(messageImageViewActionButtonPressed:withAction:)])
        [delegate messageImageViewActionButtonPressed:(TGMessageImageView *)self withAction:action];
}

@end
