#ifndef OG_TL_TLMESSAGES_MESSAGES_DECLARED
#define OG_TL_TLMESSAGES_MESSAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_Messages : NSObject <TLObject>

@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLmessages_Messages$messages_messages : TLmessages_Messages


@end

@interface TLmessages_Messages$messages_messagesSlice : TLmessages_Messages

@property (assign, nonatomic) int32_t count;

@end

@interface TLmessages_Messages$messages_channelMessages : TLmessages_Messages

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t count;

@end

#endif
