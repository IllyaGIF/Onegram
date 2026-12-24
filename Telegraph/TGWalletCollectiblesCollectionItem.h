#import "TGCollectionItem.h"

@class TGWalletNftItem;

@interface TGWalletCollectiblesCollectionItem : TGCollectionItem

@property (nonatomic, strong) NSArray *items;
@property (nonatomic, copy) void (^itemPressed)(TGWalletNftItem *item);

- (instancetype)initWithItems:(NSArray *)items;

@end
