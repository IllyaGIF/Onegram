#import "TGChatCalendarController.h"

#import <time.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGItemMenuSheetPreviewView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGItemPreviewController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocalization.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGImageMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGLegacyComponentsContext.h"
#import "TGMessageSearchSignals.h"
#import "TGModernConversationCompanion.h"
#import "TGModernConversationController.h"
#import "TGPresentation.h"
#import "TGPreviewConversationItemView.h"
#import "TGPreviewMenu.h"
#import "TGSharedFileSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedPhotoSignals.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"

#import "TL/TLMetaScheme.h"

static const int TGChatCalendarSecondsInDay = 24 * 60 * 60;
static const int TGChatCalendarFirstMonthIndex = 2013 * 12 + 7;
static const CGFloat TGChatCalendarSideInset = 14.0f;
static const CGFloat TGChatCalendarTitleHeight = 21.0f;
static const CGFloat TGChatCalendarWeekdaysTop = 39.0f;
static const CGFloat TGChatCalendarDaysTop = 65.0f;
static const CGFloat TGChatCalendarDaySide = 46.0f;
static const CGFloat TGChatCalendarDaySpacing = 6.0f;
static const CGFloat TGChatCalendarMonthSpacing = 32.0f;
static const CGFloat TGChatCalendarSelectionLineWidth = 2.0f;
static const CGFloat TGChatCalendarToolbarHeight = 44.0f;

typedef struct {
    int year;
    int month;
    int numberOfDays;
    int leadingDays;
} TGChatCalendarMonth;

static time_t TGChatCalendarNoon(int year, int month, int day)
{
    struct tm components;
    memset(&components, 0, sizeof(components));
    components.tm_year = year - 1900;
    components.tm_mon = month;
    components.tm_mday = day;
    components.tm_hour = 12;
    return timegm(&components);
}

static int32_t TGChatCalendarDayStart(int year, int month, int day)
{
    time_t start = TGChatCalendarNoon(year, month, day) - TGChatCalendarSecondsInDay / 2;
    time_t result = start;
    for (int pass = 0; pass < 2; pass++)
    {
        struct tm local;
        TGDateUtilsLocalTime(result, &local);
        result += start - timegm(&local);
    }
    return (int32_t)result;
}

static TGChatCalendarMonth TGChatCalendarMonthForIndex(int monthIndex)
{
    TGChatCalendarMonth result;
    result.year = monthIndex / 12;
    result.month = monthIndex % 12;
    time_t firstDay = TGChatCalendarNoon(result.year, result.month, 1);
    result.numberOfDays = (int)((TGChatCalendarNoon(result.year, result.month + 1, 1) - firstDay) / TGChatCalendarSecondsInDay);
    struct tm components;
    gmtime_r(&firstDay, &components);
    int firstWeekday = (int)[[NSCalendar currentCalendar] firstWeekday] - 1;
    result.leadingDays = (components.tm_wday - firstWeekday + 7) % 7;
    return result;
}

static int TGChatCalendarDayKey(int year, int month, int day)
{
    return (year * 12 + month) * 32 + day;
}

static time_t TGChatCalendarNoonForDayKey(int dayKey)
{
    int monthIndex = dayKey / 32;
    return TGChatCalendarNoon(monthIndex / 12, monthIndex % 12, dayKey % 32);
}

static int32_t TGChatCalendarStartForDayKey(int dayKey)
{
    int monthIndex = dayKey / 32;
    return TGChatCalendarDayStart(monthIndex / 12, monthIndex % 12, dayKey % 32);
}

static int32_t TGChatCalendarEndForDayKey(int dayKey)
{
    int monthIndex = dayKey / 32;
    return TGChatCalendarDayStart(monthIndex / 12, monthIndex % 12, dayKey % 32 + 1);
}

static int TGChatCalendarDayKeyForTimestamp(int32_t timestamp)
{
    struct tm local;
    TGDateUtilsLocalTime(timestamp, &local);
    return TGChatCalendarDayKey(local.tm_year + 1900, local.tm_mon, local.tm_mday);
}

@interface TGChatCalendarDayMedia : NSObject

@property (nonatomic) int32_t messageId;
@property (nonatomic, strong) TGImageMediaAttachment *image;
@property (nonatomic, strong) TGDocumentMediaAttachment *document;

- (SSignal *)thumbnailWithSide:(CGFloat)side;

@end

@implementation TGChatCalendarDayMedia

- (SSignal *)thumbnailWithSide:(CGFloat)side
{
    CGSize size = CGSizeMake(side, side);
    SThreadPool *threadPool = [TGSharedMediaUtils sharedMediaImageProcessingThreadPool];
    TGMemoryImageCache *memoryCache = [TGSharedMediaUtils sharedMediaMemoryImageCache];
    SSignal *signal = _image != nil
        ? [TGSharedPhotoSignals squarePhotoThumbnail:_image ofSize:size threadPool:threadPool memoryCache:memoryCache pixelProcessingBlock:nil downloadLargeImage:false placeholder:nil]
        : [TGSharedFileSignals squareFileThumbnail:_document ofSize:size threadPool:threadPool memoryCache:memoryCache pixelProcessingBlock:nil];
    return [signal map:^id(id image)
    {
        return [image isKindOfClass:[UIImage class]] ? [TGChatCalendarDayMedia roundImage:image side:side] : image;
    }];
}

+ (UIImage *)roundImage:(UIImage *)image side:(CGFloat)side
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, side, side);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextAddEllipseInRect(context, bounds);
    CGContextClip(context);
    [image drawInRect:bounds];
    CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0.0f alpha:0.2f].CGColor);
    CGContextFillRect(context, bounds);
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

@end

@interface TGChatCalendarDayTitlesView : UIView

@property (nonatomic, copy) void (^drawTitles)(void);

@end

@implementation TGChatCalendarDayTitlesView

- (void)drawRect:(CGRect)__unused rect
{
    if (_drawTitles != nil)
        _drawTitles();
}

@end

@interface TGChatCalendarMonthCell : UITableViewCell
{
    TGChatCalendarMonth _month;
    int _todayKey;
    int _firstSelectedDayKey;
    int _lastSelectedDayKey;
    NSDictionary *_mediaByDay;
    TGPresentation *_presentation;
    TGChatCalendarDayTitlesView *_titlesView;
    NSMutableDictionary *_thumbnailViews;
}

@property (nonatomic, copy) void (^dayPressed)(int dayKey);
@property (nonatomic, copy) void (^monthPressed)(int firstDayKey, int lastDayKey);

+ (CGFloat)heightForMonthIndex:(int)monthIndex;
- (instancetype)initWithReuseIdentifier:(NSString *)reuseIdentifier;
- (void)setMonthIndex:(int)monthIndex todayKey:(int)todayKey mediaByDay:(NSDictionary *)mediaByDay presentation:(TGPresentation *)presentation;
- (void)setFirstSelectedDayKey:(int)firstSelectedDayKey lastSelectedDayKey:(int)lastSelectedDayKey;
- (int)dayKeyAtPoint:(CGPoint)point;

@end

@implementation TGChatCalendarMonthCell

+ (CGFloat)heightForMonthIndex:(int)monthIndex
{
    TGChatCalendarMonth month = TGChatCalendarMonthForIndex(monthIndex);
    int weeks = (month.leadingDays + month.numberOfDays + 6) / 7;
    return TGChatCalendarDaysTop + weeks * (TGChatCalendarDaySide + TGChatCalendarDaySpacing) + TGChatCalendarMonthSpacing;
}

- (instancetype)initWithReuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self != nil)
    {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _thumbnailViews = [[NSMutableDictionary alloc] init];
        
        _titlesView = [[TGChatCalendarDayTitlesView alloc] initWithFrame:self.contentView.bounds];
        _titlesView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _titlesView.contentMode = UIViewContentModeRedraw;
        _titlesView.opaque = false;
        _titlesView.backgroundColor = [UIColor clearColor];
        __weak TGChatCalendarMonthCell *weakSelf = self;
        _titlesView.drawTitles = ^
        {
            __strong TGChatCalendarMonthCell *strongSelf = weakSelf;
            [strongSelf drawTitles];
        };
        [_titlesView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
        [self.contentView addSubview:_titlesView];
    }
    return self;
}

- (void)setMonthIndex:(int)monthIndex todayKey:(int)todayKey mediaByDay:(NSDictionary *)mediaByDay presentation:(TGPresentation *)presentation
{
    bool sameMonth = _month.year * 12 + _month.month == monthIndex;
    _month = TGChatCalendarMonthForIndex(monthIndex);
    _todayKey = todayKey;
    _mediaByDay = mediaByDay;
    _presentation = presentation;
    self.backgroundColor = presentation.pallete.backgroundColor;
    self.contentView.backgroundColor = presentation.pallete.backgroundColor;
    
    if (!sameMonth)
    {
        for (TGImageView *view in _thumbnailViews.allValues)
        {
            [view reset];
            [view removeFromSuperview];
        }
        [_thumbnailViews removeAllObjects];
    }
    for (int day = 1; day <= _month.numberOfDays; day++)
    {
        TGChatCalendarDayMedia *media = [self mediaForDay:day];
        if (media == nil || _thumbnailViews[@(day)] != nil)
            continue;
        TGImageView *view = [[TGImageView alloc] init];
        _thumbnailViews[@(day)] = view;
        [self.contentView insertSubview:view belowSubview:_titlesView];
        [view setSignal:[media thumbnailWithSide:[self thumbnailSide]]];
    }
    [_titlesView setNeedsDisplay];
    [self setNeedsLayout];
}

- (void)setFirstSelectedDayKey:(int)firstSelectedDayKey lastSelectedDayKey:(int)lastSelectedDayKey
{
    if (_firstSelectedDayKey == firstSelectedDayKey && _lastSelectedDayKey == lastSelectedDayKey)
        return;
    _firstSelectedDayKey = firstSelectedDayKey;
    _lastSelectedDayKey = lastSelectedDayKey;
    [_titlesView setNeedsDisplay];
}

- (TGChatCalendarDayMedia *)mediaForDay:(int)day
{
    return _mediaByDay[@(TGChatCalendarDayKey(_month.year, _month.month, day))];
}

- (CGFloat)columnWidth
{
    return CGFloor((self.contentView.bounds.size.width - TGChatCalendarSideInset * 2.0f) / 7.0f);
}

- (CGFloat)thumbnailSide
{
    return MIN(TGChatCalendarDaySide, [self columnWidth] - 2.0f);
}

- (CGRect)frameForDay:(int)day
{
    int index = _month.leadingDays + day - 1;
    CGFloat columnWidth = [self columnWidth];
    return CGRectMake(TGChatCalendarSideInset + (index % 7) * columnWidth, TGChatCalendarDaysTop + (index / 7) * (TGChatCalendarDaySide + TGChatCalendarDaySpacing), columnWidth, TGChatCalendarDaySide);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat side = [self thumbnailSide];
    for (NSNumber *day in _thumbnailViews)
    {
        CGRect dayFrame = [self frameForDay:day.intValue];
        ((UIView *)_thumbnailViews[day]).frame = CGRectMake(CGFloor(CGRectGetMidX(dayFrame) - side / 2.0f), CGFloor(CGRectGetMidY(dayFrame) - side / 2.0f), side, side);
    }
}

- (void)drawSelection
{
    if (_lastSelectedDayKey == 0)
        return;
    UIColor *accentColor = _presentation.pallete.accentColor;
    CGFloat side = [self thumbnailSide];
    CGContextRef context = UIGraphicsGetCurrentContext();
    for (int day = 1; day <= _month.numberOfDays; day++)
    {
        int dayKey = TGChatCalendarDayKey(_month.year, _month.month, day);
        if (dayKey < _firstSelectedDayKey || dayKey > _lastSelectedDayKey)
            continue;
        CGRect dayFrame = [self frameForDay:day];
        CGRect circleFrame = CGRectMake(CGFloor(CGRectGetMidX(dayFrame) - side / 2.0f), CGFloor(CGRectGetMidY(dayFrame) - side / 2.0f), side, side);
        bool isFirst = dayKey == _firstSelectedDayKey;
        bool isLast = dayKey == _lastSelectedDayKey;
        if (!isFirst || !isLast)
        {
            CGFloat bandLeft = isFirst ? CGRectGetMidX(dayFrame) : CGRectGetMinX(dayFrame);
            CGFloat bandRight = isLast ? CGRectGetMidX(dayFrame) : CGRectGetMaxX(dayFrame);
            CGContextSetFillColorWithColor(context, [accentColor colorWithAlphaComponent:0.1f].CGColor);
            CGContextFillRect(context, CGRectMake(bandLeft, circleFrame.origin.y, bandRight - bandLeft, side));
        }
        if (!isFirst && !isLast)
            continue;
        if ([self mediaForDay:day] != nil)
        {
            CGContextSetStrokeColorWithColor(context, accentColor.CGColor);
            CGContextSetLineWidth(context, TGChatCalendarSelectionLineWidth);
            CGContextStrokeEllipseInRect(context, CGRectInset(circleFrame, TGChatCalendarSelectionLineWidth / 2.0f, TGChatCalendarSelectionLineWidth / 2.0f));
        }
        else
        {
            CGContextSetFillColorWithColor(context, accentColor.CGColor);
            CGContextFillEllipseInRect(context, circleFrame);
        }
    }
}

- (void)drawText:(NSString *)text font:(UIFont *)font color:(UIColor *)color centeredInRect:(CGRect)rect
{
    CGSize size = OGPlatformSingleLineTextSize(text, font);
    [color set];
    [text drawAtPoint:CGPointMake(CGFloor(CGRectGetMidX(rect) - size.width / 2.0f), CGFloor(CGRectGetMidY(rect) - size.height / 2.0f)) withFont:font];
}

- (void)drawTitles
{
    TGPresentationPallete *pallete = _presentation.pallete;
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat columnWidth = [self columnWidth];
    
    NSString *monthFormat = TGLocalized(([NSString stringWithFormat:@"Time.MonthOfYear_m%d", _month.month + 1]));
    NSString *monthTitle = [NSString stringWithFormat:monthFormat, [NSString stringWithFormat:@"%d", _month.year]];
    [self drawText:monthTitle font:TGSemiboldSystemFontOfSize(17.0f) color:pallete.textColor centeredInRect:CGRectMake(0.0f, 0.0f, width, TGChatCalendarTitleHeight)];
    
    NSArray *weekdayKeys = @[@"Calendar.ShortSun", @"Calendar.ShortMon", @"Calendar.ShortTue", @"Calendar.ShortWed", @"Calendar.ShortThu", @"Calendar.ShortFri", @"Calendar.ShortSat"];
    NSUInteger firstWeekday = [[NSCalendar currentCalendar] firstWeekday] - 1;
    UIFont *weekdayFont = TGSystemFontOfSize(10.0f);
    for (NSUInteger column = 0; column < 7; column++)
        [self drawText:TGLocalized(weekdayKeys[(firstWeekday + column) % 7]) font:weekdayFont color:pallete.textColor centeredInRect:CGRectMake(TGChatCalendarSideInset + column * columnWidth, TGChatCalendarWeekdaysTop, columnWidth, 12.0f)];
    
    [self drawSelection];
    
    UIFont *regularFont = TGSystemFontOfSize(17.0f);
    UIFont *semiboldFont = TGSemiboldSystemFontOfSize(17.0f);
    for (int day = 1; day <= _month.numberOfDays; day++)
    {
        int dayKey = TGChatCalendarDayKey(_month.year, _month.month, day);
        bool isToday = dayKey == _todayKey;
        bool hasMedia = [self mediaForDay:day] != nil;
        UIColor *color = pallete.textColor;
        bool isSelectionEdge = dayKey == _firstSelectedDayKey || dayKey == _lastSelectedDayKey;
        if (hasMedia || isSelectionEdge)
            color = [UIColor whiteColor];
        else if (isToday)
            color = pallete.accentColor;
        else if (dayKey > _todayKey)
            color = [pallete.secondaryTextColor colorWithAlphaComponent:0.6f];
        [self drawText:[NSString stringWithFormat:@"%d", day] font:hasMedia || isToday || isSelectionEdge ? semiboldFont : regularFont color:color centeredInRect:[self frameForDay:day]];
    }
}

- (void)tapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateEnded)
        return;
    CGPoint point = [recognizer locationInView:_titlesView];
    if (point.y < TGChatCalendarTitleHeight)
    {
        int firstDayKey = TGChatCalendarDayKey(_month.year, _month.month, 1);
        if (_monthPressed != nil && firstDayKey <= _todayKey)
            _monthPressed(firstDayKey, MIN(_todayKey, TGChatCalendarDayKey(_month.year, _month.month, _month.numberOfDays)));
        return;
    }
    int dayKey = [self dayKeyAtPoint:point];
    if (dayKey != 0 && _dayPressed != nil)
        _dayPressed(dayKey);
}

- (int)dayKeyAtPoint:(CGPoint)point
{
    for (int day = 1; day <= _month.numberOfDays; day++)
    {
        if (!CGRectContainsPoint([self frameForDay:day], point))
            continue;
        int dayKey = TGChatCalendarDayKey(_month.year, _month.month, day);
        return dayKey <= _todayKey ? dayKey : 0;
    }
    return 0;
}

@end

@interface TGChatCalendarController () <UITableViewDelegate, UITableViewDataSource>
{
    int64_t _peerId;
    int _initialMonthIndex;
    int _lastMonthIndex;
    int _todayKey;
    
    TGPresentation *_presentation;
    UITableView *_tableView;
    bool _didScrollToInitialMonth;
    
    SMetaDisposable *_mediaDisposable;
    NSMutableDictionary *_mediaByDay;
    int32_t _nextOffsetId;
    int _oldestLoadedMonthIndex;
    bool _loadingMedia;
    bool _loadedAllMedia;
    
    bool _selecting;
    int _firstSelectedDayKey;
    int _lastSelectedDayKey;
    UIView *_toolbarView;
    UIView *_toolbarSeparatorView;
    UIButton *_toolbarButton;
    
    TGItemPreviewHandle *_previewHandle;
    SMetaDisposable *_previewDisposable;
}

@end

@implementation TGChatCalendarController

- (instancetype)initWithPeerId:(int64_t)peerId initialTimestamp:(int32_t)initialTimestamp
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _presentation = TGPresentation.current;
        _mediaDisposable = [[SMetaDisposable alloc] init];
        _previewDisposable = [[SMetaDisposable alloc] init];
        _mediaByDay = [[NSMutableDictionary alloc] init];
        
        _todayKey = TGChatCalendarDayKeyForTimestamp((int32_t)[[NSDate date] timeIntervalSince1970]);
        _lastMonthIndex = _todayKey / 32;
        _oldestLoadedMonthIndex = _lastMonthIndex + 1;
        int requestedMonthIndex = initialTimestamp == 0 ? _lastMonthIndex : TGChatCalendarDayKeyForTimestamp(initialTimestamp) / 32;
        _initialMonthIndex = MAX(TGChatCalendarFirstMonthIndex, MIN(_lastMonthIndex, requestedMonthIndex));
        
        [self setTitleText:TGLocalized(@"MessageCalendar.Title")];
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Close") style:UIBarButtonItemStylePlain target:self action:@selector(closePressed)]];
        [self updateSelectButton];
    }
    return self;
}

- (void)dealloc
{
    [_mediaDisposable dispose];
    [_previewDisposable dispose];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
}

- (void)loadView
{
    [super loadView];
    
    self.view.backgroundColor = _presentation.pallete.backgroundColor;
    
    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    if (iosMajorVersion() >= 11)
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.backgroundColor = _presentation.pallete.backgroundColor;
    _tableView.delegate = self;
    _tableView.dataSource = self;
    [self.view addSubview:_tableView];
    
    [self setupPreviews];
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    
    if (_didScrollToInitialMonth)
        return;
    _didScrollToInitialMonth = true;
    [_tableView layoutIfNeeded];
    [_tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:_initialMonthIndex - TGChatCalendarFirstMonthIndex inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:false];
    [self loadMediaIfNeeded];
}

- (void)closePressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)loadMediaIfNeeded
{
    NSArray *visibleRows = [_tableView indexPathsForVisibleRows];
    NSIndexPath *firstVisibleRow = visibleRows.count == 0 ? nil : visibleRows[0];
    int firstVisibleMonthIndex = firstVisibleRow == nil ? _initialMonthIndex : TGChatCalendarFirstMonthIndex + (int)firstVisibleRow.row;
    if (_loadingMedia || _loadedAllMedia || firstVisibleMonthIndex > _oldestLoadedMonthIndex)
        return;
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:_peerId];
    if (inputPeer == nil)
        return;
    
    _loadingMedia = true;
    NSDictionary *parameters = @{
        @"peer": inputPeer,
        @"filter": [TGTLDynamicObject objectWithConstructor:@"inputMessagesFilterPhotoVideo" fields:nil],
        @"offset_id": @(_nextOffsetId),
        @"offset_date": @0
    };
    __weak TGChatCalendarController *weakSelf = self;
    [_mediaDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"messages.getSearchResultsCalendar" parameters:parameters] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGChatCalendarController *strongSelf = weakSelf;
        [strongSelf applyMediaPage:result];
    } error:^(__unused id error)
    {
        __strong TGChatCalendarController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_loadingMedia = false;
            strongSelf->_loadedAllMedia = true;
        }
    } completed:nil]];
}

- (void)applyMediaPage:(TGTLDynamicObject *)page
{
    _loadingMedia = false;
    int32_t previousOffsetId = _nextOffsetId;
    if ([page isKindOfClass:[TGTLDynamicObject class]])
    {
        for (TGTLDynamicObject *period in [page arrayField:@"periods"])
        {
            int32_t minMessageId = [period int32Field:@"min_msg_id"];
            if (_nextOffsetId == 0 || minMessageId < _nextOffsetId)
                _nextOffsetId = minMessageId;
            _oldestLoadedMonthIndex = MIN(_oldestLoadedMonthIndex, TGChatCalendarDayKeyForTimestamp([period int32Field:@"date"]) / 32);
        }
        for (TGTLDynamicObject *message in [page arrayField:@"messages"])
            [self addMediaFromMessage:message];
        if (_nextOffsetId <= [page int32Field:@"min_msg_id"])
            _loadedAllMedia = true;
    }
    if (_nextOffsetId == previousOffsetId)
        _loadedAllMedia = true;
    
    for (NSIndexPath *indexPath in [_tableView indexPathsForVisibleRows])
        [self updateCell:(TGChatCalendarMonthCell *)[_tableView cellForRowAtIndexPath:indexPath] atIndexPath:indexPath];
    [self loadMediaIfNeeded];
}

- (void)addMediaFromMessage:(TGTLDynamicObject *)message
{
    if (![message isKindOfClass:[TGTLDynamicObject class]])
        return;
    TGTLDynamicObject *messageMedia = [message objectField:@"media"];
    id photoDesc = [messageMedia field:@"photo"];
    id documentDesc = [messageMedia field:@"document"];
    
    TGChatCalendarDayMedia *media = [[TGChatCalendarDayMedia alloc] init];
    media.messageId = [message int32Field:@"id"];
    if ([photoDesc isKindOfClass:[TLPhoto class]])
    {
        media.image = [[TGImageMediaAttachment alloc] initWithTelegraphDesc:photoDesc];
        media.image.originInfo = [TGMediaOriginInfo mediaOriginInfoForPhoto:photoDesc];
    }
    else if ([documentDesc isKindOfClass:[TLDocument class]])
    {
        media.document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:documentDesc];
        media.document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:documentDesc];
    }
    if (media.image == nil && media.document == nil)
        return;
    _mediaByDay[@(TGChatCalendarDayKeyForTimestamp([message int32Field:@"date"]))] = media;
}

- (void)openDayWithKey:(int)dayKey
{
    TGChatCalendarDayMedia *media = _mediaByDay[@(dayKey)];
    if (_daySelected != nil)
        _daySelected(TGChatCalendarStartForDayKey(dayKey), media.messageId);
    [self closePressed];
}

- (void)dayPressedWithKey:(int)dayKey
{
    if (!_selecting)
        [self openDayWithKey:dayKey];
    else if (_firstSelectedDayKey == dayKey || _lastSelectedDayKey == dayKey)
        [self selectFromDayKey:0 toDayKey:0];
    else if (_firstSelectedDayKey != 0 && _firstSelectedDayKey == _lastSelectedDayKey)
        [self selectFromDayKey:MIN(_firstSelectedDayKey, dayKey) toDayKey:MAX(_firstSelectedDayKey, dayKey)];
    else
        [self selectFromDayKey:dayKey toDayKey:dayKey];
}

- (void)monthPressedWithFirstDayKey:(int)firstDayKey lastDayKey:(int)lastDayKey
{
    if (!_selecting)
        return;
    if (_firstSelectedDayKey == firstDayKey && _lastSelectedDayKey == lastDayKey)
        [self selectFromDayKey:0 toDayKey:0];
    else
        [self selectFromDayKey:firstDayKey toDayKey:lastDayKey];
}

#pragma mark - Selection

- (bool)allowsRangeDeletion
{
    return TGPeerIdIsUser(_peerId);
}

- (void)updateSelectButton
{
    if (![self allowsRangeDeletion])
        return;
    NSString *title = TGLocalized(_selecting ? @"Common.Done" : @"Common.Select");
    [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:title style:_selecting ? UIBarButtonItemStyleDone : UIBarButtonItemStylePlain target:self action:@selector(toggleSelection)] animated:false];
}

- (void)toggleSelection
{
    [self setSelecting:!_selecting];
}

- (void)setSelecting:(bool)selecting
{
    _selecting = selecting;
    [self updateSelectButton];
    [self selectFromDayKey:0 toDayKey:0];
}

- (int32_t)selectedDayCount
{
    if (_firstSelectedDayKey == 0)
        return 0;
    return (int32_t)((TGChatCalendarNoonForDayKey(_lastSelectedDayKey) - TGChatCalendarNoonForDayKey(_firstSelectedDayKey)) / TGChatCalendarSecondsInDay) + 1;
}

- (void)selectFromDayKey:(int)firstDayKey toDayKey:(int)lastDayKey
{
    _firstSelectedDayKey = firstDayKey;
    _lastSelectedDayKey = lastDayKey;
    for (UITableViewCell *cell in [_tableView visibleCells])
        [(TGChatCalendarMonthCell *)cell setFirstSelectedDayKey:firstDayKey lastSelectedDayKey:lastDayKey];
    
    int32_t dayCount = [self selectedDayCount];
    [self setTitleText:dayCount == 0 ? TGLocalized(@"MessageCalendar.Title") : [effectiveLocalization() getPluralized:@"MessageCalendar.DaysSelectedTitle" count:dayCount]];
    [self updateToolbar];
}

- (CGFloat)toolbarHeight
{
    return _selecting ? TGChatCalendarToolbarHeight + self.controllerSafeAreaInset.bottom : 0.0f;
}

- (void)updateToolbar
{
    if (_selecting && _toolbarView == nil)
    {
        _toolbarView = [[UIView alloc] init];
        _toolbarView.backgroundColor = _presentation.pallete.barBackgroundColor;
        _toolbarSeparatorView = [[UIView alloc] init];
        _toolbarSeparatorView.backgroundColor = _presentation.pallete.barSeparatorColor;
        [_toolbarView addSubview:_toolbarSeparatorView];
        _toolbarButton = [[UIButton alloc] init];
        _toolbarButton.titleLabel.font = TGSystemFontOfSize(17.0f);
        [_toolbarButton addTarget:self action:@selector(deletePressed) forControlEvents:UIControlEventTouchUpInside];
        [_toolbarView addSubview:_toolbarButton];
        _toolbarView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        _toolbarSeparatorView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _toolbarButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self.view addSubview:_toolbarView];
    }
    
    int32_t dayCount = [self selectedDayCount];
    NSString *titleKey = @"MessageCalendar.ClearHistoryForTheseDays";
    if (dayCount == 0)
        titleKey = @"DialogList.ClearHistoryConfirmation";
    else if (dayCount == 1)
        titleKey = @"MessageCalendar.ClearHistoryForThisDay";
    [_toolbarButton setTitle:TGLocalized(titleKey) forState:UIControlStateNormal];
    [_toolbarButton setTitleColor:dayCount == 0 ? _presentation.pallete.secondaryTextColor : _presentation.pallete.destructiveColor forState:UIControlStateNormal];
    _toolbarView.hidden = !_selecting;
    
    [self layoutToolbar];
}

- (void)layoutToolbar
{
    CGFloat toolbarHeight = [self toolbarHeight];
    CGSize viewSize = self.view.bounds.size;
    _toolbarView.frame = CGRectMake(0.0f, viewSize.height - toolbarHeight, viewSize.width, toolbarHeight);
    _toolbarSeparatorView.frame = CGRectMake(0.0f, 0.0f, viewSize.width, TGScreenPixel);
    _toolbarButton.frame = CGRectMake(0.0f, 0.0f, viewSize.width, TGChatCalendarToolbarHeight);
    
    UIEdgeInsets contentInset = _tableView.contentInset;
    contentInset.bottom = MAX(self.controllerInset.bottom, toolbarHeight);
    if (!UIEdgeInsetsEqualToEdgeInsets(contentInset, _tableView.contentInset))
    {
        _tableView.contentInset = contentInset;
        _tableView.scrollIndicatorInsets = contentInset;
    }
}

- (void)viewDidLayoutSubviews
{
    if (iosMajorVersion() >= 5)
        [super viewDidLayoutSubviews];
    [self layoutToolbar];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutToolbar];
}

- (void)deletePressed
{
    int32_t dayCount = [self selectedDayCount];
    if (dayCount == 0)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"MessageCalendar.EmptySelectionTooltip") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }
    [self confirmDeletionFromDayKey:_firstSelectedDayKey toDayKey:_lastSelectedDayKey dayCount:dayCount];
}

- (void)confirmDeletionFromDayKey:(int)firstDayKey toDayKey:(int)lastDayKey dayCount:(int32_t)dayCount
{
    TGUser *user = [TGDatabaseInstance() loadUser:_peerId];
    bool isSavedMessages = _peerId == TGTelegraphInstance.clientUserId;
    bool isBot = user.kind != TGUserKindGeneric;
    
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (!isSavedMessages && !isBot)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[NSString stringWithFormat:TGLocalized(@"ChatList.DeleteForEveryone"), user.displayFirstName] action:@"everyone" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(isSavedMessages ? @"Conversation.DeleteManyMessages" : @"ChatList.DeleteForCurrentUser") action:@"myself" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    NSString *title = [effectiveLocalization() getPluralized:@"MessageCalendar.DeleteAlertText" count:dayCount];
    [[[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(TGChatCalendarController *target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"])
            return;
        if (target->_rangeDeletionRequested != nil)
            target->_rangeDeletionRequested(TGChatCalendarStartForDayKey(firstDayKey), TGChatCalendarEndForDayKey(lastDayKey), dayCount, [action isEqualToString:@"everyone"]);
        [target closePressed];
    } target:self] showInView:self.view];
}

#pragma mark - Preview

- (int)dayKeyAtPoint:(CGPoint)point
{
    NSIndexPath *indexPath = [_tableView indexPathForRowAtPoint:[self.view convertPoint:point toView:_tableView]];
    TGChatCalendarMonthCell *cell = indexPath == nil ? nil : (TGChatCalendarMonthCell *)[_tableView cellForRowAtIndexPath:indexPath];
    return [cell dayKeyAtPoint:[self.view convertPoint:point toView:cell.contentView]];
}

- (void)setupPreviews
{
    __weak TGChatCalendarController *weakSelf = self;
    _previewHandle = [TGPreviewMenu setupPreviewControllerForView:self.view configurator:^TGItemPreviewController *(CGPoint location)
    {
        __strong TGChatCalendarController *strongSelf = weakSelf;
        int dayKey = [strongSelf dayKeyAtPoint:location];
        return dayKey == 0 ? nil : [strongSelf previewControllerForDayKey:dayKey];
    }];
    _previewHandle.requiredPressDuration = 0.3;
    _previewHandle.shouldBegin = ^bool(CGPoint point)
    {
        __strong TGChatCalendarController *strongSelf = weakSelf;
        return strongSelf != nil && !strongSelf->_selecting && [strongSelf dayKeyAtPoint:point] != 0;
    };
}

- (TGItemPreviewController *)previewControllerForDayKey:(int)dayKey
{
    TGModernConversationController *conversationController = [[TGInterfaceManager instance] configuredPreviewConversationControlerWithId:_peerId];
    if (conversationController == nil)
        return nil;
    
    TGItemMenuSheetPreviewView *previewView = [[TGItemMenuSheetPreviewView alloc] initWithContext:[TGLegacyComponentsContext shared] frame:CGRectZero];
    __weak TGItemMenuSheetPreviewView *weakPreviewView = previewView;
    __weak TGChatCalendarController *weakSelf = self;
    TGMenuSheetButtonItemView *(^itemWithTitle)(NSString *, TGMenuSheetButtonType, void (^)(TGChatCalendarController *)) = ^(NSString *title, TGMenuSheetButtonType type, void (^action)(TGChatCalendarController *))
    {
        return [[TGMenuSheetButtonItemView alloc] initWithTitle:title type:type action:^
        {
            __strong TGItemMenuSheetPreviewView *strongPreviewView = weakPreviewView;
            [strongPreviewView performCommit];
            TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
            {
                __strong TGChatCalendarController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    action(strongSelf);
            });
        }];
    };
    
    NSMutableArray *actionItems = [[NSMutableArray alloc] init];
    [actionItems addObject:itemWithTitle(TGLocalized(@"Chat.JumpToDate"), TGMenuSheetButtonTypeDefault, ^(TGChatCalendarController *controller)
    {
        [controller openDayWithKey:dayKey];
    })];
    if ([self allowsRangeDeletion])
    {
        [actionItems addObject:itemWithTitle(TGLocalized(@"DialogList.ClearHistoryConfirmation"), TGMenuSheetButtonTypeDestructive, ^(TGChatCalendarController *controller)
        {
            [controller confirmDeletionFromDayKey:dayKey toDayKey:dayKey dayCount:1];
        })];
        [actionItems addObject:itemWithTitle(TGLocalized(@"Common.Select"), TGMenuSheetButtonTypeDefault, ^(TGChatCalendarController *controller)
        {
            [controller setSelecting:true];
            [controller selectFromDayKey:dayKey toDayKey:dayKey];
        })];
    }
    
    TGPreviewConversationItemView *conversationView = [[TGPreviewConversationItemView alloc] initWithConversationController:conversationController];
    conversationView.pressed = ^
    {
        __strong TGItemMenuSheetPreviewView *strongPreviewView = weakPreviewView;
        [strongPreviewView performCommit];
        TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
        {
            __strong TGChatCalendarController *strongSelf = weakSelf;
            [strongSelf openDayWithKey:dayKey];
        });
    };
    [previewView setupWithMainItemViews:@[conversationView] actionItemViews:actionItems];
    
    __weak TGModernConversationController *weakConversationController = conversationController;
    [_previewDisposable setDisposable:[[[TGMessageSearchSignals messageIdForPeerId:_peerId date:TGChatCalendarStartForDayKey(dayKey)] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *messageId)
    {
        __strong TGModernConversationController *strongConversationController = weakConversationController;
        [strongConversationController.companion navigateToMessageId:messageId.intValue scrollBackMessageId:0 forceUnseenMention:false animated:false];
    }]];
    
    TGItemPreviewController *controller = [[TGItemPreviewController alloc] initWithContext:[TGLegacyComponentsContext shared] parentController:self previewView:previewView];
    controller.sourcePointForItem = ^CGPoint(__unused id item)
    {
        return CGPointZero;
    };
    return controller;
}

#pragma mark -

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return _lastMonthIndex - TGChatCalendarFirstMonthIndex + 1;
}

- (CGFloat)tableView:(UITableView *)__unused tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    return [TGChatCalendarMonthCell heightForMonthIndex:TGChatCalendarFirstMonthIndex + (int)indexPath.row];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *const monthCellIdentifier = @"month";
    TGChatCalendarMonthCell *cell = (TGChatCalendarMonthCell *)[tableView dequeueReusableCellWithIdentifier:monthCellIdentifier];
    if (cell == nil)
    {
        cell = [[TGChatCalendarMonthCell alloc] initWithReuseIdentifier:monthCellIdentifier];
        cell.frame = CGRectMake(0.0f, 0.0f, tableView.bounds.size.width, cell.frame.size.height);
        __weak TGChatCalendarController *weakSelf = self;
        cell.dayPressed = ^(int dayKey)
        {
            __strong TGChatCalendarController *strongSelf = weakSelf;
            [strongSelf dayPressedWithKey:dayKey];
        };
        cell.monthPressed = ^(int firstDayKey, int lastDayKey)
        {
            __strong TGChatCalendarController *strongSelf = weakSelf;
            [strongSelf monthPressedWithFirstDayKey:firstDayKey lastDayKey:lastDayKey];
        };
    }
    [self updateCell:cell atIndexPath:indexPath];
    return cell;
}

- (void)updateCell:(TGChatCalendarMonthCell *)cell atIndexPath:(NSIndexPath *)indexPath
{
    [cell setMonthIndex:TGChatCalendarFirstMonthIndex + (int)indexPath.row todayKey:_todayKey mediaByDay:_mediaByDay presentation:_presentation];
    [cell setFirstSelectedDayKey:_firstSelectedDayKey lastSelectedDayKey:_lastSelectedDayKey];
}

- (void)scrollViewDidScroll:(UIScrollView *)__unused scrollView
{
    if (_didScrollToInitialMonth)
        [self loadMediaIfNeeded];
}

@end
