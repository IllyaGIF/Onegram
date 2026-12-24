#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@interface TGStarGiftsGridController : TGViewController

@property (nonatomic, copy) void (^giftsChanged)(void);
@property (nonatomic, copy) void (^selectionCompleted)(NSArray *gifts);

- (instancetype)initWithPeerId:(int64_t)peerId canManage:(bool)canManage;
- (instancetype)initForSelectionWithPeerId:(int64_t)peerId collectionId:(int32_t)collectionId title:(NSString *)title doneTitle:(NSString *)doneTitle;

@end
