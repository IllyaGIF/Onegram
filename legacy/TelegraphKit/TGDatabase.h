/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <Foundation/Foundation.h>

#import "../../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGContactBinding.h"
#import "TGPhonebookContact.h"

#import "TGFeed.h"

#import "TGFutureAction.h"
#import "TGChangeNotificationSettingsFutureAction.h"
#import "TGClearNotificationsFutureAction.h"
#import "TGChangePrivacySettingsFutureAction.h"
#import "TGChangePeerBlockStatusFutureAction.h"
#import "TGUploadAvatarFutureAction.h"
#import "TGDeleteProfilePhotoFutureAction.h"
#import "TGRemoveContactFutureAction.h"
#import "TGExportContactFutureAction.h"
#import "TGSynchronizeEncryptedChatSettingsFutureAction.h"
#import "TGChangePasslockSettingsFutureAction.h"
#import "TGAcceptEncryptionFutureAction.h"
#import "TGEncryptedChatServiceAction.h"
#import "TGUpdatePeerLayerFutureAction.h"

#import "TGStoredSecretAction.h"

#import "TGAccountSettings.h"

#import "TGSharedMediaCacheSignals.h"

#import "TGQueuedDeleteChannelMessages.h"
#import "TGQueuedReadChannelMessages.h"
#import "TGQueuedLeaveChannel.h"
#import "TGQueuedPeerPoll.h"

#import "TGCachedConversationData.h"
#import "TGCachedUserData.h"
#import "TGCachedPeerSettings.h"

#import "TGConversationScrollState.h"
#import "TGInstantPageScrollState.h"
#import "TGCachedStickerPack.h"

#import "TGPeerRatingUpdates.h"

#import "TGPeerReadState.h"
#import "TGDatabaseUpdateMessage.h"
#import "TGDatabaseReadMessagesByDate.h"
#import "TGUnseenPeerMentionsState.h"

#import "TGLiveLocationSession.h"

@class TGCdnData;

@class TGMessageEditingContext;
@class TGRemoteRecentPeerCategories;
@class TGSynchronizePinnedConversationsAction;
@class TGSynchronizeFeededChannelsAction;

@class TGPassportLanguageMap;

#define DEBUG_DATABASE_INVOKATIONS

typedef struct {
    int pts;
    int date;
    int seq;
    int unreadCount;
    int qts;
} TGDatabaseState;

#ifdef __cplusplus
#include <map>
#include <vector>
#include <tr1/memory>
#include <set>
#endif

typedef enum {
    TGDatabaseMessageFlagDeliveryState = 2,
    TGDatabaseMessageFlagMid = 3,
    TGDatabaseMessageFlagDate = 4,
    TGDatabaseMessageFlagPts = 5
} TGDatabaseMessageFlag;

typedef struct
{
    TGDatabaseMessageFlag flag;
    int value;
} TGDatabaseMessageFlagValue;

typedef enum {
    TGDatabaseActionEmpty = 0,
    TGDatabaseActionReadConversation = 1,
    TGDatabaseActionDeleteMessage = 2,
    TGDatabaseActionDeleteConversation = 3,
    TGDatabaseActionClearConversation = 4,
    TGDatabaseActionDeleteSecretMessage = 5,
    TGDatabaseActionClearSecretConversation = 6,
    TGDatabaseActionReadMessageContents = 7,
    TGDatabaseActionScreenshotMessage = 8
} TGDatabaseActionType;

typedef struct
{
    TGDatabaseActionType type;
    int64_t subject;
    int64_t arg0;
    int arg1;
} TGDatabaseAction;

typedef struct
{
    bool photoNotificationsEnabled;
    bool messagesMuted;
} TGPeerCustomSettings;

typedef enum {
    TGSecretMessageFlagViewed = 1,
    TGSecretMessageFlagScreenshot = 2
} TGSecretMessageFlags;

typedef enum {
    TGMediaTypeRemoteImage = 0,
    TGMediaTypeRemoteVideo = 1,
    TGMediaTypeRemoteAudio = 2,
    TGMediaTypeRemoteDocument = 3
} TGMediaType;

@class TGDatabase;

typedef void (^TGDatabasePasswordCheckResultBlock)(bool);
typedef void (^TGDatabaseUpgradeCompletedBlock)();

#ifdef __cplusplus
extern "C" {
#endif
TGDatabase *TGDatabaseInstance();
#ifdef __cplusplus
}
#endif

typedef enum {
    TGChannelHistoryRequestAround = 1 | 2,
    TGChannelHistoryRequestEarlier = 1,
    TGChannelHistoryRequestLater = 2
} TGChannelHistoryRequestMode;

typedef void (^TGDatabaseMessageCleanupBlock)(TGMediaAttachment *attachment);
typedef void (^TGDatabaseCleanupEverythingBlock)();

@interface TGDatabase : NSObject

+ (void)setDatabaseName:(NSString *)name;
+ (void)setPasswordRequiredBlock:(TGDatabasePasswordCheckResultBlock (^)(void (^)(NSString *), bool))passwordRequiredBlock;
+ (void)setUpgradingBlock:(TGDatabaseUpgradeCompletedBlock (^)())upgradingBlock;
+ (void)setLiveMessagesDispatchPath:(NSString *)path;
+ (void)setLiveUnreadCountDispatchPath:(NSString *)path;

+ (TGDatabase *)instance;
+ (void)closeInstanceForAccountSwitch;
+ (void)openInstanceAfterAccountSwitch;

- (dispatch_queue_t)databaseQueue;

- (SSignal *)appliedPts;

@property (nonatomic, copy) TGDatabaseMessageCleanupBlock messageCleanupBlock;
@property (nonatomic, copy) TGDatabaseCleanupEverythingBlock cleanupEverythingBlock;

@property (nonatomic) NSTimeInterval timeDifferenceFromUTC;

#ifdef DEBUG_DATABASE_INVOKATIONS
- (void)dispatchOnDatabaseThreadDebug:(const char *)file line:(int)line block:(dispatch_block_t)block synchronous:(bool)synchronous;
#else
- (void)dispatchOnDatabaseThread:(dispatch_block_t)block synchronous:(bool)synchronous;
#endif
- (void)dispatchOnIndexThread:(dispatch_block_t)block synchronous:(bool)synchronous;
- (void)beginStorageBatch;
- (void)endStorageBatch;
- (void)performStorageBatch:(dispatch_block_t)block;

- (void)closeDatabase;
- (void)dropDatabase;
- (void)dropDatabase:(bool)fullDrop;

- (void)markAllPendingMessagesAsFailed;
- (bool)truncateWriteAheadLogWithin:(NSTimeInterval)timeout whilePerforming:(dispatch_block_t)block;
- (void)checkpointWriteAheadLogWhenIdle;
- (void)releaseMemory;

- (void)applyPts:(int)pts date:(int)date seq:(int)seq qts:(int)qts unreadCount:(int)unreadCount;
- (void)setUnreadCount:(int)unreadCount;
- (TGDatabaseState)databaseState;
- (bool)startupSynchronizationQueueKnownEmpty;

- (int)cachedUnreadCount;
- (int)unreadCountForConversation:(int64_t)conversationId;

- (int)unreadChatsCount;
- (int)unreadChannelsCount;
- (int)unreadCountIncludingMutedChats:(bool)includingMutedChats includingChannels:(bool)includingChannels countingMessages:(bool)countingMessages;
- (SSignal *)unreadDialogsCountSignal;
- (int)unreadMarksCount;

- (void)setUnreadChatsCount:(int32_t)unreadChatsCount notify:(bool)notify;
- (void)setUnreadChannelsCount:(int32_t)unreadChannelsCount notify:(bool)notify;
- (void)setUnreadMarksCount:(int32_t)unreadMarksCount notify:(bool)notify;

- (void)updateUnreadChannelsCount:(int)delta;

- (void)loadUnreadConversationListFromDate:(int)date limit:(int)limit completion:(void (^)(NSArray *result))completion;

- (void)setCustomProperty:(NSString *)key value:(NSData *)value;
- (void)customProperty:(NSString *)key completion:(void (^)(NSData *value))completion;
- (SSignal *)customPropertySignal:(NSString *)key;
- (NSData *)customProperty:(NSString *)key;

- (void)setContactListPreloaded:(bool)contactListPreloaded;
- (NSArray *)loadContactUsers;
#ifdef __cplusplus
- (void)loadRemoteContactUids:(std::vector<int64_t> &)contactUids;
- (void)loadRemoteContactUidsContactIds:(std::map<int, int64_t> &)contactUidsAndIds;
#endif
- (bool)haveRemoteContactUids;
- (bool)uidIsRemoteContact:(int64_t)uid;

- (void)replacePhonebookContacts:(NSArray *)phonebookContacts;
- (void)replacePhonebookContact:(int)nativeId phonebookContact:(TGPhonebookContact *)phonebookContact generateContactBindings:(bool)generateContactBindings;
- (TGPhonebookContact *)phonebookContactByNativeId:(int)nativeId;
- (TGPhonebookContact *)phonebookContactByPhoneId:(int)phoneId;
- (int)phonebookContactNativeIdByPhoneId:(int)phoneId;
- (NSArray *)loadPhonebookContacts:(bool)force;

- (void)replaceRemoteContactUids:(NSArray *)uids;
- (void)addRemoteContactUids:(NSArray *)uids;
- (void)deleteRemoteContactUids:(NSArray *)uids;

- (TGContactBinding *)contactBindingWithId:(int)contactId;
- (NSArray *)contactBindings;
- (void)addContactBindings:(NSArray *)contactBindings;
- (void)deleteContactBinding:(int)phoneId;
- (void)replaceContactBindings:(NSArray *)contactBindings;

- (void)storeConversationList:(NSArray *)conversations replace:(bool)replace;
- (void)saveConversations:(NSArray *)conversations clearingFolderFirst:(bool)clearingFolderFirst folderId:(int32_t)folderId;
- (void)loadDialogListSynchronizationPeerIdsForFolder:(int32_t)folderId completion:(void (^)(NSSet *peerIds))completion;
- (NSSet *)reconcileDialogListForFolder:(int32_t)folderId initialPeerIds:(NSSet *)initialPeerIds receivedPeerIds:(NSSet *)receivedPeerIds beforeDate:(int32_t)beforeDate;
- (void)setConversationsArchiveState:(NSDictionary *)archivedByPeerId;

- (void)loadConversationListFromDate:(int)date limit:(int)limit excludeConversationIds:(NSArray *)excludeConversationIds completion:(void (^)(NSArray *result, bool loadedAllRegular))completion;
- (void)loadConversationsBeforeDate:(int)date limit:(int)limit excludingPeerIds:(NSArray *)excludingPeerIds folderId:(int32_t)folderId completion:(void (^)(NSArray *result, bool loadedAllRegular))completion;
- (void)loadConversationListFromDate:(int)date limit:(int)limit excludeConversationIds:(NSArray *)excludeConversationIds folderId:(int32_t)folderId background:(bool)background completion:(void (^)(NSArray *result, bool loadedAllRegular))completion;
- (int)loadConversationListRemoteOffsetDate;
- (void)loadUnreadBroadcastChannels:(void (^)(NSArray *channels))completion;
- (NSInteger)secretUnreadCount;
- (TGConversation *)loadConversationWithId:(int64_t)conversationId;
- (TGConversation *)loadConversationWithIdCached:(int64_t)conversationId;
- (BOOL)containsConversationWithId:(int64_t)conversationId;

- (void)buildTransliterationCache;
- (void)searchDialogs:(NSString *)query ignoreUid:(int64_t)ignoreUid partial:(bool)partial completion:(void (^)(NSDictionary *, bool))completion isCancelled:(bool (^)())isCancelled;
- (dispatch_block_t)searchContacts:(NSString *)query ignoreUid:(int64_t)ignoreUid searchPhonebook:(bool)searchPhonebook completion:(void (^)(NSDictionary *))completion;
- (NSArray *)searchPhonebookContacts:(NSString *)query contacts:(NSArray *)contacts;

- (dispatch_block_t)searchMessages:(NSString *)query peerId:(int64_t)peerId completion:(void (^)(NSArray *, NSSet *))completion;

- (void)setLocalUserId:(int64_t)localUserId;
- (void)setLocalUserStatusPrivacyRules:(TGNotificationPrivacyAccountSetting *)privacyRules changedLoadedUsers:(void (^)(NSArray *))changedLoadedUsers;
- (TGUser *)loadUser:(int64_t)uid;
- (TGUser *)loadCachedUser:(int64_t)uid;
- (NSDictionary *)loadUsersForUserIds:(NSArray *)userIds;
- (void)preloadUsersForUserIds:(NSArray *)userIds;
- (int)loadCachedPhoneIdByUid:(int64_t)uid;
- (void)storeUsers:(NSArray *)userList;
- (int)loadUsersOnlineCount:(NSArray *)uids alwaysOnlineUid:(int64_t)alwaysOnlineUid;
#ifdef __cplusplus
- (void)loadCachedUsersWithContactIds:(std::set<int> const &)contactIds resultMap:(std::map<int, TGUser *> &)resultMap;
- (std::tr1::shared_ptr<std::map<int64_t, TGUser *> >)loadUsers:(std::vector<int64_t> const &)uidList;
- (void)storeUsersPresences:(std::map<int64_t, TGUserPresence> *)presenceMap;
#endif

- (int)loadUserLink:(int64_t)uid outdated:(bool *)outdated;
- (void)storeUserLink:(int64_t)uid link:(int)link;
- (void)upgradeUserLinks;
- (void)clearCachedUserLinks;

- (TGMessage *)loadMessageWithMid:(int)mid peerId:(int64_t)peerId;
- (void)loadEarliestActivityDateForUserId:(int64_t)userId completion:(void (^)(int32_t date))completion;
- (id)beginMessageLookupScopeWithKeys:(NSArray *)keys;
- (void)endMessageLookupScope:(id)scope;
- (TGMessage *)loadMediaMessageWithMid:(int)mid;
- (void)loadUnreadMessagesHeadFromConversation:(int64_t)conversationId limit:(int)limit completion:(void (^)(NSArray *messages, bool isAtBottom))completion;
- (void)loadMessagesFromConversation:(int64_t)conversationId maxMid:(int)maxMid maxDate:(int)maxDate maxLocalMid:(int)maxLocalMid atMessageId:(int)atMessageId limit:(int)limit extraUnread:(bool)extraUnread completion:(void (^)(NSArray *messages, bool historyExistsBelow))completion;
- (NSArray *)messagesWithDateInConversation:(int64_t)peerId date:(int32_t)date;
- (void)loadLocationMessagesFromConversation:(int64_t)conversationId minDate:(int)minDate limit:(int)limit completion:(void (^)(NSArray *messages))completion;
- (void)loadMessagesFromConversationDownwards:(int64_t)conversationId minMid:(int)argMinMid minLocalMid:(int)argMinLocalMid minDate:(int)argMinDate limit:(int)argLimit completion:(void (^)(NSArray *messages))completion;


- (void)replaceContentPropertiesInMessageWithId:(int32_t)messageId contentProperties:(NSDictionary *)contentProperties;
- (NSArray *)generateLocalMids:(int)count;

#ifdef __cplusplus
#endif


- (void)updateMessageViews:(int64_t)peerId messageIdToViews:(NSDictionary *)messageIdToViews;
- (void)updateMessageRangesPts:(int64_t)peerId messageRanges:(NSArray *)messageRanges pts:(int32_t)pts;

- (void)setTempIdForMessageId:(int)messageId peerId:(int64_t)peerId tempId:(int64_t)tempId;
- (void)removeTempIds:(NSArray *)tempIds;

#ifdef __cplusplus
- (void)messageIdsForTempIds:(NSArray *)tempIds mapping:(std::map<int64_t, int> *)mapping;
- (void)resolveAndStoreTempMessageIdUpdates:(std::vector<std::pair<int64_t, int> > const &)updates mapping:(std::map<int64_t, int> *)mapping;
- (void)tempIdsForLocalMessages:(void (^)(std::vector<std::pair<int64_t, int> >))completion;
#endif

- (int32_t)messageIdForRandomId:(int64_t)randomId;
- (int64_t)randomIdForMessageId:(int32_t)messageId;
#ifdef __cplusplus
- (void)messageIdsForRandomIds:(NSArray *)randomIds mapping:(std::map<int64_t, int32_t> *)mapping;
- (void)randomIdsForMessageIds:(NSArray *)messageIds mapping:(std::map<int32_t, int64_t> *)mapping;
#endif
- (NSArray *)messageIdsInConversation:(int64_t)conversationId;

- (void)loadConversationState:(int64_t)conversationId forwardMessageDescs:(__autoreleasing NSArray **)forwardMessageDescs messageEditingContext:(__autoreleasing TGMessageEditingContext **)messageEditingContext scrollState:(__autoreleasing TGConversationScrollState **)scrollState;
- (void)storeConversationState:(int64_t)conversationId messageEditingContext:(TGMessageEditingContext *)messageEditingContext forwardMessageDescs:(NSArray *)forwardMessageDescs scrollState:(TGConversationScrollState *)scrollState;
- (void)storeConversationParticipantData:(int64_t)conversationId participantData:(TGConversationParticipantsData *)participantData;


- (void)loadMediaPositionInConversation:(int64_t)conversationId messageId:(int)messageId completion:(void (^)(int position, int count))completion;
- (NSArray *)loadMediaInConversation:(int64_t)conversationId atMessageId:(int)atMessageId limitBefore:(int)limitBefore limitAfter:(int)limitAfter count:(int *)count omittedNewerCount:(int *)omittedNewerCount important:(bool)important;
- (NSArray *)loadMediaInConversation:(int64_t)conversationId maxMid:(int)maxMid maxLocalMid:(int)maxLocalMid maxDate:(int)maxDate limit:(int)limit count:(int *)count important:(bool)important;
- (void)addMediaToConversation:(int64_t)conversationId messages:(NSArray *)messages completion:(void (^)(int count))completion;
- (void)loadLastRemoteMediaMessageIdInConversation:(int64_t)conversationId completion:(void (^)(int32_t messageId))completion;
- (int32_t)mediaCountInConversation:(int64_t)conversationId;

- (void)storeQueuedActions:(NSArray *)actions;
- (void)confirmQueuedActions:(NSArray *)actions requireFullMatch:(bool)requireFullMatch;
- (void)loadQueuedActions:(NSArray *)actionTypes completion:(void (^)(NSMutableDictionary *actionSetsByType))completion;

- (void)storeFutureActions:(NSArray *)actions;
- (void)removeFutureAction:(int64_t)uniqueId type:(int)type randomId:(int)randomId;
- (void)removeFutureActionsWithType:(int)type uniqueIds:(NSArray *)uniqueIds;
- (NSArray *)loadOneFutureAction;
- (NSArray *)loadFutureActionsWithType:(int)type;
- (TGFutureAction *)loadFutureAction:(int64_t)uniqueId type:(int)type;

- (int)loadPeerMinMid:(int64_t)peerId;
- (int)loadPeerMinMediaMid:(int64_t)peerId;
- (void)loadPeerNotificationSettings:(int64_t)peerId soundId:(NSNumber **)soundId muteUntil:(NSNumber **)muteUntil previewText:(NSNumber **)previewText messagesMuted:(NSNumber **)messagesMuted notFound:(bool *)notFound;
- (BOOL)isPeerMuted:(int64_t)peerId;
- (void)loadPeerMuteDates:(void (^)(NSDictionary *muteDates))completion;
- (void)loadPeerSnapshotForUserId:(int64_t)userId completion:(void (^)(NSDictionary *snapshot))completion;
- (BOOL)isPeerMuted:(int64_t)peerId forceUpdate:(bool)forceUpdate;
- (void)preloadPeerMuteStates:(NSArray *)peerIds;
- (void)preloadDialogListDependencies:(NSArray *)items selfUserId:(int64_t)selfUserId;
- (void)loadDialogListConversationsWithPeerIds:(NSArray *)peerIds selfUserId:(int64_t)selfUserId completion:(void (^)(NSArray *conversations))completion;
- (void)preloadConversationCustomProperties:(NSArray *)peerIds;
- (void)preloadConversationStates:(NSArray *)conversationIds;

- (void)loadPeerNotificationExceptions:(void (^)(NSArray *privateExceptions, NSArray *groupExceptions))completion;

#ifdef __cplusplus
- (std::set<int64_t>)filterPeerPhotoNotificationsEnabled:(std::vector<int64_t> const &)uidList;
#endif

- (int)minAutosaveMessageIdForConversation:(int64_t)conversationId;
- (void)storePeerMinMid:(int64_t)peerId minMid:(int)minMid;
- (void)storePeerMinMediaMid:(int64_t)peerId minMediaMid:(int)minMediaMid;

- (void)storePeerNotificationSettings:(int64_t)peerId soundId:(NSNumber *)soundId muteUntil:(NSNumber *)muteUntil previewText:(NSNumber *)previewText messagesMuted:(NSNumber *)messagesMuted writeToActionQueue:(bool)writeToActionQueue completion:(void (^)(bool))completion;

- (void)setConversationCustomProperty:(int64_t)conversationId name:(int)name value:(NSData *)value;
- (void)conversationCustomProperty:(int64_t)conversationId name:(int)name completion:(void (^)(NSData *value))completion;
- (NSData *)conversationCustomPropertySync:(int64_t)conversationId name:(int)name;
- (void)clearPeerNotificationSettings:(bool)writeToActionQueue;
- (void)addConversationHistoryHole:(int64_t)peerId minMessageId:(int32_t)minMessageId maxMessageId:(int32_t)maxMessageId;
- (void)addConversationHistoryHoleToLoadedLaterMessages:(int64_t)peerId maxMessageId:(int32_t)maxMessageId;
- (void)addConversationHistoryHoleToLoadedEarlierMessages:(int64_t)peerId minMessageId:(int32_t)minMessageId;
- (void)fillConversationHistoryHole:(int64_t)peerId indexSet:(NSIndexSet *)indexSet;
- (bool)conversationContainsHole:(int64_t)peerId minMessageId:(int32_t)minMessageId maxMessageId:(int32_t)maxMessageId;
- (NSArray *)excludeMessagesWithHolesFromArray:(NSArray *)messages peerId:(int64_t)peerId aroundMessageId:(int32_t)aroundMessageId;

- (void)setAssetIsStored:(NSString *)url;
- (void)checkIfAssetIsStored:(NSString *)url completion:(void (^)(bool stored))completion;

- (void)setPeerIsBlocked:(int64_t)peerId blocked:(bool)blocked writeToActionQueue:(bool)writeToActionQueue;
- (void)loadPeerIsBlocked:(int64_t)peerId completion:(void (^)(bool blocked))completion;
- (void)replaceBlockedList:(NSArray *)blockedPeers;
- (void)loadBlockedList:(void (^)(NSArray *blockedList))completion;
- (int)loadBlockedDate:(int64_t)peerId;

- (void)storePeerProfilePhotos:(int64_t)peerId photosArray:(NSArray *)photosArray append:(bool)append;
- (NSArray *)addPeerProfilePhotos:(int64_t)peerId photosArray:(NSArray *)photosArray;
- (void)loadPeerProfilePhotos:(int64_t)peerId completion:(void (^)(NSArray *photosArray))completion;
- (void)deletePeerProfilePhotos:(int64_t)peerId imageIds:(NSArray *)imageIds;
- (void)clearPeerProfilePhotos;
- (void)clearPeerProfilePhotos:(int64_t)peerId;

- (void)updateLatestMessageId:(int)mid applied:(bool)applied completion:(void (^)(int greaterMidForSynchronization))completion;
- (void)updateLatestQts:(int32_t)qts applied:(bool)applied completion:(void (^)(int greaterQtsForSynchronization))completion;
- (void)checkIfLatestMessageIdIsNotApplied:(void (^)(int midForSinchronization))completion;
- (void)checkIfLatestQtsIsNotApplied:(void (^)(int qtsForSinchronization))completion;

- (TGMediaAttachment *)loadServerAssetData:(NSString *)key;
- (void)storeServerAssetData:(NSString *)key attachment:(TGMediaAttachment *)attachment;
- (void)removeServerAssetData:(NSString *)key;
- (void)clearServerAssetData;

- (int64_t)peerIdForEncryptedConversationId:(int64_t)encryptedConversationId;
- (int64_t)peerIdForEncryptedConversationId:(int64_t)encryptedConversationId createIfNecessary:(bool)createIfNecessary;
- (int64_t)encryptedConversationIdForPeerId:(int64_t)peerId;
- (int64_t)encryptedConversationAccessHash:(int64_t)conversationId;
- (NSData *)encryptionKeyForConversationId:(int64_t)conversationId requestedKeyFingerprint:(int64_t)requestedKeyFingerprint outKeyFingerprint:(int64_t *)outKeyFingerprint;
- (NSData *)encryptionKeySignatureForConversationId:(int64_t)conversationId additionalSignature:(__autoreleasing NSData **)additionalSignature;
- (int32_t)currentEncryptionKeyUseCount:(int64_t)peerId;
- (void)storeEncryptionKeyForConversationId:(int64_t)conversationId key:(NSData *)key keyFingerprint:(int64_t)keyFingerprint firstSeqOut:(int32_t)firstSeqOut;
- (void)discardEncryptionKeysForConversationId:(int64_t)conversationId beforeSeqOut:(int32_t)beforeSeqOut;
- (void)raiseSecretMessageFlagsByMessageId:(int32_t)messageId flagsToRise:(int)flagsToRise;
- (int64_t)encryptedParticipantIdForConversationId:(int64_t)conversationId;
- (bool)encryptedConversationIsCreator:(int64_t)conversationId;

- (int64_t)activeEncryptedPeerIdForUserId:(int64_t)userId;

- (void)setLastReportedToPeerLayer:(int64_t)peerId layer:(NSUInteger)layer;
- (NSUInteger)lastReportedToPeerLayer:(int64_t)peerId;
- (void)setPeerLayer:(int64_t)peerId layer:(NSUInteger)layer;
- (void)maybeCreateAdditionalEncryptedHashForPeer:(int64_t)peerId;
- (NSUInteger)peerLayer:(int64_t)peerId;
- (void)loadAllSercretChatPeerIds:(void (^)(NSArray *))completion;

- (SSignal *)channelShouldMuteMembers:(int64_t)peerId;
- (void)setChannelShouldMuteMembers:(int64_t)peerId value:(bool)value;

- (void)processAndScheduleSelfDestruct;
- (void)completeViewOnceMessage:(int32_t)mid;

#ifdef __cplusplus
- (void)filterExistingRandomIds:(std::set<int64_t> *)randomIds;
#endif

- (int)messageLifetimeForPeerId:(int64_t)peerId;
- (void)setMessageLifetimeForPeerId:(int64_t)peerId encryptedConversationId:(int64_t)encryptedConversationId messageLifetime:(int)messageLifetime writeToActionQueue:(bool)writeToActionQueue;

- (void)initiateSelfDestructForMessageIds:(NSArray *)messageIds;
- (NSTimeInterval)messageCountdownLocalTime:(int32_t)mid enqueueIfNotQueued:(bool)enqueueIfNotQueued initiatedCountdown:(bool *)initiatedCountdown;
- (void)raiseSecretMessageFlagsByRandomId:(int64_t)randomId flagsToRise:(int)flagsToRise;
- (int)secretMessageFlags:(int32_t)messageId;

- (void)findAllMediaMessages:(void (^)(NSArray *))completion isCancelled:(bool (^)())isCancelled;

- (void)updateLastUseDateForMediaType:(int32_t)mediaType mediaId:(int64_t)mediaId messageId:(int32_t)messageId;
- (void)processAndScheduleMediaCleanup;

- (void)peersWithOutgoingAndIncomingActions:(void (^)(NSArray *, NSArray *))completion;
- (int32_t)peerNextSeqOut:(int64_t)peerId;
- (void)enqueuePeerOutgoingAction:(int64_t)peerId action:(id<PSCoding>)action useSeq:(bool)useSeq seqOut:(int32_t *)seqOut seqIn:(int32_t *)seqIn actionId:(int32_t *)actionId;
- (void)dequeuePeerOutgoingActions:(int64_t)peerId completion:(void (^)(NSArray *, NSArray *))completion;
- (void)enqueuePeerOutgoingResendActions:(int64_t)peerId fromSeq:(int32_t)fromSeq toSeq:(int32_t)toSeq completion:(void (^)(bool))completion;
- (void)deletePeerOutgoingActions:(int64_t)peerId actionIds:(NSArray *)actionIds;
- (void)enqueuePeerIncomingActions:(int64_t)peerId actions:(NSArray *)actions;
- (void)enqueuePeerIncomingEncryptedActions:(int64_t)peerId actions:(NSArray *)actions;
- (void)dequeuePeerIncomingActions:(int64_t)peerId completion:(void (^)(NSArray *, int32_t, NSArray *))completion;
- (void)deletePeerOutgoingResendActions:(int64_t)peerId actionIds:(NSArray *)actionIds;
- (void)confirmPeerSeqOut:(int64_t)peerId seqOut:(int32_t)seqOut;
- (void)applyPeerSeqOut:(int64_t)peerId seqOut:(int32_t)seqOut;
- (int32_t)currentPeerSentSeqOut:(int64_t)peerId;
- (void)applyPeerSeqIn:(int64_t)peerId seqIn:(int32_t)seqIn;
- (bool)currentPeerResendSeqIn:(int64_t)peerId seqIn:(int32_t *)seqIn;
- (void)setCurrentPeerResendSeqIn:(int64_t)peerId seqIn:(int32_t)seqIn;
- (void)deletePeerIncomingActions:(int64_t)peerId actionIds:(NSArray *)actionIds;
- (void)deletePeerIncomingEncryptedActions:(int64_t)peerId actionIds:(NSArray *)actionIds;

- (void)processAndScheduleMute;

- (void)cacheMediaForPeerId:(int64_t)peerId messages:(NSArray *)messages;
- (void)cachedMediaForPeerId:(int64_t)peerId itemType:(TGSharedMediaCacheItemType)itemType limit:(NSUInteger)limit important:(bool)important completion:(void (^)(NSArray *, bool))completion buildIndex:(bool)buildIndex isCancelled:(bool (^)())isCancelled;
- (void)setSharedMediaIndexDownloadedForPeerId:(int64_t)peerId itemType:(TGSharedMediaCacheItemType)itemType;
- (void)clearCachedMedia;

- (NSString *)currentPassword;
- (NSData *)extensionPasswordFingerprint;
- (void)setPassword:(NSString *)password isStrong:(bool)isStrong completion:(void (^)(NSError *))completion;
- (bool)isPasswordSet:(bool *)isStrong;
- (bool)verifyPassword:(NSString *)password;
- (void)verifyPassword:(NSString *)password completion:(void (^)(bool))completion;
- (NSError *)databaseError;
- (bool)isDatabaseAvailable;
- (void)retryOpeningDatabase;
- (void)setEncryptionEnabled:(bool)encryptionEnabled completion:(void (^)(NSError *))completion;
- (bool)isEncryptionEnabled;

- (TGBotInfo *)botInfoForUserId:(int64_t)userId;
- (void)storeBotInfo:(TGBotInfo *)botInfo forUserId:(int64_t)userId;
- (SSignal *)signalBotReplyMarkupForPeerId:(int64_t)peerId;
- (TGBotReplyMarkup *)botReplyMarkupForPeerId:(int64_t)peerId;
- (void)storeBotReplyMarkupActivated:(TGBotReplyMarkup *)botReplyMarkup forPeerId:(int64_t)peerId;
- (void)storeBotReplyMarkupManuallyHidden:(TGBotReplyMarkup *)botReplyMarkup forPeerId:(int64_t)peerId manuallyHidden:(bool)manuallyHidden;

- (NSArray *)backedUpDatabasePaths;

- (void)initializeChannel:(TGConversation *)conversation;
- (void)storeSynchronizedChannels:(NSArray *)channels;
- (void)storeSynchronizedChannels:(NSArray *)channels replace:(bool)replace folderId:(int32_t)folderId;
- (void)updateChannels:(NSArray *)channels;
- (void)updateChannels:(NSArray *)channels updateFeeds:(bool)updateFeeds;
- (void)updateDialogChannels:(NSArray *)channels;

- (void)updateChannelDisplayVariant:(int64_t)peerId displayVariant:(int32_t)displayVariant;

- (void)updateChannelPostAsChannel:(int64_t)peerId postAsChannel:(bool)postAsChannel;

- (void)updateChannelPinnedMessageId:(int64_t)peerId pinnedMessageId:(int32_t)pinnedMessageId hidden:(NSNumber *)hidden;
- (void)updateChannelAbout:(int64_t)peerId about:(NSString *)about;
- (void)updateChannelUsername:(int64_t)peerId username:(NSString *)username;
- (void)updateChannelReadState:(int64_t)peerId maxReadId:(int32_t)maxReadId unreadImportantCount:(int32_t)unreadImportantCount unreadUnimportantCount:(int32_t)unreadUnimportantCount unreadMentionsCount:(int32_t)unreadMentionsCount topMessageId:(int32_t)topMessageId;
- (void)updateChannelRead:(int64_t)peerId incomingReadState:(TGIncomingReadState *)incomingReadState;
- (void)channelMessages:(int64_t)peerId maxTransparentSortKey:(TGMessageTransparentSortKey)maxSortKey count:(NSUInteger)count important:(bool)important mode:(TGChannelHistoryRequestMode)mode completion:(void (^)(NSArray *messages, bool hasLater))completion;
- (void)channelMessageExists:(int64_t)peerId messageId:(int32_t)messageId completion:(void (^)(bool exists, TGMessageSortKey key))completion;
- (void)closestChannelMessageKey:(int64_t)peerId messageId:(int32_t)messageId completion:(void (^)(bool exists, TGMessageSortKey key))completion;
- (void)nextChannelIncomingMessageKey:(int64_t)peerId messageId:(int32_t)messageId completion:(void (^)(bool exists, TGMessageSortKey key))completion;
- (void)channelEarlierMessage:(int64_t)peerId messageId:(int32_t)messageId timestamp:(int32_t)timestamp important:(bool)important completion:(void (^)(bool exists, TGMessageSortKey key))completion;

- (void)addMessagesToChannel:(int64_t)peerId messages:(NSArray *)messages deleteMessages:(NSArray *)deleteMessages unimportantGroups:(NSArray *)unimportantGroups addedHoles:(NSArray *)addedHoles removedHoles:(NSArray *)removedHoles removedUnimportantHoles:(NSArray *)removedUnimportantHoles updatedMessageSortKeys:(NSArray *)updatedMessageSortKeys returnGroups:(bool)returnGroups keepUnreadCounters:(bool)keepUnreadCounters skipFeedUpdate:(bool)skipFeedUpdate changedMessages:(void (^)(NSArray *addedMessages, NSArray *removedMessages, NSDictionary *updatedMessages, NSArray *addedUnimportantHoles, NSArray *removedUnimportantHoles))changedMessages;

- (void)addTrailingHoleToChannelAndDispatch:(int64_t)peerId messages:(NSArray *)messages pts:(int32_t)pts importantUnreadCount:(int32_t)importantUnreadCount unimportantUnreadCount:(int32_t)unimportantUnreadCount unreadMentionsCount:(int32_t)unreadMentionsCount maxReadId:(int32_t)maxReadId topMessageId:(int32_t)topMessageId;
- (void)addMessagesToChannelAndDispatch:(int64_t)peerId messages:(NSArray *)messages deletedMessages:(NSArray *)deletedMessages holes:(NSArray *)holes pts:(int32_t)pts skipFeedUpdate:(bool)skipFeedUpdate;
- (SSignal *)deleteMessagesInChannel:(int64_t)peerId fromUserId:(int64_t)userId;
- (void)channelPts:(int64_t)peerId completion:(void (^)(int32_t pts))completion;
- (SSignal *)existingChannel:(int64_t)peerId;
- (bool)_channelExists:(int64_t)peerId;
- (NSDictionary *)loadChannels:(NSArray *)peerIds;
- (SSignal *)areChannelsSynchronized;
- (SSignal *)channelList;

- (TGFeed *)loadFeed:(int32_t)feedId;
- (NSArray *)feeds;
- (void)updateFeeds:(NSArray *)feeds replace:(bool)replace;
- (void)updateFeeds:(NSArray *)feeds replace:(bool)replace dispatch:(bool)dispatch remote:(bool)remote;

- (void)feedMessages:(int32_t)feedId maxTransparentSortKey:(TGMessageTransparentSortKey)maxSortKey count:(NSUInteger)count mode:(TGChannelHistoryRequestMode)mode completion:(void (^)(NSArray *messages, bool hasLater))completion;
- (void)feedMessageExists:(int32_t)feedId peerId:(int64_t)peerId messageId:(int32_t)messageId completion:(void (^)(bool exists, TGMessageSortKey key))completion;
- (void)closestFeedMessageKey:(int32_t)feedId peerId:(int64_t)peerId messageId:(int32_t)messageId completion:(void (^)(bool exists, TGMessageSortKey key))completion;
- (void)nextFeedMessageKey:(int32_t)feedId peerId:(int64_t)peerId messageId:(int32_t)messageId timestamp:(int32_t)timestamp completion:(void (^)(bool exists, TGMessageSortKey key, int64_t peerId))completion;
- (void)addMessagesToFeed:(int32_t)feedId messages:(NSArray *)messages deleteMessages:(NSArray *)deleteMessages addedHoles:(NSArray *)addedHoles removedHoles:(NSArray *)removedHoles keepUnreadCounters:(bool)keepUnreadCounters changedMessages:(void (^)(NSArray *addedMessages, NSArray *removedMessages, NSDictionary *updatedMessages))changedMessages;
- (void)updateFeedRead:(int32_t)feedId maxReadPosition:(TGFeedPosition *)maxReadPosition;

- (void)enqueueFeedMessagesPoll:(int32_t)feedId position:(TGFeedPosition *)position;
- (void)enqueueChannelPoll:(int64_t)peerId;
- (void)confirmPeerPoll:(TGQueuedPeerPoll *)peerPoll;
- (SSignal *)enqueuedChannelPolls;
- (SSignal *)enqueuedFeedMessagesPolls;

- (void)confirmFeedHistoryRead:(TGQueuedReadFeedMessages *)messages;
- (SSignal *)enqueuedReadFeedMessages;

- (void)_dropFeeds;

- (void)enqueueDeleteChannelMessages:(int64_t)peerId messageIds:(NSArray *)messageIds;
- (void)confirmChannelMessagesDeleted:(TGQueuedDeleteChannelMessages *)messages;
- (SSignal *)enqueuedDeleteChannelMessages;

- (void)confirmChannelHistoryRead:(TGQueuedReadChannelMessages *)messages;
- (SSignal *)enqueuedReadChannelMessages;

- (void)enqueueLeaveChannel:(int64_t)peerId;
- (void)confirmChannelLeaved:(TGQueuedLeaveChannel *)leaveChannel;
- (SSignal *)enqueuedLeaveChannels;

- (void)updateChannelCachedData:(int64_t)peerId block:(TGCachedConversationData *(^)(TGCachedConversationData *))block;
- (SSignal *)channelCachedData:(int64_t)peerId;
- (TGCachedConversationData *)_channelCachedDataSync:(int64_t)peerId;

- (void)updateCachedUserData:(int64_t)peerId block:(TGCachedUserData *(^)(TGCachedUserData *))block;
- (SSignal *)userCachedData:(int64_t)peerId;
- (TGCachedUserData *)_userCachedDataSync:(int64_t)peerId;

- (SSignal *)modify:(id (^)())block;
- (SSignal *)modifyDebug:(const char *)file line:(int)line block:(id (^)())block;
- (SSignal *)modifyChannel:(int64_t)peerId block:(id (^)(int32_t pts))block;

- (void)_dropChannels;

- (void)storeForumTopics:(NSArray *)topics topMessages:(NSArray *)topMessages peerId:(int64_t)peerId;
- (void)loadForumTopics:(int64_t)peerId completion:(void (^)(NSArray *topics, NSArray *topMessages))completion;
- (void)storeForumThreadMessages:(NSArray *)messages peerId:(int64_t)peerId threadId:(int32_t)threadId minMid:(int32_t)minMid maxMid:(int32_t)maxMid;
- (void)loadForumThreadMessages:(int64_t)peerId threadId:(int32_t)threadId limit:(NSUInteger)limit completion:(void (^)(NSArray *messages))completion;

- (void)clearSpotlightIndex:(void (^)())completion;
- (void)updateSpotlightIndex;

- (void)readDeactivatedConversations;

- (void)updateHistoryPtsForPeerId:(int64_t)peerId pts:(int32_t)pts;
- (SSignal *)channelHistoryPtsForPeerId:(int64_t)peerId;

- (SSignal *)evaluatedDiskCacheStats;
- (SSignal *)evaluatePeerCacheStats:(int64_t)peerId;

- (SSignal *)cachedPeerSettings:(int64_t)peerId;
- (void)updateCachedPeerSettings:(int64_t)peerId block:(TGCachedPeerSettings *(^)(TGCachedPeerSettings *))block;

- (SSignal *)shouldReportSpamForPeerId:(int64_t)peerId;
- (void)hideReportSpamForPeerId:(int64_t)peerId;
- (SSignal *)enqueuedDismissReportPeerSpamPeerIds;
- (void)commitDismissReportPeerSpam:(int64_t)peerId;

- (SSignal *)cachedRecentPeers;
- (NSArray *)_syncCachedRecentInlineBots:(CGFloat)rating;
- (void)replaceCachedRecentPeers:(TGRemoteRecentPeerCategories *)categories;
- (void)updatePeerRatings:(NSArray *)updates;
- (NSArray *)peerRatingUpdatesFromOutgoingMessageEvents:(NSDictionary *)outgoingMessageEvents;
- (void)resetPeerRating:(int64_t)peerId category:(TGPeerRatingCategory)category;

- (void)transactionAddMessages:(NSArray *)addMessages updateConversationDatas:(NSDictionary *)updateConversationDatas notifyAdded:(bool)notifyAdded;
- (NSArray *)remoteMessageIdsForPeerId:(int64_t)peerId sinceDate:(int32_t)minDate beforeDate:(int32_t)maxDate;
- (void)transactionRemoveMessages:(NSDictionary *)removeMessages updateConversationDatas:(NSDictionary *)updateConversationDatas;
- (void)removeLegacyContactRegisteredMessages;
- (void)transactionUpdateMessages:(NSArray *)updateMessages updateConversationDatas:(NSDictionary *)updateConversationDatas;
- (void)transactionRemoveMessagesInteractive:(NSDictionary *)removeMessagesInteractive keepDates:(bool)keepDates removeMessagesInteractiveForEveryone:(bool) removeMessagesInteractiveForEveryone updateConversationDatas:(NSDictionary *)updateConversationDatas;
- (void)transactionResetPeerReadStates:(NSDictionary *)resetPeerReadStates;
- (void)transactionResetPeerUnseenMentionsStates:(NSDictionary *)resetPeerUnseenMentionsStates;
- (void)transactionReadHistoryForPeerIds:(NSArray *)peerIds;
- (void)transactionApplyMaxOutgoingReadIds:(NSDictionary *)applyMaxOutgoingReadIds;
- (void)transactionClearConversationsWithPeerIds:(NSArray *)peerIds interactive:(bool)interactive;
- (void)transactionRemoveConversationsWithPeerIds:(NSArray *)peerIds;
- (void)transactionUpdatePinnedConversations:(NSArray *)pinnedConversations synchronizePinnedConversations:(bool)synchronizePinnedConversations forceReplacePinnedConversations:(bool)forceReplacePinnedConversations;
- (void)transactionReadMessageContentsInteractive:(NSDictionary *)readMessageContentsInteractive;
- (void)transactionUpdateFeededChannels:(NSDictionary *)feededChannels newlyJoinedFeedId:(int32_t)newlyJoinedFeedId synchronizeFeededChannels:(bool)synchronizeFeededChannels;
- (void)transactionCalculateUnreadChats;

- (void)flushDeferredBackgroundUpdates;

- (void)transactionAddMessages:(NSArray *)addMessages
           notifyAddedMessages:(bool)notifyAddedMessages
                removeMessages:(NSDictionary *)removeMessages
                updateMessages:(NSArray *)updateMessages
              updatePeerDrafts:(NSDictionary *)updatePeerDrafts
     removeMessagesInteractive:(NSDictionary *)removeMessagesInteractive
                     keepDates:(bool)keepDates
removeMessagesInteractiveForEveryone:(bool)removeMessagesInteractiveForEveryone
       updateConversationDatas:(NSDictionary *)updateConversationDatas
       applyIncomingReadStates:(NSDictionary *)applyIncomingReadStates
       applyMaxOutgoingReadIds:(NSDictionary *)applyMaxOutgoingReadIds
     applyMaxOutgoingReadDates:(NSDictionary *)applyMaxOutgoingReadDates
              applyUnreadMarks:(NSDictionary *)applyUnreadMarks
         readHistoryForPeerIds:(NSArray *)readHistoryForPeerIds
           resetPeerReadStates:(NSDictionary *)resetPeerReadStates
 resetPeerUnseenMentionsStates:(NSDictionary *)resetPeerUnseenMentionsStates
 clearConversationsWithPeerIds:(NSArray *)clearConversationsWithPeerIds
 clearConversationsInteractive:(bool)clearConversationsInteractive
removeConversationsWithPeerIds:(NSArray *)removeConversationsWithPeerIds
     updatePinnedConversations:(NSArray *)updatePinnedConversations
synchronizePinnedConversations:(bool)synchronizePinnedConversations
forceReplacePinnedConversations:(bool)forceReplacePinnedConversations
readMessageContentsInteractive:(NSDictionary *)readMessageContentsInteractive
          deleteEarlierHistory:(NSDictionary *)deleteEarlierHistory
          updateFeededChannels:(NSDictionary *)updateFeededChannels
             newlyJoinedFeedId:(NSNumber *)newlyJoinedFeedId
     synchronizeFeededChannels:(bool)synchronizeFeededChannels
          calculateUnreadChats:(bool)calculateUnreadChats;

- (SSignal *)conversationsForReadStateValidation;

- (void)_addedNewMessages:(NSArray *)messages;

- (TGDatabaseMessageDraft *)_peerDraft:(int64_t)peerId;
- (void)updatePeerDraftInteractive:(int64_t)peerId draft:(TGDatabaseMessageDraft *)draft;
- (SSignal *)clearAllDrafts;

- (SSignal *)verifySynchronizedDraft:(int64_t)peerId draft:(TGDatabaseMessageDraft *)draft;
- (SSignal *)synchronizePeerMessageDraftPeers;

- (TGSynchronizePinnedConversationsAction *)currentSynchronizePinnedConversationsAction;
- (void)_setCurrentSynchronizePinnedConversationsAction:(TGSynchronizePinnedConversationsAction *)action;
- (SSignal *)synchronizePinnedConversationsActionUpdated;
- (void)schedulePullPinnedConversations;
- (void)schedulePushPinnedConversations;

- (TGSynchronizeFeededChannelsAction *)currentSynchronizeFeededChannelsAction;
- (void)_setCurrentSynchronizeFeededChannelsAction:(TGSynchronizeFeededChannelsAction *)action;
- (SSignal *)synchronizeFeededChannelsActionUpdated;

- (void)commitSynchronizedPinnedConversationPeers:(NSArray *)peerIds;

- (TGWebPageMediaAttachment *)_webpageWithId:(int64_t)webPageId;
- (void)updateWebpages:(NSArray *)webpages;

- (void)cacheBotCallbackResponse:(NSData *)key response:(NSData *)response;
- (NSData *)_cachedBotCallbackResponse:(NSData *)data;

- (NSArray *)contactUsersMatchingPhone:(NSString *)phoneNumber;

- (NSDictionary *)_getPinnedConversationDates;
- (NSArray *)_getPinnedConversations;

- (TGInstantPageScrollState *)loadInstantPageScrollState:(int64_t)webPageId;
- (void)storeInstantPageScrollState:(int64_t)webPageId scrollState:(TGInstantPageScrollState *)scrollState;

- (void)switchToWal;

- (void)setSuggestedLocalizationCode:(NSString *)code;
- (SSignal *)suggestedLocalizationCode;

+ (NSArray *)searchUsersInArray:(NSArray *)users query:(NSString *)query;

- (NSDictionary *)loadPopularInvitees;
- (void)replacePopularInvitees:(NSArray *)invitees;

- (int32_t)_unseenPeerMentionsCount:(int64_t)peerId;
- (int32_t)_nextUnreadMentionMessageId:(int64_t)peerId loadRequiredAfterMessageId:(int32_t *)loadRequiredAfterMessageId;
- (NSArray *)_addUnreadMensionMessageIds:(int64_t)peerId messageIds:(NSArray *)messageIds replaceAfter:(int32_t)replaceAfter afterFinal:(bool)afterFinal;

- (id<SDisposable>)installReadMessagesAutomaticallyAction:(int64_t)peerId;

- (TGCachedStickerPack *)stickerPackForReference:(TGStickerPackIdReference *)reference;
- (void)storeStickerPack:(TGStickerPack *)stickerPack forReference:(TGStickerPackIdReference *)reference;

- (int64_t)groupStickerPackUnpinned:(int64_t)peerId;
- (void)storeGroupStickerPackUnpinned:(int64_t)packId forPeerId:(int64_t)peerId;

- (TGCachedStickers *)remoteStickersForEmoticon:(NSString *)emoticon;
- (void)storeRemoteStickers:(NSArray *)stickers forEmoticon:(NSString *)emoticon hash:(int32_t)hash;

- (NSArray *)loadLiveLocationSessions;
- (void)storeLiveLocationSession:(TGLiveLocationSession *)session;
- (void)removeLiveLocationSession:(TGLiveLocationSession *)session;

- (SSignal *)unpinnedLiveLocationForPeerId:(int64_t)peerId;
- (void)storeUnpinnedLiveLocation:(int32_t)messageId forPeerId:(int64_t)peerId;

- (void)scheduleFeededChannelsLoad;

- (SSignal *)passportLanguageMapSignal;
- (void)storePassportLanguageMap:(TGPassportLanguageMap *)map;

- (void)resetStartupTime:(NSTimeInterval)value;

@end

#ifdef DEBUG_DATABASE_INVOKATIONS
#define dispatchOnDatabaseThread dispatchOnDatabaseThreadDebug:__FILE__ line:__LINE__ block
#endif
