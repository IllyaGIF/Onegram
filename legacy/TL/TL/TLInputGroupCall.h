#ifndef OG_TL_TLINPUTGROUPCALL_DECLARED
#define OG_TL_TLINPUTGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLInputGroupCall : NSObject <TLObject>
@end

@interface TLInputGroupCall$inputGroupCall : TLInputGroupCall
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

#endif
