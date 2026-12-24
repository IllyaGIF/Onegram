#ifndef OG_TL_TLPOPULARCONTACT_DECLARED
#define OG_TL_TLPOPULARCONTACT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPopularContact : NSObject <TLObject>

@property (assign, nonatomic) int64_t client_id;
@property (assign, nonatomic) int32_t importers;

@end

@interface TLPopularContact$popularContact : TLPopularContact
@end

#endif
