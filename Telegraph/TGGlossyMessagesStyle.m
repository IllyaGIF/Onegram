#import "TGGlossyMessagesStyle.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGSize TGGlossyMessagesBalloonSize = {43.0f, 32.0f};
static const NSInteger TGGlossyMessagesBalloonBodyCap = 19;
static const NSInteger TGGlossyMessagesBalloonTailCap = 23;
static const NSInteger TGGlossyMessagesBalloonTopCap = 14;
static const CGFloat TGGlossyMessagesBadgeTextPadding = 14.0f;
static const CGFloat TGGlossyMessagesBadgeMinimumTextWidth = 24.0f;
static const CGFloat TGGlossyMessagesBadgeShadowHeight = 5.0f;
static const CGFloat TGGlossyMessagesConversationBadgeDiameter = 20.0f;

@implementation TGGlossyMessagesStyle

+ (UIImage *)artworkNamed:(NSString *)name
{
    return [TGPresentation brandedIOS6ResourceImage:[@"MessagesGlossy" stringByAppendingString:name]];
}

+ (UIImage *)cachedImageForKey:(NSString *)key generator:(UIImage *(^)(void))generator
{
    static NSMutableDictionary *images = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        images = [[NSMutableDictionary alloc] init];
    });
    @synchronized (images)
    {
        UIImage *image = images[key];
        if (image == nil)
        {
            image = generator();
            if (image != nil)
                images[key] = image;
        }
        return image;
    }
}

+ (UIColor *)transcriptBackgroundColor
{
    return UIColorRGB(0xdbe2ed);
}

+ (UIColor *)transcriptCaptionColor
{
    return UIColorRGB(0x8892a5);
}

+ (UIColor *)transcriptSenderColor
{
    return UIColorRGB(0x3064ab);
}

+ (UIColor *)transcriptCaptionShadowColor
{
    return UIColorRGB(0xf3f7ff);
}

+ (UIColor *)balloonTextShadowColorOutgoing:(bool)outgoing
{
    return UIColorRGBA(0xffffff, outgoing ? 0.5f : 0.8f);
}

+ (UIImage *)stretchableBalloonImage:(UIImage *)image outgoing:(bool)outgoing
{
    return [image stretchableImageWithLeftCapWidth:outgoing ? TGGlossyMessagesBalloonBodyCap : TGGlossyMessagesBalloonTailCap topCapHeight:TGGlossyMessagesBalloonTopCap];
}

+ (UIImage *)balloonImageWithOutgoing:(bool)outgoing drawing:(void (^)(CGContextRef context, CGRect rect))drawing
{
    UIGraphicsBeginImageContextWithOptions(TGGlossyMessagesBalloonSize, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!outgoing)
    {
        CGContextTranslateCTM(context, TGGlossyMessagesBalloonSize.width, 0.0f);
        CGContextScaleCTM(context, -1.0f, 1.0f);
    }
    drawing(context, CGRectMake(0.0f, 0.0f, TGGlossyMessagesBalloonSize.width, TGGlossyMessagesBalloonSize.height));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [self stretchableBalloonImage:image outgoing:outgoing];
}

+ (UIImage *)balloonImageNamed:(NSString *)name outgoing:(bool)outgoing
{
    return [self cachedImageForKey:[name stringByAppendingString:outgoing ? @"Outgoing" : @"Incoming"] generator:^UIImage *
    {
        UIImage *artwork = [self artworkNamed:name];
        if (artwork == nil)
            return nil;
        return [self balloonImageWithOutgoing:outgoing drawing:^(__unused CGContextRef context, CGRect rect)
        {
            [artwork drawInRect:rect];
        }];
    }];
}

+ (UIImage *)balloonImageOutgoing:(bool)outgoing
{
    return [self balloonImageNamed:outgoing ? @"BalloonOutgoing" : @"BalloonIncoming" outgoing:outgoing];
}

+ (UIImage *)selectedBalloonImageOutgoing:(bool)outgoing
{
    return [self balloonImageNamed:@"BalloonSelected" outgoing:outgoing];
}

+ (UIImage *)mediaCutoutImageOutgoing:(bool)outgoing
{
    return [self cachedImageForKey:outgoing ? @"MediaCutoutOutgoing" : @"MediaCutoutIncoming" generator:^UIImage *
    {
        UIImage *mask = [self artworkNamed:@"MediaBalloonMask"];
        UIImage *frame = [self artworkNamed:@"MediaBalloon"];
        if (mask == nil || frame == nil)
            return nil;
        return [self balloonImageWithOutgoing:outgoing drawing:^(CGContextRef context, CGRect rect)
        {
            CGContextSetFillColorWithColor(context, [self transcriptBackgroundColor].CGColor);
            CGContextFillRect(context, rect);
            [mask drawInRect:rect blendMode:kCGBlendModeDestinationOut alpha:1.0f];
            [frame drawInRect:rect];
        }];
    }];
}

+ (UIImage *)failureButtonImage
{
    return [self artworkNamed:@"FailureButton"];
}

+ (UIImage *)entryBackgroundImage
{
    return [[self artworkNamed:@"EntryBackground"] stretchableImageWithLeftCapWidth:1 topCapHeight:18];
}

+ (UIImage *)entryCoverImage
{
    return [[self artworkNamed:@"EntryCover"] stretchableImageWithLeftCapWidth:12 topCapHeight:18];
}

+ (UIColor *)entryExtensionColor
{
    return UIColorRGB(0xc5c7cb);
}

+ (UIImage *)photoButtonImage
{
    return [self artworkNamed:@"PhotoButton"];
}

+ (UIImage *)sendButtonImageForState:(TGGlossyMessagesSendButtonState)state
{
    NSString *name = @"SendButton";
    if (state == TGGlossyMessagesSendButtonHighlighted)
        name = @"SendButtonPressed";
    else if (state == TGGlossyMessagesSendButtonDisabled)
        name = @"SendButtonDisabled";
    return [[self artworkNamed:name] stretchableImageWithLeftCapWidth:13 topCapHeight:13];
}

+ (UIImage *)toolbarBackgroundImage
{
    return [self artworkNamed:@"ToolbarBackground"];
}

+ (UIImage *)toolbarShadowImage
{
    return [self artworkNamed:@"ToolbarShadow"];
}

+ (UIColor *)toolbarExtensionColor
{
    return UIColorRGB(0x577296);
}

+ (UIImage *)toolbarButtonImageDestructive:(bool)destructive highlighted:(bool)highlighted
{
    if (!destructive)
        return [self navigationButtonImageBack:false highlighted:highlighted landscape:false];
    return [[self artworkNamed:highlighted ? @"ToolbarDeletePressed" : @"ToolbarDelete"] stretchableImageWithLeftCapWidth:5 topCapHeight:0];
}

+ (UIImage *)toolbarIconImageDestructive:(bool)destructive
{
    return [self artworkNamed:destructive ? @"ToolbarTrash" : @"ToolbarAction"];
}

+ (UIImage *)selectionMarkImageChecked:(bool)checked
{
    return [self artworkNamed:checked ? @"SelectionMarkChecked" : @"SelectionMark"];
}

+ (UIColor *)navigationPanelColor
{
    return UIColorRGB(0x6d84a2);
}

+ (UIColor *)navigationSegmentColor
{
    return UIColorRGB(0x46638d);
}

+ (UIImage *)navigationBarImageForSize:(CGSize)size overflow:(CGFloat)overflow
{
    if (size.width < 1.0f || size.height < 1.0f)
        return nil;

    overflow = MAX(0.0f, overflow);
    NSString *key = [NSString stringWithFormat:@"NavigationBar%d/%d", (int)size.height, (int)overflow];
    return [self cachedImageForKey:key generator:^UIImage *
    {
        UIImage *artwork = [self artworkNamed:size.height < 40.0f ? @"NavigationLandscapeBackground" : @"NavigationBackground"];
        UIImage *shadow = [self artworkNamed:@"NavigationShadow"];
        if (artwork == nil || shadow == nil)
            return nil;
        CGSize imageSize = CGSizeMake(1.0f, overflow + size.height + shadow.size.height);
        UIGraphicsBeginImageContextWithOptions(imageSize, false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [self navigationPanelColor].CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, imageSize.width, overflow));
        [artwork drawInRect:CGRectMake(0.0f, overflow, imageSize.width, size.height)];
        [shadow drawInRect:CGRectMake(0.0f, overflow + size.height, imageSize.width, shadow.size.height)];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

+ (UIImage *)navigationButtonImageBack:(bool)back highlighted:(bool)highlighted landscape:(bool)landscape
{
    NSString *name = [NSString stringWithFormat:@"Navigation%@%@%@", landscape ? @"Landscape" : @"", back ? @"Back" : @"Button", highlighted ? @"Pressed" : @""];
    UIImage *image = [self artworkNamed:name];
    NSInteger leftCap = back ? (landscape ? 10 : 14) : (NSInteger)(image.size.width / 2.0f);
    return [image stretchableImageWithLeftCapWidth:leftCap topCapHeight:0];
}

+ (UIImage *)navigationDoneButtonImageHighlighted:(bool)highlighted
{
    UIImage *image = [self artworkNamed:highlighted ? @"NavigationDonePressed" : @"NavigationDone"];
    return [image stretchableImageWithLeftCapWidth:(NSInteger)(image.size.width / 2.0f) topCapHeight:0];
}

+ (UIButton *)navigationButtonWithImage:(UIImage *)image
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImage *background = [self navigationButtonImageBack:false highlighted:false landscape:false];
    button.frame = CGRectMake(0.0f, 0.0f, image.size.width + 12.0f, background.size.height);
    button.adjustsImageWhenHighlighted = false;
    [button setBackgroundImage:background forState:UIControlStateNormal];
    [button setBackgroundImage:[self navigationButtonImageBack:false highlighted:true landscape:false] forState:UIControlStateHighlighted];
    [button setImage:image forState:UIControlStateNormal];
    return button;
}

+ (UIImage *)composeImage
{
    return [self artworkNamed:@"Compose"];
}

+ (UIFont *)navigationTitleFont
{
    return [UIFont boldSystemFontOfSize:20.0f];
}

+ (UIFont *)navigationButtonFont
{
    return [UIFont boldSystemFontOfSize:12.0f];
}

+ (UIColor *)navigationTextColor
{
    return [UIColor whiteColor];
}

+ (UIColor *)navigationShadowColor
{
    return UIColorRGBA(0x000000, 0.5f);
}

+ (UIImage *)searchBarImageForSize:(CGSize)size
{
    if (size.width < 1.0f || size.height < 1.0f)
        return nil;

    NSString *key = [NSString stringWithFormat:@"SearchBar%d", (int)size.height];
    return [self cachedImageForKey:key generator:^UIImage *
    {
        UIImage *artwork = [self artworkNamed:@"SearchBackground"];
        if (artwork == nil)
            return nil;
        CGSize imageSize = CGSizeMake(1.0f, size.height);
        CGFloat barHeight = MIN(artwork.size.height, size.height);
        UIGraphicsBeginImageContextWithOptions(imageSize, true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [self navigationPanelColor].CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, imageSize.width, imageSize.height));
        [artwork drawInRect:CGRectMake(0.0f, imageSize.height - barHeight, imageSize.width, barHeight)];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

+ (UIImage *)searchFieldImage
{
    return [[self artworkNamed:@"SearchField"] stretchableImageWithLeftCapWidth:17 topCapHeight:14];
}

+ (UIImage *)searchIconImage
{
    return [self artworkNamed:@"SearchIcon"];
}

+ (UIImage *)searchCancelImageHighlighted:(bool)highlighted
{
    return [[self artworkNamed:highlighted ? @"SearchCancelPressed" : @"SearchCancel"] stretchableImageWithLeftCapWidth:5 topCapHeight:0];
}

+ (UIImage *)panelImage
{
    return [self artworkNamed:@"SearchBackground"];
}

+ (UIColor *)panelSeparatorColor
{
    return UIColorRGB(0x8999a5);
}

+ (UIFont *)folderTabFontSelected:(bool)selected
{
    return selected ? [UIFont boldSystemFontOfSize:14.0f] : [UIFont systemFontOfSize:14.0f];
}

+ (UIFont *)folderTabCountFont
{
    return [UIFont systemFontOfSize:12.0f];
}

+ (UIColor *)folderTabTextColorSelected:(bool)selected
{
    return selected ? [self conversationDateColor] : [self conversationSummaryColor];
}

+ (UIColor *)folderTabCountColorSelected:(bool)selected
{
    return selected ? [self conversationDateColor] : UIColorRGB(0xaaaaaf);
}

+ (UIImage *)tableHeaderImage
{
    return [self cachedImageForKey:@"TableHeader" generator:^UIImage *
    {
        CGSize size = CGSizeMake(1.0f, 23.0f);
        UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        OGPlatformDrawGradient(context, CGPointZero, CGPointMake(0.0f, size.height), @[UIColorRGB(0x909faa), UIColorRGB(0xb8c1c8)], NULL);
        CGFloat lineHeight = TGScreenPixel;
        CGContextSetFillColorWithColor(context, UIColorRGB(0x717d85).CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, lineHeight));
        CGContextSetFillColorWithColor(context, UIColorRGB(0x989ea4).CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, size.height - lineHeight, size.width, lineHeight));
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

+ (UIFont *)tableHeaderFont
{
    return [UIFont boldSystemFontOfSize:18.0f];
}

+ (UIColor *)tabBarBackgroundColor
{
    static UIColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        CGSize size = CGSizeMake(1.0f, 128.0f);
        CGFloat barHeight = TGIsPad() ? 56.0f : 49.0f;
        UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor blackColor].CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
        CGFloat colors[] = {0.18f, 0.18f, 0.18f, 1.0f, 0.08f, 0.08f, 0.08f, 1.0f};
        CGFloat locations[] = {0.0f, 1.0f};
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, colors, locations, 2);
        CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0f, 1.0f), CGPointMake(0.0f, CGFloor(barHeight / 2.0f)), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(colorSpace);
        CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0.29f alpha:1.0f].CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 1.0f, size.width, 1.0f));
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        color = [[UIColor alloc] initWithPatternImage:image];
    });
    return color;
}

+ (UIImage *)badgeImage
{
    return [[self artworkNamed:@"Badge"] stretchableImageWithLeftCapWidth:10 topCapHeight:0];
}

+ (UIFont *)badgeFont
{
    return [UIFont boldSystemFontOfSize:11.0f];
}

+ (CGSize)badgeSizeForText:(NSString *)text textWidth:(CGFloat)textWidth
{
    CGSize size = [self badgeImage].size;
    if (text.length > 1)
        size.width = MAX(TGGlossyMessagesBadgeMinimumTextWidth, CGCeil(textWidth) + TGGlossyMessagesBadgeTextPadding);
    return size;
}

+ (CGRect)badgeTextFrameForBadgeFrame:(CGRect)badgeFrame textSize:(CGSize)textSize
{
    return CGRectMake(badgeFrame.origin.x + (CGFloat)round((badgeFrame.size.width - textSize.width) / 2.0f), badgeFrame.origin.y + (CGFloat)round((badgeFrame.size.height - textSize.height - TGGlossyMessagesBadgeShadowHeight) / 2.0f), textSize.width, textSize.height);
}

+ (CGFloat)conversationRowHeight
{
    return TGIsPad() ? 77.0f : 61.0f;
}

+ (CGFloat)conversationContentInset
{
    return 10.0f;
}

+ (UIFont *)conversationNameFont
{
    return [UIFont boldSystemFontOfSize:16.0f];
}

+ (UIFont *)conversationSummaryFont
{
    return [UIFont systemFontOfSize:14.0f];
}

+ (UIColor *)conversationSummaryColor
{
    return [UIColor grayColor];
}

+ (UIColor *)conversationDateColor
{
    return UIColorRGB(0x2470d8);
}

+ (UIImage *)conversationSelectionImage
{
    return [self cachedImageForKey:@"ConversationSelection" generator:^UIImage *
    {
        CGSize size = CGSizeMake(1.0f, [self conversationRowHeight]);
        UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        OGPlatformDrawGradient(context, CGPointZero, CGPointMake(0.0f, size.height), @[UIColorRGB(0x058cf5), UIColorRGB(0x015de6)], NULL);
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

+ (NSArray *)weekdayNames
{
    static NSArray *names = nil;
    static NSString *namesLanguageCode = nil;

    NSString *languageCode = effectiveLocalization().languageCode;
    if (languageCode.length == 0)
        languageCode = @"en";
    @synchronized (self)
    {
        if (![namesLanguageCode isEqualToString:languageCode])
        {
            NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
            formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode];
            names = [[formatter standaloneWeekdaySymbols] copy];
            namesLanguageCode = [languageCode copy];
        }
        return names;
    }
}

+ (NSString *)conversationDateTextForDate:(int)date relativeToDate:(int)currentDate
{
    int weekday = 0;
    int dayDistance = [TGDateUtils dayDistanceFromDate:date toDate:currentDate weekday:&weekday];
    if (dayDistance == 1)
        return TGLocalized(@"Weekday.Yesterday");
    if (dayDistance > 1 && dayDistance < 7)
    {
        NSArray *weekdayNames = [self weekdayNames];
        if ((NSUInteger)weekday < weekdayNames.count)
            return weekdayNames[(NSUInteger)weekday];
    }
    return [TGDateUtils stringForMessageListDate:date relativeToDate:currentDate];
}

+ (UIImage *)selectedConversationBadgeImage
{
    return [self cachedImageForKey:@"SelectedConversationBadge" generator:^UIImage *
    {
        CGSize size = CGSizeMake(TGGlossyMessagesConversationBadgeDiameter, TGGlossyMessagesConversationBadgeDiameter);
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return [image stretchableImageWithLeftCapWidth:(NSInteger)(size.width / 2.0f) topCapHeight:0];
    }];
}

+ (UIImage *)disclosureImageHighlighted:(bool)highlighted
{
    return [self artworkNamed:highlighted ? @"DisclosureSelected" : @"Disclosure"];
}

+ (UIImage *)groupIconImageHighlighted:(bool)highlighted
{
    return [self artworkNamed:highlighted ? @"GroupIconSelected" : @"GroupIcon"];
}

@end
