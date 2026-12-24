#ifndef OG_TL_TLRPCPHONE_TOGGLEGROUPCALLSETTINGS_DECLARED
#define OG_TL_TLRPCPHONE_TOGGLEGROUPCALLSETTINGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_toggleGroupCallSettings : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) bool join_muted;
@property (assign, nonatomic) bool messages_enabled;
@property (assign, nonatomic) int64_t send_paid_messages_stars;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings : TLRPCphone_toggleGroupCallSettings
@end

#endif
