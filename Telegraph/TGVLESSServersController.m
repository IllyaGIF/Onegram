#import "TGVLESSServersController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGPresentation.h"
#import "TGTelegramNetworking.h"
#import "TGCollectionItem.h"
#import "TGEditableCollectionItemView.h"
#import "TGHeaderCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGAccessChecker.h"
#import "TGQRCodeScanController.h"

#import "../OnegramPlatform/OGPlatformQRCode.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "../OnegramCore/VLESSConfig.h"
#import "../OnegramCore/VLESSSubscriptions.h"
#import "../OnegramCore/VLESSLatency.h"
#import "../OnegramCore/VLESSCertificateTrust.h"
#import "../OnegramCore/AWGPremium.h"
#import "../OnegramCore/AWGBundle.h"

static const CGFloat TGVLESSEntryRowHeight = 58.0f;
static const CGFloat TGVLESSEntryCheckInset = 44.0f;
static const CGFloat TGVLESSEntryPlainInset = 15.0f;
static const CGFloat TGVLESSFlagWidth = 24.0f;
static const CGFloat TGVLESSFlagHeight = 18.0f;
static const CGFloat TGVLESSFlagSpacing = 10.0f;

static CGFloat TGVLESSClassicInset(void)
{
    return [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
}

static CGFloat TGVLESSTextHeight(NSString *text, UIFont *font, CGFloat width)
{
    if (text.length == 0 || width <= 0.0f)
        return 0.0f;
    return CGCeil([text sizeWithFont:font constrainedToSize:CGSizeMake(width, 10000.0f) lineBreakMode:NSLineBreakByWordWrapping].height);
}

static CGFloat TGVLESSTextWidth(NSString *text, UIFont *font)
{
    if (text.length == 0)
        return 0.0f;
    return CGCeil([text sizeWithFont:font].width);
}

static NSString *TGVLESSTitleWithoutFlag(NSString *name, NSString **code)
{
    NSUInteger length = name.length;
    for (NSUInteger i = 0; i + 3 < length; i++)
    {
        unichar high = [name characterAtIndex:i], low = [name characterAtIndex:i + 1];
        unichar nextHigh = [name characterAtIndex:i + 2], nextLow = [name characterAtIndex:i + 3];
        if (high != 0xD83C || nextHigh != 0xD83C || low < 0xDDE6 || low > 0xDDFF || nextLow < 0xDDE6 || nextLow > 0xDDFF)
            continue;
        unichar letters[2] = { (unichar)('A' + low - 0xDDE6), (unichar)('A' + nextLow - 0xDDE6) };
        if (code != NULL)
            *code = [NSString stringWithCharacters:letters length:2];
        NSString *title = [name stringByReplacingCharactersInRange:NSMakeRange(i, 4) withString:@""];
        title = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        return title.length != 0 ? title : name;
    }
    return name;
}

static NSString *TGVLESSCountryCodeForName(NSString *name)
{
    static NSArray *countries = nil;
    if (countries == nil)
    {
        countries = @[
            @[@"NL", @"netherlands", @"holland", @"amsterdam", @"нидерланд", @"голланд", @"амстердам"],
            @[@"DE", @"germany", @"frankfurt", @"berlin", @"герман", @"франкфурт", @"берлин"],
            @[@"FI", @"finland", @"helsinki", @"финлянд", @"хельсинк"],
            @[@"SE", @"sweden", @"stockholm", @"швеци", @"стокгольм"],
            @[@"PL", @"poland", @"warsaw", @"польш", @"варшав"],
            @[@"LV", @"latvia", @"riga", @"латви", @"рига"],
            @[@"LT", @"lithuania", @"vilnius", @"литв", @"вильнюс"],
            @[@"EE", @"estonia", @"tallinn", @"эстони", @"таллин"],
            @[@"RU", @"russia", @"moscow", @"росси", @"москв"],
            @[@"KZ", @"kazakhstan", @"almaty", @"казах", @"алмат"],
            @[@"TR", @"turkey", @"turkiye", @"türkiye", @"istanbul", @"турци", @"стамбул"],
            @[@"AE", @"emirates", @"dubai", @"эмират", @"дубай"],
            @[@"JP", @"japan", @"tokyo", @"япони", @"токио"],
            @[@"SG", @"singapore", @"сингапур"],
            @[@"HK", @"hong kong", @"hongkong", @"гонконг"],
            @[@"CA", @"canada", @"toronto", @"канад", @"торонто"],
            @[@"AU", @"australia", @"sydney", @"австрали", @"сидне"],
            @[@"CH", @"switzerland", @"zurich", @"швейцари", @"цюрих"],
            @[@"AT", @"austria", @"vienna", @"австри", @"вена"],
            @[@"IT", @"italy", @"milan", @"итали", @"милан"],
            @[@"ES", @"spain", @"madrid", @"испани", @"мадрид"],
            @[@"CZ", @"czech", @"prague", @"чехи", @"прага"],
            @[@"RO", @"romania", @"bucharest", @"румыни", @"бухарест"],
            @[@"MD", @"moldova", @"chisinau", @"молдов", @"кишин"],
            @[@"UA", @"ukraine", @"kyiv", @"kiev", @"украин", @"киев"],
            @[@"BG", @"bulgaria", @"sofia", @"болгари", @"софия"],
            @[@"HU", @"hungary", @"budapest", @"венгри", @"будапешт"],
            @[@"NO", @"norway", @"oslo", @"норвеги", @"осло"],
            @[@"DK", @"denmark", @"copenhagen", @"дани", @"копенгаген"],
            @[@"IE", @"ireland", @"dublin", @"ирланди", @"дублин"],
            @[@"IS", @"iceland", @"reykjavik", @"исланди", @"рейкьявик"],
            @[@"PT", @"portugal", @"lisbon", @"португали", @"лиссабон"],
            @[@"GR", @"greece", @"athens", @"греци", @"афин"],
            @[@"RS", @"serbia", @"belgrade", @"серби", @"белград"],
            @[@"IL", @"israel", @"tel aviv", @"израил", @"тель-авив"],
            @[@"ID", @"indonesia", @"jakarta", @"индонези", @"джакарт"],
            @[@"IN", @"india", @"mumbai", @"инди", @"мумба"],
            @[@"KR", @"korea", @"seoul", @"коре", @"сеул"],
            @[@"TW", @"taiwan", @"taipei", @"тайван", @"тайбэй"],
            @[@"BR", @"brazil", @"sao paulo", @"бразили", @"сан-паулу"],
            @[@"AR", @"argentina", @"buenos aires", @"аргентин"],
            @[@"MX", @"mexico", @"мексик"],
            @[@"GE", @"georgia", @"tbilisi", @"грузи", @"тбилиси"],
            @[@"AM", @"armenia", @"yerevan", @"армени", @"ереван"],
            @[@"AZ", @"azerbaijan", @"baku", @"азербайджан", @"баку"],
            @[@"BY", @"belarus", @"minsk", @"беларус", @"белорус", @"минск"],
            @[@"UZ", @"uzbekistan", @"tashkent", @"узбекистан", @"ташкент"],
            @[@"KG", @"kyrgyz", @"bishkek", @"кыргыз", @"киргиз", @"бишкек"],
            @[@"CY", @"cyprus", @"кипр"],
            @[@"LU", @"luxembourg", @"люксембург"],
            @[@"BE", @"belgium", @"brussels", @"бельги", @"брюссел"],
            @[@"SK", @"slovakia", @"bratislava", @"словаки", @"братислав"],
            @[@"SI", @"slovenia", @"ljubljana", @"словени", @"любляна"],
            @[@"HR", @"croatia", @"zagreb", @"хорвати", @"загреб"],
            @[@"FR", @"france", @"paris", @"франци", @"париж"],
            @[@"GB", @"united kingdom", @"britain", @"england", @"london", @"великобритани", @"англи", @"лондон"],
            @[@"US", @"united states", @"america", @"new york", @"los angeles", @"chicago", @"dallas", @"miami", @"сша", @"америк", @"нью-йорк", @"лос-анджелес"]
        ];
    }

    NSString *lowercase = [name lowercaseString];
    for (NSArray *country in countries)
    {
        for (NSUInteger i = 1; i < country.count; i++)
        {
            if ([lowercase rangeOfString:[country objectAtIndex:i]].location != NSNotFound)
                return [country objectAtIndex:0];
        }
    }

    NSMutableSet *codes = [[NSMutableSet alloc] init];
    for (NSArray *country in countries)
        [codes addObject:[country objectAtIndex:0]];
    for (NSString *token in [name componentsSeparatedByCharactersInSet:[[NSCharacterSet letterCharacterSet] invertedSet]])
    {
        if ([token isEqualToString:@"UK"])
            return @"GB";
        if ([codes containsObject:token])
            return token;
    }
    return nil;
}

static UIImage *TGVLESSFlagImage(NSString *code)
{
    if (code.length != 2)
        return nil;
    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    NSString *key = [code lowercaseString];
    id image = [cache objectForKey:key];
    if (image == nil)
    {
        NSString *path = [[NSBundle mainBundle] pathForResource:key ofType:@"png" inDirectory:@"Flags"];
        image = (path != nil ? [UIImage imageWithContentsOfFile:path] : nil) ?: [NSNull null];
        [cache setObject:image forKey:key];
    }
    return [image isKindOfClass:[UIImage class]] ? image : nil;
}

@interface TGVLESSEntryCollectionItemView : TGEditableCollectionItemView
{
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UILabel *_latencyLabel;
    UIImageView *_checkView;
    UIImageView *_flagView;
    UIColor *_latencyColor;
    bool _checkable;
    bool _checked;
    bool _subtitleIsError;
}

@property (nonatomic, copy) void (^removeRequested)(void);

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle subtitleIsError:(bool)subtitleIsError;
- (void)setCheckable:(bool)checkable checked:(bool)checked;
- (void)setLatencyText:(NSString *)text color:(UIColor *)color;
- (void)setFlag:(UIImage *)flag;

@end

@implementation TGVLESSEntryCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.editingContentView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGSystemFontOfSize(13.0f);
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.editingContentView addSubview:_subtitleLabel];

        _latencyLabel = [[UILabel alloc] init];
        _latencyLabel.backgroundColor = [UIColor clearColor];
        _latencyLabel.font = TGSystemFontOfSize(15.0f);
        _latencyLabel.textAlignment = NSTextAlignmentRight;
        [self.editingContentView addSubview:_latencyLabel];

        _checkView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 14.0f, 11.0f)];
        [self.editingContentView addSubview:_checkView];

        _flagView = [[UIImageView alloc] init];
        _flagView.contentMode = UIViewContentModeScaleToFill;
        _flagView.layer.cornerRadius = 3.0f;
        _flagView.clipsToBounds = true;
        [self.editingContentView addSubview:_flagView];
    }
    return self;
}

- (void)setFlag:(UIImage *)flag
{
    _flagView.image = flag;
    _flagView.hidden = flag == nil;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    _checkView.image = presentation.images.collectionMenuCheckImage;
    [self updateColors];
}

- (void)updateColors
{
    _titleLabel.textColor = _checkable && _checked ? self.presentation.pallete.collectionMenuAccentColor : self.presentation.pallete.collectionMenuTextColor;
    _subtitleLabel.textColor = _subtitleIsError ? self.presentation.pallete.collectionMenuDestructiveColor : self.presentation.pallete.collectionMenuVariantColor;
    _latencyLabel.textColor = _latencyColor ?: self.presentation.pallete.collectionMenuVariantColor;
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle subtitleIsError:(bool)subtitleIsError
{
    _titleLabel.text = title;
    _subtitleLabel.text = subtitle;
    _subtitleIsError = subtitleIsError;
    [self updateColors];
    [self setNeedsLayout];
}

- (void)setCheckable:(bool)checkable checked:(bool)checked
{
    _checkable = checkable;
    _checked = checked;
    _checkView.hidden = !checkable || !checked;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    self.separatorInset = checkable ? TGVLESSEntryCheckInset : TGVLESSEntryPlainInset;
#endif
    [self updateColors];
    [self setNeedsLayout];
}

- (void)setLatencyText:(NSString *)text color:(UIColor *)color
{
    _latencyLabel.text = text;
    _latencyColor = color;
    [self updateColors];
    [self setNeedsLayout];
}

- (void)deleteAction
{
    [super deleteAction];

    if (_removeRequested != nil)
        _removeRequested();
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGFloat classicInset = TGVLESSClassicInset();
    CGFloat editingInset = self.enableEditing && self.showsDeleteIndicator ? 38.0f : 0.0f;
    CGFloat flagLeft = (_checkable ? TGVLESSEntryCheckInset : TGVLESSEntryPlainInset) + classicInset + editingInset + self.safeAreaInset.left;
    CGFloat leftInset = flagLeft + TGVLESSFlagWidth + TGVLESSFlagSpacing;
    _flagView.frame = CGRectMake(flagLeft, CGFloor((self.editingContentView.frame.size.height - TGVLESSFlagHeight) / 2.0f), TGVLESSFlagWidth, TGVLESSFlagHeight);
    CGFloat right = self.editingContentView.frame.size.width - TGVLESSEntryPlainInset - classicInset - self.safeAreaInset.right;
    CGFloat latencyWidth = MIN(80.0f, TGVLESSTextWidth(_latencyLabel.text, _latencyLabel.font));
    CGFloat titleRight = latencyWidth > 0.0f ? right - latencyWidth - 8.0f : right;

    _titleLabel.frame = CGRectMake(leftInset, 9.0f, MAX(0.0f, titleRight - leftInset), 22.0f);
    _subtitleLabel.frame = CGRectMake(leftInset, 32.0f, MAX(0.0f, titleRight - leftInset), 17.0f);
    _latencyLabel.frame = CGRectMake(right - latencyWidth, CGFloor((self.editingContentView.frame.size.height - 20.0f) / 2.0f), latencyWidth, 20.0f);

    CGSize checkSize = _checkView.frame.size;
    _checkView.frame = CGRectMake(TGVLESSEntryPlainInset + classicInset + editingInset + self.safeAreaInset.left, CGFloor((self.editingContentView.frame.size.height - checkSize.height) / 2.0f), checkSize.width, checkSize.height);
}

@end

@interface TGVLESSEntryCollectionItem : TGCollectionItem

@property (nonatomic, strong) NSString *line;
@property (nonatomic) bool testable;
@property (nonatomic, strong) UIImage *flag;
@property (nonatomic, strong) NSString *tags;
@property (nonatomic, strong) NSString *failure;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *subtitle;
@property (nonatomic) bool subtitleIsError;
@property (nonatomic) bool checkable;
@property (nonatomic) bool checked;
@property (nonatomic, strong) NSString *latencyText;
@property (nonatomic, strong) UIColor *latencyColor;
@property (nonatomic, copy) void (^pressed)(void);
@property (nonatomic, copy) void (^removeRequested)(void);

- (void)setLatencyText:(NSString *)text color:(UIColor *)color;

@end

@implementation TGVLESSEntryCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.deselectAutomatically = true;
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGVLESSEntryCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGVLESSEntryRowHeight);
}

- (void)setPressed:(void (^)(void))pressed
{
    _pressed = [pressed copy];
    self.selectable = _pressed != nil;
    self.highlightable = _pressed != nil;
}

- (void)setFailure:(NSString *)failure
{
    if (_failure == failure || [_failure isEqualToString:failure])
        return;
    _failure = failure;
    self.subtitle = failure ?: _tags;
    self.subtitleIsError = failure != nil;
    [(TGVLESSEntryCollectionItemView *)self.boundView setTitle:self.title subtitle:self.subtitle subtitleIsError:self.subtitleIsError];
}

- (void)setLatencyText:(NSString *)text color:(UIColor *)color
{
    if ((_latencyText == text || [_latencyText isEqualToString:text]) && (_latencyColor == color || [_latencyColor isEqual:color]))
        return;
    _latencyText = text;
    _latencyColor = color;
    [(TGVLESSEntryCollectionItemView *)self.boundView setLatencyText:text color:color];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed();
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];

    TGVLESSEntryCollectionItemView *entryView = (TGVLESSEntryCollectionItemView *)view;
    [entryView setTitle:_title subtitle:_subtitle subtitleIsError:_subtitleIsError];
    [entryView setCheckable:_checkable checked:_checked];
    [entryView setLatencyText:_latencyText color:_latencyColor];
    [entryView setFlag:_flag];
    entryView.enableEditing = _removeRequested != nil;
    __weak TGVLESSEntryCollectionItem *weakSelf = self;
    entryView.removeRequested = ^
    {
        __strong TGVLESSEntryCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_removeRequested != nil)
            strongSelf->_removeRequested();
    };
}

- (void)unbindView
{
    ((TGVLESSEntryCollectionItemView *)self.boundView).removeRequested = nil;
    [super unbindView];
}

@end

@interface TGVLESSSubscriptionCollectionItem : TGCollectionItem

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *expiry;
@property (nonatomic) bool expiryIsWarning;
@property (nonatomic, strong) NSString *traffic;
@property (nonatomic) CGFloat trafficProgress;
@property (nonatomic, strong) NSString *status;
@property (nonatomic) bool statusIsError;
@property (nonatomic, strong) NSString *announce;
@property (nonatomic, copy) void (^pressed)(void);

@end

@interface TGVLESSSubscriptionCollectionItemView : TGCollectionItemView
{
    UILabel *_titleLabel;
    UILabel *_expiryLabel;
    UILabel *_trafficLabel;
    UIView *_progressTrack;
    UIView *_progressFill;
    UILabel *_statusLabel;
    UILabel *_announceLabel;
    CGFloat _progress;
    bool _expiryIsWarning;
    bool _statusIsError;
}

+ (CGFloat)contentWidthForWidth:(CGFloat)width safeAreaInset:(UIEdgeInsets)safeAreaInset;
+ (CGFloat)heightForItem:(TGVLESSSubscriptionCollectionItem *)item width:(CGFloat)width;
- (void)setItem:(TGVLESSSubscriptionCollectionItem *)item;

@end

@implementation TGVLESSSubscriptionCollectionItemView

+ (UIFont *)titleFont
{
    return TGBoldSystemFontOfSize(17.0f);
}

+ (UIFont *)detailFont
{
    return TGSystemFontOfSize(13.0f);
}

+ (UIFont *)announceFont
{
    return TGSystemFontOfSize(14.0f);
}

+ (CGFloat)contentWidthForWidth:(CGFloat)width safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    return MAX(0.0f, width - (TGVLESSEntryPlainInset + TGVLESSClassicInset()) * 2.0f - safeAreaInset.left - safeAreaInset.right);
}

+ (CGFloat)heightForItem:(TGVLESSSubscriptionCollectionItem *)item width:(CGFloat)width
{
    CGFloat height = 11.0f + 22.0f;
    if (item.traffic.length != 0)
        height += 4.0f + 17.0f + (item.trafficProgress >= 0.0f ? 8.0f : 0.0f);
    if (item.status.length != 0)
        height += 5.0f + TGVLESSTextHeight(item.status, [self detailFont], width);
    if (item.announce.length != 0)
        height += 8.0f + TGVLESSTextHeight(item.announce, [self announceFont], width);
    return height + 12.0f;
}

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = [TGVLESSSubscriptionCollectionItemView titleFont];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        _expiryLabel = [[UILabel alloc] init];
        _expiryLabel.backgroundColor = [UIColor clearColor];
        _expiryLabel.font = [TGVLESSSubscriptionCollectionItemView detailFont];
        _expiryLabel.textAlignment = NSTextAlignmentRight;
        [self addSubview:_expiryLabel];

        _trafficLabel = [[UILabel alloc] init];
        _trafficLabel.backgroundColor = [UIColor clearColor];
        _trafficLabel.font = [TGVLESSSubscriptionCollectionItemView detailFont];
        _trafficLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_trafficLabel];

        _progressTrack = [[UIView alloc] init];
        _progressTrack.layer.cornerRadius = 1.5f;
        _progressTrack.clipsToBounds = true;
        [self addSubview:_progressTrack];

        _progressFill = [[UIView alloc] init];
        [_progressTrack addSubview:_progressFill];

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.font = [TGVLESSSubscriptionCollectionItemView detailFont];
        _statusLabel.numberOfLines = 0;
        _statusLabel.lineBreakMode = NSLineBreakByWordWrapping;
        [self addSubview:_statusLabel];

        _announceLabel = [[UILabel alloc] init];
        _announceLabel.backgroundColor = [UIColor clearColor];
        _announceLabel.font = [TGVLESSSubscriptionCollectionItemView announceFont];
        _announceLabel.numberOfLines = 0;
        _announceLabel.lineBreakMode = NSLineBreakByWordWrapping;
        [self addSubview:_announceLabel];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateColors];
}

- (void)updateColors
{
    TGPresentationPallete *pallete = self.presentation.pallete;
    _titleLabel.textColor = pallete.collectionMenuTextColor;
    _expiryLabel.textColor = _expiryIsWarning ? pallete.collectionMenuDestructiveColor : pallete.collectionMenuVariantColor;
    _trafficLabel.textColor = pallete.collectionMenuVariantColor;
    _statusLabel.textColor = _statusIsError ? pallete.collectionMenuDestructiveColor : pallete.collectionMenuVariantColor;
    _announceLabel.textColor = pallete.collectionMenuTextColor;
    _progressTrack.backgroundColor = pallete.collectionMenuSeparatorColor;
    _progressFill.backgroundColor = _progress >= 0.9f ? pallete.collectionMenuDestructiveColor : pallete.collectionMenuAccentColor;
}

- (void)setItem:(TGVLESSSubscriptionCollectionItem *)item
{
    _titleLabel.text = item.title;
    _expiryLabel.text = item.expiry;
    _expiryIsWarning = item.expiryIsWarning;
    _trafficLabel.text = item.traffic;
    _trafficLabel.hidden = item.traffic.length == 0;
    _progress = item.traffic.length != 0 ? item.trafficProgress : -1.0f;
    _progressTrack.hidden = _progress < 0.0f;
    _statusLabel.text = item.status;
    _statusIsError = item.statusIsError;
    _announceLabel.text = item.announce;
    [self updateColors];
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGFloat left = TGVLESSEntryPlainInset + TGVLESSClassicInset() + self.safeAreaInset.left;
    CGFloat width = [TGVLESSSubscriptionCollectionItemView contentWidthForWidth:self.bounds.size.width safeAreaInset:self.safeAreaInset];
    CGFloat expiryWidth = MIN(CGFloor(width / 2.0f), TGVLESSTextWidth(_expiryLabel.text, _expiryLabel.font));

    CGFloat y = 11.0f;
    _titleLabel.frame = CGRectMake(left, y, MAX(0.0f, width - expiryWidth - (expiryWidth > 0.0f ? 8.0f : 0.0f)), 22.0f);
    _expiryLabel.frame = CGRectMake(left + width - expiryWidth, y + 2.0f, expiryWidth, 18.0f);
    y += 22.0f;

    if (!_trafficLabel.hidden)
    {
        y += 4.0f;
        _trafficLabel.frame = CGRectMake(left, y, width, 17.0f);
        y += 17.0f;
        if (_progress >= 0.0f)
        {
            _progressTrack.frame = CGRectMake(left, y + 5.0f, width, 3.0f);
            _progressFill.frame = CGRectMake(0.0f, 0.0f, CGFloor(width * MIN(1.0f, MAX(0.0f, _progress))), 3.0f);
            y += 8.0f;
        }
    }

    CGFloat statusHeight = TGVLESSTextHeight(_statusLabel.text, _statusLabel.font, width);
    if (statusHeight > 0.0f)
        y += 5.0f;
    _statusLabel.frame = CGRectMake(left, y, width, statusHeight);
    y += statusHeight;

    CGFloat announceHeight = TGVLESSTextHeight(_announceLabel.text, _announceLabel.font, width);
    if (announceHeight > 0.0f)
        y += 8.0f;
    _announceLabel.frame = CGRectMake(left, y, width, announceHeight);
}

@end

@implementation TGVLESSSubscriptionCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.deselectAutomatically = true;
        self.selectable = false;
        self.highlightable = false;
        _trafficProgress = -1.0f;
    }
    return self;
}

- (void)setPressed:(void (^)(void))pressed
{
    _pressed = [pressed copy];
    self.selectable = _pressed != nil;
    self.highlightable = _pressed != nil;
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed();
}

- (Class)itemViewClass
{
    return [TGVLESSSubscriptionCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return [self itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    CGFloat width = [TGVLESSSubscriptionCollectionItemView contentWidthForWidth:containerSize.width safeAreaInset:safeAreaInset];
    return CGSizeMake(containerSize.width, [TGVLESSSubscriptionCollectionItemView heightForItem:self width:width]);
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    [(TGVLESSSubscriptionCollectionItemView *)view setItem:self];
}

@end

static bool TGVLESSImportText(NSString *text, bool subscription, NSString **notice, NSString **error)
{
    if ([AWGPremium isKeyText:text])
    {
        bool activated = [[AWGPremium shared] activateKey:text error:error];
        if (activated)
            *notice = TGLocalized(@"VLESS.PremiumAdded");
        return activated;
    }
    VLESSSubscriptions *store = [VLESSSubscriptions shared];
    if (subscription)
        return [store addURL:text error:error] != nil;
    NSString *skipped = nil;
    bool added = [store addText:text skipped:&skipped error:error];
    if (added && skipped.length != 0)
        *notice = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.ImportSkipped"), skipped];
    return added;
}

@interface TGVLESSPremiumCountriesController : TGCollectionMenuController
{
    NSArray *_items;
    NSArray *_codes;
}

@property (nonatomic, copy) void (^picked)(NSString *code);

- (instancetype)initWithCountries:(NSArray *)countries current:(NSString *)current;

@end

@implementation TGVLESSPremiumCountriesController

- (instancetype)initWithCountries:(NSArray *)countries current:(NSString *)current
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"VLESS.PremiumCountries")];
        NSMutableArray *items = [[NSMutableArray alloc] init];
        NSMutableArray *codes = [[NSMutableArray alloc] init];
        for (NSDictionary *country in countries)
        {
            TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:[country objectForKey:@"name"] action:@selector(countryPressed:)];
            item.deselectAutomatically = true;
            item.isChecked = [[country objectForKey:@"code"] isEqualToString:current];
            [items addObject:item];
            [codes addObject:[country objectForKey:@"code"]];
        }
        _items = items;
        _codes = codes;
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        UIEdgeInsets insets = section.insets;
        insets.top = 32.0f;
        section.insets = insets;
        [self.menuSections addSection:section];
    }
    return self;
}

- (void)countryPressed:(TGCheckCollectionItem *)item
{
    NSUInteger index = [_items indexOfObjectIdenticalTo:item];
    if (index == NSNotFound)
        return;
    if (!item.isChecked && _picked != nil)
        _picked([_codes objectAtIndex:index]);
    [self.navigationController popViewControllerAnimated:true];
}

@end

@interface TGVLESSImportController : TGViewController <UITextViewDelegate>
{
    UIView *_fieldView;
    UIView *_fieldTopSeparator;
    UIView *_fieldBottomSeparator;
    UITextView *_textView;
    UILabel *_hintLabel;
    UIBarButtonItem *_saveItem;
    bool _subscription;
}

@property (nonatomic, copy) void (^saved)(void);

- (instancetype)initForSubscription:(bool)subscription;

@end

@implementation TGVLESSImportController

- (instancetype)initForSubscription:(bool)subscription
{
    self = [super init];
    if (self != nil)
    {
        _subscription = subscription;
        if (iosMajorVersion() >= 7)
            self.automaticallyAdjustsScrollViewInsets = false;
        [self setTitleText:TGLocalized(subscription ? @"VLESS.AddSubscription" : @"VLESS.AddServers")];
        _saveItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Save") style:UIBarButtonItemStyleDone target:self action:@selector(savePressed)];
        [self setRightBarButtonItem:_saveItem];
    }
    return self;
}

- (void)loadView
{
    [super loadView];

    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    self.view.backgroundColor = pallete.collectionMenuBackgroundColor;

    _fieldView = [[UIView alloc] init];
    _fieldView.backgroundColor = pallete.collectionMenuCellBackgroundColor;
    [self.view addSubview:_fieldView];

    _textView = [[UITextView alloc] init];
    _textView.backgroundColor = [UIColor clearColor];
    _textView.textColor = pallete.collectionMenuTextColor;
    _textView.font = TGSystemFontOfSize(16.0f);
    _textView.autocorrectionType = UITextAutocorrectionTypeNo;
    _textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _textView.keyboardType = _subscription ? UIKeyboardTypeURL : UIKeyboardTypeDefault;
    _textView.scrollsToTop = false;
    _textView.delegate = self;
    [_fieldView addSubview:_textView];

    _fieldTopSeparator = [[UIView alloc] init];
    _fieldTopSeparator.backgroundColor = pallete.collectionMenuSeparatorColor;
    [_fieldView addSubview:_fieldTopSeparator];

    _fieldBottomSeparator = [[UIView alloc] init];
    _fieldBottomSeparator.backgroundColor = pallete.collectionMenuSeparatorColor;
    [_fieldView addSubview:_fieldBottomSeparator];

    _hintLabel = [[UILabel alloc] init];
    _hintLabel.backgroundColor = [UIColor clearColor];
    _hintLabel.font = TGSystemFontOfSize(14.0f);
    _hintLabel.textColor = pallete.collectionMenuCommentColor;
    _hintLabel.numberOfLines = 0;
    _hintLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _hintLabel.text = TGLocalized(_subscription ? @"VLESS.SubscriptionHint" : @"VLESS.ServersHint");
    [self.view addSubview:_hintLabel];

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self layoutContent];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_textView becomeFirstResponder];
}

- (void)textViewDidChange:(UITextView *)__unused textView
{
    [self layoutContent];
}

- (CGFloat)textContentHeightForWidth:(CGFloat)width
{
    if (iosMajorVersion() >= 7)
        return CGCeil([_textView sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    return CGCeil(_textView.contentSize.height);
}

- (void)layoutContent
{
    if (![self isViewLoaded])
        return;

    CGSize size = self.view.bounds.size;
    UIEdgeInsets inset = self.controllerInset;
    CGFloat top = inset.top + 20.0f;
    CGFloat bottom = size.height - inset.bottom;
    CGFloat lineHeight = CGCeil([@" " sizeWithFont:_hintLabel.font].height);
    CGFloat textWidth = MAX(0.0f, size.width - 20.0f);
    CGFloat contentHeight = [self textContentHeightForWidth:textWidth];
    CGFloat minFieldHeight = 44.0f;
    CGFloat maxFieldHeight = MAX(minFieldHeight, bottom - top - lineHeight - 16.0f);
    CGFloat fieldHeight = MIN(maxFieldHeight, MAX(minFieldHeight, contentHeight));

    _fieldView.frame = CGRectMake(0.0f, top, size.width, fieldHeight);
    _textView.frame = CGRectMake(10.0f, 0.0f, textWidth, fieldHeight);
    _fieldTopSeparator.frame = CGRectMake(0.0f, 0.0f, size.width, TGScreenPixel);
    _fieldBottomSeparator.frame = CGRectMake(0.0f, fieldHeight - TGScreenPixel, size.width, TGScreenPixel);
    if (contentHeight <= fieldHeight)
        _textView.contentOffset = CGPointZero;
    else if ([_textView isFirstResponder])
        [_textView scrollRangeToVisible:_textView.selectedRange];

    CGFloat hintWidth = MAX(0.0f, size.width - 30.0f);
    CGFloat hintTop = CGRectGetMaxY(_fieldView.frame) + 8.0f;
    CGFloat hintSpace = MAX(0.0f, bottom - hintTop - 8.0f);
    CGFloat hintHeight = CGCeil([_hintLabel.text sizeWithFont:_hintLabel.font constrainedToSize:CGSizeMake(hintWidth, 1000.0f) lineBreakMode:NSLineBreakByWordWrapping].height);
    if (hintHeight > hintSpace)
        hintHeight = lineHeight > 0.0f ? CGFloor(hintSpace / lineHeight) * lineHeight : 0.0f;
    _hintLabel.hidden = hintHeight < lineHeight;
    _hintLabel.frame = CGRectMake(15.0f, hintTop, hintWidth, _hintLabel.hidden ? 0.0f : hintHeight);
}

- (void)setSaving:(bool)saving
{
    _saveItem.enabled = !saving;
    _textView.editable = !saving;
}

- (void)savePressed
{
    NSString *text = [_textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0)
        return;

    [self setSaving:true];
    [_textView resignFirstResponder];
    bool subscription = _subscription;
    __weak TGVLESSImportController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        NSString *error = nil;
        NSString *notice = nil;
        bool success = TGVLESSImportText(text, subscription, &notice, &error);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGVLESSImportController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;

            [strongSelf setSaving:false];
            if (success)
            {
                if (notice.length != 0)
                    [[[UIAlertView alloc] initWithTitle:nil message:notice delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
                if (strongSelf->_saved != nil)
                    strongSelf->_saved();
                [strongSelf.navigationController popViewControllerAnimated:true];
            }
            else
            {
                [[[UIAlertView alloc] initWithTitle:nil message:error delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
            }
        });
    });
}

@end

@interface TGVLESSServersController () <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
{
    TGCheckCollectionItem *_automaticItem;
    TGButtonCollectionItem *_addServersItem;
    TGButtonCollectionItem *_pasteItem;
    TGButtonCollectionItem *_scanItem;
    TGButtonCollectionItem *_addSubscriptionItem;

    NSArray *_serverItems;
    NSTimer *_updateTimer;
    UIImagePickerController *_imagePicker;
}
@end

@implementation TGVLESSServersController

- (instancetype)init
{
    return [self initModal:false];
}

- (instancetype)initModal:(bool)modal
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"VLESS.Title")];
        if (modal)
            [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];

        _automaticItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.VLESSAutomatic") action:@selector(automaticPressed)];
        _automaticItem.deselectAutomatically = true;
        _addServersItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"VLESS.AddServers") action:@selector(addServersPressed)];
        _addServersItem.deselectAutomatically = true;
        _pasteItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"VLESS.Paste") action:@selector(pastePressed)];
        _pasteItem.deselectAutomatically = true;
        _scanItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"VLESS.ScanQR") action:@selector(scanPressed)];
        _scanItem.deselectAutomatically = true;
        _addSubscriptionItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"VLESS.AddSubscription") action:@selector(addSubscriptionPressed)];
        _addSubscriptionItem.deselectAutomatically = true;

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(serversChanged:) name:VLESSSubscriptionsDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(subscriptionsInfoChanged:) name:VLESSSubscriptionsInfoDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(latencyChanged:) name:VLESSLatencyDidChangeNotification object:nil];

        [self updateItems];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_updateTimer invalidate];
    _imagePicker.delegate = nil;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];

    [_updateTimer invalidate];
    _updateTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(updateTimerFired) userInfo:nil repeats:true];
    [self updateAutomatically];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];

    [_updateTimer invalidate];
    _updateTimer = nil;
    [[VLESSLatency shared] updateLines:@[] checkedLines:@[]];
}

- (void)updateTimerFired
{
    [self updateAutomatically];
}

- (void)updateAutomatically
{
    [[VLESSSubscriptions shared] refreshIfStale];
    [self testServers];
}

- (void)testServers
{
    NSArray *sections = self.menuSections.sections;
    NSUInteger first = NSNotFound, last = 0;
    for (NSIndexPath *indexPath in [self.collectionView indexPathsForVisibleItems])
    {
        if ((NSUInteger)indexPath.section >= sections.count)
            continue;
        NSArray *items = ((TGCollectionMenuSection *)[sections objectAtIndex:indexPath.section]).items;
        if ((NSUInteger)indexPath.item >= items.count)
            continue;
        NSUInteger index = [_serverItems indexOfObjectIdenticalTo:[items objectAtIndex:indexPath.item]];
        if (index == NSNotFound)
            continue;
        first = MIN(first, index);
        last = MAX(last, index);
    }

    NSMutableArray *lines = [[NSMutableArray alloc] init];
    if (first != NSNotFound)
    {
        NSUInteger from = first > 0 ? first - 1 : 0;
        NSUInteger to = MIN(last + 1, _serverItems.count - 1);
        for (NSUInteger index = from; index <= to; index++)
        {
            TGVLESSEntryCollectionItem *item = [_serverItems objectAtIndex:index];
            if (item.testable)
                [lines addObject:item.line];
        }
    }
    NSMutableArray *checkedLines = [[NSMutableArray alloc] initWithArray:lines];
    NSString *selectedLine = [VLESSSubscriptions shared].selectedLine;
    if (selectedLine != nil)
        [checkedLines addObject:selectedLine];
    for (TGVLESSEntryCollectionItem *item in _serverItems)
    {
        if (item.testable)
            [lines addObject:item.line];
    }
    [[VLESSLatency shared] updateLines:lines checkedLines:checkedLines];
}

- (void)donePressed
{
    TGDismissViewController(self, true, _dismissed);
}

- (void)serversChanged:(NSNotification *)__unused notification
{
    __weak TGVLESSServersController *weakSelf = self;
    OGPlatformDispatchOnMainThread(^
    {
        __strong TGVLESSServersController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf updateItems];
    });
}

- (void)subscriptionsInfoChanged:(NSNotification *)__unused notification
{
    [self updateItems];
}

- (void)latencyChanged:(NSNotification *)__unused notification
{
    for (TGVLESSEntryCollectionItem *item in _serverItems)
        [self applyLatencyToItem:item];
}

+ (NSString *)selectedServerTitle
{
    NSString *line = [VLESSSubscriptions shared].selectedLine;
    VLESSConfig *config = line == nil ? nil : [VLESSConfig configFromURI:line];
    return config.name.length != 0 ? TGVLESSTitleWithoutFlag(config.name, NULL) : TGLocalized(@"OnegramCore.VLESSAutomatic");
}

+ (NSString *)formattedBytes:(long long)bytes
{
    double megabytes = (double)bytes / (1024.0 * 1024.0);
    if (megabytes < 1024.0)
        return [[NSString alloc] initWithFormat:@"%.1f %@", megabytes, TGLocalized(@"VLESS.MB")];
    return [[NSString alloc] initWithFormat:@"%.2f %@", megabytes / 1024.0, TGLocalized(@"VLESS.GB")];
}

+ (NSString *)formattedDate:(NSDate *)date
{
    static NSDateFormatter *formatter = nil;
    if (formatter == nil)
    {
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateStyle = NSDateFormatterShortStyle;
        formatter.timeStyle = NSDateFormatterShortStyle;
    }
    return [formatter stringFromDate:date];
}

+ (bool)isImportablePayload:(NSString *)payload
{
    NSString *text = [payload stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [AWGPremium isKeyText:text] || [self isSubscriptionPayload:text] || [VLESSConfig linesFromText:text].count != 0;
}

+ (bool)isSubscriptionPayload:(NSString *)text
{
    return [VLESSSubscriptions isSubscriptionLink:text];
}

- (void)updateItems
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    VLESSSubscriptions *store = [VLESSSubscriptions shared];
    NSArray *manualLines = [store manualLines];
    NSArray *subscriptions = [store subscriptions];
    NSString *selectedLine = store.selectedLine;
    NSMutableArray *serverItems = [[NSMutableArray alloc] init];

    _automaticItem.isChecked = selectedLine == nil;
    bool automaticAdded = false;

    if (manualLines.count != 0)
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"VLESS.MyServers")]];
        [items addObject:_automaticItem];
        automaticAdded = true;
        for (NSString *line in manualLines)
        {
            TGVLESSEntryCollectionItem *item = [self itemForServerLine:line selected:[line isEqualToString:selectedLine] manual:true];
            [items addObject:item];
            [serverItems addObject:item];
        }
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];
    }

    NSDictionary *premium = [store premium];
    NSString *premiumLine = [premium objectForKey:@"line"];
    if (premiumLine != nil)
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        TGVLESSSubscriptionCollectionItem *cardItem = [self cardForPremium:premium];
        __weak TGVLESSServersController *weakSelf = self;
        cardItem.pressed = ^
        {
            __strong TGVLESSServersController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf presentMoreForPremium];
        };
        [items addObject:cardItem];
        if (!automaticAdded)
        {
            [items addObject:_automaticItem];
            automaticAdded = true;
        }
        TGVLESSEntryCollectionItem *item = [self itemForServerLine:premiumLine selected:[premiumLine isEqualToString:selectedLine] manual:false];
        [items addObject:item];
        [serverItems addObject:item];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];
    }

    for (NSDictionary *subscription in subscriptions)
    {
        NSArray *lines = [subscription objectForKey:@"lines"];

        NSMutableArray *items = [[NSMutableArray alloc] init];
        TGVLESSSubscriptionCollectionItem *cardItem = [self cardForSubscription:subscription];
        __weak TGVLESSServersController *weakSelf = self;
        cardItem.pressed = ^
        {
            __strong TGVLESSServersController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf presentMoreForSubscription:subscription];
        };
        [items addObject:cardItem];
        if (!automaticAdded && lines.count != 0)
        {
            [items addObject:_automaticItem];
            automaticAdded = true;
        }

        for (NSString *line in lines)
        {
            TGVLESSEntryCollectionItem *item = [self itemForServerLine:line selected:[line isEqualToString:selectedLine] manual:false];
            [items addObject:item];
            [serverItems addObject:item];
        }
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];
    }

    NSMutableArray *addItems = [[NSMutableArray alloc] init];
    [addItems addObject:_addServersItem];
    [addItems addObject:_pasteItem];
    [addItems addObject:_scanItem];
    [addItems addObject:_addSubscriptionItem];
    [addItems addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(automaticAdded || subscriptions.count != 0 ? @"VLESS.SubscriptionsInfo" : @"VLESS.NoServers")]];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:addItems]];

    TGCollectionMenuSection *firstSection = [self.menuSections.sections objectAtIndex:0];
    UIEdgeInsets insets = firstSection.insets;
    insets.top = 32.0f;
    firstSection.insets = insets;

    _serverItems = serverItems;
    [self.collectionView reloadData];
}

- (TGVLESSSubscriptionCollectionItem *)cardForSubscription:(NSDictionary *)subscription
{
    NSString *urlString = [subscription objectForKey:@"url"];
    NSURL *url = [NSURL URLWithString:urlString];
    NSString *host = url.host;
    NSString *title = [subscription objectForKey:@"title"];

    TGVLESSSubscriptionCollectionItem *item = [[TGVLESSSubscriptionCollectionItem alloc] init];
    item.title = title.length != 0 ? title : (host.length != 0 ? host : urlString);
    [self applyExpiry:[[subscription objectForKey:@"expire"] longLongValue] toCard:item];

    long long limit = [[subscription objectForKey:@"total"] longLongValue];
    if (limit > 0)
    {
        long long used = [[subscription objectForKey:@"upload"] longLongValue] + [[subscription objectForKey:@"download"] longLongValue];
        item.traffic = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.Traffic"), [TGVLESSServersController formattedBytes:used], [TGVLESSServersController formattedBytes:limit]];
        item.trafficProgress = (CGFloat)((double)used / (double)limit);
    }

    NSString *lastError = [subscription objectForKey:@"lastError"];
    NSNumber *fetchedAt = [subscription objectForKey:@"fetchedAt"];
    int count = [[subscription objectForKey:@"count"] intValue];
    if (lastError.length != 0)
    {
        item.status = lastError;
        item.statusIsError = true;
    }
    else if (fetchedAt != nil)
        item.status = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.Updated"), [TGVLESSServersController formattedDate:[NSDate dateWithTimeIntervalSinceReferenceDate:[fetchedAt doubleValue]]], count];
    else
        item.status = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.ServerCount"), count];
    NSString *skipped = [subscription objectForKey:@"skipped"];
    if (lastError.length == 0 && skipped.length != 0)
        item.status = [[NSString alloc] initWithFormat:@"%@ · %@", item.status, skipped];

    item.announce = [subscription objectForKey:@"announce"];
    return item;
}

- (void)applyExpiry:(long long)expire toCard:(TGVLESSSubscriptionCollectionItem *)item
{
    if (expire > 100000000000LL)
        expire /= 1000;
    if (expire <= 0)
        return;
    NSTimeInterval left = (NSTimeInterval)expire - [[NSDate date] timeIntervalSince1970];
    if (left <= 0.0)
    {
        item.expiry = TGLocalized(@"VLESS.Expired");
        item.expiryIsWarning = true;
    }
    else
    {
        int days = (int)ceil(left / 86400.0);
        item.expiry = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.DaysLeft"), days];
        item.expiryIsWarning = days <= 3;
    }
}

- (TGVLESSSubscriptionCollectionItem *)cardForPremium:(NSDictionary *)premium
{
    TGVLESSSubscriptionCollectionItem *item = [[TGVLESSSubscriptionCollectionItem alloc] init];
    item.title = TGLocalized(@"VLESS.PremiumTitle");
    [self applyExpiry:[[premium objectForKey:@"expire"] longLongValue] toCard:item];
    NSString *country = [premium objectForKey:@"countryName"];
    if (country.length != 0)
        item.status = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.PremiumCountry"), country];
    return item;
}

- (void)performPremium:(bool (^)(NSString **notice, NSString **error))operation
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak TGVLESSServersController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        NSString *notice = nil;
        NSString *error = nil;
        bool success = operation(&notice, &error);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [progressWindow dismiss:true];
            __strong TGVLESSServersController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [strongSelf updateItems];
            [strongSelf showMessage:success ? notice : error];
        });
    });
}

- (void)presentCountriesForPremium:(NSDictionary *)premium
{
    TGVLESSPremiumCountriesController *controller = [[TGVLESSPremiumCountriesController alloc] initWithCountries:[premium objectForKey:@"countries"] current:[premium objectForKey:@"country"]];
    __weak TGVLESSServersController *weakSelf = self;
    controller.picked = ^(NSString *code)
    {
        __strong TGVLESSServersController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf performPremium:^bool(NSString **__unused notice, NSString **error)
        {
            return [[AWGPremium shared] selectCountry:code error:error];
        }];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)presentMoreForPremium
{
    NSDictionary *premium = [[VLESSSubscriptions shared] premium];
    if (premium == nil)
        return;

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    NSArray *countries = [premium objectForKey:@"countries"];
    if ([countries isKindOfClass:[NSArray class]] && countries.count > 1)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.PremiumChangeCountry") action:@"country"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.PremiumRefresh") action:@"refresh"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.PremiumRemove") action:@"remove" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(id target, NSString *action)
    {
        TGVLESSServersController *controller = target;
        if ([action isEqualToString:@"country"])
            [controller presentCountriesForPremium:premium];
        else if ([action isEqualToString:@"refresh"])
        {
            [controller performPremium:^bool(NSString **__unused notice, NSString **error)
            {
                return [[AWGPremium shared] refresh:error];
            }];
        }
        else if ([action isEqualToString:@"remove"])
        {
            [controller performPremium:^bool(NSString **notice, NSString **error)
            {
                NSString *warning = nil;
                bool removed = [[AWGPremium shared] forget:&warning error:error];
                if (removed && warning.length != 0)
                    *notice = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.PremiumSlotWarning"), warning];
                return removed;
            }];
        }
    } target:self] showInView:self.view];
}

- (TGVLESSEntryCollectionItem *)itemForServerLine:(NSString *)line selected:(bool)selected manual:(bool)manual
{
    VLESSConfig *config = [VLESSConfig configFromURI:line];
    NSString *unsupportedReason = config == nil ? TGLocalized(@"VLESS.InvalidServer") : [config unsupportedReason];

    TGVLESSEntryCollectionItem *item = [[TGVLESSEntryCollectionItem alloc] init];
    item.line = line;
    item.testable = unsupportedReason == nil;
    NSString *countryCode = nil;
    NSString *title = config.name.length != 0 ? TGVLESSTitleWithoutFlag(config.name, &countryCode) : nil;
    item.title = title.length != 0 ? title : (config.host.length != 0 ? config.host : line);
    item.flag = TGVLESSFlagImage(countryCode ?: (title.length != 0 ? TGVLESSCountryCodeForName(title) : nil));
    item.tags = [config tags];
    item.subtitle = unsupportedReason ?: item.tags;
    item.subtitleIsError = unsupportedReason != nil;
    item.checkable = true;
    item.checked = selected;
    [self applyLatencyToItem:item];

    __weak TGVLESSServersController *weakSelf = self;
    item.pressed = ^
    {
        __strong TGVLESSServersController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf selectServerLine:line unsupportedReason:unsupportedReason];
    };
    if (manual)
    {
        item.removeRequested = ^
        {
            __strong TGVLESSServersController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf removeServerLine:line];
        };
    }
    return item;
}

- (void)applyLatencyToItem:(TGVLESSEntryCollectionItem *)item
{
    VLESSLatency *latency = [VLESSLatency shared];
    if (!item.testable)
    {
        [item setLatencyText:nil color:nil];
        return;
    }
    [item setFailure:[latency failureForLine:item.line]];
    NSNumber *value = [latency latencyForLine:item.line];
    if (value == nil)
        [item setLatencyText:[latency isTestingLine:item.line] ? @"…" : nil color:nil];
    else if ([value intValue] < 0)
        [item setLatencyText:TGLocalized(@"VLESS.LatencyNone") color:TGPresentation.current.pallete.collectionMenuDestructiveColor];
    else
    {
        int ms = [value intValue];
        UIColor *color = ms < 300 ? UIColorRGB(0x34c759) : ms < 800 ? UIColorRGB(0xff9f0a) : TGPresentation.current.pallete.collectionMenuDestructiveColor;
        [item setLatencyText:[[NSString alloc] initWithFormat:TGLocalized(@"VLESS.LatencyFormat"), ms] color:color];
    }
}

- (void)showMessage:(NSString *)message
{
    if (message.length == 0)
        return;
    [[[UIAlertView alloc] initWithTitle:nil message:message delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
}

- (void)automaticPressed
{
    NSString *error = nil;
    if (![[VLESSSubscriptions shared] selectLine:nil error:&error])
        [self showMessage:error];
    [self updateItems];
}

- (void)selectServerLine:(NSString *)line unsupportedReason:(NSString *)unsupportedReason
{
    if (unsupportedReason != nil)
    {
        [self showMessage:unsupportedReason];
        return;
    }

    VLESSConfig *config = [VLESSConfig configFromURI:line];
    if ([[VLESSCertificateTrust shared] hasChangedCertificateForConfig:config])
    {
        [self presentChangedCertificateForLine:line config:config];
        return;
    }

    NSString *error = nil;
    if (![[VLESSSubscriptions shared] selectLine:line error:&error])
        [self showMessage:error];
    [self updateItems];
}

- (void)presentChangedCertificateForLine:(NSString *)line config:(VLESSConfig *)config
{
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.TrustCertificate") action:@"trust" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"VLESS.CertificateChanged") actions:actions actionBlock:^(id target, NSString *action)
    {
        TGVLESSServersController *controller = target;
        if (![action isEqualToString:@"trust"])
            return;
        [[VLESSCertificateTrust shared] trustChangedCertificateForConfig:config];
        [controller selectServerLine:line unsupportedReason:nil];
    } target:self] showInView:self.view];
}

- (void)removeServerLine:(NSString *)line
{
    NSString *error = nil;
    if (![[VLESSSubscriptions shared] removeManualLine:line error:&error])
        [self showMessage:error];
    [self updateItems];
}

- (NSUInteger)indexOfSubscriptionURL:(NSString *)url
{
    NSArray *subscriptions = [[VLESSSubscriptions shared] subscriptions];
    for (NSUInteger index = 0; index < subscriptions.count; index++)
    {
        if ([[[subscriptions objectAtIndex:index] objectForKey:@"url"] isEqualToString:url])
            return index;
    }
    return NSNotFound;
}

- (void)removeSubscriptionURL:(NSString *)url
{
    NSUInteger index = [self indexOfSubscriptionURL:url];
    if (index == NSNotFound)
        return;
    NSString *error = nil;
    if (![[VLESSSubscriptions shared] removeAtIndex:index error:&error])
        [self showMessage:error];
    [self updateItems];
}

- (void)presentMoreForSubscription:(NSDictionary *)subscription
{
    NSString *url = [subscription objectForKey:@"url"];
    NSString *supportURL = [subscription objectForKey:@"supportURL"];
    NSString *siteURL = [subscription objectForKey:@"siteURL"];

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (supportURL.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.Support") action:@"support"]];
    if (siteURL.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.Website") action:@"site"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.CopyLink") action:@"copy"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.DeleteSubscription") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(id target, NSString *action)
    {
        TGVLESSServersController *controller = target;
        if ([action isEqualToString:@"support"])
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:supportURL]];
        else if ([action isEqualToString:@"site"])
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:siteURL]];
        else if ([action isEqualToString:@"copy"])
            [UIPasteboard generalPasteboard].string = url;
        else if ([action isEqualToString:@"delete"])
            [controller removeSubscriptionURL:url];
    } target:self] showInView:self.view];
}

- (void)presentImportForSubscription:(bool)subscription
{
    TGVLESSImportController *controller = [[TGVLESSImportController alloc] initForSubscription:subscription];
    __weak TGVLESSServersController *weakSelf = self;
    controller.saved = ^
    {
        __strong TGVLESSServersController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf importFinished];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)importFinished
{
    [self updateItems];
    if (_enablesVLESSAfterAddingServers && [[VLESSSubscriptions shared] allLines].count != 0)
    {
        _enablesVLESSAfterAddingServers = false;
        [[TGTelegramNetworking instance] setOnegramCoreMode:OGOnegramCoreModeVLESS];
    }
}

- (void)importPayload:(NSString *)payload
{
    NSString *text = [payload stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![TGVLESSServersController isImportablePayload:text])
    {
        [self showMessage:TGLocalized(@"VLESS.NothingToImport")];
        return;
    }

    bool subscription = [TGVLESSServersController isSubscriptionPayload:text];
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak TGVLESSServersController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        NSString *error = nil;
        NSString *notice = nil;
        bool success = TGVLESSImportText(text, subscription, &notice, &error);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [progressWindow dismiss:true];
            __strong TGVLESSServersController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            if (success)
            {
                [strongSelf importFinished];
                [strongSelf showMessage:notice];
            }
            else
                [strongSelf showMessage:error];
        });
    });
}

- (void)addServersPressed
{
    [self presentImportForSubscription:false];
}

- (void)addSubscriptionPressed
{
    [self presentImportForSubscription:true];
}

- (void)pastePressed
{
    NSString *text = [UIPasteboard generalPasteboard].string;
    if (text.length == 0)
    {
        [self showMessage:TGLocalized(@"VLESS.NothingToImport")];
        return;
    }
    [self importPayload:text];
}

- (void)scanPressed
{
    bool camera = [TGQRCodeScanController isAvailable] || [UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera];
    bool library = [UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary];

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (camera)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.QRCamera") action:@"camera"]];
    if (library)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VLESS.QRPhoto") action:@"photo"]];
    if (actions.count == 0)
    {
        [self showMessage:TGLocalized(@"Devices.CameraUnavailable")];
        return;
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(id target, NSString *action)
    {
        TGVLESSServersController *controller = target;
        if ([action isEqualToString:@"camera"])
            [controller scanWithCamera];
        else if ([action isEqualToString:@"photo"])
            [controller presentImagePickerWithSourceType:UIImagePickerControllerSourceTypePhotoLibrary];
    } target:self] showInView:self.view];
}

- (void)scanWithCamera
{
    if (self.modalViewController != nil)
        return;
    if (![[[TGAccessChecker alloc] init] checkCameraAuthorizationStatusForIntent:TGCameraAccessIntentDefault alertDismissCompletion:nil])
        return;

    if (![TGQRCodeScanController isAvailable])
    {
        [self presentImagePickerWithSourceType:UIImagePickerControllerSourceTypeCamera];
        return;
    }

    TGQRCodeScanController *scanController = [[TGQRCodeScanController alloc] initWithTitle:TGLocalized(@"VLESS.ScanQR") hint:TGLocalized(@"VLESS.QRHint") invalidHint:TGLocalized(@"VLESS.QRInvalid")];
    scanController.payloadFilter = ^bool(NSString *payload)
    {
        return [TGVLESSServersController isImportablePayload:payload];
    };
    AWGBundleFrames *frames = [[AWGBundleFrames alloc] init];
    scanController.payloadAssembler = ^NSString *(NSString *payload, NSString **progress)
    {
        AWGBundleFrame frame = [frames addText:payload];
        if (frame == AWGBundleFrameForeign)
            return payload;
        if (frame == AWGBundleFramePart)
        {
            *progress = [[NSString alloc] initWithFormat:TGLocalized(@"VLESS.QRFrames"), (int)frames.received, (int)frames.expected];
            return nil;
        }
        return [frames joinedText];
    };
    __weak TGVLESSServersController *weakSelf = self;
    scanController.completion = ^(NSString *payload)
    {
        __strong TGVLESSServersController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGDismissViewController(strongSelf, true, nil);
        if (payload != nil)
            [strongSelf importPayload:payload];
    };
    TGPresentViewController(self, scanController, true, nil);
}

- (void)presentImagePickerWithSourceType:(UIImagePickerControllerSourceType)sourceType
{
    if (_imagePicker != nil || self.modalViewController != nil || ![UIImagePickerController isSourceTypeAvailable:sourceType])
        return;

    _imagePicker = [[UIImagePickerController alloc] init];
    _imagePicker.sourceType = sourceType;
    _imagePicker.delegate = self;
    _imagePicker.allowsEditing = false;
    TGPresentViewController(self, _imagePicker, true, nil);
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    picker.delegate = nil;
    _imagePicker = nil;
    TGDismissViewController(self, true, nil);
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    UIImage *image = [info objectForKey:UIImagePickerControllerOriginalImage];
    picker.delegate = nil;
    _imagePicker = nil;
    TGDismissViewController(self, true, nil);

    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak TGVLESSServersController *weakSelf = self;
    dispatch_async(OGPlatformBackgroundQueue(), ^
    {
        @autoreleasepool
        {
            NSString *payload = nil;
            AWGBundleFrames *frames = [[AWGBundleFrames alloc] init];
            for (OGPlatformQRCodeDetection *detection in OGPlatformDetectQRCodes(image))
            {
                AWGBundleFrame frame = [frames addText:detection.payload];
                if (frame == AWGBundleFrameComplete)
                {
                    payload = [frames joinedText];
                    break;
                }
                if (frame == AWGBundleFrameForeign && [TGVLESSServersController isImportablePayload:detection.payload])
                {
                    payload = detection.payload;
                    break;
                }
            }
            NSUInteger received = frames.received;
            NSUInteger expected = frames.expected;
            OGPlatformDispatchOnMainThread(^
            {
                [progressWindow dismiss:true];
                __strong TGVLESSServersController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                if (payload != nil)
                    [strongSelf importPayload:payload];
                else if (received != 0)
                    [strongSelf showMessage:[[NSString alloc] initWithFormat:TGLocalized(@"VLESS.QRPartial"), (int)received, (int)expected]];
                else
                    [strongSelf showMessage:TGLocalized(@"VLESS.QRNotFound")];
            });
        }
    });
}

@end
