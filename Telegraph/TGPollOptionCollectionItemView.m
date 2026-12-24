#import "TGPollOptionCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/HPTextViewInternal.h"

#import "TGPresentation.h"
#import "TGSharedFileSignals.h"
#import "TGSharedMediaUtils.h"

static const CGFloat TGPollOptionHorizontalInset = 11.0f;
static const CGFloat TGPollOptionAccessoryWidth = 30.0f;
static const CGFloat TGPollOptionMediaWidth = 36.0f;
static const CGFloat TGPollOptionVerticalInset = 4.0f;
static const CGFloat TGPollOptionMinimumHeight = 44.0f;
static const CGFloat TGPollOptionMediaSide = 28.0f;
static const CGFloat TGPollOptionMaximumTextHeight = 10000.0f;
static const CGFloat TGPollOptionCaptionHeight = 16.0f;

static UIImage *TGPollOptionRadioImage(UIColor *color, bool selected)
{
    CGFloat side = 22.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect rect = CGRectMake(1.0f, 1.0f, side - 2.0f, side - 2.0f);
    if (selected)
    {
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillEllipseInRect(context, rect);
        CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextSetLineWidth(context, 2.0f);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, 6.5f, 11.5f);
        CGContextAddLineToPoint(context, 9.5f, 14.5f);
        CGContextAddLineToPoint(context, 15.5f, 8.0f);
        CGContextStrokePath(context);
    }
    else
    {
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, 1.5f);
        CGContextStrokeEllipseInRect(context, CGRectInset(rect, 0.75f, 0.75f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGPollOptionDeleteImage(UIColor *color)
{
    CGFloat side = 22.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(2.0f, 2.0f, side - 4.0f, side - 4.0f));
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 2.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextMoveToPoint(context, 7.5f, 7.5f);
    CGContextAddLineToPoint(context, side - 7.5f, side - 7.5f);
    CGContextMoveToPoint(context, side - 7.5f, 7.5f);
    CGContextAddLineToPoint(context, 7.5f, side - 7.5f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGPollOptionEmojiImage(UIColor *color)
{
    CGFloat side = 22.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextStrokeEllipseInRect(context, CGRectMake(1.75f, 1.75f, side - 3.5f, side - 3.5f));
    CGContextFillEllipseInRect(context, CGRectMake(7.0f, 7.5f, 2.2f, 2.8f));
    CGContextFillEllipseInRect(context, CGRectMake(12.8f, 7.5f, 2.2f, 2.8f));
    CGContextBeginPath(context);
    CGContextAddArc(context, side / 2.0f, 11.5f, 4.5f, (CGFloat)(M_PI * 0.15), (CGFloat)(M_PI * 0.85), 0);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGPollOptionAttachImage(UIColor *color, bool filled)
{
    CGFloat side = TGPollOptionMediaSide;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect frame = CGRectMake(3.75f, 5.75f, side - 7.5f, side - 11.5f);
    CGFloat radius = 3.0f;
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, CGRectGetMinX(frame) + radius, CGRectGetMinY(frame));
    CGContextAddArcToPoint(context, CGRectGetMaxX(frame), CGRectGetMinY(frame), CGRectGetMaxX(frame), CGRectGetMaxY(frame), radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(frame), CGRectGetMaxY(frame), CGRectGetMinX(frame), CGRectGetMaxY(frame), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(frame), CGRectGetMaxY(frame), CGRectGetMinX(frame), CGRectGetMinY(frame), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(frame), CGRectGetMinY(frame), CGRectGetMaxX(frame), CGRectGetMinY(frame), radius);
    CGContextClosePath(context);
    if (filled)
    {
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillPath(context);
        color = [UIColor whiteColor];
    }
    else
    {
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, 1.5f);
        CGContextStrokePath(context);
    }
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextFillEllipseInRect(context, CGRectMake(8.0f, 9.0f, 3.5f, 3.5f));
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 7.0f, CGRectGetMaxY(frame) - 3.0f);
    CGContextAddLineToPoint(context, 12.0f, 15.0f);
    CGContextAddLineToPoint(context, 15.0f, 18.0f);
    CGContextAddLineToPoint(context, 18.0f, 13.5f);
    CGContextAddLineToPoint(context, 21.0f, CGRectGetMaxY(frame) - 3.0f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGPollOptionFileImage(UIColor *color, NSString *extension)
{
    CGFloat side = TGPollOptionMediaSide;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect frame = CGRectMake(0.0f, 0.0f, side, side);
    CGFloat radius = 6.0f;
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, CGRectGetMinX(frame) + radius, CGRectGetMinY(frame));
    CGContextAddArcToPoint(context, CGRectGetMaxX(frame), CGRectGetMinY(frame), CGRectGetMaxX(frame), CGRectGetMaxY(frame), radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(frame), CGRectGetMaxY(frame), CGRectGetMinX(frame), CGRectGetMaxY(frame), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(frame), CGRectGetMaxY(frame), CGRectGetMinX(frame), CGRectGetMinY(frame), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(frame), CGRectGetMinY(frame), CGRectGetMaxX(frame), CGRectGetMinY(frame), radius);
    CGContextClosePath(context);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillPath(context);
    NSString *label = extension.length > 4 ? [extension substringToIndex:4] : extension;
    if (label.length != 0)
    {
        UIFont *font = TGBoldSystemFontOfSize(label.length > 3 ? 8.0f : 10.0f);
        CGSize labelSize = [label sizeWithFont:font];
        [[UIColor whiteColor] set];
        [label drawAtPoint:CGPointMake(CGFloor((side - labelSize.width) / 2.0f), CGFloor((side - labelSize.height) / 2.0f)) withFont:font];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGPollOptionProgressView : UIView

@property (nonatomic) CGFloat progress;

@end

@implementation TGPollOptionProgressView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
    }
    return self;
}

- (void)setProgress:(CGFloat)progress
{
    _progress = MAX(0.0f, MIN(1.0f, progress));
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect bounds = self.bounds;
    CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0.0f alpha:0.45f].CGColor);
    CGContextFillRect(context, bounds);
    CGFloat radius = MIN(bounds.size.width, bounds.size.height) / 2.0f - 6.0f;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 2.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextBeginPath(context);
    CGContextAddArc(context, center.x, center.y, radius, (CGFloat)(-M_PI_2), (CGFloat)(-M_PI_2 + 2.0 * M_PI * MAX(0.04f, _progress)), 0);
    CGContextStrokePath(context);
}

@end

@interface TGPollOptionCollectionItemView () <HPGrowingTextViewDelegate>
{
    HPGrowingTextView *_textView;
    UILabel *_placeholderLabel;
    UIButton *_correctButton;
    UIButton *_deleteButton;
    UIButton *_emojiButton;
    UIButton *_attachButton;
    TGImageView *_mediaImageView;
    TGPollOptionProgressView *_progressView;
    UILabel *_captionLabel;
    TGDocumentMediaAttachment *_mediaDocument;

    bool _quiz;
    bool _correct;
    bool _canDelete;
    bool _allowsMedia;
    bool _allowsCustomEmoji;
    bool _hasMedia;
    bool _applyingContent;
    CGFloat _layoutTextWidth;
    NSAttributedString *_acceptedAttributedText;
    NSString *_acceptedRawText;
    NSString *_acceptedText;
    UILabel *_countLabel;
}

@end

@implementation TGPollOptionCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _acceptedText = @"";

        _textView = [[HPGrowingTextView alloc] initWithKeyCommandController:nil];
        _textView.frame = CGRectMake(0.0f, TGPollOptionVerticalInset, 100.0f, TGPollOptionMinimumHeight - TGPollOptionVerticalInset * 2.0f);
        _textView.backgroundColor = [UIColor clearColor];
        _textView.font = [TGPollOptionCollectionItemView font];
        _textView.maxHeight = TGPollOptionMaximumTextHeight;
        _textView.animateHeightChange = false;
        _textView.disableFormatting = true;
        _textView.internalTextView.backgroundColor = [UIColor clearColor];
        _textView.internalTextView.scrollEnabled = false;
        _textView.internalTextView.enableFirstResponder = true;
        _textView.delegate = self;
        [self.contentView addSubview:_textView];

        _placeholderLabel = [[UILabel alloc] init];
        _placeholderLabel.backgroundColor = [UIColor clearColor];
        _placeholderLabel.font = [TGPollOptionCollectionItemView font];
        _placeholderLabel.textColor = UIColorRGB(0xc7c7cd);
        _placeholderLabel.userInteractionEnabled = false;
        [self.contentView addSubview:_placeholderLabel];

        _countLabel = [[UILabel alloc] init];
        _countLabel.backgroundColor = [UIColor clearColor];
        _countLabel.font = TGSystemFontOfSize(11.0f);
        _countLabel.textColor = UIColorRGB(0xc7c7cd);
        _countLabel.textAlignment = NSTextAlignmentRight;
        _countLabel.userInteractionEnabled = false;
        _countLabel.hidden = true;
        [self.contentView addSubview:_countLabel];

        _correctButton = [self accessoryButtonWithAction:@selector(correctButtonPressed)];
        _deleteButton = [self accessoryButtonWithAction:@selector(deleteButtonPressed)];
        _emojiButton = [self accessoryButtonWithAction:@selector(emojiButtonPressed)];
        _attachButton = [self accessoryButtonWithAction:@selector(attachButtonPressed)];

        _captionLabel = [[UILabel alloc] init];
        _captionLabel.backgroundColor = [UIColor clearColor];
        _captionLabel.font = TGSystemFontOfSize(11.0f);
        _captionLabel.textColor = UIColorRGB(0xc7c7cd);
        _captionLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        _captionLabel.userInteractionEnabled = false;
        _captionLabel.hidden = true;
        [self.contentView addSubview:_captionLabel];

        _mediaImageView = [[TGImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGPollOptionMediaSide, TGPollOptionMediaSide)];
        _mediaImageView.contentMode = UIViewContentModeScaleAspectFill;
        _mediaImageView.clipsToBounds = true;
        _mediaImageView.layer.cornerRadius = 6.0f;
        _mediaImageView.userInteractionEnabled = false;
        _mediaImageView.hidden = true;
        [self.contentView addSubview:_mediaImageView];

        _progressView = [[TGPollOptionProgressView alloc] initWithFrame:_mediaImageView.bounds];
        _progressView.hidden = true;
        [_mediaImageView addSubview:_progressView];
    }
    return self;
}

- (UIButton *)accessoryButtonWithAction:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(0.0f, 0.0f, 44.0f, 44.0f);
    button.hidden = true;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:button];
    return button;
}

+ (UIFont *)font
{
    return TGSystemFontOfSize(16.0f);
}

+ (CGFloat)textHorizontalPadding
{
    return iosMajorVersion() < 7 ? 8.0f : 5.0f;
}

+ (CGFloat)textWidthForWidth:(CGFloat)width safeAreaInset:(UIEdgeInsets)safeAreaInset quiz:(bool)quiz canDelete:(bool)canDelete allowsMedia:(bool)allowsMedia allowsCustomEmoji:(bool)allowsCustomEmoji
{
    CGFloat left = TGPollOptionHorizontalInset + safeAreaInset.left + (quiz ? TGPollOptionAccessoryWidth : 0.0f);
    CGFloat right = TGPollOptionHorizontalInset + safeAreaInset.right + (canDelete ? TGPollOptionAccessoryWidth : 0.0f) + (allowsMedia ? TGPollOptionMediaWidth : 0.0f) + (allowsCustomEmoji ? TGPollOptionAccessoryWidth : 0.0f);
    return MAX(1.0f, width - left - right);
}

+ (CGFloat)estimatedTextHeightForText:(NSString *)text width:(CGFloat)width
{
    CGFloat textWidth = MAX(1.0f, width - [self textHorizontalPadding] * 2.0f);
    return CGCeil([text.length == 0 ? @" " : text sizeWithFont:[self font] constrainedToSize:CGSizeMake(textWidth, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping].height) + 16.0f;
}

+ (CGFloat)heightForTextHeight:(CGFloat)textHeight hasCaption:(bool)hasCaption
{
    return MAX(TGPollOptionMinimumHeight, CGCeil(textHeight) + TGPollOptionVerticalInset * 2.0f) + (hasCaption ? TGPollOptionCaptionHeight : 0.0f);
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    _textView.textColor = presentation.pallete.collectionMenuTextColor;
    _textView.accentColor = presentation.pallete.collectionMenuAccentColor;
    _textView.internalTextView.keyboardAppearance = presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _placeholderLabel.textColor = presentation.pallete.collectionMenuPlaceholderColor;
    _captionLabel.textColor = presentation.pallete.collectionMenuPlaceholderColor;
    [self updateImages];
}

- (UIColor *)accentColor
{
    return self.presentation.pallete.collectionMenuAccentColor ?: UIColorRGB(0x007aff);
}

- (UIColor *)secondaryColor
{
    return self.presentation.pallete.collectionMenuPlaceholderColor ?: UIColorRGB(0xc7c7cd);
}

- (void)updateImages
{
    UIColor *checkColor = self.presentation.pallete.collectionMenuCheckColor ?: [self accentColor];
    [_correctButton setImage:TGPollOptionRadioImage(_correct ? checkColor : [self secondaryColor], _correct) forState:UIControlStateNormal];
    [_deleteButton setImage:TGPollOptionDeleteImage([self secondaryColor]) forState:UIControlStateNormal];
    [_emojiButton setImage:TGPollOptionEmojiImage([self secondaryColor]) forState:UIControlStateNormal];
    [self updateAttachImage];
}

- (void)updateAttachImage
{
    bool showsPreview = _hasMedia && (_mediaImageView.image != nil || _mediaDocument != nil);
    [_attachButton setImage:showsPreview ? nil : TGPollOptionAttachImage(_hasMedia ? [self accentColor] : [self secondaryColor], _hasMedia) forState:UIControlStateNormal];
}

- (void)setMaxLength:(NSUInteger)maxLength
{
    _maxLength = maxLength;
    [self updateRemainingCount];
}

- (void)setPlaceholder:(NSString *)placeholder
{
    _placeholder = placeholder;
    _placeholderLabel.text = placeholder;
    [_placeholderLabel sizeToFit];
    [self setNeedsLayout];
}

- (void)setAllowsFormatting:(bool)allowsFormatting
{
    _allowsFormatting = allowsFormatting;
    _textView.disableFormatting = !allowsFormatting;
}

- (void)setReturnKeyType:(UIReturnKeyType)returnKeyType
{
    _textView.internalTextView.returnKeyType = returnKeyType;
}

- (void)setQuiz:(bool)quiz correct:(bool)correct canDelete:(bool)canDelete allowsMedia:(bool)allowsMedia allowsCustomEmoji:(bool)allowsCustomEmoji
{
    bool imagesChanged = _correct != correct || [_correctButton imageForState:UIControlStateNormal] == nil;
    _quiz = quiz;
    _correct = correct;
    _canDelete = canDelete;
    _allowsMedia = allowsMedia;
    _allowsCustomEmoji = allowsCustomEmoji;
    _correctButton.hidden = !quiz;
    _deleteButton.hidden = !canDelete;
    _emojiButton.hidden = !allowsCustomEmoji;
    _attachButton.hidden = !allowsMedia;
    if (imagesChanged)
        [self updateImages];
    [self setNeedsLayout];
}

- (void)setHasMedia:(bool)hasMedia previewImage:(UIImage *)previewImage document:(TGDocumentMediaAttachment *)document fileName:(NSString *)fileName uploading:(bool)uploading progress:(CGFloat)progress
{
    _hasMedia = hasMedia;
    bool usesDocumentThumbnail = hasMedia && previewImage == nil && document != nil && (document.thumbnailInfo != nil || [document isSticker]);
    if (!usesDocumentThumbnail)
    {
        if (_mediaDocument != nil)
            [_mediaImageView reset];
        _mediaDocument = nil;
        UIImage *image = previewImage;
        if (hasMedia && image == nil && fileName.length != 0)
            image = TGPollOptionFileImage([self accentColor], [[fileName pathExtension] uppercaseString]);
        _mediaImageView.image = hasMedia ? image : nil;
    }
    else if (_mediaDocument != document)
    {
        _mediaDocument = document;
        CGFloat scale = [UIScreen mainScreen].scale;
        [_mediaImageView setSignal:[TGSharedFileSignals squareFileThumbnail:document ofSize:CGSizeMake(TGPollOptionMediaSide * scale, TGPollOptionMediaSide * scale) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil]];
    }
    bool showsImage = usesDocumentThumbnail || _mediaImageView.image != nil;
    _mediaImageView.hidden = !_allowsMedia || !hasMedia || (!showsImage && !uploading);
    _mediaImageView.backgroundColor = showsImage ? [UIColor clearColor] : [self secondaryColor];
    _progressView.hidden = !uploading;
    _progressView.progress = progress;
    _captionLabel.text = hasMedia ? fileName : nil;
    _captionLabel.hidden = !hasMedia || fileName.length == 0;
    [self updateAttachImage];
    [self setNeedsLayout];
}

- (void)applyAttributedText:(NSAttributedString *)attributedText text:(NSString *)text
{
    _applyingContent = true;
    if (iosMajorVersion() >= 6 && attributedText != nil)
        [_textView setAttributedText:attributedText keepFormatting:true animated:false];
    else
        [_textView setText:text ?: @"" animated:false];
    _applyingContent = false;
    _placeholderLabel.hidden = _textView.internalTextView.hasText;
}

- (void)setAttributedText:(NSAttributedString *)attributedText text:(NSString *)text
{
    _acceptedAttributedText = attributedText;
    _acceptedText = text ?: @"";
    [self applyAttributedText:attributedText text:text];
    _acceptedRawText = [_textView.text copy] ?: @"";
    [self updateRemainingCount];
    _layoutTextWidth = 0.0f;
    [self setNeedsLayout];
}

- (void)insertCustomEmojiWithDocumentId:(int64_t)documentId alt:(NSString *)alt image:(UIImage *)image
{
    [_textView insertCustomEmojiWithDocumentId:documentId alt:alt image:image];
}

- (NSAttributedString *)attributedTextWithoutNewLines:(NSAttributedString *)attributedText
{
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithAttributedString:attributedText];
    NSCharacterSet *newlines = [NSCharacterSet newlineCharacterSet];
    NSRange searchRange = NSMakeRange(0, result.length);
    while (searchRange.length != 0)
    {
        NSRange range = [result.string rangeOfCharacterFromSet:newlines options:0 range:searchRange];
        if (range.location == NSNotFound)
            break;
        [result replaceCharactersInRange:range withString:@" "];
        searchRange = NSMakeRange(range.location + 1, result.length - range.location - 1);
    }
    return result;
}

- (bool)truncateInsertionExceedingLimitBy:(NSUInteger)overflow
{
    NSString *previous = _acceptedRawText ?: @"";
    NSString *current = _textView.text ?: @"";
    NSUInteger prefix = 0;
    NSUInteger limit = MIN(previous.length, current.length);
    while (prefix < limit && [previous characterAtIndex:prefix] == [current characterAtIndex:prefix])
        prefix++;
    NSUInteger suffix = 0;
    while (suffix < limit - prefix && [previous characterAtIndex:previous.length - suffix - 1] == [current characterAtIndex:current.length - suffix - 1])
        suffix++;
    NSUInteger insertionEnd = current.length - suffix;
    if (insertionEnd <= prefix || insertionEnd - prefix <= overflow)
        return false;

    NSUInteger cut = insertionEnd - overflow;
    NSRange sequence = [current rangeOfComposedCharacterSequenceAtIndex:cut];
    if (sequence.location < cut)
        cut = sequence.location;
    if (cut <= prefix)
        return false;

    NSRange removedRange = NSMakeRange(cut, insertionEnd - cut);
    NSAttributedString *attributedText = _textView.attributedText;
    if (iosMajorVersion() >= 6 && attributedText != nil)
    {
        NSMutableAttributedString *truncated = [[NSMutableAttributedString alloc] initWithAttributedString:attributedText];
        [truncated deleteCharactersInRange:removedRange];
        [self applyAttributedText:truncated text:nil];
    }
    else
        [self applyAttributedText:nil text:[current stringByReplacingCharactersInRange:removedRange withString:@""]];
    [_textView selectRange:NSMakeRange(cut, 0) force:true];
    return true;
}

- (void)updateRemainingCount
{
    NSInteger remaining = (NSInteger)_maxLength - (NSInteger)_acceptedText.length;
    bool visible = _maxLength != 0 && remaining <= (NSInteger)(_maxLength * 3 / 10);
    _countLabel.hidden = !visible;
    if (visible)
    {
        _countLabel.text = [[NSString alloc] initWithFormat:@"%d", (int)remaining];
        _countLabel.textColor = remaining <= 0 ? (self.presentation.pallete.collectionMenuDestructiveColor ?: UIColorRGB(0xff3b30)) : [self secondaryColor];
        [self setNeedsLayout];
    }
}

- (void)growingTextViewDidChange:(HPGrowingTextView *)growingTextView afterSetText:(bool)__unused afterSetText afterPastingText:(bool)__unused afterPastingText
{
    _placeholderLabel.hidden = growingTextView.internalTextView.hasText;
    if (_applyingContent)
        return;

    if (_disallowNewLines && [growingTextView.text rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound)
    {
        NSAttributedString *attributedText = growingTextView.attributedText;
        if (iosMajorVersion() >= 6 && attributedText != nil)
            [self applyAttributedText:[self attributedTextWithoutNewLines:attributedText] text:nil];
        else
            [self applyAttributedText:nil text:[[growingTextView.text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "]];
    }

    NSArray *entities = nil;
    NSString *text = [growingTextView textWithEntities:&entities];
    if (_maxLength != 0 && text.length > _maxLength)
    {
        if ([self truncateInsertionExceedingLimitBy:text.length - _maxLength])
            text = [growingTextView textWithEntities:&entities];
        if (text.length > _maxLength)
        {
            [self applyAttributedText:_acceptedAttributedText text:_acceptedRawText];
            [self updateRemainingCount];
            return;
        }
    }

    _acceptedAttributedText = iosMajorVersion() >= 6 ? [growingTextView.attributedText copy] : nil;
    _acceptedRawText = [growingTextView.text copy] ?: @"";
    _acceptedText = text ?: @"";
    [self updateRemainingCount];
    if (_contentChanged)
        _contentChanged(_acceptedAttributedText, _acceptedText, entities);
}

- (void)growingTextView:(HPGrowingTextView *)growingTextView willChangeHeight:(CGFloat)height duration:(NSTimeInterval)__unused duration animationCurve:(int)__unused animationCurve
{
    if (_textHeightChanged)
        _textHeightChanged(height, growingTextView.frame.size.width);
}

- (BOOL)growingTextViewShouldReturn:(HPGrowingTextView *)__unused growingTextView
{
    if (!_disallowNewLines)
        return true;
    if (_returned)
        _returned();
    return false;
}

- (void)correctButtonPressed
{
    if (_correctPressed)
        _correctPressed();
}

- (void)deleteButtonPressed
{
    if (_deletePressed)
        _deletePressed();
}

- (void)emojiButtonPressed
{
    if (_emojiPressed)
        _emojiPressed();
}

- (void)attachButtonPressed
{
    if (_attachPressed)
        _attachPressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    UIEdgeInsets safeAreaInset = self.safeAreaInset;
    CGFloat lineCenter = TGPollOptionMinimumHeight / 2.0f;
    CGFloat buttonY = CGFloor(lineCenter - 22.0f);

    _correctButton.frame = CGRectMake(safeAreaInset.left + 1.0f, buttonY, 44.0f, 44.0f);
    CGFloat right = bounds.size.width - safeAreaInset.right - 1.0f;
    if (_canDelete)
    {
        _deleteButton.frame = CGRectMake(right - 44.0f, buttonY, 44.0f, 44.0f);
        right -= TGPollOptionAccessoryWidth;
    }
    if (_allowsMedia)
    {
        _attachButton.frame = CGRectMake(right - 44.0f, buttonY, 44.0f, 44.0f);
        _mediaImageView.frame = CGRectMake(CGFloor(CGRectGetMidX(_attachButton.frame) - TGPollOptionMediaSide / 2.0f), CGFloor(lineCenter - TGPollOptionMediaSide / 2.0f), TGPollOptionMediaSide, TGPollOptionMediaSide);
        _progressView.frame = _mediaImageView.bounds;
        right -= TGPollOptionMediaWidth;
    }
    if (_allowsCustomEmoji)
        _emojiButton.frame = CGRectMake(right - 44.0f, buttonY, 44.0f, 44.0f);

    CGFloat textWidth = [TGPollOptionCollectionItemView textWidthForWidth:bounds.size.width safeAreaInset:safeAreaInset quiz:_quiz canDelete:_canDelete allowsMedia:_allowsMedia allowsCustomEmoji:_allowsCustomEmoji];
    CGFloat textX = TGPollOptionHorizontalInset + safeAreaInset.left + (_quiz ? TGPollOptionAccessoryWidth : 0.0f);
    CGRect textFrame = CGRectMake(textX, TGPollOptionVerticalInset, textWidth, _textView.frame.size.height);
    if (!CGRectEqualToRect(_textView.frame, textFrame))
        _textView.frame = textFrame;
    if (ABS(_layoutTextWidth - textWidth) > 0.5f)
    {
        _layoutTextWidth = textWidth;
        [_textView refreshHeight:false];
        [_textView notifyHeight];
    }

    if (!_captionLabel.hidden)
        _captionLabel.frame = CGRectMake(textX + [TGPollOptionCollectionItemView textHorizontalPadding], bounds.size.height - TGPollOptionCaptionHeight - 2.0f, MAX(0.0f, textWidth - 44.0f - [TGPollOptionCollectionItemView textHorizontalPadding]), TGPollOptionCaptionHeight);
    _countLabel.frame = CGRectMake(textX + textWidth - 40.0f - [TGPollOptionCollectionItemView textHorizontalPadding], bounds.size.height - 14.0f, 40.0f, 13.0f);

    CGSize placeholderSize = _placeholderLabel.bounds.size;
    CGFloat placeholderX = textX + [TGPollOptionCollectionItemView textHorizontalPadding];
    _placeholderLabel.frame = CGRectMake(placeholderX, CGFloor(lineCenter - placeholderSize.height / 2.0f), MIN(placeholderSize.width, MAX(0.0f, textWidth - [TGPollOptionCollectionItemView textHorizontalPadding] * 2.0f)), placeholderSize.height);
}

- (BOOL)becomeFirstResponder
{
    return [_textView becomeFirstResponder];
}

@end
