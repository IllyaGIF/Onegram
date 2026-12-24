#import <UIKit/UIKit.h>

@class OGExtensionPeer;

@interface OGSharePeerCell : UICollectionViewCell

@property (nonatomic, strong) OGExtensionPeer *peer;

- (void)setChecked:(bool)checked animated:(bool)animated;

@end
