#ifndef OG_TL_TLRPCACCOUNT_REPORTPEER_DECLARED
#define OG_TL_TLRPCACCOUNT_REPORTPEER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLReportReason;

@interface TLRPCaccount_reportPeer : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLReportReason *reason;
@property (retain, nonatomic) NSString *message;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_reportPeer$account_reportPeer : TLRPCaccount_reportPeer
@end

#endif
