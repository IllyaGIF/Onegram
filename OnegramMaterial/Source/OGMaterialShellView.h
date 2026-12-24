#import "OGMaterial.h"

@interface OGMaterialShellView : UIView <OGMaterialShell>

@property (nonatomic, unsafe_unretained) id<OGMaterialShellDelegate> delegate;

- (instancetype)initWithFrame:(CGRect)frame component:(NSString *)component lists:(NSDictionary *)lists;

@end
