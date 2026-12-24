#ifndef OG_TL_TLCHATINVITE_DECLARED
#define OG_TL_TLCHATINVITE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChat;
@class TLChatPhoto;

@interface TLChatInvite : NSObject <TLObject>


@end

@interface TLChatInvite$chatInviteAlready : TLChatInvite
@property (retain, nonatomic) TLChat *chat;
@end

@interface TLChatInvite$chatInviteMeta : TLChatInvite

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) TLChatPhoto *photo;
@property (assign, nonatomic) int32_t participants_count;
@property (retain, nonatomic) NSArray *participants;

@end

#endif
