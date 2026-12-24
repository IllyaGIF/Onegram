#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGPresentation;

@interface TGOnegramQuoteController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic) bool allowsPrivateReply;
@property (nonatomic, copy) void (^completion)(NSString *quoteText, NSInteger quoteOffset, bool privately);

- (instancetype)initWithText:(NSString *)text entities:(NSArray *)entities;

@end
