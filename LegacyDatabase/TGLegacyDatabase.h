#import <Foundation/Foundation.h>

@class TGLegacyUser;
@class TGChatModel;
@class SSignal;

@interface TGLegacyDatabase : NSObject

- (instancetype)initWithPath:(NSString *)path;
- (SSignal *)contactUsersMatchingPhone:(NSString *)phoneNumber;
- (NSArray *)contactUsersWithPhoneNumberSync:(NSString *)phoneNumber;
- (NSArray *)frequentContactUsers;
- (NSDictionary *)unreadCountsByPeerIdForUsers:(NSArray *)users;

- (TGLegacyUser *)userWithIdSync:(int64_t)userId;
- (TGChatModel *)conversationWithIdSync:(int64_t)conversationId;

- (NSData *)customPropertySync:(NSString *)name;

+ (NSString *)cleanPhone:(NSString *)phone clip:(bool)clip;

@end
