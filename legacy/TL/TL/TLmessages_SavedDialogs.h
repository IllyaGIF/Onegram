#ifndef OG_TL_TLMESSAGES_SAVEDDIALOGS_DECLARED
#define OG_TL_TLMESSAGES_SAVEDDIALOGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_SavedDialogs : NSObject <TLObject>


@end

@interface TLmessages_SavedDialogs$messages_savedDialogs : TLmessages_SavedDialogs
@property (retain, nonatomic) NSArray *dialogs;
@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLmessages_SavedDialogs$messages_savedDialogsSlice : TLmessages_SavedDialogs
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *dialogs;
@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLmessages_SavedDialogs$messages_savedDialogsNotModified : TLmessages_SavedDialogs
@property (assign, nonatomic) int32_t count;
@end

#endif
