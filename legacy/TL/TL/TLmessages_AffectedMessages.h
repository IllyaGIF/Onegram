#ifndef OG_TL_TLMESSAGES_AFFECTEDMESSAGES_DECLARED
#define OG_TL_TLMESSAGES_AFFECTEDMESSAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_AffectedMessages : NSObject <TLObject>

@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLmessages_AffectedMessages$messages_affectedMessages : TLmessages_AffectedMessages
@end

#endif
