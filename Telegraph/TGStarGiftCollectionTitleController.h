#import "TGCollectionMenuController.h"

@interface TGStarGiftCollectionTitleController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(NSString *title);

- (instancetype)initWithTitle:(NSString *)title isNew:(bool)isNew;

@end
