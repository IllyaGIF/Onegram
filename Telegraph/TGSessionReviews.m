#import "TGSessionReviews.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGAppConfiguration.h"
#import "TGAuthSessionListSignals.h"
#import "TGAuthSessionsController.h"
#import "TGPrivacyInterface.h"
#import "TGCustomAlertView.h"

NSString *const TGSessionReviewsUpdatedNotification = @"TGSessionReviewsUpdatedNotification";

static NSString *const TGSessionReviewHashKey = @"hash";
static NSString *const TGSessionReviewDeviceKey = @"device";
static NSString *const TGSessionReviewLocationKey = @"location";
static NSString *const TGSessionReviewDateKey = @"date";
static const double TGSessionReviewDefaultLifetime = 7.0 * 24.0 * 60.0 * 60.0;

@implementation TGSessionReview

- (instancetype)initWithDictionary:(NSDictionary *)dictionary
{
    self = [super init];
    if (self != nil)
    {
        _sessionHash = [dictionary[TGSessionReviewHashKey] longLongValue];
        _device = dictionary[TGSessionReviewDeviceKey];
        _location = dictionary[TGSessionReviewLocationKey];
    }
    return self;
}

@end

@implementation TGSessionReviews

+ (NSString *)storageKey
{
    return [[NSString alloc] initWithFormat:@"TGSessionReviews_%lld", (long long)TGTelegraphInstance.clientUserId];
}

+ (NSArray *)storedReviews
{
    double lifetime = TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"authorization_autoconfirm_period", TGSessionReviewDefaultLifetime);
    NSTimeInterval oldestDate = [[NSDate date] timeIntervalSince1970] - lifetime;
    NSMutableArray *reviews = [[NSMutableArray alloc] init];
    for (NSDictionary *review in [[NSUserDefaults standardUserDefaults] arrayForKey:[self storageKey]])
    {
        if ([review isKindOfClass:[NSDictionary class]] && [review[TGSessionReviewDateKey] doubleValue] > oldestDate)
            [reviews addObject:review];
    }
    return reviews;
}

+ (void)storeReviews:(NSArray *)reviews
{
    [[NSUserDefaults standardUserDefaults] setObject:reviews forKey:[self storageKey]];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGSessionReviewsUpdatedNotification object:nil];
}

+ (NSArray *)reviews:(NSArray *)reviews withoutSessionHash:(int64_t)sessionHash
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (NSDictionary *review in reviews)
    {
        if ([review[TGSessionReviewHashKey] longLongValue] != sessionHash)
            [result addObject:review];
    }
    return result;
}

+ (NSArray *)pendingReviews
{
    NSMutableArray *reviews = [[NSMutableArray alloc] init];
    for (NSDictionary *review in [self storedReviews])
        [reviews addObject:[[TGSessionReview alloc] initWithDictionary:review]];
    return reviews;
}

+ (void)addReviewWithSessionHash:(int64_t)sessionHash device:(NSString *)device location:(NSString *)location date:(int32_t)date
{
    TGDispatchOnMainThread(^
    {
        NSDictionary *review = @{TGSessionReviewHashKey: @(sessionHash), TGSessionReviewDeviceKey: device ?: @"", TGSessionReviewLocationKey: location ?: @"", TGSessionReviewDateKey: @(date)};
        NSMutableArray *reviews = [[NSMutableArray alloc] initWithArray:[self reviews:[self storedReviews] withoutSessionHash:sessionHash]];
        [reviews insertObject:review atIndex:0];
        [self storeReviews:reviews];
    });
}

+ (void)removeReviewWithSessionHash:(int64_t)sessionHash
{
    TGDispatchOnMainThread(^
    {
        NSArray *reviews = [self storedReviews];
        NSArray *remainingReviews = [self reviews:reviews withoutSessionHash:sessionHash];
        if (remainingReviews.count != reviews.count)
            [self storeReviews:remainingReviews];
    });
}

+ (void)confirmReview:(TGSessionReview *)review
{
    [self removeReviewWithSessionHash:review.sessionHash];
    [[TGAuthSessionListSignals confirmSessionWithHash:review.sessionHash] startWithNext:nil];
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"ChatList.SessionReview.ConfirmToastTitle") message:[TGPrivacyInterface plainText:TGLocalized(@"ChatList.SessionReview.ConfirmToastText")] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)rejectReview:(TGSessionReview *)review
{
    NSArray *previousReviews = [self storedReviews];
    [self removeReviewWithSessionHash:review.sessionHash];
    [[[TGAuthSessionListSignals terminateSessionWithHash:review.sessionHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
    {
        [self storeReviews:previousReviews];
        [TGAuthSessionsController showSessionError:error];
    } completed:^
    {
        NSString *text = [TGPrivacyInterface plainText:[[NSString alloc] initWithFormat:TGLocalized(@"SessionReview.Text"), review.device, review.location]];
        NSString *message = [[NSString alloc] initWithFormat:@"%@\n\n%@", text, TGLocalized(@"SessionReview.NoticeText")];
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"SessionReview.Title") message:message cancelButtonTitle:TGLocalized(@"SessionReview.OkAction") okButtonTitle:nil completionBlock:nil];
    }];
}

+ (NSString *)titleForReviews:(NSArray *)reviews
{
    NSString *title = TGLocalized(@"ChatList.SessionReview.PanelTitle");
    return reviews.count > 1 ? [[NSString alloc] initWithFormat:@"1/%d %@", (int)reviews.count, title] : title;
}

+ (NSString *)textForReview:(TGSessionReview *)review
{
    return [[NSString alloc] initWithFormat:TGLocalized(@"ChatList.SessionReview.PanelText"), review.device, review.location];
}

@end
