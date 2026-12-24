#import "TGWalletUI.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDateUtils.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGDatabase.h"
#import "TGStarGift.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedPhotoSignals.h"
#import "TGSharedMediaSignals.h"
#import "TGPresentation.h"
#import "TGStarGiftTileView.h"
#import "TGWalletCard.h"
#import "TGWalletModels.h"
#import "TGWalletCardView.h"

static const CGFloat TGWalletTransactionAvatarSide = 40.0f;
static const CGFloat TGWalletTransactionAvatarIconInset = 6.0f;

UIColor *TGWalletConstructiveColor(TGPresentation *presentation)
{
    return presentation.pallete.isDark ? UIColorRGB(0x08a723) : UIColorRGB(0x00c900);
}

UIImage *TGWalletGradientCircleImage(CGFloat diameter, uint32_t topColor, uint32_t bottomColor)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    NSString *key = [[NSString alloc] initWithFormat:@"%.1f_%06x_%06x", diameter, topColor & 0xffffff, bottomColor & 0xffffff];
    UIImage *image = cache[key];
    if (image != nil)
        return image;
    UIColor *top = UIColorRGB(topColor);
    UIColor *bottom = UIColorRGB(bottomColor);
    image = OGPlatformRenderImage(CGSizeMake(diameter, diameter), 0.0f, false, ^(CGContextRef context)
    {
        CGRect rect = CGRectMake(0.0f, 0.0f, diameter, diameter);
        CGContextAddEllipseInRect(context, rect);
        CGContextClip(context);
        OGPlatformDrawVerticalGradient(context, rect, top, bottom);
    });
    if (image != nil)
        cache[key] = image;
    return image;
}

UIImage *TGWalletTintedIcon(NSString *name, UIColor *color)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    if (color == nil)
        return TGImageNamed(name);
    CGFloat red = 0.0f, green = 0.0f, blue = 0.0f, alpha = 0.0f;
    if (!TGColorGetRGBA(color, &red, &green, &blue, &alpha))
        return TGTintedImage(TGImageNamed(name), color);
    NSString *key = [[NSString alloc] initWithFormat:@"%@_%.3f_%.3f_%.3f_%.3f", name, red, green, blue, alpha];
    UIImage *image = cache[key];
    if (image == nil)
    {
        image = TGTintedImage(TGImageNamed(name), color);
        if (image != nil)
            cache[key] = image;
    }
    return image;
}

static UIImage *TGWalletWhiteIcon(NSString *name)
{
    return TGWalletTintedIcon(name, [UIColor whiteColor]);
}

static bool TGWalletDateMonthFirst(void)
{
    static bool monthFirst = false;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *format = OGPlatformDateFormatFromTemplate(@"MMMd", 0, [NSLocale currentLocale]);
        NSRange month = [format rangeOfString:@"M"];
        NSRange day = [format rangeOfString:@"d"];
        monthFirst = month.location != NSNotFound && day.location != NSNotFound && month.location < day.location;
    });
    return monthFirst;
}

NSString *TGWalletCompactDateText(int32_t date)
{
    struct tm timeinfo;
    TGDateUtilsLocalTime((time_t)date, &timeinfo);
    NSString *month = TGMonthNameShort(timeinfo.tm_mon);
    if (TGWalletDateMonthFirst())
        return [[NSString alloc] initWithFormat:@"%@ %02d", month, timeinfo.tm_mday];
    return [[NSString alloc] initWithFormat:@"%02d %@", timeinfo.tm_mday, month];
}

NSString *TGWalletTransactionDateText(int32_t date)
{
    struct tm timeinfo;
    TGDateUtilsLocalTime((time_t)date, &timeinfo);
    NSString *time = [TGDateUtils stringForShortTimeWithHours:timeinfo.tm_hour minutes:timeinfo.tm_min];
    return [[NSString alloc] initWithFormat:TGLocalized(@"Time.MediumDate"), TGWalletCompactDateText(date), time];
}

NSString *TGWalletSignedGramAmountText(int64_t value, NSInteger maxDecimalPositions)
{
    NSString *magnitude = TGWalletFormatGramAmount(value < 0 ? -value : value, maxDecimalPositions);
    return [(value < 0 ? @"–" : @"+") stringByAppendingString:magnitude];
}

CGRect TGWalletCollectionContentFrame(TGCollectionItemView *view)
{
    CGRect frame = [view classicIOS6GroupedFrame];
    if (CGRectEqualToRect(frame, view.bounds))
    {
        frame.origin.x += view.safeAreaInset.left;
        frame.size.width = MAX(0.0f, frame.size.width - view.safeAreaInset.left - view.safeAreaInset.right);
    }
    return frame;
}

NSString *TGWalletPeerDisplayName(int64_t peerId)
{
    if (peerId == 0)
        return nil;
    if (TGPeerIdIsUser(peerId))
    {
        NSString *name = [[TGDatabaseInstance() loadUser:peerId] displayName];
        return name.length != 0 ? name : nil;
    }
    NSString *title = [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
    return title.length != 0 ? title : nil;
}

SSignal *TGWalletNftImageSignal(TGWalletNftItem *item, CGSize size, CGFloat cornerRadius, bool largeImage)
{
    NSString *url = largeImage ? [item imageUrl] : [item thumbnailUrl];
    if (url.length == 0)
        return nil;
    NSString *variant = [[NSString alloc] initWithFormat:@"walletNft%dx%d_%d", (int)size.width, (int)size.height, (int)cornerRadius];
    return [TGSharedPhotoSignals cachedExternalThumbnail:url size:size pixelProcessingBlock:cornerRadius > FLT_EPSILON ? [TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:cornerRadius] : nil cacheVariantKey:variant threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] diskCache:[TGSharedMediaUtils sharedMediaTemporaryPersistentCache]];
}

UIImage *TGWalletNftPlaceholderImage(TGWalletNftItem *item, CGSize size, CGFloat cornerRadius, UIColor *placeholderColor)
{
    TGStarGift *gift = item.gift;
    if (gift.hasBackdrop)
        return TGStarGiftBackdropImage(size, UIColorRGB((uint32_t)gift.backdropCenterColor), UIColorRGB((uint32_t)gift.backdropEdgeColor), cornerRadius);
    return OGPlatformRenderImage(size, 0.0f, false, ^(CGContextRef context)
    {
        CGContextSetFillColorWithColor(context, placeholderColor.CGColor);
        OGPlatformAddRoundedRectPath(context, CGRectMake(0.0f, 0.0f, size.width, size.height), cornerRadius);
        CGContextFillPath(context);
    });
}

@interface TGWalletAmountView ()
{
    UILabel *_integralLabel;
    UILabel *_fractionalLabel;
    UILabel *_suffixLabel;
    UIImageView *_iconView;
}

@end

@implementation TGWalletAmountView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        _integralLabel = [[UILabel alloc] init];
        _integralLabel.backgroundColor = [UIColor clearColor];
        [self addSubview:_integralLabel];
        _fractionalLabel = [[UILabel alloc] init];
        _fractionalLabel.backgroundColor = [UIColor clearColor];
        [self addSubview:_fractionalLabel];
        _suffixLabel = [[UILabel alloc] init];
        _suffixLabel.backgroundColor = [UIColor clearColor];
        _suffixLabel.hidden = true;
        [self addSubview:_suffixLabel];
        _iconView = [[UIImageView alloc] init];
        _iconView.hidden = true;
        [self addSubview:_iconView];
        _iconSpacing = 3.0f;
        _suffixSpacing = 8.0f;
    }
    return self;
}

- (void)setText:(NSString *)text integralFont:(UIFont *)integralFont fractionalFont:(UIFont *)fractionalFont color:(UIColor *)color
{
    NSString *separator = TGWalletDecimalSeparator();
    NSRange range = text.length == 0 ? NSMakeRange(NSNotFound, 0) : [text rangeOfString:separator];
    _integralLabel.font = integralFont;
    _fractionalLabel.font = fractionalFont;
    _suffixLabel.font = fractionalFont;
    _integralLabel.textColor = color;
    _fractionalLabel.textColor = color;
    if (range.location == NSNotFound)
    {
        _integralLabel.text = text;
        _fractionalLabel.text = nil;
    }
    else
    {
        _integralLabel.text = [text substringToIndex:range.location];
        _fractionalLabel.text = [text substringFromIndex:range.location];
    }
    self.accessibilityLabel = text;
    [self setNeedsLayout];
}

- (void)setIcon:(UIImage *)icon
{
    _icon = icon;
    _iconView.image = icon;
    _iconView.hidden = icon == nil;
    [self setNeedsLayout];
}

- (void)setSuffix:(NSString *)suffix
{
    _suffix = suffix;
    _suffixLabel.text = suffix;
    _suffixLabel.hidden = suffix.length == 0;
    [self setNeedsLayout];
}

- (void)setSuffixColor:(UIColor *)suffixColor
{
    _suffixColor = suffixColor;
    _suffixLabel.textColor = suffixColor;
}

static CGFloat TGWalletLabelWidth(UILabel *label)
{
    if (label.text.length == 0)
        return 0.0f;
    return CGCeil(OGPlatformTextSize(label.text, label.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width);
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
    CGFloat width = TGWalletLabelWidth(_integralLabel) + TGWalletLabelWidth(_fractionalLabel);
    if (_suffix.length != 0)
        width += _suffixSpacing + TGWalletLabelWidth(_suffixLabel);
    if (_icon != nil)
        width += _iconSpacing + _icon.size.width;
    CGFloat height = CGCeil(OGPlatformFontLineHeight(_integralLabel.font));
    if (_icon != nil)
        height = MAX(height, _icon.size.height);
    return CGSizeMake(width, height);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat integralHeight = CGCeil(OGPlatformFontLineHeight(_integralLabel.font));
    CGFloat fractionalHeight = CGCeil(OGPlatformFontLineHeight(_fractionalLabel.font));
    CGFloat textTop = CGFloor((bounds.size.height - integralHeight) / 2.0f);
    CGFloat baselineOffset = CGFloor(_integralLabel.font.ascender) - CGFloor(_fractionalLabel.font.ascender);
    CGFloat x = 0.0f;
    CGFloat integralWidth = TGWalletLabelWidth(_integralLabel);
    _integralLabel.frame = CGRectMake(x, textTop, integralWidth, integralHeight);
    x += integralWidth;
    CGFloat fractionalWidth = TGWalletLabelWidth(_fractionalLabel);
    _fractionalLabel.frame = CGRectMake(x, textTop + baselineOffset, fractionalWidth, fractionalHeight);
    x += fractionalWidth;
    if (_suffix.length != 0)
    {
        x += _suffixSpacing;
        CGFloat suffixWidth = TGWalletLabelWidth(_suffixLabel);
        _suffixLabel.frame = CGRectMake(x, textTop + baselineOffset, suffixWidth, fractionalHeight);
        x += suffixWidth;
    }
    if (_icon != nil)
    {
        x += _iconSpacing;
        CGSize iconSize = _icon.size;
        _iconView.frame = CGRectMake(x, CGFloor((bounds.size.height - iconSize.height) / 2.0f) + _iconOffsetY, iconSize.width, iconSize.height);
    }
}

@end

@interface TGWalletTransactionAvatarView ()
{
    TGLetteredAvatarView *_avatarView;
    UIImageView *_backgroundView;
    UIImageView *_iconView;
    int64_t _peerId;
}

@end

@implementation TGWalletTransactionAvatarView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGWalletTransactionAvatarSide, TGWalletTransactionAvatarSide)];
        [_avatarView setSingleFontSize:16.0f doubleFontSize:16.0f useBoldFont:true];
        _avatarView.userInteractionEnabled = false;
        _avatarView.hidden = true;
        [self addSubview:_avatarView];
        _backgroundView = [[UIImageView alloc] init];
        [self addSubview:_backgroundView];
        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];
    }
    return self;
}

+ (bool)transaction:(TGWalletTransaction *)transaction isSelfTransferForWalletAddress:(NSString *)walletAddress
{
    if (transaction.keyChange || transaction.nft != nil)
        return false;
    return TGWalletAddressesEqual(transaction.peer.address, walletAddress);
}

+ (TGWalletTransactionAvatarKind)avatarKindForTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress
{
    if (transaction.keyChange)
        return TGWalletTransactionAvatarKindKey;
    if (transaction.peer.kind == TGWalletTransactionPeerKindOnramp)
    {
        if ([transaction.peer.providerName isEqualToString:@"MoonPay"])
            return TGWalletTransactionAvatarKindCard;
        if ([transaction.peer.providerName isEqualToString:@"Walt"])
            return TGWalletTransactionAvatarKindWalt;
    }
    if ([self transaction:transaction isSelfTransferForWalletAddress:walletAddress])
        return TGWalletTransactionAvatarKindIncoming;
    return transaction.direction == TGWalletTransactionDirectionIncoming ? TGWalletTransactionAvatarKindIncoming : TGWalletTransactionAvatarKindOutgoing;
}

- (void)setTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress presentation:(TGPresentation *)presentation
{
    TGWalletTransactionPeerKind peerKind = transaction.peer.kind;
    bool hasPeer = !transaction.keyChange && (peerKind == TGWalletTransactionPeerKindUser || peerKind == TGWalletTransactionPeerKindChannel) && transaction.peer.peerId != 0;
    _avatarView.hidden = !hasPeer;
    _backgroundView.hidden = hasPeer;
    _iconView.hidden = hasPeer;
    if (hasPeer)
    {
        if (_peerId != transaction.peer.peerId)
        {
            _peerId = transaction.peer.peerId;
            TGStarGiftSetPeerAvatar(_avatarView, _peerId, TGWalletTransactionAvatarSide, presentation);
        }
        return;
    }
    _peerId = 0;

    CGFloat iconInset = TGWalletTransactionAvatarIconInset;
    CGFloat rotation = 0.0f;
    switch ([TGWalletTransactionAvatarView avatarKindForTransaction:transaction walletAddress:walletAddress])
    {
        case TGWalletTransactionAvatarKindKey:
            _backgroundView.image = TGWalletGradientCircleImage(TGWalletTransactionAvatarSide, 0x9aa0ac, 0xb8bdc7);
            _iconView.image = TGWalletWhiteIcon(@"WalletTransactionKey.png");
            iconInset = 7.0f;
            break;
        case TGWalletTransactionAvatarKindCard:
            _backgroundView.image = TGWalletGradientCircleImage(TGWalletTransactionAvatarSide, 0x2a9ef1, 0x72d5fd);
            _iconView.image = TGWalletWhiteIcon(@"WalletTransactionCard.png");
            iconInset = 5.0f;
            break;
        case TGWalletTransactionAvatarKindWalt:
            _backgroundView.image = TGWalletGradientCircleImage(TGWalletTransactionAvatarSide, 0x2a9ef1, 0x72d5fd);
            _iconView.image = TGWalletWhiteIcon(@"WalletTransactionWalt.png");
            iconInset = 5.0f;
            break;
        case TGWalletTransactionAvatarKindIncoming:
            _backgroundView.image = TGWalletGradientCircleImage(TGWalletTransactionAvatarSide, 0x32b83b, 0x87d93b);
            _iconView.image = TGImageNamed(@"WalletTransactionArrow.png");
            rotation = (CGFloat)M_PI;
            break;
        case TGWalletTransactionAvatarKindOutgoing:
        case TGWalletTransactionAvatarKindNone:
            _backgroundView.image = TGWalletGradientCircleImage(TGWalletTransactionAvatarSide, 0x2a9ef1, 0x72d5fd);
            _iconView.image = TGImageNamed(@"WalletTransactionArrow.png");
            break;
    }
    _iconView.transform = CGAffineTransformIdentity;
    _iconView.frame = CGRectInset(CGRectMake(0.0f, 0.0f, TGWalletTransactionAvatarSide, TGWalletTransactionAvatarSide), iconInset, iconInset);
    _iconView.transform = CGAffineTransformMakeRotation(rotation);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect frame = CGRectMake(0.0f, 0.0f, TGWalletTransactionAvatarSide, TGWalletTransactionAvatarSide);
    _avatarView.frame = frame;
    _backgroundView.frame = frame;
}

@end

static UIFont *TGWalletAddressValueFont(void)
{
    return TGWalletMonospaceFont(15.0f, false);
}

@interface TGWalletAddressValueView ()
{
    NSArray *_groupLabels;
}

@end

@implementation TGWalletAddressValueView

- (instancetype)initWithAddress:(NSString *)address primaryColor:(UIColor *)primaryColor secondaryColor:(UIColor *)secondaryColor
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _address = address;
        NSArray *groups = TGWalletAddressGroups(address ?: @"");
        NSMutableArray *labels = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < groups.count; index++)
        {
            UILabel *label = [[UILabel alloc] init];
            label.backgroundColor = [UIColor clearColor];
            label.font = TGWalletAddressValueFont();
            label.text = [groups objectAtIndex:index];
            NSUInteger row = index / 4;
            NSUInteger column = index % 4;
            label.textColor = (row + column) % 2 == 0 ? primaryColor : secondaryColor;
            label.userInteractionEnabled = false;
            [self addSubview:label];
            [labels addObject:label];
        }
        _groupLabels = labels;
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = address;
    }
    return self;
}

- (CGSize)groupSize
{
    UIFont *font = TGWalletAddressValueFont();
    return CGSizeMake(CGCeil(OGPlatformTextSize(@"0000", font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width), CGCeil(OGPlatformFontLineHeight(font)));
}

- (CGFloat)spaceWidth
{
    return CGCeil(OGPlatformTextSize(@"0", TGWalletAddressValueFont(), CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width);
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
    CGSize groupSize = [self groupSize];
    NSUInteger rows = (_groupLabels.count + 3) / 4;
    NSUInteger columns = MIN((NSUInteger)4, _groupLabels.count);
    CGFloat width = columns * groupSize.width + (columns > 0 ? (columns - 1) * [self spaceWidth] : 0.0f);
    return CGSizeMake(width, rows * groupSize.height);
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize groupSize = [self groupSize];
    CGFloat spaceWidth = [self spaceWidth];
    for (NSUInteger index = 0; index < _groupLabels.count; index++)
    {
        UILabel *label = [_groupLabels objectAtIndex:index];
        label.frame = CGRectMake((index % 4) * (groupSize.width + spaceWidth), (index / 4) * groupSize.height, groupSize.width, groupSize.height);
    }
}

@end

UILabel *TGWalletInfoTableLabel(NSString *text, UIColor *color)
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = TGSystemFontOfSize(15.0f);
    label.textColor = color;
    label.text = text;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    return label;
}

UIColor *TGWalletSheetControlColor(TGPresentationPallete *pallete)
{
    return TGStarGiftMixedColor(pallete.menuBackgroundColor, pallete.menuTextColor, pallete.isDark ? 0.08f : 0.05f);
}

@interface TGWalletInfoTableRow : NSObject

@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIView *valueView;

@end

@implementation TGWalletInfoTableRow

@end

@interface TGWalletInfoTableView ()
{
    TGPresentationPallete *_pallete;
    UIView *_titleColumnView;
    UIView *_verticalSeparatorView;
    NSMutableArray *_rows;
    NSMutableArray *_separators;
    UIColor *_borderColor;
}

@end

@implementation TGWalletInfoTableView

- (instancetype)initWithPallete:(TGPresentationPallete *)pallete
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _pallete = pallete;
        _rows = [[NSMutableArray alloc] init];
        _separators = [[NSMutableArray alloc] init];
        _borderColor = TGStarGiftMixedColor(pallete.menuBackgroundColor, pallete.menuSeparatorColor, 0.6f);
        self.clipsToBounds = true;
        self.layer.cornerRadius = 14.0f;
        self.layer.borderWidth = 1.0f;
        self.layer.borderColor = _borderColor.CGColor;
        _titleColumnView = [[UIView alloc] init];
        _titleColumnView.backgroundColor = TGWalletSheetControlColor(pallete);
        _titleColumnView.userInteractionEnabled = false;
        [self addSubview:_titleColumnView];
        _verticalSeparatorView = [[UIView alloc] init];
        _verticalSeparatorView.backgroundColor = _borderColor;
        [self addSubview:_verticalSeparatorView];
    }
    return self;
}

- (void)addRowWithTitle:(NSString *)title valueView:(UIView *)valueView
{
    if (_rows.count != 0)
    {
        UIView *separator = [[UIView alloc] init];
        separator.backgroundColor = _borderColor;
        [self addSubview:separator];
        [_separators addObject:separator];
    }
    TGWalletInfoTableRow *row = [[TGWalletInfoTableRow alloc] init];
    row.titleLabel = TGWalletInfoTableLabel(title, _pallete.menuTextColor);
    row.valueView = valueView;
    [self addSubview:row.titleLabel];
    [self addSubview:valueView];
    [_rows addObject:row];
}

- (bool)isEmpty
{
    return _rows.count == 0;
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat titleColumnWidth = 100.0f;
    for (TGWalletInfoTableRow *row in _rows)
        titleColumnWidth = MAX(titleColumnWidth, CGCeil([row.titleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].width) + 24.0f);
    titleColumnWidth = MIN(titleColumnWidth, CGFloor(width * 0.45f));
    CGFloat valueX = titleColumnWidth + 12.0f;
    CGFloat valueWidth = MAX(1.0f, width - valueX - 12.0f);
    CGFloat y = 0.0f;
    for (NSUInteger index = 0; index < _rows.count; index++)
    {
        TGWalletInfoTableRow *row = [_rows objectAtIndex:index];
        CGSize titleSize = [row.titleLabel sizeThatFits:CGSizeMake(titleColumnWidth - 24.0f, CGFLOAT_MAX)];
        CGSize valueSize = [row.valueView sizeThatFits:CGSizeMake(valueWidth, CGFLOAT_MAX)];
        valueSize.width = MIN(valueWidth, CGCeil(valueSize.width));
        valueSize.height = CGCeil(valueSize.height);
        CGFloat contentHeight = MAX(CGCeil(titleSize.height), valueSize.height);
        CGFloat rowHeight = MAX(40.0f, contentHeight + 22.0f);
        if (apply)
        {
            row.titleLabel.frame = CGRectMake(12.0f, y + 11.0f, titleColumnWidth - 24.0f, CGCeil(titleSize.height));
            row.valueView.frame = CGRectMake(valueX, y + CGFloor((rowHeight - valueSize.height) / 2.0f), [row.valueView isKindOfClass:[UILabel class]] ? valueWidth : valueSize.width, valueSize.height);
        }
        y += rowHeight;
        if (apply && index < _separators.count)
            ((UIView *)[_separators objectAtIndex:index]).frame = CGRectMake(0.0f, y - 1.0f, width, 1.0f);
    }
    if (apply)
    {
        _titleColumnView.frame = CGRectMake(0.0f, 0.0f, titleColumnWidth, y);
        _verticalSeparatorView.frame = CGRectMake(titleColumnWidth - 1.0f, 0.0f, 1.0f, y);
    }
    return y;
}

@end
