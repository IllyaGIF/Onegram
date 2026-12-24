#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface TGPollStickerPickerController : TGViewController

@property (nonatomic, copy) void (^documentSelected)(TGDocumentMediaAttachment *document);

@end

@interface TGPollFilePickerController : TGViewController

@property (nonatomic, copy) void (^documentSelected)(TGDocumentMediaAttachment *document);
@property (nonatomic, copy) void (^fileSelected)(NSString *path, NSString *fileName);

- (instancetype)initWithPeerId:(int64_t)peerId;

@end
