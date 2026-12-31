#import "TGMaterialChatMedia.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGOverlayControllerWindow.h"

#import "TGApplication.h"
#import "TGApplicationPackageMenu.h"
#import "TGBusinessLocationViewer.h"
#import "TGDatabase.h"
#import "TGDocumentController.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGGenericPeerMediaGalleryModel.h"
#import "TGGenericPeerPlaylistSignals.h"
#import "TGGifGalleryModel.h"
#import "TGLegacyComponentsContext.h"
#import "TGModernGalleryNewVideoItemView.h"
#import "TGMusicPlayer.h"
#import "TGOnegramDownloads.h"
#import "TGPresentation.h"
#import "TGSendMessageSignals.h"
#import "TGTelegraph.h"

NSString *const TGMaterialChatMediaStatePlay = @"play";
NSString *const TGMaterialChatMediaStatePause = @"pause";
NSString *const TGMaterialChatMediaStateDownload = @"download";
NSString *const TGMaterialChatMediaStateLoading = @"loading";

static TGDocumentMediaAttachment *TGMaterialChatMediaDocument(TGMessage *message)
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
            return attachment;
    }
    return nil;
}

static TGDocumentAttributeAudio *TGMaterialChatMediaAudioAttribute(TGDocumentMediaAttachment *document)
{
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
            return attribute;
    }
    return nil;
}

static TGMediaAttachment *TGMaterialChatMediaRoundVideo(TGMessage *message)
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGVideoMediaAttachment class]] && ((TGVideoMediaAttachment *)attachment).roundMessage)
            return attachment;
        if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && [(TGDocumentMediaAttachment *)attachment isRoundVideo])
            return attachment;
    }
    return nil;
}

static bool TGMaterialChatMediaIsPlayable(TGMessage *message, bool *isVoice)
{
    if (TGMaterialChatMediaRoundVideo(message) != nil)
    {
        *isVoice = true;
        return true;
    }
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
        {
            *isVoice = true;
            return true;
        }
    }
    TGDocumentAttributeAudio *audio = TGMaterialChatMediaAudioAttribute(TGMaterialChatMediaDocument(message));
    *isVoice = audio.isVoice;
    return audio != nil;
}

static bool TGMaterialChatMediaIsFile(TGDocumentMediaAttachment *document)
{
    return document != nil && ![document isSticker] && ![document isAnimated] && ![document isRoundVideo] && TGMaterialChatMediaAudioAttribute(document) == nil;
}

static NSString *TGMaterialChatMediaDuration(int32_t duration)
{
    int32_t seconds = MAX(0, duration);
    return [[NSString alloc] initWithFormat:@"%d:%02d", seconds / 60, seconds % 60];
}

@implementation TGMaterialChatMedia
{
    int64_t _peerId;
    __weak TGViewController *_hostController;
    SMetaDisposable *_playingDisposable;
    SMetaDisposable *_downloadsDisposable;
    NSNumber *_playingMessageId;
    NSDictionary *_downloadingItems;
    NSMutableSet *_availableDocumentKeys;
}

- (instancetype)initWithPeerId:(int64_t)peerId hostController:(TGViewController *)hostController
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _hostController = hostController;
        _downloadingItems = @{};
        _availableDocumentKeys = [[NSMutableSet alloc] init];
        _playingDisposable = [[SMetaDisposable alloc] init];
        _downloadsDisposable = [[SMetaDisposable alloc] init];

        __weak TGMaterialChatMedia *weakSelf = self;
        [_playingDisposable setDisposable:[[[TGTelegraphInstance.musicPlayer playingStatus] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
        {
            [weakSelf applyPlayingStatus:status];
        }]];
        [_downloadsDisposable setDisposable:[[[[TGOnegramDownloads instance] snapshots] deliverOn:[SQueue mainQueue]] startWithNext:^(TGOnegramDownloadsSnapshot *snapshot)
        {
            [weakSelf applyDownloads:snapshot];
        }]];
    }
    return self;
}

- (void)dealloc
{
    [_playingDisposable dispose];
    [_downloadsDisposable dispose];
}

- (void)notifyStatesChanged
{
    if (_statesChanged != nil)
        _statesChanged();
}

- (void)applyPlayingStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerItem *item = status.item;
    bool plays = item != nil && !status.paused && item.conversationId == _peerId && [(id)item.key isKindOfClass:[NSNumber class]];
    NSNumber *playingMessageId = plays ? (NSNumber *)item.key : nil;
    if (playingMessageId == _playingMessageId || [playingMessageId isEqual:_playingMessageId])
        return;
    _playingMessageId = playingMessageId;
    [self notifyStatesChanged];
}

- (void)applyDownloads:(TGOnegramDownloadsSnapshot *)snapshot
{
    NSMutableDictionary *items = [[NSMutableDictionary alloc] init];
    for (TGOnegramDownloadItem *item in snapshot.downloadingItems)
    {
        if (item.peerId == _peerId && item.state == TGOnegramDownloadStateDownloading)
            items[@(item.messageId)] = item;
    }
    bool changed = ![[NSSet setWithArray:[items allKeys]] isEqualToSet:[NSSet setWithArray:[_downloadingItems allKeys]]];
    _downloadingItems = items;
    if (changed)
        [self notifyStatesChanged];
}

- (bool)isDocumentAvailable:(TGDocumentMediaAttachment *)document companion:(TGGenericModernConversationCompanion *)companion
{
    NSString *key = [[NSString alloc] initWithFormat:@"%lld:%lld", document.documentId, document.localDocumentId];
    if ([_availableDocumentKeys containsObject:key])
        return true;
    NSString *path = [companion fileUrlForDocumentMedia:document].path;
    if (path.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:path])
        return false;
    [_availableDocumentKeys addObject:key];
    return true;
}

- (NSString *)stateForMessage:(TGMessage *)message companion:(TGGenericModernConversationCompanion *)companion
{
    bool isVoice = false;
    if (TGMaterialChatMediaIsPlayable(message, &isVoice))
        return [_playingMessageId intValue] == message.mid && _playingMessageId != nil ? TGMaterialChatMediaStatePause : TGMaterialChatMediaStatePlay;

    TGDocumentMediaAttachment *document = TGMaterialChatMediaDocument(message);
    bool animation = document != nil && [document isAnimated] && ![document isSticker];
    if (companion == nil || (!animation && !TGMaterialChatMediaIsFile(document)) || message.mid >= TGMessageLocalMidBaseline)
        return @"";
    if (_downloadingItems[@(message.mid)] != nil)
        return TGMaterialChatMediaStateLoading;
    return [self isDocumentAvailable:document companion:companion] ? @"" : TGMaterialChatMediaStateDownload;
}

+ (TGMediaAttachment *)roundVideoInMessage:(TGMessage *)message
{
    return TGMaterialChatMediaRoundVideo(message);
}

- (NSString *)subtitleForMessage:(TGMessage *)message
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
            return TGMaterialChatMediaDuration(((TGAudioMediaAttachment *)attachment).duration);
    }
    TGDocumentMediaAttachment *document = TGMaterialChatMediaDocument(message);
    TGDocumentAttributeAudio *audio = TGMaterialChatMediaAudioAttribute(document);
    if (audio != nil)
    {
        NSString *duration = TGMaterialChatMediaDuration(audio.duration);
        return !audio.isVoice && audio.performer.length != 0 ? [[NSString alloc] initWithFormat:@"%@ · %@", audio.performer, duration] : duration;
    }
    return TGMaterialChatMediaIsFile(document) && document.size > 0 ? ([TGStringUtils stringForFileSize:document.size] ?: @"") : @"";
}

- (bool)openMessage:(TGMessage *)message inMessages:(NSArray *)messages companion:(TGGenericModernConversationCompanion *)companion sourceRect:(CGRect)sourceRect
{
    if (companion == nil || [message hasSelfDestructMedia] || [message isViewOnceMedia])
        return false;

    bool isVoice = false;
    if (TGMaterialChatMediaIsPlayable(message, &isVoice))
    {
        [self playMessage:message voice:isVoice companion:companion];
        return true;
    }

    TGLocationMediaAttachment *location = message.locationAttachment;
    if (location != nil)
    {
        if (location.isLiveLocation)
            return false;
        id peer = TGPeerIdIsUser(message.fromUid) ? (id)[TGDatabaseInstance() loadUser:message.fromUid] : (id)[TGDatabaseInstance() loadConversationWithId:message.fromUid != 0 ? message.fromUid : _peerId];
        [TGBusinessLocationViewer presentLocationAttachment:location peer:peer fromController:_hostController presentation:[TGPresentation current]];
        return true;
    }

    for (id attachment in message.mediaAttachments)
    {
        bool photo = [attachment isKindOfClass:[TGImageMediaAttachment class]];
        bool video = [attachment isKindOfClass:[TGVideoMediaAttachment class]] && !((TGVideoMediaAttachment *)attachment).roundMessage;
        if (!photo && !video)
            continue;
        if (message.mid >= TGMessageLocalMidBaseline || ![companion allowMessageForwarding])
            return false;
        [self presentGalleryForMessage:message inMessages:messages companion:companion];
        return true;
    }

    TGDocumentMediaAttachment *document = TGMaterialChatMediaDocument(message);
    bool animation = document != nil && [document isAnimated] && ![document isSticker];
    if (!animation && !TGMaterialChatMediaIsFile(document))
        return false;
    TGOnegramDownloadItem *downloadingItem = _downloadingItems[@(message.mid)];
    if (downloadingItem != nil)
        [[TGOnegramDownloads instance] cancelItem:downloadingItem];
    else if (![self isDocumentAvailable:document companion:companion])
        [companion _downloadMediaInMessage:message highPriority:true];
    else if (animation)
        [self presentAnimationForMessage:message companion:companion];
    else
        [self openDocument:document messageId:message.mid companion:companion sourceRect:sourceRect];
    return true;
}

- (void)playMessage:(TGMessage *)message voice:(bool)voice companion:(TGGenericModernConversationCompanion *)companion
{
    __weak TGMaterialChatMedia *weakSelf = self;
    [[[[TGTelegraphInstance.musicPlayer playingStatus] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
    {
        __strong TGMaterialChatMedia *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGMusicPlayer *player = TGTelegraphInstance.musicPlayer;
        if (status.item != nil && status.item.conversationId == strongSelf->_peerId && [(id)status.item.key isEqual:@(message.mid)])
        {
            [player controlPlayPause];
            return;
        }
        bool important = TGMessageSortKeySpace(message.sortKey) == TGMessageSpaceImportant;
        [player setPlaylist:[TGGenericPeerPlaylistSignals playlistForPeerId:message.cid important:important atMessageId:message.mid voice:voice] initialItemKey:@(message.mid) metadata:[companion playlistMetadata:voice]];
    }];
}

- (NSArray *)albumMessagesForMessage:(TGMessage *)message inMessages:(NSArray *)messages
{
    if (message.groupedId == 0)
        return @[message];
    NSMutableArray *album = [[NSMutableArray alloc] init];
    for (TGMessage *candidate in messages)
    {
        if (candidate.groupedId == message.groupedId)
            [album addObject:candidate];
    }
    return album.count > 1 ? album : @[message];
}

- (void)presentGalleryForMessage:(TGMessage *)message inMessages:(NSArray *)messages companion:(TGGenericModernConversationCompanion *)companion
{
    TGViewController *hostController = _hostController;
    if (hostController == nil)
        return;

    TGModernGalleryController *galleryController = [[TGModernGalleryController alloc] initWithContext:[TGLegacyComponentsContext shared]];
    TGGenericPeerMediaGalleryModel *model = [[TGGenericPeerMediaGalleryModel alloc] initWithPeerId:_peerId allowActions:true messages:[self albumMessagesForMessage:message inMessages:messages] atMessageId:message.mid];
    model.disableDelete = ![companion canDeleteMessages];
    model.disableSharing = [companion contentIsCopyProtected];

    __weak TGModernGalleryController *weakGalleryController = galleryController;
    int64_t accessHash = [companion requestAccessHash];
    model.openLinkRequested = ^(NSString *url)
    {
        [(TGApplication *)[UIApplication sharedApplication] openURL:[NSURL URLWithString:url] forceNative:true];
        [weakGalleryController dismissWhenReadyAnimated:true];
    };
    int64_t chatPeerId = _peerId;
    model.shareAction = ^(NSArray *messageIds, int64_t fromPeerId, NSArray *peerIds, NSString *caption)
    {
        SSignal *signal = [TGSendMessageSignals forwardMessagesWithMessageIds:messageIds toPeerIds:peerIds fromPeerId:fromPeerId != 0 ? fromPeerId : chatPeerId fromPeerAccessHash:accessHash grouped:messageIds.count > 1];
        if (caption.length != 0)
            signal = [[TGSendMessageSignals broadcastMessageWithText:caption toPeerIds:peerIds] then:signal];
        [signal startWithNext:nil];
    };

    galleryController.model = model;
    [self presentGalleryController:galleryController hostController:hostController];
}

- (void)presentAnimationForMessage:(TGMessage *)message companion:(TGGenericModernConversationCompanion *)companion
{
    TGViewController *hostController = _hostController;
    if (hostController == nil)
        return;
    TGModernGalleryController *galleryController = [[TGModernGalleryController alloc] initWithContext:[TGLegacyComponentsContext shared]];
    TGGifGalleryModel *model = [[TGGifGalleryModel alloc] initWithMessage:message];
    __weak TGModernGalleryController *weakGalleryController = galleryController;
    model.openLinkRequested = ^(NSString *url)
    {
        [(TGApplication *)[UIApplication sharedApplication] openURL:[NSURL URLWithString:url] forceNative:true];
        [weakGalleryController dismissWhenReadyAnimated:true];
    };
    int64_t chatPeerId = _peerId;
    int64_t accessHash = [companion requestAccessHash];
    model.shareAction = ^(TGMessage *sharedMessage, NSArray *peerIds, NSString *caption)
    {
        SSignal *signal = [TGSendMessageSignals forwardMessagesWithMessageIds:@[@(sharedMessage.mid)] toPeerIds:peerIds fromPeerId:chatPeerId fromPeerAccessHash:accessHash grouped:false];
        if (caption.length != 0)
            signal = [[TGSendMessageSignals broadcastMessageWithText:caption toPeerIds:peerIds] then:signal];
        [signal startWithNext:nil];
    };
    galleryController.model = model;
    [self presentGalleryController:galleryController hostController:hostController];
}

- (void)presentGalleryController:(TGModernGalleryController *)galleryController hostController:(TGViewController *)hostController
{
    galleryController.finishedTransitionIn = ^(__unused id<TGModernGalleryItem> item, TGModernGalleryItemView *itemView)
    {
        if ([itemView isKindOfClass:[TGModernGalleryNewVideoItemView class]])
            [(TGModernGalleryNewVideoItemView *)itemView loadAndPlay];
    };
    galleryController.beginTransitionOut = ^UIView *(__unused id<TGModernGalleryItem> item, TGModernGalleryItemView *itemView)
    {
        if ([itemView isKindOfClass:[TGModernGalleryNewVideoItemView class]])
            [(TGModernGalleryNewVideoItemView *)itemView stopForOutTransition];
        return nil;
    };

    TGOverlayControllerWindow *controllerWindow = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:hostController contentController:galleryController];
    controllerWindow.hidden = false;
}

- (void)openDocument:(TGDocumentMediaAttachment *)document messageId:(int32_t)messageId companion:(TGGenericModernConversationCompanion *)companion sourceRect:(CGRect)sourceRect
{
    TGViewController *hostController = _hostController;
    NSURL *url = [companion fileUrlForDocumentMedia:document];
    if (hostController == nil || url == nil)
        return;
    [companion updateMediaAccessTimeForMessageId:messageId];
    __weak TGMaterialChatMedia *weakSelf = self;
    if ([TGApplicationPackageMenu presentForFileAtPath:url.path document:document inView:hostController.view sourceRect:sourceRect openInOtherApplication:^(NSURL *packageURL)
    {
        [weakSelf presentDocumentAtURL:packageURL messageId:messageId];
    }])
        return;
    [self presentDocumentAtURL:url messageId:messageId];
}

- (void)presentDocumentAtURL:(NSURL *)url messageId:(int32_t)messageId
{
    TGViewController *hostController = _hostController;
    TGDocumentController *documentController = [[TGDocumentController alloc] initWithURL:url messageId:messageId];
    if (!TGIsPad())
    {
        [hostController.navigationController pushViewController:documentController animated:true];
        return;
    }
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[documentController]];
    navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
    navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    [hostController presentViewController:navigationController animated:true completion:nil];
}

@end
