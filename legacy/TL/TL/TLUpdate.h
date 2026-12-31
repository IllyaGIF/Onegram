#ifndef OG_TL_TLUPDATE_DECLARED
#define OG_TL_TLUPDATE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatParticipants;
@class TLUserStatus;
@class TLPhoneCall;
@class TLPhoneConnection;
@class TLUserProfilePhoto;
@class TLEncryptedMessage;
@class TLEncryptedChat;
@class TLNotifyPeer;
@class TLPeerNotifySettings;
@class TLSendMessageAction;
@class TLPrivacyKey;
@class TLMessage;
@class OGTLPollValue;
@class OGTLPollResultsValue;
@class TLPeer;
@class TLDialogPeer;
@class TLContactLink;
@class TLWebPage;
@class TLMessageGroup;
@class TLmessages_StickerSet;
@class TLDraftMessage;
@class TLMessageMedia;
@class TLLangPackDifference;
@class TLLangPackLanguage;
@class TLFeedPosition;
@class TLGroupCall;
@class TLInputGroupCall;
@class TLDataJSON;
@class TLWalletState;

@interface TLUpdate : NSObject <TLObject>


@end

@interface TLUpdate$updateMessageID : TLUpdate
@property (assign, nonatomic) int32_t n_id;
@property (assign, nonatomic) int64_t random_id;
@end

@interface TLUpdate$updateRestoreMessages : TLUpdate

@property (retain, nonatomic) NSArray *messages;
@property (assign, nonatomic) int32_t pts;

@end

@interface TLUpdate$updateChatParticipants : TLUpdate
@property (retain, nonatomic) TLChatParticipants *participants;
@end

@interface TLUpdate$updateUserStatus : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLUserStatus *status;

@end

@interface TLUpdate$updateContactRegistered : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t date;

@end

@interface TLUpdate$updateContactLocated : TLUpdate

@property (retain, nonatomic) NSArray *contacts;

@end

@interface TLUpdate$updateActivation : TLUpdate

@property (assign, nonatomic) int64_t user_id;

@end

@interface TLUpdate$updatePhoneCallRequested : TLUpdate

@property (retain, nonatomic) TLPhoneCall *phone_call;

@end

@interface TLUpdate$updatePhoneCallConfirmed : TLUpdate

@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) NSData *a_or_b;
@property (retain, nonatomic) TLPhoneConnection *connection;

@end

@interface TLUpdate$updatePhoneCallDeclined : TLUpdate

@property (assign, nonatomic) int64_t n_id;

@end

@interface TLUpdate$updateUserPhoto : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) TLUserProfilePhoto *photo;
@property (assign, nonatomic) bool previous;

@end

@interface TLUpdate$updateNewEncryptedMessage : TLUpdate
@property (retain, nonatomic) TLEncryptedMessage *message;
@property (assign, nonatomic) int32_t qts;
@end

@interface TLUpdate$updateEncryptedChatTyping : TLUpdate
@property (assign, nonatomic) int32_t chat_id;
@end

@interface TLUpdate$updateEncryption : TLUpdate
@property (retain, nonatomic) TLEncryptedChat *chat;
@property (assign, nonatomic) int32_t date;
@end

@interface TLUpdate$updateEncryptedMessagesRead : TLUpdate
@property (assign, nonatomic) int32_t chat_id;
@property (assign, nonatomic) int32_t max_date;
@property (assign, nonatomic) int32_t date;
@end

@interface TLUpdate$updateChatParticipantDelete : TLUpdate

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t version;

@end

@interface TLUpdate$updateDcOptions : TLUpdate
@property (retain, nonatomic) NSArray *dc_options;
@end

@interface TLUpdate$updateUserBlocked : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) bool blocked;

@end

@interface TLUpdate$updateNotifySettings : TLUpdate
@property (retain, nonatomic) TLNotifyPeer *peer;
@property (retain, nonatomic) TLPeerNotifySettings *notify_settings;
@end

@interface TLUpdate$updateUserTyping : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLSendMessageAction *action;

@end

@interface TLUpdate$updateChatUserTyping : TLUpdate

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLSendMessageAction *action;

@end

@interface TLUpdate$updateUserName : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) NSString *first_name;
@property (retain, nonatomic) NSString *last_name;
@property (retain, nonatomic) NSString *username;

@end

@interface TLUpdate$updatePrivacy : TLUpdate
@property (retain, nonatomic) TLPrivacyKey *key;
@property (retain, nonatomic) NSArray *rules;
@end

@interface TLUpdate$updateUserPhone : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) NSString *phone;

@end

@interface TLUpdate$updateNewMessage : TLUpdate
@property (retain, nonatomic) TLMessage *message;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updateDeleteMessages : TLUpdate
@property (retain, nonatomic) NSArray *messages;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updateReadHistoryInbox : TLUpdate

@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t still_unread_count;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updateReadHistoryOutbox : TLUpdate
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updatePinnedMessagesModern : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) NSArray *messages;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updatePinnedChannelMessagesModern : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t channel_id;
@property (retain, nonatomic) NSArray *messages;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updateContactLink : TLUpdate

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLContactLink *my_link;
@property (retain, nonatomic) TLContactLink *foreign_link;

@end

@interface TLUpdate$updateReadMessagesContents : TLUpdate

@property (retain, nonatomic) NSArray *messages;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updateChatParticipantAdd : TLUpdate

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int64_t inviter_id;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t version;

@end

@interface TLUpdate$updateWebPage : TLUpdate
@property (retain, nonatomic) TLWebPage *webpage;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updateChannel : TLUpdate

@property (assign, nonatomic) int64_t channel_id;

@end

@interface TLUpdate$updateChannelGroup : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (retain, nonatomic) TLMessageGroup *group;

@end

@interface TLUpdate$updateNewChannelMessage : TLUpdate
@property (retain, nonatomic) TLMessage *message;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updateReadChannelInbox : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t still_unread_count;

@end

@interface TLUpdate$updateDeleteChannelMessages : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (retain, nonatomic) NSArray *messages;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updateChannelMessageViews : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int32_t n_id;
@property (assign, nonatomic) int32_t views;

@end

@interface TLUpdate$updateChatAdmins : TLUpdate

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) bool enabled;
@property (assign, nonatomic) int32_t version;

@end

@interface TLUpdate$updateChatParticipantAdmin : TLUpdate

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) bool is_admin;
@property (assign, nonatomic) int32_t version;

@end

@interface TLUpdate$updateNewStickerSet : TLUpdate
@property (retain, nonatomic) TLmessages_StickerSet *stickerset;
@end

@interface TLUpdate$updateStickerSets : TLUpdate


@end

@interface TLUpdate$updateSavedGifs : TLUpdate
@end

@interface TLUpdate$updateEditChannelMessage : TLUpdate
@property (retain, nonatomic) TLMessage *message;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updateChannelPinnedMessage : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int32_t n_id;

@end

@interface TLUpdate$updateChannelTooLongMeta : TLUpdate


@end

@interface TLUpdate$updateEditMessage : TLUpdate
@property (retain, nonatomic) TLMessage *message;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;
@end

@interface TLUpdate$updateReadChannelOutbox : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int32_t max_id;

@end

@interface TLUpdate$updateDraftMessage : TLUpdate

@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) TLDraftMessage *draft;

@end

@interface TLUpdate$updateReadFeaturedStickers : TLUpdate
@end

@interface TLUpdate$updateRecentStickers : TLUpdate
@end

@interface TLUpdate$updateConfig : TLUpdate
@end

@interface TLUpdate$updatePtsChanged : TLUpdate
@end

@interface TLUpdate$updateStickerSetsOrder : TLUpdate
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *order;
@end

@interface TLUpdate$updateChannelWebPage : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (retain, nonatomic) TLWebPage *webpage;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updateServiceNotificationMeta : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t inbox_date;
@property (retain, nonatomic) NSString *type;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) TLMessageMedia *media;
@property (retain, nonatomic) NSArray *entities;

@end

@interface TLUpdate$updatePhoneCall : TLUpdate
@property (retain, nonatomic) TLPhoneCall *phone_call;
@end

@interface TLUpdate$updatePhoneCallSignalingData : TLUpdate
@property (assign, nonatomic) int64_t phone_call_id;
@property (retain, nonatomic) NSData *data;
@end

@interface TLUpdate$updateDialogPinned : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t folder_id;
@property (retain, nonatomic) TLDialogPeer *peer;

@end

@interface TLUpdate$updatePinnedDialogsMeta : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t folder_id;
@property (retain, nonatomic) NSArray *order;

@end

@interface TLUpdate$updateLangPackTooLong : TLUpdate


@end

@interface TLUpdate$updateLangPack : TLUpdate
@property (retain, nonatomic) TLLangPackDifference *difference;
@end

@interface TLUpdate$updateLangPackLanguageSuggested : TLUpdate

@property (retain, nonatomic) TLLangPackLanguage *language;

@end

@interface TLUpdate$updateFavedStickers : TLUpdate
@end

@interface TLUpdate$updateChannelReadMessagesContents : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (retain, nonatomic) NSArray *messages;

@end

@interface TLUpdate$updateContactsReset : TLUpdate
@end

@interface TLUpdate$updateChannelAvailableMessages : TLUpdate

@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int32_t available_min_id;

@end

@interface TLUpdate$updateReadFeedMeta : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t feed_id;
@property (retain, nonatomic) TLFeedPosition *max_position;
@property (assign, nonatomic) int32_t unread_count;
@property (assign, nonatomic) int32_t unread_muted_count;

@end

@interface TLUpdate$updateDialogUnreadMark : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLDialogPeer *peer;

@end

@interface TLFolderPeerEntry : NSObject <TLObject>

@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t folder_id;

@end

@interface TLUpdate$updateFolderPeers : TLUpdate

@property (retain, nonatomic) NSArray *folder_peers;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_count;

@end

@interface TLUpdate$updateMessagePollModern : TLUpdate

@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (assign, nonatomic) int64_t poll_id;
@property (retain, nonatomic) OGTLPollValue *poll;
@property (retain, nonatomic) OGTLPollResultsValue *results;

@end

@interface TLUpdate$updateTranscribedAudio : TLUpdate

@property (assign, nonatomic) bool pending;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (assign, nonatomic) int64_t transcription_id;
@property (retain, nonatomic) NSString *text;

@end

@interface TLUpdate$updateWebViewResultSent : TLUpdate

@property (assign, nonatomic) int64_t query_id;

@end

@interface TLUpdate$updateMessageReactionsSummary : TLUpdate

@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) NSString *reactionSummary;
@property (retain, nonatomic) NSString *chosenReaction;

@end

@interface TLUpdate$updateNewAuthorization : TLUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t n_hash;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSString *device;
@property (retain, nonatomic) NSString *location;

@end

@interface TLUpdate$updateGroupCall : TLUpdate
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) TLGroupCall *call;
@end

@interface TLUpdate$updateGroupCallMessage : TLUpdate
@property (nonatomic, strong) TLInputGroupCall *call;
@property (nonatomic, strong) TLPeer *sender;
@property (nonatomic) int32_t messageId;
@property (nonatomic) int32_t date;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray *deletedIds;
@end

@interface TLUpdate$updateGroupCallParticipants : TLUpdate
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) NSArray *participants;
@property (assign, nonatomic) int32_t version;
@end

@interface TLUpdate$updateGroupCallConnection : TLUpdate
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLDataJSON *params;
@end

@interface TLUpdate$updatePendingJoinRequests : TLUpdate
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t requests_pending;
@property (retain, nonatomic) NSArray *recent_requesters;
@end

@interface TLUpdate$updateWalletState : TLUpdate
@property (retain, nonatomic) TLWalletState *state;
@end

#endif
