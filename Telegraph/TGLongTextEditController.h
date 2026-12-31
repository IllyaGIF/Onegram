#import "TGServerMenuController.h"

@interface TGLongTextEditController : TGServerMenuController

@property (nonatomic, strong) NSString *comment;
@property (nonatomic) bool allowsEmptyText;
@property (nonatomic, copy) SSignal *(^saveText)(NSString *text);
@property (nonatomic, copy) void (^saved)(NSString *text);

- (instancetype)initWithTitle:(NSString *)title placeholder:(NSString *)placeholder text:(NSString *)text maximumLength:(NSUInteger)maximumLength;

@end
