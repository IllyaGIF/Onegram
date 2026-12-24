#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGMessage;

@interface TGMessageReactionEntry : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) NSString *reaction;
@property (nonatomic, readonly) int32_t date;

- (instancetype)initWithPeerId:(int64_t)peerId reaction:(NSString *)reaction date:(int32_t)date;

@end

@interface TGMessageReactionListPage : NSObject

@property (nonatomic, readonly) int32_t count;
@property (nonatomic, strong, readonly) NSArray *entries;
@property (nonatomic, strong, readonly) NSString *nextOffset;

- (instancetype)initWithCount:(int32_t)count entries:(NSArray *)entries nextOffset:(NSString *)nextOffset;

@end

@interface TGMessageReactionDetails : NSObject

@property (nonatomic, readonly) bool canSeeList;
@property (nonatomic, strong, readonly) NSString *summary;
@property (nonatomic, strong, readonly) NSArray *recentEntries;

- (instancetype)initWithCanSeeList:(bool)canSeeList summary:(NSString *)summary recentEntries:(NSArray *)recentEntries;

- (NSArray *)items;
- (NSInteger)totalCount;
- (bool)matchesSummary:(NSString *)summary;

@end

@interface TGMessageReactionListSignals : NSObject

+ (NSArray *)itemsForMessage:(TGMessage *)message;
+ (NSInteger)totalCountOfItems:(NSArray *)items;
+ (bool)summary:(NSString *)summary matchesSummary:(NSString *)otherSummary;

+ (int32_t)readMarkExpirePeriod;
+ (int32_t)readMarkSizeThreshold;

+ (TGMessageReactionDetails *)cachedDetailsForPeerId:(int64_t)peerId messageId:(int32_t)messageId;
+ (SSignal *)detailsForPeerId:(int64_t)peerId messageId:(int32_t)messageId;
+ (SSignal *)listPageForPeerId:(int64_t)peerId messageId:(int32_t)messageId reaction:(NSString *)reaction offset:(NSString *)offset limit:(int32_t)limit;
+ (SSignal *)readParticipantsForPeerId:(int64_t)peerId messageId:(int32_t)messageId;

@end
