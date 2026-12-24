#ifndef OG_TL_TLMESSAGEGROUP_DECLARED
#define OG_TL_TLMESSAGEGROUP_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMessageGroup : NSObject <TLObject>

@property (assign, nonatomic) int32_t min_id;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t count;
@property (assign, nonatomic) int32_t date;

@end

@interface TLMessageGroup$messageGroup : TLMessageGroup


@end

#endif
