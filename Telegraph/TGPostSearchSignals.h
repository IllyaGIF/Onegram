#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGConversation;

@interface TGPostSearchLimits : NSObject

@property (nonatomic, readonly) int32_t dailyFreeSearches;
@property (nonatomic, readonly) int32_t remainingFreeSearches;
@property (nonatomic, readonly) int32_t unlockDate;
@property (nonatomic, readonly) int64_t starsPrice;
@property (nonatomic, readonly) bool queryIsFree;

@end

@interface TGPostSearchPage : NSObject

@property (nonatomic, strong, readonly) NSArray *posts;
@property (nonatomic, readonly) int32_t totalCount;
@property (nonatomic, readonly) int32_t nextRate;
@property (nonatomic, readonly) bool completed;
@property (nonatomic, strong, readonly) TGPostSearchLimits *limits;

@end

@interface TGPostSearchSignals : NSObject

+ (SSignal *)limitsForQuery:(NSString *)query;
+ (SSignal *)postsWithHashtag:(NSString *)hashtag nextRate:(int32_t)nextRate lastPost:(TGConversation *)lastPost limit:(int32_t)limit;
+ (SSignal *)postsWithQuery:(NSString *)query allowedStars:(int64_t)allowedStars nextRate:(int32_t)nextRate lastPost:(TGConversation *)lastPost limit:(int32_t)limit;

@end
