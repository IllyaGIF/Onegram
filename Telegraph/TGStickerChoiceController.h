#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGDocumentMediaAttachment;

@interface TGStickerChoiceController : TGViewController

@property (nonatomic, copy) void (^stickerChosen)(TGDocumentMediaAttachment *document, NSString *emoji);

- (instancetype)initWithExcludedPack:(id<TGStickerPackReference>)excludedPack;

@end
