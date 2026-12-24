#import "TGBusinessIntroEmptyListView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGBusinessInfo.h"
#import "TGPresentation.h"
#import "TGMessageImageView.h"
#import "TGAnimatedStickerView.h"

static const CGFloat TGBusinessIntroContentWidth = 220.0f;
static const CFAbsoluteTime TGBusinessIntroStickerSendInterval = 1.0;

@interface TGBusinessIntroEmptyListView ()
{
    TGBusinessIntro *_intro;

    UIView *_containerView;
    UIImageView *_backgroundImageView;
    UILabel *_titleLabel;
    UILabel *_textLabel;
    TGMessageImageView *_stickerImageView;
    TGAnimatedStickerView *_animatedStickerView;
    UIButton *_stickerButton;
    UIImageView *_footerBackgroundImageView;
    UILabel *_footerLabel;

    CFAbsoluteTime _stickerSendTimestamp;
}

@end

@implementation TGBusinessIntroEmptyListView

@synthesize presentation = _presentation;

- (UILabel *)makeLabelWithText:(NSString *)text font:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = _presentation.pallete.chatSystemTextColor;
    label.font = font;
    label.text = text;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    [_containerView addSubview:label];
    return label;
}

- (CGSize)stickerDisplaySizeForDocument:(TGDocumentMediaAttachment *)document maximumSide:(CGFloat)maximumSide
{
    CGSize dimensions = CGSizeZero;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeImageSize class]])
            dimensions = ((TGDocumentAttributeImageSize *)attribute).size;
        else if ([attribute isKindOfClass:[TGDocumentAttributeVideo class]])
            dimensions = ((TGDocumentAttributeVideo *)attribute).size;
    }
    if (dimensions.width < 1.0f || dimensions.height < 1.0f)
        return CGSizeMake(maximumSide, maximumSide);
    CGFloat scale = MIN(maximumSide / dimensions.width, maximumSide / dimensions.height);
    return CGSizeMake(CGFloor(dimensions.width * scale), CGFloor(dimensions.height * scale));
}

- (NSString *)stickerImageUriForDocument:(TGDocumentMediaAttachment *)document size:(CGSize)size
{
    NSMutableString *imageUri = [[NSMutableString alloc] initWithString:@"sticker://?"];
    if (document.documentId != 0)
    {
        [imageUri appendFormat:@"&documentId=%" PRId64, document.documentId];
        TGMediaOriginInfo *originInfo = document.originInfo ?: [TGMediaOriginInfo mediaOriginInfoForDocumentAttachment:document];
        if (originInfo != nil)
            [imageUri appendFormat:@"&origin_info=%@", [originInfo stringRepresentation]];
    }
    else
        [imageUri appendFormat:@"&localDocumentId=%" PRId64, document.localDocumentId];
    [imageUri appendFormat:@"&accessHash=%" PRId64, document.accessHash];
    [imageUri appendFormat:@"&datacenterId=%d", (int)document.datacenterId];
    [imageUri appendFormat:@"&fileName=%@", [TGStringUtils stringByEscapingForURL:document.fileName]];
    [imageUri appendFormat:@"&size=%d", (int)document.size];
    [imageUri appendFormat:@"&width=%d&height=%d", (int)size.width, (int)size.height];
    [imageUri appendFormat:@"&mime-type=%@", [TGStringUtils stringByEscapingForURL:document.mimeType]];
    return imageUri;
}

- (instancetype)initWithFrame:(CGRect)__unused frame presentation:(TGPresentation *)presentation intro:(TGBusinessIntro *)intro userName:(NSString *)userName
{
    bool compact = TGScreenSize().width <= 320.0f;
    CGFloat inset = compact ? 8.0f : 15.0f;
    CGFloat width = TGBusinessIntroContentWidth + inset * 2.0f;

    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, width, 0.0f) presentation:presentation];
    if (self != nil)
    {
        _presentation = presentation;
        _intro = intro;

        _containerView = [[UIView alloc] init];
        [self addSubview:_containerView];

        _backgroundImageView = [[UIImageView alloc] initWithImage:presentation.images.chatPlaceholderBackground];
        [_containerView addSubview:_backgroundImageView];

        TGDocumentMediaAttachment *sticker = intro.sticker;

        _titleLabel = [self makeLabelWithText:intro.title.length != 0 ? intro.title : TGLocalized(@"Conversation.EmptyPlaceholder") font:TGSemiboldSystemFontOfSize(15.0f)];
        CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(TGBusinessIntroContentWidth, CGFLOAT_MAX)];
        titleSize = CGSizeMake(MIN(TGBusinessIntroContentWidth, CGCeil(titleSize.width)), CGCeil(titleSize.height));
        _titleLabel.frame = CGRectMake(CGFloor((width - titleSize.width) / 2.0f), inset, titleSize.width, titleSize.height);
        CGFloat currentY = CGRectGetMaxY(_titleLabel.frame);

        NSString *text = intro.text;
        if (text.length == 0 && sticker != nil)
            text = TGLocalized(@"Conversation.GreetingText");
        if (text.length != 0)
        {
            _textLabel = [self makeLabelWithText:text font:TGSystemFontOfSize(13.0f)];
            CGSize textSize = [_textLabel sizeThatFits:CGSizeMake(TGBusinessIntroContentWidth, CGFLOAT_MAX)];
            textSize = CGSizeMake(MIN(TGBusinessIntroContentWidth, CGCeil(textSize.width)), CGCeil(textSize.height));
            _textLabel.frame = CGRectMake(CGFloor((width - textSize.width) / 2.0f), currentY + 5.0f, textSize.width, textSize.height);
            currentY = CGRectGetMaxY(_textLabel.frame);
        }

        if (sticker != nil)
        {
            CGSize stickerSize = [self stickerDisplaySizeForDocument:sticker maximumSide:compact ? 106.0f : 160.0f];
            CGRect stickerFrame = CGRectMake(CGFloor((width - stickerSize.width) / 2.0f), currentY + 5.0f, stickerSize.width, stickerSize.height);
            if ([TGAnimatedStickerView isAnimatedStickerDocument:sticker])
            {
                _animatedStickerView = [[TGAnimatedStickerView alloc] initWithFrame:stickerFrame];
                [_containerView addSubview:_animatedStickerView];
                [_animatedStickerView setDocument:sticker placeholderUri:[TGAnimatedStickerView placeholderUriForDocument:sticker size:stickerSize]];
            }
            else
            {
                _stickerImageView = [[TGMessageImageView alloc] initWithFrame:stickerFrame];
                _stickerImageView.expectExtendedEdges = true;
                _stickerImageView.userInteractionEnabled = false;
                [_containerView addSubview:_stickerImageView];
                [_stickerImageView loadUri:[self stickerImageUriForDocument:sticker size:stickerSize] withOptions:@{}];
            }

            _stickerButton = [[UIButton alloc] initWithFrame:stickerFrame];
            _stickerButton.exclusiveTouch = true;
            _stickerButton.accessibilityLabel = TGLocalized(@"Message.Sticker");
            [_stickerButton addTarget:self action:@selector(stickerButtonPressed) forControlEvents:UIControlEventTouchUpInside];
            [_containerView addSubview:_stickerButton];
            currentY = CGRectGetMaxY(stickerFrame);
        }

        CGFloat panelHeight = currentY + inset;
        _backgroundImageView.frame = CGRectMake(0.0f, 0.0f, width, panelHeight);
        CGFloat totalHeight = panelHeight;

        if (userName.length != 0)
        {
            _footerBackgroundImageView = [[UIImageView alloc] initWithImage:presentation.images.chatPlaceholderBackground];
            [_containerView addSubview:_footerBackgroundImageView];

            _footerLabel = [self makeLabelWithText:[[NSString alloc] initWithFormat:TGLocalized(@"Conversation.BusinessIntroFooter"), userName] font:TGSystemFontOfSize(13.0f)];
            CGSize footerSize = [_footerLabel sizeThatFits:CGSizeMake(width - 24.0f, CGFLOAT_MAX)];
            footerSize = CGSizeMake(MIN(width - 24.0f, CGCeil(footerSize.width)), CGCeil(footerSize.height));
            CGRect footerFrame = CGRectMake(CGFloor((width - footerSize.width - 24.0f) / 2.0f), panelHeight + 10.0f, footerSize.width + 24.0f, MAX(30.0f, footerSize.height + 12.0f));
            _footerBackgroundImageView.frame = footerFrame;
            _footerLabel.frame = CGRectMake(footerFrame.origin.x + 12.0f, footerFrame.origin.y + CGFloor((footerFrame.size.height - footerSize.height) / 2.0f), footerSize.width, footerSize.height);
            totalHeight = CGRectGetMaxY(footerFrame);
        }

        self.frame = CGRectMake(0.0f, 0.0f, width, totalHeight);
        _containerView.frame = self.bounds;
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    if (_presentation != presentation)
    {
        _presentation = presentation;

        _backgroundImageView.image = presentation.images.chatPlaceholderBackground;
        _footerBackgroundImageView.image = presentation.images.chatPlaceholderBackground;
        _titleLabel.textColor = presentation.pallete.chatSystemTextColor;
        _textLabel.textColor = presentation.pallete.chatSystemTextColor;
        _footerLabel.textColor = presentation.pallete.chatSystemTextColor;
    }
}

- (void)stickerButtonPressed
{
    CFAbsoluteTime currentTime = CFAbsoluteTimeGetCurrent();
    if (currentTime - _stickerSendTimestamp < TGBusinessIntroStickerSendInterval)
        return;
    _stickerSendTimestamp = currentTime;

    if (_stickerPressed && _intro.sticker != nil)
        _stickerPressed(_intro.sticker);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (_stickerButton == nil || _containerView.alpha < FLT_EPSILON)
        return nil;
    if (CGRectContainsPoint(_stickerButton.frame, [self convertPoint:point toView:_containerView]))
        return [super hitTest:point withEvent:event];
    return nil;
}

- (void)adjustLayoutForSize:(CGSize)size contentInsets:(UIEdgeInsets)contentInsets duration:(NSTimeInterval)duration curve:(int)curve
{
    [super adjustLayoutForSize:size contentInsets:contentInsets duration:duration curve:curve];

    CGRect frame = CGRectMake(CGFloor((size.width - self.frame.size.width) / 2.0f), contentInsets.top + CGFloor((size.height - self.frame.size.height - contentInsets.top - contentInsets.bottom) / 2.0f), self.frame.size.width, self.frame.size.height);
    CGFloat alpha = size.height - contentInsets.top - contentInsets.bottom < self.frame.size.height + 10.0f ? 0.0f : 1.0f;

    if (duration > DBL_EPSILON)
    {
        [UIView animateWithDuration:duration delay:0 options:curve << 16 animations:^
        {
            self.frame = frame;
            _containerView.alpha = alpha;
        } completion:nil];
    }
    else
    {
        self.frame = frame;
        _containerView.alpha = alpha;
    }
}

@end
