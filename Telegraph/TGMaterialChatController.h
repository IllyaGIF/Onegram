#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGConversation;
@class TGPresentation;

@interface TGMaterialChatController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, strong) NSNumber *nextUnreadChatFolderId;

+ (bool)canOpenConversationWithId:(int64_t)conversationId;

- (instancetype)initWithConversationId:(int64_t)conversationId conversation:(TGConversation *)conversation;

@end
