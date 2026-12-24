#import <Foundation/Foundation.h>

@class TLExportedChatInvite;
@class TLChatInviteImporter;

@interface TGChatInviteLink : NSObject

@property (nonatomic, strong, readonly) NSString *link;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, readonly) int64_t adminId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, readonly) int32_t startDate;
@property (nonatomic, readonly) int32_t expireDate;
@property (nonatomic, readonly) int32_t usageLimit;
@property (nonatomic, readonly) int32_t usage;
@property (nonatomic, readonly) int32_t requested;
@property (nonatomic, readonly) int32_t subscriptionExpired;
@property (nonatomic, readonly) bool revoked;
@property (nonatomic, readonly) bool permanent;
@property (nonatomic, readonly) bool requestNeeded;
@property (nonatomic, readonly) int32_t subscriptionPeriod;
@property (nonatomic, readonly) int64_t subscriptionAmount;

- (instancetype)initWithTL:(TLExportedChatInvite *)invite;

- (bool)isExpiredAtTime:(int32_t)time;
- (bool)isExhausted;
- (bool)isActiveAtTime:(int32_t)time;
- (NSString *)displayTitle;

@end

@interface TGChatInviteImporter : NSObject

@property (nonatomic, readonly) int64_t userId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, strong, readonly) NSString *about;
@property (nonatomic, readonly) int64_t approvedBy;
@property (nonatomic, readonly) bool requested;
@property (nonatomic, readonly) bool viaChatlist;

- (instancetype)initWithTL:(TLChatInviteImporter *)importer;

@end

@interface TGChatInviteAdmin : NSObject

@property (nonatomic, readonly) int64_t adminId;
@property (nonatomic, readonly) int32_t invitesCount;
@property (nonatomic, readonly) int32_t revokedInvitesCount;

- (instancetype)initWithAdminId:(int64_t)adminId invitesCount:(int32_t)invitesCount revokedInvitesCount:(int32_t)revokedInvitesCount;

@end
