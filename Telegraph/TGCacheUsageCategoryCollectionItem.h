#import "TGCollectionItem.h"

#import <UIKit/UIKit.h>

@interface TGCacheUsageCategoryCollectionItem : TGCollectionItem

@property (nonatomic, readonly) NSInteger type;
@property (nonatomic, readonly) bool checked;
@property (nonatomic, copy) void (^toggled)(TGCacheUsageCategoryCollectionItem *item);

- (instancetype)initWithType:(NSInteger)type title:(NSString *)title color:(UIColor *)color sizeText:(NSString *)sizeText percentText:(NSString *)percentText checked:(bool)checked;

@end
