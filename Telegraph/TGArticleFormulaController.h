#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGPresentation;

@interface TGArticleFormulaController : TGViewController

@property (nonatomic, copy) void (^completion)(NSString *source);

- (instancetype)initWithSource:(NSString *)source presentation:(TGPresentation *)presentation;

@end
