#import "TGUserInfoBusinessHoursCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramRuntime/OGRemoteClock.h"

#import "TGUserInfoBusinessHoursCollectionItemView.h"
#import "TGBusinessInfo.h"
#import "TGBusinessTimezones.h"
#import "TGTimer.h"

static const NSTimeInterval TGUserInfoBusinessHoursRefreshInterval = 30.0;

@interface TGUserInfoBusinessHoursCollectionItem ()
{
    TGUserInfoBusinessHoursContent *_content;
    NSString *_copyText;
    bool _expanded;
    bool _showsLocalTime;

    CGSize _containerSize;
    UIEdgeInsets _safeAreaInset;

    id<SDisposable> _timezonesDisposable;
    TGTimer *_refreshTimer;
}

@end

@implementation TGUserInfoBusinessHoursCollectionItem

- (instancetype)initWithWorkHours:(TGBusinessWorkHours *)workHours
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.groupedInTelegramStyle = true;
        self.deselectAutomatically = true;

        _workHours = workHours;
        [self updateContent];

        __weak TGUserInfoBusinessHoursCollectionItem *weakSelf = self;
        _timezonesDisposable = [[[TGBusinessTimezones updates] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
        {
            __strong TGUserInfoBusinessHoursCollectionItem *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf refreshAnimated:false];
        }];
        [TGBusinessTimezones refreshIfNeeded];
    }
    return self;
}

- (void)dealloc
{
    [_timezonesDisposable dispose];
    [_refreshTimer invalidate];
}

- (Class)itemViewClass
{
    return [TGUserInfoBusinessHoursCollectionItemView class];
}

- (NSString *)timeTextForMinute:(NSInteger)minute
{
    NSInteger dayMinute = ((minute % TGBusinessMinutesPerDay) + TGBusinessMinutesPerDay) % TGBusinessMinutesPerDay;
    return [TGDateUtils stringForShortTimeWithHours:(int)(dayMinute / 60) minutes:(int)(dayMinute % 60)];
}

- (NSString *)textForSchedule:(TGBusinessDaySchedule *)schedule separator:(NSString *)separator
{
    if (schedule.state == TGBusinessDayStateClosed)
        return TGLocalized(@"OnegramProfile.BusinessHoursDayClosed");
    if (schedule.state == TGBusinessDayStateOpen)
        return TGLocalized(@"OnegramProfile.BusinessHoursDayOpen24h");
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    for (TGBusinessDayInterval *interval in schedule.intervals)
        [parts addObject:[[NSString alloc] initWithFormat:@"%@ - %@", [self timeTextForMinute:interval.startMinute], [self timeTextForMinute:interval.endMinute]]];
    return [parts componentsJoinedByString:separator];
}

- (NSArray *)weekdayTitles
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    NSString *code = effectiveLocalization().languageCode;
    formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:code.length == 0 ? @"en" : code];
    NSArray *symbols = [formatter standaloneWeekdaySymbols];
    NSMutableArray *titles = [[NSMutableArray alloc] initWithCapacity:7];
    for (NSUInteger day = 0; day < 7; day++)
    {
        NSString *symbol = symbols.count == 7 ? symbols[(day + 1) % 7] : @"";
        if (symbol.length != 0)
            symbol = [[[symbol substringToIndex:1] uppercaseString] stringByAppendingString:[symbol substringFromIndex:1]];
        [titles addObject:symbol];
    }
    return titles;
}

- (void)updateContent
{
    NSInteger businessOffset = [TGBusinessTimezones utcOffsetForTimezoneId:_workHours.timezoneId];
    NSInteger offsetMinutes = ([TGBusinessTimezones localUtcOffset] - businessOffset) / 60;
    NSInteger businessNow = [TGBusinessWorkHours weekMinuteForTimestamp:OGRemoteClockTime() utcOffset:businessOffset];
    bool isOpen = [_workHours isOpenAtWeekMinute:businessNow];
    NSInteger minutesUntilOpen = isOpen ? 0 : [_workHours minutesUntilOpenFromWeekMinute:businessNow];
    bool expandable = ![_workHours isAlwaysOpen] && (isOpen || minutesUntilOpen >= 0);
    bool timezoneDependent = expandable && offsetMinutes != 0;
    if (!timezoneDependent)
        _showsLocalTime = false;
    if (!expandable)
        _expanded = false;

    NSInteger displayOffset = _showsLocalTime ? offsetMinutes : 0;
    NSInteger displayNow = (((businessNow + displayOffset) % TGBusinessMinutesPerWeek) + TGBusinessMinutesPerWeek) % TGBusinessMinutesPerWeek;
    NSInteger today = displayNow / TGBusinessMinutesPerDay;
    NSArray *schedule = [_workHours weekScheduleWithOffsetMinutes:displayOffset];
    NSArray *weekdayTitles = [self weekdayTitles];

    TGUserInfoBusinessHoursContent *content = [[TGUserInfoBusinessHoursContent alloc] init];
    content.title = TGLocalized(@"OnegramProfile.BusinessHours");
    content.isOpen = isOpen;
    content.statusText = isOpen ? TGLocalized(@"OnegramProfile.BusinessHoursOpen") : TGLocalized(@"OnegramProfile.BusinessHoursClosed");
    content.expandable = expandable;
    if (timezoneDependent)
        content.timezoneSwitchTitle = _showsLocalTime ? TGLocalized(@"OnegramProfile.BusinessHoursTimezoneMy") : TGLocalized(@"OnegramProfile.BusinessHoursTimezoneBusiness");

    if (isOpen || minutesUntilOpen < 0)
        content.todayText = [self textForSchedule:schedule[today] separator:@"\n"];
    else if (minutesUntilOpen < 60)
        content.todayText = [effectiveLocalization() getPluralized:@"OnegramProfile.BusinessHoursOpensInMinutes" count:(int32_t)MAX(1, minutesUntilOpen)];
    else if (minutesUntilOpen < 6 * 60)
        content.todayText = [effectiveLocalization() getPluralized:@"OnegramProfile.BusinessHoursOpensInHours" count:(int32_t)(minutesUntilOpen / 60)];
    else
    {
        NSInteger openMinute = displayNow + minutesUntilOpen;
        NSInteger dayDelta = openMinute / TGBusinessMinutesPerDay - today;
        NSString *timeText = [self timeTextForMinute:openMinute];
        if (dayDelta == 0)
            content.todayText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramProfile.BusinessHoursOpensTodayAt"), timeText];
        else if (dayDelta == 1)
            content.todayText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramProfile.BusinessHoursOpensTomorrowAt"), timeText];
        else
            content.todayText = [effectiveLocalization() getPluralized:@"OnegramProfile.BusinessHoursOpensInDays" count:(int32_t)dayDelta];
    }

    if (expandable)
    {
        NSMutableArray *dayTitles = [[NSMutableArray alloc] init];
        NSMutableArray *dayTexts = [[NSMutableArray alloc] init];
        for (NSInteger i = 1; i < 7; i++)
        {
            NSInteger day = (today + i) % 7;
            [dayTitles addObject:weekdayTitles[day]];
            [dayTexts addObject:[self textForSchedule:schedule[day] separator:@"\n"]];
        }
        content.dayTitles = dayTitles;
        content.dayTexts = dayTexts;
    }
    _content = content;

    NSMutableArray *copyLines = [[NSMutableArray alloc] init];
    for (NSInteger day = 0; day < 7; day++)
        [copyLines addObject:[[NSString alloc] initWithFormat:@"%@: %@", weekdayTitles[day], [self textForSchedule:schedule[day] separator:@", "]]];
    _copyText = [copyLines componentsJoinedByString:@"\n"];

    self.selectable = expandable;
    self.highlightable = expandable;
}

- (CGFloat)currentHeight
{
    return [TGUserInfoBusinessHoursCollectionItemView heightForContent:_content expanded:_expanded width:_containerSize.width safeAreaInset:_safeAreaInset];
}

- (void)refreshAnimated:(bool)animated
{
    CGFloat previousHeight = [self currentHeight];
    [self updateContent];
    [(TGUserInfoBusinessHoursCollectionItemView *)self.boundView setContent:_content expanded:_expanded animated:animated];
    if (ABS([self currentHeight] - previousHeight) > FLT_EPSILON && _layoutChanged)
        _layoutChanged();
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _containerSize = containerSize;
    _safeAreaInset = safeAreaInset;
    return CGSizeMake(containerSize.width, [self currentHeight]);
}

- (void)bindView:(TGUserInfoBusinessHoursCollectionItemView *)view
{
    [super bindView:view];

    [self updateContent];
    [view setContent:_content expanded:_expanded animated:false];

    __weak TGUserInfoBusinessHoursCollectionItem *weakSelf = self;
    view.timezoneSwitchPressed = ^
    {
        __strong TGUserInfoBusinessHoursCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf toggleTimezone];
    };

    [_refreshTimer invalidate];
    _refreshTimer = [[TGTimer alloc] initWithTimeout:TGUserInfoBusinessHoursRefreshInterval repeat:true completion:^
    {
        __strong TGUserInfoBusinessHoursCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf refreshAnimated:false];
    } queue:dispatch_get_main_queue()];
    [_refreshTimer start];
}

- (void)unbindView
{
    ((TGUserInfoBusinessHoursCollectionItemView *)self.boundView).timezoneSwitchPressed = nil;
    [_refreshTimer invalidate];
    _refreshTimer = nil;

    [super unbindView];
}

- (void)toggleTimezone
{
    _showsLocalTime = !_showsLocalTime;
    _expanded = true;
    [self refreshAnimated:true];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (!_content.expandable)
        return;
    _expanded = !_expanded;
    [self refreshAnimated:true];
}

- (bool)itemWantsMenu
{
    return true;
}

- (bool)itemCanPerformAction:(SEL)action
{
    return action == @selector(copy:);
}

- (void)itemPerformAction:(SEL)action
{
    if (action == @selector(copy:) && _copyText.length != 0)
        [[UIPasteboard generalPasteboard] setString:_copyText];
}

@end
