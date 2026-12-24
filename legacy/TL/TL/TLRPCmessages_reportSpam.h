#ifndef OG_TL_TLRPCMESSAGES_REPORTSPAM_DECLARED
#define OG_TL_TLRPCMESSAGES_REPORTSPAM_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCmessages_reportSpam : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_reportSpam$messages_reportSpam : TLRPCmessages_reportSpam
@end

#endif
