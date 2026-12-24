#ifndef OG_TL_TLMSGSALLINFO_DECLARED
#define OG_TL_TLMSGSALLINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMsgsAllInfo : NSObject <TLObject>

@property (retain, nonatomic) NSArray *msg_ids;
@property (retain, nonatomic) NSString *info;

@end

@interface TLMsgsAllInfo$msgs_all_info : TLMsgsAllInfo


@end

#endif
