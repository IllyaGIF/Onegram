#import "TGCollectionItem.h"

@interface TGMaterialColorChoice : NSObject

@property (nonatomic, strong, readonly) UIImage *image;
@property (nonatomic, strong, readonly) NSString *title;

- (instancetype)initWithImage:(UIImage *)image title:(NSString *)title;

@end

@interface TGMaterialColorChoicesItem : TGCollectionItem

@property (nonatomic, copy) void (^choicePressed)(NSUInteger index);
@property (nonatomic, readonly) NSInteger selectedIndex;

+ (CGFloat)imageSide;

- (void)setChoices:(NSArray *)choices selectedIndex:(NSInteger)selectedIndex;

@end
