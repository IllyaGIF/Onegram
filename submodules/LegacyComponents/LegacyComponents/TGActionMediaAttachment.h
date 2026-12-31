

#import "TGMediaAttachment.h"

#define TGActionMediaAttachmentType 0x1167E28B

typedef enum {
    TGMessageActionNone = 0,
    TGMessageActionChatEditTitle = 1,
    TGMessageActionChatAddMember = 2,
    TGMessageActionChatDeleteMember = 3,
    TGMessageActionCreateChat = 4,
    TGMessageActionChatEditPhoto = 5,
    TGMessageActionContactRequest = 6,
    TGMessageActionAcceptContactRequest = 7,
    TGMessageActionContactRegistered = 8,
    TGMessageActionUserChangedPhoto = 9,
    TGMessageActionEncryptedChatRequest = 10,
    TGMessageActionEncryptedChatAccept = 11,
    TGMessageActionEncryptedChatDecline = 12,
    TGMessageActionEncryptedChatMessageLifetime = 13,
    TGMessageActionEncryptedChatScreenshot = 14,
    TGMessageActionEncryptedChatMessageScreenshot = 15,
    TGMessageActionCreateBroadcastList = 16,
    TGMessageActionJoinedByLink = 17,
    TGMessageActionChannelCreated = 18,
    TGMessageActionChannelCommentsStatusChanged = 19,
    TGMessageActionChannelInviter = 20,
    TGMessageActionGroupMigratedTo = 21,
    TGMessageActionGroupDeactivated = 22,
    TGMessageActionGroupActivated = 23,
    TGMessageActionChannelMigratedFrom = 24,
    TGMessageActionPinnedMessage = 25,
    TGMessageActionClearChat = 26,
    TGMessageActionGameScore = 27,
    TGMessageActionPhoneCall = 28,
    TGMessageActionPaymentSent = 29,
    TGMessageActionText = 30,
    TGMessageActionGroupCall = 31,
    TGMessageActionBotAllowed = 32,
    TGMessageActionSecureValuesSent = 33,
    TGMessageActionCommunityChanged = 34,
    TGMessageActionStarGift = 35,
    TGMessageActionStarGiftUnique = 36,
    TGMessageActionStarGiftPurchaseOffer = 37,
    TGMessageActionStarGiftPurchaseOfferDeclined = 38,
    TGMessageActionPaidMessagesRefunded = 39,
    TGMessageActionPaidMessagesPrice = 40,
    TGMessageActionNoPaidMessagesTokenUsed = 41,
    TGMessageActionInviteToGroupCall = 42,
    TGMessageActionGroupCallScheduled = 43,
    TGMessageActionPollAnswerAdded = 44,
    TGMessageActionPollAnswerRemoved = 45,
    TGMessageActionCopyProtectionToggle = 46,
    TGMessageActionCopyProtectionRequest = 47,
    TGMessageActionSuggestedPhoto = 48,
    TGMessageActionTodoCompletions = 49,
    TGMessageActionTodoTasksAppended = 50,
    TGMessageActionGiveawayLaunched = 51,
    TGMessageActionGiveawayFinished = 52,
    TGMessageActionChatThemeChanged = 53,
    TGMessageActionChatWallpaperChanged = 54,
    TGMessageActionSuggestedPostApproval = 55,
    TGMessageActionSuggestedPostSuccess = 56,
    TGMessageActionSuggestedPostRefund = 57,
    TGMessageActionCustom = 1000
} TGMessageAction;

#ifdef __cplusplus
extern "C" {
#endif

bool TGMessageActionIsStructured(TGMessageAction actionType);

#ifdef __cplusplus
}
#endif

@interface TGActionMediaAttachment : TGMediaAttachment <TGMediaAttachmentParser>

@property (nonatomic) TGMessageAction actionType;
@property (nonatomic, strong) NSDictionary *actionData;

@end
