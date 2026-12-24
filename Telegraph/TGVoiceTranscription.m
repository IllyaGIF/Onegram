#import "TGVoiceTranscription.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGOnegramSettings.h"
#import "TGPollMediaAttachment+Telegraph.h"
#import "TLRPCmessages_sendMessage_manual.h"
#import "TLUpdate.h"
#import "TGDatabase.h"
#import "TGDownloadAudioSignal.h"
#import "TGOnegramSpeechRecognizer.h"
#import "TGOnegramOfflineSpeech.h"

NSString *const TGVoiceTranscriptionDidChangeNotification = @"TGVoiceTranscriptionDidChangeNotification";
NSString *const TGVoiceTranscriptionMessageIdKey = @"mid";
NSString *const TGVoiceTranscriptionPeerIdKey = @"peerId";

static const NSUInteger TGVoiceTranscriptionStoredLimit = 600;
static NSString *const TGVoiceTranscriptionTrialCountKey = @"Onegram.Transcription.TrialCount";
static NSString *const TGVoiceTranscriptionTrialDateKey = @"Onegram.Transcription.TrialDate";

@interface TGVoiceTranscriptionEntry ()

@property (nonatomic) TGVoiceTranscriptionState state;
@property (nonatomic) bool expanded;
@property (nonatomic) int64_t transcriptionId;
@property (nonatomic, strong) NSString *text;
@property (nonatomic, strong) NSString *errorType;
@property (nonatomic) int32_t rating;

@end

@implementation TGVoiceTranscriptionEntry

- (id)copy
{
    TGVoiceTranscriptionEntry *entry = [[TGVoiceTranscriptionEntry alloc] init];
    entry.state = _state;
    entry.expanded = _expanded;
    entry.transcriptionId = _transcriptionId;
    entry.text = _text;
    entry.errorType = _errorType;
    entry.rating = _rating;
    return entry;
}

@end

@implementation TGVoiceTranscription

static NSMutableDictionary *TGVoiceTranscriptionEntries = nil;
static NSMutableArray *TGVoiceTranscriptionStoredKeys = nil;
static int64_t TGVoiceTranscriptionUserId = 0;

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
    NSString *directory = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true).firstObject ?: [TGAppDelegate documentsPath];
    return [directory stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-transcriptions-%lld.plist", (long long)userId]];
}

+ (dispatch_queue_t)storageQueue
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.transcriptions", NULL);
    });
    return queue;
}

+ (void)loadIfNeeded
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGVoiceTranscriptionEntries != nil && TGVoiceTranscriptionUserId == userId)
        return;

    TGVoiceTranscriptionEntries = [[NSMutableDictionary alloc] init];
    TGVoiceTranscriptionStoredKeys = [[NSMutableArray alloc] init];
    TGVoiceTranscriptionUserId = userId;

    NSString *path = [self storagePathForUserId:userId];
    __block NSArray *stored = nil;
    dispatch_sync([self storageQueue], ^
    {
        stored = [[NSArray alloc] initWithContentsOfFile:path];
    });
    for (id item in stored)
    {
        if (![item isKindOfClass:[NSDictionary class]])
            continue;
        NSString *key = item[@"key"];
        NSString *text = item[@"text"];
        if (![key isKindOfClass:[NSString class]] || ![text isKindOfClass:[NSString class]])
            continue;
        TGVoiceTranscriptionEntry *entry = [[TGVoiceTranscriptionEntry alloc] init];
        entry.state = TGVoiceTranscriptionStateCompleted;
        entry.text = text;
        entry.transcriptionId = [item[@"id"] longLongValue];
        entry.rating = [item[@"rating"] intValue];
        TGVoiceTranscriptionEntries[key] = entry;
        [TGVoiceTranscriptionStoredKeys addObject:key];
    }
}

+ (void)persist
{
    NSMutableArray *serialized = [[NSMutableArray alloc] init];
    for (NSString *key in TGVoiceTranscriptionStoredKeys)
    {
        TGVoiceTranscriptionEntry *entry = TGVoiceTranscriptionEntries[key];
        if (entry.state != TGVoiceTranscriptionStateCompleted || entry.text == nil)
            continue;
        [serialized addObject:@{@"key": key, @"text": entry.text, @"id": @(entry.transcriptionId), @"rating": @(entry.rating)}];
    }
    NSString *path = [self storagePathForUserId:TGVoiceTranscriptionUserId];
    dispatch_async([self storageQueue], ^
    {
        if (![serialized writeToFile:path atomically:true])
            TGLog(@"[Onegram] transcriptions write failed");
    });
}

+ (void)rememberCompletedKey:(NSString *)key
{
    [TGVoiceTranscriptionStoredKeys removeObject:key];
    [TGVoiceTranscriptionStoredKeys addObject:key];
    while (TGVoiceTranscriptionStoredKeys.count > TGVoiceTranscriptionStoredLimit)
    {
        NSString *evictedKey = TGVoiceTranscriptionStoredKeys[0];
        [TGVoiceTranscriptionStoredKeys removeObjectAtIndex:0];
        TGVoiceTranscriptionEntry *evicted = TGVoiceTranscriptionEntries[evictedKey];
        if (!evicted.expanded)
            [TGVoiceTranscriptionEntries removeObjectForKey:evictedKey];
    }
    [self persist];
}

+ (void)notifyMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGVoiceTranscriptionDidChangeNotification object:nil userInfo:@{TGVoiceTranscriptionMessageIdKey: @(messageId), TGVoiceTranscriptionPeerIdKey: @(peerId)}];
    });
}

+ (bool)isAvailableForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    return messageId > 0 && messageId < TGMessageLocalMidBaseline && !TGPeerIdIsSecretChat(peerId) && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesTranscribeButton];
}

+ (TGVoiceTranscriptionEntry *)entryForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        return [TGVoiceTranscriptionEntries[[self keyForMessageId:messageId peerId:peerId]] copy];
    }
}

+ (NSString *)errorTextForType:(NSString *)errorType
{
    if ([errorType isEqualToString:@"PREMIUM_ACCOUNT_REQUIRED"])
    {
        int32_t resetDate = [self trialResetDate];
        if (resetDate > (int32_t)[[NSDate date] timeIntervalSince1970])
            return [[NSString alloc] initWithFormat:TGLocalized(@"Transcription.ErrorTrialUsed"), [TGDateUtils stringForMessageListDate:resetDate]];
        return TGLocalized(@"Transcription.ErrorPremium");
    }
    if ([errorType isEqualToString:@"MSG_VOICE_TOO_LONG"])
        return TGLocalized(@"Transcription.ErrorTooLong");
    if ([errorType hasPrefix:@"FLOOD_WAIT"])
        return TGLocalized(@"Transcription.ErrorFlood");
    if ([errorType isEqualToString:@"SERVICE_FLOOD"])
        return TGLocalized(@"Transcription.ErrorFlood");
    if ([errorType isEqualToString:@"SERVICE_NOT_CONFIGURED"])
        return TGLocalized(@"Transcription.ErrorServiceNotConfigured");
    if ([errorType isEqualToString:@"SERVICE_UNAUTHORIZED"])
        return TGLocalized(@"Transcription.ErrorServiceKey");
    if ([errorType isEqualToString:@"SERVICE_UNSUPPORTED"])
        return TGLocalized(@"Transcription.ErrorServiceUnsupported");
    if ([errorType isEqualToString:@"SERVICE_NETWORK"] || [errorType isEqualToString:@"SERVICE_DOWNLOAD"])
        return TGLocalized(@"Transcription.ErrorServiceNetwork");
    if ([errorType isEqualToString:@"DEVICE_UNAVAILABLE"])
        return TGLocalized(@"Transcription.ErrorDeviceUnavailable");
    if ([errorType isEqualToString:@"DEVICE_DENIED"])
        return TGLocalized(@"Transcription.ErrorDeviceDenied");
    if ([errorType isEqualToString:@"DEVICE_OFFLINE"])
        return TGLocalized(@"Transcription.ErrorDeviceOffline");
    if ([errorType isEqualToString:@"DEVICE_LANGUAGE"])
        return TGLocalized(@"Transcription.ErrorDeviceLanguage");
    if ([errorType isEqualToString:@"OFFLINE_MODEL"])
        return TGLocalized(@"Transcription.ErrorOfflineModel");
    if ([errorType isEqualToString:@"OFFLINE_MEMORY"])
        return TGLocalized(@"Transcription.ErrorOfflineMemory");
    if ([errorType isEqualToString:@"OFFLINE_AUDIO"])
        return TGLocalized(@"Transcription.ErrorOfflineAudio");
    return TGLocalized(@"Transcription.ErrorFailed");
}

+ (NSString *)displayTextForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    TGVoiceTranscriptionEntry *entry = [self entryForMessageId:messageId peerId:peerId];
    if (entry == nil || !entry.expanded)
        return nil;
    switch (entry.state)
    {
        case TGVoiceTranscriptionStateLoading:
            return @"…";
        case TGVoiceTranscriptionStatePending:
            return entry.text.length != 0 ? [entry.text stringByAppendingString:@" …"] : @"…";
        case TGVoiceTranscriptionStateFailed:
            return [self errorTextForType:entry.errorType];
        case TGVoiceTranscriptionStateCompleted:
            return entry.text.length != 0 ? entry.text : TGLocalized(@"Transcription.Empty");
    }
    return nil;
}

+ (void)toggleForMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    NSString *key = [self keyForMessageId:messageId peerId:peerId];
    bool request = false;
    int64_t userId = 0;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        userId = TGVoiceTranscriptionUserId;
        TGVoiceTranscriptionEntry *entry = TGVoiceTranscriptionEntries[key];
        if (entry == nil || entry.state == TGVoiceTranscriptionStateFailed)
        {
            if (entry != nil && entry.expanded && ![entry.errorType isEqualToString:@"TRANSCRIPTION_FAILED"] && entry.errorType.length != 0 && ![entry.errorType hasPrefix:@"FLOOD_WAIT"])
            {
                [TGVoiceTranscriptionEntries removeObjectForKey:key];
            }
            else
            {
                entry = [[TGVoiceTranscriptionEntry alloc] init];
                entry.state = TGVoiceTranscriptionStateLoading;
                entry.expanded = true;
                TGVoiceTranscriptionEntries[key] = entry;
                request = true;
            }
        }
        else
            entry.expanded = !entry.expanded;
    }
    [self notifyMessageId:messageId peerId:peerId];
    if (!request)
        return;

    NSInteger provider = [TGOnegramSettings integerForKey:TGOnegramSettingTranscriptionProvider];
    if (provider == TGVoiceTranscriptionProviderService || provider == TGVoiceTranscriptionProviderDevice || provider == TGVoiceTranscriptionProviderOffline)
    {
        [self transcribeLocallyWithKey:key messageId:messageId peerId:peerId userId:userId provider:(TGVoiceTranscriptionProvider)provider];
        return;
    }

    TLRPCmessages_transcribeAudio_manual *transcribe = [[TLRPCmessages_transcribeAudio_manual alloc] init];
    transcribe.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    transcribe.msg_id = messageId;
    [[[TGTelegramNetworking instance] requestSignal:transcribe] startWithNext:^(TLTranscribedAudio_manual *result)
    {
        if (![result isKindOfClass:[TLTranscribedAudio_manual class]])
        {
            [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:nil];
            return;
        }
        if (result.hasTrial)
        {
            NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
            [defaults setObject:@(result.trial_remains_num) forKey:TGVoiceTranscriptionTrialCountKey];
            [defaults setObject:@(result.trial_remains_until_date) forKey:TGVoiceTranscriptionTrialDateKey];
        }
        [self applyText:result.text transcriptionId:result.transcription_id pending:result.pending key:key messageId:messageId peerId:peerId userId:userId];
    } error:^(id error)
    {
        [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:[[TGTelegramNetworking instance] extractNetworkErrorType:error]];
    } completed:nil];
}

+ (TGMediaAttachment *)audioAttachmentOfMessage:(TGMessage *)message
{
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
            return attachment;
        if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && ([(TGDocumentMediaAttachment *)attachment isVoice] || [(TGDocumentMediaAttachment *)attachment isRoundVideo]))
            return attachment;
        if ([attachment isKindOfClass:[TGVideoMediaAttachment class]] && ((TGVideoMediaAttachment *)attachment).roundMessage)
            return attachment;
    }
    return nil;
}

+ (NSString *)serviceErrorForStatusCode:(NSInteger)statusCode
{
    if (statusCode == 401 || statusCode == 403)
        return @"SERVICE_UNAUTHORIZED";
    if (statusCode == 413)
        return @"MSG_VOICE_TOO_LONG";
    if (statusCode == 429)
        return @"SERVICE_FLOOD";
    return @"SERVICE_FAILED";
}

+ (void)transcribeLocallyWithKey:(NSString *)key messageId:(int32_t)messageId peerId:(int64_t)peerId userId:(int64_t)userId provider:(TGVoiceTranscriptionProvider)provider
{
    NSString *apiKey = nil;
    NSString *model = nil;
    NSURL *url = nil;
    if (provider == TGVoiceTranscriptionProviderDevice)
    {
        if (![TGOnegramSpeechRecognizer deviceRecognitionAvailable])
        {
            [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"DEVICE_UNAVAILABLE"];
            return;
        }
    }
    else if (provider == TGVoiceTranscriptionProviderOffline)
    {
        TGOnegramOfflineSpeech *engine = [TGOnegramOfflineSpeech sharedInstance];
        if (![engine deviceSupported])
        {
            [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"OFFLINE_MEMORY"];
            return;
        }
        if ([engine modelState] != TGOnegramOfflineSpeechModelStateInstalled)
        {
            [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"OFFLINE_MODEL"];
            return;
        }
    }
    else
    {
        apiKey = [TGOnegramSettings secretForKey:TGOnegramSecretTranscriptionKey];
        NSString *endpoint = [[TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionEndpoint] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        model = [TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionModel];
        if (apiKey.length == 0 || endpoint.length == 0)
        {
            [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"SERVICE_NOT_CONFIGURED"];
            return;
        }
        while ([endpoint hasSuffix:@"/"])
            endpoint = [endpoint substringToIndex:endpoint.length - 1];
        url = [NSURL URLWithString:[endpoint stringByAppendingString:@"/audio/transcriptions"]];
        if (url == nil)
        {
            [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"SERVICE_NOT_CONFIGURED"];
            return;
        }
    }
    TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
    TGMediaAttachment *attachment = [self audioAttachmentOfMessage:message];
    if (attachment == nil)
    {
        [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"SERVICE_UNSUPPORTED"];
        return;
    }
    NSString *defaultFileName = [attachment isKindOfClass:[TGVideoMediaAttachment class]] || ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && [(TGDocumentMediaAttachment *)attachment isRoundVideo]) ? @"video.mp4" : @"voice.ogg";

    [[TGDownloadAudioSignal downloadMediaWithAttachment:attachment conversationId:peerId messageId:messageId] startWithNext:^(NSString *path)
    {
        if (provider == TGVoiceTranscriptionProviderOffline)
        {
            [[TGOnegramOfflineSpeech sharedInstance] recognizeFileAtPath:path completion:^(NSString *text, NSString *errorType)
            {
                if (errorType != nil)
                    [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:errorType];
                else
                    [self applyText:[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] transcriptionId:0 pending:false key:key messageId:messageId peerId:peerId userId:userId];
            }];
            return;
        }
        if (provider == TGVoiceTranscriptionProviderDevice)
        {
            [TGOnegramSpeechRecognizer recognizeFileAtPath:path localeIdentifier:[TGOnegramSettings stringForKey:TGOnegramSettingTranscriptionLanguage] requireOnDevice:[TGOnegramSettings boolForKey:TGOnegramSettingTranscriptionOfflineOnly] completion:^(NSString *text, NSString *errorType)
            {
                if (errorType != nil)
                    [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:errorType];
                else
                    [self applyText:[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] transcriptionId:0 pending:false key:key messageId:messageId peerId:peerId userId:userId];
            }];
            return;
        }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            NSData *audioData = [[NSData alloc] initWithContentsOfFile:path];
            if (audioData.length == 0)
            {
                [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"SERVICE_FAILED"];
                return;
            }
            if (audioData.length > 25 * 1024 * 1024)
            {
                [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"MSG_VOICE_TOO_LONG"];
                return;
            }
            NSString *boundary = [[NSString alloc] initWithFormat:@"onegram-%08x%08x", arc4random(), arc4random()];
            NSString *fileName = [[path pathExtension] length] != 0 ? [[defaultFileName stringByDeletingPathExtension] stringByAppendingPathExtension:[path pathExtension]] : defaultFileName;
            NSMutableData *body = [[NSMutableData alloc] init];
            void (^appendField)(NSString *, NSString *) = ^(NSString *name, NSString *value)
            {
                [body appendData:[[[NSString alloc] initWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", boundary, name, value] dataUsingEncoding:NSUTF8StringEncoding]];
            };
            appendField(@"model", model.length != 0 ? model : @"whisper-1");
            appendField(@"response_format", @"text");
            [body appendData:[[[NSString alloc] initWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%@\"\r\nContent-Type: application/octet-stream\r\n\r\n", boundary, fileName] dataUsingEncoding:NSUTF8StringEncoding]];
            [body appendData:audioData];
            [body appendData:[[[NSString alloc] initWithFormat:@"\r\n--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];

            NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:120.0];
            request.HTTPMethod = @"POST";
            request.HTTPBody = body;
            [request setValue:[@"multipart/form-data; boundary=" stringByAppendingString:boundary] forHTTPHeaderField:@"Content-Type"];
            [request setValue:[@"Bearer " stringByAppendingString:apiKey] forHTTPHeaderField:@"Authorization"];
            NSHTTPURLResponse *response = nil;
            NSError *connectionError = nil;
            NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&connectionError];
            NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]] ? response.statusCode : 0;
            if (data == nil || statusCode < 200 || statusCode >= 300)
            {
                [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:data == nil ? @"SERVICE_NETWORK" : [self serviceErrorForStatusCode:statusCode]];
                return;
            }
            NSString *text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            [self applyText:text ?: @"" transcriptionId:0 pending:false key:key messageId:messageId peerId:peerId userId:userId];
        });
    } error:^(__unused id error)
    {
        [self failKey:key messageId:messageId peerId:peerId userId:userId errorType:@"SERVICE_DOWNLOAD"];
    } completed:nil];
}

+ (void)failKey:(NSString *)key messageId:(int32_t)messageId peerId:(int64_t)peerId userId:(int64_t)userId errorType:(NSString *)errorType
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        if (TGVoiceTranscriptionUserId != userId)
            return;
        TGVoiceTranscriptionEntry *entry = TGVoiceTranscriptionEntries[key];
        if (entry == nil)
            return;
        entry.state = TGVoiceTranscriptionStateFailed;
        entry.errorType = errorType ?: @"";
    }
    [self notifyMessageId:messageId peerId:peerId];
}

+ (void)applyText:(NSString *)text transcriptionId:(int64_t)transcriptionId pending:(bool)pending key:(NSString *)key messageId:(int32_t)messageId peerId:(int64_t)peerId userId:(int64_t)userId
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        if (TGVoiceTranscriptionUserId != userId)
            return;
        TGVoiceTranscriptionEntry *entry = TGVoiceTranscriptionEntries[key];
        if (entry == nil)
        {
            entry = [[TGVoiceTranscriptionEntry alloc] init];
            TGVoiceTranscriptionEntries[key] = entry;
        }
        else if (entry.state == TGVoiceTranscriptionStateCompleted && entry.transcriptionId == transcriptionId && pending)
            return;
        entry.transcriptionId = transcriptionId;
        entry.text = text ?: @"";
        entry.errorType = nil;
        entry.state = pending ? TGVoiceTranscriptionStatePending : TGVoiceTranscriptionStateCompleted;
        if (!pending)
            [self rememberCompletedKey:key];
    }
    [self notifyMessageId:messageId peerId:peerId];
}

+ (void)applyUpdate:(TLUpdate$updateTranscribedAudio *)update
{
    int64_t peerId = [TGPollMediaAttachment peerIdWithTelegraphPeer:update.peer];
    if (peerId == 0 || update.msg_id <= 0)
        return;
    NSString *key = [self keyForMessageId:update.msg_id peerId:peerId];
    int64_t userId = 0;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        userId = TGVoiceTranscriptionUserId;
        TGVoiceTranscriptionEntry *entry = TGVoiceTranscriptionEntries[key];
        if (entry == nil || (entry.transcriptionId != 0 && entry.transcriptionId != update.transcription_id))
            return;
    }
    [self applyText:update.text transcriptionId:update.transcription_id pending:update.pending key:key messageId:update.msg_id peerId:peerId userId:userId];
}

+ (void)rateMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash good:(bool)good
{
    NSString *key = [self keyForMessageId:messageId peerId:peerId];
    int64_t transcriptionId = 0;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        TGVoiceTranscriptionEntry *entry = TGVoiceTranscriptionEntries[key];
        if (entry == nil || entry.state != TGVoiceTranscriptionStateCompleted || entry.transcriptionId == 0 || entry.rating != 0)
            return;
        entry.rating = good ? 1 : -1;
        transcriptionId = entry.transcriptionId;
        [self persist];
    }
    TLRPCmessages_rateTranscribedAudio_manual *rate = [[TLRPCmessages_rateTranscribedAudio_manual alloc] init];
    rate.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    rate.msg_id = messageId;
    rate.transcription_id = transcriptionId;
    rate.good = good;
    [[[TGTelegramNetworking instance] requestSignal:rate] startWithNext:nil];
    [self notifyMessageId:messageId peerId:peerId];
}

+ (bool)hasTrialInfo
{
    return [[NSUserDefaults standardUserDefaults] objectForKey:TGVoiceTranscriptionTrialCountKey] != nil;
}

+ (int32_t)trialRemainingCount
{
    return (int32_t)[[NSUserDefaults standardUserDefaults] integerForKey:TGVoiceTranscriptionTrialCountKey];
}

+ (int32_t)trialResetDate
{
    return (int32_t)[[NSUserDefaults standardUserDefaults] integerForKey:TGVoiceTranscriptionTrialDateKey];
}

@end
