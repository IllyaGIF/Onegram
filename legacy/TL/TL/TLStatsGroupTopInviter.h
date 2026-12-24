#ifndef OG_TL_TLSTATSGROUPTOPINVITER_DECLARED
#define OG_TL_TLSTATSGROUPTOPINVITER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStatsGroupTopInviter : NSObject <TLObject>
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t invitations;
@end

@interface TLStatsGroupTopInviter$statsGroupTopInviter : TLStatsGroupTopInviter
@end

#endif
