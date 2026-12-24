#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGChatInviteLink;
@class TGChatInviteImporter;

@interface TGChatInviteLinkList : NSObject

@property (nonatomic, readonly) int32_t count;
@property (nonatomic, strong, readonly) NSArray *links;

@end

@interface TGChatInviteImporterList : NSObject

@property (nonatomic, readonly) int32_t count;
@property (nonatomic, strong, readonly) NSArray *importers;

@end

@interface TGChatInviteLinkRevocation : NSObject

@property (nonatomic, strong, readonly) TGChatInviteLink *revokedLink;
@property (nonatomic, strong, readonly) TGChatInviteLink *replacementLink;

@end

@interface TGChatInviteLinkSignals : NSObject

+ (SSignal *)inviteLinksForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash adminId:(int64_t)adminId revoked:(bool)revoked offset:(TGChatInviteLink *)offset limit:(int32_t)limit;
+ (SSignal *)inviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link;
+ (SSignal *)createInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash title:(NSString *)title expireDate:(int32_t)expireDate usageLimit:(int32_t)usageLimit requestNeeded:(bool)requestNeeded;
+ (SSignal *)editInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link title:(NSString *)title expireDate:(int32_t)expireDate usageLimit:(int32_t)usageLimit requestNeeded:(bool)requestNeeded;
+ (SSignal *)revokeInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link;
+ (SSignal *)deleteInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link;
+ (SSignal *)deleteRevokedInviteLinksForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash adminId:(int64_t)adminId;
+ (SSignal *)invitingAdminsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)importersForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link requested:(bool)requested query:(NSString *)query offset:(TGChatInviteImporter *)offset limit:(int32_t)limit;
+ (SSignal *)processJoinRequestForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash userId:(int64_t)userId approve:(bool)approve;
+ (SSignal *)processAllJoinRequestsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link approve:(bool)approve;

+ (void)storePrimaryLink:(NSString *)link peerId:(int64_t)peerId;

@end
