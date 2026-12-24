#ifndef OG_TL_TLACCOUNTDAYSTTL_DECLARED
#define OG_TL_TLACCOUNTDAYSTTL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLAccountDaysTTL : NSObject <TLObject>

@property (assign, nonatomic) int32_t days;

@end

@interface TLAccountDaysTTL$accountDaysTTL : TLAccountDaysTTL
@end

#endif
