#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface TGCustomEmojiPickerController : TGViewController

@property (nonatomic, copy) void (^completion)(int64_t documentId);

- (instancetype)initWithTitle:(NSString *)title removeTitle:(NSString *)removeTitle featuredTitle:(NSString *)featuredTitle featuredDocumentIds:(SSignal *)featuredDocumentIds;

@end
