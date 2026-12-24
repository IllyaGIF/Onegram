#import "TGOnegramBirthdaysController.h"

#import <objc/message.h>
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGStoriesSignals.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGUserExtendedInfo.h"
#import "TGTelegramNetworking.h"
#import "TGInterfaceManager.h"
#import "TGCommentCollectionItem.h"
#import "TGUser+Telegraph.h"
#import "TL/TLMetaScheme.h"

@interface TGOnegramBirthdayEntry : NSObject

@property (nonatomic) int64_t userId;
@property (nonatomic, strong) NSString *name;
@property (nonatomic) int32_t day;
@property (nonatomic) int32_t month;
@property (nonatomic) int32_t year;
@property (nonatomic) NSInteger daysUntil;

@end

@implementation TGOnegramBirthdayEntry

@end

@interface TGOnegramBirthdaysController ()
{
    SMetaDisposable *_disposable;
    NSArray *_entries;
    bool _loading;
    bool _failed;
    int64_t _account;
    NSArray *_contacts;
    NSUInteger _checked;
    NSMutableArray *_found;
    NSMutableDictionary *_profileDates;
    bool _forceRefresh;
    TGCommentCollectionItem *_progressItem;
    bool _waiting;
}

@end

@implementation TGOnegramBirthdaysController

static int64_t TGCalendarAccount;
static NSMutableDictionary *TGCalendarProfileDates;
static NSTimeInterval TGCalendarLoadedAt;
static NSTimeInterval TGCalendarResumeAt;

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramBirthdays.Title")];
    if (self != nil)
    {
        _disposable = [[SMetaDisposable alloc] init];
        [self reload];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
}

+ (NSInteger)daysUntilDay:(int32_t)day month:(int32_t)month
{
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar];
    NSDate *now = [NSDate date];
    NSDateComponents *todayComponents = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:now];
    NSDate *today = [calendar dateFromComponents:todayComponents];
    for (NSInteger offset = 0; offset < 9; offset++)
    {
        NSDateComponents *components = [[NSDateComponents alloc] init];
        components.year = todayComponents.year + offset;
        components.month = month;
        components.day = day;
        NSDate *date = [calendar dateFromComponents:components];
        if (date == nil)
            continue;
        NSDateComponents *check = [calendar components:NSMonthCalendarUnit | NSDayCalendarUnit fromDate:date];
        if (check.month != month || check.day != day)
            continue;
        NSTimeInterval interval = [date timeIntervalSinceDate:today];
        if (interval >= 0.0)
            return (NSInteger)floor(interval / 86400.0 + 0.5);
    }
    return NSIntegerMax;
}

- (void)reload
{
    _account = TGTelegraphInstance.clientUserId;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (_account != TGCalendarAccount)
        TGCalendarResumeAt = 0;
    if (_forceRefresh || _account != TGCalendarAccount || TGCalendarProfileDates == nil || now < TGCalendarLoadedAt || now - TGCalendarLoadedAt >= 6 * 3600)
    {
        TGCalendarProfileDates = [NSMutableDictionary dictionary];
        TGCalendarAccount = _account;
        TGCalendarLoadedAt = now;
    }
    _profileDates = TGCalendarProfileDates;
    _waiting = false;
    _checked = 0;
    _contacts = nil;
    _found = [NSMutableArray array];
    _entries = nil;
    _loading = true;
    _failed = false;
    __weak TGOnegramBirthdaysController *weakSelf = self;
    [_disposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"contacts.getBirthdays" parameters:@{} dynamicTypes:[NSSet setWithObjects:@"contacts.ContactBirthdays", @"ContactBirthday", @"Birthday", nil]] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGOnegramBirthdaysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (strongSelf->_account != TGTelegraphInstance.clientUserId)
            return;
        NSMutableDictionary *names = [[NSMutableDictionary alloc] init];
        NSArray *users = [result isKindOfClass:[TGTLDynamicObject class]] ? [result arrayField:@"users"] : nil;
        for (id userDesc in users)
        {
            if (![userDesc isKindOfClass:[TLUser class]])
                continue;
            TGUser *user = [[TGUser alloc] initWithTelegraphUserDesc:userDesc];
            if (user.uid != 0)
                names[@(user.uid)] = user.displayName ?: @"";
        }
        [TGStoriesSignals processUsers:users chats:nil];
        NSMutableArray *entries = strongSelf->_found;
        NSArray *contacts = [result isKindOfClass:[TGTLDynamicObject class]] ? [result arrayField:@"contacts"] : nil;
        for (TGTLDynamicObject *contact in contacts)
        {
            if (![contact isKindOfClass:[TGTLDynamicObject class]])
                continue;
            TGTLDynamicObject *birthday = [contact field:@"birthday"];
            if (![birthday isKindOfClass:[TGTLDynamicObject class]])
                continue;
            TGOnegramBirthdayEntry *entry = [[TGOnegramBirthdayEntry alloc] init];
            entry.userId = [contact int64Field:@"contact_id"];
            entry.day = [birthday int32Field:@"day"];
            entry.month = [birthday int32Field:@"month"];
            entry.year = [birthday int32Field:@"year"];
            entry.name = names[@(entry.userId)] ?: [[NSString alloc] initWithFormat:@"%lld", entry.userId];
            if (entry.userId <= 0 || entry.userId == strongSelf->_account || entry.day < 1 || entry.day > 31 || entry.month < 1 || entry.month > 12)
                continue;
            entry.daysUntil = [TGOnegramBirthdaysController daysUntilDay:entry.day month:entry.month];
            if (entry.daysUntil != NSIntegerMax)
                [entries addObject:entry];
        }
        if (contacts == nil)
            strongSelf->_failed = true;
        [strongSelf loadRemainingContacts];
    } error:^(__unused id error)
    {
        __strong TGOnegramBirthdaysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_failed = true;
        [strongSelf loadRemainingContacts];
    } completed:nil]];
}

- (void)publishEntries
{
    _entries = [_found sortedArrayUsingComparator:^NSComparisonResult(TGOnegramBirthdayEntry *first, TGOnegramBirthdayEntry *second)
    {
        if (first.daysUntil == second.daysUntil)
            return [first.name caseInsensitiveCompare:second.name];
        return first.daysUntil < second.daysUntil ? NSOrderedAscending : NSOrderedDescending;
    }];
    [self rebuild];
}

- (void)loadRemainingContacts
{
    int64_t account = _account;
    if (account == 0 || account != TGTelegraphInstance.clientUserId)
        return;
    NSMutableSet *known = [NSMutableSet set];
    for (TGOnegramBirthdayEntry *entry in _found)
        [known addObject:@(entry.userId)];
    __weak TGOnegramBirthdaysController *weakSelf = self;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        NSMutableArray *contacts = [NSMutableArray array];
        for (TGUser *user in [TGDatabaseInstance() loadContactUsers])
        {
            if (user.uid <= 0 || user.uid == account || user.isBot || user.isDeleted || [known containsObject:@(user.uid)])
                continue;
            [contacts addObject:user];
        }
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGOnegramBirthdaysController *controller = weakSelf;
            if (controller == nil || account != TGTelegraphInstance.clientUserId)
                return;
            NSMutableArray *ordered = [NSMutableArray arrayWithCapacity:contacts.count];
            for (TGUser *user in contacts)
                if (controller->_profileDates[@(user.uid)] != nil)
                    [ordered addObject:user];
            for (TGUser *user in contacts)
                if (controller->_profileDates[@(user.uid)] == nil)
                    [ordered addObject:user];
            controller->_contacts = ordered;
            [controller checkNextContact];
        });
    } synchronous:false];
}

- (void)addBirthdayForUser:(TGUser *)user day:(int32_t)day month:(int32_t)month year:(int32_t)year
{
    if (day < 1 || day > 31 || month < 1 || month > 12)
        return;
    TGOnegramBirthdayEntry *entry = [[TGOnegramBirthdayEntry alloc] init];
    entry.userId = user.uid;
    entry.name = user.displayName;
    entry.day = day;
    entry.month = month;
    entry.year = year;
    entry.daysUntil = [TGOnegramBirthdaysController daysUntilDay:day month:month];
    if (entry.daysUntil != NSIntegerMax)
        [_found addObject:entry];
}

- (NSString *)progressText
{
    NSString *progress = _contacts.count == 0 ? TGLocalized(@"OnegramBirthdays.Loading") : [NSString stringWithFormat:TGLocalized(@"OnegramBirthdays.Progress"), (int)_checked, (int)_contacts.count];
    if (!_waiting)
        return progress;
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.timeStyle = NSDateFormatterMediumStyle;
    NSString *time = [formatter stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:TGCalendarResumeAt]];
    return [NSString stringWithFormat:@"%@\n%@", progress, [NSString stringWithFormat:TGLocalized(@"OnegramBirthdays.Wait"), time]];
}

- (void)checkNextContact
{
    if (_account != TGTelegraphInstance.clientUserId)
        return;
    while (_checked < _contacts.count)
    {
        TGUser *cachedUser = _contacts[_checked];
        NSArray *date = _profileDates[@(cachedUser.uid)];
        if (date == nil)
            break;
        if (date.count == 3)
            [self addBirthdayForUser:cachedUser day:[date[0] intValue] month:[date[1] intValue] year:[date[2] intValue]];
        _checked++;
    }
    if (_checked >= _contacts.count)
    {
        _loading = false;
        _contacts = nil;
        [self publishEntries];
        return;
    }
    __weak TGOnegramBirthdaysController *weakSelf = self;
    NSTimeInterval delay = TGCalendarResumeAt - [NSDate timeIntervalSinceReferenceDate];
    if (delay > 0)
    {
        _waiting = true;
        [self publishEntries];
        [_disposable setDisposable:[[[SSignal complete] delay:delay onQueue:[SQueue mainQueue]] startWithNext:nil error:nil completed:^{
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf checkNextContact]; });
        }]];
        return;
    }
    bool wasWaiting = _waiting;
    _waiting = false;
    if (wasWaiting || _entries == nil || _entries.count != _found.count)
        [self publishEntries];
    else
        _progressItem.text = [self progressText];
    TGUser *user = _contacts[_checked];
    [_disposable setDisposable:[[[TGUserExtendedInfo birthdayForUserId:user.uid] deliverOn:[SQueue mainQueue]] startWithNext:^(TGUserExtendedInfo *info)
    {
        __strong TGOnegramBirthdaysController *controller = weakSelf;
        if (controller == nil || controller->_account != TGTelegraphInstance.clientUserId)
            return;
        controller->_profileDates[@(user.uid)] = info.hasBirthday ? @[@(info.birthdayDay), @(info.birthdayMonth), @(info.birthdayYear)] : @[];
        if (info.hasBirthday)
            [controller addBirthdayForUser:user day:info.birthdayDay month:info.birthdayMonth year:info.birthdayYear];
        controller->_checked++;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf checkNextContact]; });
    } error:^(id error)
    {
        __strong TGOnegramBirthdaysController *controller = weakSelf;
        if (controller == nil || controller->_account != TGTelegraphInstance.clientUserId)
            return;
        NSString *type = [error isKindOfClass:[NSString class]] ? error : nil;
        if (error != nil && type == nil && ![error isKindOfClass:[NSError class]])
            type = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        NSString *prefix = @"FLOOD_WAIT_";
        NSInteger seconds = [type hasPrefix:prefix] ? [[type substringFromIndex:prefix.length] integerValue] : 0;
        if (seconds > 0)
        {
            TGCalendarResumeAt = [NSDate timeIntervalSinceReferenceDate] + seconds;
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf checkNextContact]; });
            return;
        }
        controller->_failed = true;
        if ([type hasPrefix:@"FLOOD"] || [type hasPrefix:@"AUTH_"])
        {
            controller->_loading = false;
            controller->_contacts = nil;
            [controller publishEntries];
            return;
        }
        controller->_checked++;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf checkNextContact]; });
    } completed:nil]];
}

- (NSString *)dateTextForEntry:(TGOnegramBirthdayEntry *)entry
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    NSDateComponents *components = [[NSDateComponents alloc] init];
    components.day = entry.day;
    components.month = entry.month;
    components.year = entry.year > 0 ? entry.year : 2000;
    NSDate *date = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] dateFromComponents:components];
    if (entry.year > 0)
    {
        [formatter setDateStyle:NSDateFormatterLongStyle];
        [formatter setTimeStyle:NSDateFormatterNoStyle];
    }
    else
    {
        NSString *format = [NSDateFormatter respondsToSelector:@selector(dateFormatFromTemplate:options:locale:)] ? ((NSString *(*)(id, SEL, NSString *, NSUInteger, NSLocale *))objc_msgSend)([NSDateFormatter class], @selector(dateFormatFromTemplate:options:locale:), @"dMMMM", 0, [NSLocale currentLocale]) : nil;
        [formatter setDateFormat:format.length != 0 ? format : @"d MMMM"];
    }
    return date != nil ? [formatter stringFromDate:date] : @"";
}

- (NSString *)variantForEntry:(TGOnegramBirthdayEntry *)entry
{
    if (entry.daysUntil == 0)
        return TGLocalized(@"OnegramBirthdays.Today");
    if (entry.daysUntil == 1)
        return TGLocalized(@"OnegramBirthdays.Tomorrow");
    if (entry.daysUntil == NSIntegerMax)
        return nil;
    return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramBirthdays.InDays"), (int)entry.daysUntil];
}

- (NSArray *)buildSections
{
    __weak TGOnegramBirthdaysController *weakSelf = self;
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *items = [NSMutableArray array];
    NSString *status = nil;
    if (_loading)
        status = [self progressText];
    else if (_failed)
        status = TGLocalized(_entries.count == 0 ? @"OnegramBirthdays.Failed" : @"OnegramBirthdays.Partial");
    else if (_entries.count == 0)
        status = TGLocalized(@"OnegramBirthdays.Empty");
    _progressItem = status == nil ? nil : [[TGCommentCollectionItem alloc] initWithText:status];
    if (_progressItem != nil)
        [items addObject:_progressItem];
    if (!_loading)
    {
        [items addObject:[self actionWithTitle:TGLocalized(@"OnegramFeed.Refresh") variant:nil pressed:^
        {
            __strong TGOnegramBirthdaysController *controller = weakSelf;
            if (controller == nil)
                return;
            controller->_forceRefresh = !controller->_failed;
            [controller reload];
            [controller rebuild];
        }]];
    }
    [sections addObject:[self sectionWithHeader:nil items:items footer:nil]];
    if (_entries.count == 0)
        return sections;
    NSMutableArray *upcoming = [[NSMutableArray alloc] init];
    NSMutableArray *later = [[NSMutableArray alloc] init];
    for (TGOnegramBirthdayEntry *entry in _entries)
    {
        int64_t userId = entry.userId;
        NSString *description = [self dateTextForEntry:entry];
        if (entry.year > 0 && entry.daysUntil != NSIntegerMax)
        {
            NSDateComponents *next = [[NSDateComponents alloc] init];
            next.day = (NSInteger)entry.daysUntil;
            NSDate *nextDate = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] dateByAddingComponents:next toDate:[NSDate date] options:0];
            NSInteger turning = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] components:NSYearCalendarUnit fromDate:nextDate].year - entry.year;
            if (turning > 0 && turning < 150)
                description = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramBirthdays.Turns"), description, (int)turning];
        }
        id item = [self actionWithTitle:entry.name variant:[self variantForEntry:entry] description:description pressed:^
        {
            [[TGInterfaceManager instance] navigateToConversationWithId:userId conversation:nil animated:true];
        }];
        [(entry.daysUntil <= 30 ? upcoming : later) addObject:item];
    }
    if (upcoming.count != 0)
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramBirthdays.Upcoming") items:upcoming footer:nil]];
    if (later.count != 0)
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramBirthdays.Later") items:later footer:nil]];
    [sections addObject:[self sectionWithHeader:nil items:@[[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramBirthdays.Info")]] footer:nil]];
    return sections;
}

@end
