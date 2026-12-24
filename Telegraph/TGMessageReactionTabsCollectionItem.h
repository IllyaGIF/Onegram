#import "TGCollectionItem.h"
#import "TGCollectionItemView.h"

@interface TGMessageReactionTab : NSObject

@property (nonatomic, copy, readonly) NSString *reaction;
@property (nonatomic, readonly) NSInteger count;

- (instancetype)initWithReaction:(NSString *)reaction count:(NSInteger)count;

@end

@interface TGMessageReactionTabsCollectionItem : TGCollectionItem

@property (nonatomic, copy) void (^selectionChanged)(NSUInteger index);

- (void)setTabs:(NSArray *)tabs selectedIndex:(NSUInteger)selectedIndex;

@end

@interface TGMessageReactionTabsCollectionItemView : TGCollectionItemView

@property (nonatomic, copy) void (^tabPressed)(NSUInteger index);

- (void)setTabs:(NSArray *)tabs selectedIndex:(NSUInteger)selectedIndex;

@end
