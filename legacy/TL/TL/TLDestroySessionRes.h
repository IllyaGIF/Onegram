#ifndef OG_TL_TLDESTROYSESSIONRES_DECLARED
#define OG_TL_TLDESTROYSESSIONRES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLDestroySessionRes : NSObject <TLObject>

@property (assign, nonatomic) int64_t session_id;

@end

@interface TLDestroySessionRes$destroy_session_ok : TLDestroySessionRes


@end

@interface TLDestroySessionRes$destroy_session_none : TLDestroySessionRes


@end

#endif
