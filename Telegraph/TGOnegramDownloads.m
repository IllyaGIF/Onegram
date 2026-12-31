#import "TGOnegramDownloads.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGDownloadManager.h"
#import "TGVideoDownloadActor.h"
#import "TGPreparedLocalDocumentMessage.h"
#import "OGMediaFetchDescriptor+Telegraph.h"
#import "OGTorrentAlbum.h"
#import "OGMusicCollection.h"
#import "TGMusicPlayerItem.h"

static const NSUInteger TGOnegramDownloadsRecentLimit = 200;
static const CFAbsoluteTime TGOnegramDownloadsRequestTimeout = 20.0;
static const int32_t TGOnegramDownloadMediaTypeVideo = 1;
static const int32_t TGOnegramDownloadMediaTypeDocument = 3;

static NSString *TGOnegramDownloadKey(int64_t peerId, int32_t messageId)
{
    return [[NSString alloc] initWithFormat:@"%lld_%d", (long long)peerId, (int)messageId];
}

static NSString *TGOnegramDownloadMediaKey(int32_t mediaType, int64_t mediaId)
{
    return [[NSString alloc] initWithFormat:@"%d_%lld", (int)mediaType, (long long)mediaId];
}

static bool TGOnegramDownloadMediaIdentity(TGMediaAttachment *media, int32_t *mediaType, int64_t *mediaId)
{
    if ([media isKindOfClass:[TGVideoMediaAttachment class]])
    {
        *mediaType = TGOnegramDownloadMediaTypeVideo;
        *mediaId = ((TGVideoMediaAttachment *)media).videoId;
        return *mediaId != 0;
    }
    if ([media isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)media;
        *mediaType = TGOnegramDownloadMediaTypeDocument;
        *mediaId = document.documentId != 0 ? document.documentId : document.localDocumentId;
        return *mediaId != 0;
    }
    return false;
}

@interface TGOnegramDownloadItem ()

@property (nonatomic, strong) NSString *key;
@property (nonatomic) int64_t peerId;
@property (nonatomic) int32_t messageId;
@property (nonatomic) int32_t date;
@property (nonatomic, strong) TGMessage *message;
@property (nonatomic, strong) TGMediaAttachment *media;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *fileName;
@property (nonatomic, strong) NSString *peerTitle;
@property (nonatomic, strong) NSString *filePath;
@property (nonatomic) int64_t size;
@property (nonatomic) bool forwardable;
@property (nonatomic) TGOnegramDownloadState state;
@property (nonatomic) float progress;

@end

@implementation TGOnegramDownloadItem

- (bool)isInProgress
{
    return _state == TGOnegramDownloadStateDownloading || _state == TGOnegramDownloadStatePaused;
}

- (bool)matchesQuery:(NSString *)query
{
    if (query.length == 0)
        return true;
    NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
    for (NSString *candidate in @[_title ?: @"", _fileName ?: @"", _peerTitle ?: @""])
    {
        if ([candidate rangeOfString:query options:options].location != NSNotFound)
            return true;
    }
    return false;
}

@end

@interface TGOnegramDownloadsSnapshot ()

@property (nonatomic, strong) NSArray *downloadingItems;
@property (nonatomic, strong) NSArray *recentItems;

@end

@implementation TGOnegramDownloadsSnapshot

- (bool)isEmpty
{
    return _downloadingItems.count == 0 && _recentItems.count == 0;
}

- (bool)hasRunningItems
{
    for (TGOnegramDownloadItem *item in _downloadingItems)
    {
        if (item.state == TGOnegramDownloadStateDownloading)
            return true;
    }
    return false;
}

@end

@interface TGOnegramDownloadEntry : NSObject

@property (nonatomic) int64_t peerId;
@property (nonatomic) int32_t messageId;
@property (nonatomic) int32_t mediaType;
@property (nonatomic) int64_t mediaId;
@property (nonatomic) int32_t date;
@property (nonatomic, strong) TGMessage *message;
@property (nonatomic, strong) TGMediaAttachment *media;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *fileName;
@property (nonatomic, strong) NSString *peerTitle;
@property (nonatomic, strong) NSString *filePath;
@property (nonatomic) int64_t size;
@property (nonatomic) bool forwardable;
@property (nonatomic) bool available;
@property (nonatomic) bool paused;
@property (nonatomic) NSUInteger pendingCancellations;
@property (nonatomic) float progress;
@property (nonatomic) CFAbsoluteTime requestedAt;
@property (nonatomic, strong) TGOnegramDownloadItem *recentItem;

- (NSString *)key;
- (NSString *)mediaKey;

@end

@implementation TGOnegramDownloadEntry

- (NSString *)key
{
    return TGOnegramDownloadKey(_peerId, _messageId);
}

- (NSString *)mediaKey
{
    return TGOnegramDownloadMediaKey(_mediaType, _mediaId);
}

@end

@interface TGOnegramDownloads () <ASWatcher>
{
    SQueue *_queue;
    SVariable *_snapshots;
    NSFileManager *_fileManager;
    int64_t _userId;
    bool _loaded;
    NSMutableArray *_pending;
    NSMutableArray *_recent;
    NSTimeInterval _removedThrough;
}

@property (nonatomic, strong) ASHandle *actionHandle;

@end

@implementation TGOnegramDownloads

+ (TGOnegramDownloads *)instance
{
    static TGOnegramDownloads *singleton = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        singleton = [[TGOnegramDownloads alloc] init];
    });
    return singleton;
}

+ (TGMediaAttachment *)downloadableMediaInMessage:(TGMessage *)message
{
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if (attachment.type == TGVideoMediaAttachmentType)
        {
            TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)attachment;
            if (video.videoId == 0 || video.roundMessage)
                return nil;
            return [video.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL] != nil ? video : nil;
        }
        if (attachment.type == TGDocumentMediaAttachmentType)
        {
            TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)attachment;
            if (document.documentId == 0 && (document.localDocumentId == 0 || document.documentUri.length == 0))
                return nil;
            if ([document.documentUri hasPrefix:@"http"])
                return nil;
            if ([document isSticker] || [document isAnimated] || [document isVoice] || [document isRoundVideo])
                return nil;
            return document;
        }
    }
    return nil;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:false];
        _queue = [[SQueue alloc] init];
        _snapshots = [[SVariable alloc] init];
        _fileManager = [[NSFileManager alloc] init];
        _pending = [[NSMutableArray alloc] init];
        _recent = [[NSMutableArray alloc] init];
        [ActionStageInstance() watchForPath:@"downloadManagerStateChanged" watcher:self];
        [_queue dispatch:^
        {
            [self prepare];
            [self publish];
        }];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
}

- (SSignal *)snapshots
{
    return [_snapshots signal];
}

#pragma mark - Storage

- (NSString *)storagePathForUserId:(int64_t)userId
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-downloads-%lld.plist", (long long)userId]];
}

- (bool)prepare
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (_loaded && userId == _userId)
        return userId != 0;

    _userId = userId;
    _loaded = true;
    [_pending removeAllObjects];
    [_recent removeAllObjects];
    if (userId == 0)
        return false;

    _removedThrough = 0;
    bool musicRecorded = false;
    NSArray *stored = [[NSArray alloc] initWithContentsOfFile:[self storagePathForUserId:userId]];
    for (id value in stored)
    {
        if (![value isKindOfClass:[NSDictionary class]])
            continue;
        NSDictionary *dictionary = value;
        if (dictionary[@"removedThrough"] != nil)
        {
            _removedThrough = [dictionary[@"removedThrough"] doubleValue];
            continue;
        }
        if (dictionary[@"musicRecorded"] != nil)
        {
            musicRecorded = [dictionary[@"musicRecorded"] boolValue];
            continue;
        }
        TGOnegramDownloadEntry *entry = [[TGOnegramDownloadEntry alloc] init];
        entry.peerId = [dictionary[@"peerId"] longLongValue];
        entry.messageId = [dictionary[@"messageId"] intValue];
        entry.mediaType = [dictionary[@"mediaType"] intValue];
        entry.mediaId = [dictionary[@"mediaId"] longLongValue];
        entry.date = [dictionary[@"date"] intValue];
        if (entry.peerId == 0 || entry.messageId == 0 || entry.mediaId == 0)
            continue;
        [_recent addObject:entry];
        if (_recent.count == TGOnegramDownloadsRecentLimit)
            break;
    }
    for (TGOnegramDownloadEntry *entry in _recent)
        [self resolveEntry:entry];
    if (!musicRecorded)
    {
        [self recordMusicOfEntries:_recent.reverseObjectEnumerator.allObjects];
        [self persist];
    }
    return true;
}

- (void)recordMusicOfEntries:(NSArray *)entries
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGOnegramDownloadEntry *entry in entries)
    {
        if (!entry.available || entry.message == nil || TGPeerIdIsSecretChat(entry.peerId))
            continue;
        TGMusicPlayerItem *item = [TGMusicPlayerItem itemWithMessage:entry.message author:nil];
        if ([OGMusicChatTrack keepsItem:item])
            [items addObject:item];
    }
    if (items.count == 0)
        return;
    [OGMusicChatTrack recordItems:items];
    TGDispatchOnMainThread(^
    {
        for (TGMusicPlayerItem *item in items)
            [OGMusicCollection reloadThumbnailForItem:item];
    });
}

- (void)persist
{
    if (_userId == 0)
        return;
    NSMutableArray *serialized = [[NSMutableArray alloc] initWithCapacity:_recent.count];
    [serialized addObject:@{@"musicRecorded": @true}];
    if (_removedThrough > 0)
        [serialized addObject:@{@"removedThrough": @(_removedThrough)}];
    for (TGOnegramDownloadEntry *entry in _recent)
    {
        [serialized addObject:@{
            @"peerId": @(entry.peerId),
            @"messageId": @(entry.messageId),
            @"mediaType": @(entry.mediaType),
            @"mediaId": @(entry.mediaId),
            @"date": @(entry.date)
        }];
    }
    if (![serialized writeToFile:[self storagePathForUserId:_userId] atomically:true])
        TGLog(@"[Onegram] downloads list write failed");
}

#pragma mark - Resolution

- (void)describePeerOfEntry:(TGOnegramDownloadEntry *)entry
{
    int64_t peerId = entry.peerId;
    if (peerId == _userId)
    {
        entry.peerTitle = TGLocalized(@"DialogList.SavedMessages");
        entry.forwardable = true;
    }
    else if (TGPeerIdIsSecretChat(peerId))
    {
        entry.peerTitle = [[TGDatabaseInstance() loadUser:[TGDatabaseInstance() encryptedParticipantIdForConversationId:peerId]] displayName] ?: @"";
        entry.forwardable = false;
    }
    else if (TGPeerIdIsUser(peerId))
    {
        entry.peerTitle = [[TGDatabaseInstance() loadUser:peerId] displayName] ?: @"";
        entry.forwardable = ![TGDatabaseInstance() loadConversationWithId:peerId].noForwards;
    }
    else
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        entry.peerTitle = conversation.chatTitle ?: @"";
        entry.forwardable = !conversation.noForwards;
    }
}

- (void)describeEntry:(TGOnegramDownloadEntry *)entry message:(TGMessage *)message media:(TGMediaAttachment *)media
{
    entry.message = message;
    entry.media = media;
    entry.recentItem = nil;
    [self describePeerOfEntry:entry];

    if ([media isKindOfClass:[TGVideoMediaAttachment class]])
    {
        TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)media;
        int size = 0;
        NSString *url = [video.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:&size];
        entry.size = size;
        entry.title = TGLocalized(@"Message.Video");
        entry.fileName = nil;
        entry.filePath = [TGVideoDownloadActor localPathForVideoUrl:url];
    }
    else
    {
        TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)media;
        NSString *fileName = [document fileName];
        NSString *title = fileName.length != 0 ? fileName : TGLocalized(@"Message.File");
        for (id attribute in document.attributes)
        {
            if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
            {
                TGDocumentAttributeAudio *audio = (TGDocumentAttributeAudio *)attribute;
                if (audio.title.length != 0)
                    title = audio.performer.length != 0 ? [[NSString alloc] initWithFormat:@"%@ — %@", audio.performer, audio.title] : audio.title;
                break;
            }
        }
        NSString *directory = [OGMediaFetchDescriptor storeDirectoryForDocument:document];
        entry.size = document.size;
        entry.title = title;
        entry.fileName = fileName;
        entry.filePath = [directory stringByAppendingPathComponent:[document safeFileName]];
        if (document.documentId != 0 && document.localDocumentId != 0 && ![_fileManager fileExistsAtPath:entry.filePath])
        {
            NSString *localDirectory = [TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:document.localDocumentId version:document.version];
            NSString *localPath = [localDirectory stringByAppendingPathComponent:document.safeFileName];
            if ([_fileManager fileExistsAtPath:localPath])
                entry.filePath = localPath;
        }
    }
    [self updateAvailabilityOfEntry:entry];
}

- (void)resolveEntry:(TGOnegramDownloadEntry *)entry
{
    TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:entry.messageId peerId:entry.peerId];
    TGMediaAttachment *media = [TGOnegramDownloads downloadableMediaInMessage:message];
    int32_t mediaType = 0;
    int64_t mediaId = 0;
    if (media == nil || !TGOnegramDownloadMediaIdentity(media, &mediaType, &mediaId) || mediaType != entry.mediaType || mediaId != entry.mediaId)
    {
        entry.message = nil;
        entry.media = nil;
        entry.recentItem = nil;
        entry.available = false;
        return;
    }
    [self describeEntry:entry message:message media:media];
}

- (void)updateAvailabilityOfEntry:(TGOnegramDownloadEntry *)entry
{
    bool available = false;
    if ([entry.media isKindOfClass:[TGVideoMediaAttachment class]])
        available = [TGVideoDownloadActor isVideoDownloaded:_fileManager url:[((TGVideoMediaAttachment *)entry.media).videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL]];
    else if (entry.filePath.length != 0)
        available = [_fileManager fileExistsAtPath:entry.filePath];
    if (available != entry.available)
    {
        entry.available = available;
        entry.recentItem = nil;
    }
}

#pragma mark - Snapshots

- (TGOnegramDownloadItem *)itemForEntry:(TGOnegramDownloadEntry *)entry state:(TGOnegramDownloadState)state
{
    TGOnegramDownloadItem *item = [[TGOnegramDownloadItem alloc] init];
    item.key = [entry key];
    item.peerId = entry.peerId;
    item.messageId = entry.messageId;
    item.date = entry.date;
    item.message = entry.message;
    item.media = entry.media;
    item.title = entry.title;
    item.fileName = entry.fileName;
    item.peerTitle = entry.peerTitle;
    item.filePath = entry.filePath;
    item.size = entry.size;
    item.forwardable = entry.forwardable;
    item.state = state;
    item.progress = entry.progress;
    return item;
}

- (void)publish
{
    NSMutableArray *downloadingItems = [[NSMutableArray alloc] initWithCapacity:_pending.count];
    NSMutableSet *pendingKeys = [[NSMutableSet alloc] initWithCapacity:_pending.count];
    for (TGOnegramDownloadEntry *entry in _pending)
    {
        [downloadingItems addObject:[self itemForEntry:entry state:entry.paused ? TGOnegramDownloadStatePaused : TGOnegramDownloadStateDownloading]];
        [pendingKeys addObject:[entry key]];
    }

    NSMutableArray *recentItems = [[NSMutableArray alloc] initWithCapacity:_recent.count];
    for (TGOnegramDownloadEntry *entry in _recent)
    {
        if (entry.media == nil || [pendingKeys containsObject:[entry key]])
            continue;
        if (entry.recentItem == nil)
            entry.recentItem = [self itemForEntry:entry state:entry.available ? TGOnegramDownloadStateAvailable : TGOnegramDownloadStateMissing];
        [recentItems addObject:entry.recentItem];
    }

    TGOnegramDownloadsSnapshot *snapshot = [[TGOnegramDownloadsSnapshot alloc] init];
    snapshot.downloadingItems = downloadingItems;
    snapshot.recentItems = recentItems;
    [_snapshots set:[SSignal single:snapshot]];
}

#pragma mark - Lookup

- (TGOnegramDownloadEntry *)entryWithKey:(NSString *)key inList:(NSArray *)list
{
    for (TGOnegramDownloadEntry *entry in list)
    {
        if ([[entry key] isEqualToString:key])
            return entry;
    }
    return nil;
}

- (TGOnegramDownloadEntry *)pendingEntryWithMediaKey:(NSString *)mediaKey
{
    for (TGOnegramDownloadEntry *entry in _pending)
    {
        if ([[entry mediaKey] isEqualToString:mediaKey])
            return entry;
    }
    return nil;
}

#pragma mark - Download manager

- (void)requestEntry:(TGOnegramDownloadEntry *)entry
{
    entry.paused = false;
    entry.requestedAt = CFAbsoluteTimeGetCurrent();
    TGMediaId *itemId = [[TGMediaId alloc] initWithType:(uint8_t)entry.mediaType itemId:entry.mediaId];
    if ([entry.media isKindOfClass:[TGVideoMediaAttachment class]])
    {
        TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)entry.media;
        NSString *url = [video.videoInfo urlWithQuality:0 actualQuality:NULL actualSize:NULL];
        [[TGDownloadManager instance] requestItem:[[NSString alloc] initWithFormat:@"/as/media/video/(%@)", url] options:[[NSDictionary alloc] initWithObjectsAndKeys:video, @"videoAttachment", nil] changePriority:true messageId:entry.messageId itemId:itemId groupId:entry.peerId itemClass:TGDownloadItemClassVideo];
    }
    else
    {
        TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)entry.media;
        if (document.originInfo == nil)
            document.originInfo = [TGMediaOriginInfo mediaOriginInfoWithFileReference:nil fileReferences:nil cid:entry.peerId mid:entry.messageId];
        [[TGDownloadManager instance] requestItem:[[NSString alloc] initWithFormat:@"/tg/media/document/(%d:%lld:%@)", document.datacenterId, (long long)document.documentId, document.documentUri.length != 0 ? document.documentUri : @""] options:[[NSDictionary alloc] initWithObjectsAndKeys:document, @"documentAttachment", nil] changePriority:true messageId:entry.messageId itemId:itemId groupId:entry.peerId itemClass:TGDownloadItemClassDocument];
    }
}

- (void)cancelRequestOfEntry:(TGOnegramDownloadEntry *)entry
{
    entry.pendingCancellations++;
    [[TGDownloadManager instance] cancelItem:[[TGMediaId alloc] initWithType:(uint8_t)entry.mediaType itemId:entry.mediaId]];
}

- (void)completeEntry:(TGOnegramDownloadEntry *)entry
{
    [_pending removeObject:entry];
    TGOnegramDownloadEntry *previous = [self entryWithKey:[entry key] inList:_recent];
    if (previous != nil)
        [_recent removeObject:previous];
    entry.paused = false;
    entry.progress = 1.0f;
    entry.date = (int32_t)[[NSDate date] timeIntervalSince1970];
    entry.recentItem = nil;
    [self updateAvailabilityOfEntry:entry];
    [_recent insertObject:entry atIndex:0];
    while (_recent.count > TGOnegramDownloadsRecentLimit)
        [_recent removeLastObject];
    [self persist];
    [self recordMusicOfEntries:@[entry]];
}

- (void)processManagerItems:(NSDictionary *)items completedIds:(NSArray *)completedIds failedIds:(NSArray *)failedIds
{
    if (_pending.count == 0 || ![self prepare])
        return;

    bool changed = false;
    for (id itemId in completedIds)
    {
        if (![itemId isKindOfClass:[TGMediaId class]])
            continue;
        NSString *mediaKey = TGOnegramDownloadMediaKey(((TGMediaId *)itemId).type, ((TGMediaId *)itemId).itemId);
        TGOnegramDownloadEntry *entry = nil;
        while ((entry = [self pendingEntryWithMediaKey:mediaKey]) != nil)
        {
            [self completeEntry:entry];
            changed = true;
        }
    }
    for (id itemId in failedIds)
    {
        if (![itemId isKindOfClass:[TGMediaId class]])
            continue;
        TGOnegramDownloadEntry *entry = [self pendingEntryWithMediaKey:TGOnegramDownloadMediaKey(((TGMediaId *)itemId).type, ((TGMediaId *)itemId).itemId)];
        if (entry == nil)
            continue;
        if (entry.pendingCancellations != 0)
        {
            entry.pendingCancellations--;
            continue;
        }
        if (entry.paused)
            continue;
        [_pending removeObject:entry];
        changed = true;
    }

    NSMutableDictionary *progressByMediaKey = [[NSMutableDictionary alloc] init];
    [items enumerateKeysAndObjectsUsingBlock:^(__unused NSString *path, TGDownloadItem *item, __unused BOOL *stop)
    {
        if (item.automatic || ![item.itemId isKindOfClass:[TGMediaId class]])
            return;
        TGMediaId *mediaId = item.itemId;
        progressByMediaKey[TGOnegramDownloadMediaKey(mediaId.type, mediaId.itemId)] = @(item.progress);
    }];

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    for (TGOnegramDownloadEntry *entry in [[NSArray alloc] initWithArray:_pending])
    {
        if (entry.paused)
            continue;
        NSNumber *progress = progressByMediaKey[[entry mediaKey]];
        if (progress != nil)
        {
            entry.requestedAt = now;
            if (ABS(entry.progress - [progress floatValue]) > FLT_EPSILON)
            {
                entry.progress = [progress floatValue];
                changed = true;
            }
        }
        else if (now - entry.requestedAt > TGOnegramDownloadsRequestTimeout)
        {
            [_pending removeObject:entry];
            changed = true;
        }
    }

    if (changed)
        [self publish];
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)arguments
{
    if (![path isEqualToString:@"downloadManagerStateChanged"])
        return;
    NSDictionary *items = [resource isKindOfClass:[NSDictionary class]] ? resource : nil;
    NSDictionary *details = [arguments isKindOfClass:[NSDictionary class]] ? arguments : nil;
    NSArray *completedIds = details[@"completedItemIds"];
    NSArray *failedIds = details[@"failedItemIds"];
    [_queue dispatch:^
    {
        [self processManagerItems:items completedIds:completedIds failedIds:failedIds];
    }];
}

#pragma mark - Actions

- (void)registerDownloadOfMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    TGMediaAttachment *media = [TGOnegramDownloads downloadableMediaInMessage:message];
    int32_t mediaType = 0;
    int64_t mediaId = 0;
    if (media == nil || peerId == 0 || message.mid == 0 || !TGOnegramDownloadMediaIdentity(media, &mediaType, &mediaId))
        return;

    int32_t messageId = message.mid;
    int64_t account = TGTelegraphInstance.clientUserId;
    [_queue dispatch:^
    {
        if (account != TGTelegraphInstance.clientUserId || ![self prepare])
            return;
        TGOnegramDownloadEntry *entry = [self pendingEntryWithMediaKey:TGOnegramDownloadMediaKey(mediaType, mediaId)];
        if (entry == nil)
        {
            entry = [[TGOnegramDownloadEntry alloc] init];
            entry.peerId = peerId;
            entry.messageId = messageId;
            entry.mediaType = mediaType;
            entry.mediaId = mediaId;
            entry.date = (int32_t)[[NSDate date] timeIntervalSince1970];
            [self describeEntry:entry message:message media:media];
            [_pending addObject:entry];
        }
        entry.paused = false;
        entry.requestedAt = CFAbsoluteTimeGetCurrent();
        [self updateAvailabilityOfEntry:entry];
        if (entry.available)
            [self completeEntry:entry];
        [self publish];
    }];
}

- (void)startItem:(TGOnegramDownloadItem *)item
{
    NSString *key = item.key;
    [_queue dispatch:^
    {
        if (![self prepare])
            return;
        TGOnegramDownloadEntry *entry = [self entryWithKey:key inList:_pending];
        if (entry == nil)
        {
            TGOnegramDownloadEntry *recentEntry = [self entryWithKey:key inList:_recent];
            if (recentEntry == nil)
                return;
            [self resolveEntry:recentEntry];
            if (recentEntry.media == nil || recentEntry.available)
            {
                [self publish];
                return;
            }
            entry = [[TGOnegramDownloadEntry alloc] init];
            entry.peerId = recentEntry.peerId;
            entry.messageId = recentEntry.messageId;
            entry.mediaType = recentEntry.mediaType;
            entry.mediaId = recentEntry.mediaId;
            entry.date = recentEntry.date;
            [self describeEntry:entry message:recentEntry.message media:recentEntry.media];
            [_pending addObject:entry];
        }
        [self requestEntry:entry];
        [self publish];
    }];
}

- (void)pauseItem:(TGOnegramDownloadItem *)item
{
    NSString *key = item.key;
    [_queue dispatch:^
    {
        TGOnegramDownloadEntry *entry = [self entryWithKey:key inList:_pending];
        if (entry == nil || entry.paused)
            return;
        entry.paused = true;
        [self cancelRequestOfEntry:entry];
        [self publish];
    }];
}

- (void)resumeItem:(TGOnegramDownloadItem *)item
{
    NSString *key = item.key;
    [_queue dispatch:^
    {
        TGOnegramDownloadEntry *entry = [self entryWithKey:key inList:_pending];
        if (entry == nil || !entry.paused)
            return;
        [self requestEntry:entry];
        [self publish];
    }];
}

- (void)cancelItem:(TGOnegramDownloadItem *)item
{
    NSString *key = item.key;
    [_queue dispatch:^
    {
        TGOnegramDownloadEntry *entry = [self entryWithKey:key inList:_pending];
        if (entry == nil)
            return;
        [_pending removeObject:entry];
        if (!entry.paused)
            [[TGDownloadManager instance] cancelItem:[[TGMediaId alloc] initWithType:(uint8_t)entry.mediaType itemId:entry.mediaId]];
        [self publish];
    }];
}

- (void)pauseAll
{
    [_queue dispatch:^
    {
        bool changed = false;
        for (TGOnegramDownloadEntry *entry in _pending)
        {
            if (entry.paused)
                continue;
            entry.paused = true;
            [self cancelRequestOfEntry:entry];
            changed = true;
        }
        if (changed)
            [self publish];
    }];
}

- (void)resumeAll
{
    [_queue dispatch:^
    {
        bool changed = false;
        for (TGOnegramDownloadEntry *entry in _pending)
        {
            if (!entry.paused)
                continue;
            [self requestEntry:entry];
            changed = true;
        }
        if (changed)
            [self publish];
    }];
}

- (void)removeItem:(TGOnegramDownloadItem *)item
{
    NSString *key = item.key;
    [_queue dispatch:^
    {
        if (![self prepare])
            return;
        TGOnegramDownloadEntry *entry = [self entryWithKey:key inList:_recent];
        if (entry == nil)
            return;
        [_recent removeObject:entry];
        _removedThrough = [[NSDate date] timeIntervalSince1970];
        [self persist];
        [self publish];
    }];
}

- (void)deleteCachedFileOfItem:(TGOnegramDownloadItem *)item
{
    NSString *key = item.key;
    [_queue dispatch:^
    {
        if (![self prepare])
            return;
        TGOnegramDownloadEntry *entry = [self entryWithKey:key inList:_recent];
        if (entry == nil || entry.filePath.length == 0)
            return;
        [_fileManager removeItemAtPath:entry.filePath error:nil];
        [self updateAvailabilityOfEntry:entry];
        [self publish];
    }];
}

- (void)clearRecent
{
    [_queue dispatch:^
    {
        if (![self prepare] || _recent.count == 0)
            return;
        [_recent removeAllObjects];
        _removedThrough = [[NSDate date] timeIntervalSince1970];
        [self persist];
        [self publish];
    }];
}

- (TGOnegramDownloadEntry *)localEntryForMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    if (message.mid == 0 || peerId == 0 || (message.cid != 0 && message.cid != peerId))
        return nil;
    TGMediaAttachment *media = [TGOnegramDownloads downloadableMediaInMessage:message];
    int32_t type = 0;
    int64_t mediaId = 0;
    if (media == nil || !TGOnegramDownloadMediaIdentity(media, &type, &mediaId))
        return nil;
    TGOnegramDownloadEntry *entry = [[TGOnegramDownloadEntry alloc] init];
    entry.peerId = peerId;
    entry.messageId = message.mid;
    entry.mediaType = type;
    entry.mediaId = mediaId;
    [self describeEntry:entry message:message media:media];
    return entry.available ? entry : nil;
}

- (void)recordCompletedMediaType:(int32_t)type mediaId:(int64_t)mediaId messageId:(int32_t)mid peerId:(int64_t)peerId
{
    if (mid == 0 || peerId == 0 || (type != TGOnegramDownloadMediaTypeVideo && type != TGOnegramDownloadMediaTypeDocument))
        return;
    int64_t account = TGTelegraphInstance.clientUserId;
    [_queue dispatch:^
    {
        if (account != TGTelegraphInstance.clientUserId || ![self prepare] || account != _userId)
            return;
        TGOnegramDownloadEntry *pending = [self pendingEntryWithMediaKey:TGOnegramDownloadMediaKey(type, mediaId)];
        if (pending != nil)
            return;
        TGOnegramDownloadEntry *existing = [self entryWithKey:TGOnegramDownloadKey(peerId, mid) inList:_recent];
        if (existing.available && existing.mediaType == type && existing.mediaId == mediaId)
            return;
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:mid peerId:peerId];
        TGOnegramDownloadEntry *entry = [self localEntryForMessage:message peerId:peerId];
        if (entry != nil && entry.mediaType == type && entry.mediaId == mediaId)
        {
            [self completeEntry:entry];
            [self publish];
        }
    }];
}

- (void)includeSavedFiles
{
    int64_t account = _userId;
    void (^include)(NSArray *, bool) = ^(NSArray *messages, __unused bool downloaded)
    {
        [_queue dispatch:^
        {
            if (account != _userId || account != TGTelegraphInstance.clientUserId)
                return;
            bool changed = false;
            for (TGMessage *message in messages)
            {
                NSString *key = TGOnegramDownloadKey(account, message.mid);
                if ([self entryWithKey:key inList:_recent] != nil || [self entryWithKey:key inList:_pending] != nil)
                    continue;
                TGOnegramDownloadEntry *entry = [self localEntryForMessage:message peerId:account];
                if (entry == nil || entry.filePath.length == 0)
                    continue;
                NSDictionary *attributes = [_fileManager attributesOfItemAtPath:entry.filePath error:NULL];
                NSTimeInterval date = [[attributes fileModificationDate] timeIntervalSince1970];
                if (date <= _removedThrough)
                    continue;
                entry.date = (int32_t)date;
                entry.progress = 1.0f;
                [_recent addObject:entry];
                changed = true;
            }
            if (changed)
            {
                [_recent sortUsingComparator:^NSComparisonResult(TGOnegramDownloadEntry *a, TGOnegramDownloadEntry *b)
                {
                    return a.date == b.date ? NSOrderedSame : (a.date > b.date ? NSOrderedAscending : NSOrderedDescending);
                }];
                while (_recent.count > TGOnegramDownloadsRecentLimit)
                    [_recent removeLastObject];
                [self persist];
                [self publish];
            }
        }];
    };
    for (NSNumber *type in @[@(TGSharedMediaCacheItemTypeFile), @(TGSharedMediaCacheItemTypeAudio), @(TGSharedMediaCacheItemTypeVideo)])
        [TGDatabaseInstance() cachedMediaForPeerId:account itemType:(TGSharedMediaCacheItemType)type.intValue limit:TGOnegramDownloadsRecentLimit important:false completion:include buildIndex:true isCancelled:nil];
}

- (void)refresh
{
    [_queue dispatch:^
    {
        bool reloaded = !_loaded || _userId != TGTelegraphInstance.clientUserId;
        if ([self prepare] && !reloaded)
        {
            for (TGOnegramDownloadEntry *entry in _recent)
                [self resolveEntry:entry];
        }
        [self publish];
        if (_userId != 0)
            [self includeSavedFiles];
    }];
}

@end
