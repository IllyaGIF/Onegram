#import "TGCollectionItem.h"

@interface TGCloudToneCollectionItem : TGCollectionItem

@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic) bool isChecked;
@property (nonatomic, copy) void (^selected)(TGCloudToneCollectionItem *item);
@property (nonatomic, copy) void (^requestDelete)(TGCloudToneCollectionItem *item);

- (instancetype)initWithTitle:(NSString *)title;

@end
