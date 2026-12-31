#import "TGCollectionMenuController.h"
#import "TGPrivacyPeersPickerController.h"

@interface TGPrivacyExceptionsConfiguration : NSObject

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *header;
@property (nonatomic, strong) NSString *addTitle;
@property (nonatomic, strong) NSString *removeAllTitle;
@property (nonatomic, strong) NSString *pickerTitle;
@property (nonatomic, strong) NSString *pickerPlaceholder;
@property (nonatomic) int32_t categories;
@property (nonatomic) bool showsOnlyPeople;
@property (nonatomic) NSUInteger maximumPeerCount;

- (instancetype)initWithTitle:(NSString *)title categories:(int32_t)categories;

@end

@interface TGPrivacyExceptionsController : TGCollectionMenuController

@property (nonatomic, copy) void (^changed)(NSArray *peerIds, int32_t selectedCategories);

- (instancetype)initWithConfiguration:(TGPrivacyExceptionsConfiguration *)configuration peerIds:(NSArray *)peerIds selectedCategories:(int32_t)selectedCategories;

+ (void)openFromController:(UIViewController *)controller configuration:(TGPrivacyExceptionsConfiguration *)configuration peerIds:(NSArray *)peerIds selectedCategories:(int32_t)selectedCategories changed:(void (^)(NSArray *peerIds, int32_t selectedCategories))changed;
+ (void)openFromController:(UIViewController *)controller title:(NSString *)title peerIds:(NSArray *)peerIds category:(TGPrivacyPeersCategory)category categorySelected:(bool)categorySelected changed:(void (^)(NSArray *peerIds, bool categorySelected))changed;

@end
