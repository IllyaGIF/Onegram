#ifndef OG_TL_TLMSGSACK_DECLARED
#define OG_TL_TLMSGSACK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMsgsAck : NSObject <TLObject>

@property (retain, nonatomic) NSArray *msg_ids;

@end

@interface TLMsgsAck$msgs_ack : TLMsgsAck


@end

#endif
