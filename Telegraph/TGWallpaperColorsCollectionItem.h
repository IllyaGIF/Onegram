#import "TGCollectionItem.h"

@interface TGWallpaperColorsCollectionItem : TGCollectionItem

@property (nonatomic, copy) void (^colorPressed)(NSUInteger index);
@property (nonatomic, copy) void (^addPressed)(void);
@property (nonatomic, copy) void (^removePressed)(void);

- (void)setColors:(NSArray *)colors selectedIndex:(NSUInteger)selectedIndex maximumCount:(NSUInteger)maximumCount;

@end
