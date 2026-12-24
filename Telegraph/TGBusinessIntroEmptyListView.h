#import "TGModernConversationEmptyListPlaceholderView.h"

@class TGBusinessIntro;
@class TGDocumentMediaAttachment;

@interface TGBusinessIntroEmptyListView : TGModernConversationEmptyListPlaceholderView

@property (nonatomic, copy) void (^stickerPressed)(TGDocumentMediaAttachment *sticker);

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation intro:(TGBusinessIntro *)intro userName:(NSString *)userName;

@end
