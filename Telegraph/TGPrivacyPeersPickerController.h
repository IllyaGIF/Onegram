#import "TGCollectionMenuController.h"

typedef enum {
    TGPrivacyPeersCategoryNone = 0,
    TGPrivacyPeersCategoryPremium = 1 << 0,
    TGPrivacyPeersCategoryBots = 1 << 1,
    TGPrivacyPeersCategoryExistingChats = 1 << 2,
    TGPrivacyPeersCategoryNewChats = 1 << 3,
    TGPrivacyPeersCategoryContacts = 1 << 4,
    TGPrivacyPeersCategoryNonContacts = 1 << 5
} TGPrivacyPeersCategory;

@class TGDialogFilterCategoryCollectionItem;

@interface TGPrivacyPeersPickerController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(NSArray *peerIds, int32_t selectedCategories);
@property (nonatomic, copy) bool (^peerFilter)(int64_t peerId);
@property (nonatomic) bool requiresSelection;
@property (nonatomic) bool showsOnlyPeople;
@property (nonatomic) NSUInteger maximumPeerCount;

- (instancetype)initWithTitle:(NSString *)title placeholder:(NSString *)placeholder peerIds:(NSArray *)peerIds categories:(int32_t)categories selectedCategories:(int32_t)selectedCategories;

+ (NSArray *)categoryListFromMask:(int32_t)categories;
+ (TGDialogFilterCategoryCollectionItem *)itemForCategory:(TGPrivacyPeersCategory)category;

@end
