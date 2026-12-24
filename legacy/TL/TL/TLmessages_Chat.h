#ifndef OG_TL_TLMESSAGES_CHAT_DECLARED
#define OG_TL_TLMESSAGES_CHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChat;

@interface TLmessages_Chat : NSObject <TLObject>

@property (retain, nonatomic) TLChat *chat;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLmessages_Chat$messages_chat : TLmessages_Chat


@end

#endif
