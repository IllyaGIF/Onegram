#import "TGCollectionMenuController.h"

@class TGDocumentMediaAttachment;

@interface TGRingtoneChatFilesController : TGCollectionMenuController

@property (nonatomic, copy) void (^documentSelected)(TGDocumentMediaAttachment *document);

@end
