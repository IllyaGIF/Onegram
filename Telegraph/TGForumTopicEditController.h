#import "TGCollectionMenuController.h"

@interface TGForumTopicEditController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(NSString *title, int32_t iconColor, int64_t iconEmojiId);

- (instancetype)initWithTitle:(NSString *)title iconColor:(int32_t)iconColor iconEmojiId:(int64_t)iconEmojiId isNew:(bool)isNew;

@end
