#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class AVAsset;
@class TGVideoEditAdjustments;

@interface TGProfileVideoCropController : TGViewController

- (instancetype)initWithAsset:(AVAsset *)asset completion:(void (^)(TGVideoEditAdjustments *adjustments))completion;

+ (bool)canCropAsset:(AVAsset *)asset;

@end
