#import <Foundation/Foundation.h>

@class TGUser;

@interface TGMiniAppBiometry : NSObject

@property (nonatomic, readonly) bool accessRequested;
@property (nonatomic, readonly) bool accessGranted;

+ (instancetype)existingStateForBotId:(int64_t)botId accountId:(int64_t)accountId;
+ (instancetype)stateForBotId:(int64_t)botId accountId:(int64_t)accountId;
+ (NSArray *)botIdsForAccountId:(int64_t)accountId;

- (void)setAccessGranted:(bool)accessGranted;
- (bool)updateToken:(NSString *)token;

- (NSDictionary *)info;
- (void)requestAccessForBot:(TGUser *)bot reason:(NSString *)reason completion:(void (^)(void))completion;
- (void)authorizeBot:(TGUser *)bot completion:(void (^)(bool authorized, NSString *token))completion;

@end
