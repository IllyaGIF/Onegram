#ifndef OG_TL_TLGROUPCALLPARTICIPANTVIDEO_DECLARED
#define OG_TL_TLGROUPCALLPARTICIPANTVIDEO_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLGroupCallParticipantVideo : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *endpoint;
@property (retain, nonatomic) NSArray *source_groups;
@property (assign, nonatomic) int32_t audio_source;
@end

@interface TLGroupCallParticipantVideo$groupCallParticipantVideo : TLGroupCallParticipantVideo
@end

#endif
