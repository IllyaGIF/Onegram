#ifndef OG_TL_TLMSGSSTATEINFO_DECLARED
#define OG_TL_TLMSGSSTATEINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMsgsStateInfo : NSObject <TLObject>

@property (assign, nonatomic) int64_t req_msg_id;
@property (retain, nonatomic) NSString *info;

@end

@interface TLMsgsStateInfo$msgs_state_info : TLMsgsStateInfo


@end

#endif
