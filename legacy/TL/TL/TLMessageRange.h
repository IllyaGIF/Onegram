#ifndef OG_TL_TLMESSAGERANGE_DECLARED
#define OG_TL_TLMESSAGERANGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMessageRange : NSObject <TLObject>

@property (assign, nonatomic) int32_t min_id;
@property (assign, nonatomic) int32_t max_id;

@end

@interface TLMessageRange$messageRange : TLMessageRange
@end

#endif
