#ifndef OG_TL_TLRPCMESSAGES_HIDEREPORTSPAM_DECLARED
#define OG_TL_TLRPCMESSAGES_HIDEREPORTSPAM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCmessages_hideReportSpam : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_hideReportSpam$messages_hideReportSpam : TLRPCmessages_hideReportSpam


@end

#endif
