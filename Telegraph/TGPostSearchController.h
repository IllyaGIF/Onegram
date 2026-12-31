#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGPresentation;

@interface TGPostSearchController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;

- (instancetype)initWithQuery:(NSString *)query;
- (instancetype)initWithHashtag:(NSString *)hashtag;

@end
