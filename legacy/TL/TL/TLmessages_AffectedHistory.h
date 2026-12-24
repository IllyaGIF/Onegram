#ifndef OG_TL_TLMESSAGES_AFFECTEDHISTORY_DECLARED
#define OG_TL_TLMESSAGES_AFFECTEDHISTORY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_AffectedHistory : NSObject <TLObject>

@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@property (assign, nonatomic) int32_t offset;

@end

@interface TLmessages_AffectedHistory$messages_affectedHistory : TLmessages_AffectedHistory
@end

#endif
