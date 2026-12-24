#import "TGOnegramMessageHistory.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGOnegramSettings.h"
#import "TGOnegramBookmarks.h"

#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <unistd.h>

NSString *const TGOnegramMessageHistoryDidChangeNotification = @"TGOnegramMessageHistoryDidChangeNotification";
NSString *const TGOnegramMessageHistoryMessageIdKey = @"mid";
NSString *const TGOnegramMessageHistoryPeerIdKey = @"peerId";

static const NSUInteger TGOnegramMessageHistoryVersionLimit = 100;
static const NSUInteger TGOnegramMessageHistoryJournalCompactionThreshold = 4000;
static NSString *const TGOnegramMessageHistoryDamagedExtension = @"damaged";
static const NSTimeInterval TGOnegramMessageHistoryPersistDelay = 1.0;
static const NSTimeInterval TGOnegramMessageHistoryRetryDelay = 30.0;

static NSArray *TGOnegramHistoryArray(id value)
{
    return [value isKindOfClass:[NSArray class]] ? value : nil;
}

static bool TGOnegramHistoryWriteData(int fd, NSData *data)
{
    const uint8_t *cursor = data.bytes;
    size_t remaining = data.length;
    while (remaining > 0)
    {
        ssize_t written = write(fd, cursor, remaining);
        if (written < 0 && errno == EINTR)
            continue;
        if (written <= 0)
            return false;
        cursor += written;
        remaining -= (size_t)written;
    }
    return true;
}

static NSData *TGOnegramHistoryArchivedEntities(NSArray *entities)
{
    if (entities.count == 0)
        return nil;
    return [NSKeyedArchiver archivedDataWithRootObject:entities];
}

static NSArray *TGOnegramHistoryUnarchivedEntities(id data)
{
    if (![data isKindOfClass:[NSData class]] || [data length] == 0)
        return nil;
    id entities = nil;
    @try
    {
        entities = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    }
    @catch (NSException *exception)
    {
        TGLog(@"[Onegram] history entities decode failed: %@", exception.reason);
        entities = nil;
    }
    return [entities isKindOfClass:[NSArray class]] ? entities : nil;
}

@interface TGOnegramMessageEdit ()

@property (nonatomic) int32_t date;
@property (nonatomic, strong) NSString *text;
@property (nonatomic, strong) NSData *entitiesData;
@property (nonatomic, strong) NSString *mediaDescription;

@end

@implementation TGOnegramMessageEdit

- (NSArray *)entities
{
    return TGOnegramHistoryUnarchivedEntities(_entitiesData);
}

- (NSDictionary *)dictionaryValue
{
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] initWithDictionary:@{@"date": @(_date), @"text": _text ?: @""}];
    if (_entitiesData.length != 0)
        dictionary[@"entities"] = _entitiesData;
    if (_mediaDescription.length != 0)
        dictionary[@"media"] = _mediaDescription;
    return dictionary;
}

+ (instancetype)editWithDictionary:(NSDictionary *)dictionary
{
    if (![dictionary isKindOfClass:[NSDictionary class]] || ![dictionary[@"text"] isKindOfClass:[NSString class]])
        return nil;
    TGOnegramMessageEdit *edit = [[TGOnegramMessageEdit alloc] init];
    edit.date = [dictionary[@"date"] intValue];
    edit.text = dictionary[@"text"];
    edit.entitiesData = [dictionary[@"entities"] isKindOfClass:[NSData class]] ? dictionary[@"entities"] : nil;
    edit.mediaDescription = [dictionary[@"media"] isKindOfClass:[NSString class]] ? dictionary[@"media"] : nil;
    return edit;
}

@end

@interface TGOnegramDeletedMessage ()

@property (nonatomic) int64_t peerId;
@property (nonatomic) int32_t messageId;
@property (nonatomic) int32_t date;
@property (nonatomic) bool importedOnly;
@property (nonatomic) int32_t deletionDate;
@property (nonatomic) int64_t authorId;
@property (nonatomic, strong) NSString *authorName;
@property (nonatomic, strong) NSString *text;
@property (nonatomic) bool outgoing;
@property (nonatomic, strong) NSString *messageText;
@property (nonatomic, strong) NSData *entitiesData;
@property (nonatomic, strong) NSData *mediaData;

@end

@implementation TGOnegramDeletedMessage

- (NSArray *)entities
{
    return TGOnegramHistoryUnarchivedEntities(_entitiesData);
}

- (NSDictionary *)dictionaryValue
{
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] initWithDictionary:@{@"peer": @(_peerId), @"mid": @(_messageId), @"date": @(_date), @"deleted": @(_deletionDate), @"author": @(_authorId), @"authorName": _authorName ?: @"", @"text": _text ?: @"", @"out": @(_outgoing)}];
    if (_importedOnly)
        dictionary[@"importedOnly"] = @true;
    if (_messageText.length != 0)
        dictionary[@"body"] = _messageText;
    if (_entitiesData.length != 0)
        dictionary[@"entities"] = _entitiesData;
    if (_mediaData.length != 0)
        dictionary[@"media"] = _mediaData;
    return dictionary;
}

+ (instancetype)deletedMessageWithDictionary:(NSDictionary *)dictionary
{
    if (![dictionary isKindOfClass:[NSDictionary class]] || ![dictionary[@"peer"] isKindOfClass:[NSNumber class]] || ![dictionary[@"mid"] isKindOfClass:[NSNumber class]])
        return nil;
    TGOnegramDeletedMessage *message = [[TGOnegramDeletedMessage alloc] init];
    message.peerId = [dictionary[@"peer"] longLongValue];
    message.messageId = [dictionary[@"mid"] intValue];
    message.date = [dictionary[@"date"] intValue];
    message.importedOnly = [dictionary[@"importedOnly"] boolValue];
    message.deletionDate = [dictionary[@"deleted"] intValue];
    message.authorId = [dictionary[@"author"] longLongValue];
    message.authorName = [dictionary[@"authorName"] isKindOfClass:[NSString class]] ? dictionary[@"authorName"] : @"";
    message.text = [dictionary[@"text"] isKindOfClass:[NSString class]] ? dictionary[@"text"] : @"";
    message.outgoing = [dictionary[@"out"] boolValue];
    message.messageText = [dictionary[@"body"] isKindOfClass:[NSString class]] ? dictionary[@"body"] : nil;
    message.entitiesData = [dictionary[@"entities"] isKindOfClass:[NSData class]] ? dictionary[@"entities"] : nil;
    message.mediaData = [dictionary[@"media"] isKindOfClass:[NSData class]] ? dictionary[@"media"] : nil;
    return message;
}

@end

@implementation TGOnegramMessageHistory

static NSMutableArray *TGOnegramHistoryDeletedKeys = nil;
static NSMutableSet *TGOnegramHistoryDeletedSet = nil;
static NSMutableArray *TGOnegramHistoryEditedKeys = nil;
static NSMutableDictionary *TGOnegramHistoryEdits = nil;
static NSMutableDictionary *TGOnegramHistorySnapshots = nil;
static int64_t TGOnegramHistoryUserId = 0;
static bool TGOnegramHistoryPersistScheduled = false;
static NSMutableArray *TGOnegramHistoryPendingRecords = nil;
static bool TGOnegramHistoryCompactionRequired = false;
static NSUInteger TGOnegramHistoryJournalRecordCount = 0;
static bool TGOnegramHistoryStorageUnreadable = false;
static NSMutableDictionary *TGOnegramHistoryUnsavedStates = nil;

+ (id)lock
{
    static NSObject *lock = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        lock = [[NSObject alloc] init];
    });
    return lock;
}

+ (NSString *)keyForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    return [[NSString alloc] initWithFormat:@"%lld:%d", (long long)peerId, (int)messageId];
}

+ (NSString *)storagePathForUserId:(int64_t)userId
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-history-%lld.plist", (long long)userId]];
}

+ (NSString *)journalPathForUserId:(int64_t)userId
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-history-%lld.journal", (long long)userId]];
}

+ (dispatch_queue_t)storageQueue
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.history", NULL);
    });
    return queue;
}

+ (dispatch_semaphore_t)fileAccess
{
    static dispatch_semaphore_t semaphore = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        semaphore = dispatch_semaphore_create(1);
    });
    return semaphore;
}

+ (NSUInteger)deletedLimit
{
    switch ([TGOnegramSettings integerForKey:TGOnegramSettingHistoryLimit])
    {
        case 0:
            return 10000;
        case 2:
            return 200000;
        case 3:
            return NSUIntegerMax;
        default:
            return 50000;
    }
}

+ (NSUInteger)editedLimit
{
    return [self deletedLimit];
}

+ (void)addSnapshotLocked:(TGOnegramDeletedMessage *)snapshot
{
    NSString *key = [self keyForMessageId:snapshot.messageId peerId:snapshot.peerId];
    if (![TGOnegramHistoryDeletedSet containsObject:key])
    {
        [TGOnegramHistoryDeletedKeys addObject:key];
        [TGOnegramHistoryDeletedSet addObject:key];
    }
    TGOnegramHistorySnapshots[key] = snapshot;
}

+ (void)removeDeletedKeyLocked:(NSString *)key
{
    if (![TGOnegramHistoryDeletedSet containsObject:key])
        return;
    [TGOnegramHistoryDeletedSet removeObject:key];
    [TGOnegramHistoryDeletedKeys removeObject:key];
    [TGOnegramHistorySnapshots removeObjectForKey:key];
}

+ (void)addEditLocked:(TGOnegramMessageEdit *)edit key:(NSString *)key
{
    NSMutableArray *edits = TGOnegramHistoryEdits[key];
    if (edits == nil)
    {
        edits = [[NSMutableArray alloc] init];
        TGOnegramHistoryEdits[key] = edits;
        [TGOnegramHistoryEditedKeys addObject:key];
    }
    [edits addObject:edit];
    while (edits.count > TGOnegramMessageHistoryVersionLimit)
        [edits removeObjectAtIndex:0];
}

+ (bool)containsEditLocked:(TGOnegramMessageEdit *)edit key:(NSString *)key
{
    NSDictionary *dictionary = [edit dictionaryValue];
    for (TGOnegramMessageEdit *existing in TGOnegramHistoryEdits[key])
    {
        if ([[existing dictionaryValue] isEqualToDictionary:dictionary])
            return true;
    }
    return false;
}

+ (void)removeEditKeyLocked:(NSString *)key
{
    if (TGOnegramHistoryEdits[key] == nil)
        return;
    [TGOnegramHistoryEdits removeObjectForKey:key];
    [TGOnegramHistoryEditedKeys removeObject:key];
}

+ (void)applyRecordLocked:(NSDictionary *)record
{
    if (![record isKindOfClass:[NSDictionary class]])
        return;
    NSString *type = record[@"t"];
    if ([type isEqualToString:@"d"])
    {
        TGOnegramDeletedMessage *snapshot = [TGOnegramDeletedMessage deletedMessageWithDictionary:record[@"s"]];
        if (snapshot != nil)
            [self addSnapshotLocked:snapshot];
    }
    else if ([type isEqualToString:@"f"] && [record[@"k"] isKindOfClass:[NSString class]])
        [self removeDeletedKeyLocked:record[@"k"]];
    else if ([type isEqualToString:@"e"] && [record[@"k"] isKindOfClass:[NSString class]])
    {
        TGOnegramMessageEdit *edit = [TGOnegramMessageEdit editWithDictionary:record[@"v"]];
        if (edit != nil && ![self containsEditLocked:edit key:record[@"k"]])
            [self addEditLocked:edit key:record[@"k"]];
    }
    else if ([type isEqualToString:@"x"] && [record[@"k"] isKindOfClass:[NSString class]])
        [self removeEditKeyLocked:record[@"k"]];
}

+ (void)replayJournalAtPath:(NSString *)path
{
    NSData *data = [[NSData alloc] initWithContentsOfFile:path];
    if (data == nil && [[NSFileManager defaultManager] fileExistsAtPath:path])
    {
        TGLog(@"[Onegram] history journal read failed, compaction is suspended");
        TGOnegramHistoryStorageUnreadable = true;
        return;
    }
    NSUInteger offset = 0;
    NSUInteger count = 0;
    while (data.length - offset >= sizeof(uint32_t))
    {
        uint32_t length = 0;
        [data getBytes:&length range:NSMakeRange(offset, sizeof(length))];
        length = CFSwapInt32LittleToHost(length);
        if (length == 0 || length > data.length - offset - sizeof(length))
            break;
        NSData *chunk = [data subdataWithRange:NSMakeRange(offset + sizeof(length), length)];
        offset += sizeof(length) + length;
        count++;
        NSString *errorString = nil;
        id record = [NSPropertyListSerialization propertyListFromData:chunk mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:&errorString];
        if (record == nil)
        {
            TGLog(@"[Onegram] history journal record decode failed: %@", errorString);
            TGOnegramHistoryCompactionRequired = true;
            continue;
        }
        [self applyRecordLocked:record];
    }
    TGOnegramHistoryJournalRecordCount = count;
    if (offset != data.length)
        TGOnegramHistoryCompactionRequired = true;
}

+ (NSDictionary *)readStoredStateAtPath:(NSString *)path
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSData *data = [[NSData alloc] initWithContentsOfFile:path];
    if (data == nil)
    {
        if ([fileManager fileExistsAtPath:path])
        {
            TGLog(@"[Onegram] history read failed, compaction is suspended");
            TGOnegramHistoryStorageUnreadable = true;
        }
        return nil;
    }
    NSString *errorString = nil;
    id state = [NSPropertyListSerialization propertyListFromData:data mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:&errorString];
    if ([state isKindOfClass:[NSDictionary class]])
        return state;

    TGLog(@"[Onegram] history decode failed: %@", errorString);
    NSString *damagedPath = [path stringByAppendingPathExtension:TGOnegramMessageHistoryDamagedExtension];
    NSError *error = nil;
    [fileManager removeItemAtPath:damagedPath error:NULL];
    if (![fileManager moveItemAtPath:path toPath:damagedPath error:&error])
    {
        TGLog(@"[Onegram] damaged history move failed: %@", error);
        TGOnegramHistoryStorageUnreadable = true;
    }
    return nil;
}

+ (void)applyStoredStateLocked:(NSDictionary *)stored
{
    for (id key in TGOnegramHistoryArray(stored[@"deleted"]))
    {
        if ([key isKindOfClass:[NSString class]] && ![TGOnegramHistoryDeletedSet containsObject:key])
        {
            [TGOnegramHistoryDeletedKeys addObject:key];
            [TGOnegramHistoryDeletedSet addObject:key];
        }
    }
    for (id entry in TGOnegramHistoryArray(stored[@"snapshots"]))
    {
        TGOnegramDeletedMessage *snapshot = [TGOnegramDeletedMessage deletedMessageWithDictionary:entry];
        NSString *key = snapshot == nil ? nil : [self keyForMessageId:snapshot.messageId peerId:snapshot.peerId];
        if (key != nil && [TGOnegramHistoryDeletedSet containsObject:key])
            TGOnegramHistorySnapshots[key] = snapshot;
    }
    [self addStoredEditsLocked:stored[@"edits"]];
}

+ (NSInteger)addStoredEditsLocked:(id)storedEdits
{
    NSInteger added = 0;
    for (id entry in TGOnegramHistoryArray(storedEdits))
    {
        if (![entry isKindOfClass:[NSDictionary class]])
            continue;
        NSString *key = entry[@"key"];
        if (![key isKindOfClass:[NSString class]] || TGOnegramHistoryEdits[key] != nil)
            continue;
        for (id version in TGOnegramHistoryArray(entry[@"versions"]))
        {
            TGOnegramMessageEdit *edit = [TGOnegramMessageEdit editWithDictionary:version];
            if (edit != nil)
                [self addEditLocked:edit key:key];
        }
        if (TGOnegramHistoryEdits[key] != nil)
            added++;
    }
    return added;
}

+ (void)flushBeforeAccountChangeLocked
{
    if (!TGOnegramHistoryCompactionRequired && TGOnegramHistoryPendingRecords.count == 0)
        return;
    int64_t userId = TGOnegramHistoryUserId;
    NSDictionary *state = TGOnegramHistoryCompactionRequired && !TGOnegramHistoryStorageUnreadable ? [self serializedStateLocked] : nil;
    dispatch_semaphore_wait([self fileAccess], DISPATCH_TIME_FOREVER);
    bool compacted = state != nil && [self writeState:state userId:userId];
    bool saved = compacted || (state == nil && [self appendRecords:TGOnegramHistoryPendingRecords userId:userId]);
    dispatch_semaphore_signal([self fileAccess]);
    if (saved)
        return;
    if (TGOnegramHistoryStorageUnreadable)
    {
        TGLog(@"[Onegram] history changes of the previous account were not saved");
        return;
    }
    if (TGOnegramHistoryUnsavedStates == nil)
        TGOnegramHistoryUnsavedStates = [[NSMutableDictionary alloc] init];
    TGOnegramHistoryUnsavedStates[@(userId)] = state ?: [self serializedStateLocked];
}

+ (void)loadIfNeeded
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGOnegramHistoryDeletedKeys != nil && TGOnegramHistoryUserId == userId)
        return;

    if (TGOnegramHistoryDeletedKeys != nil)
        [self flushBeforeAccountChangeLocked];
    TGOnegramHistoryUserId = userId;
    TGOnegramHistoryDeletedKeys = [[NSMutableArray alloc] init];
    TGOnegramHistoryDeletedSet = [[NSMutableSet alloc] init];
    TGOnegramHistoryEditedKeys = [[NSMutableArray alloc] init];
    TGOnegramHistoryEdits = [[NSMutableDictionary alloc] init];
    TGOnegramHistorySnapshots = [[NSMutableDictionary alloc] init];
    TGOnegramHistoryPendingRecords = [[NSMutableArray alloc] init];
    TGOnegramHistoryJournalRecordCount = 0;
    TGOnegramHistoryStorageUnreadable = false;
    TGOnegramHistoryCompactionRequired = false;

    NSDictionary *unsavedState = TGOnegramHistoryUnsavedStates[@(userId)];
    if (unsavedState != nil)
    {
        [TGOnegramHistoryUnsavedStates removeObjectForKey:@(userId)];
        [self applyStoredStateLocked:unsavedState];
        [self requireCompactionLocked];
        return;
    }
    dispatch_semaphore_wait([self fileAccess], DISPATCH_TIME_FOREVER);
    [self applyStoredStateLocked:[self readStoredStateAtPath:[self storagePathForUserId:userId]]];
    [self replayJournalAtPath:[self journalPathForUserId:userId]];
    dispatch_semaphore_signal([self fileAccess]);
}

+ (void)preload
{
    dispatch_async([self storageQueue], ^
    {
        if (TGTelegraphInstance.clientUserId == 0)
            return;
        @synchronized ([self lock])
        {
            [self loadIfNeeded];
        }
    });
}

+ (NSDictionary *)serializedStateLocked
{
    NSMutableArray *edits = [[NSMutableArray alloc] init];
    for (NSString *key in TGOnegramHistoryEditedKeys)
    {
        NSMutableArray *versions = [[NSMutableArray alloc] init];
        for (TGOnegramMessageEdit *edit in TGOnegramHistoryEdits[key])
            [versions addObject:[edit dictionaryValue]];
        [edits addObject:@{@"key": key, @"versions": versions}];
    }
    NSMutableArray *snapshots = [[NSMutableArray alloc] init];
    for (NSString *key in TGOnegramHistoryDeletedKeys)
    {
        TGOnegramDeletedMessage *snapshot = TGOnegramHistorySnapshots[key];
        if (snapshot != nil)
            [snapshots addObject:[snapshot dictionaryValue]];
    }
    return @{@"deleted": [[NSArray alloc] initWithArray:TGOnegramHistoryDeletedKeys], @"edits": edits, @"snapshots": snapshots};
}

+ (void)appendRecordLocked:(NSDictionary *)record
{
    [TGOnegramHistoryPendingRecords addObject:record];
    [self schedulePersist];
}

+ (void)requireCompactionLocked
{
    TGOnegramHistoryCompactionRequired = true;
    TGOnegramHistoryPendingRecords = TGOnegramHistoryStorageUnreadable ? [[NSMutableArray alloc] initWithArray:TGOnegramHistoryPendingRecords] : [[NSMutableArray alloc] init];
    [self schedulePersist];
}

+ (bool)writeState:(NSDictionary *)state userId:(int64_t)userId
{
    NSString *errorString = nil;
    NSData *data = [NSPropertyListSerialization dataFromPropertyList:state format:NSPropertyListBinaryFormat_v1_0 errorDescription:&errorString];
    if (data == nil)
    {
        TGLog(@"[Onegram] history encode failed: %@", errorString);
        return false;
    }
    NSError *error = nil;
    if (![data writeToFile:[self storagePathForUserId:userId] options:NSAtomicWrite error:&error])
    {
        TGLog(@"[Onegram] history write failed: %@", error);
        return false;
    }
    NSString *journalPath = [self journalPathForUserId:userId];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    if ([fileManager fileExistsAtPath:journalPath] && ![fileManager removeItemAtPath:journalPath error:&error])
        TGLog(@"[Onegram] history journal removal failed: %@", error);
    return true;
}

+ (bool)appendRecords:(NSArray *)records userId:(int64_t)userId
{
    NSMutableData *buffer = [[NSMutableData alloc] init];
    for (NSDictionary *record in records)
    {
        NSString *errorString = nil;
        NSData *data = [NSPropertyListSerialization dataFromPropertyList:record format:NSPropertyListBinaryFormat_v1_0 errorDescription:&errorString];
        if (data == nil)
        {
            TGLog(@"[Onegram] history record encode failed: %@", errorString);
            continue;
        }
        uint32_t length = CFSwapInt32HostToLittle((uint32_t)data.length);
        [buffer appendBytes:&length length:sizeof(length)];
        [buffer appendData:data];
    }
    if (buffer.length == 0)
        return true;
    int fd = open([[self journalPathForUserId:userId] fileSystemRepresentation], O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0)
    {
        TGLog(@"[Onegram] history journal open failed: %s", strerror(errno));
        return false;
    }
    off_t previousLength = lseek(fd, 0, SEEK_END);
    bool written = previousLength >= 0 && TGOnegramHistoryWriteData(fd, buffer);
    if (!written)
    {
        TGLog(@"[Onegram] history journal write failed: %s", strerror(errno));
        if (previousLength >= 0 && ftruncate(fd, previousLength) != 0)
            TGLog(@"[Onegram] history journal rollback failed: %s", strerror(errno));
    }
    close(fd);
    return written;
}

+ (void)schedulePersist
{
    [self schedulePersistAfterDelay:TGOnegramMessageHistoryPersistDelay];
}

+ (void)schedulePersistAfterDelay:(NSTimeInterval)delay
{
    if (TGOnegramHistoryPersistScheduled)
        return;
    TGOnegramHistoryPersistScheduled = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), [self storageQueue], ^
    {
        [self persistPendingChanges];
    });
}

+ (void)persistPendingChanges
{
    int64_t userId = 0;
    NSDictionary *state = nil;
    NSArray *records = nil;
    NSMutableArray *pendingRecords = nil;
    @synchronized ([self lock])
    {
        TGOnegramHistoryPersistScheduled = false;
        userId = TGOnegramHistoryUserId;
        pendingRecords = TGOnegramHistoryPendingRecords;
        records = [[NSArray alloc] initWithArray:pendingRecords];
        bool journalIsLong = TGOnegramHistoryJournalRecordCount + records.count > TGOnegramMessageHistoryJournalCompactionThreshold;
        if (!TGOnegramHistoryStorageUnreadable && (TGOnegramHistoryCompactionRequired || journalIsLong))
            state = [self serializedStateLocked];
        dispatch_semaphore_wait([self fileAccess], DISPATCH_TIME_FOREVER);
    }
    bool compacted = state != nil && [self writeState:state userId:userId];
    bool saved = compacted || [self appendRecords:records userId:userId];
    dispatch_semaphore_signal([self fileAccess]);

    @synchronized ([self lock])
    {
        if (pendingRecords != TGOnegramHistoryPendingRecords)
            return;
        if (saved)
            [pendingRecords removeObjectsInRange:NSMakeRange(0, records.count)];
        if (compacted)
        {
            TGOnegramHistoryCompactionRequired = false;
            TGOnegramHistoryJournalRecordCount = 0;
        }
        else if (saved)
            TGOnegramHistoryJournalRecordCount += records.count;
        if (!saved || (state != nil && !compacted))
            [self schedulePersistAfterDelay:TGOnegramMessageHistoryRetryDelay];
    }
}

+ (void)notifyMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramMessageHistoryDidChangeNotification object:nil userInfo:@{TGOnegramMessageHistoryMessageIdKey: @(messageId), TGOnegramMessageHistoryPeerIdKey: @(peerId)}];
    });
}

+ (bool)isDeletedMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        if (TGOnegramHistoryDeletedSet.count == 0)
            return false;
        return [TGOnegramHistoryDeletedSet containsObject:[self keyForMessageId:messageId peerId:peerId]];
    }
}

+ (bool)hasDeletedMessages
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        return TGOnegramHistoryDeletedSet.count != 0;
    }
}

+ (bool)keepsDeletedMessagesForPeerId:(int64_t)peerId
{
    if (TGPeerIdIsSecretChat(peerId))
        return false;
    if (TGPeerIdIsChannel(peerId))
        return [TGOnegramSettings boolForKey:[TGDatabaseInstance() loadConversationWithId:peerId].isChannelGroup ? TGOnegramSettingHistoryDeletedGroups : TGOnegramSettingHistoryDeletedChannels];
    if (peerId < 0)
        return [TGOnegramSettings boolForKey:TGOnegramSettingHistoryDeletedGroups];
    TGUser *user = [TGDatabaseInstance() loadUser:peerId];
    bool bot = user != nil && user.kind != TGUserKindGeneric;
    return [TGOnegramSettings boolForKey:bot ? TGOnegramSettingHistoryDeletedBots : TGOnegramSettingHistoryDeletedPrivate];
}

+ (bool)keepDeletedMessage:(TGMessage *)message
{
    if (message == nil || message.mid <= 0 || message.mid >= TGMessageLocalMidBaseline || message.actionInfo != nil || message.messageLifetime != 0)
        return false;
    if (message.outgoing && ![TGOnegramSettings boolForKey:TGOnegramSettingHistoryDeletedOutgoing])
        return false;
    if (![TGOnegramSettings boolForKey:TGOnegramSettingHistorySaveDeleted] || ![self keepsDeletedMessagesForPeerId:message.cid])
        return false;

    NSString *key = [self keyForMessageId:message.mid peerId:message.cid];
    TGOnegramDeletedMessage *snapshot = [self snapshotOfMessage:message];
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        TGOnegramDeletedMessage *existing = TGOnegramHistorySnapshots[key];
        if (existing == nil || existing.importedOnly)
        {
            [self addSnapshotLocked:snapshot];
            [self appendRecordLocked:@{@"t": @"d", @"s": [snapshot dictionaryValue]}];
            NSUInteger limit = [self deletedLimit];
            while (TGOnegramHistoryDeletedKeys.count > limit)
            {
                NSString *oldestKey = TGOnegramHistoryDeletedKeys[0];
                [self removeDeletedKeyLocked:oldestKey];
                [self appendRecordLocked:@{@"t": @"f", @"k": oldestKey}];
            }
        }
    }
    [self notifyMessageId:message.mid peerId:message.cid];
    return true;
}

+ (TGOnegramDeletedMessage *)snapshotOfMessage:(TGMessage *)message
{
    TGOnegramDeletedMessage *snapshot = [[TGOnegramDeletedMessage alloc] init];
    snapshot.peerId = message.cid;
    snapshot.messageId = message.mid;
    snapshot.date = (int32_t)message.date;
    snapshot.deletionDate = (int32_t)[[NSDate date] timeIntervalSince1970];
    snapshot.authorId = message.fromUid;
    snapshot.outgoing = message.outgoing;
    if (message.fromUid > 0)
        snapshot.authorName = [[TGDatabaseInstance() loadUser:message.fromUid] displayName] ?: @"";
    else if (message.fromUid != 0)
        snapshot.authorName = [TGDatabaseInstance() loadConversationWithId:message.fromUid].chatTitle ?: @"";
    snapshot.text = [TGOnegramBookmarks previewTextForMessage:message] ?: @"";
    snapshot.messageText = [self textOfMessage:message];
    snapshot.entitiesData = TGOnegramHistoryArchivedEntities(message.entities);
    NSMutableArray *media = [[NSMutableArray alloc] init];
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if (![attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
            [media addObject:attachment];
    }
    if (media.count != 0)
        snapshot.mediaData = [TGMessage serializeMediaAttachments:true attachments:media];
    return snapshot;
}

+ (void)forgetDeletedMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    NSString *key = [self keyForMessageId:messageId peerId:peerId];
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        if (![TGOnegramHistoryDeletedSet containsObject:key])
            return;
        [self removeDeletedKeyLocked:key];
        [self appendRecordLocked:@{@"t": @"f", @"k": key}];
    }
    [self notifyMessageId:messageId peerId:peerId];
}

+ (NSArray *)deletedMessages
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        NSMutableArray *messages = [[NSMutableArray alloc] init];
        for (NSString *key in [TGOnegramHistoryDeletedKeys reverseObjectEnumerator])
        {
            TGOnegramDeletedMessage *snapshot = TGOnegramHistorySnapshots[key];
            if (snapshot != nil)
                [messages addObject:snapshot];
        }
        return messages;
    }
}

+ (NSArray *)deletedMessagesForPeerId:(int64_t)peerId
{
    NSMutableArray *messages = [[NSMutableArray alloc] init];
    for (TGOnegramDeletedMessage *message in [self deletedMessages])
    {
        if (message.peerId == peerId)
            [messages addObject:message];
    }
    return messages;
}

+ (void)clearHistoryForPeer:(NSNumber *)peer
{
    NSMutableDictionary *removals = [[NSMutableDictionary alloc] init];
    NSMutableSet *changedKeys = [[NSMutableSet alloc] init];
    NSString *prefix = peer == nil ? nil : [peer.stringValue stringByAppendingString:@":"];
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        for (NSString *key in TGOnegramHistoryDeletedKeys)
        {
            if (prefix != nil && ![key hasPrefix:prefix])
                continue;
            [changedKeys addObject:key];
            TGOnegramDeletedMessage *snapshot = TGOnegramHistorySnapshots[key];
            if (snapshot.importedOnly)
                continue;
            NSArray *keyFields = [key componentsSeparatedByString:@":"];
            if (keyFields.count != 2)
                continue;
            int64_t peerId = [keyFields[0] longLongValue];
            int32_t mid = [keyFields[1] intValue];
            if (peerId == 0 || mid <= 0 || mid >= TGMessageLocalMidBaseline || ![key isEqualToString:[self keyForMessageId:mid peerId:peerId]])
                continue;
            NSMutableArray *ids = removals[@(peerId)];
            if (ids == nil)
                removals[@(peerId)] = ids = [[NSMutableArray alloc] init];
            [ids addObject:@(mid)];
        }
        if (peer == nil)
        {
            [changedKeys addObjectsFromArray:TGOnegramHistoryEditedKeys];
            [TGOnegramHistoryDeletedKeys removeAllObjects];
            [TGOnegramHistoryDeletedSet removeAllObjects];
            [TGOnegramHistoryEditedKeys removeAllObjects];
            [TGOnegramHistoryEdits removeAllObjects];
            [TGOnegramHistorySnapshots removeAllObjects];
            TGOnegramHistoryStorageUnreadable = false;
            [[NSFileManager defaultManager] removeItemAtPath:[[self storagePathForUserId:TGOnegramHistoryUserId] stringByAppendingPathExtension:TGOnegramMessageHistoryDamagedExtension] error:NULL];
        }
        else
        {
            [TGOnegramHistoryDeletedKeys removeObjectsInArray:changedKeys.allObjects];
            [TGOnegramHistoryDeletedSet minusSet:changedKeys];
            [TGOnegramHistorySnapshots removeObjectsForKeys:changedKeys.allObjects];
        }
        [self requireCompactionLocked];
    }
    if (removals.count != 0)
        [TGDatabaseInstance() transactionRemoveMessages:removals updateConversationDatas:nil];
    TGDispatchOnMainThread(^
    {
        NSDictionary *info = @{TGOnegramMessageHistoryPeerIdKey: peer ?: @0, @"clearedKeys": changedKeys};
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramMessageHistoryDidChangeNotification object:nil userInfo:info];
    });
}

+ (void)removeDeletedMessagesForPeerId:(int64_t)peerId
{
    [self clearHistoryForPeer:@(peerId)];
}

+ (NSString *)exportedTextForPeerId:(int64_t)peerId
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    [formatter setDateStyle:NSDateFormatterShortStyle];
    [formatter setTimeStyle:NSDateFormatterShortStyle];
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (TGOnegramDeletedMessage *message in [[self deletedMessagesForPeerId:peerId] reverseObjectEnumerator])
    {
        NSString *date = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:message.date]];
        [lines addObject:[[NSString alloc] initWithFormat:@"[%@] %@: %@", date, message.authorName.length != 0 ? message.authorName : @"?", message.text]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

+ (NSArray *)messageIdsByKeepingDeleted:(NSArray *)messageIds peerId:(int64_t)peerId
{
    return [self messageIdsByKeepingDeleted:messageIds peerId:peerId receivedMessages:nil];
}

+ (TGMessage *)messageWithId:(int32_t)messageId peerId:(int64_t)peerId receivedMessages:(NSArray *)receivedMessages
{
    for (TGMessage *message in [receivedMessages reverseObjectEnumerator])
    {
        if ([message isKindOfClass:[TGMessage class]] && message.mid == messageId && (peerId == 0 || message.cid == peerId))
            return message;
    }
    return [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
}

+ (bool)keepDeletedMessageId:(int32_t)messageId peerId:(int64_t)peerId receivedMessages:(NSArray *)receivedMessages
{
    return [self keepDeletedMessage:[self messageWithId:messageId peerId:peerId receivedMessages:receivedMessages]];
}

+ (NSArray *)messageIdsByKeepingDeleted:(NSArray *)messageIds peerId:(int64_t)peerId receivedMessages:(NSArray *)receivedMessages
{
    if (messageIds.count == 0 || ![TGOnegramSettings boolForKey:TGOnegramSettingHistorySaveDeleted] || ![self keepsDeletedMessagesForPeerId:peerId])
        return messageIds;

    NSMutableArray *removedIds = [[NSMutableArray alloc] init];
    for (NSNumber *messageId in messageIds)
    {
        if (![self keepDeletedMessageId:[messageId intValue] peerId:peerId receivedMessages:receivedMessages])
            [removedIds addObject:messageId];
    }
    return removedIds;
}

+ (NSString *)textOfMessage:(TGMessage *)message
{
    return message.caption.length != 0 ? message.caption : (message.text ?: @"");
}

+ (NSData *)mediaSignatureOfMessage:(TGMessage *)message
{
    NSMutableArray *media = [[NSMutableArray alloc] init];
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]] || [attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]] || [attachment isKindOfClass:[TGWebPageMediaAttachment class]])
            continue;
        [media addObject:attachment];
    }
    if (media.count == 0)
        return nil;
    NSData *data = [TGMessage serializeMediaAttachments:false attachments:media];
    return data.length == 0 ? nil : data;
}

+ (bool)entities:(NSArray *)first equalTo:(NSArray *)second
{
    if (first.count == 0 && second.count == 0)
        return true;
    NSData *firstData = TGOnegramHistoryArchivedEntities(first);
    NSData *secondData = TGOnegramHistoryArchivedEntities(second);
    return firstData != nil && secondData != nil && [firstData isEqualToData:secondData];
}

+ (void)recordEditOfMessage:(TGMessage *)message
{
    if (message == nil || message.mid <= 0 || message.cid == 0 || TGPeerIdIsSecretChat(message.cid) || message.messageLifetime != 0 || ![TGOnegramSettings boolForKey:TGOnegramSettingHistorySaveEdits])
        return;

    TGMessage *previous = [TGDatabaseInstance() loadMessageWithMid:message.mid peerId:message.cid];
    if (previous == nil || previous.messageLifetime != 0)
        return;
    NSString *previousText = [self textOfMessage:previous];
    NSData *previousMedia = [self mediaSignatureOfMessage:previous];
    NSData *currentMedia = [self mediaSignatureOfMessage:message];
    bool textChanged = ![previousText isEqualToString:[self textOfMessage:message]];
    bool entitiesChanged = ![self entities:previous.entities equalTo:message.entities];
    bool mediaChanged = previousMedia != nil && (currentMedia == nil || ![previousMedia isEqualToData:currentMedia]);
    if (!textChanged && !entitiesChanged && !mediaChanged)
        return;
    if (previousText.length == 0 && !mediaChanged)
        return;

    TGOnegramMessageEdit *edit = [[TGOnegramMessageEdit alloc] init];
    edit.date = (int32_t)(previous.editDate > 0 ? previous.editDate : previous.date);
    edit.text = previousText;
    edit.entitiesData = TGOnegramHistoryArchivedEntities(previous.entities);
    if (mediaChanged)
        edit.mediaDescription = [TGOnegramBookmarks previewTextForMessage:[self messageWithMediaOnly:previous]];

    NSString *key = [self keyForMessageId:message.mid peerId:message.cid];
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        TGOnegramMessageEdit *last = [TGOnegramHistoryEdits[key] lastObject];
        if (last != nil && [last.text isEqualToString:edit.text] && (last.entitiesData == edit.entitiesData || [last.entitiesData isEqualToData:edit.entitiesData]) && !mediaChanged)
            return;
        [self addEditLocked:edit key:key];
        [self appendRecordLocked:@{@"t": @"e", @"k": key, @"v": [edit dictionaryValue]}];
        NSUInteger limit = [self editedLimit];
        while (TGOnegramHistoryEditedKeys.count > limit)
        {
            NSString *oldestKey = TGOnegramHistoryEditedKeys[0];
            [self removeEditKeyLocked:oldestKey];
            [self appendRecordLocked:@{@"t": @"x", @"k": oldestKey}];
        }
    }
}

+ (TGMessage *)messageWithMediaOnly:(TGMessage *)message
{
    TGMessage *copy = [message copy];
    copy.text = @"";
    return copy;
}

+ (NSArray *)editsForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        NSArray *edits = TGOnegramHistoryEdits[[self keyForMessageId:messageId peerId:peerId]];
        return edits == nil ? @[] : [[NSArray alloc] initWithArray:edits];
    }
}

+ (NSUInteger)savedDeletedCount
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        return TGOnegramHistoryDeletedKeys.count;
    }
}

+ (NSUInteger)savedEditsCount
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        return TGOnegramHistoryEditedKeys.count;
    }
}

+ (void)clear
{
    [self clearHistoryForPeer:nil];
}

+ (NSString *)deletedMarkText
{
    NSString *custom = [[TGOnegramSettings stringForKey:TGOnegramSettingHistoryDeletedMarkText] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return custom.length != 0 ? custom : TGLocalized(@"OnegramHistory.DeletedMark");
}

+ (NSString *)backupPath
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"onegram-history-backup.plist"];
}

+ (bool)exportBackup:(NSError **)error
{
    NSDictionary *state = nil;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        state = [self serializedStateLocked];
    }
    NSString *errorString = nil;
    NSData *data = [NSPropertyListSerialization dataFromPropertyList:@{@"version": @1, @"history": state} format:NSPropertyListBinaryFormat_v1_0 errorDescription:&errorString];
    if (data == nil)
    {
        if (error != NULL)
            *error = [NSError errorWithDomain:@"Onegram.History" code:1 userInfo:@{NSLocalizedDescriptionKey: errorString ?: @"encode"}];
        return false;
    }
    return [data writeToFile:[self backupPath] options:NSAtomicWrite error:error];
}

+ (NSInteger)importBackup
{
    NSData *data = [[NSData alloc] initWithContentsOfFile:[self backupPath]];
    if (data == nil)
        return -1;
    NSString *errorString = nil;
    NSDictionary *root = [NSPropertyListSerialization propertyListFromData:data mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:&errorString];
    NSDictionary *state = [root isKindOfClass:[NSDictionary class]] ? root[@"history"] : nil;
    if (![state isKindOfClass:[NSDictionary class]])
    {
        TGLog(@"[Onegram] history backup decode failed: %@", errorString);
        return -1;
    }
    NSInteger added = 0;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        for (id entry in TGOnegramHistoryArray(state[@"snapshots"]))
        {
            TGOnegramDeletedMessage *snapshot = [TGOnegramDeletedMessage deletedMessageWithDictionary:entry];
            if (snapshot == nil || [TGOnegramHistoryDeletedSet containsObject:[self keyForMessageId:snapshot.messageId peerId:snapshot.peerId]])
                continue;
            snapshot.importedOnly = true;
            [self addSnapshotLocked:snapshot];
            added++;
        }
        added += [self addStoredEditsLocked:state[@"edits"]];
        if (added != 0)
            [self requireCompactionLocked];
    }
    if (added != 0)
    {
        TGDispatchOnMainThread(^
        {
            [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramMessageHistoryDidChangeNotification object:nil userInfo:nil];
        });
    }
    return added;
}

+ (TGOnegramDeletedMessage *)deletedMessageWithId:(int32_t)messageId peerId:(int64_t)peerId
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        return TGOnegramHistorySnapshots[[self keyForMessageId:messageId peerId:peerId]];
    }
}

+ (NSString *)quoteTextForDeletedMessage:(TGOnegramDeletedMessage *)message
{
    NSString *body = message.messageText.length != 0 ? message.messageText : message.text;
    NSArray *lines = [body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray *quoted = [[NSMutableArray alloc] init];
    for (NSString *line in lines)
        [quoted addObject:[@"> " stringByAppendingString:line]];
    NSString *author = message.authorName.length != 0 ? message.authorName : @"?";
    return [[NSString alloc] initWithFormat:@"%@:\n%@\n", author, [quoted componentsJoinedByString:@"\n"]];
}

+ (NSString *)markdownForText:(NSString *)text entities:(NSArray *)entities
{
    if (text.length == 0 || entities.count == 0)
        return text ?: @"";
    NSMutableArray *insertions = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
    {
        NSRange range = entity.range;
        if (range.length == 0 || range.location + range.length > text.length)
            continue;
        NSString *open = nil;
        NSString *close = nil;
        if ([entity isKindOfClass:[TGMessageEntityBold class]])
            open = close = @"**";
        else if ([entity isKindOfClass:[TGMessageEntityItalic class]])
            open = close = @"__";
        else if ([entity isKindOfClass:[TGMessageEntityStrikethrough class]])
            open = close = @"~~";
        else if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
            open = close = @"||";
        else if ([entity isKindOfClass:[TGMessageEntityCode class]])
            open = close = @"`";
        else if ([entity isKindOfClass:[TGMessageEntityPre class]])
        {
            open = @"```\n";
            close = @"\n```";
        }
        else if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] && [(TGMessageEntityTextUrl *)entity url].length != 0)
        {
            open = @"[";
            close = [[NSString alloc] initWithFormat:@"](%@)", [(TGMessageEntityTextUrl *)entity url]];
        }
        if (open == nil)
            continue;
        [insertions addObject:@[@(range.location), @0, open]];
        [insertions addObject:@[@(range.location + range.length), @1, close]];
    }
    [insertions sortUsingComparator:^NSComparisonResult(NSArray *first, NSArray *second)
    {
        NSUInteger firstLocation = [first[0] unsignedIntegerValue];
        NSUInteger secondLocation = [second[0] unsignedIntegerValue];
        if (firstLocation != secondLocation)
            return firstLocation > secondLocation ? NSOrderedDescending : NSOrderedAscending;
        return [first[1] compare:second[1]] == NSOrderedAscending ? NSOrderedDescending : ([first[1] isEqual:second[1]] ? NSOrderedSame : NSOrderedAscending);
    }];
    NSMutableString *result = [[NSMutableString alloc] initWithString:text];
    for (NSArray *insertion in [insertions reverseObjectEnumerator])
        [result insertString:insertion[2] atIndex:[insertion[0] unsignedIntegerValue]];
    return result;
}

@end
