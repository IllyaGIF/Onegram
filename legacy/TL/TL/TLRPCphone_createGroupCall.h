#ifndef OG_TL_TLRPCPHONE_CREATEGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_CREATEGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCphone_createGroupCall : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t random_id;
@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int32_t schedule_date;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_createGroupCall$phone_createGroupCall : TLRPCphone_createGroupCall
@end

#endif
