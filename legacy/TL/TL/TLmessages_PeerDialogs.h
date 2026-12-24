#ifndef OG_TL_TLMESSAGES_PEERDIALOGS_DECLARED
#define OG_TL_TLMESSAGES_PEERDIALOGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLupdates_State;

@interface TLmessages_PeerDialogs : NSObject <TLObject>

@property (retain, nonatomic) NSArray *dialogs;
@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) TLupdates_State *state;

@end

@interface TLmessages_PeerDialogs$messages_peerDialogs : TLmessages_PeerDialogs
@end

#endif
