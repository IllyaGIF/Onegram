#ifndef OG_TL_TLSTATSGROUPTOPADMIN_DECLARED
#define OG_TL_TLSTATSGROUPTOPADMIN_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStatsGroupTopAdmin : NSObject <TLObject>
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t deleted;
@property (assign, nonatomic) int32_t kicked;
@property (assign, nonatomic) int32_t banned;
@end

@interface TLStatsGroupTopAdmin$statsGroupTopAdmin : TLStatsGroupTopAdmin
@end

#endif
