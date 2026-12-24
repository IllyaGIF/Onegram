#import "TGOnegramRegistrationEstimate.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"

@implementation TGOnegramRegistrationEstimate

+ (NSMutableDictionary *)cache
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    return cache;
}

+ (NSString *)cacheKeyForUserId:(int64_t)userId
{
    return [[NSString alloc] initWithFormat:@"%lld:%lld", (long long)TGTelegraphInstance.clientUserId, (long long)userId];
}

+ (NSString *)estimatedRegistrationTextForUserId:(int64_t)userId
{
    NSString *text = nil;
    @synchronized ([self cache])
    {
        text = [self cache][[self cacheKeyForUserId:userId]];
    }
    return text.length != 0 ? text : nil;
}

+ (NSString *)textWithDate:(int32_t)date
{
    if (date <= 0)
        return @"";
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    [formatter setDateStyle:NSDateFormatterMediumStyle];
    [formatter setTimeStyle:NSDateFormatterNoStyle];
    return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramProfile.RegistrationNoLaterThan"), [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:date]]];
}

+ (void)loadRegistrationTextForUserId:(int64_t)userId completion:(void (^)(NSString *text))completion
{
    if (userId <= 0 || TGTelegraphInstance.clientUserId == 0)
        return;
    NSString *key = [self cacheKeyForUserId:userId];
    [TGDatabaseInstance() loadEarliestActivityDateForUserId:userId completion:^(int32_t date)
    {
        NSString *text = [self textWithDate:date];
        bool changed = false;
        @synchronized ([self cache])
        {
            NSString *previous = [self cache][key];
            changed = previous == nil || ![previous isEqualToString:text];
            [self cache][key] = text;
        }
        if (changed && completion)
        {
            TGDispatchOnMainThread(^
            {
                completion(text.length != 0 ? text : nil);
            });
        }
    }];
}

@end
