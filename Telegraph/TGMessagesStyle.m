#import "TGMessagesStyle.h"
#import "TGOnegramSettings.h"

#import <objc/message.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGReusableLabel.h"
#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMessagesPresentationPallete.h"

static const CGFloat TGMessagesStylePadMasterWidth = 320.0f;

@implementation TGMessagesStyle

+ (CGFloat)bubbleTailWidth
{
    if ([TGPresentation glossyMessagesStyle])
        return 7.0f;
    return 6.0f;
}

+ (CGFloat)minimumBubbleHeight
{
    if ([TGPresentation glossyMessagesStyle])
        return 32.0f;
    return 35.0f;
}

+ (CGFloat)minimumBubbleWidth
{
    if ([TGPresentation glossyMessagesStyle])
        return 43.0f;
    return 48.0f;
}

+ (UIEdgeInsets)bubbleTextInsetsOutgoing:(bool)outgoing
{
    if ([TGPresentation glossyMessagesStyle])
        return UIEdgeInsetsMake(8.0f, outgoing ? 12.0f : 19.0f, 12.0f, outgoing ? 19.0f : 12.0f);
    return UIEdgeInsetsMake(11.0f, outgoing ? 12.0f : 18.0f, 12.0f, outgoing ? 18.0f : 12.0f);
}

+ (CGFloat)maximumBubbleWidthForContainerWidth:(CGFloat)containerWidth
{
    UIEdgeInsets fieldInsets = [self inputFieldInsets];
    if ([TGPresentation glossyMessagesStyle])
    {
        if (!TGIsPad())
        {
            CGSize screenSize = [UIScreen mainScreen].bounds.size;
            containerWidth = MIN(containerWidth, MIN(screenSize.width, screenSize.height));
        }
        return CGFloor(containerWidth - fieldInsets.left - fieldInsets.right);
    }
    return CGFloor(MIN((containerWidth - 32.0f) * 0.85f, containerWidth - fieldInsets.left - fieldInsets.right + 14.0f));
}

+ (CGFloat)textLineHeightForFontSize:(CGFloat)fontSize
{
    if ([TGPresentation glossyMessagesStyle])
        return CGRound(fontSize * 20.0f / 16.0f);
    return CGRound(fontSize * 20.0f / 17.0f);
}

+ (CGFloat)textAdditionalLineSpacingForFont:(CTFontRef)font
{
    return [self textLineHeightForFontSize:CTFontGetSize(font)] - TGReusableLabelFirstBaselineOffset(font) * 1.12f + 0.01f;
}

+ (CGFloat)textTopOffsetForFont:(CTFontRef)font outgoing:(bool)outgoing
{
    if ([TGPresentation glossyMessagesStyle])
        return TGScreenPixelFloor(3.5f + CTFontGetSize(font)) - TGReusableLabelFirstBaselineOffset(font);
    CGFloat capTop = TGReusableLabelFirstBaselineOffset(font) - CGRound((CGFloat)CTFontGetCapHeight(font));
    return [self bubbleTextInsetsOutgoing:outgoing].top - capTop;
}

+ (CGFloat)textBottomForLayoutHeight:(CGFloat)layoutHeight font:(CTFontRef)font outgoing:(bool)outgoing
{
    CGFloat singleLineLayoutHeight = [self textLineHeightForFontSize:CTFontGetSize(font)] + CGFloor(TGReusableLabelFirstBaselineOffset(font) * 0.1f);
    if ([TGPresentation glossyMessagesStyle])
        return layoutHeight - singleLineLayoutHeight + [self textLineHeightForFontSize:CTFontGetSize(font)];
    return layoutHeight - singleLineLayoutHeight + [self bubbleTextInsetsOutgoing:outgoing].top + CGRound((CGFloat)CTFontGetCapHeight(font));
}

+ (CGFloat)conversationRowHeight
{
    return 76.0f;
}

+ (CGFloat)conversationLeadingInset
{
    return 28.0f;
}

+ (CGFloat)conversationTrailingInset
{
    return 15.0f;
}

+ (CGFloat)conversationAccessoryWidth
{
    return 13.5f;
}

+ (bool)conversationDisplaysAvatar
{
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    return MIN(screenSize.width, screenSize.height) > 320.0f;
}

+ (CGFloat)conversationAvatarDiameter
{
    return 45.0f;
}

+ (CGFloat)conversationTextLeading
{
    return [self conversationLeadingInset] + ([self conversationDisplaysAvatar] ? [self conversationAvatarDiameter] + 12.0f : 0.0f);
}

+ (CGFloat)conversationNameCapTop
{
    return 12.0f;
}

+ (CGFloat)conversationSummarySpacing
{
    return 9.5f;
}

+ (CGFloat)conversationSummaryLineHeight
{
    return 20.0f;
}

+ (UIFont *)conversationNameFont
{
    return TGSemiboldSystemFontOfSize(17.0f);
}

+ (UIFont *)conversationSummaryFont
{
    return TGSystemFontOfSize(15.0f);
}

+ (UIImage *)conversationUnreadIndicatorImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        CGRect bounds = CGRectMake(0.0f, 0.0f, 8.0f, 8.0f);
        UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [TGMessagesPresentationPallete gradientBottomColor].CGColor);
        CGContextFillEllipseInRect(context, bounds);
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

+ (UIImage *)mutedIndicatorImageWithColor:(UIColor *)color
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, 12.0f, 12.0f);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectInset(bounds, 0.5f, 0.5f));
    CGContextSetBlendMode(context, kCGBlendModeClear);
    CGContextFillEllipseInRect(context, CGRectMake(4.0f, -1.5f, 9.5f, 9.5f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)conversationMutedIndicatorImageForUnread:(bool)unread
{
    static UIImage *unreadImage = nil;
    static UIImage *readImage = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        unreadImage = [self mutedIndicatorImageWithColor:[TGMessagesPresentationPallete gradientBottomColor]];
        readImage = [self mutedIndicatorImageWithColor:UIColorRGB(0xc7c7cc)];
    });
    return unread ? unreadImage : readImage;
}

+ (UIImage *)conversationDisclosureImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(7.0f, 11.5f), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetStrokeColorWithColor(context, UIColorRGB(0xc7c7cc).CGColor);
        CGContextSetLineWidth(context, 1.75f);
        CGContextMoveToPoint(context, 0.95f, 0.95f);
        CGContextAddLineToPoint(context, 5.75f, 5.75f);
        CGContextAddLineToPoint(context, 0.95f, 10.55f);
        CGContextStrokePath(context);
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

+ (UIImage *)selectionImageForSelected:(bool)selected
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, 22.0f, 22.0f);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (selected)
    {
        CGContextSetFillColorWithColor(context, [TGMessagesPresentationPallete gradientBottomColor].CGColor);
        CGContextFillEllipseInRect(context, bounds);
        CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextSetLineWidth(context, 1.25f);
        CGContextMoveToPoint(context, 4.5f, 11.5f);
        CGContextAddLineToPoint(context, 8.0f, 15.0f);
        CGContextAddLineToPoint(context, 16.25f, 7.0f);
        CGContextStrokePath(context);
    }
    else
    {
        CGContextSetStrokeColorWithColor(context, UIColorRGB(0xc7c7cc).CGColor);
        CGContextSetLineWidth(context, 1.0f);
        CGContextStrokeEllipseInRect(context, CGRectInset(bounds, 0.5f, 0.5f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)conversationSelectionImageForSelected:(bool)selected
{
    static UIImage *selectedImage = nil;
    static UIImage *plainImage = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        selectedImage = [self selectionImageForSelected:true];
        plainImage = [self selectionImageForSelected:false];
    });
    return selected ? selectedImage : plainImage;
}

+ (UIImage *)conversationReorderImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(22.0f, 8.5f), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, UIColorRGB(0xc7c7cc).CGColor);
        for (NSUInteger index = 0; index < 3; index++)
            CGContextFillRect(context, CGRectMake(0.0f, index * 3.5f, 22.0f, 1.5f));
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

+ (bool)displaysTitleMuteIcon
{
    return ![TGPresentation messagesStyle] || [TGPresentation glossyMessagesStyle];
}

+ (bool)displaysMessageShareButton
{
    return ![TGPresentation messagesStyle] && ![TGOnegramSettings boolForKey:TGOnegramSettingMessagesHideShareButton];
}

+ (CGFloat)padContentWidth
{
    static CGFloat windowWidth = CGFLOAT_MAX;
    if ([NSThread isMainThread])
    {
        UIWindow *window = [[LegacyComponentsGlobals provider] applicationWindows].firstObject;
        if (window.bounds.size.width > FLT_EPSILON)
            windowWidth = window.bounds.size.width;
    }
    bool splitLayout = TGAppDelegateInstance.rootController.currentSizeClass == UIUserInterfaceSizeClassRegular;
    return splitLayout ? windowWidth - TGMessagesStylePadMasterWidth : windowWidth;
}

+ (CGFloat)mediaWidth
{
    if ([TGPresentation glossyMessagesStyle])
        return 234.0f;
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    CGFloat containerWidth = MIN(screenSize.width, screenSize.height);
    if (TGIsPad())
        containerWidth = MIN(containerWidth - TGMessagesStylePadMasterWidth, [self padContentWidth]);
    return [self maximumBubbleWidthForContainerWidth:containerWidth] - 26.0f;
}

+ (CGSize)mediaSizeForImageSize:(CGSize)imageSize width:(CGFloat)width
{
    if ([TGPresentation glossyMessagesStyle])
    {
        CGFloat maximumHeight = CGFloor(width * 220.0f / 234.0f);
        if (imageSize.width <= 1.0f || imageSize.height <= 1.0f)
            return CGSizeMake(maximumHeight, maximumHeight);
        CGFloat scale = MIN(1.0f, MIN(width / imageSize.width, maximumHeight / imageSize.height));
        return CGSizeMake(MAX(52.0f, CGFloor(imageSize.width * scale)), MAX(52.0f, CGFloor(imageSize.height * scale)));
    }
    return [self mediaSizeForImageSize:imageSize fillingWidth:width];
}

+ (CGSize)mediaSizeForImageSize:(CGSize)imageSize fillingWidth:(CGFloat)width
{
    CGFloat aspect = MIN(16.0f / 9.0f, MAX(0.75f, imageSize.width / imageSize.height));
    return CGSizeMake(width, CGCeil(width / aspect));
}

+ (UIEdgeInsets)bubbleMediaInsetsOutgoing:(bool)outgoing
{
    if ([TGPresentation glossyMessagesStyle])
        return UIEdgeInsetsMake(2.0f, outgoing ? 2.5f : 10.5f, 5.0f, outgoing ? 10.5f : 2.5f);
    return UIEdgeInsetsMake(2.0f, outgoing ? 2.0f : 8.0f, 2.0f, outgoing ? 8.0f : 2.0f);
}

+ (CGFloat)mediaCaptionSpacing
{
    if ([TGPresentation glossyMessagesStyle])
        return 5.0f;
    return 1.0f;
}

+ (CGFloat)audioButtonDiameter
{
    if ([TGPresentation glossyMessagesStyle])
        return 22.0f;
    return 29.0f;
}

+ (CGFloat)audioButtonInset
{
    if ([TGPresentation glossyMessagesStyle])
        return 4.0f;
    return 3.0f;
}

+ (CGFloat)audioItemSpacing
{
    return 6.0f;
}

+ (CGFloat)audioTrailingInset
{
    return 8.0f;
}

+ (CGFloat)audioWaveformWidthForDuration:(int32_t)duration maximumWidth:(CGFloat)maximumWidth
{
    int levelCount = 50;
    if (duration < 20)
        levelCount = MAX(25, (int)floor(50.0 * log(MAX(0, duration) + 1.0) / log(21.0)));
    int maximumLevelCount = MAX(1, (int)(maximumWidth / 3.0f));
    return MIN(levelCount, maximumLevelCount) * 3.0f;
}

+ (UIFont *)audioTimeFont
{
    return [UIFont systemFontOfSize:12.0f];
}

+ (CGFloat)audioTimeWidthForDuration:(int32_t)duration
{
    NSString *widestText = @"0:00";
    if (duration >= 10 * 60 * 60)
        widestText = @"00:00:00";
    else if (duration >= 60 * 60)
        widestText = @"0:00:00";
    else if (duration >= 10 * 60)
        widestText = @"00:00";
    return CGCeil(OGPlatformSingleLineTextSize(widestText, [self audioTimeFont]).width);
}

+ (NSString *)audioTimeTextForSeconds:(int32_t)seconds
{
    if (seconds >= 60 * 60)
        return [[NSString alloc] initWithFormat:@"%d:%02d:%02d", seconds / (60 * 60), (seconds / 60) % 60, seconds % 60];
    return [[NSString alloc] initWithFormat:@"%d:%02d", seconds / 60, seconds % 60];
}

+ (CGSize)minimumAttachmentSize
{
    return CGSizeMake(187.0f, 124.5f);
}

+ (CGFloat)avatarSide
{
    if ([TGPresentation glossyMessagesStyle])
        return TGIsPad() ? 33.0f : 0.0f;
    return 27.0f;
}

+ (CGFloat)avatarInset
{
    return 12.0f;
}

+ (CGFloat)avatarOffset
{
    if ([TGPresentation glossyMessagesStyle])
        return TGIsPad() ? 43.0f : 0.0f;
    return 30.0f;
}

+ (CGFloat)avatarFontSize
{
    return 12.0f;
}

+ (CGPoint)senderNameOffset
{
    return [TGPresentation glossyMessagesStyle] ? CGPointMake(3.0f, 7.0f) : CGPointZero;
}

+ (CGFloat)senderNameHeight
{
    if ([TGPresentation glossyMessagesStyle])
        return 24.0f;
    return CGCeil(OGPlatformFontLineHeight([self captionFont])) + 1.0f;
}

+ (NSString *)text:(NSString *)text truncatedToWidth:(CGFloat)maximumWidth font:(UIFont *)font
{
    if (OGPlatformSingleLineTextSize(text, font).width <= maximumWidth)
        return text;
    
    NSUInteger shortest = 0;
    NSUInteger longest = text.length;
    while (shortest < longest)
    {
        NSUInteger length = (shortest + longest + 1) / 2;
        NSString *candidate = [[text substringToIndex:length] stringByAppendingString:@"\u2026"];
        if (OGPlatformSingleLineTextSize(candidate, font).width <= maximumWidth)
            shortest = length;
        else
            longest = length - 1;
    }
    if (shortest == 0)
        return @"\u2026";
    if (shortest < text.length)
        shortest = [text rangeOfComposedCharacterSequenceAtIndex:shortest].location;
    return [[text substringToIndex:shortest] stringByAppendingString:@"\u2026"];
}

+ (UIImage *)senderNameImageForText:(NSString *)text maximumWidth:(CGFloat)maximumWidth
{
    static const NSUInteger maximumImageCount = 64;
    static NSMutableDictionary *images = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        images = [[NSMutableDictionary alloc] init];
    });
    
    if (text.length == 0 || maximumWidth < 1.0f)
        return nil;
    
    NSString *key = [NSString stringWithFormat:@"%d/%d/%@", [TGPresentation glossyMessagesStyle] ? 1 : 0, (int)maximumWidth, text];
    @synchronized (images)
    {
        UIImage *image = images[key];
        if (image == nil)
        {
            UIFont *font = [self captionFont];
            image = [self captionImageForText:[self text:text truncatedToWidth:maximumWidth font:font] font:font color:[self senderNameColor] shadowColor:nil];
            if (image != nil)
            {
                if (images.count >= maximumImageCount)
                    [images removeAllObjects];
                images[key] = image;
            }
        }
        return image;
    }
}

+ (UIImage *)captionImageForText:(NSString *)text font:(UIFont *)font color:(UIColor *)color shadowColor:(UIColor *)shadowColor
{
    CGSize size = OGPlatformSingleLineTextSize(text, font);
    size.width = CGCeil(size.width);
    size.height = CGCeil(size.height);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (shadowColor != nil)
    {
        CGContextSetFillColorWithColor(context, shadowColor.CGColor);
        OGPlatformDrawSingleLineText(text, font, CGPointMake(0.0f, 1.0f));
    }
    CGContextSetFillColorWithColor(context, color.CGColor);
    OGPlatformDrawSingleLineText(text, font, CGPointZero);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (CGFloat)sendTitleWidth
{
    static NSString *measuredTitle = nil;
    static CGFloat measuredWidth = 0.0f;
    static bool measuredGlossy = false;
    NSString *title = [self sendTitle];
    @synchronized (self)
    {
        bool glossy = [TGPresentation glossyMessagesStyle];
        if (measuredTitle == nil || measuredGlossy != glossy || ![measuredTitle isEqualToString:title])
        {
            measuredGlossy = glossy;
            measuredWidth = CGCeil(OGPlatformSingleLineTextSize(title, [self sendFont]).width);
            measuredTitle = [title copy];
        }
        return measuredWidth;
    }
}

+ (UIEdgeInsets)inputFieldInsets
{
    CGFloat sendWidth = [self sendTitleWidth];
    if ([TGPresentation glossyMessagesStyle])
        return UIEdgeInsetsMake(8.0f, 36.0f, 5.0f, sendWidth + 24.0f);

    CGFloat photoInset = [self photoButtonSize].width + 30.0f;
    return UIEdgeInsetsMake(7.5f + TGScreenPixel, photoInset, 7.5f, MAX(photoInset, sendWidth + 13.5f));
}

+ (CGFloat)inputFieldHeightForFontSize:(CGFloat)fontSize
{
    if ([TGPresentation glossyMessagesStyle])
        return [self textLineHeightForFontSize:fontSize] + 7.0f;
    return [self textLineHeightForFontSize:fontSize] + 8.5f;
}

+ (CGFloat)inputFieldTextInset
{
    return 8.0f;
}

+ (CGSize)photoButtonSize
{
    if ([TGPresentation glossyMessagesStyle])
        return CGSizeMake(26.0f, 27.0f);
    return CGSizeMake(25.0f, 18.5f);
}

+ (NSString *)sendTitle
{
    return TGLocalized(@"MessagesStyle.Send");
}

+ (UIFont *)sendFont
{
    if ([TGPresentation glossyMessagesStyle])
        return [UIFont boldSystemFontOfSize:16.0f];
    return [UIFont boldSystemFontOfSize:17.0f];
}

+ (UIFont *)captionFont
{
    if ([TGPresentation glossyMessagesStyle])
        return [UIFont systemFontOfSize:12.0f];
    return [UIFont systemFontOfSize:11.0f];
}

+ (UIFont *)boldCaptionFont
{
    if ([TGPresentation glossyMessagesStyle])
        return [UIFont boldSystemFontOfSize:TGIsPad() ? 13.0f : 12.0f];
    return [UIFont boldSystemFontOfSize:11.0f];
}

+ (UIFont *)deliveryStatusFont
{
    if ([TGPresentation glossyMessagesStyle])
        return [UIFont boldSystemFontOfSize:TGIsPad() ? 13.0f : 11.0f];
    return [self captionFont];
}

+ (UIColor *)captionShadowColor
{
    return [TGPresentation glossyMessagesStyle] ? [TGGlossyMessagesStyle transcriptCaptionShadowColor] : nil;
}

+ (UIColor *)senderNameColor
{
    return [TGPresentation glossyMessagesStyle] ? [TGGlossyMessagesStyle transcriptSenderColor] : [self captionColor];
}

+ (UIColor *)captionColor
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle transcriptCaptionColor];
    return UIColorRGB(0x8e8e93);
}

+ (CGFloat)bottomSpacing
{
    if ([TGPresentation glossyMessagesStyle])
        return 0.0f;
    return 4.0f;
}

+ (CGFloat)timestampHeight
{
    if ([TGPresentation glossyMessagesStyle])
        return 16.0f;
    return 31.0f;
}

+ (CGFloat)timestampBaselineInset
{
    return 7.0f;
}

+ (CGFloat)timestampWordSpacing
{
    return 3.0f;
}

+ (CGFloat)deliveryStatusHeight
{
    if ([TGPresentation glossyMessagesStyle])
        return TGIsPad() ? 16.0f : 12.0f;
    return 9.0f + [self deliveryStatusDescent];
}

+ (CGFloat)deliveryStatusDescent
{
    if ([TGPresentation glossyMessagesStyle])
        return 0.0f;
    return 3.0f;
}

+ (CGFloat)deliveryStatusTopForContentHeight:(CGFloat)contentHeight imageHeight:(CGFloat)imageHeight
{
    if ([TGPresentation glossyMessagesStyle])
        return contentHeight - imageHeight;
    return contentHeight - [self deliveryStatusDescent] - CGRound([self deliveryStatusFont].ascender);
}

+ (UIImage *)deliveryStatusImageForRead:(bool)read
{
    static NSMutableDictionary *images = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        images = [[NSMutableDictionary alloc] init];
    });

    NSString *text = read ? TGLocalized(@"MessagesStyle.Read") : TGLocalized(@"MessagesStyle.Delivered");
    @synchronized (images)
    {
        NSString *key = [NSString stringWithFormat:@"%d/%@", [TGPresentation glossyMessagesStyle] ? 1 : 0, text];
        UIImage *image = images[key];
        if (image == nil)
        {
            image = [self captionImageForText:text font:[self deliveryStatusFont] color:[self captionColor] shadowColor:[self captionShadowColor]];
            if (image != nil)
                images[key] = image;
        }
        return image;
    }
}

+ (CGFloat)timeDrawerWidth
{
    NSDate *currentDate = [NSDate date];
    int32_t currentTime = (int32_t)[currentDate timeIntervalSince1970];
    int32_t offset = (int32_t)[[NSTimeZone systemTimeZone] secondsFromGMTForDate:currentDate];
    int32_t dayStart = currentTime - (currentTime + offset) % (24 * 60 * 60);
    CGFloat morningWidth = OGPlatformSingleLineTextSize([self timeTextForDate:dayStart + 10 * 60 * 60], [self captionFont]).width;
    CGFloat eveningWidth = OGPlatformSingleLineTextSize([self timeTextForDate:dayStart + 22 * 60 * 60], [self captionFont]).width;
    return CGCeil(MAX(morningWidth, eveningWidth)) + 16.0f;
}

+ (CGFloat)timeDrawerSpacing
{
    return 8.0f;
}

+ (NSTimeInterval)contiguousMessageInterval
{
    return 60.0;
}

+ (NSTimeInterval)timestampInterval
{
    return 60.0 * 60.0;
}

+ (NSString *)formattedDate:(NSDate *)date template:(NSString *)template fallbackFormat:(NSString *)fallbackFormat
{
    static NSMutableDictionary *formatters = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        formatters = [[NSMutableDictionary alloc] init];
    });

    NSString *languageCode = effectiveLocalization().languageCode;
    if (languageCode.length == 0)
        languageCode = @"en";
    NSString *key = [NSString stringWithFormat:@"%@/%@/%@", languageCode, template, [NSTimeZone systemTimeZone].name];
    @synchronized (formatters)
    {
        NSDateFormatter *formatter = formatters[key];
        if (formatter == nil)
        {
            NSLocale *locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode];
            NSString *format = nil;
            if ([NSDateFormatter respondsToSelector:@selector(dateFormatFromTemplate:options:locale:)])
                format = ((NSString *(*)(id, SEL, NSString *, NSUInteger, NSLocale *))objc_msgSend)([NSDateFormatter class], @selector(dateFormatFromTemplate:options:locale:), template, 0, locale);
            formatter = [[NSDateFormatter alloc] init];
            formatter.locale = locale;
            formatter.dateFormat = format.length != 0 ? format : fallbackFormat;
            formatters[key] = formatter;
        }
        return [formatter stringFromDate:date];
    }
}

+ (NSInteger)dayNumberForDate:(NSDate *)date
{
    NSInteger offset = [[NSTimeZone systemTimeZone] secondsFromGMTForDate:date];
    return (NSInteger)floor(([date timeIntervalSince1970] + offset) / (24.0 * 60.0 * 60.0));
}

+ (NSString *)dayTextForDate:(int32_t)date
{
    NSDate *messageDate = [NSDate dateWithTimeIntervalSince1970:date];
    NSDate *currentDate = [NSDate date];
    NSInteger dayDistance = [self dayNumberForDate:currentDate] - [self dayNumberForDate:messageDate];
    if (dayDistance == 0)
        return TGLocalized(@"Weekday.Today");
    if (dayDistance == 1)
        return TGLocalized(@"Weekday.Yesterday");
    if (dayDistance > 1 && dayDistance < 7)
    {
        NSString *weekday = [self formattedDate:messageDate template:@"EEEE" fallbackFormat:@"EEEE"];
        if (weekday.length == 0)
            return @"";
        return [[[weekday substringToIndex:1] uppercaseString] stringByAppendingString:[weekday substringFromIndex:1]];
    }

    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar];
    NSInteger messageYear = [calendar components:NSCalendarUnitYear fromDate:messageDate].year;
    NSInteger currentYear = [calendar components:NSCalendarUnitYear fromDate:currentDate].year;
    NSString *day = messageYear == currentYear ? [self formattedDate:messageDate template:@"EMMMd" fallbackFormat:@"EEE, MMM d"] : [self formattedDate:messageDate template:@"yMMMd" fallbackFormat:@"MMM d, y"];
    return [day stringByAppendingString:@","];
}

+ (NSString *)timeTextForDate:(int32_t)date
{
    return [TGDateUtils stringForShortTime:date];
}

+ (NSString *)timestampTextForDate:(int32_t)date
{
    static NSDateFormatter *dayFormatter = nil;
    static NSDateFormatter *timeFormatter = nil;
    static NSString *formatterKey = nil;
    
    NSString *languageCode = effectiveLocalization().languageCode;
    if (languageCode.length == 0)
        languageCode = @"en";
    NSLocale *locale = [NSLocale currentLocale];
    if (![[locale objectForKey:NSLocaleLanguageCode] isEqualToString:languageCode])
        locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode];
    NSString *key = [NSString stringWithFormat:@"%@/%@", locale.localeIdentifier, [NSTimeZone systemTimeZone].name];
    
    @synchronized (self)
    {
        if (![formatterKey isEqualToString:key])
        {
            dayFormatter = [[NSDateFormatter alloc] init];
            dayFormatter.locale = locale;
            dayFormatter.dateStyle = NSDateFormatterMediumStyle;
            dayFormatter.timeStyle = NSDateFormatterNoStyle;
            timeFormatter = [[NSDateFormatter alloc] init];
            timeFormatter.locale = locale;
            timeFormatter.dateStyle = NSDateFormatterNoStyle;
            timeFormatter.timeStyle = NSDateFormatterShortStyle;
            formatterKey = key;
        }
        NSDate *messageDate = [NSDate dateWithTimeIntervalSince1970:date];
        return [NSString stringWithFormat:@"%@ %@", [dayFormatter stringFromDate:messageDate], [timeFormatter stringFromDate:messageDate]];
    }
}

@end
