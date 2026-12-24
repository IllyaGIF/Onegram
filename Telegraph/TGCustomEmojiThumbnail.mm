#import "TGCustomEmojiThumbnail.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SMulticastSignalManager.h"
#import "TGTelegramNetworking.h"
#import "TGTLDynamic.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "../legacy/TL/TL/TLDocument.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"

static const CGFloat TGCustomEmojiThumbnailSide = 40.0f;
static const NSUInteger TGCustomEmojiKnownThumbnailLimit = 512;

@interface TGCustomEmojiThumbnailLoader : NSObject
{
    NSCache *_knownUris;
    SMulticastSignalManager *_requests;
}

@end

@implementation TGCustomEmojiThumbnailLoader

+ (instancetype)sharedLoader
{
    static TGCustomEmojiThumbnailLoader *loader = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        loader = [[TGCustomEmojiThumbnailLoader alloc] init];
    });
    return loader;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _knownUris = [[NSCache alloc] init];
        _knownUris.countLimit = TGCustomEmojiKnownThumbnailLimit;
        _requests = [[SMulticastSignalManager alloc] init];
    }
    return self;
}

- (NSString *)knownUriForDocumentId:(int64_t)documentId
{
    return [_knownUris objectForKey:@(documentId)];
}

- (void)rememberUri:(NSString *)uri forDocumentId:(int64_t)documentId
{
    if (uri.length != 0 && documentId != 0)
        [_knownUris setObject:uri forKey:@(documentId)];
}

- (void)rememberDocuments:(id)documents
{
    if (![documents isKindOfClass:[NSArray class]])
        return;

    for (id description in documents)
    {
        if (![description isKindOfClass:[TLDocument class]])
            continue;
        TGDocumentMediaAttachment *emoji = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:description];
        [self rememberUri:TGCustomEmojiThumbnailUri(emoji) forDocumentId:emoji.documentId];
    }
}

- (SSignal *)downloadedUriForDocumentId:(int64_t)documentId networking:(TGTelegramNetworking *)networking
{
    return [_requests multicastedSignalForKey:[NSString stringWithFormat:@"%lld", (long long)documentId] producer:^SSignal *
    {
        TGTLDynamicRpc *request = [[TGTLDynamicRpc alloc] initWithMethod:@"messages.getCustomEmojiDocuments" parameters:@{@"document_id": @[@(documentId)]}];
        return [[networking requestSignal:request requestClass:TGRequestClassGeneric] map:^id(id documents)
        {
            [self rememberDocuments:documents];
            return [self knownUriForDocumentId:documentId];
        }];
    }];
}

- (void)loadUriForDocumentId:(int64_t)documentId completion:(void (^)(NSString *uri))completion
{
    NSString *knownUri = documentId == 0 ? nil : [self knownUriForDocumentId:documentId];
    TGTelegramNetworking *networking = nil;
    if (documentId != 0 && knownUri == nil)
        networking = OGPlatformUsesConstrainedBackgroundExecution() ? [TGTelegramNetworking maybeInstance] : [TGTelegramNetworking instance];
    if (networking == nil)
    {
        completion(knownUri);
        return;
    }

    __block NSString *downloadedUri = nil;
    void (^finish)(void) = ^
    {
        completion(downloadedUri ?: [self knownUriForDocumentId:documentId]);
    };
    [[[self downloadedUriForDocumentId:documentId networking:networking] deliverOn:[SQueue mainQueue]] startWithNext:^(NSString *uri)
    {
        downloadedUri = uri;
    } error:^(__unused id error)
    {
        finish();
    } completed:finish];
}

@end

NSString *TGCustomEmojiThumbnailUri(TGDocumentMediaAttachment *document)
{
    if (document.documentId == 0)
        return nil;
    return [document stickerPreviewUriForSize:CGSizeMake(TGCustomEmojiThumbnailSide, TGCustomEmojiThumbnailSide)];
}

void TGCustomEmojiRegisterThumbnailUri(int64_t documentId, NSString *thumbnailUri)
{
    [[TGCustomEmojiThumbnailLoader sharedLoader] rememberUri:thumbnailUri forDocumentId:documentId];
}

void TGCustomEmojiLoadThumbnail(int64_t documentId, void (^completion)(NSString *thumbnailUri))
{
    [[TGCustomEmojiThumbnailLoader sharedLoader] loadUriForDocumentId:documentId completion:completion ?: ^(__unused NSString *uri) {}];
}
