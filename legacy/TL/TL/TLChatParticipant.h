#ifndef OG_TL_TLCHATPARTICIPANT_DECLARED
#define OG_TL_TLCHATPARTICIPANT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChatParticipant : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;

@end

@interface TLChatParticipant$chatParticipant : TLChatParticipant

@property (assign, nonatomic) int64_t inviter_id;
@property (assign, nonatomic) int32_t date;

@end

@interface TLChatParticipant$chatParticipantCreator : TLChatParticipant


@end

@interface TLChatParticipant$chatParticipantAdmin : TLChatParticipant

@property (assign, nonatomic) int64_t inviter_id;
@property (assign, nonatomic) int32_t date;

@end

#endif
