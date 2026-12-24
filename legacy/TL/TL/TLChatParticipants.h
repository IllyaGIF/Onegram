#ifndef OG_TL_TLCHATPARTICIPANTS_DECLARED
#define OG_TL_TLCHATPARTICIPANTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChatParticipants : NSObject <TLObject>

@property (assign, nonatomic) int64_t chat_id;
@property (retain, nonatomic) NSArray *participants;
@property (assign, nonatomic) int32_t version;

@end

@interface TLChatParticipants$chatParticipants : TLChatParticipants


@end

#endif
