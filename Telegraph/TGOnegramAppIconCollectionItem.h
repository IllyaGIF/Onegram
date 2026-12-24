#import "TGCollectionItem.h"

@class TGOnegramAppIcon;

@interface TGOnegramAppIconCollectionItem : TGCollectionItem

@property (nonatomic, strong, readonly) NSArray *icons;
@property (nonatomic, strong) NSString *selectedIdentifier;
@property (nonatomic, copy) void (^pressed)(TGOnegramAppIcon *icon);

- (instancetype)initWithIcons:(NSArray *)icons;

@end
