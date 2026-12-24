#import "TGCollectionItem.h"

@interface TGWalletTabsCollectionItem : TGCollectionItem

@property (nonatomic, strong, readonly) NSArray *titles;
@property (nonatomic) NSUInteger selectedIndex;
@property (nonatomic, copy) void (^selectedIndexChanged)(NSUInteger index);

- (instancetype)initWithTitles:(NSArray *)titles;

@end
