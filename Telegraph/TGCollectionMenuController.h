#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionMenuSectionList.h"
#import "TGCollectionMenuLayout.h"
#import "TGCollectionItemView.h"
#import "TGCollectionMenuView.h"

@class TGPresentation;

@interface TGCollectionMenuController : TGViewController

@property (nonatomic, strong) TGCollectionMenuSectionList *menuSections;

@property (nonatomic, strong) TGCollectionMenuView *collectionView;
@property (nonatomic, strong) TGCollectionMenuLayout *collectionLayout;
@property (nonatomic) bool enableItemReorderingGestures;

@property (nonatomic) bool disableStopScrolling;

@property (nonatomic, strong) TGPresentation *presentation;

- (UIColor *)collectionMenuBackgroundColor;
- (bool)usesBrandedScreenBackground;
- (bool)supportsMaterialContent;

- (void)_resetCollectionView;
- (void)_ensureBinding;
- (NSIndexPath *)indexPathForItem:(TGCollectionItem *)item;
- (void)focusItemWithTitle:(NSString *)title header:(NSString *)header;
- (NSUInteger)indexForSection:(TGCollectionMenuSection *)section;

- (void)enterEditingMode:(bool)animated;
- (void)leaveEditingMode:(bool)animated;

- (void)didEnterEditingMode:(bool)animated;
- (void)didLeaveEditingMode:(bool)animated;

- (void)updateItemPositions;
- (void)scrollViewDidScroll:(UIScrollView *)scrollView;

- (void)animateCollectionCrossfade;

- (void)loadMore;

- (void)willDisplayItem:(TGCollectionItem *)item;

@end
