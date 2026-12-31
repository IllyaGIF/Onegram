#import "TGRingtoneStore.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>

#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "TGAppConfiguration.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGSharedFileSignals.h"
#import "TGTLDynamic.h"
#import "TGUploadFileSignals.h"

#import "TL/TLMetaScheme.h"

NSString *const TGRingtoneErrorTooLong = @"tooLong";
NSString *const TGRingtoneErrorTooLarge = @"tooLarge";

static NSString *const TGRingtoneRegistryKey = @"cloudRingtoneRegistry";
static const int32_t TGRingtoneFirstCloudSoundId = 1000;
static const int64_t TGRingtoneClassicDocumentIdBase = 5078299559046677200LL;
static const int32_t TGRingtoneClassicCount = 8;
static const int32_t TGRingtoneModernCount = 12;
static const int64_t TGRingtoneRecentDocumentIdMin = 5032932652722685158LL;
static const int64_t TGRingtoneRecentDocumentIdMax = 5032932652722685168LL;

static NSArray *TGRingtoneCachedList = nil;

@implementation TGRingtone

- (instancetype)initWithDocument:(TGDocumentMediaAttachment *)document
{
    self = [super init];
    if (self != nil)
    {
        _document = document;
        _soundId = [TGRingtoneStore soundIdForDocumentId:document.documentId];
        _isBundledByTelegram = document.documentId >= TGRingtoneRecentDocumentIdMin && document.documentId <= TGRingtoneRecentDocumentIdMax;
        _title = [TGRingtone titleForDocument:document];
    }
    return self;
}

+ (NSString *)titleForDocument:(TGDocumentMediaAttachment *)document
{
    for (id attribute in document.attributes)
    {
        if (![attribute isKindOfClass:[TGDocumentAttributeAudio class]])
            continue;
        NSString *title = ((TGDocumentAttributeAudio *)attribute).title;
        NSString *performer = ((TGDocumentAttributeAudio *)attribute).performer;
        if (title.length != 0 && performer.length != 0)
            return [NSString stringWithFormat:@"%@ - %@", title, performer];
        if (title.length != 0)
            return title;
        if (performer.length != 0)
            return performer;
    }
    NSString *fileName = [[document fileName] stringByDeletingPathExtension];
    return fileName.length != 0 ? fileName : @"Cloud Tone";
}

@end

@implementation TGRingtoneStore

+ (NSArray *)registry
{
    NSArray *registry = [[NSUserDefaults standardUserDefaults] arrayForKey:TGRingtoneRegistryKey];
    return registry == nil ? @[] : registry;
}

+ (bool)isCloudSoundId:(int32_t)soundId
{
    return soundId >= TGRingtoneFirstCloudSoundId;
}

+ (int32_t)bundledSoundIdForDocumentId:(int64_t)documentId
{
    int64_t index = documentId - TGRingtoneClassicDocumentIdBase;
    if (index < 0 || index >= TGRingtoneClassicCount + TGRingtoneModernCount)
        return 0;
    return index < TGRingtoneClassicCount ? (int32_t)index + 2 : (int32_t)index - TGRingtoneClassicCount + 100;
}

+ (int32_t)soundIdForDocumentId:(int64_t)documentId
{
    int32_t bundledSoundId = [self bundledSoundIdForDocumentId:documentId];
    if (bundledSoundId != 0)
        return bundledSoundId;

    @synchronized (self)
    {
        NSArray *registry = [self registry];
        NSUInteger index = 0;
        for (NSDictionary *entry in registry)
        {
            if ([entry[@"id"] longLongValue] == documentId)
                return TGRingtoneFirstCloudSoundId + (int32_t)index;
            index++;
        }
        [[NSUserDefaults standardUserDefaults] setObject:[registry arrayByAddingObject:@{@"id": @(documentId)}] forKey:TGRingtoneRegistryKey];
        return TGRingtoneFirstCloudSoundId + (int32_t)registry.count;
    }
}

+ (NSDictionary *)entryForSoundId:(int32_t)soundId
{
    if (![self isCloudSoundId:soundId])
        return nil;
    @synchronized (self)
    {
        NSArray *registry = [self registry];
        NSUInteger index = (NSUInteger)(soundId - TGRingtoneFirstCloudSoundId);
        return index < registry.count ? registry[index] : nil;
    }
}

+ (int64_t)documentIdForSoundId:(int32_t)soundId
{
    return [[self entryForSoundId:soundId][@"id"] longLongValue];
}

+ (NSString *)titleForSoundId:(int32_t)soundId
{
    NSString *title = [self entryForSoundId:soundId][@"title"];
    return title.length != 0 ? title : TGLocalized(@"Channel.NotificationLoading");
}

+ (void)rememberTitlesOfRingtones:(NSArray *)ringtones
{
    @synchronized (self)
    {
        NSMutableArray *registry = [[self registry] mutableCopy];
        for (TGRingtone *ringtone in ringtones)
        {
            NSUInteger index = (NSUInteger)(ringtone.soundId - TGRingtoneFirstCloudSoundId);
            if ([self isCloudSoundId:ringtone.soundId] && index < registry.count)
                registry[index] = @{@"id": @(ringtone.document.documentId), @"title": ringtone.title};
        }
        [[NSUserDefaults standardUserDefaults] setObject:registry forKey:TGRingtoneRegistryKey];
    }
}

+ (NSString *)soundsDirectory
{
    NSString *directory = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, true) objectAtIndex:0] stringByAppendingPathComponent:@"Sounds"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:NULL];
    return directory;
}

+ (NSString *)fileNameForDocumentId:(int64_t)documentId
{
    return [NSString stringWithFormat:@"onegram-tone-%lld.caf", documentId];
}

+ (NSURL *)playableURLForSoundId:(int32_t)soundId
{
    int64_t documentId = [self documentIdForSoundId:soundId];
    if (documentId == 0)
        return nil;
    NSString *path = [[self soundsDirectory] stringByAppendingPathComponent:[self fileNameForDocumentId:documentId]];
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? [NSURL fileURLWithPath:path] : nil;
}

+ (NSString *)notificationSoundNameForSoundId:(int32_t)soundId
{
    if (![self isCloudSoundId:soundId])
        return [NSString stringWithFormat:@"%d.m4a", soundId];
    NSURL *url = [self playableURLForSoundId:soundId];
    return url != nil ? [url.path lastPathComponent] : OGPlatformDefaultLocalNotificationSoundName();
}

+ (int32_t)maximumDuration
{
    return (int32_t)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"ringtone_duration_max", 5.0);
}

+ (int32_t)maximumSize
{
    return (int32_t)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"ringtone_size_max", 102400.0);
}

+ (NSArray *)cachedRingtones
{
    @synchronized (self)
    {
        return TGRingtoneCachedList;
    }
}

+ (SSignal *)savedRingtones
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getSavedRingtones" parameters:@{@"hash": @0}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        NSMutableArray *ringtones = [[NSMutableArray alloc] init];
        for (id documentDesc in [result arrayField:@"ringtones"])
        {
            if (![documentDesc isKindOfClass:[TLDocument$document class]])
                continue;
            TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:documentDesc];
            if (document.documentId == 0 || [self bundledSoundIdForDocumentId:document.documentId] != 0)
                continue;
            document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:documentDesc];
            [ringtones addObject:[[TGRingtone alloc] initWithDocument:document]];
        }
        [self rememberTitlesOfRingtones:ringtones];
        @synchronized (self)
        {
            TGRingtoneCachedList = ringtones;
        }
        return [SSignal single:ringtones];
    }];
}

+ (SSignal *)downloadedSoundForRingtone:(TGRingtone *)ringtone
{
    NSURL *existingURL = [self playableURLForSoundId:ringtone.soundId];
    if (existingURL != nil)
        return [SSignal single:existingURL];
    int64_t documentId = ringtone.document.documentId;
    return [[[[TGSharedFileSignals documentPath:ringtone.document priority:true] mapToSignal:^SSignal *(NSArray *pathAndProgress)
    {
        return pathAndProgress[0];
    }] take:1] mapToSignal:^SSignal *(NSString *path)
    {
        if (![path isKindOfClass:[NSString class]])
            return [SSignal fail:nil];
        NSString *targetPath = [[self soundsDirectory] stringByAppendingPathComponent:[self fileNameForDocumentId:documentId]];
        if (![self convertSoundAtPath:path toPath:targetPath])
            return [SSignal fail:nil];
        return [SSignal single:[NSURL fileURLWithPath:targetPath]];
    }];
}

+ (bool)convertSoundAtPath:(NSString *)sourcePath toPath:(NSString *)targetPath
{
    ExtAudioFileRef source = NULL;
    if (ExtAudioFileOpenURL((__bridge CFURLRef)[NSURL fileURLWithPath:sourcePath], &source) != noErr)
        return false;

    AudioStreamBasicDescription format;
    memset(&format, 0, sizeof(format));
    format.mSampleRate = 44100.0;
    format.mFormatID = kAudioFormatLinearPCM;
    format.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    format.mChannelsPerFrame = 1;
    format.mBitsPerChannel = 16;
    format.mFramesPerPacket = 1;
    format.mBytesPerFrame = 2;
    format.mBytesPerPacket = 2;

    NSString *temporaryPath = [targetPath stringByAppendingString:@".part"];
    ExtAudioFileRef target = NULL;
    bool converted = ExtAudioFileSetProperty(source, kExtAudioFileProperty_ClientDataFormat, sizeof(format), &format) == noErr
        && ExtAudioFileCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:temporaryPath], kAudioFileCAFType, &format, NULL, kAudioFileFlags_EraseFile, &target) == noErr;

    const UInt32 framesPerChunk = 8192;
    NSMutableData *samples = [[NSMutableData alloc] initWithLength:framesPerChunk * format.mBytesPerFrame];
    SInt64 remainingFrames = (SInt64)(format.mSampleRate * 29.0);
    while (converted && remainingFrames > 0)
    {
        AudioBufferList buffers;
        buffers.mNumberBuffers = 1;
        buffers.mBuffers[0].mNumberChannels = 1;
        buffers.mBuffers[0].mDataByteSize = (UInt32)samples.length;
        buffers.mBuffers[0].mData = samples.mutableBytes;
        UInt32 frameCount = framesPerChunk;
        converted = ExtAudioFileRead(source, &frameCount, &buffers) == noErr;
        if (!converted || frameCount == 0)
            break;
        converted = ExtAudioFileWrite(target, frameCount, &buffers) == noErr;
        remainingFrames -= frameCount;
    }

    ExtAudioFileDispose(source);
    if (target != NULL)
        ExtAudioFileDispose(target);

    NSFileManager *fileManager = [NSFileManager defaultManager];
    if (converted)
    {
        [fileManager removeItemAtPath:targetPath error:NULL];
        converted = [fileManager moveItemAtPath:temporaryPath toPath:targetPath error:NULL];
    }
    if (!converted)
        [fileManager removeItemAtPath:temporaryPath error:NULL];
    return converted;
}

+ (NSTimeInterval)durationOfSoundAtPath:(NSString *)path
{
    AudioFileID file = NULL;
    if (AudioFileOpenURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], kAudioFileReadPermission, 0, &file) != noErr)
        return 0.0;
    Float64 duration = 0.0;
    UInt32 size = sizeof(duration);
    AudioFileGetProperty(file, kAudioFilePropertyEstimatedDuration, &size, &duration);
    AudioFileClose(file);
    return duration;
}

+ (SSignal *)uploadRingtoneAtPath:(NSString *)path fileName:(NSString *)fileName
{
    return [[SSignal defer:^SSignal *
    {
        NSData *data = [[NSData alloc] initWithContentsOfFile:path];
        if (data.length == 0)
            return [SSignal fail:nil];
        if (data.length > (NSUInteger)[self maximumSize])
            return [SSignal fail:TGRingtoneErrorTooLarge];
        NSTimeInterval duration = [self durationOfSoundAtPath:path];
        if (duration <= 0.0)
            return [SSignal fail:nil];
        if (duration > [self maximumDuration])
            return [SSignal fail:TGRingtoneErrorTooLong];
        return [[TGUploadFileSignals uploadedFileWithData:data mediaTypeTag:TGNetworkMediaTypeTagAudio] mapToSignal:^SSignal *(id inputFile)
        {
            if (inputFile == nil)
                return [SSignal fail:nil];
            return [TGTLDynamicRpc requestSignalWithMethod:@"account.uploadRingtone" parameters:@{@"file": inputFile, @"file_name": fileName, @"mime_type": @"audio/mpeg"}];
        }];
    }] mapToSignal:^SSignal *(__unused id document)
    {
        return [self savedRingtones];
    }];
}

+ (bool)isSuitableDocument:(TGDocumentMediaAttachment *)document
{
    if (document.documentId == 0 || document.size <= 0 || document.size > [self maximumSize])
        return false;
    if (![@[@"audio/mpeg", @"audio/mp3"] containsObject:document.mimeType.lowercaseString ?: @""])
        return false;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]] && ((TGDocumentAttributeAudio *)attribute).duration > [self maximumDuration])
            return false;
    }
    return true;
}

+ (SSignal *)documentsInChatsWithFilter:(NSString *)filter query:(NSString *)query
{
    NSDictionary *parameters = @{
        @"q": query,
        @"filter": [TGTLDynamicObject objectWithConstructor:filter fields:@{}],
        @"min_date": @0,
        @"max_date": @0,
        @"offset_rate": @0,
        @"offset_peer": [TGTLDynamicObject objectWithConstructor:@"inputPeerEmpty" fields:@{}],
        @"offset_id": @0,
        @"limit": @100
    };
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"messages.searchGlobal" parameters:parameters] map:^id(TGTLDynamicObject *result)
    {
        NSMutableArray *documents = [[NSMutableArray alloc] init];
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return documents;
        for (id message in [result arrayField:@"messages"])
        {
            if (![message isKindOfClass:[TGTLDynamicObject class]])
                continue;
            id documentDesc = [[message objectField:@"media"] field:@"document"];
            if (![documentDesc isKindOfClass:[TLDocument$document class]])
                continue;
            TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:documentDesc];
            if (![self isSuitableDocument:document])
                continue;
            document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:documentDesc];
            [documents addObject:document];
        }
        return documents;
    }] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:@[]];
    }];
}

+ (SSignal *)suitableDocumentsInChats
{
    return [[SSignal combineSignals:@[
        [self documentsInChatsWithFilter:@"inputMessagesFilterMusic" query:@""],
        [self documentsInChatsWithFilter:@"inputMessagesFilterDocument" query:@"mp3"]
    ]] map:^id(NSArray *results)
    {
        NSMutableArray *documents = [[NSMutableArray alloc] init];
        NSMutableSet *documentIds = [[NSMutableSet alloc] init];
        for (NSArray *foundDocuments in results)
        {
            for (TGDocumentMediaAttachment *document in foundDocuments)
            {
                if ([documentIds containsObject:@(document.documentId)])
                    continue;
                [documentIds addObject:@(document.documentId)];
                [documents addObject:document];
            }
        }
        return documents;
    }];
}

+ (SSignal *)updateDocument:(TGDocumentMediaAttachment *)document unsave:(bool)unsave
{
    NSData *fileReference = [document.originInfo fileReferenceForDocumentId:document.documentId accessHash:document.accessHash] ?: document.originInfo.fileReference;
    TGTLDynamicObject *inputDocument = [TGTLDynamicObject objectWithConstructor:@"inputDocument" fields:@{
        @"id": @(document.documentId),
        @"access_hash": @(document.accessHash),
        @"file_reference": fileReference == nil ? [NSData data] : fileReference
    }];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.saveRingtone" parameters:@{@"id": inputDocument, @"unsave": @(unsave)}] mapToSignal:^SSignal *(__unused id result)
    {
        return [self savedRingtones];
    }];
}

+ (SSignal *)saveDocument:(TGDocumentMediaAttachment *)document
{
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]] && ((TGDocumentAttributeAudio *)attribute).duration > [self maximumDuration])
            return [SSignal fail:TGRingtoneErrorTooLong];
    }
    if (document.size > [self maximumSize])
        return [SSignal fail:TGRingtoneErrorTooLarge];
    return [self updateDocument:document unsave:false];
}

+ (SSignal *)removeRingtone:(TGRingtone *)ringtone
{
    return [self updateDocument:ringtone.document unsave:true];
}

+ (void)downloadSavedSounds
{
    [[[self savedRingtones] mapToSignal:^SSignal *(NSArray *ringtones)
    {
        SSignal *downloads = [SSignal complete];
        for (TGRingtone *ringtone in ringtones)
        {
            downloads = [downloads then:[[self downloadedSoundForRingtone:ringtone] catch:^SSignal *(__unused id error)
            {
                return [SSignal complete];
            }]];
        }
        return downloads;
    }] startWithNext:nil];
}

@end
