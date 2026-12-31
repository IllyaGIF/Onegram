#import "TGViewController.h"

@class AVAsset;
@class TGMediaAsset;
@class TGVideoEditAdjustments;

typedef void (^TGVideoAvatarCompletion)(UIImage *coverImage, AVAsset *videoAsset, TGVideoEditAdjustments *adjustments, NSTimeInterval coverPosition);

@interface TGVideoAvatarEditorController : TGViewController

@property (nonatomic, copy) TGVideoAvatarCompletion completion;
@property (nonatomic, copy) NSString *coverPrompt;

+ (bool)isAvailable;
- (instancetype)initWithContext:(id<LegacyComponentsContext>)context asset:(TGMediaAsset *)asset;

@end
