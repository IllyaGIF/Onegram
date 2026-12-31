#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGStickerPack.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGDocumentMediaAttachment;

@interface TGStickerSetContent : NSObject

@property (nonatomic, strong, readonly) TGStickerPackIdReference *reference;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, readonly) bool isEditable;
@property (nonatomic, strong, readonly) NSArray *documents;

- (NSString *)emojiForDocument:(TGDocumentMediaAttachment *)document;
- (void)applyDocumentOrder:(NSArray *)documents;

@end

@interface TGStickerSetSignals : NSObject

+ (SSignal *)contentForReference:(id<TGStickerPackReference>)reference;
+ (SSignal *)renameSet:(TGStickerPackIdReference *)reference title:(NSString *)title;
+ (SSignal *)deleteSet:(TGStickerPackIdReference *)reference;
+ (SSignal *)addSticker:(TGDocumentMediaAttachment *)document emoji:(NSString *)emoji toSet:(TGStickerPackIdReference *)reference;
+ (SSignal *)removeSticker:(TGDocumentMediaAttachment *)document;
+ (SSignal *)replaceSticker:(TGDocumentMediaAttachment *)document withSticker:(TGDocumentMediaAttachment *)replacement emoji:(NSString *)emoji;
+ (SSignal *)changeEmoji:(NSString *)emoji ofSticker:(TGDocumentMediaAttachment *)document;
+ (SSignal *)moveSticker:(TGDocumentMediaAttachment *)document toPosition:(NSUInteger)position;

@end
