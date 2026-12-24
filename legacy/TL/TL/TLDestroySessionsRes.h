#ifndef OG_TL_TLDESTROYSESSIONSRES_DECLARED
#define OG_TL_TLDESTROYSESSIONSRES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLDestroySessionsRes : NSObject <TLObject>

@property (retain, nonatomic) NSArray *destroy_results;

@end

@interface TLDestroySessionsRes$destroy_sessions_res : TLDestroySessionsRes


@end

#endif
