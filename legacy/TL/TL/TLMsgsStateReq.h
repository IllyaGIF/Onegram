#ifndef OG_TL_TLMSGSSTATEREQ_DECLARED
#define OG_TL_TLMSGSSTATEREQ_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMsgsStateReq : NSObject <TLObject>

@property (retain, nonatomic) NSArray *msg_ids;

@end

@interface TLMsgsStateReq$msgs_state_req : TLMsgsStateReq


@end

#endif
