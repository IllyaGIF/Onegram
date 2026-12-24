#ifndef OG_TL_TLGROUPCALLPARTICIPANT_DECLARED
#define OG_TL_TLGROUPCALLPARTICIPANT_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLGroupCallParticipantVideo;
@class TLPeer;

@interface TLGroupCallParticipant : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t active_date;
@property (assign, nonatomic) int32_t source;
@property (assign, nonatomic) int32_t volume;
@property (retain, nonatomic) NSString *about;
@property (assign, nonatomic) int64_t raise_hand_rating;
@property (retain, nonatomic) TLGroupCallParticipantVideo *video;
@property (retain, nonatomic) TLGroupCallParticipantVideo *presentation;
@property (assign, nonatomic) int64_t paid_stars_total;
@end

@interface TLGroupCallParticipant$groupCallParticipant : TLGroupCallParticipant
@end

#endif
