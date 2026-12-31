#import "TGStickerSetSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGStickerCreationSignals.h"
#import "TGStickersSignals.h"
#import "TGTLDynamic.h"

#import "TL/TLMetaScheme.h"

@interface TGStickerSetContent ()
{
    NSDictionary *_emojiByDocumentId;
}

- (instancetype)initWithResult:(TGTLDynamicObject *)result;

@end

@implementation TGStickerSetContent

- (instancetype)initWithResult:(TGTLDynamicObject *)result
{
    self = [super init];
    if (self != nil)
    {
        TGTLDynamicObject *set = [result objectField:@"set"];
        _reference = [[TGStickerPackIdReference alloc] initWithPackId:[set int64Field:@"id"] packAccessHash:[set int64Field:@"access_hash"] shortName:[set stringField:@"short_name"]];
        _title = [set stringField:@"title"] ?: @"";
        _isEditable = [set flag:@"creator"] && ![set flag:@"emojis"];

        NSMutableArray *documents = [[NSMutableArray alloc] init];
        for (TLDocument *description in [result arrayField:@"documents"])
        {
            if (![description isKindOfClass:[TLDocument$document class]])
                continue;
            TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:description];
            document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:description];
            [documents addObject:document];
        }
        _documents = documents;

        NSMutableDictionary *emojiByDocumentId = [[NSMutableDictionary alloc] init];
        for (TGTLDynamicObject *association in [result arrayField:@"packs"])
        {
            if (![association isKindOfClass:[TGTLDynamicObject class]])
                continue;
            NSString *emoticon = [association stringField:@"emoticon"] ?: @"";
            for (NSNumber *documentId in [association arrayField:@"documents"])
                emojiByDocumentId[documentId] = [emojiByDocumentId[documentId] ?: @"" stringByAppendingString:emoticon];
        }
        _emojiByDocumentId = emojiByDocumentId;
    }
    return self;
}

- (void)applyDocumentOrder:(NSArray *)documents
{
    _documents = [documents copy];
}

- (NSString *)emojiForDocument:(TGDocumentMediaAttachment *)document
{
    NSString *emoji = _emojiByDocumentId[@(document.documentId)];
    if (emoji.length != 0)
        return emoji;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
            return ((TGDocumentAttributeSticker *)attribute).alt ?: @"";
    }
    return @"";
}

@end

@implementation TGStickerSetSignals

+ (TGTLDynamicObject *)inputSetForReference:(id<TGStickerPackReference>)reference
{
    if ([reference isKindOfClass:[TGStickerPackIdReference class]])
    {
        TGStickerPackIdReference *idReference = (TGStickerPackIdReference *)reference;
        return [TGTLDynamicObject objectWithConstructor:@"inputStickerSetID" fields:@{@"id": @(idReference.packId), @"access_hash": @(idReference.packAccessHash)}];
    }
    if ([reference isKindOfClass:[TGStickerPackShortnameReference class]])
    {
        NSString *shortName = ((TGStickerPackShortnameReference *)reference).shortName;
        if (shortName.length != 0)
            return [TGTLDynamicObject objectWithConstructor:@"inputStickerSetShortName" fields:@{@"short_name": shortName}];
    }
    return nil;
}

+ (SSignal *)contentFromRequest:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || [result objectField:@"set"] == nil)
            return [SSignal fail:nil];
        return [SSignal single:[[TGStickerSetContent alloc] initWithResult:result]];
    }];
}

+ (SSignal *)updatedContentFromRequest:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[self contentFromRequest:method parameters:parameters] onNext:^(TGStickerSetContent *content)
    {
        [self refreshStoredPack:content.reference];
    }];
}

+ (void)refreshStoredPack:(TGStickerPackIdReference *)reference
{
    [TGStickersSignals forceUpdateStickers];
    [[TGStickersSignals stickerPackInfo:reference] startWithNext:^(TGStickerPack *pack)
    {
        if ([pack isKindOfClass:[TGStickerPack class]])
            [TGDatabaseInstance() storeStickerPack:pack forReference:pack.packReference];
    }];
}

+ (SSignal *)contentForReference:(id<TGStickerPackReference>)reference
{
    TGTLDynamicObject *inputSet = [self inputSetForReference:reference];
    if (inputSet == nil)
        return [SSignal fail:nil];
    return [self contentFromRequest:@"messages.getStickerSet" parameters:@{@"stickerset": inputSet, @"hash": @0}];
}

+ (SSignal *)renameSet:(TGStickerPackIdReference *)reference title:(NSString *)title
{
    return [self updatedContentFromRequest:@"stickers.renameStickerSet" parameters:@{@"stickerset": [self inputSetForReference:reference], @"title": title}];
}

+ (SSignal *)deleteSet:(TGStickerPackIdReference *)reference
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stickers.deleteStickerSet" parameters:@{@"stickerset": [self inputSetForReference:reference]}] onNext:^(__unused id next)
    {
        [[TGStickersSignals removeStickerPack:reference hintArchived:false] startWithNext:nil];
    }];
}

+ (SSignal *)addSticker:(TGDocumentMediaAttachment *)document emoji:(NSString *)emoji toSet:(TGStickerPackIdReference *)reference
{
    return [self updatedContentFromRequest:@"stickers.addStickerToSet" parameters:@{@"stickerset": [self inputSetForReference:reference], @"sticker": [TGStickerCreationSignals inputStickerSetItemForDocument:document emoji:emoji]}];
}

+ (SSignal *)removeSticker:(TGDocumentMediaAttachment *)document
{
    return [self updatedContentFromRequest:@"stickers.removeStickerFromSet" parameters:@{@"sticker": [TGStickerCreationSignals inputDocumentForDocument:document]}];
}

+ (SSignal *)replaceSticker:(TGDocumentMediaAttachment *)document withSticker:(TGDocumentMediaAttachment *)replacement emoji:(NSString *)emoji
{
    return [self updatedContentFromRequest:@"stickers.replaceSticker" parameters:@{@"sticker": [TGStickerCreationSignals inputDocumentForDocument:document], @"new_sticker": [TGStickerCreationSignals inputStickerSetItemForDocument:replacement emoji:emoji]}];
}

+ (SSignal *)changeEmoji:(NSString *)emoji ofSticker:(TGDocumentMediaAttachment *)document
{
    return [self updatedContentFromRequest:@"stickers.changeSticker" parameters:@{@"sticker": [TGStickerCreationSignals inputDocumentForDocument:document], @"emoji": emoji}];
}

+ (SSignal *)moveSticker:(TGDocumentMediaAttachment *)document toPosition:(NSUInteger)position
{
    return [self updatedContentFromRequest:@"stickers.changeStickerPosition" parameters:@{@"sticker": [TGStickerCreationSignals inputDocumentForDocument:document], @"position": @((int32_t)position)}];
}

@end
