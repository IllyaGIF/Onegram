#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGMediaAttachment;
@class TGPresentation;
@class TGRichMessage;

@interface TGArticleEditorController : TGViewController

@property (nonatomic, copy) void (^sendRichMessage)(TGRichMessage *richMessage);
@property (nonatomic, copy) void (^sendText)(NSString *text, NSArray *entities);
@property (nonatomic, copy) void (^sendMedia)(TGMediaAttachment *attachment);
@property (nonatomic, copy) void (^sendLocation)(double latitude, double longitude);

- (instancetype)initWithDraftKey:(NSString *)draftKey presentation:(TGPresentation *)presentation;

@end
