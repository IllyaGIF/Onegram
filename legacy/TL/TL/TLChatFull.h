#ifndef OG_TL_TLCHATFULL_DECLARED
#define OG_TL_TLCHATFULL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatParticipants;
@class TLPhoto;
@class TLPeerNotifySettings;
@class TLExportedChatInvite;
@class TLChatReactions;

@interface TLChatFull : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) TLChatParticipants *participants;
@property (retain, nonatomic) TLPhoto *chat_photo;
@property (retain, nonatomic) TLPeerNotifySettings *notify_settings;
@property (retain, nonatomic) TLExportedChatInvite *exported_invite;
@property (retain, nonatomic) NSArray *bot_info;

@end

@interface TLChatFull$chatFull : TLChatFull

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t ttl_period;
@property (assign, nonatomic) int32_t requests_pending;
@property (retain, nonatomic) NSArray *recent_requesters;
@property (retain, nonatomic) TLChatReactions *available_reactions;
@property (assign, nonatomic) int32_t reactions_limit;

@end

#endif
