#ifndef OG_TL_TLRPCPHONE_GETGROUPPARTICIPANTS_DECLARED
#define OG_TL_TLRPCPHONE_GETGROUPPARTICIPANTS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLphone_GroupParticipants;

@interface TLRPCphone_getGroupParticipants : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) NSArray *ids;
@property (retain, nonatomic) NSArray *sources;
@property (retain, nonatomic) NSString *offset;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_getGroupParticipants$phone_getGroupParticipants : TLRPCphone_getGroupParticipants
@end

#endif
