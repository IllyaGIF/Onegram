#import "TGAgeModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGMessageSearchSignals.h"
#import "TGSharedFileSignals.h"
#import "TGTelegramNetworking.h"
#import "TGZipExtractor.h"
#import "TL/TLMetaScheme.h"
#import "TGConversation+Telegraph.h"

static NSString *const TGAgeModelChannel = @"agecomputation";
static NSString *const TGAgeModelFileName = @"AgeNet.mlmodelc";
static const NSUInteger TGAgeModelMessageLimit = 5;

@implementation TGAgeModel

+ (NSString *)extractedModelPath
{
    return [NSTemporaryDirectory() stringByAppendingPathComponent:TGAgeModelFileName];
}

+ (SSignal *)modelPath
{
    return [SSignal defer:^SSignal *
    {
        NSString *modelPath = [self extractedModelPath];
        if ([[NSFileManager defaultManager] fileExistsAtPath:modelPath])
            return [SSignal single:modelPath];
        return [[[self modelDocument] mapToSignal:^SSignal *(TGDocumentMediaAttachment *document)
        {
            return [[TGSharedFileSignals documentPath:document priority:true] mapToSignal:^SSignal *(NSArray *signals)
            {
                return signals[0];
            }];
        }] mapToSignal:^SSignal *(NSString *archivePath)
        {
            return [[SSignal defer:^SSignal *
            {
                return [self extractModelFromArchiveAtPath:archivePath] ? [SSignal single:modelPath] : [SSignal fail:nil];
            }] startOn:[SQueue concurrentDefaultQueue]];
        }];
    }];
}

+ (SSignal *)modelDocument
{
    TLRPCcontacts_resolveUsername$contacts_resolveUsername *request = [[TLRPCcontacts_resolveUsername$contacts_resolveUsername alloc] init];
    request.username = TGAgeModelChannel;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLcontacts_ResolvedPeer *resolvedPeer)
    {
        TGConversation *channel = resolvedPeer.chats.count == 0 ? nil : [[TGConversation alloc] initWithTelegraphChatDesc:resolvedPeer.chats[0]];
        if (channel.conversationId == 0)
            return [SSignal fail:nil];
        return [[TGMessageSearchSignals searchPeer:channel.conversationId accessHash:channel.accessHash query:@"" filter:TGMessageSearchFilterFile maxMessageId:0 limit:TGAgeModelMessageLimit] mapToSignal:^SSignal *(NSArray *messages)
        {
            TGDocumentMediaAttachment *document = [self latestDocumentInMessages:messages];
            return document == nil ? [SSignal fail:nil] : [SSignal single:document];
        }];
    }];
}

+ (TGDocumentMediaAttachment *)latestDocumentInMessages:(NSArray *)messages
{
    TGDocumentMediaAttachment *latestDocument = nil;
    int32_t latestMessageId = 0;
    for (TGMessage *message in messages)
    {
        for (id attachment in message.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && message.mid > latestMessageId)
            {
                latestDocument = attachment;
                latestMessageId = message.mid;
            }
        }
    }
    return latestDocument;
}

+ (bool)extractModelFromArchiveAtPath:(NSString *)archivePath
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *stagingPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"AgeNet-%u", arc4random()]];
    [fileManager createDirectoryAtPath:stagingPath withIntermediateDirectories:true attributes:nil error:NULL];
    bool extracted = [TGZipExtractor extractArchiveAtPath:archivePath toDirectory:stagingPath];
    if (extracted)
    {
        [fileManager removeItemAtPath:[self extractedModelPath] error:NULL];
        extracted = [fileManager moveItemAtPath:[stagingPath stringByAppendingPathComponent:TGAgeModelFileName] toPath:[self extractedModelPath] error:NULL];
    }
    [fileManager removeItemAtPath:stagingPath error:NULL];
    return extracted;
}

@end
