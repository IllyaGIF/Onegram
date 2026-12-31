#import "TGCollectionMenuController.h"

@class SSignal;

@interface TGServerMenuController : TGCollectionMenuController

@property (nonatomic, readonly) bool contentLoaded;
@property (nonatomic, readonly) bool requestInProgress;

- (SSignal *)contentSignal;
- (void)applyContent:(id)content;
- (NSArray *)contentSections;

- (void)reloadContent;
- (void)rebuildSections;

- (void)performRequest:(SSignal *)signal completion:(void (^)(id result))completion;
- (void)performRequest:(SSignal *)signal completion:(void (^)(id result))completion failure:(bool (^)(NSString *errorType))failure;
- (NSString *)textForErrorType:(NSString *)errorType;
- (void)presentErrorType:(NSString *)errorType;

- (TGCollectionMenuSection *)sectionWithHeader:(NSString *)header items:(NSArray *)items comment:(NSString *)comment;

@end
