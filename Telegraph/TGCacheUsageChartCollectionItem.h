#import "TGCollectionItem.h"

@interface TGCacheUsageChartCollectionItem : TGCollectionItem

- (void)setSizes:(NSArray *)sizes colors:(NSArray *)colors totalText:(NSString *)totalText title:(NSString *)title subtitle:(NSString *)subtitle loading:(bool)loading animated:(bool)animated;

@end
