#ifndef OG_TL_TLMSGRESENDREQ_DECLARED
#define OG_TL_TLMSGRESENDREQ_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMsgResendReq : NSObject <TLObject>

@property (retain, nonatomic) NSArray *msg_ids;

@end

@interface TLMsgResendReq$msg_resend_req : TLMsgResendReq


@end

#endif
