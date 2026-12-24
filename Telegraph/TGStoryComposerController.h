#import "TGCollectionMenuController.h"

@class AVAsset;
@class TGVideoEditAdjustments;
@class TGStoryItem;

@interface TGStoryComposerController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(NSArray *stories);
@property (nonatomic, strong) NSArray *stickers;
@property (nonatomic, copy) void (^editCompletion)(NSArray *stories, bool changed);

- (instancetype)initWithImage:(UIImage *)image;
- (instancetype)initWithVideoPath:(NSString *)videoPath previewImage:(UIImage *)previewImage;
- (instancetype)initWithVideoAsset:(AVAsset *)videoAsset adjustments:(TGVideoEditAdjustments *)adjustments previewImage:(UIImage *)previewImage;
- (instancetype)initForEditingStory:(TGStoryItem *)story previewImage:(UIImage *)previewImage;

+ (void)presentFromController:(UIViewController *)controller completion:(void (^)(NSArray *stories))completion;

@end
