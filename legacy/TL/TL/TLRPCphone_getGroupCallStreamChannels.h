#ifndef OG_TL_TLRPCPHONE_GETGROUPCALLSTREAMCHANNELS_DECLARED
#define OG_TL_TLRPCPHONE_GETGROUPCALLSTREAMCHANNELS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLphone_GroupCallStreamChannels;

@interface TLRPCphone_getGroupCallStreamChannels : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_getGroupCallStreamChannels$phone_getGroupCallStreamChannels : TLRPCphone_getGroupCallStreamChannels
@end

#endif
