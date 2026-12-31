#import "TGMessageReactionsLayout.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGOnegramSettings.h"
#import "TGDatabase.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "TGModernViewContext.h"
#import "TGReactionAnimations.h"
#import "TGModernViewModel.h"
#import "TGMessageViewModel.h"
#import "TGMessageViewsView.h"
#import "TGRichMessageInlineImageStore.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"

static NSString *const TGMessageReactionCustomPrefix = @"◆";
static NSString *const TGMessageReactionPaid = @"★";
static NSString *const TGMessageReactionListSeparator = @"  ";
static const NSTimeInterval TGMessageReactionInsertionDuration = 0.4;
static const NSTimeInterval TGMessageReactionRemovalDuration = 0.2;
static const NSTimeInterval TGMessageReactionArrivalDelay = 0.15;

TGMessageReactionsMetrics TGMessageReactionsCurrentMetrics(void)
{
    TGMessageReactionsMetrics metrics;
    if ([TGPresentation brandedIOS6Style])
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        metrics.itemSpacing = appearance.reactionsSpacing;
        metrics.lineSpacing = appearance.reactionsSpacing;
        metrics.topSpacing = appearance.reactionsTopSpacing;
        metrics.timeSpacing = appearance.reactionsTimeSpacing;
        metrics.timeRowSpacing = appearance.reactionsSpacing;
        metrics.leadingOffset = 0.0f;
    }
    else
    {
        metrics.itemSpacing = TGMessageFontMetric(4.0f);
        metrics.lineSpacing = TGMessageFontMetric(4.0f);
        metrics.topSpacing = TGMessageFontMetric(3.0f);
        metrics.timeSpacing = TGMessageFontMetric(4.0f);
        metrics.timeRowSpacing = TGMessageFontMetric(3.0f);
        metrics.leadingOffset = -TGMessageFontMetric(1.0f);
    }
    return metrics;
}

@interface TGMessageReactionItem ()

- (instancetype)initWithReaction:(NSString *)reaction count:(NSInteger)count chosen:(bool)chosen;

@end

static void TGMessageReactionParseSummaryPart(NSString *part, NSString **reaction, NSInteger *count)
{
    NSRange separator = [part rangeOfString:@" " options:NSBackwardsSearch];
    bool hasCount = separator.location != NSNotFound;
    NSInteger statedCount = hasCount ? [[part substringFromIndex:NSMaxRange(separator)] integerValue] : 1;
    *reaction = hasCount ? [part substringToIndex:separator.location] : part;
    *count = statedCount < 1 ? 1 : statedCount;
}

@implementation TGMessageReactionItem

- (instancetype)initWithReaction:(NSString *)reaction count:(NSInteger)count chosen:(bool)chosen
{
    self = [super init];
    if (self != nil)
    {
        _reaction = [reaction copy];
        _count = count;
        _chosen = chosen;
        _paid = [TGMessageReactionItem isPaidReaction:reaction];
        if ([TGMessageReactionItem isCustomReaction:reaction])
            _customEmojiId = [[reaction substringFromIndex:TGMessageReactionCustomPrefix.length] longLongValue];
    }
    return self;
}

+ (NSString *)keyForReaction:(NSString *)reaction
{
    if (reaction.length == 0)
        return nil;
    return [[reaction stringByReplacingOccurrencesOfString:@"️" withString:@""] stringByReplacingOccurrencesOfString:@"︎" withString:@""];
}

+ (NSArray *)chosenReactionsFromValue:(NSString *)value
{
    if (value.length == 0)
        return @[];
    NSMutableArray *reactions = [[NSMutableArray alloc] init];
    NSMutableSet *keys = [[NSMutableSet alloc] init];
    for (NSString *reaction in [value componentsSeparatedByString:TGMessageReactionListSeparator])
    {
        NSString *key = [self keyForReaction:reaction];
        if (key.length == 0 || [keys containsObject:key])
            continue;
        [keys addObject:key];
        [reactions addObject:reaction];
    }
    return reactions;
}

+ (NSString *)valueWithChosenReactions:(NSArray *)reactions
{
    if (reactions.count == 0)
        return nil;
    return [reactions componentsJoinedByString:TGMessageReactionListSeparator];
}

+ (bool)isPaidReaction:(NSString *)reaction
{
    return [reaction isEqualToString:TGMessageReactionPaid];
}

+ (NSArray *)reactionsOrderedForDisplay:(NSArray *)reactions
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingStickersStandardEmojiFirst])
        return reactions;
    NSMutableArray *standard = [[NSMutableArray alloc] initWithCapacity:reactions.count];
    NSMutableArray *custom = [[NSMutableArray alloc] init];
    for (id reaction in reactions)
    {
        if ([reaction isKindOfClass:[NSString class]] && [self isCustomReaction:reaction])
            [custom addObject:reaction];
        else
            [standard addObject:reaction];
    }
    [standard addObjectsFromArray:custom];
    return standard;
}

+ (bool)isCustomReaction:(NSString *)reaction
{
    return [reaction hasPrefix:TGMessageReactionCustomPrefix] && reaction.length > TGMessageReactionCustomPrefix.length;
}

+ (NSString *)reactionWithCustomEmojiId:(int64_t)documentId
{
    return [[NSString alloc] initWithFormat:@"%@%lld", TGMessageReactionCustomPrefix, documentId];
}

+ (NSArray *)itemsWithSummary:(NSString *)summary chosenReaction:(NSString *)chosenReaction
{
    if (summary.length == 0)
        return @[];

    NSMutableSet *chosenKeys = [[NSMutableSet alloc] init];
    for (NSString *reaction in [self chosenReactionsFromValue:chosenReaction])
        [chosenKeys addObject:[self keyForReaction:reaction]];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSMutableDictionary *itemIndexByKey = [[NSMutableDictionary alloc] init];
    for (NSString *part in [summary componentsSeparatedByString:TGMessageReactionListSeparator])
    {
        NSString *reaction = nil;
        NSInteger count = 1;
        TGMessageReactionParseSummaryPart(part, &reaction, &count);
        NSString *key = [self keyForReaction:reaction];
        if (key.length == 0)
            continue;

        NSNumber *itemIndex = itemIndexByKey[key];
        if (itemIndex == nil)
        {
            itemIndexByKey[key] = @(items.count);
            [items addObject:[[TGMessageReactionItem alloc] initWithReaction:reaction count:count chosen:[chosenKeys containsObject:key]]];
            continue;
        }

        NSUInteger index = [itemIndex unsignedIntegerValue];
        TGMessageReactionItem *current = items[index];
        if (count > current.count)
            [items replaceObjectAtIndex:index withObject:[[TGMessageReactionItem alloc] initWithReaction:current.reaction count:count chosen:current.chosen]];
    }

    NSMutableArray *sorted = [[NSMutableArray alloc] initWithCapacity:items.count];
    NSMutableArray *regular = [[NSMutableArray alloc] initWithCapacity:items.count];
    for (TGMessageReactionItem *item in items)
    {
        if (item.paid)
            [sorted addObject:item];
        else
            [regular addObject:item];
    }
    bool standardFirst = [TGOnegramSettings boolForKey:TGOnegramSettingStickersStandardEmojiFirst];
    [regular sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(TGMessageReactionItem *lhs, TGMessageReactionItem *rhs)
    {
        if (standardFirst && (lhs.customEmojiId != 0) != (rhs.customEmojiId != 0))
            return lhs.customEmojiId == 0 ? NSOrderedAscending : NSOrderedDescending;
        NSInteger lhsCount = lhs.count - (lhs.chosen ? 1 : 0);
        NSInteger rhsCount = rhs.count - (rhs.chosen ? 1 : 0);
        if (lhsCount > rhsCount)
            return NSOrderedAscending;
        if (lhsCount < rhsCount)
            return NSOrderedDescending;
        return NSOrderedSame;
    }];
    [sorted addObjectsFromArray:regular];
    return sorted;
}

@end

static UIColor *TGMessageReactionColor(uint32_t rgb)
{
    return [UIColor colorWithRed:((rgb >> 16) & 0xff) / 255.0f green:((rgb >> 8) & 0xff) / 255.0f blue:(rgb & 0xff) / 255.0f alpha:1.0f];
}

static UIColor *TGMessageReactionOpaqueColor(UIColor *color)
{
    return [color colorWithAlphaComponent:1.0f];
}

static void TGMessageReactionFillVerticalGradient(CGContextRef context, CGRect rect, uint32_t topColor, uint32_t bottomColor)
{
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGFloat components[8] = { ((topColor >> 16) & 0xff) / 255.0f, ((topColor >> 8) & 0xff) / 255.0f, (topColor & 0xff) / 255.0f, 1.0f, ((bottomColor >> 16) & 0xff) / 255.0f, ((bottomColor >> 8) & 0xff) / 255.0f, (bottomColor & 0xff) / 255.0f, 1.0f };
    CGFloat locations[2] = { 0.0f, 1.0f };
    CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, components, locations, 2);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(rect.origin.x, rect.origin.y), CGPointMake(rect.origin.x, CGRectGetMaxY(rect)), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);
}

static void TGMessageReactionDrawPaidStar(CGContextRef context, CGRect rect, UIColor *outlineColor)
{
    CGPoint center = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect) + rect.size.height * 0.04f);
    CGFloat outerRadius = rect.size.width * 0.5f;
    CGFloat innerRadius = outerRadius * 0.5f;
    CGMutablePathRef path = CGPathCreateMutable();
    for (int index = 0; index < 10; index++)
    {
        CGFloat radius = (index % 2 == 0) ? outerRadius : innerRadius;
        CGFloat angle = (CGFloat)(-M_PI_2 + index * M_PI / 5.0);
        CGPoint point = CGPointMake(center.x + radius * cosf(angle), center.y + radius * sinf(angle));
        if (index == 0)
            CGPathMoveToPoint(path, NULL, point.x, point.y);
        else
            CGPathAddLineToPoint(path, NULL, point.x, point.y);
    }
    CGPathCloseSubpath(path);

    CGContextSaveGState(context);
    CGContextAddPath(context, path);
    CGContextClip(context);
    TGMessageReactionFillVerticalGradient(context, rect, 0xffd951, 0xffb222);
    CGContextRestoreGState(context);
    if (outlineColor != nil)
    {
        CGContextSaveGState(context);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextSetLineWidth(context, MAX(1.0f, rect.size.width * 0.08f));
        CGContextSetStrokeColorWithColor(context, outlineColor.CGColor);
        CGContextAddPath(context, path);
        CGContextStrokePath(context);
        CGContextRestoreGState(context);
    }
    CGPathRelease(path);
}

static void TGMessageReactionDrawPlaceholder(CGContextRef context, CGRect rect, UIColor *color)
{
    CGFloat diameter = TGRetinaFloor(rect.size.width * 0.5f);
    CGRect dotRect = CGRectMake(rect.origin.x + TGRetinaFloor((rect.size.width - diameter) / 2.0f), rect.origin.y + TGRetinaFloor((rect.size.height - diameter) / 2.0f), diameter, diameter);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, dotRect);
}

static UIImage *TGMessageReactionEmojiImage(TGMessageReactionItem *item, CGFloat size)
{
    if (item.customEmojiId != 0)
        return [TGRichMessageInlineImageStore imageForKey:[TGRichMessageInlineImageStore customEmojiKey:item.customEmojiId]];
    if (item.paid)
        return nil;
    return TGEmojiImageOfSize(item.reaction, size);
}

static CGFloat TGMessageReactionPillHeight(void)
{
    return [TGPresentation brandedIOS6Style] ? 22.0f : TGMessageFontMetric(26.0f);
}

static CGRect TGMessageReactionPillIconFrame(void)
{
    bool branded = [TGPresentation brandedIOS6Style];
    CGFloat side = branded ? 16.0f : TGMessageFontMetric(20.0f);
    return CGRectMake(branded ? 6.0f : TGMessageFontMetric(6.0f), TGRetinaFloor((TGMessageReactionPillHeight() - side) / 2.0f), side, side);
}

static UIImage *TGMessageReactionPillImage(TGMessageReactionItem *item, TGMessageReactionsStyle style, TGPresentation *presentation, bool iconHidden)
{
    bool branded = [TGPresentation brandedIOS6Style];
    CGFloat height = TGMessageReactionPillHeight();
    CGRect emojiRect = TGMessageReactionPillIconFrame();
    CGFloat emojiSize = emojiRect.size.width;
    CGFloat paddingLeft = emojiRect.origin.x;
    CGFloat paddingRight = branded ? 7.0f : TGMessageFontMetric(8.0f);
    CGFloat textSkip = branded ? 3.0f : TGMessageFontMetric(3.0f);
    UIFont *font = TGMediumSystemFontOfSize(branded ? 12.0f : TGMessageFontPointSize(13.0f));

    UIImage *emojiImage = TGMessageReactionEmojiImage(item, emojiSize);
    NSString *countText = [TGMessageViewsView stringForCount:(int32_t)MAX(1, item.count)];

    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 192;
    });
    NSString *geometryKey = [NSString stringWithFormat:@"%.2f|%.2f|%.2f|%.2f|%.2f|%.2f", font.pointSize, height, emojiSize, paddingLeft, paddingRight, textSkip];
    NSString *cacheKey = [[NSString alloc] initWithFormat:@"%@|%@|%d|%d|%d|%@|%p|%d|%d", item.reaction, countText, item.chosen ? 1 : 0, (int)style, branded ? 1 : 0, geometryKey, presentation, emojiImage != nil ? 1 : 0, iconHidden ? 1 : 0];
    UIImage *cached = [cache objectForKey:cacheKey];
    if (cached != nil)
        return cached;

    UIColor *background = nil;
    UIColor *foreground = nil;
    UIColor *placeholder = nil;
    if (style == TGMessageReactionsStyleService)
    {
        background = item.chosen ? presentation.pallete.chatSystemTextColor : presentation.pallete.chatSystemBackgroundColor;
        foreground = item.chosen ? TGMessageReactionOpaqueColor(presentation.pallete.chatSystemBackgroundColor) : presentation.pallete.chatSystemTextColor;
        placeholder = [foreground colorWithAlphaComponent:0.5f];
    }
    else
    {
        bool outgoing = style == TGMessageReactionsStyleOutgoing;
        UIColor *accent = item.paid ? TGMessageReactionColor(0xf0b400) : (outgoing ? presentation.pallete.chatOutgoingAccentColor : presentation.pallete.chatIncomingAccentColor);
        UIColor *bubble = outgoing ? presentation.pallete.chatOutgoingBubbleColor : presentation.pallete.chatIncomingBubbleColor;
        if (item.chosen)
        {
            background = TGMessageReactionOpaqueColor(accent);
            foreground = (branded || item.paid) ? [UIColor whiteColor] : TGMessageReactionOpaqueColor(bubble);
            placeholder = [foreground colorWithAlphaComponent:0.6f];
        }
        else
        {
            background = [TGMessageReactionOpaqueColor(accent) colorWithAlphaComponent:outgoing ? 0.18f : 0.12f];
            foreground = item.paid ? TGMessageReactionColor(0xba7000) : TGMessageReactionOpaqueColor(accent);
            placeholder = outgoing ? presentation.pallete.chatOutgoingSubtextColor : presentation.pallete.chatIncomingSubtextColor;
        }
    }

    CTLineRef countLine = NULL;
    CTFontRef countFont = OGCompatCreateCTFont(font);
    if (countFont != NULL)
    {
        NSAttributedString *countString = [[NSAttributedString alloc] initWithString:countText attributes:[[NSDictionary alloc] initWithObjectsAndKeys:(__bridge id)countFont, (__bridge id)kCTFontAttributeName, kCFBooleanTrue, (__bridge id)kCTForegroundColorFromContextAttributeName, nil]];
        countLine = OGPlatformTextCreateLine((__bridge CFAttributedStringRef)countString);
        CFRelease(countFont);
    }
    CGFloat textWidth = countLine == NULL ? 0.0f : CGCeil((CGFloat)CTLineGetTypographicBounds(countLine, NULL, NULL, NULL));
    CGSize size = CGSizeMake(CGCeil(paddingLeft + emojiSize + textSkip + textWidth + paddingRight), height);
    CGPoint countBaseline = CGPointMake(CGRectGetMaxX(emojiRect) + textSkip, TGRetinaFloor((height + font.capHeight) / 2.0f - font.ascender) + font.ascender);

    UIImage *image = OGPlatformRenderImage(size, 0.0f, false, ^(CGContextRef context)
    {
        bool paidChosen = item.paid && item.chosen && style != TGMessageReactionsStyleService;
        OGPlatformAddRoundedRectPath(context, CGRectMake(0.0f, 0.0f, size.width, size.height), size.height / 2.0f);
        if (paidChosen)
        {
            CGContextSaveGState(context);
            CGContextClip(context);
            TGMessageReactionFillVerticalGradient(context, CGRectMake(0.0f, 0.0f, size.width, size.height), 0xffc93c, 0xf09b00);
            CGContextRestoreGState(context);
        }
        else
        {
            CGContextSetFillColorWithColor(context, background.CGColor);
            CGContextFillPath(context);
        }

        if (!iconHidden && item.paid)
            TGMessageReactionDrawPaidStar(context, CGRectInset(emojiRect, emojiSize * 0.06f, emojiSize * 0.06f), paidChosen ? [UIColor whiteColor] : nil);
        else if (!iconHidden && emojiImage != nil)
            OGPlatformDrawImageInRect(context, emojiImage, emojiRect);
        else if (!iconHidden)
            TGMessageReactionDrawPlaceholder(context, emojiRect, placeholder);

        if (countLine != NULL)
        {
            CGContextSetFillColorWithColor(context, foreground.CGColor);
            CGContextSetTextMatrix(context, CGAffineTransformMakeScale(1.0f, -1.0f));
            CGContextSetTextPosition(context, countBaseline.x, countBaseline.y);
            CTLineDraw(countLine, context);
        }
    });
    if (countLine != NULL)
        CFRelease(countLine);
    if (image != nil)
        [cache setObject:image forKey:cacheKey];
    return image;
}

@interface TGMessageReactionArrival ()
{
    int32_t _messageId;
    int64_t _peerId;
    bool _delivered;
}

@property (nonatomic, weak) TGMessageReactionButtonModel *button;

+ (TGMessageReactionArrival *)activeArrivalOfReaction:(NSString *)reaction messageId:(int32_t)messageId peerId:(int64_t)peerId;
- (void)deliverIfPossible;

@end

@implementation TGMessageReactionArrival

+ (NSMutableArray *)activeArrivals
{
    static NSMutableArray *arrivals = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        arrivals = [[NSMutableArray alloc] init];
    });
    return arrivals;
}

+ (TGMessageReactionArrival *)activeArrivalOfReaction:(NSString *)reaction messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    NSString *key = [TGMessageReactionItem keyForReaction:reaction];
    for (TGMessageReactionArrival *arrival in [self activeArrivals])
    {
        if (arrival->_messageId == messageId && arrival->_peerId == peerId && [[TGMessageReactionItem keyForReaction:arrival.reaction] isEqualToString:key])
            return arrival;
    }
    return nil;
}

+ (instancetype)arrivalOfReaction:(NSString *)reaction messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    [[self activeArrivalOfReaction:reaction messageId:messageId peerId:peerId] finish];
    TGMessageReactionArrival *arrival = [[TGMessageReactionArrival alloc] init];
    arrival->_reaction = [reaction copy];
    arrival->_messageId = messageId;
    arrival->_peerId = peerId;
    arrival->_iconHidden = true;
    [[self activeArrivals] addObject:arrival];
    return arrival;
}

- (void)setButton:(TGMessageReactionButtonModel *)button
{
    _button = button;
    button.iconHidden = _iconHidden;
}

- (void)setIconHidden:(bool)iconHidden
{
    _iconHidden = iconHidden;
    self.button.iconHidden = iconHidden;
}

- (UIView *)targetView
{
    return [self.button boundView];
}

- (CGRect)iconFrame
{
    return TGMessageReactionPillIconFrame();
}

- (void)deliverIfPossible
{
    if (_delivered || [self targetView] == nil)
        return;
    _delivered = true;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (self.targetReady != nil)
            self.targetReady();
    });
}

- (void)finish
{
    self.iconHidden = false;
    self.targetReady = nil;
    self.button.arrival = nil;
    self.button = nil;
    [[TGMessageReactionArrival activeArrivals] removeObjectIdenticalTo:self];
}

@end

@interface TGMessageReactionButtonModel ()
{
    TGMessageReactionsStyle _style;
    TGPresentation *_reactionPresentation;
    NSString *_pendingImageKey;
    CGFloat _imageScale;
    UILongPressGestureRecognizer *_longPressRecognizer;
}

- (void)refreshMetrics;

@end

@implementation TGMessageReactionButtonModel

- (instancetype)initWithItem:(TGMessageReactionItem *)item style:(TGMessageReactionsStyle)style presentation:(TGPresentation *)presentation pressed:(void (^)(TGMessageReactionItem *))pressed
{
    self = [super init];
    if (self != nil)
    {
        _item = item;
        _style = style;
        _reactionPresentation = presentation;
        self.modernHighlight = true;
        self.extendedEdgeInsets = UIEdgeInsetsMake(2.0f, 1.0f, 2.0f, 1.0f);
        if (pressed != nil)
        {
            void (^pressedBlock)(TGMessageReactionItem *) = [pressed copy];
            self.pressed = ^
            {
                pressedBlock(item);
            };
        }
        [self updateImage];

        if (item.customEmojiId != 0 && [TGRichMessageInlineImageStore imageForKey:[TGRichMessageInlineImageStore customEmojiKey:item.customEmojiId]] == nil)
        {
            int64_t documentId = item.customEmojiId;
            _pendingImageKey = [TGRichMessageInlineImageStore customEmojiKey:documentId];
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(inlineImageLoaded:) name:TGRichMessageInlineImageLoadedNotification object:nil];
            [TGRichMessageInlineImageStore requestImageForKey:_pendingImageKey signalGenerator:^SSignal *
            {
                return [TGRichMessageInlineImageStore customEmojiImageSignal:documentId];
            }];
        }
    }
    return self;
}

- (void)dealloc
{
    if (_pendingImageKey != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
    [_longPressRecognizer.view removeGestureRecognizer:_longPressRecognizer];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    if (_longPressRecognizer == nil)
    {
        _longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressGesture:)];
        _longPressRecognizer.minimumPressDuration = 0.4;
    }
    UIView *view = [self boundView];
    if (_longPressRecognizer.view != view)
    {
        [_longPressRecognizer.view removeGestureRecognizer:_longPressRecognizer];
        [view addGestureRecognizer:_longPressRecognizer];
    }
    [_arrival deliverIfPossible];
}

- (void)setArrival:(TGMessageReactionArrival *)arrival
{
    _arrival = arrival;
    arrival.button = self;
}

- (void)setIconHidden:(bool)iconHidden
{
    if (_iconHidden == iconHidden)
        return;
    _iconHidden = iconHidden;
    [self updateImage];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [_longPressRecognizer.view removeGestureRecognizer:_longPressRecognizer];
    [super unbindView:viewStorage];
}

- (void)longPressGesture:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan && _longPressed != nil)
        _longPressed(_item);
}

- (void)updateImage
{
    _imageScale = TGMessageFontScale();
    UIImage *image = TGMessageReactionPillImage(_item, _style, _reactionPresentation, _iconHidden);
    self.image = image;
    self.frame = (CGRect){self.frame.origin, image.size};
}

- (void)refreshMetrics
{
    if (fabs(_imageScale - TGMessageFontScale()) > FLT_EPSILON)
        [self updateImage];
}

- (void)inlineImageLoaded:(NSNotification *)notification
{
    if (_pendingImageKey == nil || ![notification.userInfo[@"key"] isEqualToString:_pendingImageKey])
        return;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
    _pendingImageKey = nil;
    [self updateImage];
}

@end

@interface TGMessageReactionsLayout ()
{
    NSArray *_frames;
}

@end

@interface TGMessageReactionsModel ()
{
    TGModernViewContext *_context;
    TGMessageReactionsStyle _style;
    NSString *_summary;
    NSString *_chosenReaction;
    bool _needsInitialPlacement;
    NSArray *_insertedButtons;
}

@end

@implementation TGMessageReactionsModel

+ (NSString *)summaryForMessage:(TGMessage *)message
{
    id stored = [message.contentProperties objectForKey:@"ios6ReactionSummary"];
    bool isDigest = [stored isKindOfClass:[TGMessageReactionDigestContentProperty class]];
    id summary = isDigest ? [(TGMessageReactionDigestContentProperty *)stored summary] : stored;
    return isDigest || [summary isKindOfClass:[NSString class]] ? summary : nil;
}

+ (NSString *)chosenReactionForMessage:(TGMessage *)message
{
    id value = message.contentProperties[@"ios6ReactionSummary"];
    if ([value isKindOfClass:[TGMessageReactionDigestContentProperty class]])
        return ((TGMessageReactionDigestContentProperty *)value).chosenReaction;
    return nil;
}

- (instancetype)initWithContext:(TGModernViewContext *)context style:(TGMessageReactionsStyle)style
{
    self = [super init];
    if (self != nil)
    {
        _context = context;
        _style = style;
        _buttons = @[];
    }
    return self;
}

static bool TGMessageReactionsHiddenForPeerId(int64_t peerId)
{
    if (peerId == 0)
        return false;
    if (!TGPeerIdIsChannel(peerId))
        return [TGOnegramSettings boolForKey:peerId > 0 ? TGOnegramSettingMessagesHideReactionsPrivate : TGOnegramSettingMessagesHideReactionsGroups];

    bool hideGroups = [TGOnegramSettings boolForKey:TGOnegramSettingMessagesHideReactionsGroups];
    bool hideChannels = [TGOnegramSettings boolForKey:TGOnegramSettingMessagesHideReactionsChannels];
    if (hideGroups == hideChannels)
        return hideGroups;

    static NSMutableDictionary *groupFlags = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        groupFlags = [[NSMutableDictionary alloc] init];
    });
    NSNumber *isGroup = nil;
    @synchronized (groupFlags)
    {
        isGroup = groupFlags[@(peerId)];
    }
    if (isGroup == nil)
    {
        isGroup = @([TGDatabaseInstance() loadConversationWithId:peerId].isChannelGroup);
        @synchronized (groupFlags)
        {
            groupFlags[@(peerId)] = isGroup;
        }
    }
    return [isGroup boolValue] ? hideGroups : hideChannels;
}

- (bool)updateWithMessage:(TGMessage *)message parent:(TGModernViewModel *)parent viewStorage:(TGModernViewStorage *)viewStorage container:(UIView *)container
{
    _messageId = message.mid;
    _peerId = message.cid;
    return [self updateWithSummary:[TGMessageReactionsModel summaryForMessage:message] chosenReaction:[TGMessageReactionsModel chosenReactionForMessage:message] parent:parent viewStorage:viewStorage container:container];
}

- (bool)updateWithSummary:(NSString *)summary chosenReaction:(NSString *)chosenReaction parent:(TGModernViewModel *)parent viewStorage:(TGModernViewStorage *)viewStorage container:(UIView *)container
{
    if (TGMessageReactionsHiddenForPeerId(_peerId))
    {
        summary = nil;
        chosenReaction = nil;
    }
    if (TGStringCompare(_summary, summary) && TGStringCompare(_chosenReaction, chosenReaction))
        return false;

    _summary = [summary copy];
    _chosenReaction = [chosenReaction copy];

    NSArray *items = [TGMessageReactionItem itemsWithSummary:_summary chosenReaction:_chosenReaction];
    NSMutableSet *previousKeys = [[NSMutableSet alloc] init];
    for (TGMessageReactionButtonModel *button in _buttons)
        [previousKeys addObject:[TGMessageReactionItem keyForReaction:button.item.reaction]];
    if (container != nil)
        [self animateRemovalOfButtonsMissingInItems:items];

    for (TGMessageReactionButtonModel *button in _buttons)
    {
        if ([parent containsSubmodel:button])
            [parent removeSubmodel:button viewStorage:viewStorage];
    }

    __weak TGMessageReactionsModel *weakSelf = self;
    void (^pressed)(TGMessageReactionItem *) = ^(TGMessageReactionItem *item)
    {
        __strong TGMessageReactionsModel *strongSelf = weakSelf;
        if (strongSelf == nil || item.reaction.length == 0)
            return;
        if (item.paid)
        {
            [strongSelf->_context.companionHandle requestAction:@"paidReactionTapped" options:@{ @"mid": @(strongSelf->_messageId) }];
            return;
        }
        [strongSelf->_context.companionHandle requestAction:@"ios6ReactionTapped" options:@{ @"mid": @(strongSelf->_messageId), @"reaction": item.reaction }];
    };

    void (^longPressed)(TGMessageReactionItem *) = ^(TGMessageReactionItem *item)
    {
        __strong TGMessageReactionsModel *strongSelf = weakSelf;
        if (strongSelf == nil || item.reaction.length == 0)
            return;
        [strongSelf->_context.companionHandle requestAction:@"reactionListRequested" options:@{ @"mid": @(strongSelf->_messageId), @"reaction": item.reaction }];
    };

    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    NSMutableArray *insertedButtons = [[NSMutableArray alloc] init];
    for (TGMessageReactionItem *item in items)
    {
        if (!item.paid && item.customEmojiId == 0 && [item.reaction hasPrefix:TGMessageReactionCustomPrefix])
            continue;
        TGMessageReactionButtonModel *button = [[TGMessageReactionButtonModel alloc] initWithItem:item style:_style presentation:_context.presentation pressed:pressed];
        button.longPressed = longPressed;
        if (item.chosen)
            button.arrival = [TGMessageReactionArrival activeArrivalOfReaction:item.reaction messageId:_messageId peerId:_peerId];
        [parent addSubmodel:button];
        [buttons addObject:button];
        if (![previousKeys containsObject:[TGMessageReactionItem keyForReaction:item.reaction]])
            [insertedButtons addObject:button];
    }
    _buttons = buttons;
    _insertedButtons = container == nil ? nil : insertedButtons;

    _needsInitialPlacement = container != nil && _buttons.count != 0;
    if (_needsInitialPlacement)
    {
        [UIView performWithoutAnimation:^{
            for (TGMessageReactionButtonModel *button in _buttons)
            {
                button.alpha = 0.0f;
                [button bindViewToContainer:container viewStorage:viewStorage];
            }
        }];
        [self bringToFrontInContainer:container];
    }
    return true;
}

- (void)animateRemovalOfButtonsMissingInItems:(NSArray *)items
{
    NSMutableSet *keys = [[NSMutableSet alloc] init];
    for (TGMessageReactionItem *item in items)
        [keys addObject:[TGMessageReactionItem keyForReaction:item.reaction]];
    for (TGMessageReactionButtonModel *button in _buttons)
    {
        UIView *buttonView = [button boundView];
        if (buttonView.superview == nil || button.hidden || [keys containsObject:[TGMessageReactionItem keyForReaction:button.item.reaction]])
            continue;
        UIImageView *imageView = [[UIImageView alloc] initWithImage:button.image];
        imageView.frame = buttonView.frame;
        [buttonView.superview addSubview:imageView];
        [UIView animateWithDuration:TGMessageReactionRemovalDuration animations:^
        {
            imageView.transform = CGAffineTransformMakeScale(0.01f, 0.01f);
            imageView.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [imageView removeFromSuperview];
        }];
    }
}

- (void)animateInsertedButtons
{
    for (TGMessageReactionButtonModel *button in _insertedButtons)
    {
        CALayer *layer = [button boundView].layer;
        NSTimeInterval delay = button.arrival == nil ? 0.0 : TGMessageReactionArrivalDelay;
        TGReactionAnimateSpring(layer, @"transform.scale", @0.01f, @1.0f, TGReactionSpringDamping, TGMessageReactionInsertionDuration, delay);
        TGReactionAnimateCurve(layer, @"opacity", @0.0f, @1.0f, TGMessageReactionRemovalDuration, delay, nil);
    }
    _insertedButtons = nil;
}

- (void)bringToFrontInContainer:(UIView *)container
{
    for (TGMessageReactionButtonModel *button in _buttons)
    {
        UIView *view = [button boundView];
        if (view != nil && view.superview == container)
            [container bringSubviewToFront:view];
    }
}

- (void)moveToFrontInParent:(TGModernViewModel *)parent viewStorage:(TGModernViewStorage *)viewStorage container:(UIView *)container
{
    for (TGMessageReactionButtonModel *button in _buttons)
    {
        if ([parent containsSubmodel:button])
            [parent removeSubmodel:button viewStorage:viewStorage];
        [parent addSubmodel:button];
        if (container != nil && [button boundView] == nil)
            [button bindViewToContainer:container viewStorage:viewStorage];
    }
    if (container != nil)
        [self bringToFrontInContainer:container];
}

- (TGMessageReactionsLayout *)layoutWithMaximumWidth:(CGFloat)maximumWidth trailingWidth:(CGFloat)trailingWidth trailingHeight:(CGFloat)trailingHeight
{
    if (_buttons.count == 0)
        return nil;
    TGMessageReactionsMetrics metrics = TGMessageReactionsCurrentMetrics();
    NSMutableArray *sizes = [[NSMutableArray alloc] initWithCapacity:_buttons.count];
    for (TGMessageReactionButtonModel *button in _buttons)
    {
        [button refreshMetrics];
        [sizes addObject:[NSValue valueWithCGSize:button.frame.size]];
    }
    return [TGMessageReactionsLayout layoutWithItemSizes:sizes maximumWidth:maximumWidth - metrics.leadingOffset trailingWidth:trailingWidth trailingHeight:trailingHeight itemSpacing:metrics.itemSpacing lineSpacing:metrics.lineSpacing trailingSpacing:metrics.timeSpacing trailingLineSpacing:metrics.timeRowSpacing];
}

- (void)applyLayout:(TGMessageReactionsLayout *)layout origin:(CGPoint)origin
{
    CGFloat leadingOffset = TGMessageReactionsCurrentMetrics().leadingOffset;
    void (^positionButtons)(void) = ^{
        NSUInteger index = 0;
        for (TGMessageReactionButtonModel *button in _buttons)
        {
            button.hidden = layout == nil;
            if (layout != nil)
                button.frame = CGRectOffset([layout frameForItemAtIndex:index], origin.x + leadingOffset, origin.y);
            index++;
        }
    };
    if (_needsInitialPlacement && layout != nil)
    {
        [UIView performWithoutAnimation:positionButtons];
        _needsInitialPlacement = false;
        for (TGMessageReactionButtonModel *button in _buttons)
            button.alpha = 1.0f;
        [self animateInsertedButtons];
    }
    else
        positionButtons();
    if (layout != nil)
    {
        for (TGMessageReactionButtonModel *button in _buttons)
            [button.arrival deliverIfPossible];
    }
}

@end

@implementation TGMessageReactionsLayout

+ (instancetype)layoutWithItemSizes:(NSArray *)itemSizes maximumWidth:(CGFloat)maximumWidth trailingWidth:(CGFloat)trailingWidth trailingHeight:(CGFloat)trailingHeight itemSpacing:(CGFloat)itemSpacing lineSpacing:(CGFloat)lineSpacing trailingSpacing:(CGFloat)trailingSpacing trailingLineSpacing:(CGFloat)trailingLineSpacing
{
    if (itemSizes.count == 0)
        return nil;

    CGFloat availableWidth = MAX(1.0f, maximumWidth);
    bool hasTrailing = trailingWidth > FLT_EPSILON;

    NSMutableArray *lines = [[NSMutableArray alloc] init];
    NSMutableArray *lineWidths = [[NSMutableArray alloc] init];
    NSMutableArray *currentLine = nil;
    CGFloat currentWidth = 0.0f;
    for (NSUInteger index = 0; index < itemSizes.count; index++)
    {
        CGFloat itemWidth = MIN([itemSizes[index] CGSizeValue].width, availableWidth);
        if (currentLine == nil || currentWidth + itemSpacing + itemWidth > availableWidth)
        {
            if (currentLine != nil)
            {
                [lines addObject:currentLine];
                [lineWidths addObject:@(currentWidth)];
            }
            currentLine = [[NSMutableArray alloc] init];
            currentWidth = 0.0f;
        }
        currentWidth += (currentLine.count != 0 ? itemSpacing : 0.0f) + itemWidth;
        [currentLine addObject:@(index)];
    }
    [lines addObject:currentLine];
    [lineWidths addObject:@(currentWidth)];

    CGFloat lastLineWidth = [[lineWidths lastObject] floatValue];
    bool trailingOnLastLine = !hasTrailing || lastLineWidth + trailingSpacing + trailingWidth <= availableWidth;

    NSMutableArray *frames = [[NSMutableArray alloc] initWithCapacity:itemSizes.count];
    for (NSUInteger index = 0; index < itemSizes.count; index++)
        [frames addObject:[NSValue valueWithCGRect:CGRectZero]];

    CGFloat y = 0.0f;
    CGFloat width = 0.0f;
    CGRect trailingFrame = CGRectZero;
    for (NSUInteger lineIndex = 0; lineIndex < lines.count; lineIndex++)
    {
        NSArray *line = lines[lineIndex];
        bool isLastLine = lineIndex == lines.count - 1;
        CGFloat lineHeight = 0.0f;
        for (NSNumber *itemIndex in line)
            lineHeight = MAX(lineHeight, [itemSizes[[itemIndex unsignedIntegerValue]] CGSizeValue].height);
        if (isLastLine && trailingOnLastLine && hasTrailing)
            lineHeight = MAX(lineHeight, trailingHeight);

        CGFloat x = 0.0f;
        for (NSNumber *itemIndex in line)
        {
            CGSize itemSize = [itemSizes[[itemIndex unsignedIntegerValue]] CGSizeValue];
            itemSize.width = MIN(itemSize.width, availableWidth);
            frames[[itemIndex unsignedIntegerValue]] = [NSValue valueWithCGRect:CGRectMake(x, y + floorf((lineHeight - itemSize.height) / 2.0f), itemSize.width, itemSize.height)];
            x += itemSize.width + itemSpacing;
        }

        CGFloat lineWidth = [lineWidths[lineIndex] floatValue];
        if (isLastLine && trailingOnLastLine && hasTrailing)
        {
            trailingFrame = CGRectMake(availableWidth - trailingWidth, y + lineHeight - trailingHeight, trailingWidth, trailingHeight);
            lineWidth += trailingSpacing + trailingWidth;
        }
        width = MAX(width, lineWidth);

        y += lineHeight;
        if (!isLastLine)
            y += lineSpacing;
    }

    if (!trailingOnLastLine)
    {
        trailingFrame = CGRectMake(MAX(0.0f, availableWidth - trailingWidth), y + trailingLineSpacing, trailingWidth, trailingHeight);
        y += trailingLineSpacing + trailingHeight;
        width = MAX(width, trailingWidth);
    }

    TGMessageReactionsLayout *layout = [[TGMessageReactionsLayout alloc] init];
    layout->_frames = frames;
    layout->_trailingFrame = trailingFrame;
    layout->_size = CGSizeMake(ceilf(width), ceilf(y));
    return layout;
}

- (CGRect)frameForItemAtIndex:(NSUInteger)index
{
    if (index >= _frames.count)
        return CGRectZero;
    return [_frames[index] CGRectValue];
}

@end
