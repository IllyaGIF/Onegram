#ifndef OG_TL_TLGROUPCALLPARTICIPANTVIDEOSOURCEGROUP_DECLARED
#define OG_TL_TLGROUPCALLPARTICIPANTVIDEOSOURCEGROUP_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLGroupCallParticipantVideoSourceGroup : NSObject <TLObject>
@property (retain, nonatomic) NSString *semantics;
@property (retain, nonatomic) NSArray *sources;
@end

@interface TLGroupCallParticipantVideoSourceGroup$groupCallParticipantVideoSourceGroup : TLGroupCallParticipantVideoSourceGroup
@end

#endif
