#import "TGCollectionMenuController.h"

@class SSignal;
@class TGDocumentMediaAttachment;

@interface TGStickerCreationController : TGCollectionMenuController

@property (nonatomic, copy) void (^sendSticker)(TGDocumentMediaAttachment *document);

- (instancetype)initWithImage:(UIImage *)image;

+ (void)presentFromController:(UIViewController *)parentController sourceView:(UIView *)sourceView sendSticker:(void (^)(TGDocumentMediaAttachment *document))sendSticker;
+ (void)presentFromController:(UIViewController *)parentController sourceView:(UIView *)sourceView emoji:(NSString *)emoji saveTitle:(NSString *)saveTitle saveSticker:(SSignal *(^)(TGDocumentMediaAttachment *document, NSString *emoji))saveSticker saved:(void (^)(id result))saved;

@end
