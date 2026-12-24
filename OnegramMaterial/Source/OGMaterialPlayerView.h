#import "OGMaterial.h"

@interface OGMaterialPlayerView : UIView <OGMaterialPlayer>

@property (nonatomic, unsafe_unretained) id<OGMaterialPlayerDelegate> delegate;

@end
