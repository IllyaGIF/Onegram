#ifndef OG_TL_TLMESSAGEACTION_DECLARED
#define OG_TL_TLMESSAGEACTION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhoto;
@class TLInputGroupCall;

@interface TLMessageAction : NSObject <TLObject>


@end

@interface TLMessageAction$messageActionEmpty : TLMessageAction
@end

@interface TLMessageAction$messageActionChatCreate : TLMessageAction

@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLMessageAction$messageActionChatEditTitle : TLMessageAction
@property (retain, nonatomic) NSString *title;
@end

@interface TLMessageAction$messageActionChatEditPhoto : TLMessageAction
@property (retain, nonatomic) TLPhoto *photo;
@end

@interface TLMessageAction$messageActionChatDeletePhoto : TLMessageAction
@end

@interface TLMessageAction$messageActionChatDeleteUser : TLMessageAction

@property (assign, nonatomic) int64_t user_id;

@end

@interface TLMessageAction$messageActionSentRequest : TLMessageAction

@property (assign, nonatomic) bool has_phone;

@end

@interface TLMessageAction$messageActionAcceptRequest : TLMessageAction


@end

@interface TLMessageAction$messageActionChatJoinedByLink : TLMessageAction

@property (assign, nonatomic) int64_t inviter_id;

@end

@interface TLMessageAction$messageActionChannelCreate : TLMessageAction
@property (retain, nonatomic) NSString *title;
@end

@interface TLMessageAction$messageActionChannelToggleComments : TLMessageAction

@property (assign, nonatomic) bool enabled;

@end

@interface TLMessageAction$messageActionChatMigrateTo : TLMessageAction

@property (assign, nonatomic) int64_t channel_id;

@end

@interface TLMessageAction$messageActionChatDeactivate : TLMessageAction


@end

@interface TLMessageAction$messageActionChatActivate : TLMessageAction


@end

@interface TLMessageAction$messageActionChannelMigrateFrom : TLMessageAction

@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int64_t chat_id;

@end

@interface TLMessageAction$messageActionChatAddUser : TLMessageAction

@property (retain, nonatomic) NSArray *users;

@end

@interface TLMessageAction$messageActionChatAddUserLegacy : TLMessageAction

@property (assign, nonatomic) int64_t user_id;

@end

@interface TLMessageAction$messageActionPinMessage : TLMessageAction
@end

@interface TLMessageAction$messageActionHistoryClear : TLMessageAction
@end

@interface TLMessageAction$messageActionGameScore : TLMessageAction
@property (assign, nonatomic) int64_t game_id;
@property (assign, nonatomic) int32_t score;
@end

@interface TLMessageAction$messageActionPaymentSent : TLMessageAction

@property (retain, nonatomic) NSString *currency;
@property (assign, nonatomic) int64_t total_amount;

@end

@interface TLMessageAction$messageActionScreenshotTaken : TLMessageAction
@end

@interface TLMessageAction$messageActionCustomAction : TLMessageAction
@property (retain, nonatomic) NSString *message;
@end

@interface TLMessageAction$messageActionBotAllowed : TLMessageAction

@property (retain, nonatomic) NSString *domain;

@end

@interface TLMessageAction$messageActionSecureValuesSent : TLMessageAction
@property (retain, nonatomic) NSArray *types;
@end

@interface TLMessageAction$messageActionChatJoinedByRequest : TLMessageAction
@end

@interface TLMessageAction$messageActionPaidMessagesRefunded : TLMessageAction
@property (assign, nonatomic) int32_t count;
@property (assign, nonatomic) int64_t stars;
@end

@interface TLMessageAction$messageActionPaidMessagesPrice : TLMessageAction
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t stars;
@end

@interface TLMessageAction$messageActionNoPaidMessagesTokenUsed : TLMessageAction
@end

@interface TLMessageAction$messageActionGroupCall : TLMessageAction
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) int32_t duration;
@end

@interface TLMessageAction$messageActionInviteToGroupCall : TLMessageAction
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLMessageAction$messageActionGroupCallScheduled : TLMessageAction
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) int32_t schedule_date;
@end

@interface TLMessageAction$messageActionPollAnswerChange : TLMessageAction
@property (retain, nonatomic) NSString *text;
@property (assign, nonatomic) bool removed;
@end

@interface TLMessageAction$messageActionSuggestProfilePhoto : TLMessageAction
@property (retain, nonatomic) TLPhoto *photo;
@end

@interface TLMessageAction$messageActionNoForwardsChange : TLMessageAction
@property (assign, nonatomic) bool request;
@property (assign, nonatomic) bool expired;
@property (assign, nonatomic) bool previousValue;
@property (assign, nonatomic) bool updatedValue;
@end

#endif
