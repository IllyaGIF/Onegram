#ifndef OG_TL_TLMESSAGES_CHATFULL_DECLARED
#define OG_TL_TLMESSAGES_CHATFULL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatFull;

@interface TLmessages_ChatFull : NSObject <TLObject>

@property (retain, nonatomic) TLChatFull *full_chat;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLmessages_ChatFull$messages_chatFull : TLmessages_ChatFull
@end

#endif
