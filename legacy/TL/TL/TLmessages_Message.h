#ifndef OG_TL_TLMESSAGES_MESSAGE_DECLARED
#define OG_TL_TLMESSAGES_MESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLMessage;

@interface TLmessages_Message : NSObject <TLObject>


@end

@interface TLmessages_Message$messages_messageEmpty : TLmessages_Message


@end

@interface TLmessages_Message$messages_message : TLmessages_Message

@property (retain, nonatomic) TLMessage *message;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

#endif
