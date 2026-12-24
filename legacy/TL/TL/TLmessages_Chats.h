#ifndef OG_TL_TLMESSAGES_CHATS_DECLARED
#define OG_TL_TLMESSAGES_CHATS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_Chats : NSObject <TLObject>

@property (retain, nonatomic) NSArray *chats;

@end

@interface TLmessages_Chats$messages_chats : TLmessages_Chats
@end

@interface TLmessages_Chats$messages_chatsSlice : TLmessages_Chats
@property (assign, nonatomic) int32_t count;
@end

#endif
