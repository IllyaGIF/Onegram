#import "TGSendAsSignals.h"
#import "TGOnegramSettings.h"
#import "TGOnegramPressedButtons.h"
#import "TGOnegramPhotoEncoder.h"
#import "TGOnegramGhostPolicy.h"
#import "TGOnegramGhostReceipts.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGOnegramLinkCleaner.h"
#import "../OnegramRuntime/OGRuntime.h"
#import "../OnegramPlatform/OGPlatformMedia.h"

#import "TGCommon.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"
#import "TGSharedPtrWrapper.h"

#import "TGAppDelegate.h"
#import "TGDownloadManager.h"
#import "TGOnegramDownloads.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGInstantPageMedia.h"
#import "TGItemCollectionGalleryModel.h"
#import "TGItemCollectionGalleryVideoItemView.h"
#import "TGLegacyComponentsContext.h"
#import "TGMusicPlayerItem.h"
#import "TGMusicPlayer.h"
#import "TGGenericPeerPlaylistSignals.h"
#import "TGApplicationPackageMenu.h"
#import "TGDocumentController.h"
#import "TGSharedFileSignals.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryController.h"
#import "TGTelegramNetworking.h"
#import "../legacy/TL/TLMetaRpc.h"
#import "TLInputPeer.h"

#import "TGInterfaceManager.h"
#import "TGDialogListController.h"
#import "TGCustomAlertView.h"
#import "TGPinnedMessagesManager.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"

#import "TGMessageModernConversationItem.h"

#import "TGModernConversationController.h"
#import "TGPresentation.h"

#import "TGMessageViewModel.h"

#import "TGPreparedMessage.h"
#import "TGPreparedTextMessage.h"
#import "TGPreparedMapMessage.h"
#import "TGPreparedLocalImageMessage.h"
#import "TGPreparedRemoteImageMessage.h"
#import "TGPreparedLocalVideoMessage.h"
#import "TGPreparedRemoteVideoMessage.h"
#import "TGPreparedForwardedMessage.h"
#import "TGForwardOptions.h"
#import "TGVoiceTranscription.h"
#import "TGOnegramMessageHistory.h"

#import "TGPreparedContactMessage.h"
#import "TGPreparedPollMessage.h"
#import "TGPreparedStructuredMediaMessage.h"
#import "TGDiceMediaAttachment.h"
#import "TGTodoMediaAttachment.h"
#import "TGDiceStore.h"
#import "TGPreparedRichMessage.h"
#import "TGRichMessageInput.h"
#import "TGRichMessageMediaAttachment.h"
#import "TGPollMediaAttachment.h"
#import "TGPreparedLocalDocumentMessage.h"
#import "TGPreparedRemoteDocumentMessage.h"
#import "TGPreparedDownloadImageMessage.h"
#import "TGPreparedDownloadDocumentMessage.h"
#import "TGPreparedCloudDocumentMessage.h"
#import "TGPreparedDownloadExternalGifMessage.h"
#import "TGPreparedDownloadExternalImageMessage.h"
#import "TGPreparedAssetImageMessage.h"
#import "TGPreparedAssetVideoMessage.h"
#import "TGPreparedDownloadExternalDocumentMessage.h"

#import "TGForwardTargetController.h"

#import "TGModernSendMessageActor.h"
#import "TGVideoDownloadActor.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"
#import "TGImageDownloadActor.h"
#import "TGCreateContactController.h"
#import "TGAddToExistingContactController.h"


#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGBingSearchResultItem.h"
#import "TGGiphySearchResultItem.h"
#import "TGWebSearchInternalImageResult.h"
#import "TGWebSearchInternalGifResult.h"
#import "TGExternalGifSearchResult.h"
#import "TGInternalGifSearchResult.h"

#import "TGMediaStoreContext.h"
#import "TGStoryViewerController.h"
#import "TGModernSendCommonMessageActor.h"
#import "TGWebSearchController.h"
#import "TGWebSearchInternalImageResult.h"

#import "TGRecentHashtagsSignal.h"

#import "TGICloudItem.h"
#import "TGDropboxItem.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFileUtils.h"

#import "TGRecentHashtagsSignal.h"

#import "TGLinkPreviewsContentProperty.h"

#import "TGModernConversationInputTextPanel.h"

#import "TGUpdateStateRequestBuilder.h"

#import "TGMessageViewedContentProperty.h"

#import "TGStickersSignals.h"
#import "TGFavoriteStickersSignal.h"
#import "TGRecentStickersSignal.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStickerAssociation.h"

#import <map>
#import <vector>

#import "../thirdparty/WebP.framework/Headers/decode.h"

#import "TGChatSearchController.h"

#import "TGModernViewContext.h"

#import "TGChannelManagementSignals.h"

#import "TGDocumentHttpFileReference.h"

#import "TGPeerInfoSignals.h"
#import "TGBotSignals.h"

#import "TGExternalImageSearchResult.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAsset.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGVideoEditAdjustments.h"

#import <AVFoundation/AVFoundation.h>

#import "TGDataItem.h"

#import "TGAudioWaveformSignal.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTProtoKit.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLocationSignals.h"

#import "TGModernConversationTitlePanel.h"
#import "TGToastTitlePanel.h"
#import "TGNoticeToast.h"
#import "TGGroupCallTitlePanel.h"

#import "TGBotContextExternalResult.h"

#import "TGMimeTypeMap.h"

#import "TGGroupManagementSignals.h"

#import "TGDownloadMessagesSignal.h"

#import "TGWebAppController.h"

#import "TGPreparedGameMessage.h"

#import "TGInstantPageController.h"

#import "TGApplication.h"

#import "TGPaymentCheckoutController.h"
#import "TGPaymentReceiptController.h"
#import "TGStarsPaymentPresenter.h"

#import "TGVCardUserInfoController.h"

#import "TGAudioMediaAttachment+Telegraph.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGLiveLocationSignals.h"
#import "TGPollSignals.h"
#import "TGPollResultsController.h"

#import "TGUserDataRequestBuilder.h"
#import "TGMessage+Telegraph.h"

#import "TGSendMessageSignals.h"
#import "../OnegramRuntime/OGRemoteClock.h"
#import "TGPluginHost.h"
#import "TGPaidMessagesSignals.h"
#import "TGPaidMessagesConfirmation.h"
#import "TGMessageEffects.h"
#import "TGMessageSendOptions.h"
#import "TGScheduledMessages.h"
#import "TGMiniAppCoordinator.h"
#import "TGMiniAppLaunch.h"

#ifdef DEBUG
#   define DEBUG_DONOTREAD
#endif

static bool OGMessageInvolvesPeer(TGMessage *message, int64_t peerId)
{
    if (peerId == 0)
        return true;
    return message.cid == peerId || message.toUid == peerId || message.fromUid == peerId;
}

static NSString *OGMessageKey(int64_t peerId, int32_t mid)
{
    return [[NSString alloc] initWithFormat:@"%lld:%d", peerId, mid];
}

static void OGApplyEditTarget(TGPreparedMessage *preparedMessage, id description)
{
    NSDictionary *target = description[@"message"];
    preparedMessage.targetPeerId = [target[@"cid"] longLongValue];
    preparedMessage.targetMessageId = [target[@"mid"] intValue];
}

static NSMutableDictionary *OGAssetBaseDescription(NSString *assetIdentifier, CGSize thumbnailSize, bool document, NSData *thumbnailData)
{
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithCapacity:4];
    [dict setObject:[NSValue valueWithCGSize:thumbnailSize] forKey:@"thumbnailSize"];
    [dict setObject:[NSNumber numberWithBool:document] forKey:@"document"];
    [dict setValue:assetIdentifier forKey:@"assetIdentifier"];
    [dict setValue:thumbnailData forKey:@"thumbnailData"];
    return dict;
}

static TGReplyMarkupAttachment *OGReplyMarkupAttachmentOrNil(TGBotReplyMarkup *markup)
{
    return markup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:markup];
}

static int64_t OGGroupIdOfDescription(NSDictionary *description)
{
    return [[description objectForKey:@"groupedId"] longLongValue];
}

typedef enum {
    TGSendMessageIntentSendText = 0,
    TGSendMessageIntentSendOther = 1,
    TGSendMessageIntentOther = 2,
    TGSendMessageIntentEditMedia = 3
} TGSendMessageIntent;

static NSString *addGameShareHash(NSString *url, NSString *addHash) {
    NSRange hashRange = [url rangeOfString:@"#"];
    if (hashRange.location == NSNotFound) {
        return [url stringByAppendingFormat:@"#%@", addHash];
    }
    
    NSString *curHash = [url substringFromIndex:hashRange.location + hashRange.length];
    if ([curHash rangeOfString:@"="].location != NSNotFound || [curHash rangeOfString:@"?"].location != NSNotFound) {
        return [url stringByAppendingFormat:@"&%@", addHash];
    }
    
    if (curHash.length > 0) {
        return [url stringByAppendingFormat:@"?%@", addHash];
    }
    
    return [url stringByAppendingFormat:@"%@", addHash];
}

@class TGGenericModernConversationCompanion;

@interface TGGenericModernConversationCompanionReference : NSObject
@property (nonatomic, weak) TGGenericModernConversationCompanion *value;
@end

@interface TGModernConversationCompanion (TGGenericEmptyState)
- (void)_updateControllerEmptyState:(bool)empty force:(bool)force;
@end

@implementation TGGenericModernConversationCompanionReference
@end

static TGGenericModernConversationCompanion *OGGenericCompanionFromBox(TGGenericModernConversationCompanionReference *reference)
{
    @synchronized (reference)
    {
        return reference.value;
    }
}

@interface TGGenericModernConversationCompanion () <TGCreateContactControllerDelegate, TGAddToExistingContactControllerDelegate>
{
    SAtomic *_conversationAtomic;
    TGConversation *_initialConversation;
    
    int _initialUnreadCount;
    
    NSArray *_initialForwardMessagePayload;
    NSArray *_initialAttachMessagePayload;
    NSSet *_initialCompleteGroupsPayload;
    NSArray *_initialSendMessagePayload;
    NSArray *_initialSendFilePayload;
    
    bool _moreMessagesAvailableAbove;
    bool _loadingMoreMessagesAbove;
    int _aboveHistoryRetryCount;
    uint32_t _aboveHistoryRetryGeneration;
    bool _aboveHistoryRetryPending;
    
    bool _moreMessagesAvailableBelow;
    bool _loadingMoreMessagesBelow;
    
    bool _needsToReadHistory;
    
    NSString *_conversationIdPathComponent;
    
    std::map<int32_t, float> _messageUploadProgress;
    
    std::set<int32_t> _processingDownloadMids;
    TG_SYNCHRONIZED_DEFINE(_processingDownloadMids);
    
    NSUInteger _layer;
    
    SMetaDisposable *_stickerPacksDisposable;
    SMetaDisposable *_botCallbackDisposable;
    TGMiniAppCoordinator *_miniAppCoordinator;
    SMetaDisposable *_richMessageDocumentDisposable;
    SDisposableSet *_pollDisposables;
    NSMutableDictionary *_pollResultsRequestDates;
    
    TGProgressWindow *_progressWindow;
    int32_t _loadingMessageForSearch;
    int32_t _sourceMessageForSearch;
    bool _animatedTransitionInSearch;
    
    id<SDisposable> _botReplyMarkupDisposable;
    id<SDisposable> _primaryPanelDisposable;
    SVariable *_toastPanel;
    SVariable *_callbackInProgressPanel;
    TGGroupCallTitlePanel *_groupCallTitlePanel;
    
    int32_t _callbackInProgressMessageId;
    
    TGToastTitlePanel *_callbackInProgressToastPanel;
    
    int32_t _initialReplyMessageId;
    NSArray *_initialForwardMessageDescs;
    TGMessageEditingContext *_initialMessageEditingContext;
    NSString *_initialInputText;
    NSArray *_initialInputEntities;
    
    SMetaDisposable *_getMessageForMentionDisposable;
    SMetaDisposable *_networkStatusDisposable;
    NSString *_networkStatusText;
    
    id<SDisposable> _frequentLiveLocationSubscription;
    TGGenericModernConversationCompanionReference *_ogLifetimeBox;

    int64_t _paidMessageStars;
    id _paidMessagesPriceObserver;
    id _ogSlowmodeObserver;
    NSMutableSet *_ogSlowmodePendingMids;
    id _transcriptionObserver;
    id _messageHistoryObserver;
    id _messageEffectsObserver;
    TGPinnedMessagesManager *_pinnedMessagesManager;
}

@end

#if defined(ONEGRAM_ARMV6)
static const int TGGenericModernConversationHistoryPageSize = 34;
#else
static const int TGGenericModernConversationHistoryPageSize = 100;
#endif

static void TGGenericModernConversationAccumulateLatestMessage(TGMessage *message, int *maxMid, int *maxLocalMid, int *maxDate)
{
    if (message.mid < TGMessageLocalMidBaseline)
        *maxMid = MAX(*maxMid, message.mid);
    else
        *maxLocalMid = MAX(*maxLocalMid, message.mid);
    *maxDate = MAX(*maxDate, (int)message.date);
}

@implementation TGGenericModernConversationCompanion

- (NSArray *)pinnedMessages
{
    return nil;
}

- (void)setPinnedMessages:(NSArray *)__unused pinnedMessages
{
}

- (void)updatePinnedMessagesPanel
{
}

- (bool)canManagePinnedMessages
{
    return false;
}

- (int64_t)pinnedMessagesThreadPeerId
{
    return 0;
}

- (TGPinnedMessagesManager *)pinnedMessagesManager
{
    if (_pinnedMessagesManager == nil)
    {
        _pinnedMessagesManager = [[TGPinnedMessagesManager alloc] initWithPeerId:_conversationId topicId:[self forumTopicId] threadPeerId:[self pinnedMessagesThreadPeerId]];
        TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
        _pinnedMessagesManager.visibilityChanged = ^
        {
            [OGGenericCompanionFromBox(reference) updatePinnedMessagesPanel];
        };
        _pinnedMessagesManager.allMessagesUnpinned = ^
        {
            [OGGenericCompanionFromBox(reference) setPinnedMessages:@[]];
        };
    }
    return _pinnedMessagesManager;
}

- (TGMenuSheetItemView *)pinnedMessagesActionItemForSheet:(TGMenuSheetController *)sheet
{
    bool canManage = [self canManagePinnedMessages];
    __weak TGMenuSheetController *weakSheet = sheet;
    TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
    return [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(canManage ? @"Chat.PanelUnpinAllMessages" : @"Chat.PanelHidePinnedMessages") type:TGMenuSheetButtonTypeDefault action:^
    {
        [weakSheet dismissAnimated:true];
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(reference);
        if (canManage)
            [strongSelf unpinAllPinnedMessages];
        else
            [strongSelf hidePinnedMessages];
    }];
}

- (void)unpinAllPinnedMessages
{
    NSUInteger count = [self pinnedMessages].count;
    if (count == 0)
        return;
    TGPinnedMessagesManager *manager = [self pinnedMessagesManager];
    [manager scheduleUnpinningAll];
    [self.controller presentUndoBarWithText:[effectiveLocalization() getPluralized:@"Chat.MessagesUnpinned" count:(int32_t)count] undo:^
    {
        [manager undoUnpinningAll];
    }];
}

- (void)hidePinnedMessages
{
    TGMessage *message = [[self pinnedMessages] firstObject];
    if (message == nil)
        return;
    TGPinnedMessagesManager *manager = [self pinnedMessagesManager];
    [manager hidePanelWithMessage:message];
    NSString *text = [[NSString alloc] initWithFormat:@"%@\n%@", TGLocalized(@"Chat.PinnedMessagesHiddenTitle"), TGLocalized(@"Chat.PinnedMessagesHiddenText")];
    [self.controller presentUndoBarWithText:text undo:^
    {
        [manager undoHidingPanel];
    }];
}

- (void)closePinnedMessagesPanel
{
    if (![self canManagePinnedMessages] || [self pinnedMessages].count != 1)
    {
        [self hidePinnedMessages];
        return;
    }
    TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Conversation.UnpinMessageAlert") cancelButtonTitle:TGLocalized(@"Common.No") okButtonTitle:TGLocalized(@"Common.Yes") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [OGGenericCompanionFromBox(reference) unpinAllPinnedMessages];
    }];
}

- (instancetype)initWithConversation:(TGConversation *)conversation mayHaveUnreadMessages:(bool)mayHaveUnreadMessages
{
    self = [super init];
    if (self != nil)
    {
        _ogLifetimeBox = [[TGGenericModernConversationCompanionReference alloc] init];
        _ogLifetimeBox.value = self;
        _conversationId = conversation.conversationId;
        self.viewContext.conversationForUnreadCalculations = conversation;
        
        _conversationAtomic = [[SAtomic alloc] initWithValue:conversation];
        _initialConversation = conversation;
        
        _getMessageForMentionDisposable = [[SMetaDisposable alloc] init];
        _networkStatusDisposable = [[SMetaDisposable alloc] init];

        TGGenericModernConversationCompanionReference *transcriptionReference = _ogLifetimeBox;
        _transcriptionObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGVoiceTranscriptionDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *notification)
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(transcriptionReference);
            if (strongSelf != nil)
                [strongSelf _refreshMessageItemWithMid:[notification.userInfo[TGVoiceTranscriptionMessageIdKey] intValue] peerId:[notification.userInfo[TGVoiceTranscriptionPeerIdKey] longLongValue] messages:nil];
        }];

        _messageEffectsObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGMessageEffectsCatalogDidUpdateNotification object:nil queue:nil usingBlock:^(__unused NSNotification *notification)
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(transcriptionReference);
            if (strongSelf != nil)
                [strongSelf _refreshMessageItemsWithEffects];
        }];

        _messageHistoryObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGOnegramMessageHistoryDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *notification)
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(transcriptionReference);
            NSSet *clearedKeys = notification.userInfo[@"clearedKeys"];
            if (clearedKeys != nil && strongSelf != nil)
            {
                [TGModernConversationCompanion dispatchOnMessageQueue:^
                {
                    NSMutableDictionary *changed = [[NSMutableDictionary alloc] init];
                    for (TGMessageModernConversationItem *item in strongSelf->_items)
                    {
                        TGMessage *message = item->_message;
                        NSString *key = [NSString stringWithFormat:@"%lld:%d", (long long)message.cid, (int)message.mid];
                        if ([clearedKeys containsObject:key])
                            changed[@(message.mid)] = message;
                    }
                    if (changed.count != 0)
                        [strongSelf updateMessagesLive:changed animated:false];
                }];
                return;
            }
            if (strongSelf != nil)
                [strongSelf _refreshMessageItemWithMid:[notification.userInfo[TGOnegramMessageHistoryMessageIdKey] intValue] peerId:[notification.userInfo[TGOnegramMessageHistoryPeerIdKey] longLongValue] messages:nil];
        }];

        TGGenericModernConversationCompanionReference *paidMessagesReference = _ogLifetimeBox;
        _paidMessagesPriceObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGPaidMessagesPriceChangedNotification object:nil queue:nil usingBlock:^(NSNotification *notification)
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(paidMessagesReference);
            if (strongSelf != nil && [notification.userInfo[TGPaidMessagesPeerIdKey] longLongValue] == [strongSelf paidMessagesPricePeerId])
                [strongSelf paidMessagesPriceChanged:[notification.userInfo[TGPaidMessagesStarsKey] longLongValue]];
        }];
        
        TGGenericModernConversationCompanionReference *slowmodeReference = _ogLifetimeBox;
        _ogSlowmodeObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGOnegramSlowmodeWaitNotification object:nil queue:nil usingBlock:^(NSNotification *notification)
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(slowmodeReference);
            if (strongSelf != nil && [notification.userInfo[@"peerId"] longLongValue] == strongSelf->_conversationId)
                [strongSelf og_offerSlowmodeResendForMid:[notification.userInfo[@"mid"] intValue] seconds:[notification.userInfo[@"seconds"] intValue] scheduled:[notification.userInfo[@"scheduled"] boolValue]];
        }];

        TGMessageModernConversationItemLocalUserId = TGTelegraphInstance.clientUserId;
        
        _moreMessagesAvailableAbove = true;
        _initialMayHaveUnreadMessages = mayHaveUnreadMessages;
        
        TG_SYNCHRONIZED_INIT(_processingDownloadMids);
        
        TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
        
        _toastPanel = [[SVariable alloc] init];
        [_toastPanel set:[SSignal single:nil]];
        
        _callbackInProgressPanel = [[SVariable alloc] init];
        [_callbackInProgressPanel set:[SSignal single:nil]];
        
        SSignal *combinedPanelSignal = [SSignal combineSignals:@[
            [[_callbackInProgressPanel.signal deliverOn:[SQueue mainQueue]] map:^(id next) { return next == nil ? [NSNull null] : next; }],
            [_toastPanel.signal map:^(id next) { return next == nil ? [NSNull null] : next; }],
            [self groupCallTitlePanelSignalWithLifetimeBox:lifetimeBox],
            [[self primaryTitlePanel] map:^(id next) { return next == nil ? [NSNull null] : next; }],
        ]];
        
        SSignal *panelSignal = [combinedPanelSignal map:^id(NSArray *panels) {
            for (id panel in panels) {
                if ([panel isKindOfClass:[TGModernConversationTitlePanel class]]) {
                    return panel;
                }
            }
            return nil;
        }];
        
        _primaryPanelDisposable = [[panelSignal deliverOn:[SQueue mainQueue]] startWithNext:^(TGModernConversationTitlePanel *panel) {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
            if (strongSelf != nil) {
                TGModernConversationController *controller = strongSelf.controller;
                [controller setSecondaryTitlePanel:panel animated:true];
            }
        }];
        
        [_callbackInProgressPanel set:[[self.callbackInProgress.signal delay:0.2 onQueue:[SQueue mainQueue]] map:^id(id next) {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
            if (strongSelf != nil) {
                if (next != nil) {
                    if (strongSelf->_callbackInProgressToastPanel == nil) {
                        strongSelf->_callbackInProgressToastPanel = [[TGToastTitlePanel alloc] initWithText:TGLocalized(@"Channel.NotificationLoading")];
                    }
                    return strongSelf->_callbackInProgressToastPanel;
                }
            }
            return nil;
        }]];
        
        _botCallbackDisposable = [[SMetaDisposable alloc] init];
        _richMessageDocumentDisposable = [[SMetaDisposable alloc] init];
        _pollDisposables = [[SDisposableSet alloc] init];
        _pollResultsRequestDates = [[NSMutableDictionary alloc] init];
        
        _frequentLiveLocationSubscription = [TGTelegraphInstance.liveLocationManager subscribeForFrequentLocationUpdatesWithPeerId:_conversationId];
    }
    return self;
}

- (void)_refreshMessageItemWithMid:(int32_t)mid peerId:(int64_t)peerId messages:(NSArray *)messages
{
    __weak TGGenericModernConversationCompanion *weakSelf = self;
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGMessage *updatedMessage = nil;
        for (TGMessage *message in messages)
        {
            if (message.mid == mid && message.cid == peerId)
            {
                updatedMessage = message;
                break;
            }
        }
        for (TGMessageModernConversationItem *item in strongSelf->_items)
        {
            if (item->_message.mid == mid && item->_message.cid == peerId)
            {
                NSMutableDictionary *refreshedMessages = [[NSMutableDictionary alloc] init];
                refreshedMessages[@(mid)] = updatedMessage ?: item->_message;
                int64_t groupedId = item->_message.groupedId;
                if (groupedId != 0)
                {
                    for (TGMessageModernConversationItem *groupItem in strongSelf->_items)
                    {
                        if (groupItem->_message.groupedId == groupedId && groupItem->_message.cid == peerId && groupItem->_message.mid != mid)
                            refreshedMessages[@(groupItem->_message.mid)] = groupItem->_message;
                    }
                }
                [strongSelf updateMessagesLive:refreshedMessages animated:true];
                break;
            }
        }
    }];
}

- (void)dealloc
{
    [self.actionHandle reset];
    @synchronized (_ogLifetimeBox)
    {
        _ogLifetimeBox.value = nil;
    }
    if (_paidMessagesPriceObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_paidMessagesPriceObserver];
    if (_ogSlowmodeObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_ogSlowmodeObserver];
    if (_transcriptionObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_transcriptionObserver];
    if (_messageHistoryObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_messageHistoryObserver];
    if (_messageEffectsObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_messageEffectsObserver];

    TGProgressWindow *progressWindow = _progressWindow;
    TGDispatchOnMainThread(^
    {
        [progressWindow dismiss:false];
    });
    
    [_stickerPacksDisposable dispose];
    [_botReplyMarkupDisposable dispose];
    [_getMessageForMentionDisposable dispose];
    [_networkStatusDisposable dispose];
    [_botCallbackDisposable dispose];
    [_richMessageDocumentDisposable dispose];
    [_pollDisposables dispose];
    
    [_frequentLiveLocationSubscription dispose];
}

- (void)setOthersUnreadCount:(int)unreadCount
{
    _initialUnreadCount = unreadCount;
}

- (void)setPreferredInitialMessagePositioning:(int32_t)messageId peerId:(int64_t)peerId groupedSingle:(bool)groupedSingle pipLocation:(TGPIPSourceLocation *)pipLocation
{
    _preferredInitialPositionedMessageId = messageId;
    _preferredInitialPositionedPeerId = peerId;
    _preferredInitialGroupedSingle = groupedSingle;
    _openPIPLocation = pipLocation;
}

- (void)setInitialMessagePayloadWithForwardMessages:(NSArray *)initialForwardMessagePayload initialCompleteGroups:(NSSet *)initialCompleteGroups sendMessages:(NSArray *)initialSendMessagePayload sendFiles:(NSArray *)initialSendFilePayload
{
    _initialAttachMessagePayload = initialForwardMessagePayload;
    _initialCompleteGroupsPayload = initialCompleteGroups;
    _initialSendMessagePayload = initialSendMessagePayload;
    _initialSendFilePayload = initialSendFilePayload;
}

- (int64_t)conversationId
{
    return _conversationId;
}

- (int64_t)messageAuthorPeerId
{
    return TGTelegraphInstance.clientUserId;
}

- (bool)imageDownloadsShouldAutosavePhotos
{
    return true;
}

- (bool)_shouldCacheRemoteAssetUris
{
    return true;
}

- (bool)_shouldDisplayProcessUnreadCount
{
    return true;
}

+ (CGSize)preferredInlineThumbnailSize
{
    return [TGViewController isWidescreen] ? CGSizeMake(220, 220) : CGSizeMake(180, 180);
}

- (int)messageLifetime
{
    return 0;
}

- (NSUInteger)layer
{
    if (_layer < 1)
        return 1;
    return _layer;
}

- (void)setLayer:(NSUInteger)layer
{
    _layer = layer;
}

- (NSDictionary *)_optionsForMessageActions
{
    return nil;
}

- (TGMessage *)_replyMessageForMessageId:(int32_t)messageId
{
    if (messageId == 0)
        return nil;
    return [TGDatabaseInstance() loadMessageWithMid:messageId peerId:_conversationId];
}

- (void)_setupPreparedMessage:(TGPreparedMessage *)message
{
    if (message.sendAs == nil && TGPeerIdIsChannel(_conversationId))
        message.sendAs = [TGSendAsSignals selectedSenderForPeerId:_conversationId];
}

- (void)_setupOutgoingMessage:(TGMessage *)__unused message {
    
}

- (int64_t)paidMessageStars
{
    @synchronized (_ogLifetimeBox)
    {
        return _paidMessageStars;
    }
}

- (void)setPaidMessageStars:(int64_t)paidMessageStars
{
    paidMessageStars = MAX(0, paidMessageStars);
    @synchronized (_ogLifetimeBox)
    {
        if (_paidMessageStars == paidMessageStars)
            return;
        _paidMessageStars = paidMessageStars;
    }
    TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
    TGDispatchOnMainThread(^
    {
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(reference);
        TGModernConversationController *controller = strongSelf.controller;
        [controller setPaidMessageStars:paidMessageStars];
    });
}

- (int64_t)paidMessagesPricePeerId
{
    return _conversationId;
}

- (void)paidMessagesPriceChanged:(int64_t)stars
{
    [self setPaidMessageStars:stars];
}

- (bool)_requestPaidMessagesConfirmationForPreparedMessages:(NSArray *)preparedMessages automaticallyAddToList:(bool)automaticallyAddToList intent:(TGSendMessageIntent)intent
{
    int64_t price = [self paidMessageStars];
    if (price <= 0 || intent == TGSendMessageIntentEditMedia)
        return false;

    NSUInteger chargeableCount = 0;
    bool confirmed = true;
    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        if (preparedMessage.targetMessageId != 0)
            continue;
        chargeableCount++;
        if (preparedMessage.allowPaidStars < price)
            confirmed = false;
    }
    if (chargeableCount == 0 || confirmed)
        return false;

    int64_t peerId = _conversationId;
    TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
    TGDispatchOnMainThread(^
    {
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(reference);
        if (strongSelf == nil)
            return;
        TGModernConversationController *controller = strongSelf.controller;
        [TGPaidMessagesConfirmation confirmMessagesCount:chargeableCount price:price peerId:peerId controller:controller completion:^(bool accepted)
        {
            TGGenericModernConversationCompanion *innerSelf = OGGenericCompanionFromBox(reference);
            if (innerSelf == nil)
                return;
            if (!accepted)
            {
                if (intent == TGSendMessageIntentSendText)
                {
                    TGPreparedMessage *firstMessage = preparedMessages.firstObject;
                    if (firstMessage.text.length != 0)
                    {
                        TGModernConversationController *innerController = innerSelf.controller;
                        [innerController setInputText:firstMessage.text entities:firstMessage.entities replace:true replaceIfPrefix:false selectRange:NSMakeRange(firstMessage.text.length, 0) forceSelectRange:false];
                    }
                }
                return;
            }
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                TGGenericModernConversationCompanion *queueSelf = OGGenericCompanionFromBox(reference);
                if (queueSelf == nil)
                    return;
                for (TGPreparedMessage *preparedMessage in preparedMessages)
                {
                    if (preparedMessage.targetMessageId == 0)
                        preparedMessage.allowPaidStars = price;
                }
                [queueSelf _sendPreparedMessages:preparedMessages automaticallyAddToList:automaticallyAddToList withIntent:intent];
            }];
        }];
    });
    return true;
}

- (bool)_messagesNeedRandomId
{
    return false;
}

- (bool)canSendStickers {
    return true;
}

- (bool)canSendMedia {
    return true;
}

- (bool)canSendGifs {
    return true;
}

- (bool)canSendGames {
    return true;
}

- (bool)canSendInline {
    return true;
}

- (void)standaloneSendMessages:(NSArray *)messages
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _sendPreparedMessages:[self _createPreparedMessagesFromMessages:messages copyAssetsData:true] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther];
    }];
}

- (void)standaloneSendFiles:(NSArray *)files
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _sendPreparedMessages:[self _createPreparedMessagesFromFiles:files asReplyToMessageId:0] automaticallyAddToList:false withIntent:TGSendMessageIntentOther];
    }];
}

- (void)shareVCard
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        TGUser *user = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
        if (user != nil)
        {
            TGPreparedContactMessage *contactMessage = [[TGPreparedContactMessage alloc] initWithUid:user.uid firstName:user.firstName lastName:user.lastName phoneNumber:user.phoneNumber vcard:nil replyMessage:nil replyMarkup:nil];
            [self _sendPreparedMessages:@[contactMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentOther];
        }
    }];
}

- (TGMiniAppCoordinator *)miniAppCoordinator
{
    if (_miniAppCoordinator == nil)
        _miniAppCoordinator = [[TGMiniAppCoordinator alloc] initWithCompanion:self];
    return _miniAppCoordinator;
}

- (TGViewController *)presentingController
{
    TGModernConversationController *controller = self.controller;
    return controller != nil ? controller : _hostController;
}

- (void)switchInlineQuery:(NSString *)query username:(NSString *)username samePeer:(bool)samePeer
{
    if (username.length == 0)
        return;
    NSString *text = [[NSString alloc] initWithFormat:@"@%@ %@", username, query];
    if (samePeer) {
        [self.controller setInputText:text replace:true selectRange:NSMakeRange(0, 0)];
        [self.controller openKeyboard];
    } else if (_botContextPeerId != nil && [_botContextPeerId longLongValue] != 0) {
        [[TGInterfaceManager instance] navigateToConversationWithId:[_botContextPeerId longLongValue] conversation:nil performActions:@{@"replaceInitialText": text} atMessage:@{} clearStack:true openKeyboard:true canOpenKeyboardWhileInTransition:false animated:true];
    } else {
        TGForwardTargetController *forwardController = [[TGForwardTargetController alloc] initWithForwardMessages:nil sendMessages:nil shareLink:@{@"text": text, @"replace": @true} showSecretChats:true];
        forwardController.skipConfirmation = true;
        
        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[forwardController]];
        if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
        {
            navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
            navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
        }
        [[self presentingController] presentViewController:navigationController animated:true completion:nil];
    }
}

- (void)_addMediaRecentsFromMessages:(NSArray *)messages
{
    for (TGMessage *message in messages)
    {
        if (message.outgoing)
            continue;
        
        for (id attachment in message.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
            {
                TGImageMediaAttachment *imageAttachment = attachment;
                if (imageAttachment.imageId != 0)
                {
                    [TGWebSearchController addRecentSelectedItems:@[[[TGWebSearchInternalImageResult alloc] initWithImageId:imageAttachment.imageId accessHash:imageAttachment.accessHash imageInfo:imageAttachment.imageInfo]]];
                }
            }
            else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
            {
                TGDocumentMediaAttachment *documentAttachment = attachment;
                if ([documentAttachment.mimeType isEqualToString:@"image/gif"] && documentAttachment.thumbnailInfo != nil && documentAttachment.documentId != 0)
                {
                    [TGWebSearchController addRecentSelectedItems:@[[[TGWebSearchInternalGifResult alloc] initWithDocumentId:documentAttachment.documentId accessHash:documentAttachment.accessHash size:documentAttachment.size fileName:documentAttachment.fileName mimeType:documentAttachment.mimeType thumbnailInfo:documentAttachment.thumbnailInfo]]];
                }
            }
        }
    }
}

- (void)standaloneForwardMessages:(NSArray *)messages completeGroups:(NSSet *)completeGroups
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller setForwardMessages:messages completeGroups:completeGroups animated:false];
        });
        
    }];
}

- (void)loadInitialState
{
    [self loadInitialState:true];
}

- (NSArray *)_loadInitialMessages
{
    __block NSArray *topMessages = nil;
    __block bool blockIsAtBottom = true;
    
    NSUInteger initialMessageCount = 24;
    NSUInteger bottomMessageCount = OGRuntimeSingleCoreDevice() ? ([TGViewController isWidescreen] ? 14 : 10) : ([TGViewController isWidescreen] ? 20 : 14);
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone)
        initialMessageCount = bottomMessageCount;
    else
        initialMessageCount = 34;
#if defined(ONEGRAM_ARMV6)
    initialMessageCount = [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone ? ([TGViewController isWidescreen] ? 14 : 12) : 18;
    bottomMessageCount = initialMessageCount;
#endif
    
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        if (_preferredInitialPositionedMessageId != 0)
        {
            [TGDatabaseInstance() loadMessagesFromConversation:_conversationId maxMid:INT_MAX maxDate:INT_MAX maxLocalMid:INT_MAX atMessageId:_preferredInitialPositionedMessageId limit:(int)MIN(initialMessageCount, 20) extraUnread:false completion:^(NSArray *messages, bool historyExistsBelow)
            {
                topMessages = messages;
                blockIsAtBottom = !historyExistsBelow;
            }];
        }
        else if (_initialMayHaveUnreadMessages)
        {
            [TGDatabaseInstance() loadUnreadMessagesHeadFromConversation:_conversationId limit:(int)initialMessageCount completion:^(NSArray *messages, bool isAtBottom)
            {
                topMessages = messages;
                blockIsAtBottom = isAtBottom;
            }];
        }
        else
        {
            [TGDatabaseInstance() loadMessagesFromConversation:_conversationId maxMid:INT_MAX maxDate:INT_MAX maxLocalMid:INT_MAX atMessageId:0 limit:(int)bottomMessageCount extraUnread:false completion:^(NSArray *messages, __unused bool historyExistsBelow)
            {
                topMessages = messages;
            }];
        }
        
        int minRemoteMid = INT_MAX;
        int maxRemoteMid = INT_MIN;
        for (TGMessage *message in topMessages)
        {
            if (message.mid < TGMessageLocalMidBaseline)
            {
                minRemoteMid = MIN(message.mid, minRemoteMid);
                maxRemoteMid = MAX(message.mid, maxRemoteMid);
            }
        }
        
        if (minRemoteMid <= maxRemoteMid)
        {
            topMessages = [TGDatabaseInstance() excludeMessagesWithHolesFromArray:topMessages peerId:_conversationId aroundMessageId:_preferredInitialPositionedMessageId];
        }
    } synchronous:true];
    
    NSMutableArray *sortedTopMessages = [[NSMutableArray alloc] initWithArray:topMessages];
    [sortedTopMessages sortUsingComparator:^NSComparisonResult(TGMessage *message1, TGMessage *message2)
    {
        NSTimeInterval date1 = message1.date;
        NSTimeInterval date2 = message2.date;
        
        if (ABS(date1 - date2) < DBL_EPSILON)
        {
            if (message1.mid > message2.mid)
                return NSOrderedAscending;
            else
                return NSOrderedDescending;
        }
        
        return date1 > date2 ? NSOrderedAscending : NSOrderedDescending;
    }];
    if ((_initialScrollState == nil || _initialScrollState.messageId == 0) && _preferredInitialPositionedMessageId != 0)
    {
        for (TGMessage *message in sortedTopMessages.reverseObjectEnumerator)
        {
            if (message.mid == _preferredInitialPositionedMessageId)
            {
                [self setInitialMessagePositioning:message.mid initialPositionedPeerId:0 position:TGInitialScrollPositionCenter offset:0.0f];
                break;
            }
        }
    }
    else
    {
        int lastUnreadIndex = -1;
        int index = (int)sortedTopMessages.count;
        for (TGMessage *message in sortedTopMessages.reverseObjectEnumerator)
        {
            index--;
            
            if (!message.outgoing && [_initialConversation isMessageUnread:message])
            {
                lastUnreadIndex = index;
                [self setInitialMessagePositioning:message.mid initialPositionedPeerId:0 position:TGInitialScrollPositionTop offset:[self.controller initialUnreadOffset]];
                break;
            }
        }
        
        if (lastUnreadIndex != -1)
        {
            TGMessageRange unreadRange = TGMessageRangeEmpty();
            
            unreadRange.firstDate = (int)((TGMessage *)sortedTopMessages[lastUnreadIndex]).date;
            unreadRange.lastDate = (int)((TGMessage *)sortedTopMessages[0]).date;
            
            bool setFirstMessageId = false;
            bool setFirstLocalMessageId = false;
            for (int i = lastUnreadIndex; i >= 0 && (!setFirstMessageId || !setFirstLocalMessageId); i--)
            {
                TGMessage *message = sortedTopMessages[i];
                
                if (message.mid < TGMessageLocalMidBaseline)
                {
                    if (!setFirstMessageId)
                    {
                        unreadRange.firstMessageId = message.mid;
                        setFirstMessageId = true;
                    }
                }
                else
                {
                    if (!setFirstLocalMessageId)
                    {
                        unreadRange.firstLocalMessageId = message.mid;
                        setFirstLocalMessageId = true;
                    }
                }
            }
            
            bool setLastMessageId = false;
            bool setLastLocalMessageId = false;
            for (int i = 0; i <= lastUnreadIndex && (!setLastMessageId || !setLastLocalMessageId); i++)
            {
                TGMessage *message = sortedTopMessages[i];
                
                if (message.mid < TGMessageLocalMidBaseline)
                {
                    if (!setLastMessageId)
                    {
                        unreadRange.lastMessageId = message.mid;
                        setLastMessageId = true;
                    }
                }
                else
                {
                    if (!setLastLocalMessageId)
                    {
                        unreadRange.lastLocalMessageId = message.mid;
                        setLastLocalMessageId = true;
                    }
                }
            }
            
            [self setUnreadMessageRange:unreadRange];
        }
    }
    
    _moreMessagesAvailableBelow = !blockIsAtBottom;
    return sortedTopMessages;
}

- (void)loadInitialState:(bool)loadMessages
{
    __autoreleasing NSArray *forwardMessageDescs = nil;
    __autoreleasing TGMessageEditingContext *messageEditingContext = nil;
    __autoreleasing TGConversationScrollState *scrollState = nil;
    __autoreleasing NSArray *entities = nil;
    
    TGDatabaseMessageDraft *draft = [TGDatabaseInstance() _peerDraft:_conversationId];
    _initialInputText = draft.text;
    entities = draft.entities;
    if (TGPeerIdIsUser(_conversationId))
        [TGMessageEffects setPendingEffectId:draft.effectId forPeerId:_conversationId];
    _initialReplyMessageId = draft.replyToMessageId;
    
    [TGDatabaseInstance() loadConversationState:_conversationId forwardMessageDescs:&forwardMessageDescs messageEditingContext:&messageEditingContext scrollState:&scrollState];
    _initialForwardMessageDescs = forwardMessageDescs;
    _initialMessageEditingContext = messageEditingContext;
    _initialScrollState = scrollState;
    _initialInputEntities = entities;
    
    [self.controller setUnreadMentionCount:[TGDatabaseInstance() _unseenPeerMentionsCount:_conversationId]];
    
    if (scrollState != nil && scrollState.messageId != 0 && _preferredInitialPositionedMessageId == 0 && !_initialMayHaveUnreadMessages) {
        [self setInitialMessagePositioning:scrollState.messageId initialPositionedPeerId:scrollState.peerId position:TGInitialScrollPositionBottom offset:scrollState.messageOffset];
        [self setPreferredInitialMessagePositioning:scrollState.messageId peerId:scrollState.peerId groupedSingle:false pipLocation:nil];
    } else {
        _initialScrollState = nil;
        scrollState = nil;
    }
    
    if (_initialScrollState != nil) {
        self.useInitialSnapshot = false;
    }
    
    if (_initialForwardMessagePayload != 0 || _initialSendMessagePayload.count != 0 || _initialSendFilePayload.count != 0)
    {
        dispatch_semaphore_t waitSemaphore = dispatch_semaphore_create(0);
        
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            if (_initialSendMessagePayload.count != 0)
            {
                [self _sendPreparedMessages:[self _createPreparedMessagesFromMessages:_initialSendMessagePayload copyAssetsData:true] automaticallyAddToList:false withIntent:TGSendMessageIntentOther];
            }
            _initialSendMessagePayload = nil;
            
            if (_initialSendFilePayload.count != 0)
            {
                [self _sendPreparedMessages:[self _createPreparedMessagesFromFiles:_initialSendFilePayload asReplyToMessageId:0] automaticallyAddToList:false withIntent:TGSendMessageIntentOther];
            }
            _initialSendFilePayload = nil;
            
            if (_initialForwardMessagePayload.count != 0)
            {
                [self _sendPreparedMessages:[self _createPreparedForwardMessagesFromMessages:_initialForwardMessagePayload] automaticallyAddToList:false withIntent:TGSendMessageIntentOther];
                
                [self _addMediaRecentsFromMessages:_initialForwardMessagePayload];
            }
            _initialForwardMessagePayload = nil;
            
            dispatch_semaphore_signal(waitSemaphore);
        }];
        
        dispatch_semaphore_wait(waitSemaphore, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)));
    }
    
    if (loadMessages)
    {
        [self _replaceMessagesUsingLoader:^NSArray *(TGModernConversationCompanion *companion)
        {
            return [(TGGenericModernConversationCompanion *)companion _loadInitialMessages];
        }];
    }

    TGModernConversationController *controller = self.controller;
    
    if (_initialUnreadCount != 0)
        [controller setGlobalUnreadCount:_initialUnreadCount];
    
    if (_initialAttachMessagePayload.count != 0)
        [controller setForwardMessages:_initialAttachMessagePayload completeGroups:_initialCompleteGroupsPayload animated:false];
    
    [self _updateInputPanel];
    
    TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
    _botReplyMarkupDisposable = [[[TGDatabaseInstance() signalBotReplyMarkupForPeerId:_conversationId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGBotReplyMarkup *markup)
    {
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
        if (strongSelf != nil)
        {
            TGModernConversationController *controller = strongSelf.controller;
            [controller setReplyMarkup:markup];
        }
    }];
}

- (void)_controllerWillAppearAnimated:(bool)animated firstTime:(bool)firstTime
{
    TGModernConversationController *controller = self.controller;
    
    [super _controllerWillAppearAnimated:animated firstTime:firstTime];
    [_miniAppCoordinator chatWillAppear];
    
    [TGDialogListController setLastAppearedConversationId:_conversationId];
    
    if (firstTime)
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            bool remoteMediaVisible = false;
            
            for (TGMessageModernConversationItem *item in _items)
            {
                if (mediaIdForMessage(item->_message) != nil)
                {
                    if (!item->_mediaAvailabilityStatus)
                        remoteMediaVisible = true;
                }
            }
            
            if (remoteMediaVisible)
                [[TGDownloadManager instance] requestState:self.actionHandle];
        }];
        
        
        if (_initialMessageEditingContext != nil) {
            [controller setMessageEditingContext:_initialMessageEditingContext];
        } else if (_replaceInitialText.length != 0) {
            [controller setInputText:_replaceInitialText replace:true selectRange:NSMakeRange(0, 0)];
        } else if (_initialInputText.length != 0)
        {
            [controller setInputText:_initialInputText entities:_initialInputEntities replace:true replaceIfPrefix:false selectRange:NSMakeRange(0, 0) forceSelectRange:false];
        }
        if ([_initialCrossChatReply[@"message"] isKindOfClass:[TGMessage class]])
        {
            [controller setCrossChatReply:_initialCrossChatReply openKeyboard:false animated:false];
            _initialCrossChatReply = nil;
        }
        else if (_initialReplyMessageId != 0)
        {
            TGMessage *replyMessage = [TGDatabaseInstance() loadMessageWithMid:_initialReplyMessageId peerId:_conversationId];
            if (replyMessage != nil)
            {
                [controller setReplyMessage:replyMessage animated:false];
            }
        }
        else if (_initialForwardMessageDescs.count != 0)
        {
            NSMutableArray *forwardMessages = [[NSMutableArray alloc] init];
            for (NSDictionary *desc in _initialForwardMessageDescs)
            {
                TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:[desc[@"messageId"] intValue] peerId:[desc[@"peerId"] longLongValue]];
                if (message != nil)
                    [forwardMessages addObject:message];
            }
            TGModernConversationController *controller = self.controller;
            if (forwardMessages.count != 0)
                [controller setForwardMessages:[TGForwardOptions messages:forwardMessages withOptions:[[TGForwardOptions alloc] initWithStoredValue:[[_initialForwardMessageDescs lastObject][@"options"] intValue]]] completeGroups:nil animated:false];
        }
        
        if ((_initialScrollState == nil || _initialScrollState.messageId == 0) && _preferredInitialPositionedMessageId != 0) {
            [controller temporaryHighlightMessage:_preferredInitialPositionedMessageId grouped:!_preferredInitialGroupedSingle automatically:false];
        }
    }
}

- (void)_controllerWillDisappear
{
    [super _controllerWillDisappear];
    [_miniAppCoordinator chatWillDisappear];
}

- (void)_controllerDidAppear:(bool)firstTime
{
    [super _controllerDidAppear:firstTime];
    
    [self.miniAppCoordinator chatDidAppear];
    if (_initialMiniAppLaunch != nil)
    {
        TGMiniAppLaunch *launch = _initialMiniAppLaunch;
        _initialMiniAppLaunch = nil;
        [self.miniAppCoordinator openLaunch:launch];
    }
    
    if (firstTime)
    {   
        TGModernConversationController *paidMessagesController = self.controller;
        [paidMessagesController setPaidMessageStars:[self paidMessageStars]];

        if (_moreMessagesAvailableBelow || [self initialItemsPreparationPending])
            [self loadMoreMessagesBelow];
        if (_moreMessagesAvailableAbove)
            [self loadMoreMessagesAbove];
        
        [[TGDownloadManager instance] requestState:self.actionHandle];
        
        TGModernConversationController *controller = self.controller;
        if (!self.previewMode)
        {
            if ([controller canReadHistory])
            {
                [TGModernConversationCompanion dispatchOnMessageQueue:^
                {
                    [self _markIncomingMessagesAsReadSilent];
                }];
                
                [TGDatabaseInstance() transactionReadHistoryForPeerIds:@[[TGReadPeerMessagesRequest interactiveRequestWithPeerId:_conversationId]]];
            }
            else
            {
                [TGModernConversationCompanion dispatchOnMessageQueue:^
                {
                    _needsToReadHistory = true;
                }];
            }
        }
        
        if ((_initialScrollState == nil || _initialScrollState.messageId == 0) && _preferredInitialPositionedMessageId != 0) {
            if (_openPIPLocation == nil) {
                [controller temporaryHighlightMessage:_preferredInitialPositionedMessageId grouped:!_preferredInitialGroupedSingle automatically:true];
            }
            else {
                [controller openPIPSourceLocation:_openPIPLocation];
            }
        }
    }
}

- (void)updateControllerInputText:(NSString *)inputText entities:(NSArray *)entities messageEditingContext:(TGMessageEditingContext *)messageEditingContext
{
    TGModernConversationController *controller = self.controller;
    int32_t currentReplyMessageId = self.pendingReply.peerId != 0 ? 0 : [controller _currentReplyMessageId];
    NSArray *currentForwardMessageDescs = [controller _currentForwardMessageDescs];
    TGConversationScrollState *scrollState = [controller _currentScrollState];
    
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        TGDatabaseMessageDraft *draft = nil;
        if (messageEditingContext == nil && (inputText.length != 0)) {
            draft = [[TGDatabaseMessageDraft alloc] initWithText:inputText entities:entities disableLinkPreview:false replyToMessageId:currentReplyMessageId date:(int32_t)OGRemoteClockTime() effectId:TGPeerIdIsUser(_conversationId) ? [TGMessageEffects pendingEffectIdForPeerId:_conversationId] : 0];
        }
        [TGDatabaseInstance() updatePeerDraftInteractive:_conversationId draft:draft];
         
        [TGDatabaseInstance() storeConversationState:_conversationId messageEditingContext:messageEditingContext forwardMessageDescs:currentForwardMessageDescs scrollState:scrollState];
    } synchronous:false];
}

- (void)_updateNetworkState:(NSString *)stateString delay:(NSTimeInterval)delay
{
    TGDispatchOnMainThread(^
    {
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone)
        {
            if (_networkStatusText == stateString || [_networkStatusText isEqualToString:stateString])
                return;
            _networkStatusText = [stateString copy];
            SSignal *signal = [SSignal single:@true];
            if (delay > 0.0)
                signal = [[[SSignal complete] delay:delay onQueue:[SQueue mainQueue]] then:signal];
            TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
            [_networkStatusDisposable setDisposable:[signal startWithNext:^(__unused id value)
            {
                TGGenericModernConversationCompanion *companion = OGGenericCompanionFromBox(reference);
                [companion.controller setTitleModalProgressStatus:stateString];
            }]];
        }
    });
}

- (void)controllerDidChangeInputText:(NSString *)inputText
{
    if (![self canSendStickers] || TGAppDelegateInstance.stickersSuggestMode == 2) {
        TGModernConversationController *controller = self.controller;
        [controller setInlineStickerList:nil];
        return;
    }
    
    if (![inputText containsSingleEmoji])
    {
        TGModernConversationController *controller = self.controller;
        [controller setInlineStickerList:nil];
    }
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        void (^reset)(void) = ^
        {
            [_stickerPacksDisposable setDisposable:nil];
            TGDispatchOnMainThread(^
            {
                TGModernConversationController *controller = self.controller;
                if ([controller.inputText isEqualToString:inputText])
                    [controller setInlineStickerList:nil];
            });
        };
        if (![inputText containsSingleEmoji])
        {
            reset();
        }
        else
        {
            NSString *keyString = [[inputText emojiArray:true] firstObject];
            
            if (keyString.length > 0)
            {
                TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
                [_stickerPacksDisposable setDisposable:[[[TGStickersSignals stickersForEmojis:@[keyString] includeRemote:TGAppDelegateInstance.stickersSuggestMode == 0 updateRemoteCached:true] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *dictionary)
                {
                    TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                    if (strongSelf != nil)
                    {
                        NSMutableDictionary *result = [dictionary mutableCopy];
                        if ([result[@"emojis"] firstObject] != nil)
                            result[@"documents"] = [result[@"emojis"] firstObject][@"documents"];
                        
                        TGModernConversationController *controller = strongSelf.controller;
                        if ([controller.inputText isEqualToString:inputText])
                            [controller setInlineStickerList:result];
                    }
                }]];
            }
            else
            {
                reset();
            }
        }
    }];
}

#pragma mark -

- (NSString *)_conversationIdPathComponent
{
    if (_conversationIdPathComponent == nil)
        _conversationIdPathComponent = [[NSString alloc] initWithFormat:@"%lld", _conversationId];
    
    return _conversationIdPathComponent;
}

- (NSString *)_sendMessagePathForMessageId:(int32_t)__unused mid
{
    return nil;
}

- (NSString *)_sendMessagePathPrefix
{
    return nil;
}

- (void)subscribeToUpdates
{
    [super subscribeToUpdates];
    
    [ActionStageInstance() watchForPaths:@[
        [[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/conversation", [self _conversationIdPathComponent]],
        [[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messages", [self _conversationIdPathComponent]],
        @"/tg/conversation/*/failmessages",
        [[NSString alloc] initWithFormat:@"/tg/conversationReadApplied/(%@)", [self _conversationIdPathComponent]],
        [[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messagesDeleted", [self _conversationIdPathComponent]],
        [[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messagesChanged", [self _conversationIdPathComponent]],
        [[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messageViews", [self _conversationIdPathComponent]],
        @"/tg/userdatachanges",
        @"/tg/userpresencechanges",
        @"/tg/contactlist",
        @"/as/updateRelativeTimestamps",
        @"downloadManagerStateChanged",
        @"/as/media/imageThumbnailUpdated",
        @"/tg/service/synchronizationstate",
        @"/tg/unreadChatsCount",
        @"/tg/assets/currentWallpaperInfo",
        @"/tg/conversation/historyCleared",
        @"/tg/removedMediasForMessageIds",
        @"/tg/conversation/*/readmessageContents",
        [NSString stringWithFormat:@"/tg/conversation/(%lld)/readmessageContents", _conversationId],
        @"/tg/calls/enabled",
        [NSString stringWithFormat:@"/messagesEditedInConversation/(%lld)", _conversationId],
        [NSString stringWithFormat:@"/tg/peerDraft/%lld", _conversationId],
        [NSString stringWithFormat:@"/tg/peerUnseenMentionCount/%lld", _conversationId],
        [NSString stringWithFormat:@"/tg/conversation/(%lld)/liveLocationsExpired", _conversationId]
    ] watcher:self];
    
    int networkState = [ActionStageInstance() requestActorStateNow:@"/tg/service/updatestate"] ? 1 : 0;
    if ([[TGTelegramNetworking instance] isUpdating])
        networkState |= 1;
    if ([[TGTelegramNetworking instance] isConnecting])
        networkState |= 2;
    if (![[TGTelegramNetworking instance] isNetworkAvailable])
        networkState |= 4;
    
    [self actionStageResourceDispatched:@"/tg/service/synchronizationstate" resource:[[SGraphObjectNode alloc] initWithObject:@(networkState)] arguments:nil];
    
    NSMutableDictionary *actorProgresses = [[NSMutableDictionary alloc] init];
    
    NSArray *sendMessageActions = [ActionStageInstance() rejoinActionsWithGenericPathNow:[ActionStageInstance() genericStringForParametrizedPath:[self _sendMessagePathForMessageId:0]] prefix:[self _sendMessagePathPrefix] watcher:self];
    for (NSString *action in sendMessageActions)
    {
        TGModernSendMessageActor *actor = (TGModernSendMessageActor *)[ActionStageInstance() executingActorWithPath:action];
        if (actor.uploadProgress > -FLT_EPSILON)
        {
            actorProgresses[@(actor.preparedMessage.mid)] = @(actor.uploadProgress);
        }
    }
    
    if (actorProgresses.count != 0)
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            [actorProgresses enumerateKeysAndObjectsUsingBlock:^(NSNumber *nMid, NSNumber *nProgress, __unused BOOL *stop)
            {
                _messageUploadProgress[(int32_t)[nMid intValue]] = [nProgress floatValue];
            }];
            
            [self _updateProgressForItemsInIndexSet:[[NSIndexSet alloc] initWithIndexesInRange:NSMakeRange(0, _items.count)] animated:false];
        }];
    }
}

- (void)_resetProgressForItemsInIndexSet:(NSIndexSet *)indexSet
{
    if (indexSet.count == 0)
        return;
    NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
    [indexSet enumerateIndexesUsingBlock:^(NSUInteger index, __unused BOOL *stop)
    {
        if (index >= _items.count)
            return;
        TGMessageModernConversationItem *item = _items[index];
        _messageUploadProgress.erase(item->_message.mid);
        [updatedIndices addObject:@(index)];
    }];
    TGDispatchOnMainThread(^
    {
        TGModernConversationController *controller = self.controller;
        for (NSNumber *index in updatedIndices)
            [controller updateItemProgressAtIndex:index.unsignedIntegerValue toProgress:-1.0f animated:false];
    });
}

- (void)_updateMessageItemsWithData:(NSArray *)items
{
    bool needsAuthors = _everyMessageNeedsAuthor;
    
    std::vector<int64_t> requiredUsers;
    std::vector<int> requiredUsersItemIndices;
    
    NSMutableArray *requiredChannelPeerIds = [[NSMutableArray alloc] init];
    
    Class TGMessageModernConversationItemClass = [TGMessageModernConversationItem class];
    int index = -1;
    for (id item in items)
    {
        index++;
        
        if ([item isKindOfClass:TGMessageModernConversationItemClass])
        {
            TGMessageModernConversationItem *messageItem = item;
            
            bool didAddToQueue = false;
            bool needsAuthor = needsAuthors;
            
            if (messageItem->_message.mediaAttachments.count != 0)
            {
                for (TGMediaAttachment *attachment in messageItem->_message.mediaAttachments)
                {
                    switch (attachment.type)
                    {
                        case TGForwardedMessageMediaAttachmentType:
                        {
                            int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                            if (TGPeerIdIsChannel(forwardPeerId)) {
                                [requiredChannelPeerIds addObject:@(forwardPeerId)];
                            } else {
                                requiredUsers.push_back(forwardPeerId);
                            }
                            int64_t authorId = ((TGForwardedMessageMediaAttachment *)attachment).forwardAuthorUserId;
                            if (authorId != 0) {
                                requiredUsers.push_back(authorId);
                            }
                            
                            if (!didAddToQueue) {
                                requiredUsersItemIndices.push_back(index);
                                didAddToQueue = true;
                            }
                            
                            break;
                        }
                        case TGReplyMessageMediaAttachmentType:
                        {
                            TGMessage *replyMessage = ((TGReplyMessageMediaAttachment *)attachment).replyMessage;
                            int64_t replyPeerId = replyMessage.fromUid;
                            int64_t replySourcePeerId = ((TGReplyMessageMediaAttachment *)attachment).replyPeerId;
                            if (TGPeerIdIsChannel(replySourcePeerId))
                                [requiredChannelPeerIds addObject:@(replySourcePeerId)];
                            
                            if (TGPeerIdIsChannel(replyMessage.cid) && TGMessageSortKeySpace(replyMessage.sortKey) == TGMessageSpaceImportant) {
                                replyPeerId = replyMessage.cid;
                            }
                            
                            for (TGMediaAttachment *attachment in replyMessage.mediaAttachments)
                            {
                                if (attachment.type == TGForwardedMessageMediaAttachmentType)
                                {
                                    int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                                    if (TGPeerIdIsChannel(forwardPeerId)) {
                                        [requiredChannelPeerIds addObject:@(forwardPeerId)];
                                    } else {
                                        requiredUsers.push_back(forwardPeerId);
                                    }
                                    break;
                                }
                            }
                            
                            if (TGPeerIdIsChannel(replyPeerId)) {
                                [requiredChannelPeerIds addObject:@(replyPeerId)];
                            } else {
                                requiredUsers.push_back(replyPeerId);
                            }
                            
                            if (!didAddToQueue)
                            {
                                requiredUsersItemIndices.push_back(index);
                                didAddToQueue = true;
                            }
                            
                            break;
                        }
                        case TGContactMediaAttachmentType:
                        {
                            if (((TGContactMediaAttachment *)attachment).uid != 0)
                                requiredUsers.push_back(((TGContactMediaAttachment *)attachment).uid);
                            
                            if (!didAddToQueue)
                            {
                                requiredUsersItemIndices.push_back(index);
                                didAddToQueue = true;
                            }
                            
                            break;
                        }
                        case TGActionMediaAttachmentType:
                        {
                            switch (((TGActionMediaAttachment *)attachment).actionType)
                            {
                                case TGMessageActionChatAddMember:
                                case TGMessageActionChatDeleteMember:
                                case TGMessageActionChannelInviter:
                                case TGMessageActionCustom:
                                case TGMessageActionInviteToGroupCall:
                                {
                                    needsAuthor = true;
                                    
                                    NSArray *uids = ((TGActionMediaAttachment *)attachment).actionData[@"uids"];
                                    if (uids != nil) {
                                        for (NSNumber *nUid in uids) {
                                            requiredUsers.push_back([nUid longLongValue]);
                                            
                                            if (!didAddToQueue) {
                                                requiredUsersItemIndices.push_back(index);
                                                didAddToQueue = true;
                                            }
                                        }
                                    } else {
                                        int64_t uid = [((TGActionMediaAttachment *)attachment).actionData[@"uid"] longLongValue];
                                        if (uid != 0)
                                        {
                                            requiredUsers.push_back(uid);
                                            
                                            if (!didAddToQueue)
                                            {
                                                requiredUsersItemIndices.push_back(index);
                                                didAddToQueue = true;
                                            }
                                        }
                                    }
                                    
                                    break;
                                }
                                case TGMessageActionChatEditTitle:
                                case TGMessageActionCreateChat:
                                case TGMessageActionChannelCreated:
                                case TGMessageActionCreateBroadcastList:
                                case TGMessageActionChatEditPhoto:
                                case TGMessageActionContactRegistered:
                                case TGMessageActionUserChangedPhoto:
                                case TGMessageActionEncryptedChatMessageLifetime:
                                case TGMessageActionEncryptedChatScreenshot:
                                case TGMessageActionEncryptedChatMessageScreenshot:
                                case TGMessageActionGameScore:
                                case TGMessageActionCommunityChanged:
                                case TGMessageActionPhoneCall:
                                case TGMessageActionPaidMessagesRefunded:
                                case TGMessageActionPaidMessagesPrice:
                                case TGMessageActionNoPaidMessagesTokenUsed:
                                case TGMessageActionPollAnswerAdded:
                                case TGMessageActionPollAnswerRemoved:
                                case TGMessageActionCopyProtectionToggle:
                                case TGMessageActionCopyProtectionRequest:
                                case TGMessageActionTodoCompletions:
                                case TGMessageActionTodoTasksAppended:
                                case TGMessageActionGiveawayLaunched:
                                case TGMessageActionGiveawayFinished:
                                case TGMessageActionChatThemeChanged:
                                case TGMessageActionChatWallpaperChanged:
                                case TGMessageActionSuggestedPostApproval:
                                case TGMessageActionSuggestedPostSuccess:
                                case TGMessageActionSuggestedPostRefund:
                                case TGMessageActionSuggestedPhoto:
                                case TGMessageActionGroupCall:
                                case TGMessageActionGroupCallScheduled:
                                {
                                    needsAuthor = true;
                                    break;
                                }
                                case TGMessageActionSecureValuesSent:
                                {
                                    requiredUsers.push_back(messageItem->_message.toUid);
                                    
                                    if (!didAddToQueue) {
                                        requiredUsersItemIndices.push_back(index);
                                        didAddToQueue = true;
                                    }
                                }
                                    break;
                                default:
                                    break;
                            }
                            break;
                        }
                        case TGViaUserAttachmentType:
                        {
                            int64_t userId = ((TGViaUserAttachment *)attachment).userId;
                                if (userId != 0) {
                                requiredUsers.push_back(userId);
                                
                                if (!didAddToQueue) {
                                    requiredUsersItemIndices.push_back(index);
                                    didAddToQueue = true;
                                }
                            }
                            
                            break;
                        }
                        
                        default:
                            break;
                    }
                }
            }
            
            if (needsAuthor && messageItem->_author == nil)
            {
                int64_t peerId = messageItem->_message.fromUid;
                if (peerId != 0)
                {
                    if (TGPeerIdIsChannel(peerId)) {
                        [requiredChannelPeerIds addObject:@(peerId)];
                    } else {
                        requiredUsers.push_back(peerId);
                    }
                    requiredUsersItemIndices.push_back(index);
                    didAddToQueue = true;
                }
            }
        }
    }
    
    std::tr1::shared_ptr<std::map<int64_t, TGUser *> > pUsers = [TGDatabaseInstance() loadUsers:requiredUsers];
    NSDictionary *channels = requiredChannelPeerIds.count == 0 ? nil : [TGDatabaseInstance() loadChannels:requiredChannelPeerIds];
    
    for (int itemIndex : requiredUsersItemIndices)
    {
        TGMessageModernConversationItem *messageItem = items[itemIndex];
        auto it = pUsers->end();
        
        bool needsAuthor = needsAuthors;
        
        if (messageItem->_message.mediaAttachments.count != 0)
        {
            NSMutableArray *additionalUsers = [[NSMutableArray alloc] initWithCapacity:1];
            NSMutableArray *additionalConversations = [[NSMutableArray alloc] init];
            
            for (TGMediaAttachment *attachment in messageItem->_message.mediaAttachments)
            {
                switch (attachment.type)
                {
                    case TGForwardedMessageMediaAttachmentType:
                    {
                        int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                        if (TGPeerIdIsChannel(forwardPeerId)) {
                            TGConversation *conversation = channels[@(forwardPeerId)];
                            if (conversation != nil) {
                                [additionalConversations addObject:conversation];
                            }
                        } else {
                            it = pUsers->find(forwardPeerId);
                            if (it != pUsers->end())
                                [additionalUsers addObject:it->second];
                        }
                        int64_t authorId = ((TGForwardedMessageMediaAttachment *)attachment).forwardAuthorUserId;
                        if (authorId != 0) {
                            it = pUsers->find(authorId);
                            if (it != pUsers->end())
                                [additionalUsers addObject:it->second];
                        }
                        break;
                    }
                    case TGReplyMessageMediaAttachmentType:
                    {
                        TGMessage *replyMessage = ((TGReplyMessageMediaAttachment *)attachment).replyMessage;
                        int64_t replyPeerId = replyMessage.fromUid;
                        TGConversation *replySourceConversation = channels[@(((TGReplyMessageMediaAttachment *)attachment).replyPeerId)];
                        if (replySourceConversation != nil)
                            [additionalConversations addObject:replySourceConversation];
                        
                        if (TGPeerIdIsChannel(replyMessage.cid) && TGMessageSortKeySpace(replyMessage.sortKey) == TGMessageSpaceImportant) {
                            replyPeerId = replyMessage.cid;
                        }
                        
                        if (TGPeerIdIsChannel(replyPeerId)) {
                            TGConversation *conversation = channels[@(replyPeerId)];
                            if (conversation != nil) {
                                [additionalConversations addObject:conversation];
                            }
                        } else {
                            it = pUsers->find(replyPeerId);
                            if (it != pUsers->end())
                                [additionalUsers addObject:it->second];
                        }
                        
                        for (TGMediaAttachment *attachment in replyMessage.mediaAttachments)
                        {
                            if (attachment.type == TGForwardedMessageMediaAttachmentType)
                            {
                                int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                                if (TGPeerIdIsChannel(forwardPeerId)) {
                                    TGConversation *conversation = channels[@(forwardPeerId)];
                                    if (conversation != nil) {
                                        [additionalConversations addObject:conversation];
                                    }
                                } else {
                                    it = pUsers->find(forwardPeerId);
                                    if (it != pUsers->end())
                                        [additionalUsers addObject:it->second];
                                }
                                break;
                            }
                        }
                        break;
                    }
                    case TGContactMediaAttachmentType:
                    {
                        int64_t contactUid = ((TGContactMediaAttachment *)attachment).uid;
                        if (contactUid == 0)
                        {
                            TGUser *contactUser = [[TGUser alloc] init];
                            contactUser.firstName = ((TGContactMediaAttachment *)attachment).firstName;
                            contactUser.lastName = ((TGContactMediaAttachment *)attachment).lastName;
                            contactUser.phoneNumber = ((TGContactMediaAttachment *)attachment).phoneNumber;
                            [additionalUsers addObject:contactUser];
                        }
                        else
                        {
                            TGUser *contactUser = [[TGUser alloc] init];
                            contactUser.firstName = ((TGContactMediaAttachment *)attachment).firstName;
                            contactUser.lastName = ((TGContactMediaAttachment *)attachment).lastName;
                            contactUser.phoneNumber = ((TGContactMediaAttachment *)attachment).phoneNumber;
                            contactUser.uid = contactUid;
                            
                            it = pUsers->find(contactUid);
                            if (it != pUsers->end())
                            {
                                contactUser.photoUrlSmall = it->second.photoUrlSmall;
                                contactUser.photoFileReferenceSmall = it->second.photoFileReferenceSmall;
                                contactUser.photoUrlMedium = it->second.photoUrlMedium;
                                contactUser.photoUrlBig = it->second.photoUrlBig;
                                contactUser.photoFileReferenceBig = it->second.photoFileReferenceBig;
                            }
                            
                            [additionalUsers addObject:contactUser];
                        }
                        
                        break;
                    }
                    case TGActionMediaAttachmentType:
                    {
                        switch (((TGActionMediaAttachment *)attachment).actionType)
                        {
                            case TGMessageActionChatAddMember:
                            case TGMessageActionChatDeleteMember:
                            case TGMessageActionChannelInviter:
                            case TGMessageActionCustom:
                            case TGMessageActionInviteToGroupCall:
                            {
                                needsAuthor = true;
                                
                                NSArray *uids = ((TGActionMediaAttachment *)attachment).actionData[@"uids"];
                                if (uids != nil) {
                                    for (NSNumber *nUid in uids) {
                                        it = pUsers->find([nUid longLongValue]);
                                        if (it != pUsers->end()) {
                                            [additionalUsers addObject:it->second];
                                        }
                                    }
                                }
                                
                                int64_t uid = [((TGActionMediaAttachment *)attachment).actionData[@"uid"] longLongValue];
                                it = pUsers->find(uid);
                                if (it != pUsers->end())
                                    [additionalUsers addObject:it->second];
                                break;
                            }
                            case TGMessageActionChatEditTitle:
                            case TGMessageActionChannelCreated:
                            case TGMessageActionCreateChat:
                            case TGMessageActionCreateBroadcastList:
                            case TGMessageActionChatEditPhoto:
                            case TGMessageActionContactRegistered:
                            case TGMessageActionUserChangedPhoto:
                            case TGMessageActionEncryptedChatMessageLifetime:
                            case TGMessageActionEncryptedChatScreenshot:
                            case TGMessageActionEncryptedChatMessageScreenshot:
                            case TGMessageActionGameScore:
                            case TGMessageActionCommunityChanged:
                            case TGMessageActionPaidMessagesRefunded:
                            case TGMessageActionPaidMessagesPrice:
                            case TGMessageActionNoPaidMessagesTokenUsed:
                            case TGMessageActionPollAnswerAdded:
                            case TGMessageActionPollAnswerRemoved:
                            case TGMessageActionCopyProtectionToggle:
                            case TGMessageActionCopyProtectionRequest:
                            case TGMessageActionTodoCompletions:
                            case TGMessageActionTodoTasksAppended:
                            case TGMessageActionGiveawayLaunched:
                            case TGMessageActionGiveawayFinished:
                            case TGMessageActionChatThemeChanged:
                            case TGMessageActionChatWallpaperChanged:
                            case TGMessageActionSuggestedPostApproval:
                            case TGMessageActionSuggestedPostSuccess:
                            case TGMessageActionSuggestedPostRefund:
                            case TGMessageActionSuggestedPhoto:
                            case TGMessageActionGroupCall:
                            case TGMessageActionGroupCallScheduled:
                            {
                                needsAuthor = true;
                                break;
                            }
                            case TGMessageActionSecureValuesSent:
                            {
                                it = pUsers->find(messageItem->_message.toUid);
                                if (it != pUsers->end()) {
                                    [additionalUsers addObject:it->second];
                                }
                            }
                                break;
                            default:
                                break;
                        }
                        break;
                    }
                    case TGViaUserAttachmentType:
                    {
                        int64_t userId = ((TGViaUserAttachment *)attachment).userId;
                        if (userId != 0) {
                            it = pUsers->find(userId);
                            if (it != pUsers->end()) {
                                [additionalUsers addObject:it->second];
                            }
                        }
                        break;
                    }
                    default:
                        break;
                }
            }
        
            if (additionalUsers.count != 0)
                messageItem->_additionalUsers = additionalUsers;
            if (additionalConversations.count != 0)
                messageItem->_additionalConversations = additionalConversations;
        }
        
        if (needsAuthor && messageItem->_message.fromUid != 0)
        {
            if (TGPeerIdIsUser(messageItem->_message.fromUid))
            {
                int64_t authorKey = messageItem->_message.fromUid;
                it = pUsers->find(authorKey);
                if (it == pUsers->end())
                {
                    TGUser *storedAuthor = [TGDatabaseInstance() loadUser:authorKey];
                    if (storedAuthor == nil && _conversationId == -6284210382LL)
                        TGLog(@"AUTHOR missing peer=%lld mid=%d from=%lld", _conversationId, messageItem->_message.mid, authorKey);
                    if (storedAuthor != nil)
                        messageItem->_author = storedAuthor;
                }
                else
                    messageItem->_author = it->second;
            }
            else if (TGPeerIdIsChannel(messageItem->_message.fromUid))
            {
                id channelAuthor = channels[@(messageItem->_message.fromUid)];
                if (channelAuthor)
                    messageItem->_author = channelAuthor;
            }
        }
    }
}

- (TGMessageModernConversationItem *)_updateMediaStatusData:(TGMessageModernConversationItem *)item
{
    static NSFileManager *fileManager = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        fileManager = [[NSFileManager alloc] init];
    });
    
    if (item->_message.mediaAttachments.count != 0)
    {
        for (TGMediaAttachment *attachment in item->_message.mediaAttachments)
        {
            switch (attachment.type)
            {
                case TGImageMediaAttachmentType:
                {
                    static TGCache *cache = nil;
                    
                    static dispatch_once_t onceToken;
                    dispatch_once(&onceToken, ^
                    {
                        cache = [TGRemoteImageView sharedCache];
                    });
                    
                    TGImageMediaAttachment *imageAttachment = (TGImageMediaAttachment *)attachment;
                    
                    NSString *url = [imageAttachment.imageInfo closestImageUrlWithSize:(CGSizeMake(1136, 1136)) resultingSize:NULL pickLargest:true];
                    
                    bool imageDownloaded = false;
                    
                    if ([url hasPrefix:@"http://"] || [url hasPrefix:@"https://"])
                    {
                        imageDownloaded = [[[TGMediaStoreContext instance] temporaryFilesCache] containsValueForKey:[url dataUsingEncoding:NSUTF8StringEncoding]];
                    }
                    else
                    {
                        if (imageAttachment.imageId != 0)
                        {
                            NSString *path = [TGPreparedRemoteImageMessage filePathForRemoteImageId:imageAttachment.imageId];
                            imageDownloaded = [fileManager fileExistsAtPath:path];
                        }
                        
                        if (!imageDownloaded)
                        {
                            NSString *path = [cache pathForCachedData:url];
                            if (path != nil)
                            {
                                imageDownloaded = ([url hasPrefix:@"upload/"] || [url hasPrefix:@"file://"]) ? true : [fileManager fileExistsAtPath:path];
                            }
                        }
                    }
                    
                    if (item->_mediaAvailabilityStatus != imageDownloaded)
                    {
                        TGMessageModernConversationItem *updatedItem = [item copy];
                        updatedItem->_mediaAvailabilityStatus = imageDownloaded;
                        return updatedItem;
                    }
                    
                    break;
                }
                case TGVideoMediaAttachmentType:
                {
                    TGVideoMediaAttachment *videoAttachment = (TGVideoMediaAttachment *)attachment;
                    
                    NSString *url = [videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL];
                    bool videoDownloaded = [TGVideoDownloadActor isVideoDownloaded:fileManager url:url];
                    
                    if (item->_mediaAvailabilityStatus != videoDownloaded)
                    {
                        TGMessageModernConversationItem *updatedItem = [item copy];
                        updatedItem->_mediaAvailabilityStatus = videoDownloaded;
                        return updatedItem;
                    }
                    
                    break;
                }
                case TGDocumentMediaAttachmentType:
                case TGWebPageMediaAttachmentType:
                case TGGameAttachmentType:
                {
                    TGDocumentMediaAttachment *documentAttachment = nil;
                    TGImageMediaAttachment *imageAttachment = nil;
                    
                    if (attachment.type == TGDocumentMediaAttachmentType) {
                        documentAttachment = (TGDocumentMediaAttachment *)attachment;
                    } else if (attachment.type == TGWebPageMediaAttachmentType) {
                        documentAttachment = ((TGWebPageMediaAttachment *)attachment).document;
                        imageAttachment = ((TGWebPageMediaAttachment *)attachment).photo;
                    } else if (attachment.type == TGGameAttachmentType) {
                        documentAttachment = ((TGGameMediaAttachment *)attachment).document;
                        imageAttachment = ((TGGameMediaAttachment *)attachment).photo;
                    } else if (attachment.type == TGInvoiceMediaAttachmentType) {
                        imageAttachment = [((TGInvoiceMediaAttachment *)attachment) webpage].photo;
                    }
                    
                    bool fileDownloaded = true;
                    
                    if (documentAttachment != nil) {
                        if (documentAttachment.localDocumentId != 0)
                        {
                            NSString *documentPath = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:documentAttachment.localDocumentId version:documentAttachment.version] stringByAppendingPathComponent:[documentAttachment safeFileName]];
                            fileDownloaded = [[NSFileManager defaultManager] fileExistsAtPath:documentPath];
                        }
                        else
                        {
                            NSString *documentPath = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:documentAttachment.documentId version:documentAttachment.version] stringByAppendingPathComponent:[documentAttachment safeFileName]];
                            fileDownloaded = [[NSFileManager defaultManager] fileExistsAtPath:documentPath];
                        }
                    } else if (imageAttachment != nil) {
                        static TGCache *cache = nil;
                        
                        static dispatch_once_t onceToken;
                        dispatch_once(&onceToken, ^
                        {
                            cache = [TGRemoteImageView sharedCache];
                        });
                        
                        NSString *url = [imageAttachment.imageInfo closestImageUrlWithSize:(CGSizeMake(1136, 1136)) resultingSize:NULL pickLargest:true];
                        
                        if ([url hasPrefix:@"http://"] || [url hasPrefix:@"https://"])
                        {
                            fileDownloaded = [[[TGMediaStoreContext instance] temporaryFilesCache] containsValueForKey:[url dataUsingEncoding:NSUTF8StringEncoding]];
                        }
                        else
                        {
                            if (imageAttachment.imageId != 0)
                            {
                                NSString *path = [TGPreparedRemoteImageMessage filePathForRemoteImageId:imageAttachment.imageId];
                                fileDownloaded = [fileManager fileExistsAtPath:path];
                            }
                            
                            if (!fileDownloaded)
                            {
                                NSString *path = [cache pathForCachedData:url];
                                if (path != nil)
                                {
                                    fileDownloaded = ([url hasPrefix:@"upload/"] || [url hasPrefix:@"file://"]) ? true : [fileManager fileExistsAtPath:path];
                                }
                            }
                        }
                    }
                    
                    if (item->_mediaAvailabilityStatus != fileDownloaded)
                    {
                        TGMessageModernConversationItem *updatedItem = [item copy];
                        updatedItem->_mediaAvailabilityStatus = fileDownloaded;
                        return updatedItem;
                    }
                    
                    break;
                }
                case TGAudioMediaAttachmentType:
                {
                    TGAudioMediaAttachment *audioAttachment = (TGAudioMediaAttachment *)attachment;
                    
                    bool audioDownloaded = false;
                    if (audioAttachment.localAudioId != 0)
                    {
                        NSString *audioPath = [TGAudioMediaAttachment localAudioFilePathForLocalAudioId:audioAttachment.localAudioId];
                        audioDownloaded = [[NSFileManager defaultManager] fileExistsAtPath:audioPath];
                    }
                    else
                    {
                        NSString *audioPath = [TGAudioMediaAttachment localAudioFilePathForRemoteAudioId:audioAttachment.audioId];
                        audioDownloaded = [[NSFileManager defaultManager] fileExistsAtPath:audioPath];
                    }
                    
                    if (item->_mediaAvailabilityStatus != audioDownloaded)
                    {
                        TGMessageModernConversationItem *updatedItem = [item copy];
                        updatedItem->_mediaAvailabilityStatus = audioDownloaded;
                        return updatedItem;
                    }
                    
                    break;
                }
                case TGContactMediaAttachmentType:
                {
                    TGContactMediaAttachment *contactAttachment = (TGContactMediaAttachment *)attachment;
                    bool isContact = (contactAttachment.uid != 0 && [TGDatabaseInstance() uidIsRemoteContact:contactAttachment.uid]) || [TGDatabaseInstance() phonebookContactByPhoneId:phoneMatchHash(contactAttachment.phoneNumber)] != nil;
                    
                    if (item->_mediaAvailabilityStatus != isContact)
                    {
                        TGMessageModernConversationItem *updatedItem = [item copy];
                        updatedItem->_mediaAvailabilityStatus = isContact;
                        return updatedItem;
                    }
                    
                    break;
                }
                default:
                    break;
            }
        }
    }
    
    return nil;
}

- (void)_updateImportantMediaStatusDataInplace:(TGMessageModernConversationItem *)item
{
    if (item->_message.mediaAttachments.count != 0)
    {
        for (TGMediaAttachment *attachment in item->_message.mediaAttachments)
        {
            switch (attachment.type)
            {
                case TGContactMediaAttachmentType:
                {
                    TGContactMediaAttachment *contactAttachment = (TGContactMediaAttachment *)attachment;
                    bool isContact = (contactAttachment.uid != 0 && [TGDatabaseInstance() uidIsRemoteContact:contactAttachment.uid]) || [TGDatabaseInstance() phonebookContactByPhoneId:phoneMatchHash(contactAttachment.phoneNumber)] != nil;
                    
                    if (item->_mediaAvailabilityStatus != isContact)
                    {
                        TGMessageModernConversationItem *updatedItem = [item copy];
                        updatedItem->_mediaAvailabilityStatus = isContact;
                        
                        [item updateToItem:updatedItem viewStorage:nil sizeChanged:NULL delayAvailability:false containerSize:CGSizeZero];
                    }
                    
                    break;
                }
                default:
                    break;
            }
        }
    }
}

#pragma mark -

static TGMessageEntity *OGEntityWithRange(TGMessageEntity *entity, NSRange range)
{
    if ([entity isKindOfClass:[TGMessageEntityTextUrl class]])
    {
        TGMessageEntityTextUrl *linkEntity = (TGMessageEntityTextUrl *)entity;
        return [[TGMessageEntityTextUrl alloc] initWithRange:range url:linkEntity.url];
    }
    if ([entity isKindOfClass:[TGMessageEntityPre class]])
    {
        TGMessageEntityPre *preEntity = (TGMessageEntityPre *)entity;
        return [[TGMessageEntityPre alloc] initWithRange:range language:preEntity.language];
    }
    if ([entity isKindOfClass:[TGMessageEntityMentionName class]])
    {
        TGMessageEntityMentionName *nameEntity = (TGMessageEntityMentionName *)entity;
        return [[TGMessageEntityMentionName alloc] initWithRange:range userId:nameEntity.userId];
    }

    NSArray *rangeOnlyClasses = @[ [TGMessageEntityBold class], [TGMessageEntityBotCommand class], [TGMessageEntityCashtag class], [TGMessageEntityCode class], [TGMessageEntityEmail class], [TGMessageEntityHashtag class], [TGMessageEntityItalic class], [TGMessageEntityMention class], [TGMessageEntityPhone class], [TGMessageEntityUrl class] ];
    for (Class entityClass in rangeOnlyClasses)
    {
        if ([entity isKindOfClass:entityClass])
            return [[entityClass alloc] initWithRange:range];
    }
    return nil;
}

static NSArray *OGEntitiesClippedToPart(NSArray *entities, NSRange part)
{
    NSMutableArray *clipped = [[NSMutableArray alloc] init];
    for (TGMessageEntity *sourceEntity in entities)
    {
        NSUInteger clipStart = MAX(sourceEntity.range.location, part.location);
        NSUInteger clipEnd = MIN(NSMaxRange(sourceEntity.range), NSMaxRange(part));
        if (clipEnd <= clipStart)
            continue;

        TGMessageEntity *clippedEntity = OGEntityWithRange(sourceEntity, NSMakeRange(clipStart - part.location, clipEnd - clipStart));
        if (clippedEntity != nil)
            [clipped addObject:clippedEntity];
    }
    return clipped.count == 0 ? nil : clipped;
}

- (void)controllerWantsToSendTextMessage:(NSString *)text entities:(NSArray *)entities asReplyToMessageId:(int32_t)replyMessageId withAttachedMessages:(NSArray *)withAttachedMessages completeGroups:(NSSet *)completeGroups disableLinkPreviews:(bool)disableLinkPreviews botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (botContextResult == nil && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesNoLinkPreview])
        disableLinkPreviews = true;
    if (botContextResult == nil && text.length != 0 && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesCleanLinks])
    {
        NSArray *cleanedEntities = nil;
        text = [TGOnegramLinkCleaner cleanText:text entities:entities resultEntities:&cleanedEntities];
        entities = cleanedEntities;
    }
#if OG_PLUGINS_AVAILABLE
    if (botContextResult == nil)
    {
        [TGPluginHost processOutgoingText:text entities:entities peerId:_conversationId replyMessageId:replyMessageId disableLinkPreviews:disableLinkPreviews completion:^(NSString *resultText, NSArray *resultEntities, int32_t resultReply, bool resultPreviews, bool cancelled)
        {
            if (cancelled)
            {
                @synchronized (self)
                {
                    if (self.pendingReply == nil)
                        self.pendingReply = pendingReply;
                }
                return;
            }
            [self _sendTextMessageAfterPlugins:resultText entities:resultEntities asReplyToMessageId:resultReply withAttachedMessages:withAttachedMessages completeGroups:completeGroups disableLinkPreviews:resultPreviews botContextResult:botContextResult botReplyMarkup:botReplyMarkup pendingReply:pendingReply];
        }];
        return;
    }
#endif
    [self _sendTextMessageAfterPlugins:text entities:entities asReplyToMessageId:replyMessageId withAttachedMessages:withAttachedMessages completeGroups:completeGroups disableLinkPreviews:disableLinkPreviews botContextResult:botContextResult botReplyMarkup:botReplyMarkup pendingReply:pendingReply];
}

- (void)_sendTextMessageAfterPlugins:(NSString *)text entities:(NSArray *)entities asReplyToMessageId:(int32_t)replyMessageId withAttachedMessages:(NSArray *)withAttachedMessages completeGroups:(NSSet *)completeGroups disableLinkPreviews:(bool)disableLinkPreviews botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup pendingReply:(TGPendingReply *)pendingReply
{
    static const NSInteger messagePartLimit = 4096;
    NSMutableArray *preparedMessages = [[NSMutableArray alloc] init];
    TGMessage *replyMessage = nil;
    if (replyMessageId != 0)
        replyMessage = [self _replyMessageForMessageId:replyMessageId];
    
    TGReplyMarkupAttachment *replyMarkup = nil;
    if (botReplyMarkup != nil) {
        replyMarkup = [[TGReplyMarkupAttachment alloc] init];
        replyMarkup.replyMarkup = botReplyMarkup;
    }
    
    TGWebPageMediaAttachment *parsedWebpage = nil;
    if ([self canAttachLinkPreviews] && !disableLinkPreviews && [self allowExternalContent] && ([self allowMessageForwarding] || TGAppDelegateInstance.allowSecretWebpages))
    {
        NSString *webpageLink = [TGModernConversationInputTextPanel linkCandidateInText:text];
        if (webpageLink != nil) {
            parsedWebpage = [TGUpdateStateRequestBuilder webPageWithLink:webpageLink];
            if (parsedWebpage == nil && [self encryptUploads]) {
                parsedWebpage = [[TGWebPageMediaAttachment alloc] init];
                int64_t randomId = 0;
                arc4random_buf(&randomId, 8);
                parsedWebpage.webPageLocalId = randomId;
                parsedWebpage.url = webpageLink;
            }
        }
    }
    
    if (entities.count == 0) {
        text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    
    NSString *diceEmoji = botContextResult == nil && entities.count == 0 && !TGPeerIdIsSecretChat(_conversationId) && [self canSendStickers] ? [TGDiceStore sendableEmojiForText:text] : nil;
    if (diceEmoji != nil)
    {
        [preparedMessages addObject:[[TGPreparedStructuredMediaMessage alloc] initWithAttachment:[[TGDiceMediaAttachment alloc] initWithEmoji:diceEmoji value:0] replyMessage:replyMessage replyMarkup:replyMarkup]];
    }
    else if (text.length != 0)
    {
        if (text.length <= messagePartLimit)
        {
            NSString *resultingText = text;
            NSArray *parsedEntities = entities == nil ? [TGMessage entitiesForMarkedUpText:text resultingText:&resultingText] : entities;
            TGPreparedTextMessage *preparedMessage = [[TGPreparedTextMessage alloc] initWithText:resultingText replyMessage:replyMessage disableLinkPreviews:disableLinkPreviews parsedWebpage:parsedWebpage entities:parsedEntities botContextResult:botContextResult replyMarkup:replyMarkup];
            preparedMessage.messageLifetime = [self messageLifetime];
            [preparedMessages addObject:preparedMessage];
        }
        else
        {
            for (NSValue *rangeValue in [TGSendMessageSignals messagePartRangesForText:text])
            {
                NSRange chunkRange = [rangeValue rangeValue];
                NSUInteger i = preparedMessages.count;
                NSString *chunkText = [text substringWithRange:chunkRange];
                if (chunkText.length != 0)
                {
                    NSString *resultingText = chunkText;
                    NSArray *parsedEntities = entities == nil ? [TGMessage entitiesForMarkedUpText:chunkText resultingText:&resultingText] : OGEntitiesClippedToPart(entities, chunkRange);
                    TGPreparedTextMessage *preparedMessage = [[TGPreparedTextMessage alloc] initWithText:resultingText replyMessage:replyMessage disableLinkPreviews:disableLinkPreviews parsedWebpage:i == 0 ? parsedWebpage : nil entities:parsedEntities botContextResult:i == 0 ? botContextResult : nil replyMarkup:i == 0 ? replyMarkup : nil];
                    preparedMessage.messageLifetime = [self messageLifetime];
                    [preparedMessages addObject:preparedMessage];
                }
            }
        }
    }
    
    TGModernConversationController *controller = self.controller;
    [controller setEnableSendButton:false];
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        if (withAttachedMessages.count != 0 && completeGroups.count == 0)
        {
            [preparedMessages addObjectsFromArray:[self _createPreparedForwardMessagesFromMessages:withAttachedMessages]];
        }
        
        [self _sendPreparedMessages:preparedMessages automaticallyAddToList:true withIntent:TGSendMessageIntentSendText pendingReply:pendingReply];
        
        
        [TGDatabaseInstance() updatePeerDraftInteractive:_conversationId draft:nil];
        [TGDatabaseInstance() storeConversationState:_conversationId messageEditingContext:nil forwardMessageDescs:@[] scrollState:nil];
        
        TGDispatchOnMainThread(^
        {
            [TGRecentHashtagsSignal addRecentHashtagsFromText:text space:TGHashtagSpaceEntered];
        });
        
        if (withAttachedMessages.count != 0 && completeGroups.count > 0)
        {
            NSMutableArray *batches = [[NSMutableArray alloc] init];
            NSUInteger i = 0;
            int64_t currentGroupedId = 0;
            int64_t currentPeerId = 0;
            NSMutableDictionary *accessHashes = [[NSMutableDictionary alloc] init];
            for (TGMessage *message in withAttachedMessages)
            {
                int64_t peerId = message.cid;
                NSNumber *cachedAccessHash = accessHashes[@(peerId)];
                if (cachedAccessHash == nil) {
                    cachedAccessHash = @([TGDatabaseInstance() loadConversationWithId:peerId].accessHash);
                    accessHashes[@(peerId)] = cachedAccessHash;
                }
                int64_t accessHash = cachedAccessHash.longLongValue;
                int64_t groupedId = 0;
                if (message.groupedId != 0 && [completeGroups containsObject:@(message.groupedId)])
                    groupedId = message.groupedId;
                
                if ((groupedId != currentGroupedId || currentPeerId != peerId) && batches.count > 0)
                    i++;
                
                currentPeerId = peerId;
                currentGroupedId = groupedId;
                
                NSMutableArray *batch = nil;
                if (batches.count > i)
                {
                    batch = batches[i][@"items"];
                }
                else
                {
                    batch = [[NSMutableArray alloc] init];
                    NSDictionary *batchDict = @{@"items": batch, @"peerId": @(peerId), @"accessHash": @(accessHash), @"grouped": @(currentGroupedId != 0)};
                    [batches addObject:batchDict];
                }
                
                [batch addObject:@(message.mid)];
            }
            
            TGForwardOptions *forwardOptions = [TGForwardOptions optionsForMessage:withAttachedMessages[0]];
            SSignal *signal = [SSignal complete];
            for (NSDictionary *batch in batches)
            {
                bool grouped = [batch[@"grouped"] boolValue];
                NSNumber *peerValue = batch[@"peerId"];
                NSNumber *accessHashValue = batch[@"accessHash"];
                int64_t fromPeerId = [peerValue longLongValue];
                int64_t fromPeerAccessHash = [accessHashValue longLongValue];
                signal = [signal then:[[TGSendMessageSignals forwardMessagesWithMessageIds:batch[@"items"] toPeerIds:@[@([self conversationId])] fromPeerId:fromPeerId fromPeerAccessHash:fromPeerAccessHash grouped:grouped options:forwardOptions] catch:^SSignal *(__unused id error)
                {
                    return [SSignal complete];
                }]];
            }
            [signal startWithNext:nil];
        }
    }];
}

- (void)controllerWantsToSendMapWithLatitude:(double)latitude longitude:(double)longitude venue:(TGVenueAttachment *)venue period:(int32_t)period asReplyToMessageId:(int32_t)replyMessageId botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        
        TGPreparedMapMessage *preparedMessage = [[TGPreparedMapMessage alloc] initWithLatitude:latitude longitude:longitude venue:venue period:period replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
        preparedMessage.botContextResult = botContextResult;
        preparedMessage.messageLifetime = [self messageLifetime];
        [self _sendPreparedMessages:@[preparedMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (NSURL *)fileUrlForDocumentMedia:(TGDocumentMediaAttachment *)documentMedia
{
    if (documentMedia.localDocumentId != 0)
    {
        NSString *path = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:documentMedia.localDocumentId version:documentMedia.version] stringByAppendingPathComponent:documentMedia.safeFileName];
        return [NSURL fileURLWithPath:path];
    }
    
    NSString *path = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:documentMedia.documentId version:documentMedia.version] stringByAppendingPathComponent:documentMedia.safeFileName];
    return [NSURL fileURLWithPath:path];
}

- (NSDictionary *)imageDescriptionFromImage:(UIImage *)image stickers:(NSArray *)stickers caption:(NSString *)caption entities:(NSArray *)entities optionalAssetUrl:(NSString *)assetUrl allowRemoteCache:(bool)allowRemoteCache timer:(int32_t)timer
{
    if (image == nil)
        return nil;
    
    if (timer > 0) {
        allowRemoteCache = false;
    }
    
    NSDictionary *serverData = [self _shouldCacheRemoteAssetUris] ? [TGImageDownloadActor serverMediaDataForAssetUrl:assetUrl] : nil;
    if (serverData != nil && allowRemoteCache)
    {
        if ([serverData objectForKey:@"imageId"] != nil && [serverData objectForKey:@"imageAttachment"] != nil)
        {
            TGImageMediaAttachment *imageAttachment = [serverData objectForKey:@"imageAttachment"];
            if (imageAttachment != nil && imageAttachment.imageInfo != nil)
            {
                NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@
                {
                    @"imageId": @(imageAttachment.imageId),
                    @"accessHash": @(imageAttachment.accessHash),
                    @"imageInfo": imageAttachment.imageInfo
                }];
                
                if (caption != nil) {
                    dict[@"caption"] = caption;
                    
                    if (entities.count != 0)
                        dict[@"entities"] = entities;
                } else {
                    [dict removeObjectForKey:@"caption"];
                }
                
                if (timer != 0) {
                    dict[@"timer"] = @(timer);
                }
                
                return @{@"remoteImage": dict};
            }
        }
    }
    else
    {
        CGSize originalSize = image.size;
        originalSize.width *= image.scale;
        originalSize.height *= image.scale;
        
        CGFloat maximumSide = (CGFloat)[TGOnegramSettings sentPhotoMaximumSide];
        CGSize imageSize = TGFitSize(originalSize, CGSizeMake(maximumSide, maximumSide));
        CGSize thumbnailSize = TGFitSize(originalSize, CGSizeMake(90, 90));
        
        __block NSData *imageData = nil;
        __block NSData *thumbnailData = nil;
        [TGOnegramPhotoEncoder performEncoding:^
        {
            UIImage *fullImage = MAX(originalSize.width, originalSize.height) > maximumSide ? TGScaleImageToPixelSize(image, imageSize) : image;
            imageData = UIImageJPEGRepresentation(fullImage, 0.52f);
            UIImage *previewImage = TGScaleImageToPixelSize(fullImage, TGFitSize(originalSize, [TGGenericModernConversationCompanion preferredInlineThumbnailSize]));
            thumbnailData = UIImageJPEGRepresentation(previewImage, 0.9f);
        }];
        
        if (imageData != nil && thumbnailData != nil)
        {
            NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@
            {
                @"imageSize": [NSValue valueWithCGSize:imageSize],
                @"thumbnailSize": [NSValue valueWithCGSize:thumbnailSize],
                @"imageData": imageData,
                @"thumbnailData": thumbnailData
            }];
            
            if (stickers != nil)
                dict[@"stickerDocuments"] = stickers;
            
            if (caption != nil)
                dict[@"caption"] = caption;
            
            if (entities.count != 0)
                dict[@"entities"] = entities;
            
            if (assetUrl != nil)
                dict[@"assetUrl"] = assetUrl;
            
            if (timer != 0) {
                dict[@"timer"] = @(timer);
            }
            
            return @{@"localImage": dict};
        }
    }
    
    return nil;
}

- (NSDictionary *)imageDescriptionFromBingSearchResult:(TGBingSearchResultItem *)item caption:(NSString *)caption entities:(NSArray *)entities
{
    if (item != nil)
    {
        TGImageInfo *imageInfo = [[TGImageInfo alloc] init];
        [imageInfo addImageWithSize:item.imageSize url:item.imageUrl];
        [imageInfo addImageWithSize:item.previewSize url:item.previewUrl];
        
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{@"imageInfo": imageInfo}];
        if (caption != nil)
            dict[@"caption"] = caption;
        
        if (entities.count != 0)
            dict[@"entities"] = entities;
        
        return @{@"downloadImage": dict};
    }
    
    return nil;
}

- (NSDictionary *)imageDescriptionFromExternalImageSearchResult:(TGExternalImageSearchResult *)item text:(NSString *)text entities:(NSArray *)entities botContextResult:(TGBotContextResultAttachment *)botContextResult {
    if (item != nil && item.originalUrl.length != 0 && item.size.width > FLT_EPSILON && item.size.height > FLT_EPSILON)
    {
        TGImageInfo *imageInfo = [[TGImageInfo alloc] init];
        [imageInfo addImageWithSize:item.size url:item.originalUrl];
        if (item.thumbnailUrl.length != 0) {
            [imageInfo addImageWithSize:TGFitSize(item.size, CGSizeMake(90.0f, 90.0f)) url:item.thumbnailUrl];
        }
        
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{
            @"searchResult": item,
            @"imageInfo": imageInfo,
            @"caption": text.length == 0 ? @"" : text
        }];
        
        if (entities.count != 0)
            dict[@"entities"] = entities;
        
        if (botContextResult != nil) {
            dict[@"botContextResult"] = botContextResult;
        }
        
        return @{@"downloadExternalImage": dict};
    }
    
    return nil;
}

- (NSDictionary *)documentDescriptionFromGiphySearchResult:(TGGiphySearchResultItem *)item caption:(NSString *)caption entities:(NSArray *)entities
{
    if (item != nil && item.gifId.length != 0)
    {
        TGImageInfo *imageInfo = [[TGImageInfo alloc] init];
        [imageInfo addImageWithSize:item.previewSize url:item.previewUrl];
        
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@
        {
            @"id": item.gifId,
            @"thumbnailInfo": imageInfo,
            @"url": item.gifUrl,
            @"fileSize": @(item.gifFileSize),
            @"attributes": @[[[TGDocumentAttributeFilename alloc] initWithFilename:@"animation.gif"], [[TGDocumentAttributeAnimated alloc] init]]
        }];
        
        if (caption.length > 0)
            dict[@"caption"] = caption;
        
        if (entities.count != 0)
            dict[@"entities"] = entities;
        
        return @{ @"downloadDocument": dict };
    }
    
    return nil;
}

- (NSDictionary *)documentDescriptionFromExternalGifSearchResult:(TGExternalGifSearchResult *)item text:(NSString *)text entities:(NSArray *)entities botContextResult:(TGBotContextResultAttachment *)botContextResult {
    if (item != nil && item.originalUrl.length != 0)
    {
        TGImageInfo *imageInfo = [[TGImageInfo alloc] init];
        [imageInfo addImageWithSize:item.size url:item.thumbnailUrl];
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{
            @"searchResult": item,
            @"thumbnailInfo": imageInfo,
            @"attributes": @[[[TGDocumentAttributeFilename alloc] initWithFilename:@"animation.mp4"], [[TGDocumentAttributeAnimated alloc] init]]
        }];
        if (text.length != 0) {
            dict[@"caption"] = text;
            
            if (entities != nil)
                dict[@"entities"] = entities;
        }
        
        if (botContextResult != nil) {
            dict[@"botContextResult"] = botContextResult;
        }
        return @{@"downloadExternalGif": dict};
    }
    
    return nil;
}

- (NSDictionary *)documentDescriptionFromBotContextResult:(TGBotContextResult *)result text:(NSString *)text entities:(NSArray *)entities botContextResult:(TGBotContextResultAttachment *)botContextResult {
    if ([result isKindOfClass:[TGBotContextExternalResult class]]) {
        TGBotContextExternalResult *externalResult = (TGBotContextExternalResult *)result;
        if (externalResult.content != 0) {
            TGImageInfo *imageInfo = [[TGImageInfo alloc] init];
            [imageInfo addImageWithSize:externalResult.size url:externalResult.thumbUrl];
            
            NSMutableArray *attributes = [[NSMutableArray alloc] init];
            NSString *fileName = nil;
            NSURL *url = [NSURL URLWithString:externalResult.originalUrl];
            if (url != nil) {
                fileName = [url lastPathComponent];
            }
            if (fileName.length == 0) {
                fileName = @"file";
                NSString *extension = [TGMimeTypeMap extensionForMimeType:externalResult.content.mimeType];
                if (extension.length != 0) {
                    fileName = [fileName stringByAppendingPathExtension:extension];
                }
            }
            
            [attributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:fileName]];
            
            if ([externalResult.type isEqualToString:@"audio"] || [externalResult.type isEqualToString:@"voice"]) {
                [attributes addObject:[[TGDocumentAttributeAudio alloc] initWithIsVoice:[externalResult.type isEqualToString:@"voice"] title:externalResult.title performer:externalResult.pageDescription duration:externalResult.duration waveform:nil]];
            }
            
            NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{
                @"attributes": attributes,
                @"thumbnailInfo": imageInfo,
            }];
            
            if (text.length != 0) {
                dict[@"caption"] = text;
                
                if (entities != nil)
                    dict[@"entities"] = entities;
            }
            
            dict[@"result"] = result;
            
            if (botContextResult != nil) {
                dict[@"botContextResult"] = botContextResult;
            }
            return @{@"downloadExternalDocument": dict};
        }
    }
    return nil;
}

- (NSDictionary *)imageDescriptionFromMediaAsset:(TGMediaAsset *)asset previewImage:(UIImage *)previewImage document:(bool)document fileName:(NSString *)fileName caption:(NSString *)caption entities:(NSArray *)entities allowRemoteCache:(bool)__unused allowRemoteCache
{
    if (asset == nil || asset.uniqueIdentifier.length == 0)
        return nil;
    
    NSData *thumbnailData = UIImageJPEGRepresentation(previewImage, 0.54f);
    CGSize dimensions = asset.dimensions;
    if (CGSizeEqualToSize(dimensions, CGSizeZero))
        dimensions = previewImage.size;
    
    NSMutableDictionary *dict = OGAssetBaseDescription(asset.uniqueIdentifier, dimensions, document, thumbnailData);
    
    NSMutableArray *attributes = [[NSMutableArray alloc] init];
    if (fileName.length > 0)
        [attributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:fileName]];
    
    if (document && attributes.count > 0)
        dict[@"attributes"] = attributes;
    
    if (caption != nil)
        dict[@"caption"] = caption;
    
    if (entities.count != 0)
        dict[@"entities"] = entities;
    
    return @{@"assetImage": dict};
}

- (NSDictionary *)videoDescriptionFromMediaAsset:(TGMediaAsset *)asset previewImage:(UIImage *)previewImage dimensions:(CGSize)dimensions duration:(NSTimeInterval)duration adjustments:(TGVideoEditAdjustments *)adjustments  document:(bool)document fileName:(NSString *)fileName stickers:(NSArray *)stickers caption:(NSString *)caption entities:(NSArray *)entities timer:(int32_t)timer
{
    if (asset == nil || asset.uniqueIdentifier.length == 0)
        return nil;
    
    NSData *thumbnailData = UIImageJPEGRepresentation(previewImage, 0.54f);
    if (CGSizeEqualToSize(dimensions, CGSizeZero))
        dimensions = TGFitSize(previewImage.size, CGSizeMake(640, 640));
    
    bool isAnimation = adjustments.sendAsGif || asset.type == TGMediaAssetPhotoType;
    
    if (TGMessageLifetimeIsSelfDestructMedia(timer)) {
        isAnimation = false;
        document = false;
    }
    
    NSMutableDictionary *dict = OGAssetBaseDescription(asset.uniqueIdentifier, dimensions, document || isAnimation, thumbnailData);
    dict[@"duration"] = @(duration);
    dict[@"dimensions"] = [NSValue valueWithCGSize:dimensions];
    
    if (adjustments != nil)
        dict[@"adjustments"] = adjustments;
    
    NSMutableArray *attributes = [[NSMutableArray alloc] init];
    if (isAnimation)
    {
        dict[@"mimeType"] = @"video/mp4";
        [attributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:@"animation.mp4"]];
        [attributes addObject:[[TGDocumentAttributeAnimated alloc] init]];
    }
    else
    {
        if (fileName.length > 0)
            [attributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:fileName]];
    }
    
    if (!document)
        [attributes addObject:[[TGDocumentAttributeVideo alloc] initWithRoundMessage:false size:dimensions duration:(int32_t)duration]];
    
    if ((document || isAnimation) && attributes.count > 0)
        dict[@"attributes"] = attributes;
    
    if (caption != nil)
        dict[@"caption"] = caption;
    
    if (entities.count != 0)
        dict[@"entities"] = entities;
    
    if (stickers != nil)
        dict[@"stickerDocuments"] = stickers;
    
    if (timer != 0) {
        dict[@"timer"] = @(timer);
    }
    
    return @{@"assetVideo": dict};
}

- (NSDictionary *)videoDescriptionFromVideoURL:(NSURL *)videoURL previewImage:(UIImage *)previewImage dimensions:(CGSize)dimensions duration:(NSTimeInterval)duration adjustments:(TGVideoEditAdjustments *)adjustments stickers:(NSArray *)stickers caption:(NSString *)caption entities:(NSArray *)entities roundMessage:(bool)roundMessage liveUploadData:(id)liveUploadData timer:(int32_t)timer
{
    if (videoURL == nil)
        return nil;
    
    NSData *thumbnailData = UIImageJPEGRepresentation(previewImage, 0.54f);
    if (CGSizeEqualToSize(dimensions, CGSizeZero))
        dimensions = TGFitSize(previewImage.size, CGSizeMake(640, 640));
    
    bool isAnimation = adjustments.sendAsGif;
    if (TGMessageLifetimeIsSelfDestructMedia(timer))
        isAnimation = false;
    
    if (thumbnailData == nil)
        thumbnailData = [NSData data];
    
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithDictionary:@
    {
        @"videoURL": videoURL,
        @"duration": @(duration),
        @"dimensions": [NSValue valueWithCGSize:dimensions],
        @"thumbnailData": thumbnailData,
        @"thumbnailSize": [NSValue valueWithCGSize:dimensions],
        @"document": @(isAnimation),
        @"roundMessage": @(roundMessage)
    }];
    
    if (adjustments != nil)
        dict[@"adjustments"] = adjustments;
    
    NSMutableArray *attributes = [[NSMutableArray alloc] init];
    if (isAnimation)
    {
        dict[@"mimeType"] = @"video/mp4";
        [attributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:@"animation.mp4"]];
        [attributes addObject:[[TGDocumentAttributeAnimated alloc] init]];
        
        dict[@"attributes"] = attributes;
    }
    
    [attributes addObject:[[TGDocumentAttributeVideo alloc] initWithRoundMessage:roundMessage size:dimensions duration:(int32_t)duration]];
    
    if (caption != nil)
        dict[@"caption"] = caption;
    
    if (entities.count != 0)
        dict[@"entities"] = entities;
    
    if (stickers != nil)
        dict[@"stickerDocuments"] = stickers;
    
    if (liveUploadData != nil)
        dict[@"liveUploadData"] = liveUploadData;
    
    if (timer != 0) {
        dict[@"timer"] = @(timer);
    }
    
    return @{@"cameraVideo": dict};
}

- (NSDictionary *)documentDescriptionFromICloudDriveItem:(TGICloudItem *)item
{
    if (item == nil || item.fileUrl == nil)
        return nil;
    
    NSMutableArray *documentAttributes = [[NSMutableArray alloc] init];
    [documentAttributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:item.fileName]];
    
    
    NSDictionary *description =
    @{
      @"cloudDocument": @{
        @"id": item.fileId,
        @"url": item.fileUrl,
        @"fileSize": @(item.fileSize),
        @"mimeType": TGMimeTypeForFileExtension(item.fileName.pathExtension),
        @"attributes": documentAttributes
        }
    };
    
    return description;
}

- (NSDictionary *)documentDescriptionFromDropboxItem:(TGDropboxItem *)item
{
    if (item == nil || item.fileUrl == nil)
        return nil;
    
    NSMutableArray *documentAttributes = [[NSMutableArray alloc] init];
    [documentAttributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:item.fileName]];
    
    
    NSMutableDictionary *downloadDocument = [NSMutableDictionary dictionaryWithDictionary:@
    {
        @"id": @"",
        @"url": [item.fileUrl absoluteString],
        @"fileSize": @(item.fileSize),
        @"mimeType": TGMimeTypeForFileExtension(item.fileName.pathExtension),
        @"attributes": documentAttributes
    }];
    
    if (item.previewUrl != nil)
    {
        TGImageInfo *imageInfo = [[TGImageInfo alloc] init];
        [imageInfo addImageWithSize:item.previewSize url:item.previewUrl.absoluteString];
        downloadDocument[@"thumbnailInfo"] = imageInfo;
    }
    
    return @{ @"downloadDocument": downloadDocument };
}

- (NSDictionary *)imageDescriptionFromInternalSearchImageResult:(TGWebSearchInternalImageResult *)item caption:(NSString *)caption entities:(NSArray *)entities
{
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{ @"imageId": @(item.imageId),
                                                                                   @"accessHash": @(item.accessHash),
                                                                                   @"imageInfo": item.imageInfo}];
    if (caption != nil)
        dict[@"caption"] = caption;
    
    if (entities.count != 0)
        dict[@"entities"] = entities;
    
    return @{ @"remoteImage": dict };
}

- (NSDictionary *)documentDescriptionFromInternalSearchResult:(TGWebSearchInternalGifResult *)item caption:(NSString *)caption entities:(NSArray *)entities
{
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@
    {
        @"documentId": @(item.documentId),
        @"accessHash": @(item.accessHash),
        @"size": @(item.size),
        @"attributes": @[[[TGDocumentAttributeFilename alloc] initWithFilename:item.fileName]],
        @"mimeType": item.mimeType,
        @"thumbnailInfo": item.thumbnailInfo
    }];
    
    if (caption != nil)
        dict[@"caption"] = caption;
    
    if (entities.count != 0)
        dict[@"entities"] = entities;
    
    return @{ @"remoteDocument": dict };
}

- (NSDictionary *)documentDescriptionFromRemoteDocument:(TGDocumentMediaAttachment *)document caption:(NSString *)caption entities:(NSArray *)entities {
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{@"remoteCachedDocument": document}];
    if (caption != nil)
        dict[@"caption"] = caption;
    
    if (entities.count != 0)
        dict[@"entities"] = entities;
    
    return dict;
}

- (NSDictionary *)documentDescriptionFromFileAtTempUrl:(NSURL *)url fileName:(NSString *)fileName mimeType:(NSString *)mimeType isAnimation:(bool)isAnimation caption:(NSString *)caption entities:(NSArray *)entities
{
    NSMutableDictionary *desc = [[NSMutableDictionary alloc] init];
    desc[@"url"] = url;
    if (fileName.length != 0)
        desc[@"fileName"] = fileName;
    
    if (mimeType.length != 0)
        desc[@"mimeType"] = mimeType;
    
    desc[@"isAnimation"] = @(isAnimation);
    
    if (caption != nil)
        desc[@"caption"] = caption;
    
    if (entities.count != 0)
        desc[@"entities"] = entities;
    
    desc[@"forceAsFile"] = @true;
    
    return desc;
}

- (void)_addRecentHashtagsFromText:(NSString *)text
{
    if (text.length == 0)
        return;
    
    TGDispatchOnMainThread(^
    {
        [TGRecentHashtagsSignal addRecentHashtagsFromText:text space:TGHashtagSpaceEntered];
    });
}

- (void)controllerWantsToSendImagesWithDescriptions:(NSArray *)imageDescriptions asReplyToMessageId:(int32_t)replyMessageId botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        
        NSMutableArray *preparedMessages = [[NSMutableArray alloc] init];
        
        TGMediaPostingContext *postingContext = [[TGMediaPostingContext alloc] init];
        
        bool editMedia = false;
        for (NSDictionary *imageDescription in imageDescriptions)
        {
            NSUInteger preparedCount = preparedMessages.count;
            if (imageDescription[@"localImage"] != nil)
            {
                NSDictionary *localImage = imageDescription[@"localImage"];
                TGPreparedLocalImageMessage *imageMessage = [TGPreparedLocalImageMessage messageWithImageData:localImage[@"imageData"] imageSize:[localImage[@"imageSize"] CGSizeValue] thumbnailData:localImage[@"thumbnailData"] thumbnailSize:[localImage[@"thumbnailSize"] CGSizeValue] assetUrl:localImage[@"assetUrl"] text:localImage[@"caption"] entities:localImage[@"entities"] replyMessage:replyMessage replyMarkup:OGReplyMarkupAttachmentOrNil(botReplyMarkup) stickerDocuments:localImage[@"stickerDocuments"] messageLifetime:[self messageLifetime] groupedId:OGGroupIdOfDescription(imageDescription)];
                imageMessage.messageLifetime = localImage[@"timer"] != nil ? [localImage[@"timer"] intValue] : [self messageLifetime];
                [preparedMessages addObject:imageMessage];
                
                if (imageDescription[@"message"] != nil)
                {
                    OGApplyEditTarget(imageMessage, imageDescription);
                    editMedia = true;
                }
                
                [postingContext enqueueMessage:imageMessage];
                imageMessage.postingContext = postingContext;
                
                [self _addRecentHashtagsFromText:localImage[@"caption"]];
            }
            else if (imageDescription[@"remoteImage"] != nil)
            {
                NSDictionary *remoteImage = imageDescription[@"remoteImage"];
                TGPreparedRemoteImageMessage *imageMessage = [[TGPreparedRemoteImageMessage alloc] initWithImageId:[remoteImage[@"imageId"] longLongValue] accessHash:[remoteImage[@"accessHash"] longLongValue] imageInfo:remoteImage[@"imageInfo"] text:remoteImage[@"caption"] entities:remoteImage[@"entities"] replyMessage:replyMessage botContextResult:imageDescription[@"botContextResult"] replyMarkup: botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                
                [preparedMessages addObject:imageMessage];
                
                [self _addRecentHashtagsFromText:remoteImage[@"caption"]];
            }
            else if (imageDescription[@"downloadImage"] != nil)
            {
                NSDictionary *downloadImage = imageDescription[@"downloadImage"];
                TGImageInfo *imageInfo = downloadImage[@"imageInfo"];
                
                TGImageMediaAttachment *imageAttachment = [TGModernSendCommonMessageActor remoteImageByRemoteUrl:[imageInfo imageUrlForLargestSize:NULL]];
                if ([self controllerShouldCacheServerAssets] && imageAttachment != nil)
                {
                    TGPreparedRemoteImageMessage *remoteImageMessage = [[TGPreparedRemoteImageMessage alloc] initWithImageId:imageAttachment.imageId accessHash:imageAttachment.accessHash imageInfo:imageAttachment.imageInfo text:downloadImage[@"caption"] entities:downloadImage[@"entities"] replyMessage:replyMessage botContextResult:imageDescription[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                    
                    [preparedMessages addObject:remoteImageMessage];
                }
                else
                {
                    TGPreparedDownloadImageMessage *downloadImageMessage = [[TGPreparedDownloadImageMessage alloc] initWithImageInfo:imageInfo text:downloadImage[@"caption"] entities:downloadImage[@"entities"] replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                    
                    [preparedMessages addObject:downloadImageMessage];
                }
                
                [self _addRecentHashtagsFromText:downloadImage[@"caption"]];
            }
            else if (imageDescription[@"downloadDocument"] != nil)
            {
                NSDictionary *downloadDocument = imageDescription[@"downloadDocument"];
                
                TGDocumentMediaAttachment *documentAttachment = [TGModernSendCommonMessageActor remoteDocumentByGiphyId:downloadDocument[@"id"]];
                if ([self controllerShouldCacheServerAssets] && documentAttachment != nil)
                {
                    TGPreparedRemoteDocumentMessage *remoteDocumentMessage = [[TGPreparedRemoteDocumentMessage alloc] initWithDocumentMedia:documentAttachment replyMessage:replyMessage botContextResult:imageDescription[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                    [preparedMessages addObject:remoteDocumentMessage];
                }
                else
                {
                    int64_t localDocumentId = 0;
                    arc4random_buf(&localDocumentId, 8);
                    TGPreparedDownloadDocumentMessage *downloadDocumentMessage = [[TGPreparedDownloadDocumentMessage alloc] initWithGiphyId:downloadDocument[@"id"] documentUrl:downloadDocument[@"url"] localDocumentId:localDocumentId mimeType:@"image/gif" size:[downloadDocument[@"fileSize"] intValue] thumbnailInfo:downloadDocument[@"thumbnailInfo"] attributes:downloadDocument[@"attributes"] replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                    
                    [preparedMessages addObject:downloadDocumentMessage];
                }
            }
            else if (imageDescription[@"downloadExternalGif"] != nil) {
                NSDictionary *desc = imageDescription[@"downloadExternalGif"];
                
                int64_t localDocumentId = 0;
                arc4random_buf(&localDocumentId, 8);
                TGPreparedDownloadExternalGifMessage *downloadExternalGifMessage = [[TGPreparedDownloadExternalGifMessage alloc] initWithSearchResult:desc[@"searchResult"] localDocumentId:localDocumentId mimeType:@"video/mp4" thumbnailInfo:desc[@"thumbnailInfo"] attributes:desc[@"attributes"] text:desc[@"caption"] entities:desc[@"entities"] replyMessage:replyMessage botContextResult:desc[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                
                [preparedMessages addObject:downloadExternalGifMessage];
            }
            else if (imageDescription[@"downloadExternalImage"] != nil) {
                NSDictionary *desc = imageDescription[@"downloadExternalImage"];
                
                TGPreparedDownloadExternalImageMessage *downloadExternalImageMessage = [[TGPreparedDownloadExternalImageMessage alloc] initWithSearchResult:desc[@"searchResult"] imageInfo:desc[@"imageInfo"] text:desc[@"caption"] entities:desc[@"entities"] replyMessage:replyMessage botContextResult:desc[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                
                [preparedMessages addObject:downloadExternalImageMessage];
            }
            else if (imageDescription[@"downloadExternalDocument"] != nil) {
                NSDictionary *desc = imageDescription[@"downloadExternalDocument"];
                TGBotContextResult *botContextResult = desc[@"result"];
                
                if ([botContextResult isKindOfClass:[TGBotContextExternalResult class]]) {
                    TGBotContextExternalResult *externalResult = (TGBotContextExternalResult *)botContextResult;
                    int64_t localDocumentId = 0;
                    arc4random_buf(&localDocumentId, 8);
                    TGPreparedDownloadExternalDocumentMessage *downloadExternalDocumentMessage = [[TGPreparedDownloadExternalDocumentMessage alloc] initWithLocalDocumentId:localDocumentId documentUrl:externalResult.originalUrl mimeType:externalResult.content.mimeType thumbnailInfo:desc[@"thumbnailInfo"] attributes:desc[@"attributes"] caption:desc[@"caption"] replyMessage:replyMessage botContextResult:desc[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                    [preparedMessages addObject:downloadExternalDocumentMessage];
                }
            }
            else if (imageDescription[@"remoteDocument"] != nil)
            {
                NSDictionary *remoteDocument = imageDescription[@"remoteDocument"];
                TGDocumentMediaAttachment *documentAttachment = [[TGDocumentMediaAttachment alloc] init];
                documentAttachment.documentId = [remoteDocument[@"documentId"] longLongValue];
                documentAttachment.accessHash = [remoteDocument[@"accessHash"] longLongValue];
                documentAttachment.size = [remoteDocument[@"size"] intValue];
                documentAttachment.attributes = remoteDocument[@"attributes"];
                documentAttachment.mimeType = remoteDocument[@"mimeType"];
                documentAttachment.thumbnailInfo = remoteDocument[@"thumbnailInfo"];
                
                TGPreparedRemoteDocumentMessage *remoteDocumentMessage = [[TGPreparedRemoteDocumentMessage alloc] initWithDocumentMedia:documentAttachment replyMessage:replyMessage botContextResult:imageDescription[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                [preparedMessages addObject:remoteDocumentMessage];
            }
            else if (imageDescription[@"remoteCachedDocument"] != nil) {
                TGDocumentMediaAttachment *documentAttachment = imageDescription[@"remoteCachedDocument"];
                TGPreparedRemoteDocumentMessage *remoteDocumentMessage = [[TGPreparedRemoteDocumentMessage alloc] initWithDocumentMedia:documentAttachment replyMessage:replyMessage botContextResult:imageDescription[@"botContextResult"] replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
                remoteDocumentMessage.text = imageDescription[@"caption"];
                remoteDocumentMessage.entities = imageDescription[@"entities"];
                [preparedMessages addObject:remoteDocumentMessage];
            }
            else if (imageDescription[@"assetImage"] != nil)
            {
                NSDictionary *assetImage = imageDescription[@"assetImage"];
                
                bool asDocument = [assetImage[@"document"] boolValue];
                int64_t localDocumentId = 0;
                if (asDocument)
                    arc4random_buf(&localDocumentId, 8);
                
                int32_t timer = [imageDescription[@"timer"] intValue];

                TGPreparedAssetImageMessage *assetImageMessage = [[TGPreparedAssetImageMessage alloc] initWithAssetIdentifier:assetImage[@"assetIdentifier"] imageInfo:nil text:assetImage[@"caption"] entities:assetImage[@"entities"] useMediaCache:[self controllerShouldCacheServerAssets] && timer <= 0 isCloud:[assetImage[@"cloud"] boolValue] document:asDocument localDocumentId:localDocumentId fileSize:INT_MAX mimeType:assetImage[@"mimeType"] attributes:assetImage[@"attributes"] replyMessage:replyMessage replyMarkup:OGReplyMarkupAttachmentOrNil(botReplyMarkup) messageLifetime:timer != 0 ? timer : [self messageLifetime] groupedId:OGGroupIdOfDescription(imageDescription)];
                [assetImageMessage setImageInfoWithThumbnailData:assetImage[@"thumbnailData"] thumbnailSize:[assetImage[@"thumbnailSize"] CGSizeValue]];
                [preparedMessages addObject:assetImageMessage];
                
                if (imageDescription[@"message"] != nil)
                {
                    OGApplyEditTarget(assetImageMessage, imageDescription);
                    editMedia = true;
                }
                
                [postingContext enqueueMessage:assetImageMessage];
                assetImageMessage.postingContext = postingContext;
            }
            else if (imageDescription[@"assetVideo"] != nil)
            {
                NSDictionary *assetVideo = imageDescription[@"assetVideo"];
                
                bool asDocument = [assetVideo[@"document"] boolValue];
                int64_t localId = 0;
                arc4random_buf(&localId, 8);
                int64_t localVideoId = asDocument ? 0 : localId;
                int64_t localDocumentId = asDocument ? localId : 0;
                
                TGPreparedAssetVideoMessage *assetVideoMessage = [[TGPreparedAssetVideoMessage alloc] initWithAssetIdentifier:assetVideo[@"assetIdentifier"] assetURL:nil localVideoId:localVideoId imageInfo:nil duration:[assetVideo[@"duration"] doubleValue] dimensions:[assetVideo[@"dimensions"] CGSizeValue] adjustments:[assetVideo[@"adjustments"] dictionary] useMediaCache:[self controllerShouldCacheServerAssets] liveUpload:[self controllerShouldLiveUploadVideo] passthrough:false text:assetVideo[@"caption"] entities:assetVideo[@"entities"] isCloud:[assetVideo[@"cloud"] boolValue] document:asDocument localDocumentId:localDocumentId fileSize:INT_MAX mimeType:assetVideo[@"mimeType"] attributes:assetVideo[@"attributes"] replyMessage:replyMessage replyMarkup:OGReplyMarkupAttachmentOrNil(botReplyMarkup) stickerDocuments:assetVideo[@"stickerDocuments"] roundMessage:false groupedId:OGGroupIdOfDescription(imageDescription)];
                assetVideoMessage.messageLifetime = assetVideo[@"timer"] != nil ? [assetVideo[@"timer"] intValue] : [self messageLifetime];
                [assetVideoMessage setImageInfoWithThumbnailData:assetVideo[@"thumbnailData"] thumbnailSize:[assetVideo[@"thumbnailSize"] CGSizeValue]];
                [preparedMessages addObject:assetVideoMessage];
                
                if (imageDescription[@"message"] != nil)
                {
                    OGApplyEditTarget(assetVideoMessage, imageDescription);
                    editMedia = true;
                }
                
                [postingContext enqueueMessage:assetVideoMessage];
                assetVideoMessage.postingContext = postingContext;
            }
            else if (imageDescription[@"cameraVideo"] != nil)
            {
                NSDictionary *cameraVideo = imageDescription[@"cameraVideo"];
                
                bool asDocument = [cameraVideo[@"document"] boolValue];
                int64_t localId = 0;
                arc4random_buf(&localId, 8);
                int64_t localVideoId = asDocument ? 0 : localId;
                int64_t localDocumentId = asDocument ? localId : 0;
                
                TGPreparedAssetVideoMessage *assetVideoMessage = [[TGPreparedAssetVideoMessage alloc] initWithAssetIdentifier:nil assetURL:cameraVideo[@"videoURL"] localVideoId:localVideoId imageInfo:nil duration:[cameraVideo[@"duration"] doubleValue] dimensions:[cameraVideo[@"dimensions"] CGSizeValue] adjustments:[cameraVideo[@"adjustments"] dictionary] useMediaCache:[self controllerShouldCacheServerAssets] liveUpload:[self controllerShouldLiveUploadVideo] passthrough:false text:cameraVideo[@"caption"] entities:cameraVideo[@"entities"] isCloud:false document:asDocument localDocumentId:localDocumentId fileSize:INT_MAX mimeType:cameraVideo[@"mimeType"] attributes:cameraVideo[@"attributes"] replyMessage:replyMessage replyMarkup:OGReplyMarkupAttachmentOrNil(botReplyMarkup) stickerDocuments:cameraVideo[@"stickerDocuments"] roundMessage:[cameraVideo[@"roundMessage"] boolValue] groupedId:OGGroupIdOfDescription(imageDescription)];
                assetVideoMessage.messageLifetime = cameraVideo[@"timer"] != nil ? [cameraVideo[@"timer"] intValue] : [self messageLifetime];
                [assetVideoMessage setImageInfoWithThumbnailData:cameraVideo[@"thumbnailData"] thumbnailSize:[cameraVideo[@"thumbnailSize"] CGSizeValue]];
                assetVideoMessage.liveData = cameraVideo[@"liveUploadData"];
                [preparedMessages addObject:assetVideoMessage];
                
                if (imageDescription[@"message"] != nil)
                {
                    OGApplyEditTarget(assetVideoMessage, imageDescription);
                    editMedia = true;
                }
                
                [postingContext enqueueMessage:assetVideoMessage];
                assetVideoMessage.postingContext = postingContext;
            }
            
            if (preparedMessages.count > preparedCount && [imageDescription[@"spoiler"] boolValue])
                ((TGPreparedMessage *)[preparedMessages lastObject]).hasMediaSpoiler = true;
        }
        
        if (preparedMessages != nil)
            [self _sendPreparedMessages:preparedMessages automaticallyAddToList:true withIntent:editMedia ? TGSendMessageIntentEditMedia : TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendLocalVideoWithTempFilePath:(NSString *)tempVideoFilePath fileSize:(int32_t)fileSize previewImage:(UIImage *)previewImage duration:(NSTimeInterval)duration dimensions:(CGSize)dimenstions caption:(NSString *)__unused caption entities:(NSArray *)__unused entities assetUrl:(NSString *)assetUrl liveUploadData:(TGLiveUploadActorData *)liveUploadData asReplyToMessageId:(int32_t)replyMessageId botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    TGMessage *replyMessage = nil;
    if (replyMessageId != 0)
        replyMessage = [self _replyMessageForMessageId:replyMessageId];
    
    CGSize thumbnailSize = CGSizeZero;
    if (previewImage != nil)
        thumbnailSize = TGFitSize(CGSizeMake(previewImage.size.width * previewImage.scale, previewImage.size.height * previewImage.scale), [TGGenericModernConversationCompanion preferredInlineThumbnailSize]);
    TGPreparedLocalVideoMessage *videoMessage = [TGPreparedLocalVideoMessage messageWithTempVideoPath:tempVideoFilePath videoSize:dimenstions size:fileSize duration:duration previewImage:previewImage thumbnailSize:thumbnailSize assetUrl:assetUrl text:nil entities:nil replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
    videoMessage.liveData = liveUploadData;
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _sendPreparedMessages:@[videoMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
        
        [self _addRecentHashtagsFromText:caption];
    }];
}

- (TGVideoMediaAttachment *)serverCachedAssetWithId:(NSString *)assetId
{
    return [TGImageDownloadActor serverMediaDataForAssetUrl:assetId][@"videoAttachment"];
}

- (void)controllerWantsToSendDocumentWithTempFileUrl:(NSURL *)tempFileUrl fileName:(NSString *)fileName mimeType:(NSString *)mimeType asReplyToMessageId:(int32_t)replyMessageId
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSMutableDictionary *desc = [[NSMutableDictionary alloc] init];
        desc[@"url"] = tempFileUrl;
        if (fileName.length != 0)
            desc[@"fileName"] = fileName;
        
        if (mimeType.length != 0)
            desc[@"mimeType"] = mimeType;
        
        desc[@"forceAsFile"] = @true;
        
        [self _sendPreparedMessages:[self _createPreparedMessagesFromFiles:@[desc] asReplyToMessageId:replyMessageId] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendDocumentsWithDescriptions:(NSArray *)descriptions asReplyToMessageId:(int32_t)replyMessageId
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        bool editMedia = false;
        NSArray *preparedMessages = [self _createPreparedMessagesFromFiles:descriptions asReplyToMessageId:replyMessageId];
        for (TGPreparedMessage *message in preparedMessages) {
            if (message.targetMessageId != 0) {
                editMedia = true;
                break;
            }
        }
        [self _sendPreparedMessages:preparedMessages automaticallyAddToList:true withIntent:editMedia ? TGSendMessageIntentEditMedia : TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendRemoteDocument:(TGDocumentMediaAttachment *)document asReplyToMessageId:(int32_t)replyMessageId text:(NSString *)text entities:(NSArray *)entities botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSMutableArray *attachments = [[NSMutableArray alloc] init];
        
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        if (replyMessage != nil)
        {
            TGReplyMessageMediaAttachment *replyMedia = [[TGReplyMessageMediaAttachment alloc] init];
            replyMedia.replyMessageId = replyMessage.mid;
            replyMedia.replyMessage = replyMessage;
            [attachments addObject:replyMedia];
        }
        
        TGDocumentMediaAttachment *documentCopy = [document copy];
        [attachments addObject:documentCopy];
        
        if (botContextResult != nil) {
            [attachments addObject:botContextResult];
        }
        
        if (botReplyMarkup != nil) {
            [attachments addObject:[[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
        }
        
        TGMessage *message = [[TGMessage alloc] init];
        message.text = text;
        message.entities = entities;
        message.mediaAttachments = attachments;
        [self _sendPreparedMessages:[self _createPreparedMessagesFromMessages:@[message] copyAssetsData:true] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendRemoteImage:(TGImageMediaAttachment *)image text:(NSString *)text entities:(NSArray *)entities asReplyToMessageId:(int32_t)replyMessageId botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup {
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^{
        NSMutableArray *attachments = [[NSMutableArray alloc] init];
        
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        if (replyMessage != nil)
        {
            TGReplyMessageMediaAttachment *replyMedia = [[TGReplyMessageMediaAttachment alloc] init];
            replyMedia.replyMessageId = replyMessage.mid;
            replyMedia.replyMessage = replyMessage;
            [attachments addObject:replyMedia];
        }
        
        if (botContextResult != nil) {
            [attachments addObject:botContextResult];
        }
        
        if (botReplyMarkup != nil) {
            [attachments addObject:[[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
        }
        
        TGImageMediaAttachment *imageCopy = [image copy];
        [attachments addObject:imageCopy];
        
        TGMessage *message = [[TGMessage alloc] init];
        message.text = text;
        message.entities = entities;
        message.mediaAttachments = attachments;
        [self _sendPreparedMessages:[self _createPreparedMessagesFromMessages:@[message] copyAssetsData:true] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendCloudDocumentsWithDescriptions:(NSArray *)descriptions asReplyToMessageId:(int32_t)replyMessageId
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        
        NSMutableArray *preparedMessages = [[NSMutableArray alloc] init];
        
        for (NSDictionary *documentDescription in descriptions)
        {
            if (documentDescription[@"downloadDocument"] != nil)
            {
                NSDictionary *downloadDocument = documentDescription[@"downloadDocument"];
                
                TGDocumentMediaAttachment *documentAttachment = [TGModernSendCommonMessageActor remoteDocumentByGiphyId:downloadDocument[@"id"]];
                if ([self controllerShouldCacheServerAssets] && documentAttachment != nil)
                {
                    TGPreparedRemoteDocumentMessage *remoteDocumentMessage = [[TGPreparedRemoteDocumentMessage alloc] initWithDocumentMedia:documentAttachment replyMessage:replyMessage botContextResult:downloadDocument[@"botContextResult"] replyMarkup:nil];
                    if (documentDescription[@"message"] != nil)
                    {
                        OGApplyEditTarget(remoteDocumentMessage, documentDescription);
                    }
                    [preparedMessages addObject:remoteDocumentMessage];
                }
                else
                {
                    int64_t localDocumentId = 0;
                    arc4random_buf(&localDocumentId, 8);
                    
                    TGPreparedDownloadDocumentMessage *downloadDocumentMessage = [[TGPreparedDownloadDocumentMessage alloc] initWithGiphyId:downloadDocument[@"id"] documentUrl:downloadDocument[@"url"] localDocumentId:localDocumentId mimeType:downloadDocument[@"mimeType"] size:[downloadDocument[@"fileSize"] intValue] thumbnailInfo:downloadDocument[@"thumbnailInfo"] attributes:downloadDocument[@"attributes"] replyMessage:replyMessage replyMarkup:nil];
                    if (documentDescription[@"message"] != nil)
                    {
                        OGApplyEditTarget(downloadDocumentMessage, documentDescription);
                    }
                    [preparedMessages addObject:downloadDocumentMessage];
                }
            }
            else if (documentDescription[@"cloudDocument"] != nil)
            {
                NSDictionary *cloudDocument = documentDescription[@"cloudDocument"];
                
                TGDocumentMediaAttachment *documentAttachment = [TGModernSendCommonMessageActor remoteDocumentByGiphyId:cloudDocument[@"id"]];
                if ([self controllerShouldCacheServerAssets] && documentAttachment != nil)
                {
                    TGPreparedRemoteDocumentMessage *remoteDocumentMessage = [[TGPreparedRemoteDocumentMessage alloc] initWithDocumentMedia:documentAttachment replyMessage:replyMessage botContextResult:cloudDocument[@"botContextResult"] replyMarkup:nil];
                    if (documentDescription[@"message"] != nil)
                    {
                        OGApplyEditTarget(remoteDocumentMessage, documentDescription);
                    }
                    [preparedMessages addObject:remoteDocumentMessage];
                }
                else
                {
                    int64_t localDocumentId = 0;
                    arc4random_buf(&localDocumentId, 8);
                    
                    TGPreparedCloudDocumentMessage *cloudDocumentMessage = [[TGPreparedCloudDocumentMessage alloc] initWithDocumentUrl:cloudDocument[@"url"] localDocumentId:localDocumentId mimeType:cloudDocument[@"mimeType"] size:[cloudDocument[@"fileSize"] intValue] thumbnailInfo:cloudDocument[@"thumbnailInfo"] attributes:cloudDocument[@"attributes"] replyMessage:replyMessage replyMarkup:nil];
                    if (documentDescription[@"message"] != nil)
                    {
                        OGApplyEditTarget(cloudDocumentMessage, documentDescription);
                    }
                    [preparedMessages addObject:cloudDocumentMessage];
                }
            }
        }
        
        [self _sendPreparedMessages:preparedMessages automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendLocalAudioWithDataItem:(TGDataItem *)dataItem duration:(NSTimeInterval)duration liveData:(TGLiveUploadActorData *)liveData waveform:(TGAudioWaveform *)waveform messageLifetime:(int32_t)messageLifetime asReplyToMessageId:(int32_t)replyMessageId botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        
        TGAudioWaveform *resultWaveform = waveform;
        if (resultWaveform == nil) {
            resultWaveform = [TGAudioWaveformSignal waveformForPath:[dataItem path]];;
        }
        
        TGPreparedLocalDocumentMessage *localDocumentMessage = [TGPreparedLocalDocumentMessage messageWithTempDataItem:dataItem size:(int32_t)dataItem.length mimeType:@"audio/ogg" thumbnailImage:nil thumbnailSize:CGSizeZero attributes:@[[[TGDocumentAttributeAudio alloc] initWithIsVoice:true title:nil performer:nil duration:(int32_t)duration waveform:resultWaveform]] text:nil entities:nil replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
        if (localDocumentMessage != nil) {
            localDocumentMessage.liveUploadData = liveData;
            localDocumentMessage.messageLifetime = messageLifetime;
            [self _sendPreparedMessages:@[localDocumentMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
        }
    }];
}

- (void)controllerWantsToSendRemoteVideoWithMedia:(TGVideoMediaAttachment *)media asReplyToMessageId:(int32_t)replyMessageId text:(NSString *)text entities:(NSArray *)entities botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (media.videoId != 0)
    {
        TGMessage *replyMessage = nil;
        if (replyMessageId != 0)
            replyMessage = [self _replyMessageForMessageId:replyMessageId];
        
        int32_t fileSize = 0;
        if ([media.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:&fileSize] != nil)
        {
            TGPreparedRemoteVideoMessage *videoMessage = [[TGPreparedRemoteVideoMessage alloc] initWithVideoId:media.videoId accessHash:media.accessHash videoSize:media.dimensions size:fileSize duration:media.duration videoInfo:media.videoInfo thumbnailInfo:media.thumbnailInfo text:text entities:entities replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
            videoMessage.roundMessage = media.roundMessage;
            videoMessage.botContextResult = botContextResult;
            
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                [self _sendPreparedMessages:@[videoMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
            }];
        }
    }
}

- (void)controllerWantsToSendContact:(TGUser *)contactUser asReplyToMessageId:(int32_t)replyMessageId botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (contactUser.phoneNumber.length == 0)
        return;
    
    TGMessage *replyMessage = nil;
    if (replyMessageId != 0)
        replyMessage = [self _replyMessageForMessageId:replyMessageId];
    
    TGPreparedContactMessage *contactMessage = nil;
    
    NSString *vcard = contactUser.customProperties[@"vcard"];
    if (contactUser.uid > 0)
    {
        contactMessage = [[TGPreparedContactMessage alloc] initWithUid:contactUser.uid firstName:contactUser.firstName lastName:contactUser.lastName phoneNumber:[TGPhoneUtils cleanInternationalPhone:contactUser.phoneNumber forceInternational:false] vcard:vcard replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
    }
    else
    {
        contactMessage = [[TGPreparedContactMessage alloc] initWithFirstName:contactUser.firstName lastName:contactUser.lastName phoneNumber:[TGPhoneUtils cleanInternationalPhone:contactUser.phoneNumber forceInternational:false] vcard:vcard replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
    }
    contactMessage.botContextResult = botContextResult;
    
    if (contactMessage != nil)
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            [self _sendPreparedMessages:@[contactMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
        }];
    }
}

- (bool)allowRichMessageSending
{
    return [self canPostMessages];
}

- (void)controllerWantsToSendRichMessage:(TGRichMessage *)richMessage asReplyToMessageId:(int32_t)replyMessageId
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (richMessage == nil || ![self allowRichMessageSending])
        return;
    
    TGPreparedRichMessage *preparedMessage = [[TGPreparedRichMessage alloc] initWithRichMessage:richMessage replyMessage:replyMessageId != 0 ? [self _replyMessageForMessageId:replyMessageId] : nil replyMarkup:nil];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _sendPreparedMessages:@[preparedMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendText pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendStructuredMedia:(TGStructuredMediaAttachment *)attachment asReplyToMessageId:(int32_t)replyMessageId
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (attachment == nil || TGPeerIdIsSecretChat(_conversationId))
        return;
    
    TGPreparedStructuredMediaMessage *preparedMessage = [[TGPreparedStructuredMediaMessage alloc] initWithAttachment:attachment replyMessage:replyMessageId != 0 ? [self _replyMessageForMessageId:replyMessageId] : nil replyMarkup:nil];
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _sendPreparedMessages:@[preparedMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendPoll:(TGPreparedPollMessage *)pollMessage asReplyToMessageId:(int32_t)replyMessageId
{
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (pollMessage == nil || ![self allowPollSending])
        return;
    
    if (replyMessageId != 0)
        pollMessage.replyMessage = [self _replyMessageForMessageId:replyMessageId];
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _sendPreparedMessages:@[pollMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
    }];
}

- (void)controllerWantsToSendGame:(TGGameMediaAttachment *)gameMedia asReplyToMessageId:(int32_t)replyMessageId botContextResult:(TGBotContextResultAttachment *)botContextResult botReplyMarkup:(TGBotReplyMarkup *)botReplyMarkup {
    TGPendingReply *pendingReply = [self takePendingReplyForMessageId:replyMessageId];
    if (gameMedia == nil) {
        return;
    }
    
    TGMessage *replyMessage = nil;
    if (replyMessageId != 0) {
        replyMessage = [self _replyMessageForMessageId:replyMessageId];
    }
    
    TGPreparedGameMessage *gameMessage = [[TGPreparedGameMessage alloc] initWithGame:gameMedia replyMessage:replyMessage replyMarkup:botReplyMarkup == nil ? nil : [[TGReplyMarkupAttachment alloc] initWithReplyMarkup:botReplyMarkup]];
    gameMessage.botContextResult = botContextResult;
    
    if (gameMessage != nil) {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            [self _sendPreparedMessages:@[gameMessage] automaticallyAddToList:true withIntent:TGSendMessageIntentSendOther pendingReply:pendingReply];
        }];
    }
}

- (void)og_offerSlowmodeResendForMid:(int32_t)mid seconds:(int32_t)seconds scheduled:(bool)scheduled
{
    if (mid == 0)
        return;
    if (scheduled)
    {
        TGGenericModernConversationCompanionReference *toastReference = _ogLifetimeBox;
        TGToastTitlePanel *panel = [[TGToastTitlePanel alloc] initWithText:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramSlowmode.Scheduled"), [TGStringUtils stringForMessageTimerSeconds:seconds]]];
        panel.dismiss = ^
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(toastReference);
            if (strongSelf != nil)
                [strongSelf->_toastPanel set:[SSignal single:nil]];
        };
        [_toastPanel set:[[SSignal single:panel] then:[[SSignal single:nil] delay:3.0 onQueue:[SQueue mainQueue]]]];
        return;
    }
    if (_ogSlowmodePendingMids == nil)
        _ogSlowmodePendingMids = [[NSMutableSet alloc] init];
    if ([_ogSlowmodePendingMids containsObject:@(mid)])
        return;
    bool firstPending = _ogSlowmodePendingMids.count == 0;
    [_ogSlowmodePendingMids addObject:@(mid)];
    TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
    void (^schedule)(void) = ^
    {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((seconds + 1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
        {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(reference);
            if (strongSelf == nil)
                return;
            [strongSelf->_ogSlowmodePendingMids removeObject:@(mid)];
            [strongSelf controllerWantsToResendMessages:@[@(mid)]];
        });
    };
    if (!firstPending)
    {
        schedule();
        return;
    }
    NSString *message = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramSlowmode.Wait"), [TGStringUtils stringForMessageTimerSeconds:seconds]];
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramSlowmode.SendLater") completionBlock:^(bool okButtonPressed)
    {
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(reference);
        if (strongSelf == nil)
            return;
        if (okButtonPressed)
            schedule();
        else
            [strongSelf->_ogSlowmodePendingMids removeObject:@(mid)];
    }];
}

- (void)controllerWantsToResendMessages:(NSArray *)messageIds
{
    int64_t price = [self paidMessageStars];
    if (price <= 0 || messageIds.count == 0)
    {
        [self _resendMessages:messageIds allowPaidStars:0];
        return;
    }
    TGGenericModernConversationCompanionReference *reference = _ogLifetimeBox;
    TGDispatchOnMainThread(^
    {
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(reference);
        if (strongSelf == nil)
            return;
        TGModernConversationController *controller = strongSelf.controller;
        [TGPaidMessagesConfirmation confirmMessagesCount:messageIds.count price:price peerId:strongSelf->_conversationId controller:controller completion:^(bool accepted)
        {
            TGGenericModernConversationCompanion *innerSelf = OGGenericCompanionFromBox(reference);
            if (accepted && innerSelf != nil)
                [innerSelf _resendMessages:messageIds allowPaidStars:price];
        }];
    });
}

- (void)_resendMessages:(NSArray *)messageIds allowPaidStars:(int64_t)allowPaidStars
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSMutableIndexSet *removeAtIndices = [[NSMutableIndexSet alloc] init];
        NSMutableArray *moveIndexFromIndex = [[NSMutableArray alloc] init];
        NSMutableArray *moveIndexToIndex = [[NSMutableArray alloc] init];
        
        NSMutableArray *movingItems = [[NSMutableArray alloc] init];
        NSMutableDictionary *itemIndicesByMid = [NSMutableDictionary dictionaryWithCapacity:_items.count];
        for (int position = 0; position < (int)_items.count; position++)
            itemIndicesByMid[@(((TGMessageModernConversationItem *)_items[position])->_message.mid)] = @(position);
        
        for (NSNumber *nMid in messageIds)
        {
            NSNumber *foundPosition = itemIndicesByMid[nMid];
            if (foundPosition == nil)
                continue;
            
            NSUInteger index = foundPosition.unsignedIntegerValue;
            [movingItems addObject:_items[index]];
            [moveIndexFromIndex addObject:foundPosition];
            [removeAtIndices addIndex:index];
        }
        
        NSMutableArray *messagesToResend = [[NSMutableArray alloc] init];
        for (TGMessageModernConversationItem *messageItem in movingItems)
        {
            [messagesToResend addObject:messageItem->_message];
        }
        
        NSArray *preparedResendMessages = [self _createPreparedMessagesFromMessages:messagesToResend copyAssetsData:false];
        for (TGPreparedMessage *preparedMessage in preparedResendMessages)
            preparedMessage.allowPaidStars = allowPaidStars;
        NSArray *resentMessages = [self _sendPreparedMessages:preparedResendMessages automaticallyAddToList:false withIntent:TGSendMessageIntentOther];
        
        NSMutableArray *updatedItemIndices = [[NSMutableArray alloc] init];
        NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
        for (int index = 0; index < (int)movingItems.count; index++)
        {
            TGMessageModernConversationItem *messageItem = movingItems[index];
            
            TGMessageModernConversationItem *updatedItem = [messageItem deepCopy];
            if (index < (int)resentMessages.count)
                updatedItem->_message = resentMessages[index];
            [updatedItems addObject:updatedItem];
            
            NSNumber *storedPosition = itemIndicesByMid[@(messageItem->_message.mid)];
            NSUInteger arrayIndex = storedPosition == nil ? NSNotFound : storedPosition.unsignedIntegerValue;
            
#ifdef DEBUG
            NSAssert(arrayIndex != NSNotFound, @"Item should be present in array");
#endif
            if (arrayIndex != NSNotFound) {
                [updatedItemIndices addObject:@(arrayIndex)];
                [(NSMutableArray *)_items replaceObjectAtIndex:arrayIndex withObject:updatedItem];
                [movingItems replaceObjectAtIndex:index withObject:updatedItem];
            }
        }
        
        int index = -1;
        for (id item in movingItems.reverseObjectEnumerator)
        {
            index++;
            [(NSMutableArray *)_items insertObject:item atIndex:index];
            [moveIndexToIndex insertObject:@(index) atIndex:0];
        }
        
        [removeAtIndices shiftIndexesStartingAtIndex:[removeAtIndices firstIndex] by:movingItems.count];
        [(NSMutableArray *)_items removeObjectsAtIndexes:removeAtIndices];
        
        NSMutableArray *indexPairs = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0; i < moveIndexFromIndex.count; i++)
        {
            [indexPairs addObject:@[moveIndexFromIndex[i], moveIndexToIndex[i]]];
        }
        
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            
            int index = -1;
            for (NSNumber *nIndex in updatedItemIndices)
            {
                index++;
                [controller updateItemAtIndex:[nIndex intValue] toItem:updatedItems[index] delayAvailability:false];
            }
            
            [controller moveItems:indexPairs];
        });
    }];
}

- (void)controllerWantsToForwardMessages:(NSArray *)messageIndices
{
    NSArray *messagesLoadedForSelection = self.messagesLoadedForSelection;
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSMutableArray *messages = [[NSMutableArray alloc] init];
        
        NSMutableSet *requestedKeys = [NSMutableSet setWithCapacity:messageIndices.count];
        for (TGMessageIndex *messageIndex in messageIndices)
            [requestedKeys addObject:OGMessageKey(messageIndex.peerId, messageIndex.messageId)];
        NSMutableSet *matchedKeys = [NSMutableSet set];
        
        NSMutableDictionary *groups = [[NSMutableDictionary alloc] init];
        NSMutableSet *visitedKeys = [NSMutableSet set];
        NSMutableArray *availableMessages = [[NSMutableArray alloc] init];
        for (TGMessageModernConversationItem *messageItem in _items)
            [availableMessages addObject:messageItem->_message];
        if (messagesLoadedForSelection.count != 0)
            [availableMessages addObjectsFromArray:messagesLoadedForSelection];
        for (TGMessage *availableMessage in availableMessages)
        {
            NSString *messageKey = OGMessageKey(availableMessage.fromUid, availableMessage.mid);
            if ([visitedKeys containsObject:messageKey])
                continue;
            [visitedKeys addObject:messageKey];
            if ([requestedKeys containsObject:messageKey])
            {
                [matchedKeys addObject:messageKey];
                
                if (TGPeerIdIsChannel(_conversationId) && availableMessage.cid != _conversationId) {
                    TGMessage *message = [availableMessage copy];
                    message.mid -= migratedMessageIdOffset;
                    [messages addObject:message];
                } else {
                    [messages addObject:availableMessage];
                }
            }
            
            int64_t groupedId = availableMessage.groupedId;
            if (groupedId != 0)
            {
                NSMutableArray *groupMessageIndices = groups[@(groupedId)];
                if (groupMessageIndices == nil) {
                    groupMessageIndices = [[NSMutableArray alloc] init];
                    groups[@(groupedId)] = groupMessageIndices;
                }
                [groupMessageIndices addObject:[TGMessageIndex indexWithPeerId:availableMessage.fromUid messageId:availableMessage.mid]];
            }
        }
        
        NSMutableDictionary *selectedMessageIdsToPeerId = nil;
        if (groups.count > 0) {
            selectedMessageIdsToPeerId = [[NSMutableDictionary alloc] init];
            for (TGMessageIndex *messageIndex in messageIndices) {
                NSMutableSet *messageIds = selectedMessageIdsToPeerId[@(messageIndex.peerId)];
                if (messageIds == nil) {
                    messageIds = [[NSMutableSet alloc] init];
                    selectedMessageIdsToPeerId[@(messageIndex.peerId)] = messageIds;
                }
                [messageIds addObject:@(messageIndex.messageId)];
            }
        }
        
        NSMutableSet *completeGroups = [[NSMutableSet alloc] init];
        for (NSNumber *groupedId in groups)
        {
            NSArray *groupMessageIndices = groups[groupedId];
            int64_t peerId = [[groupMessageIndices firstObject] peerId];
            
            NSSet *selectedMessageIdsForPeerId = selectedMessageIdsToPeerId[@(peerId)];
            
            bool isComplete = true;
            for (TGMessageIndex *index in groupMessageIndices) {
                if (![selectedMessageIdsForPeerId containsObject:@(index.messageId)]) {
                    isComplete = false;
                    break;
                }
            }
            
            if (isComplete)
                [completeGroups addObject:groupedId];
        }
        
        for (TGMessageIndex *messageIndex in messageIndices)
        {
            NSString *messageKey = OGMessageKey(messageIndex.peerId, messageIndex.messageId);
            if ([matchedKeys containsObject:messageKey])
                continue;
            
            int64_t peerId = TGPeerIdIsFeed(_conversationId) ? messageIndex.peerId : _conversationId;
            TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageIndex.messageId peerId:peerId];
            if (message != nil)
                [messages addObject:message];
        }
        
        [messages sortUsingComparator:^NSComparisonResult(TGMessage *message1, TGMessage *message2)
        {
            NSTimeInterval date1 = message1.date;
            NSTimeInterval date2 = message2.date;
            
            if (ABS(date1 - date2) < DBL_EPSILON)
            {
                if (message1.mid < message2.mid)
                    return NSOrderedAscending;
                else
                    return NSOrderedDescending;
            }
            
            return date1 < date2 ? NSOrderedAscending : NSOrderedDescending;
        }];
        
        TGDispatchOnMainThread(^
        {
            TGForwardTargetController *forwardController = [[TGForwardTargetController alloc] initWithForwardMessages:messages sendMessages:nil shareLink:nil showSecretChats:true];
            forwardController.skipConfirmation = true;
            forwardController.watcherHandle = self.actionHandle;
            forwardController.completeGroups = completeGroups;
            TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:forwardController];
            
            if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
            {
                navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
                navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
            }
            
            TGModernConversationController *controller = self.controller;
            [controller presentViewController:navigationController animated:true completion:nil];
        });
    }];
}

- (NSArray *)_createPreparedMessagesFromMessages:(NSArray *)messages copyAssetsData:(bool)copyAssetsData
{
#ifdef DEBUG
    NSAssert([TGGenericModernConversationCompanion isMessageQueue], @"Should be called on message queue");
#endif
    
    NSMutableArray *preparedMessages = [[NSMutableArray alloc] initWithCapacity:messages.count];
    
    TGMediaPostingContext *postingContext = [[TGMediaPostingContext alloc] init];
    
    for (TGMessage *message in messages)
    {
        NSUInteger preparedStart = preparedMessages.count;
        bool messageAdded = false;
        
        TGBotContextResultAttachment *botContextResult = nil;
        TGReplyMarkupAttachment *replyMarkup = nil;
        TGWebPageMediaAttachment *parsedWebpage = nil;
        
        for (id attachment in message.mediaAttachments) {
            if ([attachment isKindOfClass:[TGWebPageMediaAttachment class]]) {
                parsedWebpage = attachment;
            } else if ([attachment isKindOfClass:[TGBotContextResultAttachment class]]) {
                botContextResult = attachment;
            } else if ([attachment isKindOfClass:[TGReplyMarkupAttachment class]]) {
                replyMarkup = attachment;
            }
        }
        
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                TGPreparedForwardedMessage *forwardedMessage = [[TGPreparedForwardedMessage alloc] initWithInnerMessage:message];
                if (!copyAssetsData)
                    forwardedMessage.replacingMid = message.mid;
                if (!copyAssetsData)
                {
                    id topic = message.contentProperties[@"ios6ForumTopicId"];
                    forwardedMessage.forumTopicId = [topic isKindOfClass:[TGMessageForumTopicContentProperty class]] ? ((TGMessageForumTopicContentProperty *)topic).topicId : ([topic isKindOfClass:[NSNumber class]] ? [topic intValue] : 0);
                }
                [preparedMessages addObject:forwardedMessage];
                
                messageAdded = true;
                break;
            }
        }
        if (messageAdded)
            continue;

        TGMessage *replyMessage = nil;
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
            {
                TGReplyMessageMediaAttachment *reply = (TGReplyMessageMediaAttachment *)attachment;
                replyMessage = reply.replyMessage != nil ? reply.replyMessage : [self _replyMessageForMessageId:reply.replyMessageId];
                if (replyMessage == nil && reply.replyMessageId != 0 && message.contentProperties[@"ios6ForumTopicId"] != nil)
                {
                    replyMessage = [[TGMessage alloc] init];
                    replyMessage.mid = reply.replyMessageId;
                    replyMessage.cid = message.cid;
                }
                break;
            }
        }
        
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            switch (attachment.type)
            {
                case TGLocationMediaAttachmentType:
                {
                    TGLocationMediaAttachment *locationAttachment = (TGLocationMediaAttachment *)attachment;
                    TGPreparedMapMessage *mapMessage = [[TGPreparedMapMessage alloc] initWithLatitude:locationAttachment.latitude longitude:locationAttachment.longitude venue:locationAttachment.venue period:locationAttachment.period replyMessage:replyMessage replyMarkup:replyMarkup];
                    if (!copyAssetsData)
                        mapMessage.replacingMid = message.mid;
                    [preparedMessages addObject:mapMessage];
                    messageAdded = true;
                    break;
                }
                case TGImageMediaAttachmentType:
                {
                    TGImageMediaAttachment *imageAttachment = (TGImageMediaAttachment *)attachment;
                    if (imageAttachment.imageId != 0)
                    {
                        TGPreparedRemoteImageMessage *remoteImageMessage = [[TGPreparedRemoteImageMessage alloc] initWithImageId:imageAttachment.imageId accessHash:imageAttachment.accessHash imageInfo:imageAttachment.imageInfo text:message.text entities:message.entities replyMessage:replyMessage botContextResult:botContextResult replyMarkup:replyMarkup];
                        if (!copyAssetsData)
                            remoteImageMessage.replacingMid = message.mid;
                        [preparedMessages addObject:remoteImageMessage];
                    }
                    else
                    {
                        if (message.contentProperties[@"downloadExternalImageInfo"] != nil)
                        {
                            TGDownloadExternalImageInfo *info = message.contentProperties[@"downloadExternalImageInfo"];
                            TGPreparedDownloadExternalImageMessage *downloadImageMessage = [[TGPreparedDownloadExternalImageMessage alloc] initWithSearchResult:info.searchResult imageInfo:imageAttachment.imageInfo text:message.text entities:message.entities replyMessage:replyMessage botContextResult:botContextResult replyMarkup:replyMarkup];
                            if (!copyAssetsData)
                                downloadImageMessage.replacingMid = message.mid;
                            [preparedMessages addObject:downloadImageMessage];
                        }
                        else if (message.contentProperties[@"mediaAsset"] != nil)
                        {
                            TGMediaAssetContentProperty *info = message.contentProperties[@"mediaAsset"];
                            TGPreparedAssetImageMessage *assetImageMessage = [[TGPreparedAssetImageMessage alloc] initWithAssetIdentifier:info.assetIdentifier imageInfo:imageAttachment.imageInfo text:message.text entities:message.entities useMediaCache:info.useMediaCache isCloud:info.isCloud document:false localDocumentId:0 fileSize:INT_MAX mimeType:nil attributes:nil replyMessage:replyMessage replyMarkup:replyMarkup messageLifetime:[self messageLifetime] groupedId:message.groupedId];
                            if (!copyAssetsData)
                                assetImageMessage.replacingMid = message.mid;
                            [preparedMessages addObject:assetImageMessage];
                            
                            [postingContext enqueueMessage:assetImageMessage];
                            assetImageMessage.postingContext = postingContext;
                        }
                        else
                        {
                            CGSize largestSize = CGSizeZero;
                            if ([imageAttachment.imageInfo imageUrlForLargestSize:&largestSize] != nil)
                            {
                                CGSize thumbnailSize = TGFitSize(largestSize, CGSizeMake(90, 90));
                                NSString *thumbnailUrl = [imageAttachment.imageInfo closestImageUrlWithSize:thumbnailSize resultingSize:&thumbnailSize];
                                CGSize imageSize = CGSizeZero;
                                NSString *imageUrl = [imageAttachment.imageInfo closestImageUrlWithSize:CGSizeMake(1136, 1146) resultingSize:&imageSize];
                             
                                if ([imageUrl hasPrefix:@"http://"] || [imageUrl hasPrefix:@"https://"])
                                {
                                    TGPreparedDownloadImageMessage *downloadImageMessage = [[TGPreparedDownloadImageMessage alloc] initWithImageInfo:imageAttachment.imageInfo text:message.text entities:message.entities replyMessage:replyMessage replyMarkup:replyMarkup];
                                    if (!copyAssetsData)
                                        downloadImageMessage.replacingMid = message.mid;
                                    [preparedMessages addObject:downloadImageMessage];
                                }
                                else if (thumbnailUrl != nil && imageUrl != nil)
                                {
                                    if (copyAssetsData)
                                    {
                                        NSData *imageData = nil;
                                        if ([imageUrl hasPrefix:@"file://"])
                                            imageData = [[NSData alloc] initWithContentsOfFile:[imageUrl substringFromIndex:@"file://".length]];
                                        else
                                            imageData = [[NSData alloc] initWithContentsOfFile:[[TGRemoteImageView sharedCache] pathForCachedData:imageUrl]];
                                        
                                        NSData *thumbnailData = nil;
                                        if ([thumbnailUrl hasPrefix:@"file://"])
                                            thumbnailData = [[NSData alloc] initWithContentsOfFile:[thumbnailUrl substringFromIndex:@"file://".length]];
                                        else
                                            thumbnailData = [[NSData alloc] initWithContentsOfFile:[[TGRemoteImageView sharedCache] pathForCachedData:thumbnailUrl]];
                                        
                                        if (imageData != nil && thumbnailData != nil)
                                        {
                                            TGPreparedLocalImageMessage *localImageMessage = [TGPreparedLocalImageMessage messageWithImageData:imageData imageSize:imageSize thumbnailData:thumbnailData thumbnailSize:thumbnailSize assetUrl:nil text:message.text entities:message.entities replyMessage:replyMessage replyMarkup:replyMarkup stickerDocuments:imageAttachment.embeddedStickerDocuments messageLifetime:[self messageLifetime] groupedId:message.groupedId];
                                            if (!copyAssetsData)
                                                localImageMessage.replacingMid = message.mid;
                                            [preparedMessages addObject:localImageMessage];
                                            
                                            [postingContext enqueueMessage:localImageMessage];
                                            localImageMessage.postingContext = postingContext;
                                        }
                                    }
                                    else
                                    {
                                        TGPreparedLocalImageMessage *localImageMessage = [TGPreparedLocalImageMessage messageWithLocalImageDataPath:imageUrl imageSize:imageSize localThumbnailDataPath:thumbnailUrl thumbnailSize:thumbnailSize assetUrl:nil text:message.text entities:message.entities replyMessage:replyMessage replyMarkup:replyMarkup stickerDocuments:imageAttachment.embeddedStickerDocuments messageLifetime:[self messageLifetime] groupedId:message.groupedId];
                                        if (!copyAssetsData)
                                            localImageMessage.replacingMid = message.mid;
                                        [preparedMessages addObject:localImageMessage];
                                        
                                        [postingContext enqueueMessage:localImageMessage];
                                        localImageMessage.postingContext = postingContext;
                                    }
                                }
                            }
                        }
                    }
                    
                    messageAdded = true;
                    break;
                }
                case TGVideoMediaAttachmentType:
                {
                    TGVideoMediaAttachment *videoAttachment = (TGVideoMediaAttachment *)attachment;
                    if (videoAttachment.videoId != 0)
                    {
                        int32_t fileSize = 0;
                        if ([videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:&fileSize] != nil)
                        {
                            TGPreparedRemoteVideoMessage *remoteVideoMessage = [[TGPreparedRemoteVideoMessage alloc] initWithVideoId:videoAttachment.videoId accessHash:videoAttachment.accessHash videoSize:videoAttachment.dimensions size:fileSize duration:videoAttachment.duration videoInfo:videoAttachment.videoInfo thumbnailInfo:videoAttachment.thumbnailInfo text:message.text entities:message.entities replyMessage:replyMessage replyMarkup:replyMarkup];
                            remoteVideoMessage.roundMessage = videoAttachment.roundMessage;
                            if (!copyAssetsData)
                                remoteVideoMessage.replacingMid = message.mid;
                            [preparedMessages addObject:remoteVideoMessage];
                        }
                    }
                    else if (videoAttachment.localVideoId != 0)
                    {
                        if (message.contentProperties[@"mediaAsset"] != nil)
                        {
                            int fileSize = INT_MAX;
                            [videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:&fileSize];
                            TGMediaAssetContentProperty *info = message.contentProperties[@"mediaAsset"];
                            TGPreparedAssetVideoMessage *assetVideoMessage = [[TGPreparedAssetVideoMessage alloc] initWithAssetIdentifier:info.assetIdentifier assetURL:info.assetURL localVideoId:videoAttachment.localVideoId imageInfo:videoAttachment.thumbnailInfo duration:videoAttachment.duration dimensions:videoAttachment.dimensions adjustments:info.editAdjustments useMediaCache:info.useMediaCache liveUpload:info.liveUpload passthrough:info.passthrough text:message.text entities:message.entities isCloud:info.isCloud document:false localDocumentId:0 fileSize:fileSize mimeType:nil attributes:nil replyMessage:replyMessage replyMarkup:replyMarkup stickerDocuments:videoAttachment.embeddedStickerDocuments roundMessage:info.roundMessage groupedId:message.groupedId];
                            if (!copyAssetsData)
                                assetVideoMessage.replacingMid = message.mid;
                            [preparedMessages addObject:assetVideoMessage];
                            
                            [postingContext enqueueMessage:assetVideoMessage];
                            assetVideoMessage.postingContext = postingContext;
                        }
                        else
                        {
                            int fileSize = 0;
                            NSString *videoUrl = [videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:&fileSize];
                            
                            CGSize thumbnailSize = CGSizeZero;
                            NSString *thumbnailUrl = nil;
                            CGSize largestSize = CGSizeZero;
                            if ([videoAttachment.thumbnailInfo imageUrlForLargestSize:&largestSize] != nil)
                            {
                                thumbnailSize = TGFitSize(largestSize, CGSizeMake(90, 90));
                                thumbnailUrl = [videoAttachment.thumbnailInfo closestImageUrlWithSize:thumbnailSize resultingSize:&thumbnailSize];
                            }
                            
                            if (videoUrl != nil && thumbnailUrl != nil)
                            {
                                if (copyAssetsData)
                                {
                                    TGPreparedLocalVideoMessage *localVideoMessage = [TGPreparedLocalVideoMessage messageByCopyingDataFromMedia:videoAttachment replyMessage:replyMessage replyMarkup:replyMarkup];
                                    localVideoMessage.text = message.text;
                                    localVideoMessage.entities = message.entities;
                                    if (!copyAssetsData)
                                        localVideoMessage.replacingMid = message.mid;
                                    [preparedMessages addObject:localVideoMessage];
                                }
                                else
                                {
                                    TGPreparedLocalVideoMessage *localVideoMessage = [TGPreparedLocalVideoMessage messageWithLocalVideoId:videoAttachment.localVideoId videoSize:videoAttachment.dimensions size:fileSize duration:videoAttachment.duration localThumbnailDataPath:thumbnailUrl thumbnailSize:thumbnailSize assetUrl:nil text:message.text entities:message.entities replyMessage:replyMessage replyMarkup:replyMarkup];
                                    if (!copyAssetsData)
                                        localVideoMessage.replacingMid = message.mid;
                                    [preparedMessages addObject:localVideoMessage];
                                }
                            }
                        }
                    }
                    messageAdded = true;
                    break;
                }
                case TGDocumentMediaAttachmentType:
                {
                    TGDocumentMediaAttachment *documentAttachment = (TGDocumentMediaAttachment *)attachment;
                    if (documentAttachment.documentId != 0)
                    {
                        TGPreparedRemoteDocumentMessage *remoteDocumentMessage = [[TGPreparedRemoteDocumentMessage alloc] initWithDocumentMedia:documentAttachment replyMessage:replyMessage botContextResult:botContextResult replyMarkup:replyMarkup];
                        if (!copyAssetsData)
                            remoteDocumentMessage.replacingMid = message.mid;
                        [preparedMessages addObject:remoteDocumentMessage];
                    }
                    else if (documentAttachment.localDocumentId != 0)
                    {
                        if (message.contentProperties[@"downloadDocumentUrl"] != nil)
                        {                            
                            TGDownloadDocumentUrl *documentUrl = message.contentProperties[@"downloadDocumentUrl"];
                            TGPreparedDownloadDocumentMessage *downloadDocumentMessage = [[TGPreparedDownloadDocumentMessage alloc] initWithGiphyId:documentUrl.giphyId documentUrl:documentUrl.documentUrl localDocumentId:documentAttachment.localDocumentId mimeType:documentAttachment.mimeType size:documentAttachment.size thumbnailInfo:documentAttachment.thumbnailInfo attributes:documentAttachment.attributes replyMessage:replyMessage replyMarkup:replyMarkup];
                            if (!copyAssetsData)
                                downloadDocumentMessage.replacingMid = message.mid;
                            [preparedMessages addObject:downloadDocumentMessage];
                        }
                        else if (message.contentProperties[@"cloudDocumentUrl"] != nil)
                        {
                            TGCloudDocumentUrlBookmark *documentUrlBookmark = message.contentProperties[@"cloudDocumentUrl"];
                            TGPreparedCloudDocumentMessage *cloudDocumentMessage = [[TGPreparedCloudDocumentMessage alloc] initWithDocumentUrl:documentUrlBookmark.documentUrl localDocumentId:documentAttachment.localDocumentId mimeType:documentAttachment.mimeType size:documentAttachment.size thumbnailInfo:documentAttachment.thumbnailInfo attributes:documentAttachment.attributes replyMessage:replyMessage replyMarkup:replyMarkup];
                            if (!copyAssetsData)
                                cloudDocumentMessage.replacingMid = message.mid;
                            [preparedMessages addObject:cloudDocumentMessage];
                        }
                        else if (message.contentProperties[@"downloadExternalGifInfo"] != nil) {
                            TGDownloadExternalGifInfo *info = message.contentProperties[@"downloadExternalGifInfo"];
                            TGPreparedDownloadExternalGifMessage *downloadGifMessage = [[TGPreparedDownloadExternalGifMessage alloc] initWithSearchResult:info.searchResult localDocumentId:documentAttachment.localDocumentId mimeType:documentAttachment.mimeType thumbnailInfo:documentAttachment.thumbnailInfo attributes:documentAttachment.attributes text:message.text entities:message.entities replyMessage:replyMessage botContextResult:botContextResult replyMarkup:replyMarkup];
                            if (!copyAssetsData)
                                downloadGifMessage.replacingMid = message.mid;
                            [preparedMessages addObject:downloadGifMessage];
                        }
                        else if (message.contentProperties[@"mediaAsset"] != nil) {
                            TGMediaAssetContentProperty *info = message.contentProperties[@"mediaAsset"];
                            
                            TGPreparedMessage *preparedAssetMessage = nil;
                            if (!info.isVideo)
                            {
                                TGPreparedAssetImageMessage *assetImageMessage = [[TGPreparedAssetImageMessage alloc] initWithAssetIdentifier:info.assetIdentifier imageInfo:documentAttachment.thumbnailInfo text:message.text entities:message.entities useMediaCache:false isCloud:info.isCloud document:true localDocumentId:documentAttachment.localDocumentId fileSize:documentAttachment.size mimeType:documentAttachment.mimeType attributes:documentAttachment.attributes replyMessage:replyMessage replyMarkup:replyMarkup messageLifetime:[self messageLifetime] groupedId:0];
                                preparedAssetMessage = assetImageMessage;
                            }
                            else
                            {
                                TGPreparedAssetVideoMessage *assetVideoMessage = [[TGPreparedAssetVideoMessage alloc] initWithAssetIdentifier:info.assetIdentifier assetURL:info.assetURL localVideoId:0 imageInfo:documentAttachment.thumbnailInfo duration:0 dimensions:CGSizeZero adjustments:nil useMediaCache:false liveUpload:false passthrough:false text:message.text entities:message.entities isCloud:info.isCloud document:true localDocumentId:documentAttachment.localDocumentId fileSize:documentAttachment.size mimeType:documentAttachment.mimeType attributes:documentAttachment.attributes replyMessage:replyMessage replyMarkup:replyMarkup stickerDocuments:nil roundMessage:info.roundMessage groupedId:message.groupedId];
                                preparedAssetMessage = assetVideoMessage;
                            }
                            if (!copyAssetsData)
                                preparedAssetMessage.replacingMid = message.mid;
                            [preparedMessages addObject:preparedAssetMessage];
                        }
                        else
                        {
                            CGSize thumbnailSize = CGSizeZero;
                            NSString *thumbnailUrl = nil;
                            CGSize largestSize = CGSizeZero;
                            if ([documentAttachment.thumbnailInfo imageUrlForLargestSize:&largestSize] != nil)
                            {
                                thumbnailSize = TGFitSize(largestSize, CGSizeMake(90, 90));
                                thumbnailUrl = [documentAttachment.thumbnailInfo closestImageUrlWithSize:thumbnailSize resultingSize:&thumbnailSize];
                            }
                            
                            if (documentAttachment.thumbnailInfo == nil || thumbnailUrl != nil)
                            {
                                if (copyAssetsData)
                                {
                                    TGPreparedLocalDocumentMessage *localDocumentMessage = [TGPreparedLocalDocumentMessage messageByCopyingDataFromMedia:documentAttachment replyMessage:replyMessage  replyMarkup:replyMarkup];
                                    if (!copyAssetsData)
                                        localDocumentMessage.replacingMid = message.mid;
                                    [preparedMessages addObject:localDocumentMessage];
                                }
                                else
                                {
                                    TGPreparedLocalDocumentMessage *localDocumentMessage = [TGPreparedLocalDocumentMessage messageWithLocalDocumentId:documentAttachment.localDocumentId size:documentAttachment.size mimeType:documentAttachment.mimeType localThumbnailDataPath:thumbnailUrl thumbnailSize:thumbnailSize attributes:documentAttachment.attributes replyMarkup:replyMarkup];
                                    if (!copyAssetsData)
                                        localDocumentMessage.replacingMid = message.mid;
                                    [preparedMessages addObject:localDocumentMessage];
                                }
                            }
                        }
                    }
                    
                    messageAdded = true;
                    break;
                }
                case TGAudioMediaAttachmentType:
                {
                    break;
                }
                case TGContactMediaAttachmentType:
                {
                    TGContactMediaAttachment *contactAttachment = (TGContactMediaAttachment *)attachment;
                    
                    TGPreparedContactMessage *contactMessage = [[TGPreparedContactMessage alloc] initWithUid:contactAttachment.uid firstName:contactAttachment.firstName lastName:contactAttachment.lastName phoneNumber:contactAttachment.phoneNumber vcard:contactAttachment.vcard replyMessage:replyMessage replyMarkup:replyMarkup];
                    if (!copyAssetsData)
                        contactMessage.replacingMid = message.mid;
                    [preparedMessages addObject:contactMessage];

                    messageAdded = true;
                    break;
                }
                case TGRichMessageMediaAttachmentType:
                {
                    TGRichMessage *richMessage = ((TGRichMessageMediaAttachment *)attachment).richMessage;
                    if (![TGRichMessageInput canSendRichMessage:richMessage])
                        break;
                    
                    TGPreparedRichMessage *preparedRichMessage = [[TGPreparedRichMessage alloc] initWithRichMessage:richMessage replyMessage:replyMessage replyMarkup:replyMarkup];
                    if (!copyAssetsData)
                        preparedRichMessage.replacingMid = message.mid;
                    [preparedMessages addObject:preparedRichMessage];
                    
                    messageAdded = true;
                    break;
                }
                case TGDiceMediaAttachmentType:
                case TGTodoMediaAttachmentType:
                {
                    TGPreparedStructuredMediaMessage *structuredMessage = [[TGPreparedStructuredMediaMessage alloc] initWithAttachment:(TGStructuredMediaAttachment *)attachment replyMessage:replyMessage replyMarkup:replyMarkup];
                    if (!copyAssetsData)
                        structuredMessage.replacingMid = message.mid;
                    [preparedMessages addObject:structuredMessage];
                    messageAdded = true;
                    break;
                }
                case TGPollMediaAttachmentType:
                {
                    TGPollMediaAttachment *pollAttachment = (TGPollMediaAttachment *)attachment;
                    if ([pollAttachment quiz] && [pollAttachment correctAnswerIndices].count == 0)
                        break;
                    
                    TGPreparedPollMessage *pollMessage = [[TGPreparedPollMessage alloc] initWithPoll:pollAttachment replyMessage:replyMessage replyMarkup:replyMarkup];
                    if (!copyAssetsData)
                        pollMessage.replacingMid = message.mid;
                    [preparedMessages addObject:pollMessage];
                    
                    messageAdded = true;
                    break;
                }
                default:
                    break;
            }
            
            if (messageAdded)
                break;
        }
        
        if (message.text.length != 0 && !(messageAdded && [[preparedMessages lastObject] isKindOfClass:[TGPreparedRichMessage class]]))
        {
            TGPreparedTextMessage *textMessage = [[TGPreparedTextMessage alloc] initWithText:message.text replyMessage:replyMessage disableLinkPreviews:((TGLinkPreviewsContentProperty *)message.contentProperties[@"linkPreviews"]).disableLinkPreviews parsedWebpage:parsedWebpage entities:message.entities botContextResult:botContextResult replyMarkup:replyMarkup];
            textMessage.messageLifetime = [self messageLifetime];
            if (!copyAssetsData)
                textMessage.replacingMid = message.mid;
            [preparedMessages addObject:textMessage];
        }
        if (message.contentProperties[TGMessageMediaSpoilerContentPropertyKey] != nil)
        {
            for (NSUInteger index = preparedStart; index < preparedMessages.count; index++)
                ((TGPreparedMessage *)preparedMessages[index]).hasMediaSpoiler = true;
        }
        if (!copyAssetsData)
        {
            id topic = message.contentProperties[@"ios6ForumTopicId"];
            int32_t topicId = [topic isKindOfClass:[TGMessageForumTopicContentProperty class]] ? ((TGMessageForumTopicContentProperty *)topic).topicId : ([topic isKindOfClass:[NSNumber class]] ? [topic intValue] : 0);
            for (NSUInteger index = preparedStart; index < preparedMessages.count; index++)
            {
                TGPreparedMessage *prepared = preparedMessages[index];
                prepared.forumTopicId = topicId;
                prepared.effectId = [TGMessageEffects effectIdForMessage:message];
                prepared.sendOptions = [TGMessageSendOptions optionsForMessage:message];
                id storedSender = message.contentProperties[@"onegramSendAs"];
                prepared.sendAs = [storedSender isKindOfClass:[TGSendAsPeer class]] ? storedSender : (TGPeerIdIsChannel(_conversationId) ? [TGSendAsPeer peerWithId:message.fromUid] : nil);
            }
        }
    }
    
    return preparedMessages;
}

- (bool)_copiesProtectedMessage:(TGMessage *)message
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingHistoryCopyProtected] || message.cid == 0 || message.cid > 0 || TGPeerIdIsSecretChat(message.cid))
        return false;
    return [TGDatabaseInstance() loadConversationWithId:message.cid].noForwards;
}

- (NSArray *)_createPreparedForwardMessagesFromMessages:(NSArray *)messages
{
    NSMutableArray *preparedMessages = [[NSMutableArray alloc] init];
    
    for (TGMessage *sourceMessage in messages)
    {
        TGForwardOptions *forwardOptions = [TGForwardOptions optionsForMessage:sourceMessage];
        TGMessage *message = forwardOptions.hideCaptions ? [TGForwardOptions messageByRemovingCaption:sourceMessage] : sourceMessage;
        if (message.mid < TGMessageLocalMidBaseline && [self _copiesProtectedMessage:message])
        {
            TGMessage *copiedMessage = [message copy];
            NSMutableArray *copiedAttachments = [[NSMutableArray alloc] init];
            for (TGMediaAttachment *attachment in copiedMessage.mediaAttachments)
            {
                if (attachment.type != TGForwardedMessageMediaAttachmentType && attachment.type != TGReplyMessageMediaAttachmentType)
                    [copiedAttachments addObject:attachment];
            }
            copiedMessage.mediaAttachments = copiedAttachments;
            [preparedMessages addObjectsFromArray:[self _createPreparedMessagesFromMessages:@[copiedMessage] copyAssetsData:true]];
        }
        else if (message.mid < TGMessageLocalMidBaseline)
        {
            TGMessage *innerMessage = [message copy];
            if (innerMessage.contentProperties != nil)
            {
                NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:innerMessage.contentProperties];
                [contentProperties removeObjectForKey:@"contentsRead"];
                [contentProperties removeObjectForKey:TGForwardOptionsContentPropertyKey];
                innerMessage.contentProperties = contentProperties;
            }
            innerMessage.containsUnseenMention = false;
            bool isForward = false;
            bool removeCaption = false;
            for (id attachment in innerMessage.mediaAttachments)
            {
                if (![self allowCaptionedMedia])
                {
                    if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
                    {
                        removeCaption = true;
                        continue;
                    }
                    else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
                    {
                        removeCaption = true;
                        continue;
                    }
                }
                if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
                    isForward = true;
            }
            if (removeCaption)
            {
                innerMessage.text = nil;
                innerMessage.entities = nil;
            }
            
            bool isOwnMessage = innerMessage.cid == TGTelegraphInstance.clientUserId && !isForward;
            bool keepForwarded = [self allowMessageForwarding] && !isOwnMessage && !forwardOptions.hideNames;
            TGPreparedForwardedMessage *preparedMessage = [[TGPreparedForwardedMessage alloc] initWithInnerMessage:innerMessage keepForwarded:keepForwarded];
            preparedMessage.forwardOptions = forwardOptions;
            [preparedMessages addObject:preparedMessage];
        }
        else
            [preparedMessages addObjectsFromArray:[self _createPreparedMessagesFromMessages:@[message] copyAssetsData:true]];
    }
    
    return preparedMessages;
}

- (bool)isFileImage:(NSString *)fileName mimeType:(NSString *)mimeType outAnimated:(bool *)outAnimated
{
    NSArray *imageFileExtensions = @[@"gif", @"png", @"jpg", @"jpeg"];
    NSArray *imageMimeTypes = @[@"image/gif"];
    
    NSString *extension = [fileName pathExtension];
    for (NSString *sampleExtension in imageFileExtensions)
    {
        if ([[extension lowercaseString] isEqualToString:sampleExtension])
        {
            if ([sampleExtension isEqualToString:@"gif"])
            {
                if (outAnimated)
                   *outAnimated = true;
            }
            return true;
        }
    }
    
    for (NSString *sampleMimeType in imageMimeTypes)
    {
        if ([mimeType isEqualToString:sampleMimeType])
        {
            if ([sampleMimeType isEqualToString:@"image/gif"])
            {
                if (outAnimated)
                   *outAnimated = true;
            }
            return true;
        }
    }
    
    return false;
}

- (NSArray *)_createPreparedMessagesFromFiles:(NSArray *)files asReplyToMessageId:(int32_t)replyMessageId
{
    TGMessage *replyMessage = nil;
    if (replyMessageId != 0)
        replyMessage = [self _replyMessageForMessageId:replyMessageId];
    
    NSMutableArray *preparedMessages = [[NSMutableArray alloc] init];
    
    for (NSDictionary *desc in files)
    {
        NSURL *fileUrl = desc[@"url"];
        if (fileUrl == nil)
            continue;
        
        NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:[fileUrl path] error:nil];
        if (attributes[NSFileSize] == nil || [attributes[NSFileSize] intValue] == 0)
            continue;
        
        if ([desc[@"type"] isEqualToString:@"image"])
        {
            CGFloat maximumSide = (CGFloat)[TGOnegramSettings sentPhotoMaximumSide];
            UIImage *image = [TGOnegramPhotoEncoder usesMemoryBoundedEncoding] ? [TGOnegramPhotoEncoder downsampledImageAtPath:[fileUrl path] maximumSide:maximumSide] : nil;
            if (image == nil)
                image = [[UIImage alloc] initWithContentsOfFile:[fileUrl path]];
            if (image != nil)
            {
                CGSize originalSize = image.size;
                originalSize.width *= image.scale;
                originalSize.height *= image.scale;
                
                CGSize imageSize = TGFitSize(originalSize, CGSizeMake(maximumSide, maximumSide));
                CGSize thumbnailSize = TGFitSize(originalSize, CGSizeMake(90, 90));
                
                __block NSData *imageData = nil;
                __block NSData *thumbnailData = nil;
                [TGOnegramPhotoEncoder performEncoding:^
                {
                    UIImage *fullImage = TGScaleImageToPixelSize(image, imageSize);
                    imageData = UIImageJPEGRepresentation(fullImage, 0.54f);
                    UIImage *previewImage = TGScaleImageToPixelSize(fullImage, TGFitSize(originalSize, [TGGenericModernConversationCompanion preferredInlineThumbnailSize]));
                    thumbnailData = UIImageJPEGRepresentation(previewImage, 0.9f);
                }];
                image = nil;
                
                TGPreparedLocalImageMessage *imageMessage = [TGPreparedLocalImageMessage messageWithImageData:imageData imageSize:imageSize thumbnailData:thumbnailData thumbnailSize:thumbnailSize assetUrl:nil text:nil entities:nil replyMessage:replyMessage replyMarkup:nil stickerDocuments:nil messageLifetime:[self messageLifetime] groupedId:0];
                [preparedMessages addObject:imageMessage];
            }
        }
        else if ([desc[@"type"] isEqualToString:@"video"])
        {
            
            
        }
        else
        {
            NSString *fileName = desc[@"fileName"];
            if (fileName == nil)
                fileName = [[fileUrl lastPathComponent] stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
            
            int size = [attributes[NSFileSize] intValue];
            
            UIImage *thumbnailImage = nil;
            CGSize thumbnailSize = CGSizeZero;
            CGSize imageSize = CGSizeZero;
            bool sendAsFile = true;
            
            NSNumber *videoDuration = nil;
        
            bool isAnimatedImage = false;
            if ([self isFileImage:fileName mimeType:desc[@"mimeType"] outAnimated:&isAnimatedImage])
            {
                UIImage *image = [[UIImage alloc] initWithContentsOfFile:[fileUrl path]];
                imageSize = image.size;
                if (image != nil && image.size.width * image.size.height <= 8096 * 8096)
                {
                    thumbnailSize = TGFitSize(image.size, [TGGenericModernConversationCompanion preferredInlineThumbnailSize]);
                    thumbnailImage = TGScaleImageToPixelSize(image, thumbnailSize);
                }
                
                if (!isAnimatedImage)
                {
                    if (![desc[@"forceAsFile"] boolValue])
                    {
                        sendAsFile = false;
                        
                        NSData *imageData = UIImageJPEGRepresentation(image, 0.54f);
                        UIImage *previewImage = TGScaleImageToPixelSize(image, TGFitSize(imageSize, [TGGenericModernConversationCompanion preferredInlineThumbnailSize]));
                        NSData *thumbnailData = UIImageJPEGRepresentation(previewImage, 0.9f);
                        
                        TGPreparedLocalImageMessage *imageMessage = [TGPreparedLocalImageMessage messageWithImageData:imageData imageSize:imageSize thumbnailData:thumbnailData thumbnailSize:thumbnailSize assetUrl:nil text:nil entities:nil replyMessage:replyMessage replyMarkup:nil stickerDocuments:nil messageLifetime:[self messageLifetime] groupedId:0];
                        if (desc[@"message"] != nil)
                        {
                            OGApplyEditTarget(imageMessage, desc);
                        }
                        [preparedMessages addObject:imageMessage];
                    }
                }
            } else if ([desc[@"mimeType"] isEqualToString:@"video/mp4"]) {
                UIImage *image = OGPlatformVideoThumbnailAtURL(fileUrl, 0.0, CGSizeMake(640.0f, 640.0f));
                NSTimeInterval platformDuration = 0.0;
                OGPlatformReadVideoMetadataAtURL(fileUrl, &platformDuration, NULL);
                
                if (image != nil) {
                    imageSize = image.size;
                    videoDuration = @(platformDuration);
                    
                    thumbnailSize = TGFitSize(image.size, [TGGenericModernConversationCompanion preferredInlineThumbnailSize]);
                    thumbnailImage = TGScaleImageToPixelSize(image, thumbnailSize);
                }
            }
            
            if (sendAsFile)
            {
                if ([fileName hasSuffix:@".webp"])
                {
                    NSError *dataError = nil;;
                    NSData *imgData = [NSData dataWithContentsOfFile:[fileUrl path] options:NSDataReadingMappedIfSafe error:&dataError];
                    if(dataError != nil) {
                        NSLog(@"imageFromWebP: error: %@", dataError.localizedDescription);
                    }
                    else
                    {
                        int width = 0, height = 0;
                        if(WebPGetInfo((uint8_t const *)[imgData bytes], [imgData length], &width, &height))
                        {
                            imageSize = CGSizeMake(width, height);
                        }
                    }
                }
                
                NSMutableArray *documentAttributes = [[NSMutableArray alloc] init];
                NSString *documentFileName = fileName;
                if (documentFileName.length == 0)
                    documentFileName = @"file";
                NSString *documentMimeType = desc[@"mimeType"];
                if (isAnimatedImage && documentFileName.pathExtension.length == 0)
                    documentFileName = [documentFileName stringByAppendingString:@".gif"];
                if (isAnimatedImage && documentMimeType.length == 0)
                    documentMimeType = @"image/gif";
                
                if ([desc[@"isAnimation"] isEqualToNumber:@true])
                    isAnimatedImage = true;
                
                if (videoDuration) {
                    [documentAttributes addObject:[[TGDocumentAttributeVideo alloc] initWithRoundMessage:false size:imageSize duration:[videoDuration intValue]]];
                }
                
                [documentAttributes addObject:[[TGDocumentAttributeFilename alloc] initWithFilename:documentFileName]];
                if (imageSize.width > FLT_EPSILON && imageSize.height > FLT_EPSILON)
                    [documentAttributes addObject:[[TGDocumentAttributeImageSize alloc] initWithSize:imageSize]];
                if (isAnimatedImage)
                    [documentAttributes addObject:[[TGDocumentAttributeAnimated alloc] init]];
                if ([fileName hasSuffix:@".webp"])
                {
                    [documentAttributes addObject:[[TGDocumentAttributeSticker alloc] init]];
                }
                TGPreparedLocalDocumentMessage *preparedMessage = [TGPreparedLocalDocumentMessage messageWithTempDocumentPath:[fileUrl path] size:(int32_t)size mimeType:documentMimeType thumbnailImage:thumbnailImage thumbnailSize:thumbnailSize attributes:documentAttributes text:desc[@"caption"] entities:nil replyMessage:replyMessage replyMarkup:nil];
                if (desc[@"message"] != nil)
                {
                    OGApplyEditTarget(preparedMessage, desc);
                }
                [preparedMessages addObject:preparedMessage];
            }
        }
    }
    
    return preparedMessages;
}

- (void)_applyPendingReply:(TGPendingReply *)pendingReply toPreparedMessages:(NSArray *)preparedMessages
{
    if (pendingReply == nil)
        return;

    TGMessage *sourceMessage = pendingReply.message;
    bool crossChat = pendingReply.peerId != 0 && pendingReply.peerId != _conversationId;
    bool fragmentApplied = [self encryptUploads];
    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        if ([preparedMessage isKindOfClass:[TGPreparedForwardedMessage class]] || preparedMessage.replacingMid != 0)
            continue;

        TGMessage *replyMessage = preparedMessage.replyMessage;
        if (crossChat)
        {
            if (replyMessage != nil && replyMessage.mid != sourceMessage.mid)
                continue;
            preparedMessage.replyMessage = sourceMessage;
            preparedMessage.replyPeerId = pendingReply.peerId;
        }
        else if (replyMessage == nil || replyMessage.mid != sourceMessage.mid)
            continue;

        if (fragmentApplied)
            continue;
        fragmentApplied = true;

        NSString *quoteText = pendingReply.quoteText;
        preparedMessage.replyQuoteText = quoteText;
        preparedMessage.replyQuoteOffset = pendingReply.quoteOffset;
        preparedMessage.replyPollOption = quoteText.length != 0 ? nil : pendingReply.pollOption;

        NSString *sourceText = sourceMessage.caption.length != 0 ? sourceMessage.caption : sourceMessage.text;
        NSRange quoteRange = NSMakeRange((NSUInteger)MAX(0, pendingReply.quoteOffset), quoteText.length);
        if (quoteText.length != 0 && NSMaxRange(quoteRange) <= sourceText.length && [[sourceText substringWithRange:quoteRange] isEqualToString:quoteText])
            preparedMessage.replyQuoteEntities = OGEntitiesClippedToPart(sourceMessage.entities, quoteRange);
    }
}

- (NSArray *)_sendPreparedMessages:(NSArray *)preparedMessages automaticallyAddToList:(bool)automaticallyAddToList withIntent:(TGSendMessageIntent)intent pendingReply:(TGPendingReply *)pendingReply
{
    [self _applyPendingReply:pendingReply toPreparedMessages:preparedMessages];
#if OG_PLUGINS_AVAILABLE
    if (intent == TGSendMessageIntentSendOther && preparedMessages.count != 0 && [TGPluginHost interceptsOutgoingMessages])
    {
        [self _sendMediaMessagesAfterPlugins:preparedMessages automaticallyAddToList:automaticallyAddToList withIntent:intent];
        return @[];
    }
#endif
    return [self _sendPreparedMessages:preparedMessages automaticallyAddToList:automaticallyAddToList withIntent:intent];
}

#if OG_PLUGINS_AVAILABLE
- (void)_sendMediaMessagesAfterPlugins:(NSArray *)preparedMessages automaticallyAddToList:(bool)automaticallyAddToList withIntent:(TGSendMessageIntent)intent
{
    NSMutableArray *allowedMessages = [[NSMutableArray alloc] init];
    __block NSUInteger remainingCount = preparedMessages.count;
    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        if ([preparedMessage isKindOfClass:[TGPreparedForwardedMessage class]] || preparedMessage.replacingMid != 0)
        {
            [self _sendPreparedMessages:preparedMessages automaticallyAddToList:automaticallyAddToList withIntent:intent];
            return;
        }
    }
    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        NSString *caption = preparedMessage.text;
        NSArray *entities = preparedMessage.entities;
        int32_t replyMessageId = preparedMessage.replyMessageId;
        [TGPluginHost processOutgoingCaption:caption entities:entities peerId:_conversationId replyMessageId:replyMessageId completion:^(NSString *resultCaption, NSArray *resultEntities, int32_t resultReply, bool cancelled)
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                if (cancelled)
                    [preparedMessage.postingContext cancelPreparedMessage:preparedMessage];
                else
                {
                    if (!TGStringCompare(resultCaption, caption) && (resultCaption.length != 0 || caption.length != 0))
                        preparedMessage.text = resultCaption;
                    if (resultEntities != entities)
                        preparedMessage.entities = resultEntities;
                    if (resultReply != replyMessageId)
                        preparedMessage.replyMessage = [self _replyMessageForMessageId:resultReply];
                    [allowedMessages addObject:preparedMessage];
                }
                remainingCount--;
                if (remainingCount == 0 && allowedMessages.count != 0)
                    [self _sendPreparedMessages:allowedMessages automaticallyAddToList:automaticallyAddToList withIntent:intent];
            }];
        }];
    }
}
#endif

- (void)_applyPendingEffectToPreparedMessages:(NSArray *)preparedMessages intent:(TGSendMessageIntent)intent
{
    if (intent == TGSendMessageIntentEditMedia || !TGPeerIdIsUser(_conversationId))
        return;

    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        if (preparedMessage.replacingMid != 0)
            return;
        if (preparedMessage.botContextResult != nil)
            continue;
        if (preparedMessage.effectId == 0)
            preparedMessage.effectId = [TGMessageEffects takePendingEffectIdForPeerId:_conversationId];
        return;
    }
}

- (void)_applyPendingSendOptionsToPreparedMessages:(NSArray *)preparedMessages intent:(TGSendMessageIntent)intent
{
    if (intent == TGSendMessageIntentEditMedia || preparedMessages.count == 0)
        return;

    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        if (preparedMessage.replacingMid != 0 || preparedMessage.targetMessageId != 0)
            return;
    }

    TGMessageSendOptions *sendOptions = [TGScheduledMessages supportsPeerId:_conversationId] ? [TGMessageSendOptions takePendingOptionsForPeerId:_conversationId] : nil;
    if (sendOptions == nil && [TGOnegramGhostPolicy sendsSilentlyInPeerId:_conversationId])
        sendOptions = [[TGMessageSendOptions alloc] initWithSilent:true scheduleDate:0];
    if (sendOptions == nil)
        return;

    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        if (preparedMessage.sendOptions == nil)
            preparedMessage.sendOptions = sendOptions;
    }
}

- (void)_refreshMessageItemsWithEffects
{
    __weak TGGenericModernConversationCompanion *weakSelf = self;
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableDictionary *messages = [[NSMutableDictionary alloc] init];
        for (TGMessageModernConversationItem *item in strongSelf->_items)
        {
            if ([TGMessageEffects effectIdForMessage:item->_message] != 0)
                messages[@(item->_message.mid)] = item->_message;
        }
        if (messages.count != 0)
            [strongSelf updateMessagesLive:messages animated:false];
    }];
}

- (NSArray *)_sendPreparedMessages:(NSArray *)preparedMessages automaticallyAddToList:(bool)automaticallyAddToList withIntent:(TGSendMessageIntent)intent
{
#ifdef DEBUG
    NSAssert([TGGenericModernConversationCompanion isMessageQueue], @"Should be called on message queue");
#endif
    [self _applyPendingEffectToPreparedMessages:preparedMessages intent:intent];
    [self _applyPendingSendOptionsToPreparedMessages:preparedMessages intent:intent];
    
    if ([self _requestPaidMessagesConfirmationForPreparedMessages:preparedMessages automaticallyAddToList:automaticallyAddToList intent:intent])
        return @[];

    if (preparedMessages.count != 0 && intent != TGSendMessageIntentEditMedia && [TGOnegramGhostPolicy suppressesReadingInPeerId:_conversationId] && [TGOnegramGhostPolicy readsHistoryAfterSendingInPeerId:_conversationId])
    {
        __weak TGGenericModernConversationCompanion *weakSelf = self;
        TGDispatchOnMainThread(^
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            TGModernConversationController *controller = strongSelf.controller;
            [controller readHistoryIgnoringGhostMode];
        });
    }

    NSMutableArray *preparedActions = [[NSMutableArray alloc] init];
    NSMutableArray *addedMessages = [[NSMutableArray alloc] init];
    
    NSMutableArray *addToDatabaseMessages = [[NSMutableArray alloc] init];
    NSMutableArray *replaceInDatabaseMessages = [[NSMutableArray alloc] init];
    
    NSMutableArray *forwardedMessages = [[NSMutableArray alloc] init];
    
    bool showStickersRestrictedAlert = false;
    bool showMediaRestrictedAlert = false;
    
    for (TGPreparedMessage *preparedMessage in preparedMessages)
    {
        [self _setupPreparedMessage:preparedMessage];
        int32_t minLifetime = 0;
        
        if ([preparedMessage isKindOfClass:[TGPreparedLocalDocumentMessage class]]) {
            for (id attribute in ((TGPreparedLocalDocumentMessage *)preparedMessage).attributes) {
                if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]] && ((TGDocumentAttributeAudio *)attribute).isVoice) {
                        minLifetime = ((TGDocumentAttributeAudio *)attribute).duration + 1;
                    break;
                }
            }
        }
        else if ([preparedMessage isKindOfClass:[TGPreparedRemoteDocumentMessage class]]) {
            for (id attribute in ((TGPreparedRemoteDocumentMessage *)preparedMessage).attributes) {
                if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]] && ((TGDocumentAttributeAudio *)attribute).isVoice) {
                    minLifetime = ((TGDocumentAttributeAudio *)attribute).duration + 1;
                    break;
                }
            }
        }
        else if ([preparedMessage isKindOfClass:[TGPreparedLocalVideoMessage class]])
            minLifetime = (int32_t)ceil(((TGPreparedLocalVideoMessage *)preparedMessage).duration);
        else if ([preparedMessage isKindOfClass:[TGPreparedRemoteVideoMessage class]])
            minLifetime = (int32_t)ceil(((TGPreparedRemoteVideoMessage *)preparedMessage).duration);
        else if ([preparedMessage isKindOfClass:[TGPreparedAssetVideoMessage class]])
            minLifetime = (int32_t)ceil(((TGPreparedAssetVideoMessage *)preparedMessage).duration);
        
        {
            if ([self messageLifetime] != 0) {
                preparedMessage.messageLifetime = MAX(preparedMessage.messageLifetime, MAX([self messageLifetime], minLifetime));
            }
            
            if (preparedMessage.randomId == 0)
            {
                int64_t randomId = 0;
                arc4random_buf(&randomId, sizeof(randomId));
                preparedMessage.randomId = randomId;
            }
            
            if (preparedMessage.targetMessageId != 0)
            {
                preparedMessage.mid = preparedMessage.targetMessageId + TGMessageLocalMidEditBaseline;
                preparedMessage.date = INT32_MAX;
            }
            else
            {
                if (preparedMessage.mid == 0)
                    preparedMessage.mid = [[TGDatabaseInstance() generateLocalMids:1][0] intValue];
                preparedMessage.date = (int)OGRemoteClockTime();
            }
            
            TGMessage *message = [preparedMessage message];
            if (message == nil)
            {
                TGLog(@"***** Failed to generate message from prepared message");
                continue;
            }
            
            if (![self allowMessageEntities]) {
                TGMessageEntitiesAttachment *entities = nil;
                NSMutableArray *attachments = [[NSMutableArray alloc] initWithArray:message.mediaAttachments];
                for (NSInteger index = 0; index < (NSInteger)attachments.count; index++) {
                    if ([attachments[index] isKindOfClass:[TGBotContextResultAttachment class]]) {
                        [attachments removeObjectAtIndex:index];
                        index--;
                    } else if ([attachments[index] isKindOfClass:[TGViaUserAttachment class]]) {
                        [attachments removeObjectAtIndex:index];
                        index--;
                    } else if ([attachments[index] isKindOfClass:[TGMessageEntitiesAttachment class]]) {
                        entities = attachments[index];
                        [attachments removeObjectAtIndex:index];
                        index--;
                    }
                }
                
                message.mediaAttachments = attachments;
                
                if (message.text.length != 0) {
                    NSMutableArray *inlineLinkEntities = [[NSMutableArray alloc] init];
                    for (id entity in entities.entities) {
                        if ([entity isKindOfClass:[TGMessageEntityTextUrl class]]) {
                            [inlineLinkEntities addObject:entity];
                        }
                    }
                    
                    [inlineLinkEntities sortUsingComparator:^NSComparisonResult(TGMessageEntityTextUrl *url1, TGMessageEntityTextUrl *url2) {
                        return (url1.range.location + url1.range.length) < (url2.range.location + url2.range.length) ? NSOrderedAscending : NSOrderedDescending;
                    }];
                    
                    NSMutableString *text = [[NSMutableString alloc] initWithString:message.text];
                    
                    for (NSInteger index = 0; index < (NSInteger)inlineLinkEntities.count; index++) {
                        TGMessageEntityTextUrl *url = inlineLinkEntities[index];
                        
                        NSInteger rangeEnd = url.range.location + url.range.length;
                        
                        NSString *insertString = [[NSString alloc] initWithFormat:@" (%@)", url.url];
                        
                        [text insertString:insertString atIndex:rangeEnd];
                        
                        for (NSInteger k = index + 1; k < (NSInteger)inlineLinkEntities.count; k++) {
                            TGMessageEntityTextUrl *nextUrl = inlineLinkEntities[k];
                            NSInteger nextRangeEnd = nextUrl.range.location + nextUrl.range.length;
                            if (nextRangeEnd >= rangeEnd) {
                                [inlineLinkEntities replaceObjectAtIndex:k withObject:[[TGMessageEntityTextUrl alloc] initWithRange:NSMakeRange(nextUrl.range.location + insertString.length, nextUrl.range.length) url:nextUrl.url]];
                            }
                        }
                    }
                    
                    message.text = text;
                }
            }
            
            if (![self allowMessageForwarding]) {
                NSMutableArray *attachments = [[NSMutableArray alloc] initWithArray:message.mediaAttachments];
                for (NSInteger index = 0; index < (NSInteger)attachments.count; index++) {
                    if ([attachments[index] isKindOfClass:[TGReplyMarkupAttachment class]]) {
                        [attachments removeObjectAtIndex:index];
                        index--;
                    }
                }
                
                message.mediaAttachments = attachments;
            }
            
            message.layer = [self layer];
            
            message.outgoing = true;
            message.fromUid = self.messageAuthorPeerId;
            message.toUid = self.conversationId;
            message.deliveryState = TGMessageDeliveryStatePending;
            message.sortKey = TGMessageSortKeyMake(_conversationId, TGMessageSpaceImportant, (int32_t)message.date, message.mid);
            message.cid = _conversationId;
            [preparedMessage applyThreadToMessage:message];
            [preparedMessage applyReplyFragmentToMessage:message];
            [self _setupOutgoingMessage:message];
            
            bool isMedia = false;
            bool isSticker = false;
            bool isGif = false;
            bool isGame = false;
            bool isInline = false;
            for (id media in message.mediaAttachments) {
                if ([media isKindOfClass:[TGImageMediaAttachment class]]) {
                    isMedia = true;
                } else if ([media isKindOfClass:[TGLocationMediaAttachment class]]) {
                } else if ([media isKindOfClass:[TGContactMediaAttachment class]]) {
                } else if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
                    if (((TGDocumentMediaAttachment *)media).isSticker) {
                        isSticker = true;
                    } else if (((TGDocumentMediaAttachment *)media).isAnimated) {
                        isGif = true;
                    } else {
                        isMedia = true;
                    }
                } else if ([media isKindOfClass:[TGAudioMediaAttachment class]]) {
                    isMedia = true;
                } else if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
                    isMedia = true;
                } else if ([media isKindOfClass:[TGBotContextResultAttachment class]]) {
                    isInline = true;
                } else if ([media isKindOfClass:[TGGameMediaAttachment class]]) {
                    isGame = true;
                } else if ([media isKindOfClass:[TGInvoiceMediaAttachment class]]) {
                    isMedia = true;
                }
            }
            
            if (isSticker && ![self canSendStickers]) {
                showStickersRestrictedAlert = true;
                continue;
            } else if (isMedia && ![self canSendMedia]) {
                showMediaRestrictedAlert = true;
                continue;
            } else if (isGif && ![self canSendGifs]) {
                showMediaRestrictedAlert = true;
                continue;
            } else if (isGame && ![self canSendGames]) {
                showMediaRestrictedAlert = true;
                continue;
            } else if (isInline && ![self canSendInline]) {
                showMediaRestrictedAlert = true;
                continue;
            }
            
            if ([self _messagesNeedRandomId])
                message.randomId = preparedMessage.randomId;
            
            if ([self suppressesOutgoingUnreadContents]) {
                NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:message.contentProperties];
                contentProperties[@"contentsRead"] = [[TGMessageViewedContentProperty alloc] init];
                message.contentProperties = contentProperties;
            }
            
            NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithDictionary:@{
                @"preparedMessage": preparedMessage
            }];
            [options addEntriesFromDictionary:[self _optionsForMessageActions]];
            
            [preparedActions addObject:@{
                @"action": [self _sendMessagePathForMessageId:preparedMessage.mid],
                @"options": options
            }];
            
            [addedMessages addObject:message];
            
            if (preparedMessage.replacingMid != 0)
                [replaceInDatabaseMessages addObject:@[@(preparedMessage.replacingMid), message]];
            else
                [addToDatabaseMessages addObject:message];
            
            if (preparedMessage.executeOnAdd) {
                preparedMessage.executeOnAdd();
            }
        }
    }
    
    for (TGPreparedMessage *preparedMessage in forwardedMessages)
    {
        if (preparedMessage.randomId == 0)
        {
            int64_t randomId = 0;
            arc4random_buf(&randomId, sizeof(randomId));
            preparedMessage.randomId = randomId;
        }
        
        if (preparedMessage.mid == 0)
            preparedMessage.mid = [[TGDatabaseInstance() generateLocalMids:1][0] intValue];
        
        preparedMessage.date = (int)OGRemoteClockTime();
        
        TGMessage *message = [preparedMessage message];
        if (message == nil)
        {
            TGLog(@"***** Failed to generate message from prepared message");
            continue;
        }
        
        message.layer = [self layer];
        
        message.outgoing = true;
        message.fromUid = self.messageAuthorPeerId;
        message.toUid = self.conversationId;
        message.deliveryState = TGMessageDeliveryStatePending;
        message.sortKey = TGMessageSortKeyMake(_conversationId, TGMessageSpaceImportant, (int32_t)message.date, message.mid);
        message.cid = _conversationId;
        [preparedMessage applyThreadToMessage:message];
        [preparedMessage applyReplyFragmentToMessage:message];
        [self _setupOutgoingMessage:message];
        
        if ([self _messagesNeedRandomId])
            message.randomId = preparedMessage.randomId;
        
        if ([self suppressesOutgoingUnreadContents]) {
            NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:message.contentProperties];
            contentProperties[@"contentsRead"] = [[TGMessageViewedContentProperty alloc] init];
            message.contentProperties = contentProperties;
        }
        
        NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithDictionary:@{
                                                                                         @"preparedMessage": preparedMessage
                                                                                         }];
        [options addEntriesFromDictionary:[self _optionsForMessageActions]];
        
        [preparedActions addObject:@{
                                     @"action": [self _sendMessagePathForMessageId:preparedMessage.mid],
                                     @"options": options
                                     }];
        
        [addedMessages addObject:message];
        
        if (preparedMessage.replacingMid != 0)
            [replaceInDatabaseMessages addObject:@[@(preparedMessage.replacingMid), message]];
        else
            [addToDatabaseMessages addObject:message];
    }
    
    if (addToDatabaseMessages.count != 0)
    {
        if (TGPeerIdIsChannel(_conversationId)) {
            [TGDatabaseInstance() addMessagesToChannel:_conversationId messages:addToDatabaseMessages deleteMessages:nil unimportantGroups:nil addedHoles:nil removedHoles:nil removedUnimportantHoles:nil updatedMessageSortKeys:nil returnGroups:false keepUnreadCounters:false skipFeedUpdate:true changedMessages:nil];
        } else {
            [TGDatabaseInstance() transactionAddMessages:addToDatabaseMessages updateConversationDatas:nil notifyAdded:false];
        }
        
        [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messages", [self _conversationIdPathComponent]] resource:[[SGraphObjectNode alloc] initWithObject:addToDatabaseMessages]];
    }
    
    if (replaceInDatabaseMessages.count != 0)
    {
        [TGDatabaseInstance() dispatchOnDatabaseThread:^
        {
            NSMutableArray *messageUpdates = [[NSMutableArray alloc] init];
            
            for (NSArray *pair in replaceInDatabaseMessages)
            {
                TGMessage *updatedMessage = pair[1];
                
                std::vector<TGDatabaseMessageFlagValue> flags;
                flags.push_back((TGDatabaseMessageFlagValue){ .flag = TGDatabaseMessageFlagMid, .value = updatedMessage.mid });
                flags.push_back((TGDatabaseMessageFlagValue){ .flag = TGDatabaseMessageFlagDeliveryState, .value = updatedMessage.deliveryState });
                flags.push_back((TGDatabaseMessageFlagValue){ .flag = TGDatabaseMessageFlagDate, .value = (int)updatedMessage.date });
                
                TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:[pair[0] intValue] peerId:_conversationId];
                if (message != nil) {
                    message.mid = updatedMessage.mid;
                    message.deliveryState = updatedMessage.deliveryState;
                    message.date = updatedMessage.date;
                    [messageUpdates addObject:[[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:_conversationId messageId:[pair[0] intValue] message:message dispatchEdited:false]];
                }
            }
            
            [TGDatabaseInstance() transactionUpdateMessages:messageUpdates updateConversationDatas:nil];
        } synchronous:false];
    }
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        for (NSDictionary *action in preparedActions)
        {
            [ActionStageInstance() requestActor:action[@"action"] options:action[@"options"] watcher:self];
            if ([ActionStageInstance() executingActorWithPath:action[@"action"]] != nil)
                [ActionStageInstance() requestActor:action[@"action"] options:action[@"options"] watcher:TGTelegraphInstance];
        }
    }];
    
    if (automaticallyAddToList && intent != TGSendMessageIntentEditMedia)
    {
        if (intent == TGSendMessageIntentSendText)
            [self lockSendMessageSemaphore];
        
        TGModernConversationAddMessageIntent addIntent = TGModernConversationAddMessageIntentGeneric;
        switch (intent)
        {
            case TGSendMessageIntentSendText:
                addIntent = TGModernConversationAddMessageIntentSendTextMessage;
                break;
            case TGSendMessageIntentSendOther:
                addIntent = TGModernConversationAddMessageIntentSendOtherMessage;
                break;
            default:
                break;
        }
        
        if ((_manualMessageManagement && [self shouldFastScrollDown]) || _moreMessagesAvailableBelow)
        {
            if (addIntent == TGModernConversationAddMessageIntentSendTextMessage || addIntent == TGModernConversationAddMessageIntentSendOtherMessage)
                [self _performFastScrollDown:addIntent == TGModernConversationAddMessageIntentSendTextMessage becauseOfNavigation:false];
        }
        else
            [self _addMessages:addedMessages animated:true intent:addIntent];
    }
    
    if (showStickersRestrictedAlert || showMediaRestrictedAlert) {
        TGDispatchOnMainThread(^{
            if (showStickersRestrictedAlert) {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Group.ErrorSendRestrictedStickers") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            } else if (showMediaRestrictedAlert) {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Group.ErrorSendRestrictedMedia") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            }
        });
    }
    
    TGDispatchOnMainThread(^
    {
        [TGAppDelegateInstance.rootController.dialogListController maybeDismissSearchResults];
    });
    
    return addedMessages;
}

- (void)_performFastScrollDown:(bool)becauseOfSendTextAction becauseOfNavigation:(bool)becauseOfNavigation
{
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        const int32_t unbounded = INT_MAX;
        [TGDatabaseInstance() loadMessagesFromConversation:_conversationId maxMid:unbounded maxDate:unbounded maxLocalMid:unbounded atMessageId:0 limit:20 extraUnread:false completion:^(NSArray *messages, __unused bool historyExistsBelow)
        {
            NSMutableArray *sortedTopMessages = [[NSMutableArray alloc] initWithArray:messages];
            [sortedTopMessages sortUsingComparator:^NSComparisonResult(TGMessage *message1, TGMessage *message2)
            {
                NSTimeInterval date1 = message1.date;
                NSTimeInterval date2 = message2.date;
                
                if (ABS(date1 - date2) < DBL_EPSILON)
                {
                    if (message1.mid > message2.mid)
                        return NSOrderedAscending;
                    else
                        return NSOrderedDescending;
                }
                
                return date1 > date2 ? NSOrderedAscending : NSOrderedDescending;
            }];
            
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                _moreMessagesAvailableBelow = false;
                _moreMessagesAvailableAbove = true;
                
                TGModernConversationAddMessageIntent scrollIntent = TGModernConversationAddMessageIntentSendOtherMessage;
                if (becauseOfNavigation)
                    scrollIntent = TGModernConversationAddMessageIntentGeneric;
                else if (becauseOfSendTextAction)
                    scrollIntent = TGModernConversationAddMessageIntentSendTextMessage;
                
                [self _replaceMessagesWithFastScroll:sortedTopMessages intent:scrollIntent scrollToMessageId:0 peerId:0 scrollBackMessageId:0 animated:!becauseOfNavigation];
            }];
        }];
    } synchronous:false];
}

- (bool)canDeleteAllMessages
{
    return _conversationId != TGTelegraphInstance.clientUserId && [super canDeleteAllMessages];
}

- (void)controllerClearedConversation
{
    if (_conversationId == TGTelegraphInstance.clientUserId)
        return;

    if (TGPeerIdIsChannel(_conversationId)) {
        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
        [progressWindow show:true];
        TLRPCchannels_deleteHistory$channels_deleteHistory *deleteHistory = [[TLRPCchannels_deleteHistory$channels_deleteHistory alloc] init];
        deleteHistory.max_id = INT32_MAX - 1;
        [TGDatabaseInstance() dispatchOnDatabaseThread:^{
            [TGDatabaseInstance() channelMessages:_conversationId maxTransparentSortKey:TGMessageTransparentSortKeyUpperBound(_conversationId) count:1 important:false mode:TGChannelHistoryRequestEarlier completion:^(NSArray *messages, __unused bool hasLater) {
                TGMessage *message = messages.firstObject;
                if (message != nil) {
                    deleteHistory.max_id = message.mid + 1;
                }
            }];
        } synchronous:true];
        TLInputChannel$inputChannel *inputChannel = [[TLInputChannel$inputChannel alloc] init];
        inputChannel.channel_id = TGChannelIdFromPeerId(_conversationId);
        inputChannel.access_hash = [self requestAccessHash];
        deleteHistory.channel = inputChannel;
        int64_t peerId = _conversationId;
        int64_t accessHash = [self requestAccessHash];
        NSMutableArray *attachedPeerIds = [[NSMutableArray alloc] init];
        if ([self attachedPeerId] != 0) {
            [attachedPeerIds addObject:@([self attachedPeerId])];
        }
        [[[[[TGTelegramNetworking instance] requestSignal:deleteHistory] mapToSignal:^SSignal *(id) {
            TLRPCmessages_getHistory$messages_getHistory *getHistory = [[TLRPCmessages_getHistory$messages_getHistory alloc] init];
            TLInputPeer$inputPeerChannel *inputPeer = [[TLInputPeer$inputPeerChannel alloc] init];
            inputPeer.channel_id = TGChannelIdFromPeerId(peerId);
            inputPeer.access_hash = accessHash;
            getHistory.peer = inputPeer;
            getHistory.offset_id = 1;
            getHistory.offset_date = 0;
            getHistory.add_offset = -1;
            getHistory.max_id = INT32_MAX - 1;
            getHistory.limit = 2;
            
            
            return [[[TGTelegramNetworking instance] requestSignal:getHistory] mapToSignal:^SSignal *(TLmessages_Messages *result)
            {
                [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
                NSMutableArray *messages = [[NSMutableArray alloc] init];
                for (id desc in result.messages) {
                    [messages addObject:[[TGMessage alloc] initWithTelegraphMessageDesc:desc]];
                }
                return [TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id{
                    [TGDatabaseInstance() updateChannelPinnedMessageId:peerId pinnedMessageId:0 hidden:nil];
                    [TGDatabaseInstance() transactionAddMessages:messages notifyAddedMessages:false removeMessages:nil updateMessages:nil updatePeerDrafts:nil removeMessagesInteractive:nil keepDates:false removeMessagesInteractiveForEveryone:false updateConversationDatas:nil applyIncomingReadStates:nil applyMaxOutgoingReadIds:nil applyMaxOutgoingReadDates:nil applyUnreadMarks:nil readHistoryForPeerIds:nil resetPeerReadStates:nil resetPeerUnseenMentionsStates:nil clearConversationsWithPeerIds:attachedPeerIds clearConversationsInteractive:false removeConversationsWithPeerIds:nil updatePinnedConversations:nil synchronizePinnedConversations:false forceReplacePinnedConversations:false readMessageContentsInteractive:nil deleteEarlierHistory:@{@(peerId): @(INT32_MAX - 1)} updateFeededChannels:nil newlyJoinedFeedId:nil synchronizeFeededChannels:false calculateUnreadChats:false];
                    return messages;
                }];
            }];
        }] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *replacedMessages) {
            [TGModernConversationCompanion dispatchOnMessageQueue:^{
                [self _replaceMessages:replacedMessages];
            }];
        } error:^(__unused id error) {
            [progressWindow dismiss:true];
        } completed:^{
            [progressWindow dismissWithSuccess];
        }];
    } else {
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller setEnableAboveHistoryRequests:false];
            [controller setEnableBelowHistoryRequests:false];
        });
        
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            _moreMessagesAvailableAbove = false;
            _moreMessagesAvailableBelow = false;
            
            _messageUploadProgress.clear();
            
            static int uniqueId = 0;
            [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/clearHistory/(%s%d)", _conversationId, __PRETTY_FUNCTION__, uniqueId++] options:@{@"conversationId": @(_conversationId)} watcher:TGTelegraphInstance];
            
            NSIndexSet *indexSet = _items.count == 0 ? [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, _items.count)] : [NSIndexSet indexSet];
            
            [(NSMutableArray *)_items removeAllObjects];
            
            [self updateControllerEmptyState:false];
            [self _itemsUpdated];
            
            TGDispatchOnMainThread(^{
                TGModernConversationController *controller = self.controller;
                [controller deleteItemsAtIndices:indexSet animated:true];
            });
        }];
    }
}

- (void)systemClearedConversation
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        _moreMessagesAvailableAbove = false;
        _moreMessagesAvailableBelow = false;
        
        _messageUploadProgress.clear();
        
        [(NSMutableArray *)_items removeAllObjects];
        
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller replaceItems:@[] messageIdForVisibleHoleDirection:0];
        });
        
        [self updateControllerEmptyState:false];
        [self _itemsUpdated];
    }];
}

- (void)controllerDeletedMessages:(NSArray *)messageIds forEveryone:(bool)forEveryone completion:(void (^)())completion
{
    if (messageIds.count == 0)
        return;
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSMutableArray *currentMessageIds = [[NSMutableArray alloc] init];
        NSMutableArray *attachedMessageIds = [[NSMutableArray alloc] init];
        
        std::set<int> messageIdSet;
        for (NSNumber *nMid in messageIds)
        {
            messageIdSet.insert([nMid intValue]);
            if ([self attachedPeerId] != 0 && [nMid intValue] < TGMessageLocalMidBaseline && [nMid intValue] >= migratedMessageIdOffset) {
                [attachedMessageIds addObject:@([nMid intValue] - migratedMessageIdOffset)];
            } else {
                [currentMessageIds addObject:nMid];
            }
        }
        
        NSMutableIndexSet *indexSet = [[NSMutableIndexSet alloc] init];
        int index = -1;
        for (TGMessageModernConversationItem *messageItem in _items)
        {
            index++;
            
            if (messageIdSet.find(messageItem->_message.mid) != messageIdSet.end())
            {
                [indexSet addIndex:index];
            }
        }
        
        [(NSMutableArray *)_items removeObjectsAtIndexes:indexSet];
        [self _itemsUpdated];
        
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller deleteItemsAtIndices:indexSet animated:true];
            if (completion)
                completion();
        });
        
        static int uniqueId = 0;
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/deleteMessages/(%s%d)", _conversationId, __PRETTY_FUNCTION__, uniqueId++] options:@{@"mids": currentMessageIds, @"forEveryone": @(forEveryone)} watcher:TGTelegraphInstance];
        
        if (attachedMessageIds.count != 0 && [self attachedPeerId] != 0) {
            [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/deleteMessages/(%s%d)", [self attachedPeerId], __PRETTY_FUNCTION__, uniqueId++] options:@{@"mids": attachedMessageIds, @"forEveryone": @(forEveryone)} watcher:TGTelegraphInstance];
        }
    }];
}

- (void)controllerRequestedNavigationToConversationWithUser:(int64_t)uid
{
    [[TGInterfaceManager instance] navigateToConversationWithId:uid conversation:nil];
}

- (void)_markIncomingMessagesAsReadSilent
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^{
        int32_t maxMessageId = 0;
        int32_t maxDate = 0;
        for (TGMessageModernConversationItem *item in _items) {
            if (!item->_message.outgoing) {
                maxMessageId = MAX(maxMessageId, item->_message.mid);
                maxDate = MAX(maxDate, (int32_t)item->_message.date);
            }
        }
        
        [_conversationAtomic modify:^id(TGConversation *conversation) {
            TGConversation *updatedConversation = [conversation copy];
            updatedConversation.maxReadMessageId = MAX(maxMessageId, updatedConversation.maxReadMessageId);
            updatedConversation.maxReadDate = MAX(maxDate, updatedConversation.maxReadDate);
            return updatedConversation;
        }];
        
     }];
}

- (void)controllerCanReadHistoryUpdated
{
    if (self.previewMode)
        return;
    
    TGModernConversationController *controller = self.controller;
    bool canReadHistory = [controller canReadHistory];
    if (canReadHistory)
    {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                if (_needsToReadHistory)
                {
                    _needsToReadHistory = false;
                    
                    [self _markIncomingMessagesAsReadSilent];
                    
                    [TGDatabaseInstance() transactionReadHistoryForPeerIds:@[[TGReadPeerMessagesRequest interactiveRequestWithPeerId:_conversationId]]];
                }
            }];
    }
}

- (void)controllerCanRegroupUnreadIncomingMessages
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        __block TGMessageRange unreadRange = TGMessageRangeEmpty();
        
        [_conversationAtomic with:^id(TGConversation *conversation) {
            for (TGMessageModernConversationItem *item in _items) {
                if (!item->_message.outgoing && [conversation isMessageUnread:item->_message]) {
                    if (unreadRange.firstMessageId == INT32_MAX || unreadRange.firstMessageId > item->_message.mid) {
                        unreadRange.firstMessageId = item->_message.mid;
                        unreadRange.firstDate = (int32_t)item->_message.date;
                    } if (unreadRange.lastMessageId == INT32_MAX || unreadRange.lastMessageId < item->_message.mid) {
                        unreadRange.lastMessageId = item->_message.mid;
                        unreadRange.lastDate = (int32_t)item->_message.date;
                    }
                }
            }
            
            return nil;
        }];
        
        if (unreadRange.firstMessageId != INT32_MAX && unreadRange.lastMessageId != INT32_MAX)
        {
            TGDispatchOnMainThread(^
            {
                TGModernConversationController *controller = self.controller;
                [controller setUnreadMessageRangeIfAppropriate:unreadRange];
            });
        }
    }];
}

#pragma mark -

- (void)controllerWantsToCreateContact:(int64_t)uid firstName:(NSString *)firstName lastName:(NSString *)lastName phoneNumber:(NSString *)phoneNumber attachment:(TGContactMediaAttachment *)attachment
{
    TGCreateContactController *createContactController = nil;
    if (uid > 0)
        createContactController = [[TGCreateContactController alloc] initWithUid:uid firstName:firstName lastName:lastName phoneNumber:phoneNumber attachment:attachment];
    else
        createContactController = [[TGCreateContactController alloc] initWithFirstName:firstName lastName:lastName phoneNumber:phoneNumber attachment:attachment];
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[createContactController]];
    
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    
    TGModernConversationController *controller = self.controller;
    [controller presentViewController:navigationController animated:true completion:nil];
}

- (void)controllerWantsToAddContactToExisting:(int64_t)uid phoneNumber:(NSString *)phoneNumber attachment:(TGContactMediaAttachment *)attachment
{
    TGAddToExistingContactController *addToExistingController = [[TGAddToExistingContactController alloc] initWithUid:uid phoneNumber:phoneNumber attachment:attachment];
    addToExistingController.presentation = self.controller.presentation;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[addToExistingController]];
    
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    
    TGModernConversationController *controller = self.controller;
    [controller presentViewController:navigationController animated:true completion:nil];
}

- (void)controllerWantsToApplyLocalization:(NSString *)filePath
{
    TGSetLocalizationFromFile(filePath);
    [TGAppDelegateInstance resetLocalization];
    
    [TGAppDelegateInstance resetControllerStack];
    
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:false];
    [progressWindow dismissWithSuccess];
}

#pragma mark -

- (void)_requestMoreMessagesAboveIncludingMessages:(NSArray *)includedMessages
{
    if (!_moreMessagesAvailableAbove || _loadingMoreMessagesAbove)
        return;
    
    _loadingMoreMessagesAbove = true;
    
    int minMid = INT_MAX;
    int minLocalMid = INT_MAX;
    int index = 0;
    int minDate = INT_MAX;
    
    NSArray *items = _items;
    for (int i = (int)items.count - 1; i >= 0; i--)
    {
        TGModernConversationItem *item = items[i];
        if ([item isKindOfClass:[TGMessageModernConversationItem class]])
        {
            TGMessage *message = ((TGMessageModernConversationItem *)item)->_message;
            if (message.mid < TGMessageLocalMidBaseline)
            {
                if (message.mid < minMid)
                    minMid = message.mid;
                index++;
            }
            else
            {
                if (message.mid < minLocalMid)
                    minLocalMid = message.mid;
            }
            
            if ((int)message.date < minDate)
                minDate = (int)message.date;
        }
    }
    
    for (TGMessage *message in includedMessages)
    {
        if (message.mid < TGMessageLocalMidBaseline)
        {
            if (message.mid < minMid)
                minMid = message.mid;
            index++;
        }
        else
        {
            if (message.mid < minLocalMid)
                minLocalMid = message.mid;
        }
        
        if ((int)message.date < minDate)
            minDate = (int)message.date;
    }
    
    if (minMid == INT_MAX)
        minMid = 0;
    if (minLocalMid == INT_MAX)
        minLocalMid = 0;
    if (minDate == INT_MAX)
        minDate = 0;
    
    NSNumber *dateBound = @(minDate);
    NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithDictionary:@{
        @"maxMid": @(minMid),
        @"maxDate": dateBound,
        @"maxLocalMid": @(minLocalMid),
        @"offset": @(index),
        @"limit": @(TGGenericModernConversationHistoryPageSize)
    }];
    
    [options addEntriesFromDictionary:[self _optionsForMessageActions]];
    
    [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/conversations/(%lld)/history/(up%d)", _conversationId, minMid] options:options watcher:self];
}

- (bool)historyAboveMayBeAvailable
{
    return !_manualMessageManagement && _moreMessagesAvailableAbove;
}

- (void)loadMoreMessagesAbove
{
    if (_manualMessageManagement)
        return;
    
    TGDispatchOnMainThread(^
    {
        TGModernConversationController *controller = self.controller;
        [controller setEnableAboveHistoryRequests:false];
    });
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _requestMoreMessagesAboveIncludingMessages:nil];
    }];
}



- (void)loadMoreMessagesBelow
{
    if (_manualMessageManagement)
        return;
    
    TGDispatchOnMainThread(^
    {
        TGModernConversationController *controller = self.controller;
        [controller setEnableBelowHistoryRequests:false];
    });
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        [self _requestMoreMessagesBelowIncludingMessages:nil];
    }];
}

- (void)_requestMoreMessagesBelowIncludingMessages:(NSArray *)includedMessages
{
    if (!_moreMessagesAvailableBelow || _loadingMoreMessagesBelow)
        return;
    
    _loadingMoreMessagesBelow = true;
    
    int maxMid = INT_MIN;
    int maxLocalMid = INT_MIN;
    int maxDate = INT_MIN;
    
    for (TGModernConversationItem *item in _items)
    {
        if ([item isKindOfClass:[TGMessageModernConversationItem class]])
            TGGenericModernConversationAccumulateLatestMessage(((TGMessageModernConversationItem *)item)->_message, &maxMid, &maxLocalMid, &maxDate);
    }
    for (TGMessage *message in includedMessages)
    {
        TGGenericModernConversationAccumulateLatestMessage(message, &maxMid, &maxLocalMid, &maxDate);
    }
    
    if (maxMid == INT_MIN)
        maxMid = 0;
    if (maxLocalMid == INT_MIN)
        maxLocalMid = 0;
    if (maxDate == INT_MIN)
        maxDate = 0;
    
    NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithDictionary:@{
        @"maxMid": @(maxMid),
        @"maxLocalMid": @(maxLocalMid),
        @"downwards": @YES,
        @"maxDate": @(maxDate),
        @"limit": @(TGGenericModernConversationHistoryPageSize)
    }];
    
    [options addEntriesFromDictionary:[self _optionsForMessageActions]];
    
    [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/conversations/(%lld)/history/(down%d)", _conversationId, maxMid] options:options watcher:self];
}

- (void)unloadMessagesAroundMessageId:(int32_t)messageId conversationId:(int64_t)conversationId date:(int32_t)date
{
    TGDispatchOnMainThread(^
    {
        TGModernConversationController *controller = self.controller;
        [controller setEnableUnloadHistoryRequests:false];
    });
    
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSUInteger count = _items.count;
        NSUInteger limit = (NSUInteger)TGModernConversationControllerUnloadHistoryLimit;
        NSUInteger anchorIndex = NSNotFound;
        if (count > limit)
        {
            NSUInteger orderedIndex = NSNotFound;
            NSUInteger index = 0;
            for (TGModernConversationItem *item in _items)
            {
                if ([item isKindOfClass:[TGMessageModernConversationItem class]])
                {
                    TGMessage *message = ((TGMessageModernConversationItem *)item)->_message;
                    if (message.mid == messageId && message.cid == conversationId)
                    {
                        anchorIndex = index;
                        break;
                    }
                    int32_t messageDate = (int32_t)message.date;
                    if (orderedIndex == NSNotFound && (messageDate < date || (messageDate == date && message.mid < messageId)))
                        orderedIndex = index;
                }
                index++;
            }
            if (anchorIndex == NSNotFound)
                anchorIndex = MIN(orderedIndex, count - 1);
        }
        
        NSUInteger windowStart = 0;
        NSUInteger windowEnd = count;
        if (anchorIndex != NSNotFound)
        {
            windowStart = MIN(anchorIndex > limit / 2 ? anchorIndex - limit / 2 : 0, count - limit);
            windowEnd = windowStart + limit;
        }
        
        bool unloadBelow = windowStart != 0;
        bool unloadAbove = windowEnd < count;
        if ((!unloadBelow && !unloadAbove) || (unloadBelow && _loadingMoreMessagesBelow) || (unloadAbove && _loadingMoreMessagesAbove))
        {
            TGDispatchOnMainThread(^
            {
                TGModernConversationController *controller = self.controller;
                [controller setEnableUnloadHistoryRequests:true];
            });
            return;
        }
        
        NSMutableIndexSet *indexSet = [[NSMutableIndexSet alloc] init];
        if (unloadBelow)
            [indexSet addIndexesInRange:NSMakeRange(0, windowStart)];
        if (unloadAbove)
            [indexSet addIndexesInRange:NSMakeRange(windowEnd, count - windowEnd)];
        [(NSMutableArray *)_items removeObjectsAtIndexes:indexSet];
        
        if (unloadAbove)
            _moreMessagesAvailableAbove = true;
        if (unloadBelow)
            _moreMessagesAvailableBelow = true;
        
        [self _itemsUpdated];
        
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller deleteItemsAtIndices:indexSet animated:false];
            [controller setEnableUnloadHistoryRequests:true];
            if (unloadAbove)
                [controller setEnableAboveHistoryRequests:true];
            if (unloadBelow)
                [controller setEnableBelowHistoryRequests:true];
        });
    }];
}

#pragma mark -

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    TGModernConversationController *controller = self.controller;
    if ([controller maybeShowDiscardRecordingAlert])
        return;
    
    if ([action isEqualToString:@"userAvatarTapped"])
    {
        if ([options[@"uid"] longLongValue] > 0) {
            [self actionStageActionRequested:@"openLinkRequested" options:@{@"url": [NSString stringWithFormat:@"tg-user://%lld", [options[@"uid"] longLongValue]], @"mid": @([options[@"mid"] intValue])}];
        }
        else {
            [self _controllerAvatarPressed];
        }
    }
    else if ([action isEqualToString:@"peerAvatarTapped"])
    {
        int64_t peerId = [options[@"peerId"] longLongValue];
        int32_t messageId = [options[@"messageId"] intValue];
        if ([options[@"chat"] boolValue])
        {
            [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil performActions:nil atMessage:nil clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false navigationController:nil selectChat:false animated:true];
        }
        else
        {
            if (peerId != 0) {
                if (TGPeerIdIsChannel(peerId)) {
                    if (peerId == _conversationId) {
                        [self _controllerAvatarPressed];
                    } else {
                        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
                        [progressWindow show:true];
                        [[[[TGChannelManagementSignals preloadedChannelAtMessage:peerId messageId:messageId] deliverOn:[SQueue mainQueue]] onDispose:^{
                            TGDispatchOnMainThread(^{
                                [progressWindow dismiss:true];
                            });
                        }] startWithNext:^(TGConversation *conversation) {
                            [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:conversation performActions:@{} atMessage:@{@"mid": @(messageId)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
                        } error:^(id error) {
                            NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
                            if ([errorType isEqualToString:@"PEER_ID_INVALID"] || [errorType isEqualToString:@"CHANNEL_PRIVATE"]) {
                                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Channel.ErrorAccessDenied") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
                            }
                        } completed:nil];
                    }
                } else {
                    [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil performActions:nil atMessage:@{@"mid": @(messageId)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
                }
            }
        }
    }
    else if ([action isEqualToString:@"openLinkRequested"])
    {
        if ([options[@"url"] hasPrefix:@"tg-user://"])
        {
            int64_t uid = [[options[@"url"] substringFromIndex:@"tg-user://".length] longLongValue];
            if (uid != 0) {
                TGUser *user = [TGDatabaseInstance() loadUser:uid];
                int32_t messageId = [options[@"mid"] intValue];

                if (user.phoneNumberHash != 0 || user.phoneNumber.length != 0 || messageId == 0) {
                    [[TGInterfaceManager instance] navigateToProfileOfUser:uid];
                } else {
                    TGDownloadMessage *downloadMessage = [[TGDownloadMessage alloc] initWithPeerId:[self requestPeerId] accessHash:[self requestAccessHash] messageId:messageId];
                    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
                    [progressWindow showWithDelay:0.2];
                    [_getMessageForMentionDisposable setDisposable:[[[[TGDownloadMessagesSignal downloadMessages:@[downloadMessage]] onDispose:^{
                        TGDispatchOnMainThread(^{
                            [progressWindow dismiss:true];
                        });
                    }] deliverOn:[SQueue mainQueue]] startWithNext:nil completed:^{
                        [[TGInterfaceManager instance] navigateToProfileOfUser:uid];
                    }]];
                }
            }
            
            return;
        }
        else if ([options[@"url"] hasPrefix:@"mention://"])
        {   
            NSString *domain = [options[@"url"] substringFromIndex:@"mention://".length];
            [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/resolveDomain/(%@,profile)", domain] options:@{@"domain": domain, @"profile": @true, @"keepStack": @true} flags:0 watcher:TGTelegraphInstance];
            return;
        }
        else if ([options[@"url"] hasPrefix:@"hashtag://"])
        {
            NSString *hashtag = [options[@"url"] substringFromIndex:@"hashtag://".length];
            [[TGInterfaceManager instance] displayHashtagOverview:[@"#" stringByAppendingString:hashtag] conversationId:[self requestPeerId]];
            
            return;
        }
        else if ([options[@"url"] hasPrefix:@"cashtag://"])
        {
            NSString *cashtag = [options[@"url"] substringFromIndex:@"cashtag://".length];
            [[TGInterfaceManager instance] displayHashtagOverview:[@"$" stringByAppendingString:cashtag] conversationId:[self requestPeerId]];
            
            return;
        }
        else if ([options[@"url"] hasPrefix:@"command://"])
        {
            int32_t mid = [options[@"mid"] intValue];
            NSString *command = [options[@"url"] substringFromIndex:@"command://".length];
            
            if ([command rangeOfString:@"@"].location == NSNotFound)
            {
                TGModernConversationController *controller = self.controller;
                for (TGMessageModernConversationItem *item in [controller _items])
                {
                    if (item->_message.mid == mid)
                    {
                        TGUser *user = [TGDatabaseInstance() loadUser:(item->_message.fromUid)];
                        if (![self isASingleBotGroup] && user.uid != self.conversationId && user.userName.length != 0 && (user.kind == TGUserKindBot || user.kind == TGUserKindSmartBot))
                        {
                            command = [command stringByAppendingFormat:@"@%@", user.userName];
                        }
                        break;
                    }
                }
            }
            
            if ([TGOnegramSettings boolForKey:TGOnegramSettingConfirmBotCommands])
            {
                __weak TGGenericModernConversationCompanion *weakSelf = self;
                [TGCustomAlertView presentAlertWithTitle:nil message:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramSettings.ConfirmBotCommandText"), command] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
                {
                    __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
                    if (okButtonPressed)
                        [strongSelf controllerWantsToSendTextMessage:command entities:nil asReplyToMessageId:0 withAttachedMessages:nil completeGroups:nil disableLinkPreviews:false botContextResult:nil botReplyMarkup:nil];
                }];
                return;
            }
            [self controllerWantsToSendTextMessage:command entities:nil asReplyToMessageId:0 withAttachedMessages:nil completeGroups:nil disableLinkPreviews:false botContextResult:nil botReplyMarkup:nil];
            
            
            return;
        } else if ([options[@"url"] hasPrefix:@"activate-app://"]) {
            int64_t peerId = _conversationId;
            TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
            [TGDatabaseInstance() dispatchOnDatabaseThread:^{
                int32_t messageId = [[options[@"url"] substringFromIndex:@"activate-app://".length] intValue];
                if (messageId != 0) {
                    TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
                    TGMessage *replyMessage = nil;
                    for (id attachment in message.mediaAttachments) {
                        if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]]) {
                            replyMessage = ((TGReplyMessageMediaAttachment *)attachment).replyMessage;
                            break;
                        }
                    }
                    for (id attachment in message.mediaAttachments) {
                        if ([attachment isKindOfClass:[TGGameMediaAttachment class]]) {
                            replyMessage = message;
                            break;
                        }
                    }
                    if (replyMessage != nil) {
                        for (TGBotReplyMarkupRow *row in replyMessage.replyMarkup.rows) {
                            for (TGBotReplyMarkupButton *button in row.buttons) {
                                if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionGame class]]) {
                                    TGDispatchOnMainThread(^{
                                        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                                        if (strongSelf != nil) {
                                            NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{@"mid": @(replyMessage.mid), @"command": button.text}];
                                            if (button.action != nil) {
                                                dict[@"action"] = button.action;
                                            }
                                            dict[@"index"] = @(0);
                                            [strongSelf.actionHandle requestAction:@"activateCommand" options:dict];
                                        }
                                    });
                                    
                                    break;
                                }
                            }
                        }
                    }
                }
            } synchronous:false];
            return;
        }
        
        [TGAppDelegateInstance.rootController.dialogListController maybeDismissSearchResults];
    }
    else if ([action isEqualToString:@"showContactMessageMenu"])
    {
        TGModernConversationController *controller = self.controller;
        
        TGUser *contact = options[@"contact"];
        if (contact != nil)
        {
            if ([options[@"addMode"] boolValue])
                [controller showAddContactMenu:contact];
            else
                [controller showActionsMenuForContact:contact isContact:(contact.uid != 0 && [TGDatabaseInstance() uidIsRemoteContact:contact.uid]) || [TGDatabaseInstance() phonebookContactByPhoneId:phoneMatchHash(contact.phoneNumber)] != nil];
        }
    }
    else if ([action isEqualToString:@"openVCard"])
    {
        TGUser *user = options[@"contact"];
        TGContactMediaAttachment *contact = user.customProperties[@"contact"];
        TGVCard *vcard = [[TGVCard alloc] initWithString:contact.vcard];
        TGVCardUserInfoController *controller = [[TGVCardUserInfoController alloc] initWithUser:user vcard:vcard];
        [self.controller.navigationController pushViewController:controller animated:true];
        
        [TGAppDelegateInstance.rootController.dialogListController maybeDismissSearchResults];
    }
    else if ([action isEqualToString:@"mediaDownloadRequested"])
    {
        int64_t peerId = [options[@"peerId"] longLongValue];
        int32_t mid = [options[@"mid"] intValue];
        
        if ([self openStoryFromMessageId:mid peerId:peerId])
            return;
        
        bool alreadyProcessing = false;
        TG_SYNCHRONIZED_BEGIN(_processingDownloadMids);
        alreadyProcessing = _processingDownloadMids.find(mid) != _processingDownloadMids.end();
        if (!alreadyProcessing)
            _processingDownloadMids.insert(mid);
        TG_SYNCHRONIZED_END(_processingDownloadMids);
        
        if (!alreadyProcessing)
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                int index = -1;
                
                for (TGMessageModernConversationItem *messageItem in _items)
                {
                    index++;
                    
                    if (messageItem->_message.mid == mid && OGMessageInvolvesPeer(messageItem->_message, peerId))
                    {
                        if (!messageItem->_mediaAvailabilityStatus)
                        {
                            [self _downloadMediaInMessage:messageItem->_message highPriority:true];
                        }
                        
                        break;
                    }
                }
                
                TG_SYNCHRONIZED_BEGIN(_processingDownloadMids);
                _processingDownloadMids.erase(mid);
                TG_SYNCHRONIZED_END(_processingDownloadMids);
            }];
        }
        
        [TGAppDelegateInstance.rootController.dialogListController maybeDismissSearchResults];
    }
    else if ([action isEqualToString:@"transcribeVoice"])
    {
        [TGVoiceTranscription toggleForMessageId:[options[@"mid"] intValue] peerId:[options[@"peerId"] longLongValue] accessHash:[self requestAccessHash]];
    }
    else if ([action isEqualToString:@"richMessageStateChanged"] || [action isEqualToString:@"pollStateChanged"])
    {
        [self _refreshMessageItemWithMid:[options[@"mid"] intValue] peerId:[options[@"peerId"] longLongValue] messages:nil];
    }
    else if ([action isEqualToString:@"pollVote"])
    {
        int32_t mid = [options[@"mid"] intValue];
        int64_t peerId = [options[@"peerId"] longLongValue];
        NSArray *pollOptions = options[@"options"];
        [self _refreshMessageItemWithMid:mid peerId:peerId messages:nil];
        if (mid <= 0 || pollOptions.count == 0)
            return;

        __weak TGGenericModernConversationCompanion *weakSelf = self;
        void (^finish)(NSArray *, NSString *) = ^(NSArray *messages, NSString *failureText)
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            TGPollMessageViewState *state = [strongSelf.viewContext pollStateForMessageId:mid peerId:peerId];
            [strongSelf.viewContext setPollState:state == nil ? nil : [[TGPollMessageViewState alloc] initWithSelectedOptions:failureText != nil ? state.selectedOptions : nil voting:false previewingResults:false solutionToggled:false spoilersRevealed:state.spoilersRevealed] forMessageId:mid peerId:peerId];
            [strongSelf _refreshMessageItemWithMid:mid peerId:peerId messages:messages];
            if (failureText != nil)
            {
                TGDispatchOnMainThread(^
                {
                    [TGCustomAlertView presentAlertWithTitle:nil message:failureText cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
                });
            }
        };
        SDisposableSet *pollDisposables = _pollDisposables;
        int64_t accessHash = [self requestAccessHash];
        dispatch_block_t vote = ^
        {
            __block NSArray *updatedMessages = nil;
            [pollDisposables add:[[TGPollSignals voteWithPeerId:peerId accessHash:accessHash messageId:mid options:pollOptions] startWithNext:^(NSArray *messages)
            {
                updatedMessages = messages;
            } error:^(id error)
            {
                bool restricted = [error isKindOfClass:[NSString class]] && [(NSString *)error isEqualToString:TGPollErrorMemberRestricted];
                finish(nil, TGLocalized(restricted ? @"MessagePoll.VoteRestricted" : @"MessagePoll.VoteFailed"));
            } completed:^
            {
                finish(updatedMessages, nil);
            }]];
        };
        if (![TGOnegramSettings boolForKey:TGOnegramSettingConfirmVotes])
            vote();
        else
        {
            TGDispatchOnMainThread(^
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramConfirm.Vote") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramConfirm.VoteAction") completionBlock:^(bool okButtonPressed)
                {
                    if (okButtonPressed)
                        vote();
                    else
                        finish(nil, nil);
                }];
            });
        }
    }
    else if ([action isEqualToString:@"pollOpenResults"])
    {
        int32_t mid = [options[@"mid"] intValue];
        int64_t peerId = [options[@"peerId"] longLongValue];
        NSData *option = options[@"option"];
        int64_t accessHash = [self requestAccessHash];
        __weak TGGenericModernConversationCompanion *weakSelf = self;
        TGDispatchOnMainThread(^
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            TGModernConversationController *controller = strongSelf.controller;
            TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:mid peerId:peerId];
            TGPollMediaAttachment *poll = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
            if (controller == nil || poll == nil)
                return;
            [controller.navigationController pushViewController:[[TGPollResultsController alloc] initWithPeerId:peerId accessHash:accessHash messageId:mid poll:poll focusOption:option] animated:true];
        });
    }
    else if ([action isEqualToString:@"pollAddOption"])
    {
        int32_t mid = [options[@"mid"] intValue];
        __weak TGGenericModernConversationCompanion *weakSelf = self;
        TGDispatchOnMainThread(^
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            [(TGModernConversationController *)strongSelf.controller presentPollOptionInputForMessage:mid];
        });
    }
    else if ([action isEqualToString:@"pollVotesSeen"])
    {
        int32_t mid = [options[@"mid"] intValue];
        int64_t peerId = [options[@"peerId"] longLongValue];
        if (mid <= 0 || peerId != _conversationId)
            return;
        __weak TGGenericModernConversationCompanion *weakSelf = self;
        [_pollDisposables add:[[TGPollSignals markPollVotesSeenWithPeerId:peerId messageId:mid] startWithNext:^(NSArray *messages)
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            if (strongSelf != nil && messages.count != 0)
                [strongSelf _refreshMessageItemWithMid:mid peerId:peerId messages:messages];
        }]];
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        bool shouldRead = false;
        @synchronized (_pollResultsRequestDates)
        {
            NSNumber *lastDate = _pollResultsRequestDates[@"readVotes"];
            if (lastDate == nil || now - [lastDate doubleValue] >= 5.0)
            {
                _pollResultsRequestDates[@"readVotes"] = @(now);
                shouldRead = true;
            }
        }
        if (shouldRead)
            [_pollDisposables add:[[TGPollSignals readPollVotesWithPeerId:peerId accessHash:[self requestAccessHash] topMessageId:0] startWithNext:nil]];
    }
    else if ([action isEqualToString:@"pollResultsRequested"])
    {
        int32_t mid = [options[@"mid"] intValue];
        int64_t peerId = [options[@"peerId"] longLongValue];
        int64_t pollHash = [options[@"pollHash"] longLongValue];
        if (mid <= 0 || peerId != _conversationId)
            return;
        NSString *key = [[NSString alloc] initWithFormat:@"%lld:%d", peerId, mid];
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        @synchronized (_pollResultsRequestDates)
        {
            NSNumber *lastDate = _pollResultsRequestDates[key];
            if (![options[@"force"] boolValue] && lastDate != nil && now - [lastDate doubleValue] < 30.0)
                return;
            _pollResultsRequestDates[key] = @(now);
        }
        __weak TGGenericModernConversationCompanion *weakSelf = self;
        [_pollDisposables add:[[TGPollSignals pollResultsWithPeerId:peerId accessHash:[self requestAccessHash] messageId:mid pollHash:pollHash] startWithNext:^(NSArray *messages)
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            if (strongSelf != nil && messages.count != 0)
                [strongSelf _refreshMessageItemWithMid:mid peerId:peerId messages:messages];
        }]];
    }
    else if ([action isEqualToString:@"richMessageCopyText"])
    {
        NSString *text = options[@"text"];
        if (text.length != 0)
        {
            TGDispatchOnMainThread(^
            {
                [[UIPasteboard generalPasteboard] setString:text];
                [[[TGProgressWindow alloc] init] dismissWithSuccess];
            });
        }
    }
    else if ([action isEqualToString:@"openRichMessageMedia"])
    {
        NSArray *medias = options[@"medias"];
        NSInteger index = [options[@"index"] integerValue];
        TGDispatchOnMainThread(^
        {
            [self presentRichMessageMedias:medias index:index];
        });
    }
    else if ([action isEqualToString:@"openRichMessageAudio"])
    {
        NSArray *documents = options[@"documents"];
        NSInteger index = [options[@"index"] integerValue];
        NSMutableArray *items = [[NSMutableArray alloc] init];
        TGMusicPlayerItem *selectedItem = nil;
        NSMutableSet *seenIds = [[NSMutableSet alloc] init];
        NSInteger documentIndex = -1;
        for (TGDocumentMediaAttachment *document in documents)
        {
            documentIndex++;
            if ([seenIds containsObject:@(document.documentId)])
                continue;
            [seenIds addObject:@(document.documentId)];
            TGMusicPlayerItem *item = [TGMusicPlayerItem itemWithInstantDocument:document];
            if (item == nil)
                continue;
            if (documentIndex == index)
                selectedItem = item;
            [items addObject:item];
        }
        if (items.count != 0)
        {
            if (selectedItem == nil)
                selectedItem = items.firstObject;
            [TGTelegraphInstance.musicPlayer setPlaylist:[TGGenericPeerPlaylistSignals playlistWithItems:items voice:false] initialItemKey:selectedItem.key metadata:nil];
        }
    }
    else if ([action isEqualToString:@"openRichMessageDocument"])
    {
        TGDocumentMediaAttachment *document = options[@"document"];
        int32_t mid = [options[@"mid"] intValue];
        if ([document isKindOfClass:[TGDocumentMediaAttachment class]])
        {
            __weak TGGenericModernConversationCompanion *weakSelf = self;
            TGDispatchOnMainThread(^
            {
                __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
                [progressWindow showWithDelay:0.2];
                [strongSelf->_richMessageDocumentDisposable setDisposable:[[[[TGSharedFileSignals documentPath:document priority:true] mapToSignal:^SSignal *(NSArray *signals)
                {
                    return signals.count != 0 ? signals[0] : [SSignal fail:nil];
                }] deliverOn:[SQueue mainQueue]] startWithNext:^(NSString *path)
                {
                    [progressWindow dismiss:true];
                    __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
                    if (strongSelf == nil || path.length == 0)
                        return;
#if OG_PLUGINS_AVAILABLE
                    if ([TGPluginHost openDocumentAtPath:path attachment:document peerId:strongSelf->_conversationId messageId:mid place:@"ChatActivity" resume:^
                    {
                        [strongSelf presentRichMessageDocumentAtPath:path messageId:mid];
                    }])
                        return;
#endif
                    [strongSelf presentRichMessageDocumentAtPath:path messageId:mid];
                } error:^(__unused id error)
                {
                    [progressWindow dismiss:true];
                } completed:nil]];
            });
        }
    }
    else if ([action isEqualToString:@"mediaProgressCancelRequested"])
    {
        int64_t peerId = [options[@"peerId"] longLongValue];
        int32_t mid = (int32_t)[options[@"mid"] intValue];
        
        bool isEditMessage = false;
        int32_t uploadMid = mid;
        if (_uploadingEditMessages[@(mid)] != nil)
        {
            uploadMid = mid + TGMessageLocalMidEditBaseline;
            isEditMessage = true;
        }
        
        bool alreadyProcessing = false;
        TG_SYNCHRONIZED_BEGIN(_processingDownloadMids);
        alreadyProcessing = _processingDownloadMids.find(uploadMid) != _processingDownloadMids.end();
        if (!alreadyProcessing)
            _processingDownloadMids.insert(uploadMid);
        TG_SYNCHRONIZED_END(_processingDownloadMids);
        
        if (!alreadyProcessing)
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                int index = -1;
                
                if (isEditMessage)
                {
                    [ActionStageInstance() removeAllWatchersFromPath:[[NSString alloc] initWithFormat:@"/tg/sendCommonMessage/(%lld)/(%d)", _conversationId, uploadMid]];
                    _messageUploadProgress.erase(uploadMid);
                    
                    TGMessage *originalMessage = [TGDatabaseInstance() loadMessageWithMid:mid peerId:_conversationId];
                    [self updateMessagesLive:@{ @(mid): originalMessage } animated:true];
                    [self _updateItemProgress:mid animated:false];
                }
                else
                {
                    bool deleteMessage = false;
                    
                    for (TGMessageModernConversationItem *messageItem in _items)
                    {
                        index++;
                        
                        if (messageItem->_message.mid == mid && OGMessageInvolvesPeer(messageItem->_message, peerId))
                        {
                            TGDispatchOnMainThread(^
                            {
                            });
                            
                            id itemId = mediaIdForMessage(messageItem->_message);
                            [[TGDownloadManager instance] cancelItem:itemId];
                            
                            deleteMessage = messageItem->_message.deliveryState == TGMessageDeliveryStatePending;
                            
                            break;
                        }
                    }
                    
                    if (_messageUploadProgress.find(mid) != _messageUploadProgress.end() || deleteMessage)
                    {
                        [self _deleteMessages:@[@(mid)] animated:true];
                        [self controllerDeletedMessages:@[@(mid)] forEveryone:true completion:nil];
                    }
                }
                
                TG_SYNCHRONIZED_BEGIN(_processingDownloadMids);
                _processingDownloadMids.erase(uploadMid);
                TG_SYNCHRONIZED_END(_processingDownloadMids);
            }];
        }
    }
    else if ([action isEqualToString:@"willForwardMessages"])
    {
        int64_t targetConversationId = 0;
        if ([options[@"target"] isKindOfClass:[TGUser class]])
            targetConversationId = ((TGUser *)options[@"target"]).uid;
        else if ([options[@"target"] isKindOfClass:[TGConversation class]])
            targetConversationId = ((TGConversation *)options[@"target"]).conversationId;
        
        if (targetConversationId == _conversationId)
        {
            TGModernConversationController *controller = self.controller;
            [controller leaveEditingMode];
        }
        
        TGModernConversationController *controller = self.controller;
        [controller dismissViewControllerAnimated:true completion:nil];
    }
    else if ([action isEqualToString:@"navigateToMessage"])
    {
        int32_t messageId = [options[@"mid"] intValue];
        int32_t sourceMessageId = [options[@"sourceMid"] intValue];
        TGMessage *storyReplyMessage = messageId == 0 && sourceMessageId != 0 ? [TGDatabaseInstance() loadMessageWithMid:sourceMessageId peerId:_conversationId] : nil;
        int64_t replyPeerId = 0;
        if (messageId != 0 && sourceMessageId != 0)
        {
            for (TGMediaAttachment *attachment in [TGDatabaseInstance() loadMessageWithMid:sourceMessageId peerId:_conversationId].mediaAttachments)
            {
                if (attachment.type == TGReplyMessageMediaAttachmentType)
                {
                    replyPeerId = ((TGReplyMessageMediaAttachment *)attachment).replyPeerId;
                    break;
                }
            }
        }
        if (replyPeerId != 0 && replyPeerId != _conversationId)
            [self actionStageActionRequested:@"peerAvatarTapped" options:@{@"peerId": @(replyPeerId), @"messageId": @(messageId)}];
        else if (storyReplyMessage.storyReplyStoryId != 0)
            [TGStoryViewerController presentStoryWithPeerId:storyReplyMessage.storyReplyPeerId storyId:storyReplyMessage.storyReplyStoryId fromController:self.controller];
        else
            [self navigateToMessageId:messageId scrollBackMessageId:sourceMessageId forceUnseenMention:false animated:true];
    }
    else if ([action isEqualToString:@"showStickerPack"])
    {
        TGModernConversationController *controller = self.controller;
        [controller openStickerPackForReference:options[@"stickerPack"]];
    }
    else if ([action isEqualToString:@"fastForwardMessage"])
    {
        TGModernConversationController *controller = self.controller;
        NSNumber *requestedGroupId = options[@"groupedId"];
        if (requestedGroupId != nil)
        {
            int64_t groupedId = [requestedGroupId longLongValue];
            NSMutableArray *indices = [[NSMutableArray alloc] init];
            for (TGMessageModernConversationItem *item in [self.controller _currentItems])
            {
                if (item->_message.groupedId == groupedId)
                {
                    [indices addObject:[TGMessageIndex indexWithPeerId:item->_message.cid messageId:item->_message.mid]];
                    if (indices.count == 10)
                        break;
                }
            }
            
            [indices sortUsingComparator:^NSComparisonResult(TGMessageIndex *index1, TGMessageIndex *index2) {
                if (index1.messageId > index2.messageId)
                    return NSOrderedAscending;
                else if (index1.messageId < index2.messageId)
                    return NSOrderedDescending;
                else
                    return NSOrderedSame;
            }];
            [controller forwardMessages:indices fastForward:true grouped:true];
        }
        else
        {
            TGMessageIndex *forwardedIndex = [TGMessageIndex indexWithPeerId:[options[@"peerId"] longLongValue] messageId:[options[@"mid"] intValue]];
            [controller forwardMessages:@[ forwardedIndex ] fastForward:true grouped:false];
        }
    }
    else if ([action isEqualToString:@"useContextBot"]) {
        TGModernConversationController *controller = self.controller;
        NSString *username = options[@"username"];
        if (username.length == 0) {
            TGUser *user = [TGDatabaseInstance() loadUser:[options[@"uid"] longLongValue]];
            if (user != nil && user.userName.length != 0) {
                username = user.userName;
            }
        }

        if (username.length != 0) {
            if (![controller hasNonTextInputPanel]) {
                [controller setInputText:[[NSString alloc] initWithFormat:@"@%@ ", username] replace:true selectRange:NSMakeRange(0, 0)];
                [controller openKeyboard];
            }
        }
    }
    else if ([action isEqualToString:@"activateCommand"]) {
        NSString *command = options[@"command"];
        id action = options[@"action"];
        int32_t messageId = [options[@"mid"] intValue];
        NSInteger index = [options[@"index"] intValue];
        
        int32_t replyMessageId = 0;
        if (_conversationId < 0) {
            replyMessageId = messageId;
        }
        
        if ([action isKindOfClass:[TGBotReplyMarkupButtonActionUrl class]]) {
            NSString *url = ((TGBotReplyMarkupButtonActionUrl *)action).url;
            if (url.length != 0) {
                bool hiddenLink = true;
                if (TGPeerIdIsUser(_conversationId)) {
                    TGUser *user = [TGDatabaseInstance() loadUser:_conversationId];
                    if (user.isVerified) {
                        hiddenLink = false;
                    }
                }
                if (hiddenLink && ([url hasPrefix:@"http://telegram.me/"] || [url hasPrefix:@"http://t.me/"] || [url hasPrefix:@"https://telegram.me/"] || [url hasPrefix:@"https://t.me/"])) {
                    hiddenLink = false;
                }
                [self actionStageActionRequested:@"openLinkRequested" options:@{@"url": url, @"hidden": @(hiddenLink)}];
            }
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionRequestLocation class]]) {
            SVariable *location = [[SVariable alloc] init];
            SVariable *locationRequired = [[SVariable alloc] init];
            SSignal *signal = [[[TGLocationSignals userLocation:locationRequired] timeout:5.0 onQueue:[SQueue mainQueue] orSignal:[SSignal fail:nil]] catch:^SSignal *(__unused id error) {
                return [SSignal single:nil];
            }];
            [location set:signal];
            
            TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
            [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Conversation.ShareBotLocationConfirmationTitle") message:TGLocalized(@"Conversation.ShareBotLocationConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed) {
                if (okButtonPressed) {
                    TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                    if (strongSelf != nil) {
                        [locationRequired set:[SSignal single:@true]];
                        
                        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
                        [progressWindow showWithDelay:0.1];
                        
                        [[[[[location signal] take:1] deliverOn:[SQueue mainQueue]] onDispose:^{
                            [progressWindow dismiss:true];
                        }] startWithNext:^(CLLocation *location) {
                            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                            if (strongSelf != nil) {
                                [strongSelf controllerWantsToSendMapWithLatitude:location.coordinate.latitude longitude:location.coordinate.longitude venue:nil period:0 asReplyToMessageId:replyMessageId botContextResult:nil botReplyMarkup:nil];
                            }
                        } error:^(__unused id error) {
                            
                        } completed:nil];
                    }
                }
            }];
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionRequestPhone class]]) {
            TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
            [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Conversation.ShareBotContactConfirmationTitle") message:TGLocalized(@"Conversation.ShareBotContactConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") destructive:false completionBlock:^(bool okButtonPressed) {
                if (okButtonPressed) {
                    TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                    if (strongSelf != nil) {
                        [strongSelf shareVCard];
                    }
                }
            } disableKeyboardWorkaround:false];
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionSwitchInline class]]) {
            NSString *query = ((TGBotReplyMarkupButtonActionSwitchInline *)action).query;
            TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:_conversationId];
            int64_t userId = message.fromUid;
            for (id attachment in message.mediaAttachments) {
                if ([attachment isKindOfClass:[TGViaUserAttachment class]]) {
                    userId = ((TGViaUserAttachment *)attachment).userId;
                }
            }
            [self switchInlineQuery:query username:[TGDatabaseInstance() loadUser:userId].userName samePeer:((TGBotReplyMarkupButtonActionSwitchInline *)action).samePeer];
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]]) {
            NSString *url = ((TGBotReplyMarkupButtonActionWebApp *)action).url;
            TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:_conversationId];
            int64_t botId = message == nil || message.outgoing ? _conversationId : message.fromUid;
            for (id attachment in message.mediaAttachments) {
                if ([attachment isKindOfClass:[TGViaUserAttachment class]] && ((TGViaUserAttachment *)attachment).userId != 0) {
                    botId = ((TGViaUserAttachment *)attachment).userId;
                }
            }
            TGUser *bot = TGPeerIdIsUser(botId) ? [TGDatabaseInstance() loadUser:botId] : nil;
            if (url.length != 0 && bot != nil) {
                TGMiniAppLaunch *launch = ((TGBotReplyMarkupButtonActionWebApp *)action).fromKeyboard ? [TGMiniAppLaunch launchWithBot:bot keyboardButtonURL:url text:command] : [TGMiniAppLaunch launchWithBot:bot messageButtonURL:url];
                [self.miniAppCoordinator openLaunch:launch];
            }
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionCopyText class]]) {
            NSString *text = ((TGBotReplyMarkupButtonActionCopyText *)action).text;
            if (text.length != 0) {
                [[UIPasteboard generalPasteboard] setString:text];
                [[[TGProgressWindow alloc] init] dismissWithSuccess];
            }
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionCallback class]] || [action isKindOfClass:[TGBotReplyMarkupButtonActionGame class]]) {
            int64_t accessHash = _accessHash;
            if (messageId < TGMessageLocalMidBaseline) {
                TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
                void (^accessAllowedBlock)() = ^{
                    TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                    if (strongSelf == nil) {
                        return;
                    }
                    
                    NSData *actionData = nil;
                    bool isGame = false;
                    if ([action isKindOfClass:[TGBotReplyMarkupButtonActionCallback class]]) {
                        actionData = ((TGBotReplyMarkupButtonActionCallback *)action).data;
                    } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionGame class]]) {
                        isGame = true;
                    }
                    
                    SSignal *signal = [TGBotSignals botCallback:strongSelf->_conversationId accessHash:[strongSelf requestAccessHash] messageId:messageId data:actionData isGame:isGame];
                    
                    signal = [[signal onStart:^{
                        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                        if (strongSelf != nil) {
                            strongSelf->_callbackInProgressMessageId = messageId;
                            [strongSelf.callbackInProgress set:[SSignal single:@{@"mid": @(messageId), @"buttonIndex": @(index)}]];
                        }
                    }] onDispose:^{
                        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                        if (strongSelf != nil) {
                            strongSelf->_callbackInProgressMessageId = 0;
                            [strongSelf.callbackInProgress set:[SSignal single:nil]];
                        }
                    }];
                    
                    [strongSelf->_botCallbackDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *result) {
                        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                        if (strongSelf != nil) {
                            if (index >= 0)
                                [TGOnegramPressedButtons markButtonPressedAtIndex:index text:command messageId:messageId peerId:strongSelf->_conversationId];
                            NSString *url = result[@"url"];
                            if (url.length != 0) {
                                if ([action isKindOfClass:[TGBotReplyMarkupButtonActionGame class]]) {
                                    int64_t peerId = _conversationId;
                                    [TGDatabaseInstance() dispatchOnDatabaseThread:^{
                                        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
                                        int64_t userId = message.fromUid;
                                        NSString *gameTitle = nil;
                                        NSString *shareName = nil;
                                        for (id attachment in message.mediaAttachments) {
                                            if ([attachment isKindOfClass:[TGViaUserAttachment class]]) {
                                                userId = ((TGViaUserAttachment *)attachment).userId;
                                            } else if ([attachment isKindOfClass:[TGGameMediaAttachment class]]) {
                                                gameTitle = ((TGGameMediaAttachment *)attachment).title;
                                                shareName = ((TGGameMediaAttachment *)attachment).shortName;
                                            }
                                        }
                                        TGUser *author = [TGDatabaseInstance() loadUser:userId];
                                        TGDispatchOnMainThread(^{
                                            if (message != nil) {
                                                int64_t randomId = 0;
                                                arc4random_buf(&randomId, 8);
                                                ((TGApplication *)[UIApplication sharedApplication]).gameShareDict[@(randomId)] = [[TGWebAppControllerShareGameData alloc] initWithPeerId:peerId messageId:messageId botName:author.userName shareName:shareName];
                                                NSString *shareString = [NSString stringWithFormat:@"tgShareScoreUrl=%@%lld", [TGStringUtils stringByEscapingForURL:@"tg://gshare?h="], randomId];
                                                NSString *finalUrl = addGameShareHash(url, shareString);
                                                
                                                if ([result[@"nativeUI"] boolValue]) {
                                                    TGWebAppController *controller = [[TGWebAppController alloc] initWithUrl:[NSURL URLWithString:url] title:gameTitle botName:author.userName peerIdForActivityUpdates:peerId peerAccessHashForActivityUpdates:accessHash];
                                                    controller.presentation = strongSelf.controller.presentation;
                                                    controller.shareGameData = [[TGWebAppControllerShareGameData alloc] initWithPeerId:peerId messageId:messageId botName:author.userName shareName:shareName];
                                                    
                                                    if (TGIsPad())
                                                    {
                                                        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
                                                        
                                                        [[self presentingController] presentViewController:navigationController animated:true completion:nil];
                                                    }
                                                    else
                                                    {
                                                        [TGAppDelegateInstance.rootController pushContentController:controller];
                                                    }
                                                } else {
                                                    [(TGApplication *)[UIApplication sharedApplication] nativeOpenURL:[NSURL URLWithString:finalUrl]];
                                                }
                                            }
                                        });
                                    } synchronous:false];
                                } else {
                                    bool hiddenLink = true;
                                    if (TGPeerIdIsUser(_conversationId)) {
                                        TGUser *user = [TGDatabaseInstance() loadUser:strongSelf->_conversationId];
                                        if (user.isVerified) {
                                            hiddenLink = false;
                                        }
                                    }
                                    [strongSelf actionStageActionRequested:@"openLinkRequested" options:@{@"url": url, @"hidden": @(hiddenLink)}];
                                }
                            } else {
                                NSString *text = result[@"text"];
                                if ([text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length != 0) {
                                    if ([result[@"alert"] boolValue]) {
                                        [TGCustomAlertView presentAlertWithTitle:nil message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
                                    } else if (strongSelf.controller == nil) {
                                        [TGNoticeToast presentText:text controller:[strongSelf presentingController]];
                                    } else {
                                        TGToastTitlePanel *panel = [[TGToastTitlePanel alloc] initWithText:text];
                                        panel.dismiss = ^{
                                            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                                            if (strongSelf != nil) {
                                                [strongSelf->_toastPanel set:[SSignal single:nil]];
                                            }
                                        };
                                        [strongSelf->_toastPanel set:[[SSignal single:panel] then:[[SSignal single:nil] delay:2.0 onQueue:[SQueue mainQueue]]]];
                                    }
                                }
                            }
                        }
                    } error:^(__unused id error) {
                        
                    } completed:nil]];
                };
                
                if ([action isKindOfClass:[TGBotReplyMarkupButtonActionGame class]]) {
                    TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:_conversationId];
                    int64_t userId = message.fromUid;
                    for (id attachment in message.mediaAttachments) {
                        if ([attachment isKindOfClass:[TGViaUserAttachment class]]) {
                            userId = ((TGViaUserAttachment *)attachment).userId;
                            break;
                        }
                    }
                    TGUser *author = [TGDatabaseInstance() loadUser:userId];
                    
                    NSData *data = [TGDatabaseInstance() conversationCustomPropertySync:userId name:murMurHash32(@"botWebAccessAllowed")];

                    if (data.length != 0 || author.isVerified) {
                        accessAllowedBlock();
                    } else {
                        [TGCustomAlertView presentAlertWithTitle:nil message:[NSString stringWithFormat:TGLocalized(@"Conversation.BotInteractiveUrlAlert"), author.displayName] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed) {
                            if (okButtonPressed) {
                                int8_t one = 1;
                                [TGDatabaseInstance() setConversationCustomProperty:userId name:murMurHash32(@"botWebAccessAllowed") value:[NSData dataWithBytes:&one length:1]];
                                accessAllowedBlock();
                            }
                        }];
                    }
                } else {
                    accessAllowedBlock();
                }
            }
        } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionPurchase class]]) {
            TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:_conversationId];
            if (message != nil) {
                bool hasReceipt = false;
                int32_t receiptMessageId = 0;
                for (TGMediaAttachment *media in message.mediaAttachments) {
                    if (media.type == TGInvoiceMediaAttachmentType) {
                        hasReceipt = ((TGInvoiceMediaAttachment *)media).receiptMessageId != 0;
                        receiptMessageId = ((TGInvoiceMediaAttachment *)media).receiptMessageId;
                        break;
                    }
                }
                
                __weak TGViewController *weakController = [self presentingController];
                void (^presentPaymentController)(TGViewController *) = ^(TGViewController *paymentController) {
                    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:paymentController];
                    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
                        navigationController.presentationStyle = TGNavigationControllerPresentationStyleDefault;
                        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
                    }
                    [weakController presentViewController:navigationController animated:true completion:nil];
                };
                
                if (hasReceipt) {
                    [TGStarsPaymentPresenter presentReceiptForMessage:message receiptMessageId:receiptMessageId controller:[self presentingController] currencyReceipt:^{
                        presentPaymentController([[TGPaymentReceiptController alloc] initWithMessage:message receiptMessageId:receiptMessageId]);
                    }];
                } else {
                    [TGStarsPaymentPresenter presentPaymentForMessage:message controller:[self presentingController] currencyPayment:^{
                        presentPaymentController([[TGPaymentCheckoutController alloc] initWithMessage:message]);
                    }];
                }
            }
        } else {
            [self controllerWantsToSendTextMessage:[[NSString alloc] initWithFormat:@"%@%@", @"", command] entities:nil asReplyToMessageId:replyMessageId withAttachedMessages:@[] completeGroups:nil disableLinkPreviews:false botContextResult:nil botReplyMarkup:nil];
        }
        [TGAppDelegateInstance.rootController.dialogListController maybeDismissSearchResults];
    } else if ([action isEqualToString:@"activateInstantPage"]) {
        int32_t messageId = [options[@"mid"] intValue];
        TGWebPageMediaAttachment *webpage = options[@"webpage"];
        NSString *fragment = options[@"fragment"];
        TGInstantPageController *pageController = [[TGInstantPageController alloc] initWithWebPage:webpage anchor:fragment.length == 0 ? nil : fragment peerId:_conversationId messageId:messageId];
        [self.controller.navigationController pushViewController:pageController animated:true];
    } else if ([action isEqualToString:@"stopInlineMedia"]) {
        int32_t mid = (int32_t)[options[@"mid"] intValue];
        TGModernConversationController *controller = self.controller;
        [controller stopInlineMedia:mid];
    } else if ([action isEqualToString:@"resumeInlineMedia"]) {
        TGModernConversationController *controller = self.controller;
        [controller resumeInlineMedia];
    } else if ([action isEqualToString:@"replyRequested"]) {
        int32_t mid = [options[@"mid"] intValue];
        bool interactive = [options[@"interactive"] boolValue];
        TGMessage *replyMessage = [TGDatabaseInstance() loadMessageWithMid:mid peerId:_conversationId];
        if (interactive && replyMessage.groupedId != 0)
        {
            int32_t minimalMid = replyMessage.mid;
            for (TGMessageModernConversationItem *item in [self.controller _currentItems])
            {
                if (item->_message.mid < minimalMid)
                {
                    if (item->_message.groupedId == replyMessage.groupedId)
                        minimalMid = item->_message.mid;
                    else
                        break;
                }
            }
            
            if (minimalMid != replyMessage.mid)
                replyMessage = [TGDatabaseInstance() loadMessageWithMid:minimalMid peerId:_conversationId];
        }
        if (replyMessage != nil && !(interactive && [controller og_performSwipeActionForMessage:replyMessage]))
            [controller setReplyMessage:replyMessage openKeyboard:true animated:true];
    }
    [super actionStageActionRequested:action options:options];
}

- (void)navigateToMessageId:(int32_t)messageId scrollBackMessageId:(int32_t)scrollBackMessageId forceUnseenMention:(bool)forceUnseenMention animated:(bool)animated
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
        NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
        
        bool found = false;
        for (NSUInteger i = 0; i < _items.count; i++)
        {
            TGMessageModernConversationItem *item = _items[i];
            if (item->_message.mid == messageId)
            {
                if (forceUnseenMention && !item->_message.containsUnseenMention) {
                    item = [item deepCopy];
                    item->_message.containsUnseenMention = true;
                    ((NSMutableArray *)_items)[i] = item;
                    
                    [updatedIndices addObject:@(i)];
                    [updatedItems addObject:item];
                }
                found = true;
                break;
            }
        }
        
        int32_t sourceMid = scrollBackMessageId;
        
        if (found)
        {
            TGDispatchOnMainThread(^
            {
                TGModernConversationController *controller = self.controller;
                int index = -1;
                for (NSNumber *nIndex in updatedIndices)
                {
                    index++;
                    [controller updateItemAtIndex:[nIndex intValue] toItem:updatedItems[index] delayAvailability:false];
                }
                [controller scrollToMessage:messageId peerId:0 sourceMessageId:sourceMid animated:animated];
            });
        }
        else
        {
            if (![self _tryToScrollToMessageId:messageId scrollBackMessageId:sourceMid animated:animated forceUnseenMention:forceUnseenMention])
            {
                TGDispatchOnMainThread(^{
                    _progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
                    _progressWindow.skipMakeKeyWindowOnDismiss = true;
                    [_progressWindow show:true];
                });
                _loadingMessageForSearch = messageId;
                _sourceMessageForSearch = sourceMid;
                _animatedTransitionInSearch = animated;
                
                [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/loadConversationAndMessageForSearch/(%" PRId64 ", %" PRId32 ")", _conversationId, messageId] options:@{@"peerId": @(_conversationId), @"messageId": @(messageId)} flags:0 watcher:self];
            }
        }
    }];
}

- (bool)_tryToScrollToMessageId:(int32_t)messageId scrollBackMessageId:(int32_t)scrollBackMessageId animated:(bool)animated forceUnseenMention:(bool)__unused forceUnseenMention
{
    if ([TGDatabaseInstance() loadMessageWithMid:messageId peerId:_conversationId] != 0)
    {
        [TGDatabaseInstance() loadMessagesFromConversation:_conversationId maxMid:INT_MAX maxDate:INT_MAX maxLocalMid:INT_MAX atMessageId:messageId limit:20 extraUnread:false completion:^(NSArray *messages, bool historyExistsBelow)
        {
            NSMutableArray *sortedTopMessages = [[NSMutableArray alloc] initWithArray:messages];
            [sortedTopMessages sortUsingComparator:^NSComparisonResult(TGMessage *message1, TGMessage *message2)
            {
                NSTimeInterval date1 = message1.date;
                NSTimeInterval date2 = message2.date;
                
                if (ABS(date1 - date2) < DBL_EPSILON)
                {
                    if (message1.mid > message2.mid)
                        return NSOrderedAscending;
                    else
                        return NSOrderedDescending;
                }
                
                return date1 > date2 ? NSOrderedAscending : NSOrderedDescending;
            }];
            
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                _moreMessagesAvailableBelow = historyExistsBelow;
                [self _replaceMessagesWithFastScroll:sortedTopMessages intent:TGModernConversationAddMessageIntentGeneric scrollToMessageId:messageId peerId:0 scrollBackMessageId:scrollBackMessageId animated:animated];
                
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    [controller setEnableBelowHistoryRequests:true];
                });
            }];
        }];
        
        return true;
    }
    
    return false;
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)arguments
{
    if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/conversation", [self _conversationIdPathComponent]]]) {
        [TGModernConversationCompanion dispatchOnMessageQueue:^{
            TGConversation *updatedConversation = ((SGraphObjectNode *)resource).object;
            if (![updatedConversation isKindOfClass:[TGConversation class]])
                return;
            
            __block TGConversation *conversationForUnreadCalculations = nil;
            
            [_conversationAtomic modify:^id(TGConversation *conversation) {
                if (conversation.maxOutgoingReadMessageId < updatedConversation.maxOutgoingReadMessageId
                    || conversation.maxOutgoingReadDate < updatedConversation.maxOutgoingReadDate
                    || conversation.maxReadMessageId < updatedConversation.maxReadMessageId
                    || conversation.maxReadDate < updatedConversation.maxReadDate) {
                    conversation.maxOutgoingReadMessageId = updatedConversation.maxOutgoingReadMessageId;
                    conversation.maxOutgoingReadDate = updatedConversation.maxOutgoingReadDate;
                    conversation.maxReadMessageId = MAX(updatedConversation.maxReadMessageId, conversation.maxReadMessageId);
                    conversation.maxReadDate = MAX(updatedConversation.maxReadDate, conversation.maxReadDate);
                    
                    conversationForUnreadCalculations = [conversation copy];
                }
                
                return conversation;
            }];
            
            if (conversationForUnreadCalculations != nil) {
                TGDispatchOnMainThread(^{
                    self.viewContext.conversationForUnreadCalculations = conversationForUnreadCalculations;
                    TGModernConversationController *controller = self.controller;
                    [controller updateAllMessageAttributes];
                });
            }
        }];
    } else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messages", [self _conversationIdPathComponent]]])
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^{
            NSArray *messages = ((SGraphObjectNode *)resource).object;
            __block bool hadIncomingUnread = false;
            __block NSInteger incomingUnreadCount = 0;
            bool treatIncomingAsUnread = [arguments[@"treatIncomingAsUnread"] boolValue];
            NSMutableSet *unreadIncomingIds = [NSMutableSet set];
            
            [_conversationAtomic with:^id(TGConversation *conversation) {
                for (TGMessage *message in messages) {
                    if (message.mid >= TGMessageLocalMidEditBaseline && message.date == INT32_MAX)
                        continue;
                    
                    if (!message.outgoing && ((treatIncomingAsUnread && message.mid < TGMessageLocalMidBaseline) || [conversation isMessageUnread:message])) {
                        hadIncomingUnread = true;
                        incomingUnreadCount++;
                        [unreadIncomingIds addObject:@(message.mid)];
                    }
                    
                    if (treatIncomingAsUnread && message.group != nil) {
                        hadIncomingUnread = true;
                    }
                }
                
                return nil;
            }];
            
            if (![self canAddNewMessagesToTop])
            {
                 if (hadIncomingUnread)
                 {
                     TGDispatchOnMainThread(^
                     {
                         TGModernConversationController *controller = self.controller;
                         [controller setHasUnseenMessagesBelow:true];
                         [controller incrementScrollDownUnreadCount:incomingUnreadCount];
                     });
                }
            }
            else
            {
                TGModernConversationAddMessageIntent intent = TGModernConversationAddMessageIntentGeneric;
                bool animated = true;
                if (arguments[@"animated"] != nil && ![arguments[@"animated"] boolValue]) {
                    intent = TGModernConversationAddMessageIntentLoadMoreMessagesAbove;
                    animated = false;
                }
                
                NSMutableSet *filteredIncomingUnreadMessageIds = [[NSMutableSet alloc] initWithSet:unreadIncomingIds];
                for (TGMessageModernConversationItem *item in _items) {
                    [filteredIncomingUnreadMessageIds removeObject:@(item->_message.mid)];
                }
                NSInteger filteredIncomingUnreadCount = filteredIncomingUnreadMessageIds.count;
                
                [self _addMessages:messages animated:animated intent:intent];
                [self _addedMessages:messages];
                TGDispatchOnMainThread(^{
                    TGModernConversationController *controller = self.controller;
                    if (hadIncomingUnread) {
                        [controller incrementScrollDownUnreadCount:filteredIncomingUnreadCount];
                    }
                });
            }
            
            [self scheduleReadHistory];
        }];
    }
    else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messagesDeleted", [self _conversationIdPathComponent]]])
    {
        NSArray *messageIds = ((SGraphObjectNode *)resource).object;
        bool animated = true;
        if (arguments[@"animated"] != nil && ![arguments[@"animated"] boolValue]) {
            animated = false;
        }
        [self _deleteMessages:messageIds animated:animated];
    }
    else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messagesChanged", [self _conversationIdPathComponent]]])
    {
        NSArray *midMessagePairs = ((SGraphObjectNode *)resource).object;
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
        for (NSUInteger i = 0; i < midMessagePairs.count; i += 2) {
            dict[midMessagePairs[i]] = midMessagePairs[i + 1];
        }
        
        [self _updateMessages:dict];
    }
    else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/messageViews", [self _conversationIdPathComponent]]]) {
        [self updateMessageViews:resource markAsSeen:false];
    }
    else if ([path isEqualToString:@"downloadManagerStateChanged"])
    {
        bool animated = ![arguments[@"requested"] boolValue];
        
        NSDictionary *mediaList = resource;
        
        NSMutableDictionary *messageDownloadProgress = [[NSMutableDictionary alloc] init];
        
        if (mediaList == nil || mediaList.count == 0)
        {
            [messageDownloadProgress removeAllObjects];
        }
        else
        {
            [mediaList enumerateKeysAndObjectsUsingBlock:^(__unused NSString *path, TGDownloadItem *item, __unused BOOL *stop)
            {
                if (item.itemId != nil)
                    [messageDownloadProgress setObject:[[NSNumber alloc] initWithFloat:item.progress] forKey:item.itemId];
            }];
        }
        
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            NSMutableArray *changedProgresses = [[NSMutableArray alloc] init];
            NSMutableArray *atIndices = [[NSMutableArray alloc] init];
            
            int index = -1;
            for (TGMessageModernConversationItem *messageItem in _items)
            {
                index++;
             
                if (messageItem->_message.mid < TGMessageLocalMidBaseline || messageItem->_message.deliveryState != TGMessageDeliveryStatePending)
                {
                    id mediaId = mediaIdForMessage(messageItem->_message);
                    if (mediaId != nil)
                    {
                        NSNumber *nProgress = messageDownloadProgress[mediaId];
                        if (nProgress != nil)
                        {
                            [changedProgresses addObject:nProgress];
                            [atIndices addObject:[[NSNumber alloc] initWithInt:index]];
                        }
                    }
                }
            }
            
            if (changedProgresses.count != 0)
            {
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    int index = -1;
                    for (NSNumber *nProgress in changedProgresses)
                    {
                        index++;
                        [controller updateItemProgressAtIndex:[atIndices[index] intValue] toProgress:[nProgress floatValue] animated:animated];
                    }
                });
            }
            
            if (arguments != nil)
            {
                NSMutableDictionary *completedItemStatuses = [[NSMutableDictionary alloc] init];
                
                for (id mediaId in [arguments objectForKey:@"completedItemIds"])
                {
                    [completedItemStatuses setObject:@(true) forKey:mediaId];
                }
                
                for (id mediaId in [arguments objectForKey:@"failedItemIds"])
                {
                    [completedItemStatuses setObject:@(false) forKey:mediaId];
                }
                
                NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
                NSMutableArray *updatedItemIndices = [[NSMutableArray alloc] init];
                NSMutableArray *resetProgressIndices = [[NSMutableArray alloc] init];
                
                int itemCount = (int)_items.count;
                for (int index = 0; index < itemCount; index++)
                {
                    TGMessageModernConversationItem *messageItem = _items[index];
                    
                    id mediaId = mediaIdForMessage(messageItem->_message);
                    if (mediaId != nil)
                    {
                        NSNumber *nStatus = completedItemStatuses[mediaId];
                        if (nStatus != nil)
                        {
                            if ([nStatus boolValue] != messageItem->_mediaAvailabilityStatus)
                            {
                                messageItem = [messageItem copy];
                                messageItem->_mediaAvailabilityStatus = [nStatus boolValue];
                                [(NSMutableArray *)_items replaceObjectAtIndex:index withObject:messageItem];
                                
                                [updatedItems addObject:messageItem];
                                [updatedItemIndices addObject:@(index)];
                            }
                            
                            if (messageItem->_message.mid < TGMessageLocalMidBaseline || messageItem->_message.deliveryState != TGMessageDeliveryStatePending)
                            {
                                [resetProgressIndices addObject:@(index)];
                            }
                        }
                    }
                }
                
                if (updatedItems.count != 0 || resetProgressIndices.count != 0)
                {
                    TGDispatchOnMainThread(^
                    {
                        TGModernConversationController *controller = self.controller;
                        int index = -1;
                        for (TGMessageModernConversationItem *updatedItem in updatedItems)
                        {
                            index++;
                            [controller updateItemAtIndex:[updatedItemIndices[index] unsignedIntegerValue] toItem:updatedItem delayAvailability:false];
                        }
                        
                        for (NSNumber *nIndex in resetProgressIndices)
                        {
                            [controller updateItemProgressAtIndex:[nIndex unsignedIntegerValue] toProgress:-1.0f animated:animated];
                        }
                    });
                }
            }
        }];
    }
    else if ([path isEqualToString:@"/as/media/imageThumbnailUpdated"])
    {
        NSString *imageUrl = resource;
        
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller imageDataInvalidated:imageUrl];
        });
    }
    else if ([path isEqualToString:@"/tg/contactlist"])
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            NSMutableIndexSet *indexSet = [[NSMutableIndexSet alloc] init];
            
            int index = -1;
            for (TGMessageModernConversationItem *messageItem in _items)
            {
                index++;

                if (messageItem->_message.mediaAttachments != nil)
                {
                    for (TGMediaAttachment *attachment in messageItem->_message.mediaAttachments)
                    {
                        if (attachment.type == TGContactMediaAttachmentType)
                        {
                            [indexSet addIndex:index];
                            break;
                        }
                    }
                }
            }
            
            if (indexSet.count != 0)
                [self _updateMediaStatusDataForItemsInIndexSet:indexSet animated:false forceforceCheckDownload:false];
        }];
    }
    else if ([path isEqualToString:@"/tg/service/synchronizationstate"])
    {
        int state = [((SGraphObjectNode *)resource).object intValue];
        
        NSString *stateString = nil;
        if (state & 2)
        {
            if (state & 4)
                stateString = TGLocalized(@"State.WaitingForNetwork");
            else {
                if (state & 8) {
                    if ((int)TGScreenSize().width == 320)
                        stateString = TGLocalized(@"State.Connecting");
                    else
                        stateString = TGLocalized(@"State.ConnectingToProxy");
                } else {
                    stateString = TGLocalized(@"State.Connecting");
                }
            }
        }
        else if (state & 1)
            stateString = TGLocalized(@"State.Updating");
        
        NSTimeInterval delay = stateString == nil || ((state & 2) && (state & 4)) ? 0.0 : ((state & 2) ? 1.5 : 2.0);
        [self _updateNetworkState:stateString delay:delay];
    }
    else if ([path isEqualToString:@"/tg/unreadChatsCount"])
    {
        if ([self _shouldDisplayProcessUnreadCount])
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                [TGDatabaseInstance() dispatchOnDatabaseThread:^
                {
                    int unreadChatsCount = [TGDatabaseInstance() unreadChatsCount];
                    int unreadChannelsCount = [TGDatabaseInstance() unreadChannelsCount];
                    if (unreadChatsCount == INT_MIN || unreadChannelsCount == INT_MIN)
                        return;
                    TGDispatchOnMainThread(^
                    {
                        TGModernConversationController *controller = self.controller;
                        [controller setGlobalUnreadCount:unreadChatsCount + unreadChannelsCount];
                    });
                } synchronous:false];
            });
        }
    }
    else if ([path isEqualToString:@"/tg/assets/currentWallpaperInfo"])
    {
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            [controller reloadBackground];
        });
    }
    else if ([path isEqualToString:@"/tg/conversation/historyCleared"])
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            if (_conversationId == [resource longLongValue])
            {
                [self systemClearedConversation];
            }
        }];
    }
    else if ([path isEqualToString:@"/tg/removedMediasForMessageIds"])
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            [self _updateMediaStatusDataForItemsWithMessageIdsInSet:resource];
        }];
    }
    else if ([path isEqualToString:@"/tg/conversation/*/readmessageContents"])
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            std::set<int32_t> messageIds;
            for (NSNumber *nMessageId in resource[@"messageIds"])
            {
                messageIds.insert((int32_t)[nMessageId intValue]);
            }
            
            NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
            NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
            
            NSUInteger count = _items.count;
            for (NSUInteger i = 0; i < count; i++)
            {
                TGMessageModernConversationItem *item = _items[i];
                if (messageIds.find(item->_message.mid) != messageIds.end())
                {
                    if (item->_message.contentProperties[@"contentsRead"] == nil || item->_message.containsUnseenMention)
                    {
                        item = [item deepCopy];
                        NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:item->_message.contentProperties];
                        contentProperties[@"contentsRead"] = [[TGMessageViewedContentProperty alloc] init];
                        item->_message.contentProperties = contentProperties;
                        item->_message.containsUnseenMention = false;
                        [(NSMutableArray *)_items replaceObjectAtIndex:i withObject:item];
                        [updatedItems addObject:item];
                        [updatedIndices addObject:@(i)];
                    }
                }
            }
            
            if (updatedItems.count != 0)
            {
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    int index = -1;
                    for (NSNumber *nIndex in updatedIndices)
                    {
                        index++;
                        [controller updateItemAtIndex:[nIndex intValue] toItem:updatedItems[index] delayAvailability:false];
                    }
                });
            }
        }];
    }
    else if ([path isEqualToString:[NSString stringWithFormat:@"/tg/conversation/(%lld)/readmessageContents", _conversationId]])
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            std::set<int32_t> messageIds;
            for (NSNumber *nMessageId in resource[@"messageIds"])
            {
                messageIds.insert((int32_t)[nMessageId intValue]);
            }
            
            NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
            NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
            
            NSUInteger count = _items.count;
            for (NSUInteger i = 0; i < count; i++)
            {
                TGMessageModernConversationItem *item = _items[i];
                if (messageIds.find(item->_message.mid) != messageIds.end())
                {
                    if (item->_message.contentProperties[@"contentsRead"] == nil || item->_message.containsUnseenMention)
                    {
                        item = [item deepCopy];
                        NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:item->_message.contentProperties];
                        contentProperties[@"contentsRead"] = [[TGMessageViewedContentProperty alloc] init];
                        item->_message.contentProperties = contentProperties;
                        item->_message.containsUnseenMention = false;
                        [(NSMutableArray *)_items replaceObjectAtIndex:i withObject:item];
                        [updatedItems addObject:item];
                        [updatedIndices addObject:@(i)];
                    }
                }
            }
            
            if (updatedItems.count != 0)
            {
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    int index = -1;
                    for (NSNumber *nIndex in updatedIndices)
                    {
                        index++;
                        [controller updateItemAtIndex:[nIndex intValue] toItem:updatedItems[index] delayAvailability:false];
                    }
                });
            }
        }];
    }
    else if ([path isEqualToString:[NSString stringWithFormat:@"/messagesEditedInConversation/(%lld)", _conversationId]]) {
        [TGModernConversationCompanion dispatchOnMessageQueue:^{
            NSMutableDictionary *messageIdToMessage = [[NSMutableDictionary alloc] init];
            for (TGMessage *message in resource) {
                messageIdToMessage[@(message.mid)] = message;
            }
            [self updateMessagesLive:messageIdToMessage animated:false];
        }];
    } else if ([path isEqualToString:[NSString stringWithFormat:@"/tg/peerDraft/%lld", _conversationId]]) {
        TGDispatchOnMainThread(^{
            TGModernConversationController *controller = self.controller;
            TGDatabaseMessageDraft *draft = resource;
            if ([draft isKindOfClass:[TGDatabaseMessageDraft class]]) {
                if (TGPeerIdIsUser(_conversationId))
                    [TGMessageEffects setPendingEffectId:draft.effectId forPeerId:_conversationId];
                [controller setInputText:draft.text entities:draft.entities replace:false replaceIfPrefix:true selectRange:NSMakeRange(0, 0) forceSelectRange:false];
            }
        });
    } else if ([path isEqualToString:[NSString stringWithFormat:@"/tg/peerUnseenMentionCount/%lld", _conversationId]]) {
        TGDispatchOnMainThread(^{
            TGModernConversationController *controller = self.controller;
            [controller setUnreadMentionCount:[(NSNumber *)resource intValue]];
        });
    } else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%@)/liveLocationsExpired", [self _conversationIdPathComponent]]]) {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
         {
             std::set<int32_t> messageIds;
             for (NSNumber *nMessageId in resource)
             {
                 messageIds.insert((int32_t)[nMessageId intValue]);
             }
             
             NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
             NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
             
             NSUInteger count = _items.count;
             for (NSUInteger i = 0; i < count; i++)
             {
                 TGMessageModernConversationItem *item = _items[i];
                 if (messageIds.find(item->_message.mid) != messageIds.end())
                 {
                     item = [item deepCopy];
                     [updatedItems addObject:item];
                     [updatedIndices addObject:@(i)];
                 }
             }
             
             if (updatedItems.count != 0)
             {
                 TGDispatchOnMainThread(^
                 {
                     TGModernConversationController *controller = self.controller;
                     int index = -1;
                     for (NSNumber *nIndex in updatedIndices)
                     {
                         index++;
                         [controller updateItemAtIndex:[nIndex intValue] toItem:updatedItems[index] delayAvailability:false];
                     }
                 });
             }
         }];
    } else if ([path isEqualToString:@"/as/updateRelativeTimestamps"]) {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
            NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
            
            NSUInteger count = _items.count;
            for (NSUInteger i = 0; i < count; i++)
            {
                TGMessageModernConversationItem *item = _items[i];
                
                bool isLiveLocation = item->_message.locationAttachment.period > 0;                
                if (isLiveLocation)
                {
                    item = [item deepCopy];
                    [updatedItems addObject:item];
                    [updatedIndices addObject:@(i)];
                }
            }
            
            if (updatedItems.count != 0)
            {
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    int index = -1;
                    for (NSNumber *nIndex in updatedIndices)
                    {
                        index++;
                        [controller updateItemAtIndex:[nIndex intValue] toItem:updatedItems[index] delayAvailability:false];
                    }
                });
            }
        }];
    }
    
    [super actionStageResourceDispatched:path resource:resource arguments:arguments];
}

- (void)actorMessageReceived:(NSString *)path messageType:(NSString *)messageType message:(id)message
{
    NSString *sendMessagePathPrefix = [self _sendMessagePathPrefix];
    if (sendMessagePathPrefix.length > 0 && [path hasPrefix:sendMessagePathPrefix])
    {
        if ([messageType isEqualToString:@"messageDeliveryConfirmed"])
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                int32_t mid = [message[@"previousMid"] intValue];
                _messageUploadProgress.erase(mid);
                [self _updateMessageDelivered:mid];
            }];
        }
        else if ([messageType isEqualToString:@"messageAlmostDelivered"])
        {
            [self unlockSendMessageSemaphore];
            
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                [self _updateMessageDelivered:[message[@"previousMid"] intValue]];
            }];
        }
        else if ([messageType isEqualToString:@"messageDeliveryFailed"])
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                int32_t mid = [message[@"previousMid"] intValue];
                
                if (_uploadingEditMessages[@(mid - TGMessageLocalMidEditBaseline)] != nil)
                {
                    int32_t originalMid = mid - TGMessageLocalMidEditBaseline;
                    TGMessage *originalMessage = [TGDatabaseInstance() loadMessageWithMid:originalMid peerId:_conversationId];
                    [self updateMessagesLive:@{ @(mid): originalMessage } animated:true];
                    _messageUploadProgress.erase(mid);
                    [_uploadingEditMessages removeObjectForKey:@(originalMid)];
                }
                else
                {
                    [self _updateMessageDeliveryFailed:mid];
                    _messageUploadProgress.erase(mid);
                }
                [self _updateItemProgress:mid animated:false];
            }];
        }
        else if ([messageType isEqualToString:@"messageProgress"])
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                int32_t mid = (int32_t)[message[@"mid"] intValue];
                float progress = [message[@"progress"] floatValue];
                
                _messageUploadProgress[mid] = progress;
                [self _updateItemProgress:mid animated:true];
            }];
        }
        else if ([messageType isEqualToString:@"messageProgressFinished"])
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
             {
                 int32_t mid = (int32_t)[message[@"mid"] intValue];
                 _messageUploadProgress.erase(mid);
                 [self _updateItemProgress:mid animated:true];
                 
                 if (mid >= TGMessageLocalMidEditBaseline)
                     [_uploadingEditMessages removeObjectForKey:@(mid - TGMessageLocalMidEditBaseline)];
             }];
        }
    }
}

- (void)_updateItemProgress:(int32_t)mid animated:(bool)animated
{
#ifdef DEBUG
    NSAssert([TGModernConversationCompanion isMessageQueue], @"Should be called on message queue");
#endif
    
    int32_t realMid = mid;
    if (mid >= TGMessageLocalMidEditBaseline && _uploadingEditMessages[@(mid - TGMessageLocalMidEditBaseline)] != nil)
        realMid = mid - TGMessageLocalMidEditBaseline;
    
    int index = -1;
    for (TGMessageModernConversationItem *item in _items)
    {
        index++;
        
        if (item->_message.mid == realMid)
        {
            float progress = -1.0f;
            auto it = _messageUploadProgress.find(mid);
            if (it != _messageUploadProgress.end())
                progress = it->second;
            
            TGDispatchOnMainThread(^
            {
                TGModernConversationController *controller = self.controller;
                [controller updateItemProgressAtIndex:index toProgress:progress animated:animated];
            });
            
            break;
        }
    }
}

- (void)_updateProgressForItemsInIndexSet:(NSIndexSet *)indexSet animated:(bool)animated
{
    if (_messageUploadProgress.empty() || indexSet.count == 0)
        return;
    
    NSMutableArray *updatedProgresses = [[NSMutableArray alloc] init];
    NSMutableArray *updatedIndices = [[NSMutableArray alloc] init];
    
    int indexCount = (int)indexSet.count;
    NSUInteger indices[indexCount];
    [indexSet getIndexes:indices maxCount:indexSet.count inIndexRange:nil];
    
    for (int i = 0; i < indexCount; i++)
    {
        TGMessageModernConversationItem *item = _items[indices[i]];
        
        int32_t uploadMid = item->_message.mid;
        if (_uploadingEditMessages[@(uploadMid)] != nil)
            uploadMid = uploadMid + TGMessageLocalMidEditBaseline;
        
        auto it = _messageUploadProgress.find(uploadMid);
        if (it != _messageUploadProgress.end())
        {
            [updatedProgresses addObject:@(it->second)];
            [updatedIndices addObject:@(indices[i])];
        }
    }
    
    if (updatedProgresses.count != 0)
    {
        TGDispatchOnMainThread(^
        {
            TGModernConversationController *controller = self.controller;
            
            int index = -1;
            for (NSNumber *nProgress in updatedProgresses)
            {
                index++;
                [controller updateItemProgressAtIndex:[updatedIndices[index] unsignedIntegerValue] toProgress:[nProgress floatValue] animated:animated];
            }
        });
    }
}

- (void)_updateControllerEmptyState:(bool)empty force:(bool)force
{
    bool historyMayExist = _items.count == 0 && (_moreMessagesAvailableAbove || _loadingMoreMessagesAbove || _loadingMoreMessagesBelow);
    [super _updateControllerEmptyState:empty && !historyMayExist force:force];
}

- (void)_scheduleAboveHistoryRetry
{
    if (_aboveHistoryRetryPending)
    {
        _loadingMoreMessagesAbove = true;
        return;
    }
    if (_aboveHistoryRetryCount >= 5)
        return;
    _aboveHistoryRetryPending = true;
    _loadingMoreMessagesAbove = true;
    NSTimeInterval delay = 2.0 * (1 << _aboveHistoryRetryCount);
    _aboveHistoryRetryCount++;
    uint32_t generation = ++_aboveHistoryRetryGeneration;
    __weak TGGenericModernConversationCompanion *weakSelf = self;
    TGDispatchAfter(delay, dispatch_get_main_queue(), ^
    {
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf->_aboveHistoryRetryGeneration != generation)
                return;
            strongSelf->_aboveHistoryRetryPending = false;
            strongSelf->_loadingMoreMessagesAbove = false;
            if (strongSelf.controller != nil && !strongSelf->_manualMessageManagement)
                [strongSelf _requestMoreMessagesAboveIncludingMessages:nil];
        }];
    });
}

- (void)actorCompleted:(int)status path:(NSString *)path result:(id)result
{
    NSString *sendMessagePathPrefix = [self _sendMessagePathPrefix];
    NSString *historyPathPrefix = [[NSString alloc] initWithFormat:@"/tg/conversations/(%@)/history/", [self _conversationIdPathComponent]];
    if ([path hasPrefix:historyPathPrefix])
    {
        NSRange historyDirectionRange = NSMakeRange(historyPathPrefix.length, path.length - historyPathPrefix.length);
        bool above = [path rangeOfString:@"(up" options:NSAnchoredSearch range:historyDirectionRange].location != NSNotFound;
        bool below = !above && [path rangeOfString:@"(down" options:NSAnchoredSearch range:historyDirectionRange].location != NSNotFound;
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            if (self.controller == nil)
                return;
            if (status == ASStatusSuccess)
            {
                _aboveHistoryRetryCount = 0;
                _aboveHistoryRetryGeneration++;
                if (_aboveHistoryRetryPending)
                {
                    _aboveHistoryRetryPending = false;
                    _loadingMoreMessagesAbove = false;
                }
                NSArray *messages = result[@"messages"];
                enum {
                    TGHistoryRequestAbove = 0,
                    TGHistoryRequestBelow = 1
                } historyRequestType = TGHistoryRequestAbove;
                bool moreAvailable = false;
                
                if (below && !above)
                {
                    historyRequestType = TGHistoryRequestBelow;
                    _loadingMoreMessagesBelow = false;
                    _moreMessagesAvailableBelow = messages.count != 0;
                    moreAvailable = _moreMessagesAvailableBelow;
                    if (moreAvailable && !_manualMessageManagement && [self historyBelowReadAheadAllowed])
                        [self _requestMoreMessagesBelowIncludingMessages:messages];
                }
                else if (above)
                {
                    historyRequestType = TGHistoryRequestAbove;
                    _loadingMoreMessagesAbove = false;
                    _moreMessagesAvailableAbove = messages.count != 0;
                    moreAvailable = _moreMessagesAvailableAbove;
                    if (moreAvailable && !_manualMessageManagement && [self historyAboveReadAheadAllowed])
                        [self _requestMoreMessagesAboveIncludingMessages:messages];
                }

                [self _addMessages:messages animated:false intent:historyRequestType == TGHistoryRequestBelow ? TGModernConversationAddMessageIntentLoadMoreMessagesBelow : TGModernConversationAddMessageIntentLoadMoreMessagesAbove];
                [self _updateControllerEmptyState:_items.count == 0 force:false];
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    
                    if (historyRequestType == TGHistoryRequestAbove)
                        [controller setEnableAboveHistoryRequests:moreAvailable];
                    else if (historyRequestType == TGHistoryRequestBelow)
                        [controller setEnableBelowHistoryRequests:moreAvailable];
                });
            }
            else
            {
                bool retryAbove = above && !_manualMessageManagement && _aboveHistoryRetryCount < 5;
                if (below && !above)
                {
                    _loadingMoreMessagesBelow = false;
                    _moreMessagesAvailableBelow = false;
                }
                else if (above)
                {
                    _loadingMoreMessagesAbove = false;
                    _moreMessagesAvailableAbove = retryAbove;
                }
                if (retryAbove)
                    [self _scheduleAboveHistoryRetry];
                [self _updateControllerEmptyState:_items.count == 0 force:false];
                
                TGDispatchOnMainThread(^
                {
                    TGModernConversationController *controller = self.controller;
                    if (below && !above)
                        [controller setEnableBelowHistoryRequests:false];
                    else if (above)
                        [controller setEnableAboveHistoryRequests:retryAbove];
                });
            }
        }];
    }
    else if (sendMessagePathPrefix.length > 0 && [path hasPrefix:[self _sendMessagePathPrefix]])
    {
        [self unlockSendMessageSemaphore];
        
        [TGModernConversationCompanion dispatchOnMessageQueue:^
        {
            if (status == ASStatusSuccess)
            {
                int32_t previousMid = (int32_t)[result[@"previousMid"] intValue];
                _messageUploadProgress.erase(previousMid);
                
                [self _updateMessageDelivered:previousMid mid:[result[@"mid"] intValue] date:[result[@"date"] intValue] message:result[@"message"] pts:[result[@"pts"] intValue]];
                
                [self _updateItemProgress:[result[@"mid"] intValue] animated:true];
            }
        }];
    }
    else if ([path hasPrefix:@"/tg/loadConversationAndMessageForSearch/"])
    {
        TGDispatchOnMainThread(^
        {
            [_progressWindow dismiss:true];
            
            int32_t messageId = _loadingMessageForSearch;
            int32_t scrollBackMessageId = _sourceMessageForSearch;
            _loadingMessageForSearch = 0;
            _sourceMessageForSearch = 0;
            
            [self _tryToScrollToMessageId:messageId scrollBackMessageId:scrollBackMessageId animated:_animatedTransitionInSearch forceUnseenMention:false];
        });
    }
    
    [super actorCompleted:status path:path result:result];
}

#pragma mark -

static id mediaIdForMessage(TGMessage *message)
{
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if (attachment.type == TGVideoMediaAttachmentType)
        {
            if (((TGVideoMediaAttachment *)attachment).videoId == 0)
                return nil;
            
            return [[TGMediaId alloc] initWithType:1 itemId:((TGVideoMediaAttachment *)attachment).videoId];
        }
        else if (attachment.type == TGImageMediaAttachmentType)
        {
            if (((TGImageMediaAttachment *)attachment).imageId == 0)
                return nil;
            
            return [[TGMediaId alloc] initWithType:2 itemId:((TGImageMediaAttachment *)attachment).imageId];
        }
        else if (attachment.type == TGDocumentMediaAttachmentType)
        {
            if (((TGDocumentMediaAttachment *)attachment).documentId != 0)
                return [[TGMediaId alloc] initWithType:3 itemId:((TGDocumentMediaAttachment *)attachment).documentId];
            else if (((TGDocumentMediaAttachment *)attachment).localDocumentId != 0 && ((TGDocumentMediaAttachment *)attachment).documentUri.length != 0)
                return [[TGMediaId alloc] initWithType:3 itemId:((TGDocumentMediaAttachment *)attachment).localDocumentId];
            
            return nil;
        }
        else if (attachment.type == TGAudioMediaAttachmentType)
        {
            if (((TGAudioMediaAttachment *)attachment).audioId != 0)
                return [[TGMediaId alloc] initWithType:4 itemId:((TGAudioMediaAttachment *)attachment).audioId];
            else if (((TGAudioMediaAttachment *)attachment).localAudioId != 0)
                return [[TGMediaId alloc] initWithType:4 itemId:((TGAudioMediaAttachment *)attachment).localAudioId];
            
            return nil;
        }
        else if (attachment.type == TGWebPageMediaAttachmentType) {
            TGDocumentMediaAttachment *documentAttachment = ((TGWebPageMediaAttachment *)attachment).document;
            TGImageMediaAttachment *imageAttachment = ((TGWebPageMediaAttachment *)attachment).photo;
            
            if (documentAttachment != nil) {
                if (documentAttachment.documentId != 0) {
                    return [[TGMediaId alloc] initWithType:3 itemId:documentAttachment.documentId];
                } else if (documentAttachment.localDocumentId != 0 && documentAttachment.documentUri.length != 0) {
                    return [[TGMediaId alloc] initWithType:3 itemId:documentAttachment.localDocumentId];
                }
            } else if (imageAttachment != nil) {
                if (imageAttachment.imageId == 0)
                    return nil;
                
                return [[TGMediaId alloc] initWithType:2 itemId:imageAttachment.imageId];
            }
        }
        else if (attachment.type == TGGameAttachmentType) {
            TGDocumentMediaAttachment *documentAttachment = ((TGGameMediaAttachment *)attachment).document;
            TGImageMediaAttachment *imageAttachment = ((TGGameMediaAttachment *)attachment).photo;
            
            if (documentAttachment != nil) {
                if (documentAttachment.documentId != 0) {
                    return [[TGMediaId alloc] initWithType:3 itemId:documentAttachment.documentId];
                } else if (documentAttachment.localDocumentId != 0 && documentAttachment.documentUri.length != 0) {
                    return [[TGMediaId alloc] initWithType:3 itemId:documentAttachment.localDocumentId];
                }
            } else if (imageAttachment != nil) {
                if (imageAttachment.imageId == 0)
                    return nil;
                
                return [[TGMediaId alloc] initWithType:2 itemId:imageAttachment.imageId];
            }
        } else if (attachment.type == TGInvoiceMediaAttachmentType) {
            TGImageMediaAttachment *imageAttachment = [((TGInvoiceMediaAttachment *)attachment) webpage].photo;
            
            if (imageAttachment != nil) {
                if (imageAttachment.imageId == 0)
                    return nil;
                
                return [[TGMediaId alloc] initWithType:5 itemId:imageAttachment.localImageId];
            }
        }
    }
    
    return nil;
}

- (void)_downloadMediaInMessage:(TGMessage *)message highPriority:(bool)highPriority
{
    [[TGOnegramDownloads instance] registerDownloadOfMessage:message peerId:message.cid != 0 ? message.cid : _conversationId];
    [self downloadMediaInMessage:message highPriority:highPriority automatic:false generation:0];
}

- (void)_downloadAutomaticMediaInMessage:(TGMessage *)message highPriority:(bool)highPriority generation:(int32_t)generation
{
    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if ([self shouldAutomaticallyDownloadAttachment:attachment message:message])
            [attachments addObject:attachment];
    }
    if (attachments.count == 0)
        return;
    TGMessage *filteredMessage = [message copy];
    filteredMessage.mediaAttachments = attachments;
    [self downloadMediaInMessage:filteredMessage highPriority:highPriority automatic:true generation:generation];
}

- (void)requestDownloadItem:(NSString *)path options:(NSDictionary *)options highPriority:(bool)highPriority message:(TGMessage *)message itemId:(id)itemId itemClass:(TGDownloadItemClass)itemClass automatic:(bool)automatic generation:(int32_t)generation
{
    TGDownloadManager *manager = [TGDownloadManager instance];
    if (!automatic)
    {
        [manager requestItem:path options:options changePriority:highPriority messageId:message.mid itemId:itemId groupId:_conversationId itemClass:itemClass];
        return;
    }
    int32_t estimatedSize = 0;
    if (itemClass == TGDownloadItemClassVideo)
    {
        TGVideoMediaAttachment *video = options[@"videoAttachment"];
        [video.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:&estimatedSize];
    }
    else if (itemClass == TGDownloadItemClassDocument)
    {
        TGDocumentMediaAttachment *document = options[@"documentAttachment"];
        estimatedSize = document.size;
    }
    else if (itemClass == TGDownloadItemClassAudio)
    {
        TGAudioMediaAttachment *audio = options[@"audioAttachment"];
        estimatedSize = audio.fileSize;
    }
    else
    {
        TGImageInfo *info = options[@"userProperties"][@"imageInfo"];
        [info closestImageUrlWithSize:CGSizeMake(1136.0f, 1136.0f) resultingSize:NULL resultingFileSize:&estimatedSize pickLargest:true];
    }
    NSMutableDictionary *automaticOptions = [options mutableCopy];
    automaticOptions[@"automaticDownload"] = @true;
    [manager requestAutomaticItem:path options:automaticOptions highPriority:highPriority messageId:message.mid itemId:itemId groupId:_conversationId itemClass:itemClass estimatedSize:estimatedSize generation:generation];
}

- (void)downloadMediaInMessage:(TGMessage *)message highPriority:(bool)highPriority automatic:(bool)automatic generation:(int32_t)generation
{
    int64_t conversationId = _conversationId;
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if (automatic && generation != [[TGDownloadManager instance] automaticDownloadGeneration])
            return;
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGVideoMediaAttachmentType)
            {
                TGVideoMediaAttachment *videoAttachment = (TGVideoMediaAttachment *)attachment;
                id mediaId = [[TGMediaId alloc] initWithType:1 itemId:videoAttachment.videoId];
                
                NSString *url = [videoAttachment.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL];
                
                if (url != nil)
                {
                    [self requestDownloadItem:[NSString stringWithFormat:@"/as/media/video/(%@)", url] options:[[NSDictionary alloc] initWithObjectsAndKeys:videoAttachment, @"videoAttachment", nil] highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassVideo automatic:automatic generation:generation];
                }
                
                break;
            }
            else if (attachment.type == TGImageMediaAttachmentType)
            {
                TGImageMediaAttachment *imageAttachment = (TGImageMediaAttachment *)attachment;
                id mediaId = [[TGMediaId alloc] initWithType:2 itemId:imageAttachment.imageId];
                
                NSString *url = [[imageAttachment imageInfo] closestImageUrlWithSize:CGSizeMake(1136, 1136) resultingSize:NULL pickLargest:true];
                
                if (url != nil)
                {
                    int contentHints = TGRemoteImageContentHintLargeFile;
                    if ([self imageDownloadsShouldAutosavePhotos] && !message.outgoing)
                        contentHints |= TGRemoteImageContentHintSaveToGallery;
                    
                    NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithObjectsAndKeys:[NSNumber numberWithInt:0], @"cancelTimeout", [TGRemoteImageView sharedCache], @"cache", [NSNumber numberWithBool:false], @"useCache", [NSNumber numberWithBool:false], @"allowThumbnailCache", [[NSNumber alloc] initWithInt:contentHints], @"contentHints", nil];
                    
                    if (imageAttachment.originInfo != nil)
                        options[@"originInfo"] = imageAttachment.originInfo;
                    else
                        options[@"originInfo"] = [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil cid:message.cid mid:message.mid];
                    
                    bool storeAsAsset = !message.outgoing && [self imageDownloadsShouldAutosavePhotos];
                    if ([message hasSelfDestructMedia]) {
                        storeAsAsset = false;
                    }
                    [options setObject:[[NSDictionary alloc] initWithObjectsAndKeys:
                                        [[NSNumber alloc] initWithInt:message.mid], @"messageId",
                                        [[NSNumber alloc] initWithLongLong:message.cid], @"conversationId",
                                        [[NSNumber alloc] initWithBool:false], @"forceSave",
                                        mediaId, @"mediaId", imageAttachment.imageInfo, @"imageInfo",
                                        [[NSNumber alloc] initWithBool:storeAsAsset], @"storeAsAsset",
                                        nil] forKey:@"userProperties"];
                    
                    [self requestDownloadItem:[NSString stringWithFormat:@"/img/(download:{filter:%@}%@)", @"maybeScale", url] options:options highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassImage automatic:automatic generation:generation];
                }
                
                break;
            }
            else if (attachment.type == TGDocumentMediaAttachmentType)
            {
                TGDocumentMediaAttachment *documentAttachment = (TGDocumentMediaAttachment *)attachment;
                if (documentAttachment.documentId != 0 || documentAttachment.documentUri.length != 0)
                {
                    NSString *downloadUri = documentAttachment.documentUri;
                    
                    if ([documentAttachment.documentUri hasPrefix:@"http"]) {
                        return;
                    }
                    
                    if (documentAttachment.originInfo == nil)
                        documentAttachment.originInfo = [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil cid:conversationId mid:message.mid];
                    
                    id mediaId = [[TGMediaId alloc] initWithType:3 itemId:documentAttachment.documentId != 0 ? documentAttachment.documentId : documentAttachment.localDocumentId];
                    [self requestDownloadItem:[NSString stringWithFormat:@"/tg/media/document/(%d:%" PRId64 ":%@)", documentAttachment.datacenterId, documentAttachment.documentId, downloadUri.length != 0 ? downloadUri : @""] options:[[NSDictionary alloc] initWithObjectsAndKeys:documentAttachment, @"documentAttachment", nil] highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassDocument automatic:automatic generation:generation];
                }
            }
            else if (attachment.type == TGWebPageMediaAttachmentType || attachment.type == TGGameAttachmentType) {
                TGWebPageMediaAttachment *webpage = attachment.type == TGWebPageMediaAttachmentType ? (TGWebPageMediaAttachment *)attachment : nil;
                TGGameMediaAttachment *game = attachment.type == TGGameAttachmentType ? (TGGameMediaAttachment *)attachment : nil;
                TGDocumentMediaAttachment *documentAttachment = webpage != nil ? webpage.document : game.document;
                TGImageMediaAttachment *imageAttachment = webpage != nil ? webpage.photo : game.photo;
                
                if (documentAttachment != nil) {
                    if (documentAttachment.documentId != 0 || documentAttachment.documentUri.length != 0)
                    {
                        NSString *downloadUri = documentAttachment.documentUri;
                        
                        if (documentAttachment.originInfo == nil)
                            documentAttachment.originInfo = (webpage.url.length != 0 ? [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil url:webpage.url] : [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil cid:conversationId mid:message.mid]);
                        
                        id mediaId = [[TGMediaId alloc] initWithType:3 itemId:documentAttachment.documentId != 0 ? documentAttachment.documentId : documentAttachment.localDocumentId];
                        [self requestDownloadItem:[NSString stringWithFormat:@"/tg/media/document/(%d:%" PRId64 ":%@)", documentAttachment.datacenterId, documentAttachment.documentId, downloadUri.length != 0 ? downloadUri : @""] options:[[NSDictionary alloc] initWithObjectsAndKeys:documentAttachment, @"documentAttachment", nil] highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassDocument automatic:automatic generation:generation];
                    }
                } else if (imageAttachment != nil) {
                    id mediaId = [[TGMediaId alloc] initWithType:2 itemId:imageAttachment.imageId];
                    
                    NSString *url = [[imageAttachment imageInfo] closestImageUrlWithSize:CGSizeMake(1136, 1136) resultingSize:NULL pickLargest:true];
                    
                    if (url != nil)
                    {
                        int contentHints = TGRemoteImageContentHintLargeFile;
                        if ([self imageDownloadsShouldAutosavePhotos] && !message.outgoing)
                            contentHints |= TGRemoteImageContentHintSaveToGallery;
                        
                        NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithObjectsAndKeys:[NSNumber numberWithInt:0], @"cancelTimeout", [TGRemoteImageView sharedCache], @"cache", [NSNumber numberWithBool:false], @"useCache", [NSNumber numberWithBool:false], @"allowThumbnailCache", [[NSNumber alloc] initWithInt:contentHints], @"contentHints", nil];
                        
                        if (imageAttachment.originInfo != nil)
                            options[@"originInfo"] = imageAttachment.originInfo;
                        else
                            options[@"originInfo"] = (webpage.url.length != 0 ? [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil url:webpage.url] : [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil cid:conversationId mid:message.mid]);
                        
                        [options setObject:[[NSDictionary alloc] initWithObjectsAndKeys:
                                            [[NSNumber alloc] initWithInt:message.mid], @"messageId",
                                            [[NSNumber alloc] initWithLongLong:message.cid], @"conversationId",
                                            [[NSNumber alloc] initWithBool:false], @"forceSave",
                                            mediaId, @"mediaId", imageAttachment.imageInfo, @"imageInfo",
                                            [[NSNumber alloc] initWithBool:false], @"storeAsAsset",
                                            nil] forKey:@"userProperties"];
                        
                        [self requestDownloadItem:[NSString stringWithFormat:@"/img/(download:{filter:%@}%@)", @"maybeScale", url] options:options highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassImage automatic:automatic generation:generation];
                    }
                }
            }
            else if (attachment.type == TGInvoiceMediaAttachmentType) {
                TGImageMediaAttachment *imageAttachment = [((TGInvoiceMediaAttachment *)attachment) webpage].photo;
                
                if (imageAttachment != nil) {
                    id mediaId = [[TGMediaId alloc] initWithType:5 itemId:imageAttachment.localImageId];
                    
                    NSString *url = [[imageAttachment imageInfo] closestImageUrlWithSize:CGSizeMake(1136, 1136) resultingSize:NULL pickLargest:true];
                    
                    if (url != nil)
                    {
                        int contentHints = TGRemoteImageContentHintLargeFile;
                        
                        NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithObjectsAndKeys:[NSNumber numberWithInt:0], @"cancelTimeout", [TGRemoteImageView sharedCache], @"cache", [NSNumber numberWithBool:false], @"useCache", [NSNumber numberWithBool:false], @"allowThumbnailCache", [[NSNumber alloc] initWithInt:contentHints], @"contentHints", nil];
                        
                        
                        [options setObject:[[NSDictionary alloc] initWithObjectsAndKeys:
                                            [[NSNumber alloc] initWithInt:message.mid], @"messageId",
                                            [[NSNumber alloc] initWithLongLong:message.cid], @"conversationId",
                                            [[NSNumber alloc] initWithBool:false], @"forceSave",
                                            mediaId, @"mediaId", imageAttachment.imageInfo, @"imageInfo",
                                            [[NSNumber alloc] initWithBool:false], @"storeAsAsset",
                                            nil] forKey:@"userProperties"];
                        
                        [self requestDownloadItem:[NSString stringWithFormat:@"/img/(download:{filter:%@}%@)", @"maybeScale", url] options:options highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassImage automatic:automatic generation:generation];
                    }
                }
            }
            else if (attachment.type == TGAudioMediaAttachmentType)
            {
                TGAudioMediaAttachment *audioAttachment = (TGAudioMediaAttachment *)attachment;
                if (audioAttachment.audioId != 0 || audioAttachment.audioUri.length != 0)
                {
                    if (audioAttachment.audioId != 0 && audioAttachment.downloadOriginInfo == nil)
                    {
                        TGMediaOriginInfo *audioOrigin = [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil cid:conversationId mid:message.mid];
                        audioAttachment.downloadOriginInfo = audioOrigin;
                    }
                    
                    id mediaId = [[TGMediaId alloc] initWithType:4 itemId:audioAttachment.audioId != 0 ? audioAttachment.audioId : audioAttachment.localAudioId];
                    [self requestDownloadItem:[NSString stringWithFormat:@"/tg/media/audio/(%" PRId32 ":%" PRId64 ":%@)", audioAttachment.datacenterId, audioAttachment.audioId, audioAttachment.audioUri.length != 0 ? audioAttachment.audioUri : @""] options:[[NSDictionary alloc] initWithObjectsAndKeys:audioAttachment, @"audioAttachment", nil] highPriority:highPriority message:message itemId:mediaId itemClass:TGDownloadItemClassAudio automatic:automatic generation:generation];
                }
            }
        }
    }];
}

- (void)updateMediaAccessTimeForMessageId:(int32_t)messageId
{
    [TGModernConversationCompanion dispatchOnMessageQueue:^
    {
        for (NSUInteger index = 0; index < _items.count; index++)
        {
            TGMessageModernConversationItem *item = _items[index];
            
            if (item->_message.mid == messageId)
            {
                TGMediaId *mediaId = mediaIdForMessage(item->_message);
                if (mediaId != 0)
                {
                    [TGDatabaseInstance() updateLastUseDateForMediaType:mediaId.type mediaId:mediaId.itemId messageId:messageId];
                }
                
                bool maybeReadContents = false;
                for (id attachment in item->_message.mediaAttachments)
                {
                    if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
                    {
                        maybeReadContents = true;
                        break;
                    } else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
                    {
                        if (((TGVideoMediaAttachment *)attachment).roundMessage)
                        {
                            maybeReadContents = true;
                        }
                        break;
                    }
                    else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]]) {
                        for (id attribute in ((TGDocumentMediaAttachment *)attachment).attributes) {
                            if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]]) {
                                if (((TGDocumentAttributeAudio *)attribute).isVoice) {
                                    maybeReadContents = true;
                                }
                                break;
                            }
                        }
                        break;
                    }
                }
                
                if (maybeReadContents && [self allowMessageForwarding])
                {
                    if (!item->_message.outgoing)
                    {
                        bool found = item->_message.contentProperties[@"contentsRead"] != nil || item->_message.containsUnseenMention;
                        
                        if (!found)
                        {
                            bool readMention = item->_message.containsUnseenMention;
                            
                            NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:item->_message.contentProperties];
                            contentProperties[@"contentsRead"] = [[TGMessageViewedContentProperty alloc] init];
                            TGMessageModernConversationItem *updatedItem = [item deepCopy];
                            updatedItem->_message.contentProperties = contentProperties;
                            updatedItem->_message.containsUnseenMention = false;
                            ((NSMutableArray *)_items)[index] = updatedItem;
                            int32_t convType = 0;
                            int64_t convPeerId = 0;
                            if (TGPeerIdIsChannel(_conversationId)) {
                                convType = 1;
                                convPeerId = TGChannelIdFromPeerId(_conversationId);
                            }
                            TGDatabaseAction action = { .type = TGDatabaseActionReadMessageContents, .subject = item->_message.mid, .arg0 = convPeerId, .arg1 = convType};
                            if (![TGOnegramGhostReceipts suppressContentReadOfMessageId:item->_message.mid peerId:item->_message.cid mention:false expiringMedia:false])
                            {
                                [TGDatabaseInstance() storeQueuedActions:[NSArray arrayWithObject:[[NSValue alloc] initWithBytes:&action objCType:@encode(TGDatabaseAction)]]];
                                [ActionStageInstance() requestActor:@"/tg/service/synchronizeactionqueue/(global)" options:nil watcher:TGTelegraphInstance];
                            }
                            
                            NSMutableDictionary *readContentsByPeer = nil;
                            if (readMention) {
                                readContentsByPeer = [NSMutableDictionary dictionary];
                                readContentsByPeer[@(item->_message.cid)] = @[@(item->_message.mid)];
                            }
                            
                            [TGDatabaseInstance() transactionAddMessages:nil notifyAddedMessages:false removeMessages:nil updateMessages:@[[[TGDatabaseUpdateContentsRead alloc] initWithPeerId:item->_message.cid messageId:item->_message.mid]] updatePeerDrafts:nil removeMessagesInteractive:nil keepDates:false removeMessagesInteractiveForEveryone:false updateConversationDatas:nil applyIncomingReadStates:nil applyMaxOutgoingReadIds:nil applyMaxOutgoingReadDates:nil applyUnreadMarks:nil readHistoryForPeerIds:nil resetPeerReadStates:nil resetPeerUnseenMentionsStates:nil clearConversationsWithPeerIds:nil clearConversationsInteractive:false removeConversationsWithPeerIds:nil updatePinnedConversations:nil synchronizePinnedConversations:false forceReplacePinnedConversations:false readMessageContentsInteractive:readContentsByPeer deleteEarlierHistory:nil updateFeededChannels:nil newlyJoinedFeedId:nil synchronizeFeededChannels:false calculateUnreadChats:false];
                            
                            TGDispatchOnMainThread(^
                            {
                                TGModernConversationController *controller = self.controller;
                                [controller updateItemAtIndex:index toItem:updatedItem delayAvailability:false];
                            });
                        }
                    }
                }
                
                break;
            }
        }
    }];
}

- (id)acquireAudioRecordingActivityHolder
{
    return [[TGTelegraphInstance activityManagerForConversationId:_conversationId accessHash:[self requestAccessHash]] addActivityWithType:@"recordingAudio" priority:0];
}

- (id)acquireVideoMessageRecordingActivityHolder
{
    return [[TGTelegraphInstance activityManagerForConversationId:_conversationId accessHash:[self requestAccessHash]] addActivityWithType:@"recordingVideoMessage" priority:0];
}

- (id)acquireLocationPickingActivityHolder
{
    if (TGPeerIdIsChannel(_conversationId)) {
        return nil;
    }
    return [[TGTelegraphInstance activityManagerForConversationId:_conversationId accessHash:[self requestAccessHash]] addActivityWithType:@"pickingLocation" priority:0];
}

- (SSignal *)hashtagListForHashtag:(NSString *)hashtag
{
    
    NSMutableArray *hashtagsFromCurrentMessages = [[NSMutableArray alloc] init];
    
    return [[TGRecentHashtagsSignal recentHashtagsFromSpaces:TGHashtagSpaceEntered | TGHashtagSpaceSearchedBy] map:^id (NSArray *recentHashtags)
    {
        [hashtagsFromCurrentMessages removeObjectsInArray:recentHashtags];
        NSArray *combinedHashtags = [recentHashtags arrayByAddingObjectsFromArray:hashtagsFromCurrentMessages];
        
        if (hashtag.length == 0)
            return combinedHashtags;
        
        NSMutableArray *filteredHashtags = [[NSMutableArray alloc] init];
        for (NSString *listHashtag in combinedHashtags)
        {
            if ([listHashtag hasPrefix:hashtag])
                [filteredHashtags addObject:listHashtag];
        }
        
        return filteredHashtags;
    }];
}

- (void)navigateToMessageSearch
{
    TGModernConversationController *controller = self.controller;
    [controller activateSearch];
}

- (void)_replaceMessages:(NSArray *)newMessages atMessageId:(int32_t)atMessageId peerId:(int64_t)peerId expandFrom:(int32_t)expandMessageId jump:(bool)jump top:(bool)top messageIdForVisibleHoleDirection:(int32_t)messageIdForVisibleHoleDirection scrollBackMessageId:(int32_t)scrollBackMessageId animated:(bool)animated {
    [super _replaceMessages:newMessages atMessageId:atMessageId peerId:peerId expandFrom:expandMessageId jump:jump top:top messageIdForVisibleHoleDirection:messageIdForVisibleHoleDirection scrollBackMessageId:scrollBackMessageId animated:animated];
    
    [[TGDownloadManager instance] requestState:self.actionHandle];
}

- (int64_t)requestPeerId {
    return _conversationId;
}

- (int64_t)requestAccessHash {
    return 0;
}

- (void)scheduleReadHistory {
    if (self.previewMode)
        return;
        
    TGDispatchOnMainThread(^
    {
        TGModernConversationController *controller = self.controller;
        if ([controller canReadHistory])
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                [self _markIncomingMessagesAsReadSilent];
            }];
            
            [TGDatabaseInstance() dispatchOnDatabaseThread:^
            {
                [TGDatabaseInstance() transactionReadHistoryForPeerIds:@[[TGReadPeerMessagesRequest interactiveRequestWithPeerId:_conversationId]]];
            } synchronous:false];
        }
        else
        {
            [TGModernConversationCompanion dispatchOnMessageQueue:^
            {
                _needsToReadHistory = true;
            }];
        }
    });
}
            
- (bool)shouldFastScrollDown {
    return false;
}

- (SSignal *)inlineResultForMentionText:(NSString *)mention text:(NSString *)text {
    TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
    int64_t peerId = [self requestPeerId];
    int64_t accessHash = [self requestAccessHash];
    return [[TGPeerInfoSignals resolveBotDomain:mention] mapToSignal:^SSignal *(id peer) {
        if ([peer isKindOfClass:[TGUser class]]) {
            return [[[SSignal single:@true] then:[TGBotSignals botContextResultForUserId:((TGUser *)peer).uid peerId:peerId accessHash:accessHash query:text geoPoint:nil offset:@"" forceAllowLocation:false]] onNext:^(id next) {
                if (next != nil) {
                    TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
                    if (strongSelf != nil && ![strongSelf allowMessageForwarding]) {
                        [strongSelf maybeAskForInlineBots];
                    }
                }
            }];
        } else {
            return [SSignal fail:nil];
        }
    }];
}

- (SSignal *)contextBotInfoForText:(NSString *)text {
    if ([text hasPrefix:@"@"]) {
        NSRange spaceRange = [text rangeOfString:@" "];
        if (spaceRange.location != NSNotFound) {
            NSString *query = [[text substringToIndex:spaceRange.location] substringFromIndex:1];
            if (query.length >= 2) {
                return [[TGPeerInfoSignals resolveBotDomain:query] map:^id(TGUser *user) {
                    if (user.contextBotPlaceholder.length != 0) {
                        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
                        dict[@"placeholder"] = (spaceRange.location == text.length - 1) ? user.contextBotPlaceholder : @"";
                        dict[@"contextBotMode"] = @true;
                        if (user != nil) {
                            dict[@"user"] = user;
                        }
                        return dict;
                    } else {
                        return @{};
                    }
                }];
            }
        } else if ([text hasSuffix:@"bot"]) {
            bool matches = true;
            for (int i = 1; i < (int)text.length; i++) {
                unichar c = [text characterAtIndex:i];
                if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_')) {
                    matches = false;
                    break;
                }
            }
            
            if (matches) {
                NSString *query = [text substringFromIndex:1];
                if (query.length >= 2) {
                    return [[TGPeerInfoSignals resolveBotDomain:query] map:^id(TGUser *user) {
                        if (user.contextBotPlaceholder.length != 0) {
                            NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
                            dict[@"placeholder"] = [@" " stringByAppendingString:user.contextBotPlaceholder];
                            dict[@"contextBotMode"] = @true;
                            if (user != nil) {
                                dict[@"user"] = user;
                            }
                            return dict;
                        } else {
                            return @{};
                        }
                    }];
                }
            }
        }
    }
    
    return [SSignal single:@{}];
}

- (id)playlistMetadata:(bool)voice {
    return @{@"peerId": @(_conversationId), @"voice": @(voice)};
}

- (bool)canAddNewMessagesToTop {
    return !_moreMessagesAvailableBelow;
}

- (void)presentRichMessageMedias:(NSArray *)medias index:(NSInteger)index
{
    TGModernConversationController *controller = self.controller;
    if (controller == nil || medias.count == 0)
        return;
    TGInstantPageMedia *centralMedia = medias[(NSUInteger)MAX(0, MIN((NSInteger)medias.count - 1, index))];
    TGModernGalleryController *galleryController = [[TGModernGalleryController alloc] initWithContext:[TGLegacyComponentsContext shared]];
    TGItemCollectionGalleryModel *model = [[TGItemCollectionGalleryModel alloc] initWithMedias:medias centralMedia:centralMedia];
    __weak TGGenericModernConversationCompanion *weakSelf = self;
    __weak TGModernGalleryController *weakGallery = galleryController;
    model.openLinkRequested = ^(NSString *url)
    {
        __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
        if (strongSelf != nil && url.length != 0)
            [strongSelf actionStageActionRequested:@"openLinkRequested" options:@{@"url": url}];
        __strong TGModernGalleryController *strongGallery = weakGallery;
        [strongGallery dismissWhenReadyAnimated:true];
    };
    galleryController.model = model;
    galleryController.asyncTransitionIn = true;
    galleryController.defaultStatusBarStyle = UIStatusBarStyleLightContent;
    galleryController.shouldAnimateStatusBarStyleTransition = false;
    galleryController.finishedTransitionIn = ^(__unused id<TGModernGalleryItem> item, TGModernGalleryItemView *itemView)
    {
        if ([itemView isKindOfClass:[TGItemCollectionGalleryVideoItemView class]])
        {
            [((TGItemCollectionGalleryVideoItemView *)itemView) play];
            [((TGItemCollectionGalleryVideoItemView *)itemView) showPlayButton];
        }
    };
    TGOverlayControllerWindow *controllerWindow = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:controller contentController:galleryController];
    controllerWindow.hidden = false;
}

- (void)presentRichMessageDocumentAtPath:(NSString *)path messageId:(int32_t)messageId
{
    TGModernConversationController *controller = self.controller;
    if (controller == nil)
        return;
    CGRect sourceRect = CGRectMake(CGFloor(controller.view.bounds.size.width / 2.0f), CGFloor(controller.view.bounds.size.height / 2.0f), 1.0f, 1.0f);
    __weak TGGenericModernConversationCompanion *weakSelf = self;
    if ([TGApplicationPackageMenu presentForFileAtPath:path document:nil inView:controller.view sourceRect:sourceRect openInOtherApplication:^(NSURL *packageURL)
    {
        __strong TGGenericModernConversationCompanion *strongSelf = weakSelf;
        [strongSelf presentRichMessageDocumentAtURL:packageURL messageId:messageId];
    }])
        return;
    [self presentRichMessageDocumentAtURL:[NSURL fileURLWithPath:path] messageId:messageId];
}

- (void)presentRichMessageDocumentAtURL:(NSURL *)url messageId:(int32_t)messageId
{
    TGModernConversationController *controller = self.controller;
    if (controller == nil)
        return;
    TGDocumentController *documentController = [[TGDocumentController alloc] initWithURL:url messageId:messageId];
    documentController.useDefaultAction = [self encryptUploads];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone)
        [controller.navigationController pushViewController:documentController animated:true];
    else
    {
        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[documentController]];
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
        [controller presentViewController:navigationController animated:true completion:nil];
    }
}

- (void)updateMessagesLive:(NSDictionary *)messageIdToMessage animated:(bool)animated {
    NSMutableArray *updatedItems = [[NSMutableArray alloc] init];
    NSMutableArray *atIndices = [[NSMutableArray alloc] init];
    
    NSMutableSet *forceAnimated = nil;
    
    NSInteger itemIndex = -1;
    for (TGMessageModernConversationItem *item in _items)
    {
        itemIndex++;
        
        TGMessage *message = messageIdToMessage[@(item->_message.mid)];
        if (message != nil) {
            TGMessageModernConversationItem *updatedItem = [item copy];
            updatedItem->_message = [updatedItem->_message copy];
            updatedItem->_message.groupedId = message.groupedId;
            updatedItem->_message.mediaAttachments = message.mediaAttachments;
            updatedItem->_message.text = message.text;
            updatedItem->_message.flags = message.flags;
            updatedItem->_message.contentProperties = message.contentProperties;
            [updatedItem _updateLiveLocationExpiration];
            
            bool isExpiredLiveLocation = [item isExpiredLiveLocation] != [updatedItem isExpiredLiveLocation];

            bool animateExpiration = [item->_message hasExpiredMedia] != [updatedItem->_message hasExpiredMedia] || isExpiredLiveLocation;
            if (animateExpiration) {
                if (forceAnimated == nil) {
                    forceAnimated = [[NSMutableSet alloc] init];
                }
                [forceAnimated addObject:@(message.mid)];
            }
            
            [updatedItems addObject:updatedItem];
            [atIndices addObject:@(itemIndex)];
        }
    }
    
    if (updatedItems.count != 0)
    {
        for (NSUInteger i = 0; i < updatedItems.count; i++)
        {
            [((NSMutableArray *)_items) replaceObjectAtIndex:[atIndices[i] unsignedIntegerValue] withObject:updatedItems[i]];
        }
        
        NSMutableIndexSet *indexSet = [[NSMutableIndexSet alloc] init];
        for (NSNumber *nIndex in atIndices) {
            [indexSet addIndex:[nIndex intValue]];
        }
        
        TGDispatchOnMainThread(^{
            TGModernConversationController *controller = self.controller;
            int index = -1;
            for (TGMessageModernConversationItem *messageItem in updatedItems)
            {
                index++;
                bool animateExpiration = [forceAnimated containsObject:@(messageItem->_message.mid)];
                [controller updateItemAtIndex:[atIndices[index] unsignedIntegerValue] toItem:messageItem delayAvailability:false animated:animated || animateExpiration animateTransition:animateExpiration force:false];
            }
        });
        
        [self _updateMediaStatusDataForItemsInIndexSet:indexSet animated:false forceforceCheckDownload:true];
    }
    
    if (_callbackInProgressMessageId != 0 && messageIdToMessage[@(_callbackInProgressMessageId)] != nil) {
        _callbackInProgressMessageId = 0;
        [self.callbackInProgress set:[SSignal single:nil]];
    }
}

- (SSignal *)primaryTitlePanel {
    return [SSignal single:nil];
}

- (SSignal *)editingContextForMessageWithId:(int32_t)messageId {
    return [[TGGroupManagementSignals messageEditData:_conversationId accessHash:_accessHash messageId:messageId] catch:^SSignal *(__unused id error) {
        return [SSignal single:nil];
    }];
}

- (SSignal *)saveEditedMessageWithId:(int32_t)messageId text:(NSString *)text entities:(NSArray *)entities disableLinkPreviews:(bool)disableLinkPreviews {
    TGGenericModernConversationCompanionReference *lifetimeBox = _ogLifetimeBox;
    int64_t peerId = _conversationId;
    SSignal *notModified = [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id{
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
        NSString *messageText = message.text;
        for (id attachment in message.mediaAttachments) {
            if ([attachment isKindOfClass:[TGImageMediaAttachment class]] || [attachment isKindOfClass:[TGVideoMediaAttachment class]] || [attachment isKindOfClass:[TGDocumentMediaAttachment class]])
            {
                messageText = message.caption;
            }
        }
        
        if (TGStringCompare(text, messageText) && !disableLinkPreviews) {
            return [SSignal complete];
        } else {
            return [SSignal fail:nil];
        }
    }] switchToLatest];
    
    notModified = [SSignal fail:nil];
    
    return [notModified catch:^SSignal *(__unused id error) {
        return [[[[TGGroupManagementSignals editMessage:[self requestPeerId] accessHash:[self requestAccessHash] messageId:messageId text:text entities:entities disableLinksPreview:disableLinkPreviews media:nil] mapToSignal:^SSignal *(TGMessage *updatedMessage) {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
            if (strongSelf != nil) {
                TGMessage *message = updatedMessage;
                if (message == nil) {
                    return [SSignal fail:nil];
                } else {
                    return [SSignal single:message];
                }
            }
            
            return [SSignal complete];
        }] deliverOn:[TGModernConversationCompanion messageQueue]] onNext:^(TGMessage *message) {
            TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
            if (strongSelf != nil) {
                [strongSelf updateMessagesLive:@{@(message.mid): message} animated:false];
            }
        }];
    }];
}

+ (bool)canDeleteMessageForEveryone:(TGMessage *)message peerId:(int64_t)peerId isPeerAdmin:(bool)isPeerAdmin {
    if (peerId == TGTelegraphInstance.clientUserId)
        return false;
    
    int32_t maxRevokeTime = 60 * 60 * 24 * 2;
    bool canRevokeIncoming = false;
    if (TGPeerIdIsUser(peerId))
    {
        NSData *data = [TGDatabaseInstance() customProperty:@"privateMaxRevokeTime"];
        if (data.length >= 4)
            [data getBytes:&maxRevokeTime length:4];
        
        data = [TGDatabaseInstance() customProperty:@"privateRevokeInboxAvailable"];
        if (data.length >= 4)
        {
            int32_t value = 0;
            [data getBytes:&value length:4];
            canRevokeIncoming = value != 0;
        }
    }
    else if (TGPeerIdIsGroup(peerId))
    {
        NSData *data = [TGDatabaseInstance() customProperty:@"groupMaxRevokeTime"];
        if (data.length >= 4)
            [data getBytes:&maxRevokeTime length:4];
    }
    else if (TGPeerIdIsChannel(peerId))
    {
        NSData *data = [TGDatabaseInstance() customProperty:@"maxChannelMessageEditTime"];
        if (data.length >= 4)
            [data getBytes:&maxRevokeTime length:4];
    }

    if ([TGTelegramNetworking instance].approximateRemoteTime > message.date + maxRevokeTime)
        return false;
    
    if (message.outgoing || canRevokeIncoming)
        return true;
    
    if (isPeerAdmin)
        return true;
    
    return false;
}

- (bool)canDeleteMessageForEveryone:(TGMessage *)message {
    return [TGGenericModernConversationCompanion canDeleteMessageForEveryone:message peerId:_conversationId isPeerAdmin:[self isPeerAdmin]];
}

- (bool)canEditMessage:(TGMessage *)message {
    if (message.mid >= TGMessageLocalMidBaseline || message.deliveryState == TGMessageDeliveryStateFailed) {
        return false;
    }
    
    bool editable = true;
    bool hasEditableContent = message.text.length != 0;
    for (id attachment in message.mediaAttachments) {
        if ([attachment isKindOfClass:[TGBotContextResultAttachment class]]) {
            editable = false;
            break;
        } else if ([attachment isKindOfClass:[TGImageMediaAttachment class]]) {
            hasEditableContent = true;
        } else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]] && !((TGVideoMediaAttachment *)attachment).roundMessage) {
            hasEditableContent = true;
        } else if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]]) {
            editable = false;
            break;
        } else if ([attachment isKindOfClass:[TGViaUserAttachment class]]) {
            editable = false;
            break;
        } else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]]) {
            hasEditableContent = ![((TGDocumentMediaAttachment *)attachment) isSticker];
            break;
        } else if ([attachment isKindOfClass:[TGLocationMediaAttachment class]]) {
            editable = false;
            break;
        }
    }
    
    if (!editable || !hasEditableContent) {
        return false;
    }
    
    int32_t maxChannelMessageEditTime = 60 * 60 * 24 * 2;
    NSData *data = [TGDatabaseInstance() customProperty:@"maxChannelMessageEditTime"];
    if (data.length >= 4) {
        [data getBytes:&maxChannelMessageEditTime length:4];
    }
    
    if (_conversationId != TGTelegraphInstance.clientUserId) {
        if ([TGTelegramNetworking instance].approximateRemoteTime > message.date + maxChannelMessageEditTime) {
            return false;
        }
    }
    
    if (message.outgoing) {
        return true;
    }
    
    return false;
}

- (bool)messageSearchByDateAvailable {
    return true;
}

- (bool)useOnlyLocalLiveLocations
{
    return false;
}

- (SSignal *)groupCallTitlePanelSignalWithLifetimeBox:(TGGenericModernConversationCompanionReference *)lifetimeBox
{
    int64_t peerId = _conversationId;
    if (!TGPeerIdIsGroup(peerId) && !TGPeerIdIsChannel(peerId))
        return [SSignal single:[NSNull null]];
    SSignal *summarySignal = [[[SSignal single:@(peerId)] deliverOn:[SQueue mainQueue]] mapToSignal:^SSignal *(__unused id next)
    {
        TGGroupCallManager *manager = TGTelegraphInstance.groupCallManager;
        return [SSignal combineSignals:@[[manager groupCallSummaryForPeerId:peerId], [manager currentSessionSignal]]];
    }];
    return [[summarySignal deliverOn:[SQueue mainQueue]] map:^id(NSArray *values)
    {
        TGGenericModernConversationCompanion *strongSelf = OGGenericCompanionFromBox(lifetimeBox);
        TGGroupCallSummary *summary = [values[0] isKindOfClass:[TGGroupCallSummary class]] ? values[0] : nil;
        TGGroupCallSession *session = [values[1] isKindOfClass:[TGGroupCallSession class]] ? values[1] : nil;
        if (strongSelf == nil || summary == nil || (session != nil && session.reference.callId == summary.info.callId))
            return [NSNull null];
        if (strongSelf->_groupCallTitlePanel == nil)
        {
            strongSelf->_groupCallTitlePanel = [[TGGroupCallTitlePanel alloc] init];
            strongSelf->_groupCallTitlePanel.joinPressed = ^
            {
                [[TGInterfaceManager instance] openGroupCallForPeerId:peerId];
            };
        }
        strongSelf->_groupCallTitlePanel.presentation = strongSelf.controller.presentation ?: TGPresentation.current;
        [strongSelf->_groupCallTitlePanel setSummary:summary];
        return strongSelf->_groupCallTitlePanel;
    }];
}

- (SSignal *)liveLocationSignal
{
    SSignal *ownLiveLocationSignal = [[TGTelegraphInstance.liveLocationManager sessionForPeerId:_conversationId] map:^id(TGLiveLocationSession *session)
    {
        if (session != nil)
        {
            TGUser *user = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
            TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:session.messageId peerId:session.peerId];
            return [[TGLiveLocation alloc] initWithMessage:message peer:user hasOwnSession:true isOwnLocation:true isExpired:false];
        }
        else
        {
            return [NSNull null];
        }
    }];
    
    SSignal *remoteLiveLocationsSignal = [[[TGLiveLocationSignals liveLocationsForPeerId:self.conversationId includeExpired:false onlyLocal:[self useOnlyLocalLiveLocations]] map:^NSArray *(NSArray *messages)
    {
        NSMutableArray *filteredMessages = [[NSMutableArray alloc] init];
        for (TGMessage *message in messages)
        {
            if (message.fromUid != TGTelegraphInstance.clientUserId)
                [filteredMessages addObject:message];
        }
        return filteredMessages;
    }] map:^NSArray *(NSArray *messages)
    {
        NSMutableArray *entries = [[NSMutableArray alloc] init];
        for (TGMessage *message in messages)
        {
            id peer = nil;
            int64_t peerId = message.fromUid;
            if (TGPeerIdIsChannel(peerId))
                peer = [TGDatabaseInstance() loadChannels:@[@(peerId)]][@(peerId)];
            else
                peer = [TGDatabaseInstance() loadUser:peerId];
            
            TGLiveLocation *entry = [[TGLiveLocation alloc] initWithMessage:message peer:peer hasOwnSession:false isOwnLocation:false isExpired:false];
            [entries addObject:entry];
        }
        return entries;
    }];
    
    SSignal *combinedSignal = [[SSignal combineSignals:@[ownLiveLocationSignal, remoteLiveLocationsSignal] withInitialStates:@[[NSNull null], @[]]] map:^id(NSArray *result)
    {
        NSMutableArray *entries = [[NSMutableArray alloc] init];
        if (![result.firstObject isKindOfClass:[NSNull class]])
            [entries addObject:result.firstObject];
        [entries addObjectsFromArray:result.lastObject];
        return entries;
    }];
    return combinedSignal;
}

@end
