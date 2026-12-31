#import "TGCollectionItem.h"

@interface TGDialogFilterCategoryCollectionItem : TGCollectionItem

@property (nonatomic, readonly) int32_t category;
@property (nonatomic, strong, readonly) NSString *iconName;
@property (nonatomic) bool displayCheck;
@property (nonatomic) bool checkIsOn;
@property (nonatomic) bool canDelete;

@property (nonatomic, copy) void (^pressed)(void);
@property (nonatomic, copy) void (^deletePressed)(void);

- (instancetype)initWithCategory:(int32_t)category;
- (instancetype)initWithTitle:(NSString *)title icon:(UIImage *)icon iconName:(NSString *)iconName;

- (NSString *)displayTitle;

@end
