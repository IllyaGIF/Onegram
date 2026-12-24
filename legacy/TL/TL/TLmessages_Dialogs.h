#ifndef OG_TL_TLMESSAGES_DIALOGS_DECLARED
#define OG_TL_TLMESSAGES_DIALOGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_Dialogs : NSObject <TLObject>

@property (retain, nonatomic) NSArray *dialogs;
@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLmessages_Dialogs$messages_dialogs : TLmessages_Dialogs
@end

@interface TLmessages_Dialogs$messages_dialogsSlice : TLmessages_Dialogs
@property (assign, nonatomic) int32_t count;
@end

#endif
