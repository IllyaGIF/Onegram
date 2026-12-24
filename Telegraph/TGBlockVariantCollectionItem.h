#import "TGVariantCollectionItem.h"

@interface TGBlockVariantCollectionItem : TGVariantCollectionItem

@property (nonatomic, copy) void (^selected)(void);

- (instancetype)initWithTitle:(NSString *)title variant:(NSString *)variant selected:(void (^)(void))selected;

@end
