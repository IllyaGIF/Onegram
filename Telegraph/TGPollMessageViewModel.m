#import "TGModernColorView.h"
#import "TGPollMessageViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDoubleTapGestureRecognizer.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#import "TGPollMediaAttachment.h"
#import "TGPollSignals.h"
#import "TGRichMessage.h"
#import "TGRichMessageTheme.h"
#import "TGRichMessageTextBuilder.h"
#import "TGRichMessageInlineImageStore.h"
#import "TGModernViewContext.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGTextMessageBackgroundViewModel.h"
#import "TGReplyHeaderModel.h"
#import "TGMessageCommentsFooterViewModel.h"
#import "TGSignalImageViewModel.h"
#import "TGSharedPhotoSignals.h"
#import "TGSharedVideoSignals.h"
#import "TGSharedFileSignals.h"
#import "TGSharedMediaSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGInstantPageMedia.h"
#import "TGTelegraphConversationMessageAssetsSource.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGPresentation.h"
#import "TGOnegramSettings.h"
#import "TGDatabase.h"
#import "TGLoginCountriesController.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "../OnegramRuntime/OGRemoteClock.h"

static const NSUInteger TGPollMaximumAnswers = 20;
static const NSTimeInterval TGPollResultsAnimationDuration = 0.25;
static const CGFloat TGPollAvatarSize = 16.0f;
static const CGFloat TGPollAvatarStep = 11.0f;
static const NSUInteger TGPollAvatarLimit = 3;
static const CGFloat TGPollOptionMediaSize = 36.0f;
static const CGFloat TGPollMediaMaximumHeight = 220.0f;
static const CGFloat TGPollMediaMinimumHeight = 80.0f;

typedef enum {
    TGPollDecorationRadio = 0,
    TGPollDecorationCheckbox,
    TGPollDecorationSeparator,
    TGPollDecorationBar,
    TGPollDecorationBadge,
    TGPollDecorationTimerRing,
    TGPollDecorationBulb,
    TGPollDecorationPlus,
    TGPollDecorationUnreadDot
} TGPollDecorationKind;

@interface TGPollDecoration : NSObject

@property (nonatomic) TGPollDecorationKind kind;
@property (nonatomic) CGRect rect;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) bool selected;
@property (nonatomic) bool cross;
@property (nonatomic) bool dimmed;
@property (nonatomic) CGFloat fraction;

@end

@implementation TGPollDecoration

- (TGPollDecoration *)snapshot
{
    TGPollDecoration *copy = [[TGPollDecoration alloc] init];
    copy.kind = _kind;
    copy.rect = _rect;
    copy.color = _color;
    copy.selected = _selected;
    copy.cross = _cross;
    copy.dimmed = _dimmed;
    copy.fraction = _fraction;
    return copy;
}

@end

@interface TGPollHitRegion : NSObject

@property (nonatomic) CGRect rect;
@property (nonatomic, strong) NSString *action;
@property (nonatomic, strong) id payload;

@end

@implementation TGPollHitRegion

@end

static UIColor *TGPollLighterColor(UIColor *color, CGFloat amount)
{
    CGFloat red = 0.0f, green = 0.0f, blue = 0.0f, alpha = 1.0f;
    const CGFloat *components = CGColorGetComponents(color.CGColor);
    size_t count = CGColorGetNumberOfComponents(color.CGColor);
    if (components == NULL)
        return color;
    if (count >= 4)
    {
        red = components[0];
        green = components[1];
        blue = components[2];
        alpha = components[3];
    }
    else if (count >= 2)
    {
        red = green = blue = components[0];
        alpha = components[1];
    }
    return [UIColor colorWithRed:red + (1.0f - red) * amount green:green + (1.0f - green) * amount blue:blue + (1.0f - blue) * amount alpha:alpha];
}

static void TGPollDrawCheckmark(CGContextRef context, CGRect rect, UIColor *color, CGFloat lineWidth)
{
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, lineWidth);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, rect.origin.x + rect.size.width * 0.28f, rect.origin.y + rect.size.height * 0.52f);
    CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.44f, rect.origin.y + rect.size.height * 0.68f);
    CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.74f, rect.origin.y + rect.size.height * 0.34f);
    CGContextStrokePath(context);
}

static void TGPollDrawCross(CGContextRef context, CGRect rect, UIColor *color, CGFloat lineWidth)
{
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, lineWidth);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, rect.origin.x + rect.size.width * 0.33f, rect.origin.y + rect.size.height * 0.33f);
    CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.67f, rect.origin.y + rect.size.height * 0.67f);
    CGContextMoveToPoint(context, rect.origin.x + rect.size.width * 0.67f, rect.origin.y + rect.size.height * 0.33f);
    CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.33f, rect.origin.y + rect.size.height * 0.67f);
    CGContextStrokePath(context);
}

static void TGPollDrawBulb(CGContextRef context, CGRect rect, UIColor *color)
{
    CGFloat width = rect.size.width;
    CGFloat height = rect.size.height;
    CGFloat lineWidth = 1.5f;
    CGFloat radius = width * 0.3f;
    CGPoint center = CGPointMake(CGRectGetMidX(rect), rect.origin.y + height * 0.4f);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, lineWidth);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextBeginPath(context);
    CGContextAddArc(context, center.x, center.y, radius, (CGFloat)(M_PI * 0.72), (CGFloat)(M_PI * 0.28), 0);
    CGContextAddLineToPoint(context, center.x + radius * 0.45f, rect.origin.y + height * 0.76f);
    CGContextAddLineToPoint(context, center.x - radius * 0.45f, rect.origin.y + height * 0.76f);
    CGContextClosePath(context);
    CGContextStrokePath(context);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, center.x - radius * 0.4f, rect.origin.y + height * 0.88f);
    CGContextAddLineToPoint(context, center.x + radius * 0.4f, rect.origin.y + height * 0.88f);
    CGContextStrokePath(context);
}

static NSArray *TGPollPercents(NSArray *counts, int32_t total, bool normalize)
{
    NSMutableArray *percents = [[NSMutableArray alloc] initWithCapacity:counts.count];
    if (total <= 0)
    {
        for (NSUInteger index = 0; index < counts.count; index++)
            [percents addObject:@0];
        return percents;
    }

    NSMutableArray *remainders = [[NSMutableArray alloc] initWithCapacity:counts.count];
    int32_t sum = 0;
    for (NSNumber *count in counts)
    {
        double exact = (double)[count intValue] * 100.0 / (double)total;
        int32_t value = normalize ? (int32_t)floor(exact) : (int32_t)lround(exact);
        sum += value;
        [percents addObject:@(value)];
        [remainders addObject:@(exact - floor(exact))];
    }

    if (normalize)
    {
        int32_t remaining = 100 - sum;
        while (remaining > 0)
        {
            NSInteger bestIndex = -1;
            double bestRemainder = 0.0;
            for (NSUInteger index = 0; index < remainders.count; index++)
            {
                double remainder = [remainders[index] doubleValue];
                if ([counts[index] intValue] > 0 && remainder > bestRemainder)
                {
                    bestRemainder = remainder;
                    bestIndex = (NSInteger)index;
                }
            }
            if (bestIndex < 0)
                break;
            percents[(NSUInteger)bestIndex] = @([percents[(NSUInteger)bestIndex] intValue] + 1);
            remainders[(NSUInteger)bestIndex] = @0.0;
            remaining--;
        }
    }
    return percents;
}

static TGRichMessageText *TGPollRichTextWrapped(TGRichMessageTextKind kind, NSString *string, TGRichMessageText *text)
{
    return [[TGRichMessageText alloc] initWithKind:kind string:string texts:@[text] identifier:0 value:0 flags:0 size:CGSizeZero button:nil];
}

static TGRichMessageText *TGPollRichText(NSString *string, NSArray *entities)
{
    NSUInteger length = string.length;
    if (length == 0)
        return [TGRichMessageText plainText:@" "];
    if (entities.count == 0)
        return [TGRichMessageText plainText:string];

    NSMutableArray *validEntities = [[NSMutableArray alloc] initWithCapacity:entities.count];
    NSMutableIndexSet *boundaries = [[NSMutableIndexSet alloc] init];
    [boundaries addIndex:0];
    [boundaries addIndex:length];
    for (TGMessageEntity *entity in entities)
    {
        NSRange range = entity.range;
        if (range.location >= length || range.length == 0)
            continue;
        if (NSMaxRange(range) > length)
            range.length = length - range.location;
        [validEntities addObject:@[entity, [NSValue valueWithRange:range]]];
        [boundaries addIndex:range.location];
        [boundaries addIndex:NSMaxRange(range)];
    }
    if (validEntities.count == 0)
        return [TGRichMessageText plainText:string];

    NSMutableArray *segments = [[NSMutableArray alloc] init];
    NSUInteger start = NSNotFound;
    for (NSUInteger boundary = [boundaries firstIndex]; boundary != NSNotFound; boundary = [boundaries indexGreaterThanIndex:boundary])
    {
        if (start != NSNotFound && boundary > start)
        {
            NSRange segmentRange = NSMakeRange(start, boundary - start);
            NSString *substring = [string substringWithRange:segmentRange];
            TGRichMessageText *text = [TGRichMessageText plainText:substring];
            int64_t emojiId = 0;
            bool bold = false, italic = false, underline = false, strike = false, fixed = false, spoiler = false;
            NSString *link = nil;
            for (NSArray *pair in validEntities)
            {
                NSRange range = [pair[1] rangeValue];
                if (segmentRange.location < range.location || NSMaxRange(segmentRange) > NSMaxRange(range))
                    continue;
                TGMessageEntity *entity = pair[0];
                if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
                    emojiId = ((TGMessageEntityCustomEmoji *)entity).documentId;
                else if ([entity isKindOfClass:[TGMessageEntityBold class]])
                    bold = true;
                else if ([entity isKindOfClass:[TGMessageEntityItalic class]])
                    italic = true;
                else if ([entity isKindOfClass:[TGMessageEntityUnderline class]])
                    underline = true;
                else if ([entity isKindOfClass:[TGMessageEntityStrikethrough class]])
                    strike = true;
                else if ([entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]])
                    fixed = true;
                else if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
                    spoiler = true;
                else if ([entity isKindOfClass:[TGMessageEntityTextUrl class]])
                    link = ((TGMessageEntityTextUrl *)entity).url;
                else if ([entity isKindOfClass:[TGMessageEntityUrl class]] && link == nil)
                    link = [string substringWithRange:range];
            }
            if (emojiId != 0)
                text = [[TGRichMessageText alloc] initWithKind:TGRichMessageTextKindCustomEmoji string:substring texts:nil identifier:emojiId value:0 flags:0 size:CGSizeZero button:nil];
            if (bold)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindBold text:text];
            if (italic)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindItalic text:text];
            if (underline)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindUnderline text:text];
            if (strike)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindStrike text:text];
            if (fixed)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindFixed text:text];
            if (spoiler)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindSpoiler text:text];
            if (link.length != 0)
                text = TGPollRichTextWrapped(TGRichMessageTextKindUrl, link, text);
            [segments addObject:text];
        }
        start = boundary;
    }
    if (segments.count == 1)
        return segments[0];
    return [[TGRichMessageText alloc] initWithKind:TGRichMessageTextKindConcat string:nil texts:segments identifier:0 value:0 flags:0 size:CGSizeZero button:nil];
}

static bool TGPollEntitiesContainSpoiler(NSArray *entities)
{
    for (TGMessageEntity *entity in entities)
    {
        if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
            return true;
    }
    return false;
}

static NSString *TGPollRemainingTimeString(int32_t duration)
{
    int32_t hours = duration / 3600;
    int32_t minutes = (duration / 60) % 60;
    int32_t seconds = duration % 60;
    if (hours > 0)
        return [[NSString alloc] initWithFormat:@"%d:%02d:%02d", hours, minutes, seconds];
    return [[NSString alloc] initWithFormat:@"%d:%02d", minutes, seconds];
}

@interface TGPollAvatarsView : TGModernColorView
{
    NSMutableArray *_avatarViews;
}

- (void)setRepliers:(NSArray *)repliers presentation:(TGPresentation *)presentation;

@end

@implementation TGPollAvatarsView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        _avatarViews = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)setRepliers:(NSArray *)repliers presentation:(TGPresentation *)presentation
{
    NSUInteger count = MIN(repliers.count, TGPollAvatarLimit);
    UIImage *placeholder = [presentation.images avatarPlaceholderWithDiameter:TGPollAvatarSize];
    NSString *filter = [[NSString alloc] initWithFormat:@"scale:%dx%d", (int)TGPollAvatarSize, (int)TGPollAvatarSize];
    while (_avatarViews.count < count)
    {
        TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGPollAvatarSize, TGPollAvatarSize)];
        avatarView.userInteractionEnabled = false;
        avatarView.clipsToBounds = true;
        avatarView.layer.cornerRadius = TGPollAvatarSize / 2.0f;
        [avatarView setSingleFontSize:8.0f doubleFontSize:7.0f useBoldFont:true];
        [self insertSubview:avatarView atIndex:0];
        [_avatarViews addObject:avatarView];
    }
    for (NSUInteger index = 0; index < _avatarViews.count; index++)
    {
        TGLetteredAvatarView *avatarView = _avatarViews[index];
        avatarView.hidden = index >= count;
        if (index >= count)
            continue;
        avatarView.frame = CGRectMake(index * TGPollAvatarStep, 0.0f, TGPollAvatarSize, TGPollAvatarSize);
        TGMessageCommentsFooterReplier *replier = repliers[index];
        if (replier.avatarUrl.length != 0)
        {
            if (![avatarView.currentUrl isEqualToString:replier.avatarUrl])
                [avatarView loadImage:replier.avatarUrl filter:filter placeholder:placeholder];
        }
        else if (replier.isUser)
            [avatarView loadUserPlaceholderWithSize:CGSizeMake(TGPollAvatarSize, TGPollAvatarSize) uid:replier.peerId firstName:replier.firstName lastName:replier.lastName placeholder:placeholder];
        else
            [avatarView loadGroupPlaceholderWithSize:CGSizeMake(TGPollAvatarSize, TGPollAvatarSize) conversationId:replier.peerId title:replier.firstName placeholder:placeholder];
    }
}

@end

@interface TGPollAvatarsViewModel : TGModernViewModel

@property (nonatomic, strong) NSArray *repliers;
@property (nonatomic, strong) TGPresentation *presentation;

+ (CGFloat)widthForCount:(NSUInteger)count;

@end

@implementation TGPollAvatarsViewModel

+ (CGFloat)widthForCount:(NSUInteger)count
{
    NSUInteger visible = MIN(count, TGPollAvatarLimit);
    if (visible == 0)
        return 0.0f;
    return TGPollAvatarSize + (visible - 1) * TGPollAvatarStep;
}

- (Class)viewClass
{
    return [TGPollAvatarsView class];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    [(TGPollAvatarsView *)[self boundView] setRepliers:_repliers presentation:_presentation];
}

- (void)drawInContext:(CGContextRef)__unused context
{
}

@end

@interface TGPollDecorationViewModel : TGModernViewModel
{
    TGRichMessageTheme *_theme;
}

@property (nonatomic, strong) NSArray *decorations;
@property (nonatomic) CGFloat barProgress;

- (instancetype)initWithTheme:(TGRichMessageTheme *)theme;

@end

@implementation TGPollDecorationViewModel

- (instancetype)initWithTheme:(TGRichMessageTheme *)theme
{
    self = [super init];
    if (self != nil)
    {
        _theme = theme;
        _barProgress = 1.0f;
        self.hasNoView = true;
    }
    return self;
}

static void TGPollDecorationDrawOperation(CGContextRef context, TGModernDrawingOperation *operation)
{
    [(TGPollDecorationViewModel *)operation.object drawInContext:context];
}

- (bool)recordDrawing:(TGModernDrawingRecording *)recording
{
    if (self.hidden || self.alpha < FLT_EPSILON)
        return true;
    TGPollDecorationViewModel *snapshot = [[TGPollDecorationViewModel alloc] initWithTheme:_theme];
    NSMutableArray *decorations = [[NSMutableArray alloc] initWithCapacity:_decorations.count];
    for (TGPollDecoration *decoration in _decorations)
        [decorations addObject:[decoration snapshot]];
    snapshot.decorations = [decorations copy];
    snapshot.barProgress = _barProgress;
    [recording addOperationWithFunction:&TGPollDecorationDrawOperation rect:self.bounds object:snapshot secondaryObject:nil color:nil size:CGSizeZero value:_barProgress flags:0];
    return true;
}

- (void)drawInContext:(CGContextRef)context
{
    if (self.hidden || self.alpha < FLT_EPSILON)
        return;

    CGRect clip = CGContextGetClipBoundingBox(context);
    for (TGPollDecoration *decoration in _decorations)
    {
        if (!CGRectIntersectsRect(CGRectInset(decoration.rect, -4.0f, -4.0f), clip))
            continue;
        CGContextSaveGState(context);
        if (_theme.branded && _theme.shadowColor != nil && decoration.kind != TGPollDecorationSeparator)
            CGContextSetShadowWithColor(context, _theme.shadowOffset, 0.0f, _theme.shadowColor.CGColor);
        if (decoration.dimmed)
            CGContextSetAlpha(context, 0.5f);
        [self drawDecoration:decoration context:context];
        CGContextRestoreGState(context);
    }
}

- (void)drawDecoration:(TGPollDecoration *)decoration context:(CGContextRef)context
{
    CGRect rect = decoration.rect;
    UIColor *color = decoration.color;
    switch (decoration.kind)
    {
        case TGPollDecorationRadio:
        case TGPollDecorationCheckbox:
        {
            bool square = decoration.kind == TGPollDecorationCheckbox;
            CGFloat cornerRadius = 5.0f;
            if (decoration.selected)
            {
                CGContextSetFillColorWithColor(context, color.CGColor);
                if (square)
                {
                    CGContextBeginPath(context);
                    OGPlatformAddRoundedRectPath(context, rect, cornerRadius);
                    CGContextFillPath(context);
                }
                else
                    CGContextFillEllipseInRect(context, rect);
                CGContextSetShadowWithColor(context, CGSizeZero, 0.0f, NULL);
                TGPollDrawCheckmark(context, rect, [UIColor whiteColor], 1.5f);
            }
            else
            {
                CGFloat lineWidth = 1.0f;
                CGRect strokeRect = CGRectInset(rect, lineWidth / 2.0f, lineWidth / 2.0f);
                CGContextSetStrokeColorWithColor(context, color.CGColor);
                CGContextSetLineWidth(context, lineWidth);
                if (square)
                {
                    CGContextBeginPath(context);
                    OGPlatformAddRoundedRectPath(context, strokeRect, cornerRadius);
                    CGContextStrokePath(context);
                }
                else
                    CGContextStrokeEllipseInRect(context, strokeRect);
            }
            break;
        }
        case TGPollDecorationSeparator:
        {
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextFillRect(context, rect);
            if (_theme.branded && _theme.shadowColor != nil)
            {
                CGContextSetFillColorWithColor(context, _theme.shadowColor.CGColor);
                CGContextFillRect(context, CGRectOffset(rect, 0.0f, rect.size.height));
            }
            break;
        }
        case TGPollDecorationBar:
        {
            CGFloat radius = rect.size.height / 2.0f;
            rect.size.width = MAX(rect.size.height, CGFloor(rect.size.width * _barProgress));
            if (_theme.branded)
            {
                CGContextBeginPath(context);
                OGPlatformAddRoundedRectPath(context, rect, radius);
                CGContextSetFillColorWithColor(context, color.CGColor);
                CGContextFillPath(context);
                CGContextSetShadowWithColor(context, CGSizeZero, 0.0f, NULL);
                CGContextBeginPath(context);
                OGPlatformAddRoundedRectPath(context, rect, radius);
                CGContextClip(context);
                OGPlatformDrawVerticalGradient(context, rect, TGPollLighterColor(color, 0.35f), color);
            }
            else
            {
                CGContextBeginPath(context);
                OGPlatformAddRoundedRectPath(context, rect, radius);
                CGContextSetFillColorWithColor(context, color.CGColor);
                CGContextFillPath(context);
            }
            break;
        }
        case TGPollDecorationBadge:
        {
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextFillEllipseInRect(context, rect);
            CGContextSetShadowWithColor(context, CGSizeZero, 0.0f, NULL);
            if (decoration.cross)
                TGPollDrawCross(context, rect, [UIColor whiteColor], 1.5f);
            else
                TGPollDrawCheckmark(context, rect, [UIColor whiteColor], 1.5f);
            break;
        }
        case TGPollDecorationTimerRing:
        {
            CGFloat lineWidth = 1.5f;
            CGFloat radius = MIN(rect.size.width, rect.size.height) / 2.0f - lineWidth / 2.0f;
            CGFloat fraction = MAX(0.0f, MIN(1.0f, decoration.fraction));
            CGContextSetStrokeColorWithColor(context, color.CGColor);
            CGContextSetLineWidth(context, lineWidth);
            CGContextSetLineCap(context, kCGLineCapRound);
            CGContextBeginPath(context);
            CGContextAddArc(context, CGRectGetMidX(rect), CGRectGetMidY(rect), radius, (CGFloat)(-M_PI_2), (CGFloat)(-M_PI_2 + 2.0 * M_PI * fraction), 0);
            CGContextStrokePath(context);
            break;
        }
        case TGPollDecorationBulb:
        {
            TGPollDrawBulb(context, rect, color);
            break;
        }
        case TGPollDecorationPlus:
        {
            CGFloat lineWidth = 1.5f;
            CGContextSetStrokeColorWithColor(context, color.CGColor);
            CGContextSetLineWidth(context, lineWidth);
            CGContextSetLineCap(context, kCGLineCapRound);
            CGContextStrokeEllipseInRect(context, CGRectInset(rect, lineWidth / 2.0f, lineWidth / 2.0f));
            CGContextBeginPath(context);
            CGContextMoveToPoint(context, CGRectGetMidX(rect), rect.origin.y + rect.size.height * 0.3f);
            CGContextAddLineToPoint(context, CGRectGetMidX(rect), rect.origin.y + rect.size.height * 0.7f);
            CGContextMoveToPoint(context, rect.origin.x + rect.size.width * 0.3f, CGRectGetMidY(rect));
            CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.7f, CGRectGetMidY(rect));
            CGContextStrokePath(context);
            break;
        }
        case TGPollDecorationUnreadDot:
        {
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextFillEllipseInRect(context, rect);
            break;
        }
    }
}

@end

typedef enum {
    TGPollFooterVoters = 0,
    TGPollFooterVote,
    TGPollFooterViewResults,
    TGPollFooterTogglePreview
} TGPollFooterMode;

@interface TGPollMessageViewModel ()
{
    TGPollMediaAttachment *_poll;
    int64_t _peerId;
    int32_t _messageDate;
    bool _forwarded;
    TGPollMessageViewState *_state;
    NSString *_displaySignature;

    TGRichMessageTheme *_theme;
    TGRichMessageTextEnvironment *_environment;
    NSSet *_inlineImageKeys;
    TGModernViewModel *_container;
    TGPollDecorationViewModel *_decorationModel;

    NSArray *_orderedAnswers;
    TGModernTextViewModel *_questionModel;
    TGModernTextViewModel *_subtitleModel;
    TGModernTextViewModel *_timerModel;
    NSArray *_optionModels;
    NSArray *_percentModels;
    TGModernTextViewModel *_addOptionModel;
    TGModernTextViewModel *_solutionModel;
    TGModernTextViewModel *_footerModel;
    TGModernTextViewModel *_deadlineModel;

    TGPollAvatarsViewModel *_headerAvatarsModel;
    NSArray *_optionAvatarModels;
    TGSignalImageViewModel *_attachedMediaModel;
    NSArray *_optionMediaModels;
    TGSignalImageViewModel *_solutionMediaModel;
    NSMutableArray *_galleryMedias;
    NSMutableArray *_mediaModels;
    NSMutableArray *_mediaGalleryIndices;
    NSMutableArray *_overlayModels;
    __weak UIView *_overlayContainer;
    CGPoint _overlayOffset;
    __weak TGModernViewStorage *_viewStorage;

    bool _closed;
    bool _voted;
    bool _restricted;
    NSArray *_restrictionCountries;
    bool _countryRestricted;
    bool _previewing;
    bool _showResults;
    bool _interactive;
    bool _displayAddOption;
    bool _hasSpoilers;
    bool _solutionAvailable;
    bool _solutionExpanded;
    bool _quizTimerVisible;
    int32_t _deadline;
    TGPollFooterMode _footerMode;
    bool _footerEnabled;
    NSArray *_selectedOptions;
    NSArray *_optionCounts;
    int32_t _maxOptionCount;

    NSMutableArray *_hitRegions;
    CGFloat _layoutWidth;
    CGFloat _contentHeight;
    bool _layoutValid;
    bool _resultsRequested;
    bool _bound;

    NSTimer *_tickTimer;
    NSTimer *_animationTimer;
    CFAbsoluteTime _animationStartTime;
    TGPollDecoration *_timerRing;

    NSArray *_currentSelectionViews;
}

@end

@implementation TGPollMessageViewModel

- (instancetype)initWithMessage:(TGMessage *)message poll:(TGPollMediaAttachment *)poll authorPeer:(id)authorPeer viaUser:(TGUser *)viaUser context:(TGModernViewContext *)context
{
    self = [super initWithMessage:message authorPeer:authorPeer viaUser:viaUser context:context];
    if (self != nil)
    {
        _authorPeerId = message.fromUid;
        _peerId = message.cid;
        _poll = poll;
        [self readMessageProperties:message];
        _state = [context pollStateForMessageId:message.mid peerId:message.cid];
        _theme = [[TGRichMessageTheme alloc] initWithContext:context incoming:_incomingAppearance];
        _overlayModels = [[NSMutableArray alloc] init];
        [TGPollSignals registerPollId:poll.pollId peerId:message.cid messageId:message.mid];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(inlineImageLoaded:) name:TGRichMessageInlineImageLoadedNotification object:nil];
        [self rebuildWithViewStorage:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
    [_tickTimer invalidate];
    [_animationTimer invalidate];
}

- (void)readMessageProperties:(TGMessage *)message
{
    _messageDate = (int32_t)message.date;
    _forwarded = false;
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
        {
            _forwarded = true;
            int32_t forwardDate = ((TGForwardedMessageMediaAttachment *)attachment).forwardDate;
            if (forwardDate > 0)
                _messageDate = forwardDate;
            break;
        }
    }
}

- (void)inlineImageLoaded:(NSNotification *)notification
{
    NSString *key = notification.userInfo[@"key"];
    NSSet *keys = _inlineImageKeys;
    if (key == nil || ![keys containsObject:key])
        return;
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

#pragma mark - State

- (int32_t)currentTime
{
    return (int32_t)OGRemoteClockTime();
}

- (bool)isCloudMessage
{
    return _mid > 0 && _mid < TGMessageLocalMidBaseline;
}

- (bool)isVotingRestrictedByCountry
{
    NSArray *countries = _poll.countries;
    if (countries.count == 0 || [_poll creator])
        return false;
    if (countries == _restrictionCountries)
        return _countryRestricted;
    _restrictionCountries = countries;
    _countryRestricted = false;
    NSString *accountCountryId = [TGLoginCountriesController countryIdByPhoneNumber:[TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId].phoneNumber];
    if (accountCountryId.length == 0)
        return false;
    for (NSString *countryId in countries)
    {
        if ([countryId isKindOfClass:[NSString class]] && [countryId caseInsensitiveCompare:accountCountryId] == NSOrderedSame)
            return false;
    }
    _countryRestricted = true;
    return _countryRestricted;
}

- (bool)isVotingRestricted
{
    if ([self isVotingRestrictedByCountry])
        return true;
    if (![_poll subscribersOnly])
        return false;
    TGConversation *conversation = _context.conversation;
    return conversation != nil && conversation.isChannel && (conversation.leftChat || conversation.kickedFromChat);
}

- (bool)hasUnreadVotes
{
    return [self isCloudMessage] && [_poll creator] && _poll.results.unreadVotes == TGPollUnreadVotesPresent;
}

- (TGPollMessageViewState *)stateWithSelectedOptions:(NSArray *)selectedOptions voting:(bool)voting previewingResults:(bool)previewingResults solutionToggled:(bool)solutionToggled spoilersRevealed:(bool)spoilersRevealed
{
    return [[TGPollMessageViewState alloc] initWithSelectedOptions:selectedOptions voting:voting previewingResults:previewingResults solutionToggled:solutionToggled spoilersRevealed:spoilersRevealed];
}

- (bool)answeredIncorrectly
{
    if (![_poll quiz] || !_voted)
        return false;
    for (TGPollAnswerVoters *voters in _poll.results.voters)
    {
        if (voters.chosen && !voters.correct)
            return true;
    }
    return false;
}

- (NSString *)displaySignature
{
    int32_t time = [self currentTime];
    int32_t deadline = [_poll deadlineWithMessageDate:_messageDate];
    bool closed = [_poll closed] || (deadline != 0 && time >= deadline);
    NSMutableString *signature = [[NSMutableString alloc] initWithFormat:@"%d|%d|%d|%@|%lu|%d|%d|%d|%d|%d", _mid, _poll.flags, closed ? 1 : 0, _poll.question, (unsigned long)_poll.questionEntities.count, _poll.results.totalVoters, _poll.results.voters != nil ? 1 : 0, deadline, [self isVotingRestricted] ? 1 : 0, _context.isBot ? 1 : 0];
    for (TGPollAnswer *answer in _poll.answers)
    {
        TGPollAnswerVoters *voters = [_poll.results votersForOption:answer.option];
        [signature appendFormat:@"|%@:%lu:%d:%d:%d:%d:%@", answer.text, (unsigned long)answer.entities.count, voters.hasVoters ? voters.voters : -1, voters.chosen ? 1 : 0, voters.correct ? 1 : 0, answer.media != nil ? 1 : 0, [voters.recentVoterIds componentsJoinedByString:@","] ?: @""];
    }
    [signature appendFormat:@"|r%@|m%d%d", [_poll.results.recentVoterIds componentsJoinedByString:@","] ?: @"", _poll.attachedMedia != nil ? 1 : 0, _poll.results.solutionMedia != nil ? 1 : 0];
    for (NSData *option in _state.selectedOptions)
        [signature appendFormat:@"|s%@", option];
    [signature appendFormat:@"|u%d", [self hasUnreadVotes] ? 1 : 0];
    [signature appendFormat:@"|%d%d%d%d|%@|%lu", _state.voting ? 1 : 0, _state.previewingResults ? 1 : 0, _state.solutionToggled ? 1 : 0, _state.spoilersRevealed ? 1 : 0, _poll.results.solution ?: @"", (unsigned long)_poll.results.solutionEntities.count];
    return signature;
}

- (TGModernTextViewModel *)textModelWithString:(NSString *)string size:(CGFloat)size bold:(bool)bold colorKind:(TGRichMessageColorKind)colorKind alignment:(NSTextAlignment)alignment maxNumberOfLines:(NSUInteger)maxNumberOfLines
{
    TGRichMessageTextStyle *style = [TGRichMessageTextStyle styleWithSize:size];
    style.bold = bold;
    style.colorKind = colorKind;
    style.alignment = alignment;
    style.maxNumberOfLines = maxNumberOfLines;
    return [_environment textModelWithString:string.length != 0 ? string : @" " style:style];
}

- (TGModernTextViewModel *)textModelWithString:(NSString *)string entities:(NSArray *)entities size:(CGFloat)size bold:(bool)bold colorKind:(TGRichMessageColorKind)colorKind
{
    if (entities.count == 0)
        return [self textModelWithString:string size:size bold:bold colorKind:colorKind alignment:NSTextAlignmentLeft maxNumberOfLines:0];
    TGRichMessageTextStyle *style = [TGRichMessageTextStyle styleWithSize:size];
    style.bold = bold;
    style.colorKind = colorKind;
    style.alignment = NSTextAlignmentLeft;
    return [_environment textModelWithText:TGPollRichText(string, entities) style:style anchors:nil];
}

- (NSString *)subtitleText
{
    if (_closed)
        return TGLocalized(@"MessagePoll.LabelClosed");
    if ([_poll quiz])
        return [_poll publicVoters] ? TGLocalized(@"MessagePoll.LabelQuiz") : TGLocalized(@"MessagePoll.LabelAnonymousQuiz");
    return [_poll publicVoters] ? TGLocalized(@"MessagePoll.LabelPoll") : TGLocalized(@"MessagePoll.LabelAnonymous");
}

- (int32_t)totalVoters
{
    return [_poll.results effectiveTotalVoters];
}

- (NSString *)votersText
{
    int32_t total = [self totalVoters];
    if (total <= 0)
        return [_poll quiz] ? TGLocalized(@"MessagePoll.QuizNoUsers") : TGLocalized(@"MessagePoll.NoVotes");
    return [effectiveLocalization() getPluralized:[_poll quiz] ? @"MessagePoll.QuizCount" : @"MessagePoll.VotedCount" count:total];
}

- (NSString *)deadlineTextAtTime:(int32_t)time
{
    int32_t remaining = MAX(0, _deadline - time);
    bool results = [_poll hideResultsUntilClose];
    int32_t days = remaining / (24 * 60 * 60);
    if (days > 0)
        return [effectiveLocalization() getPluralized:results ? @"MessagePoll.ResultsInDays" : @"MessagePoll.EndsInDays" count:days];
    return [[NSString alloc] initWithFormat:TGLocalized(results ? @"MessagePoll.ResultsIn" : @"MessagePoll.EndsIn"), TGPollRemainingTimeString(remaining)];
}

- (void)resolveState
{
    int32_t time = [self currentTime];
    _deadline = [self isCloudMessage] ? [_poll deadlineWithMessageDate:_messageDate] : 0;
    _closed = [_poll closed] || (_deadline != 0 && time >= _deadline);
    _voted = [_poll hasVoted];
    _restricted = !_closed && [self isVotingRestricted];
    bool resultsFirst = false;
    if (!_closed && !_voted && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesPollResultsFirst])
    {
        for (TGPollAnswerVoters *answerVoters in _poll.results.voters)
        {
            if (answerVoters.hasVoters)
            {
                resultsFirst = true;
                break;
            }
        }
    }
    _previewing = !_closed && !_voted && (_state.previewingResults != resultsFirst);
    _orderedAnswers = [_poll answersShuffledForUserId:TGTelegraphInstance.clientUserId];

    NSArray *voters = _poll.results.voters;
    if (voters == nil && _closed)
        voters = @[];
    bool revealCounts = voters != nil && (_voted || _closed || _previewing || _restricted);

    NSMutableArray *counts = [[NSMutableArray alloc] initWithCapacity:_orderedAnswers.count];
    _maxOptionCount = 0;
    bool hasAnyCount = false;
    for (TGPollAnswer *answer in _orderedAnswers)
    {
        TGPollAnswerVoters *answerVoters = revealCounts ? [_poll.results votersForOption:answer.option] : nil;
        if (answerVoters != nil && answerVoters.hasVoters)
        {
            [counts addObject:@(answerVoters.voters)];
            _maxOptionCount = MAX(_maxOptionCount, answerVoters.voters);
            hasAnyCount = true;
        }
        else if (_closed || _restricted)
        {
            [counts addObject:@0];
            hasAnyCount = true;
        }
        else
            [counts addObject:[NSNull null]];
    }
    _optionCounts = counts;
    _showResults = hasAnyCount;

    bool cloud = [self isCloudMessage];
    _interactive = !_showResults && !_voted && !_closed && !_restricted && !_state.voting && cloud;
    _selectedOptions = _voted ? [_poll chosenOptions] : (_state.selectedOptions ?: @[]);

    bool multiple = [_poll multipleChoice];
    bool creatorCanView = ![_poll hideResultsUntilClose] && [_poll creator];
    int32_t total = [self totalVoters];
    bool hasAnyVotes = !_closed && total != 0;
    bool hasResults = false;
    if (_closed)
        hasResults = total != 0;
    else if (hasAnyVotes)
    {
        for (TGPollAnswerVoters *answerVoters in _poll.results.voters)
        {
            if (answerVoters.chosen)
            {
                hasResults = answerVoters.hasVoters;
                break;
            }
        }
    }

    bool hasSelectedOptions = !_voted && _selectedOptions.count != 0;
    _footerMode = TGPollFooterVoters;
    _footerEnabled = false;
    if (resultsFirst && !_closed && !_voted && !_restricted && cloud && hasAnyVotes)
    {
        _footerMode = TGPollFooterTogglePreview;
        _footerEnabled = true;
    }
    else if (multiple && !_closed && !_voted && !_restricted && !_previewing && cloud && (!creatorCanView || hasSelectedOptions || !hasAnyVotes))
    {
        _footerMode = TGPollFooterVote;
        _footerEnabled = hasSelectedOptions && !_state.voting;
    }
    else if (!_context.isBot && cloud)
    {
        if ([_poll publicVoters])
        {
            if (hasResults || (creatorCanView && hasAnyVotes))
            {
                _footerMode = TGPollFooterViewResults;
                _footerEnabled = true;
            }
        }
        else if ((creatorCanView || resultsFirst) && hasAnyVotes && !_voted && !_closed)
        {
            _footerMode = TGPollFooterTogglePreview;
            _footerEnabled = true;
        }
    }

    _displayAddOption = [_poll openAnswers] && !_closed && !_restricted && cloud && !_forwarded && _poll.answers.count < TGPollMaximumAnswers;
    _solutionAvailable = [_poll quiz] && _poll.results.solution.length != 0 && (_closed || _voted);
    _solutionExpanded = _solutionAvailable && ([self answeredIncorrectly] != _state.solutionToggled);
    _quizTimerVisible = [_poll quiz] && _deadline != 0 && !_closed && !_voted;

    _hasSpoilers = TGPollEntitiesContainSpoiler(_poll.questionEntities) || TGPollEntitiesContainSpoiler(_poll.results.solutionEntities);
    if (!_hasSpoilers)
    {
        for (TGPollAnswer *answer in _poll.answers)
        {
            if (TGPollEntitiesContainSpoiler(answer.entities))
            {
                _hasSpoilers = true;
                break;
            }
        }
    }
}

- (NSString *)footerText
{
    switch (_footerMode)
    {
        case TGPollFooterVote:
            return TGLocalized(@"MessagePoll.SubmitVote");
        case TGPollFooterViewResults:
        {
            int32_t total = [self totalVoters];
            if (total > 0)
                return [[NSString alloc] initWithFormat:TGLocalized(@"MessagePoll.ViewVotes"), [TGStringUtils stringWithLocalizedNumber:total]];
            return TGLocalized(@"MessagePoll.ViewResults");
        }
        case TGPollFooterTogglePreview:
            return _previewing ? TGLocalized(@"MessagePoll.BackToVote") : TGLocalized(@"MessagePoll.ViewResults");
        case TGPollFooterVoters:
            break;
    }
    return [self votersText];
}

- (TGPollAvatarsViewModel *)avatarsModelWithPeerIds:(NSArray *)peerIds
{
    if (peerIds.count == 0)
        return nil;
    NSArray *limited = peerIds.count > TGPollAvatarLimit ? [peerIds subarrayWithRange:NSMakeRange(0, TGPollAvatarLimit)] : peerIds;
    NSArray *repliers = [TGMessageCommentsFooterReplier repliersWithPeerIds:limited];
    if (repliers.count == 0)
        return nil;
    TGPollAvatarsViewModel *model = [[TGPollAvatarsViewModel alloc] init];
    model.repliers = repliers;
    model.presentation = _context.presentation;
    model.frame = CGRectMake(0.0f, 0.0f, [TGPollAvatarsViewModel widthForCount:repliers.count], TGPollAvatarSize);
    return model;
}

- (CGSize)dimensionsOfMedia:(TGMediaAttachment *)media
{
    if ([media isKindOfClass:[TGImageMediaAttachment class]])
        return [(TGImageMediaAttachment *)media dimensions];
    if ([media isKindOfClass:[TGVideoMediaAttachment class]])
        return ((TGVideoMediaAttachment *)media).dimensions;
    return CGSizeZero;
}

- (TGSignalImageViewModel *)imageModelForMedia:(TGMediaAttachment *)media cornerRadius:(CGFloat)radius
{
    SSignal *(^generator)(CGSize, void (^)(void *, int, int, int)) = nil;
    NSString *identifier = nil;
    bool opensInGallery = false;
    if ([media isKindOfClass:[TGImageMediaAttachment class]])
    {
        TGImageMediaAttachment *photo = (TGImageMediaAttachment *)media;
        identifier = [[NSString alloc] initWithFormat:@"poll-photo-%lld-%d", photo.imageId, (int)radius];
        opensInGallery = true;
        generator = ^SSignal *(CGSize size, void (^pixelProcessingBlock)(void *, int, int, int))
        {
            return [TGSharedPhotoSignals squarePhotoThumbnail:photo ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:pixelProcessingBlock downloadLargeImage:true placeholder:nil];
        };
    }
    else if ([media isKindOfClass:[TGVideoMediaAttachment class]])
    {
        TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)media;
        identifier = [[NSString alloc] initWithFormat:@"poll-video-%lld-%d", video.videoId, (int)radius];
        opensInGallery = true;
        generator = ^SSignal *(CGSize size, void (^pixelProcessingBlock)(void *, int, int, int))
        {
            return [TGSharedVideoSignals squareVideoThumbnail:video ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:pixelProcessingBlock];
        };
    }
    else if ([media isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)media;
        identifier = [[NSString alloc] initWithFormat:@"poll-document-%lld-%d", document.documentId, (int)radius];
        generator = ^SSignal *(CGSize size, void (^pixelProcessingBlock)(void *, int, int, int))
        {
            return [TGSharedFileSignals squareFileThumbnail:document ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:pixelProcessingBlock];
        };
    }
    if (generator == nil)
        return nil;

    TGSignalImageViewModel *model = [[TGSignalImageViewModel alloc] init];
    model.skipDrawInContext = true;
    model.viewUserInteractionDisabled = true;
    model.ignoresInvertColors = true;
    __weak TGSignalImageViewModel *weakModel = model;
    [model setSignalGenerator:^SSignal *
    {
        __strong TGSignalImageViewModel *strongModel = weakModel;
        CGSize size = strongModel == nil ? CGSizeMake(100.0f, 100.0f) : strongModel.frame.size;
        size = CGSizeMake(MAX(1.0f, CGCeil(size.width)), MAX(1.0f, CGCeil(size.height)));
        return generator(size, radius > 0.0f ? [TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:radius] : nil);
    } identifier:identifier];

    [_overlayModels addObject:model];
    [_mediaModels addObject:model];
    if (opensInGallery)
    {
        [_mediaGalleryIndices addObject:@(_galleryMedias.count)];
        [_galleryMedias addObject:[[TGInstantPageMedia alloc] initWithIndex:(NSInteger)_galleryMedias.count media:media groupedId:0]];
    }
    else
        [_mediaGalleryIndices addObject:[NSNull null]];
    return model;
}

- (void)addMediaHitRegionForModel:(TGSignalImageViewModel *)model
{
    NSUInteger index = [_mediaModels indexOfObject:model];
    if (index == NSNotFound || ![_mediaGalleryIndices[index] isKindOfClass:[NSNumber class]])
        return;
    TGPollHitRegion *region = [[TGPollHitRegion alloc] init];
    region.rect = model.frame;
    region.action = @"media";
    region.payload = _mediaGalleryIndices[index];
    [_hitRegions insertObject:region atIndex:0];
}

- (void)unbindOverlayModels
{
    TGModernViewStorage *viewStorage = _viewStorage;
    for (TGModernViewModel *model in _overlayModels)
    {
        if (model.boundView != nil)
            [model unbindView:viewStorage];
    }
}

- (void)rebuildWithViewStorage:(TGModernViewStorage *)viewStorage
{
    [self clearSelection];
    if (viewStorage != nil)
        _viewStorage = viewStorage;
    [self unbindOverlayModels];
    [_overlayModels removeAllObjects];
    if (_container != nil)
        [_contentModel removeSubmodel:_container viewStorage:viewStorage];

    [self resolveState];

    _galleryMedias = [[NSMutableArray alloc] init];
    _mediaModels = [[NSMutableArray alloc] init];
    _mediaGalleryIndices = [[NSMutableArray alloc] init];
    _attachedMediaModel = [self imageModelForMedia:_poll.attachedMedia cornerRadius:8.0f];

    _container = [[TGModernViewModel alloc] init];
    _container.hasNoView = true;
    CGFloat previousProgress = _decorationModel != nil ? _decorationModel.barProgress : 1.0f;
    _decorationModel = [[TGPollDecorationViewModel alloc] initWithTheme:_theme];
    _decorationModel.barProgress = previousProgress;
    [_container addSubmodel:_decorationModel];
    _environment = [[TGRichMessageTextEnvironment alloc] initWithTheme:_theme richMessage:nil spoilersRevealed:_state.spoilersRevealed];

    CGFloat fontSize = _theme.fontSize;
    NSMutableArray *textModels = [[NSMutableArray alloc] init];

    _questionModel = [self textModelWithString:_poll.question entities:_poll.questionEntities size:fontSize bold:true colorKind:TGRichMessageColorPrimary];
    [textModels addObject:_questionModel];
    _subtitleModel = [self textModelWithString:[self subtitleText] size:fontSize - 3.0f bold:false colorKind:TGRichMessageColorSecondary alignment:NSTextAlignmentLeft maxNumberOfLines:1];
    [textModels addObject:_subtitleModel];

    _timerModel = nil;
    if (_quizTimerVisible)
    {
        _timerModel = [self textModelWithString:TGPollRemainingTimeString(MAX(0, _deadline - [self currentTime])) size:fontSize - 3.0f bold:false colorKind:TGRichMessageColorSecondary alignment:NSTextAlignmentRight maxNumberOfLines:1];
        [textModels addObject:_timerModel];
    }

    _headerAvatarsModel = nil;
    if (!_context.isBot && [_poll publicVoters])
        _headerAvatarsModel = [self avatarsModelWithPeerIds:_poll.results.recentVoterIds];
    if (_headerAvatarsModel != nil)
        [_overlayModels addObject:_headerAvatarsModel];

    NSMutableArray *optionModels = [[NSMutableArray alloc] initWithCapacity:_orderedAnswers.count];
    NSMutableArray *optionAvatarModels = [[NSMutableArray alloc] initWithCapacity:_orderedAnswers.count];
    NSMutableArray *optionMediaModels = [[NSMutableArray alloc] initWithCapacity:_orderedAnswers.count];
    for (TGPollAnswer *answer in _orderedAnswers)
    {
        TGModernTextViewModel *model = [self textModelWithString:answer.text entities:answer.entities size:fontSize bold:false colorKind:TGRichMessageColorPrimary];
        [optionModels addObject:model];
        [textModels addObject:model];
        [optionMediaModels addObject:[self imageModelForMedia:answer.media cornerRadius:6.0f] ?: [NSNull null]];

        TGPollAvatarsViewModel *avatarsModel = nil;
        if (_showResults && !_context.isBot && [_poll publicVoters])
            avatarsModel = [self avatarsModelWithPeerIds:[_poll.results votersForOption:answer.option].recentVoterIds];
        if (avatarsModel != nil)
        {
            [optionAvatarModels addObject:avatarsModel];
            [_overlayModels addObject:avatarsModel];
        }
        else
            [optionAvatarModels addObject:[NSNull null]];
    }
    _optionModels = optionModels;
    _optionAvatarModels = optionAvatarModels;
    _optionMediaModels = optionMediaModels;

    NSMutableArray *percentModels = nil;
    if (_showResults)
    {
        NSMutableArray *counts = [[NSMutableArray alloc] initWithCapacity:_optionCounts.count];
        for (id count in _optionCounts)
            [counts addObject:[count isKindOfClass:[NSNumber class]] ? count : @0];
        NSArray *percents = TGPollPercents(counts, [self totalVoters], ![_poll multipleChoice]);
        percentModels = [[NSMutableArray alloc] initWithCapacity:percents.count];
        for (NSNumber *percent in percents)
        {
            TGModernTextViewModel *model = [self textModelWithString:[[NSString alloc] initWithFormat:@"%d%%", [percent intValue]] size:fontSize - 2.0f bold:true colorKind:TGRichMessageColorPrimary alignment:NSTextAlignmentRight maxNumberOfLines:1];
            [percentModels addObject:model];
            [textModels addObject:model];
        }
    }
    _percentModels = percentModels;

    _addOptionModel = nil;
    if (_displayAddOption)
    {
        _addOptionModel = [self textModelWithString:TGLocalized(@"CreatePoll.AddOption") size:fontSize bold:false colorKind:TGRichMessageColorAccent alignment:NSTextAlignmentLeft maxNumberOfLines:1];
        [textModels addObject:_addOptionModel];
    }

    _solutionModel = nil;
    if (_solutionExpanded)
    {
        _solutionModel = [self textModelWithString:_poll.results.solution entities:_poll.results.solutionEntities size:fontSize - 2.0f bold:false colorKind:TGRichMessageColorSecondary];
        [textModels addObject:_solutionModel];
    }
    _solutionMediaModel = _solutionExpanded ? [self imageModelForMedia:_poll.results.solutionMedia cornerRadius:8.0f] : nil;

    if (_footerMode == TGPollFooterVoters)
        _footerModel = [self textModelWithString:[self footerText] size:fontSize - 3.0f bold:false colorKind:TGRichMessageColorSecondary alignment:NSTextAlignmentCenter maxNumberOfLines:1];
    else
        _footerModel = [self textModelWithString:[self footerText] size:fontSize - 1.0f bold:true colorKind:_footerEnabled ? TGRichMessageColorAccent : TGRichMessageColorSecondary alignment:NSTextAlignmentCenter maxNumberOfLines:1];
    [textModels addObject:_footerModel];

    _deadlineModel = nil;
    if (![_poll quiz] && _deadline != 0 && !_closed)
    {
        _deadlineModel = [self textModelWithString:[self deadlineTextAtTime:[self currentTime]] size:fontSize - 3.0f bold:false colorKind:TGRichMessageColorSecondary alignment:NSTextAlignmentCenter maxNumberOfLines:1];
        [textModels addObject:_deadlineModel];
    }

    for (TGModernTextViewModel *model in textModels)
        [_container addSubmodel:model];
    [_contentModel addSubmodel:_container];

    _inlineImageKeys = [_environment.inlineImageKeys copy];
    _displaySignature = [self displaySignature];
    _layoutValid = false;
    _layoutWidth = 0.0f;
    [self updateTimers];
}

#pragma mark - Layout

- (CGSize)layoutTextModel:(TGModernTextViewModel *)model width:(CGFloat)width
{
    [model layoutForContainerSize:CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX)];
    return model.frame.size;
}

- (void)placeTextModel:(TGModernTextViewModel *)model x:(CGFloat)x y:(CGFloat)y width:(CGFloat)width
{
    CGSize size = model.frame.size;
    CGFloat originX = x;
    if (model.alignment == NSTextAlignmentCenter)
        originX = x + CGFloor((width - size.width) / 2.0f);
    else if (model.alignment == NSTextAlignmentRight)
        originX = x + width - size.width;
    model.frame = CGRectMake(originX, y, size.width, size.height);
}

- (CGFloat)lineHeightForFontSize:(CGFloat)size
{
    UIFont *font = [_theme fontWithSize:size bold:false italic:false mono:false];
    return CGCeil(font.ascender - font.descender);
}

- (TGPollDecoration *)addDecoration:(TGPollDecorationKind)kind rect:(CGRect)rect color:(UIColor *)color to:(NSMutableArray *)decorations
{
    TGPollDecoration *decoration = [[TGPollDecoration alloc] init];
    decoration.kind = kind;
    decoration.rect = rect;
    decoration.color = color;
    [decorations addObject:decoration];
    return decoration;
}

- (void)addHitRegion:(CGRect)rect action:(NSString *)action payload:(id)payload
{
    TGPollHitRegion *region = [[TGPollHitRegion alloc] init];
    region.rect = rect;
    region.action = action;
    region.payload = payload;
    [_hitRegions addObject:region];
}

- (bool)isOptionSelected:(NSData *)option
{
    for (NSData *selected in _selectedOptions)
    {
        if ([selected isEqualToData:option])
            return true;
    }
    return false;
}

- (CGFloat)timerFractionAtTime:(int32_t)time
{
    int32_t period = _poll.closePeriod > 0 ? _poll.closePeriod : MAX(1, _deadline - _messageDate);
    return MAX(0.0f, MIN(1.0f, (CGFloat)(_deadline - time) / (CGFloat)period));
}

- (CGFloat)mediaHeightForMedia:(TGMediaAttachment *)media width:(CGFloat)width
{
    CGSize dimensions = [self dimensionsOfMedia:media];
    if (dimensions.width < 1.0f || dimensions.height < 1.0f)
        return TGPollMediaMinimumHeight;
    return MAX(TGPollMediaMinimumHeight, MIN(TGPollMediaMaximumHeight, CGFloor(width * dimensions.height / dimensions.width)));
}

- (void)performLayoutWithWidth:(CGFloat)width
{
    NSMutableArray *decorations = [[NSMutableArray alloc] init];
    _hitRegions = [[NSMutableArray alloc] init];
    _timerRing = nil;

    CGFloat fontSize = _theme.fontSize;
    CGFloat pixel = TGScreenPixel;
    CGFloat lineHeight = [self lineHeightForFontSize:fontSize];
    UIColor *secondaryColor = _theme.secondaryColor;
    UIColor *accentColor = _theme.accentColor;
    UIColor *correctColor = UIColorRGB(0x34c759);
    UIColor *wrongColor = UIColorRGB(0xff3b30);
    bool quiz = [_poll quiz];
    bool multiple = [_poll multipleChoice];
    bool publicVoters = [_poll publicVoters];
    int32_t time = [self currentTime];

    CGFloat y = 0.0f;
    if (_attachedMediaModel != nil)
    {
        CGFloat mediaHeight = [self mediaHeightForMedia:_poll.attachedMedia width:width];
        _attachedMediaModel.frame = CGRectMake(0.0f, y, width, mediaHeight);
        [self addMediaHitRegionForModel:_attachedMediaModel];
        y += mediaHeight + 6.0f;
    }
    [self layoutTextModel:_questionModel width:width];
    [self placeTextModel:_questionModel x:0.0f y:y width:width];
    if (_hasSpoilers && !_state.spoilersRevealed)
        [self addHitRegion:_questionModel.frame action:@"spoilers" payload:nil];
    y += _questionModel.frame.size.height + 1.0f;

    CGFloat accessoryWidth = 0.0f;
    CGFloat subtitleHeight = [self lineHeightForFontSize:fontSize - 3.0f];
    if (_timerModel != nil)
    {
        CGFloat ringSize = 14.0f;
        CGSize timerSize = [self layoutTextModel:_timerModel width:80.0f];
        CGFloat ringX = width - ringSize;
        [self placeTextModel:_timerModel x:ringX - 4.0f - timerSize.width y:y width:timerSize.width];
        _timerRing = [self addDecoration:TGPollDecorationTimerRing rect:CGRectMake(ringX, y + CGFloor((subtitleHeight - ringSize) / 2.0f), ringSize, ringSize) color:(_deadline - time) <= 5 ? wrongColor : secondaryColor to:decorations];
        _timerRing.fraction = [self timerFractionAtTime:time];
        accessoryWidth = ringSize + 4.0f + timerSize.width + 6.0f;
    }
    else if (_solutionAvailable)
    {
        CGFloat bulbSize = 18.0f;
        CGRect bulbRect = CGRectMake(width - bulbSize, y + CGFloor((subtitleHeight - bulbSize) / 2.0f), bulbSize, bulbSize);
        [self addDecoration:TGPollDecorationBulb rect:bulbRect color:_solutionExpanded ? accentColor : secondaryColor to:decorations];
        [self addHitRegion:CGRectInset(bulbRect, -10.0f, -10.0f) action:@"solution" payload:nil];
        accessoryWidth = bulbSize + 6.0f;
    }

    CGFloat avatarsWidth = _headerAvatarsModel != nil ? _headerAvatarsModel.frame.size.width + 6.0f : 0.0f;
    [self layoutTextModel:_subtitleModel width:MAX(1.0f, width - accessoryWidth - avatarsWidth)];
    [self placeTextModel:_subtitleModel x:0.0f y:y width:width];
    if (_headerAvatarsModel != nil)
        _headerAvatarsModel.frame = CGRectMake(CGRectGetMaxX(_subtitleModel.frame) + 6.0f, y + CGFloor((_subtitleModel.frame.size.height - TGPollAvatarSize) / 2.0f), _headerAvatarsModel.frame.size.width, TGPollAvatarSize);
    y += _subtitleModel.frame.size.height + 8.0f;

    CGFloat resultsInset = 36.0f;
    CGFloat votingInset = 30.0f;
    int32_t total = [self totalVoters];
    NSUInteger count = _orderedAnswers.count;
    for (NSUInteger index = 0; index < count; index++)
    {
        TGPollAnswer *answer = _orderedAnswers[index];
        TGModernTextViewModel *model = _optionModels[index];
        TGPollAnswerVoters *voters = [_poll.results votersForOption:answer.option];
        bool selected = [self isOptionSelected:answer.option];
        id countValue = index < _optionCounts.count ? _optionCounts[index] : [NSNull null];

        if (_showResults && [countValue isKindOfClass:[NSNumber class]])
        {
            int32_t optionCount = [countValue intValue];
            TGPollAvatarsViewModel *avatarsModel = [_optionAvatarModels[index] isKindOfClass:[TGPollAvatarsViewModel class]] ? _optionAvatarModels[index] : nil;
            TGSignalImageViewModel *mediaModel = [_optionMediaModels[index] isKindOfClass:[TGSignalImageViewModel class]] ? _optionMediaModels[index] : nil;
            CGFloat mediaWidth = mediaModel != nil ? TGPollOptionMediaSize + 6.0f : 0.0f;
            CGFloat trailingWidth = (avatarsModel != nil ? avatarsModel.frame.size.width + 6.0f : 0.0f) + mediaWidth;
            CGFloat optionWidth = MAX(1.0f, width - resultsInset);
            CGSize textSize = [self layoutTextModel:model width:MAX(1.0f, optionWidth - trailingWidth)];
            CGFloat textY = y + 3.0f;
            [self placeTextModel:model x:resultsInset y:textY width:optionWidth - trailingWidth];
            if (avatarsModel != nil)
                avatarsModel.frame = CGRectMake(width - mediaWidth - avatarsModel.frame.size.width, textY + CGFloor((lineHeight - TGPollAvatarSize) / 2.0f), avatarsModel.frame.size.width, TGPollAvatarSize);

            TGModernTextViewModel *percentModel = index < _percentModels.count ? _percentModels[index] : nil;
            if (percentModel != nil)
            {
                CGSize percentSize = [self layoutTextModel:percentModel width:resultsInset];
                [self placeTextModel:percentModel x:0.0f y:textY + CGFloor((lineHeight - percentSize.height) / 2.0f) width:resultsInset - 6.0f];
            }

            CGFloat barY = textY + textSize.height + 4.0f;
            CGFloat fraction = _maxOptionCount > 0 && total > 0 ? MIN(1.0f, (CGFloat)optionCount / (CGFloat)_maxOptionCount) : 0.0f;
            UIColor *barColor = accentColor;
            if (quiz)
            {
                if (voters.correct)
                    barColor = correctColor;
                else if (voters.chosen)
                    barColor = wrongColor;
                else
                    barColor = [secondaryColor colorWithAlphaComponent:0.5f];
            }
            [self addDecoration:TGPollDecorationBar rect:CGRectMake(resultsInset, barY, MAX(4.0f, CGFloor(optionWidth * fraction)), 4.0f) color:barColor to:decorations];

            if (voters.chosen || (quiz && voters.correct))
            {
                UIColor *badgeColor = quiz ? (voters.correct ? correctColor : wrongColor) : accentColor;
                TGPollDecoration *badge = [self addDecoration:TGPollDecorationBadge rect:CGRectMake(resultsInset - 19.0f, barY + 2.0f - 7.0f, 14.0f, 14.0f) color:badgeColor to:decorations];
                badge.cross = quiz && !voters.correct;
            }

            CGFloat rowBottom = barY + 4.0f + 10.0f;
            if (mediaModel != nil)
                rowBottom = MAX(rowBottom, y + TGPollOptionMediaSize + 8.0f);
            if (publicVoters && optionCount > 0 && !_context.isBot && [self isCloudMessage])
                [self addHitRegion:CGRectMake(0.0f, y, width, rowBottom - y) action:@"optionResults" payload:answer.option];
            if (mediaModel != nil)
            {
                mediaModel.frame = CGRectMake(width - TGPollOptionMediaSize, y + 2.0f, TGPollOptionMediaSize, TGPollOptionMediaSize);
                [self addMediaHitRegionForModel:mediaModel];
            }
            y = rowBottom;
        }
        else
        {
            TGSignalImageViewModel *mediaModel = [_optionMediaModels[index] isKindOfClass:[TGSignalImageViewModel class]] ? _optionMediaModels[index] : nil;
            CGFloat optionWidth = MAX(1.0f, width - votingInset - (mediaModel != nil ? TGPollOptionMediaSize + 6.0f : 0.0f));
            CGSize textSize = [self layoutTextModel:model width:optionWidth];
            CGFloat contentHeight = MAX(textSize.height, mediaModel != nil ? TGPollOptionMediaSize : 22.0f);
            CGFloat rowHeight = contentHeight + 16.0f;
            CGFloat textY = y + 8.0f + CGFloor((contentHeight - MAX(textSize.height, lineHeight)) / 2.0f);
            [self placeTextModel:model x:votingInset y:textY width:optionWidth];

            CGFloat radioY = textY + CGFloor((lineHeight - 22.0f) / 2.0f);
            TGPollDecoration *radio = [self addDecoration:multiple ? TGPollDecorationCheckbox : TGPollDecorationRadio rect:CGRectMake(1.0f, radioY, 22.0f, 22.0f) color:selected ? accentColor : [secondaryColor colorWithAlphaComponent:0.6f] to:decorations];
            radio.selected = selected;
            radio.dimmed = _state.voting || (!_interactive && !selected);

            if (index + 1 < count || _displayAddOption)
                [self addDecoration:TGPollDecorationSeparator rect:CGRectMake(votingInset, y + rowHeight - pixel, optionWidth, pixel) color:[secondaryColor colorWithAlphaComponent:0.25f] to:decorations];

            if (_interactive)
                [self addHitRegion:CGRectMake(0.0f, y, width, rowHeight) action:@"option" payload:answer.option];
            if (mediaModel != nil)
            {
                mediaModel.frame = CGRectMake(width - TGPollOptionMediaSize, y + CGFloor((rowHeight - TGPollOptionMediaSize) / 2.0f), TGPollOptionMediaSize, TGPollOptionMediaSize);
                [self addMediaHitRegionForModel:mediaModel];
            }

            y += rowHeight;
        }
    }

    if (_addOptionModel != nil)
    {
        CGFloat inset = _showResults ? resultsInset : votingInset;
        CGSize textSize = [self layoutTextModel:_addOptionModel width:MAX(1.0f, width - inset)];
        CGFloat rowHeight = MAX(textSize.height, 22.0f) + 16.0f;
        CGFloat textY = y + CGFloor((rowHeight - textSize.height) / 2.0f);
        [self placeTextModel:_addOptionModel x:inset y:textY width:width - inset];
        [self addDecoration:TGPollDecorationPlus rect:CGRectMake(1.0f, y + CGFloor((rowHeight - 22.0f) / 2.0f), 22.0f, 22.0f) color:accentColor to:decorations];
        [self addHitRegion:CGRectMake(0.0f, y, width, rowHeight) action:@"addOption" payload:nil];
        y += rowHeight;
    }

    if (_solutionModel != nil)
    {
        y += 4.0f;
        [self addDecoration:TGPollDecorationSeparator rect:CGRectMake(0.0f, y, width, pixel) color:[secondaryColor colorWithAlphaComponent:0.25f] to:decorations];
        y += 6.0f;
        [self layoutTextModel:_solutionModel width:width];
        [self placeTextModel:_solutionModel x:0.0f y:y width:width];
        if (_hasSpoilers && !_state.spoilersRevealed)
            [self addHitRegion:_solutionModel.frame action:@"spoilers" payload:nil];
        y += _solutionModel.frame.size.height + 6.0f;
        if (_solutionMediaModel != nil)
        {
            CGFloat mediaHeight = MIN(140.0f, [self mediaHeightForMedia:_poll.results.solutionMedia width:width]);
            _solutionMediaModel.frame = CGRectMake(0.0f, y, width, mediaHeight);
            [self addMediaHitRegionForModel:_solutionMediaModel];
            y += mediaHeight + 6.0f;
        }
    }

    y += _showResults ? 2.0f : 6.0f;
    [self layoutTextModel:_footerModel width:width];
    [self placeTextModel:_footerModel x:0.0f y:y width:width];
    if (_footerEnabled)
    {
        NSString *action = _footerMode == TGPollFooterVote ? @"vote" : (_footerMode == TGPollFooterViewResults ? @"results" : @"preview");
        [self addHitRegion:CGRectMake(0.0f, y - 8.0f, width, _footerModel.frame.size.height + 16.0f) action:action payload:nil];
    }
    if (_footerMode == TGPollFooterViewResults && [self hasUnreadVotes])
    {
        CGRect footerFrame = _footerModel.frame;
        CGFloat dotSize = 8.0f;
        [self addDecoration:TGPollDecorationUnreadDot rect:CGRectMake(MIN(width - dotSize, CGRectGetMaxX(footerFrame) + 6.0f), footerFrame.origin.y + CGFloor((footerFrame.size.height - dotSize) / 2.0f), dotSize, dotSize) color:accentColor to:decorations];
    }
    y += _footerModel.frame.size.height;

    if (_deadlineModel != nil)
    {
        y += 6.0f;
        [self layoutTextModel:_deadlineModel width:width];
        [self placeTextModel:_deadlineModel x:0.0f y:y width:width];
        y += _deadlineModel.frame.size.height;
    }

    _contentHeight = CGCeil(MAX(y, 1.0f));
    _layoutWidth = width;
    _layoutValid = true;
    _decorationModel.decorations = decorations;
    _decorationModel.frame = CGRectMake(0.0f, 0.0f, width, _contentHeight);
    [self rebindOverlayModels];
}

- (CGSize)contentSizeForContainerSize:(CGSize)containerSize needsContentsUpdate:(bool *)needsContentsUpdate infoWidth:(CGFloat)__unused infoWidth
{
    CGFloat width = CGFloor(containerSize.width);
    if (!_layoutValid || ABS(width - _layoutWidth) > FLT_EPSILON)
    {
        [self performLayoutWithWidth:width];
        if (needsContentsUpdate != NULL)
            *needsContentsUpdate = true;
    }
    CGSize size = CGSizeMake(_layoutWidth, _contentHeight);
    if (![self reactionsShareTimeRow])
        size.height += [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ConversationAppearance].bubbleTimeRowHeight : 16.0f;
    size.height += 2.0f;
    return size;
}

- (void)layoutContentForHeaderHeight:(CGFloat)headerHeight containerSize:(CGSize)__unused containerSize
{
    _container.frame = CGRectMake(1.0f, headerHeight + TGGetMessageViewModelLayoutConstants()->textBubbleTextOffsetTop + 2.0f, _layoutWidth, _contentHeight);
    [self rebindOverlayModels];
}

#pragma mark - Binding

- (void)bindOverlayModelsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage offset:(CGPoint)offset
{
    if (container == nil)
        return;
    _overlayContainer = container;
    _overlayOffset = offset;
    _viewStorage = viewStorage;
    CGPoint origin = CGPointMake(_container.frame.origin.x + offset.x, _container.frame.origin.y + offset.y);
    for (TGModernViewModel *model in _overlayModels)
    {
        if (model.boundView != nil)
            [model unbindView:viewStorage];
        if (CGRectIsEmpty(model.frame))
            continue;
        model.parentOffset = origin;
        [model bindViewToContainer:container viewStorage:viewStorage];
    }
}

- (void)rebindOverlayModels
{
    UIView *container = _overlayContainer;
    if (_bound && container != nil)
        [self bindOverlayModelsToContainer:container viewStorage:_viewStorage offset:_overlayOffset];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    if (_inlineImageKeys.count != 0)
        [_contentModel setNeedsSubmodelContentsUpdate];
    [super bindViewToContainer:container viewStorage:viewStorage];
    _bound = true;
    [self bindOverlayModelsToContainer:[_contentModel boundView] viewStorage:viewStorage offset:CGPointZero];
    [self requestResultsIfNeeded];
    [self updateTimers];
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition
{
    if (_inlineImageKeys.count != 0)
        [_contentModel setNeedsSubmodelContentsUpdate];
    [super bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:itemPosition];
    _bound = true;
    [self bindOverlayModelsToContainer:container viewStorage:viewStorage offset:CGPointMake(itemPosition.x + _contentModel.frame.origin.x, itemPosition.y + _contentModel.frame.origin.y)];
    [self requestResultsIfNeeded];
    [self updateTimers];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [self clearSelection];
    _bound = false;
    _viewStorage = viewStorage;
    [self unbindOverlayModels];
    _overlayContainer = nil;
    [self updateTimers];
    [self finishResultsAnimation];
    [super unbindView:viewStorage];
}

- (void)requestResultsIfNeeded
{
    if (_footerMode != TGPollFooterViewResults && [self hasUnreadVotes])
        [_context.companionHandle requestAction:@"pollVotesSeen" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
    if (_resultsRequested || ![self isCloudMessage] || [_poll closed])
        return;
    _resultsRequested = true;
    [_context.companionHandle requestAction:@"pollResultsRequested" options:@{@"mid": @(_mid), @"peerId": @(_peerId), @"pollHash": @(_poll.pollHash)}];
}

- (void)markVotesSeenIfNeeded
{
    if ([self hasUnreadVotes])
        [_context.companionHandle requestAction:@"pollVotesSeen" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
}

#pragma mark - Timers

- (void)updateTimers
{
    bool needsTick = _bound && _deadline != 0 && !_closed;
    if (needsTick && _tickTimer == nil)
        _tickTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(tick) interval:1.0 repeat:true];
    else if (!needsTick && _tickTimer != nil)
    {
        [_tickTimer invalidate];
        _tickTimer = nil;
    }
}

- (TGModernTextViewModel *)textModelReplacing:(TGModernTextViewModel *)model string:(NSString *)string alignment:(NSTextAlignment)alignment
{
    if (model == nil || [model.text isEqualToString:string])
        return model;
    CGRect frame = model.frame;
    TGModernTextViewModel *replacement = [self textModelWithString:string size:_theme.fontSize - 3.0f bold:false colorKind:TGRichMessageColorSecondary alignment:alignment maxNumberOfLines:1];
    [replacement layoutForContainerSize:CGSizeMake(MAX(1.0f, _layoutWidth), CGFLOAT_MAX)];
    CGSize size = replacement.frame.size;
    CGFloat originX = frame.origin.x;
    if (alignment == NSTextAlignmentCenter)
        originX = CGFloor((_layoutWidth - size.width) / 2.0f);
    else if (alignment == NSTextAlignmentRight)
        originX = CGRectGetMaxX(frame) - size.width;
    replacement.frame = CGRectMake(originX, frame.origin.y, size.width, size.height);
    [_container removeSubmodel:model viewStorage:nil];
    [_container addSubmodel:replacement];
    return replacement;
}

- (void)tick
{
    int32_t time = [self currentTime];
    if (_deadline != 0 && time >= _deadline)
    {
        [_tickTimer invalidate];
        _tickTimer = nil;
        _resultsRequested = false;
        [_context setPollState:nil forMessageId:_mid peerId:_peerId];
        [_context.companionHandle requestAction:@"pollStateChanged" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
        [_context.companionHandle requestAction:@"pollResultsRequested" options:@{@"mid": @(_mid), @"peerId": @(_peerId), @"pollHash": @(_poll.pollHash), @"force": @true}];
        return;
    }
    if (!_layoutValid)
        return;
    if (_timerModel != nil)
    {
        _timerModel = [self textModelReplacing:_timerModel string:TGPollRemainingTimeString(_deadline - time) alignment:NSTextAlignmentRight];
        if (_timerRing != nil)
        {
            _timerRing.fraction = [self timerFractionAtTime:time];
            if (_deadline - time <= 5)
                _timerRing.color = UIColorRGB(0xff3b30);
        }
    }
    if (_deadlineModel != nil)
        _deadlineModel = [self textModelReplacing:_deadlineModel string:[self deadlineTextAtTime:time] alignment:NSTextAlignmentCenter];
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

- (void)startResultsAnimation
{
    [_animationTimer invalidate];
    _animationTimer = nil;
    if (!_bound || !_context.animationsEnabled)
    {
        _decorationModel.barProgress = 1.0f;
        return;
    }
    _decorationModel.barProgress = 0.0f;
    _animationStartTime = CFAbsoluteTimeGetCurrent();
    _animationTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(animationTick) interval:1.0 / 30.0 repeat:true];
}

- (void)finishResultsAnimation
{
    [_animationTimer invalidate];
    _animationTimer = nil;
    if (_decorationModel.barProgress < 1.0f)
    {
        _decorationModel.barProgress = 1.0f;
        [_contentModel setNeedsSubmodelContentsUpdate];
    }
}

- (void)animationTick
{
    CGFloat progress = (CGFloat)((CFAbsoluteTimeGetCurrent() - _animationStartTime) / TGPollResultsAnimationDuration);
    if (progress >= 1.0f)
    {
        [self finishResultsAnimation];
        [_contentModel updateSubmodelContentsIfNeeded];
        return;
    }
    CGFloat inverse = 1.0f - progress;
    _decorationModel.barProgress = 1.0f - inverse * inverse * inverse;
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

#pragma mark - Updates

- (void)refreshMetrics
{
    _theme = [[TGRichMessageTheme alloc] initWithContext:_context incoming:_incomingAppearance];
    [self rebuildWithViewStorage:_viewStorage];
}

- (void)updateAssets
{
    [super updateAssets];
    CGFloat width = _layoutWidth;
    CGRect containerFrame = _container.frame;
    _theme = [[TGRichMessageTheme alloc] initWithContext:_context incoming:_incomingAppearance];
    [self rebuildWithViewStorage:_viewStorage];
    if (width > FLT_EPSILON)
    {
        [self performLayoutWithWidth:width];
        _container.frame = CGRectMake(containerFrame.origin.x, containerFrame.origin.y, _layoutWidth, _contentHeight);
        [self rebindOverlayModels];
        [_contentModel setNeedsSubmodelContentsUpdate];
        [_contentModel updateSubmodelContentsIfNeeded];
    }
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];

    TGPollMediaAttachment *poll = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
    if (poll != nil)
    {
        _poll = poll;
        [TGPollSignals registerPollId:poll.pollId peerId:message.cid messageId:message.mid];
    }
    _peerId = message.cid;
    [self readMessageProperties:message];
    _state = [_context pollStateForMessageId:message.mid peerId:message.cid];
    if (_state.voting && [_poll hasVoted])
    {
        _state = nil;
        [_context setPollState:nil forMessageId:message.mid peerId:message.cid];
    }

    if (![[self displaySignature] isEqualToString:_displaySignature])
    {
        bool hadResults = _showResults;
        [self rebuildWithViewStorage:viewStorage];
        if (_showResults && !hadResults)
            [self startResultsAnimation];
        [_contentModel setNeedsSubmodelContentsUpdate];
        if (sizeUpdated != NULL)
            *sizeUpdated = true;
    }
}

#pragma mark - Interaction

- (CGPoint)containerPointFromContentPoint:(CGPoint)point
{
    return CGPointMake(point.x - _container.frame.origin.x, point.y - _container.frame.origin.y);
}

- (TGPollHitRegion *)hitRegionAtContainerPoint:(CGPoint)point
{
    for (TGPollHitRegion *region in _hitRegions)
    {
        if (CGRectContainsPoint(region.rect, point))
            return region;
    }
    return nil;
}

- (NSString *)linkAtContainerPoint:(CGPoint)point hidden:(bool *)hidden
{
    NSMutableArray *models = [[NSMutableArray alloc] initWithObjects:_questionModel, nil];
    [models addObjectsFromArray:_optionModels];
    if (_solutionModel != nil)
        [models addObject:_solutionModel];
    for (TGModernTextViewModel *model in models)
    {
        CGRect frame = model.frame;
        if (!CGRectContainsPoint(frame, point))
            continue;
        NSString *link = [model linkAtPoint:CGPointMake(point.x - frame.origin.x, point.y - frame.origin.y) regionData:NULL hiddenLink:hidden];
        if (link.length != 0)
            return link;
    }
    return nil;
}

- (void)applyState:(TGPollMessageViewState *)state
{
    [_context setPollState:state forMessageId:_mid peerId:_peerId];
    [_context.companionHandle requestAction:@"pollStateChanged" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
}

- (void)voteWithOptions:(NSArray *)options
{
    if (options.count == 0)
        return;
    [_context setPollState:[self stateWithSelectedOptions:options voting:true previewingResults:false solutionToggled:false spoilersRevealed:_state.spoilersRevealed] forMessageId:_mid peerId:_peerId];
    [_context.companionHandle requestAction:@"pollVote" options:@{@"mid": @(_mid), @"peerId": @(_peerId), @"options": options}];
}

- (void)activateRegion:(TGPollHitRegion *)region
{
    NSString *action = region.action;
    if ([action isEqualToString:@"option"])
    {
        NSData *option = region.payload;
        if ([_poll multipleChoice])
        {
            NSMutableArray *selected = [[NSMutableArray alloc] initWithArray:_state.selectedOptions ?: @[]];
            NSUInteger index = [selected indexOfObject:option];
            if (index == NSNotFound)
                [selected addObject:option];
            else
                [selected removeObjectAtIndex:index];
            [self applyState:[self stateWithSelectedOptions:selected voting:false previewingResults:false solutionToggled:_state.solutionToggled spoilersRevealed:_state.spoilersRevealed]];
        }
        else
            [self voteWithOptions:@[option]];
    }
    else if ([action isEqualToString:@"vote"])
        [self voteWithOptions:_state.selectedOptions];
    else if ([action isEqualToString:@"preview"])
        [self applyState:[self stateWithSelectedOptions:_state.selectedOptions voting:false previewingResults:!_state.previewingResults solutionToggled:_state.solutionToggled spoilersRevealed:_state.spoilersRevealed]];
    else if ([action isEqualToString:@"solution"])
        [self applyState:[self stateWithSelectedOptions:_state.selectedOptions voting:_state.voting previewingResults:_state.previewingResults solutionToggled:!_state.solutionToggled spoilersRevealed:_state.spoilersRevealed]];
    else if ([action isEqualToString:@"spoilers"])
        [self applyState:[self stateWithSelectedOptions:_state.selectedOptions voting:_state.voting previewingResults:_state.previewingResults solutionToggled:_state.solutionToggled spoilersRevealed:true]];
    else if ([action isEqualToString:@"results"])
    {
        [_context.companionHandle requestAction:@"pollOpenResults" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
        [self markVotesSeenIfNeeded];
    }
    else if ([action isEqualToString:@"optionResults"])
    {
        [_context.companionHandle requestAction:@"pollOpenResults" options:@{@"mid": @(_mid), @"peerId": @(_peerId), @"option": region.payload}];
        [self markVotesSeenIfNeeded];
    }
    else if ([action isEqualToString:@"media"])
        [_context.companionHandle requestAction:@"openRichMessageMedia" options:@{@"medias": [_galleryMedias copy], @"index": region.payload, @"mid": @(_mid)}];
    else if ([action isEqualToString:@"addOption"])
        [_context.companionHandle requestAction:@"pollAddOption" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
}

- (void)messageDoubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
        return;
    [self clearSelection];
    if (recognizer.state != UIGestureRecognizerStateRecognized)
        return;

    CGPoint point = [self containerPointFromContentPoint:[recognizer locationInView:[_contentModel boundView]]];
    TGPollHitRegion *region = [self hitRegionAtContainerPoint:point];
    if (recognizer.longTapped)
    {
        NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithDictionary:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        NSData *pollOption = [self optionAtContainerPoint:point];
        if (pollOption != nil)
            options[@"pollOption"] = pollOption;
        [_context.companionHandle requestAction:@"messageSelectionRequested" options:options];
    }
    else if (recognizer.doubleTapped)
        [_context.companionHandle requestAction:@"messageDoubleTapped" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
    else
    {
        bool hidden = false;
        NSString *link = [self linkAtContainerPoint:point hidden:&hidden];
        if (link.length != 0 && (!_hasSpoilers || _state.spoilersRevealed))
            [_context.companionHandle requestAction:@"openLinkRequested" options:@{@"url": link, @"mid": @(_mid), @"hidden": @(hidden)}];
        else if (region != nil)
            [self activateRegion:region];
        else
            [super messageDoubleTapGesture:recognizer];
    }
}

- (NSData *)optionAtContainerPoint:(CGPoint)point
{
    NSUInteger count = MIN(_orderedAnswers.count, _optionModels.count);
    for (NSUInteger index = 0; index < count; index++)
    {
        TGModernTextViewModel *model = _optionModels[index];
        CGFloat top = model.frame.origin.y - 8.0f;
        CGFloat bottom = index + 1 < count ? ((TGModernTextViewModel *)_optionModels[index + 1]).frame.origin.y - 8.0f : CGRectGetMaxY(model.frame) + 16.0f;
        if (point.y >= top && point.y < bottom)
            return ((TGPollAnswer *)_orderedAnswers[index]).option;
    }
    return nil;
}

- (int)gestureRecognizer:(TGDoubleTapGestureRecognizer *)recognizer shouldFailTap:(CGPoint)__unused point
{
    CGPoint contentPoint = [recognizer locationInView:[_contentModel boundView]];
    CGPoint containerPoint = [self containerPointFromContentPoint:contentPoint];
    if ([self hitRegionAtContainerPoint:containerPoint] != nil || [self linkAtContainerPoint:containerPoint hidden:NULL].length != 0)
        return 3;
    if ((_forwardedHeaderModel != nil && CGRectContainsPoint(_forwardedHeaderModel.frame, contentPoint)) || (_replyHeaderModel != nil && CGRectContainsPoint(_replyHeaderModel.frame, contentPoint)) || (_viaUserModel != nil && CGRectContainsPoint(_viaUserModel.frame, contentPoint)))
        return 3;
    return 0;
}

- (bool)gestureRecognizerShouldHandleLongTap:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    return true;
}

- (void)gestureRecognizer:(TGDoubleTapGestureRecognizer *)__unused recognizer didBeginAtPoint:(CGPoint)point
{
    CGPoint contentPoint = CGPointMake(point.x - (_contentModel.frame.origin.x - _backgroundModel.frame.origin.x), point.y - (_contentModel.frame.origin.y - _backgroundModel.frame.origin.y));
    [self updateSelection:[self containerPointFromContentPoint:contentPoint]];
}

- (void)gestureRecognizerDidFail:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    [self clearSelection];
}

- (void)clearHighlights
{
    [self clearSelection];
}

- (void)clearSelection
{
    for (UIView *view in _currentSelectionViews)
        [view removeFromSuperview];
    _currentSelectionViews = nil;
}

- (void)updateSelection:(CGPoint)point
{
    UIView *contentView = [_contentModel boundView];
    if (contentView == nil)
        return;
    [self clearSelection];
    TGPollHitRegion *region = [self hitRegionAtContainerPoint:point];
    if (region == nil || [region.action isEqualToString:@"spoilers"] || [region.action isEqualToString:@"media"])
        return;
    UIImageView *view = [[UIImageView alloc] initWithImage:[[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull]];
    view.frame = CGRectOffset(region.rect, _container.frame.origin.x, _container.frame.origin.y);
    [contentView addSubview:view];
    _currentSelectionViews = @[view];
}

@end
