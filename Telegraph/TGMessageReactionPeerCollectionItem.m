#import "TGMessageReactionPeerCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGPresentation.h"
#import "TGMessageReactionAvatarsView.h"
#import "TGMessageReactionGlyphView.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#include <time.h>

static const CGFloat TGMessageReactionPeerAvatarSide = 40.0f;
static const CGFloat TGMessageReactionPeerGlyphSide = 26.0f;
static const CGFloat TGMessageReactionPeerIconSide = 14.0f;
static const CGFloat TGMessageReactionPeerRowHeight = 56.0f;

static UIImage *TGMessageReactionPeerDateIcon(bool reaction, UIColor *color)
{
    if (color == nil)
        return nil;
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 16;
    });
    NSString *cacheKey = [[NSString alloc] initWithFormat:@"%d|%@", reaction ? 1 : 0, color];
    UIImage *cached = [cache objectForKey:cacheKey];
    if (cached != nil)
        return cached;

    CGFloat side = TGMessageReactionPeerIconSide;
    UIImage *image = OGPlatformRenderImage(CGSizeMake(side, side), 0.0f, false, ^(CGContextRef context)
    {
        if (reaction)
        {
            CGFloat inset = 1.5f;
            CGFloat unit = side - inset * 2.0f;
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextMoveToPoint(context, inset + unit * 0.5f, inset + unit * 0.92f);
            CGContextAddCurveToPoint(context, inset + unit * 0.18f, inset + unit * 0.70f, inset + unit * 0.04f, inset + unit * 0.52f, inset + unit * 0.04f, inset + unit * 0.33f);
            CGContextAddCurveToPoint(context, inset + unit * 0.04f, inset + unit * 0.17f, inset + unit * 0.16f, inset + unit * 0.08f, inset + unit * 0.28f, inset + unit * 0.08f);
            CGContextAddCurveToPoint(context, inset + unit * 0.37f, inset + unit * 0.08f, inset + unit * 0.45f, inset + unit * 0.13f, inset + unit * 0.5f, inset + unit * 0.21f);
            CGContextAddCurveToPoint(context, inset + unit * 0.55f, inset + unit * 0.13f, inset + unit * 0.63f, inset + unit * 0.08f, inset + unit * 0.72f, inset + unit * 0.08f);
            CGContextAddCurveToPoint(context, inset + unit * 0.84f, inset + unit * 0.08f, inset + unit * 0.96f, inset + unit * 0.17f, inset + unit * 0.96f, inset + unit * 0.33f);
            CGContextAddCurveToPoint(context, inset + unit * 0.96f, inset + unit * 0.52f, inset + unit * 0.82f, inset + unit * 0.70f, inset + unit * 0.5f, inset + unit * 0.92f);
            CGContextClosePath(context);
            CGContextFillPath(context);
        }
        else
        {
            CGContextSetStrokeColorWithColor(context, color.CGColor);
            CGContextSetLineWidth(context, 1.2f);
            CGContextSetLineCap(context, kCGLineCapRound);
            CGContextSetLineJoin(context, kCGLineJoinRound);
            CGContextMoveToPoint(context, 2.0f, 7.5f);
            CGContextAddLineToPoint(context, 4.0f, 9.5f);
            CGContextAddLineToPoint(context, 8.0f, 4.5f);
            CGContextMoveToPoint(context, 6.0f, 8.5f);
            CGContextAddLineToPoint(context, 7.0f, 9.5f);
            CGContextAddLineToPoint(context, 11.0f, 4.5f);
            CGContextStrokePath(context);
        }
    });
    if (image != nil)
        [cache setObject:image forKey:cacheKey];
    return image;
}

@implementation TGMessageReactionPeerCollectionItem

+ (NSString *)dateTextForDate:(int32_t)date
{
    if (date <= 0)
        return nil;

    time_t dateTime = (time_t)date;
    time_t currentTime = time(NULL);
    time_t previousDayTime = currentTime - 24 * 60 * 60;
    struct tm dateInfo;
    struct tm currentInfo;
    struct tm previousDayInfo;
    TGDateUtilsLocalTime(dateTime, &dateInfo);
    TGDateUtilsLocalTime(currentTime, &currentInfo);
    TGDateUtilsLocalTime(previousDayTime, &previousDayInfo);

    NSString *timeText = [TGDateUtils stringForShortTime:date];
    if (dateInfo.tm_year == currentInfo.tm_year && dateInfo.tm_yday == currentInfo.tm_yday)
        return [[NSString alloc] initWithFormat:TGLocalized(@"Time.TodayAt"), timeText];
    if (dateInfo.tm_year == previousDayInfo.tm_year && dateInfo.tm_yday == previousDayInfo.tm_yday)
        return [[NSString alloc] initWithFormat:TGLocalized(@"Time.YesterdayAt"), timeText];
    return [[NSString alloc] initWithFormat:TGLocalized(@"MessageReactions.DateAtTime"), [TGDateUtils stringForFullDate:date], timeText];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.highlightable = true;
        self.selectable = true;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGMessageReactionPeerCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGMessageReactionPeerRowHeight);
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_activated != nil)
        _activated();
}

- (void)bindView:(TGMessageReactionPeerCollectionItemView *)view
{
    [super bindView:view];
    if ([view isKindOfClass:[TGMessageReactionPeerCollectionItemView class]])
        [view setPeer:_peer reaction:_reaction date:_date dateIsReaction:_dateIsReaction];
}

@end

@interface TGMessageReactionPeerCollectionItemView ()
{
    TGLetteredAvatarView *_avatarView;
    UILabel *_nameLabel;
    UILabel *_dateLabel;
    UIImageView *_dateIconView;
    TGMessageReactionGlyphView *_glyphView;

    id _peer;
    bool _dateIsReaction;
}

@end

@implementation TGMessageReactionPeerCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGMessageReactionPeerAvatarSide, TGMessageReactionPeerAvatarSide)];
        [_avatarView setSingleFontSize:18.0f doubleFontSize:18.0f useBoldFont:true];
        _avatarView.fadeTransition = true;
        [self addSubview:_avatarView];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.backgroundColor = [UIColor clearColor];
        _nameLabel.font = TGMediumSystemFontOfSize(16.0f);
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_nameLabel];

        _dateLabel = [[UILabel alloc] init];
        _dateLabel.backgroundColor = [UIColor clearColor];
        _dateLabel.font = TGSystemFontOfSize(13.0f);
        _dateLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_dateLabel];

        _dateIconView = [[UIImageView alloc] init];
        _dateIconView.contentMode = UIViewContentModeCenter;
        [self addSubview:_dateIconView];

        _glyphView = [[TGMessageReactionGlyphView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGMessageReactionPeerGlyphSide, TGMessageReactionPeerGlyphSide)];
        [self addSubview:_glyphView];

        if (TGIsRTL())
        {
            _nameLabel.textAlignment = NSTextAlignmentRight;
            _dateLabel.textAlignment = NSTextAlignmentRight;
        }

        self.separatorInset = 15.0f + TGMessageReactionPeerAvatarSide + 12.0f;
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _nameLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _dateLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _glyphView.placeholderColor = [presentation.pallete.collectionMenuVariantColor colorWithAlphaComponent:0.4f];
    [self updateDateIcon];
    if (_peer != nil)
        [TGMessageReactionAvatarsView loadPeer:_peer intoAvatarView:_avatarView diameter:TGMessageReactionPeerAvatarSide presentation:presentation];
}

- (void)updateDateIcon
{
    _dateIconView.image = _dateLabel.text.length != 0 ? TGMessageReactionPeerDateIcon(_dateIsReaction, self.presentation.pallete.collectionMenuVariantColor) : nil;
}

- (void)setPeer:(id)peer reaction:(NSString *)reaction date:(int32_t)date dateIsReaction:(bool)dateIsReaction
{
    _peer = peer;
    _dateIsReaction = dateIsReaction;
    _nameLabel.text = [TGMessageReactionAvatarsView titleForPeer:peer];
    _dateLabel.text = [TGMessageReactionPeerCollectionItem dateTextForDate:date];
    _dateLabel.hidden = _dateLabel.text.length == 0;
    _dateIconView.hidden = _dateLabel.hidden;
    [self updateDateIcon];
    [TGMessageReactionAvatarsView loadPeer:peer intoAvatarView:_avatarView diameter:TGMessageReactionPeerAvatarSide presentation:self.presentation];
    _glyphView.reaction = reaction;
    _glyphView.hidden = reaction.length == 0;

    NSMutableArray *accessibilityParts = [[NSMutableArray alloc] init];
    if (_nameLabel.text.length != 0)
        [accessibilityParts addObject:_nameLabel.text];
    if (!_glyphView.hidden && _glyphView.accessibilityLabel.length != 0)
        [accessibilityParts addObject:_glyphView.accessibilityLabel];
    if (_dateLabel.text.length != 0)
        [accessibilityParts addObject:_dateLabel.text];
    self.isAccessibilityElement = true;
    self.accessibilityLabel = [accessibilityParts componentsJoinedByString:@", "];
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self setNeedsLayout];
}

- (CGRect)directedFrame:(CGRect)frame
{
    if (!TGIsRTL())
        return frame;
    frame.origin.x = self.bounds.size.width - CGRectGetMaxX(frame);
    return frame;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    bool classic = [TGPresentation classicThemeStyle];
    CGRect contentFrame = classic ? [self classicIOS6GroupedFrame] : CGRectMake(self.safeAreaInset.left, 0.0f, MAX(0.0f, size.width - self.safeAreaInset.left - self.safeAreaInset.right), size.height);
    CGFloat sideInset = classic ? 10.0f : 15.0f;
    CGFloat left = CGRectGetMinX(contentFrame) + sideInset;
    CGFloat right = CGRectGetMaxX(contentFrame) - sideInset;

    CGRect avatarFrame = CGRectMake(left, CGFloor((size.height - TGMessageReactionPeerAvatarSide) / 2.0f), TGMessageReactionPeerAvatarSide, TGMessageReactionPeerAvatarSide);
    _avatarView.frame = [self directedFrame:avatarFrame];

    bool hasGlyph = !_glyphView.hidden;
    CGRect glyphFrame = CGRectMake(right - TGMessageReactionPeerGlyphSide, CGFloor((size.height - TGMessageReactionPeerGlyphSide) / 2.0f), TGMessageReactionPeerGlyphSide, TGMessageReactionPeerGlyphSide);
    _glyphView.frame = [self directedFrame:glyphFrame];

    CGFloat textLeft = CGRectGetMaxX(avatarFrame) + 12.0f;
    CGFloat textRight = hasGlyph ? CGRectGetMinX(glyphFrame) - 8.0f : right;
    CGFloat textWidth = MAX(0.0f, textRight - textLeft);
    if (_dateLabel.hidden)
    {
        _nameLabel.frame = [self directedFrame:CGRectMake(textLeft, CGFloor((size.height - 21.0f) / 2.0f), textWidth, 21.0f)];
        return;
    }

    CGFloat contentTop = CGFloor((size.height - 38.0f) / 2.0f);
    _nameLabel.frame = [self directedFrame:CGRectMake(textLeft, contentTop, textWidth, 21.0f)];
    CGFloat iconAdvance = TGMessageReactionPeerIconSide + 3.0f;
    _dateIconView.frame = [self directedFrame:CGRectMake(textLeft - 1.0f, contentTop + 22.0f, TGMessageReactionPeerIconSide, TGMessageReactionPeerIconSide)];
    _dateLabel.frame = [self directedFrame:CGRectMake(textLeft + iconAdvance, contentTop + 21.0f, MAX(0.0f, textWidth - iconAdvance), 17.0f)];
}

@end
