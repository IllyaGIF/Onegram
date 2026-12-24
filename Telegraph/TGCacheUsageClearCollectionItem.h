#import "TGCollectionItem.h"

@interface TGCacheUsageClearCollectionItem : TGCollectionItem

@property (nonatomic, copy) void (^pressed)(void);

- (void)setTitle:(NSString *)title sizeText:(NSString *)sizeText enabled:(bool)enabled;

@end
