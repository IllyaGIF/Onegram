#ifndef OG_TL_TLUPDATES_STATE_DECLARED
#define OG_TL_TLUPDATES_STATE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLupdates_State : NSObject <TLObject>

@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t qts;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t seq;
@property (assign, nonatomic) int32_t unread_count;

@end

@interface TLupdates_State$updates_state : TLupdates_State
@end

#endif
