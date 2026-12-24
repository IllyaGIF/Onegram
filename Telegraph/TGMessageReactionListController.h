#import "TGCollectionMenuController.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

@class TGMessage;

@interface TGMessageReactionListController : TGCollectionMenuController <ASWatcher>

@property (nonatomic, strong) ASHandle *actionHandle;

+ (bool)canViewReactionListForMessage:(TGMessage *)message peerId:(int64_t)peerId;
+ (bool)canViewReadParticipantsForMessage:(TGMessage *)message peerId:(int64_t)peerId messageRead:(bool)messageRead;
+ (void)presentForMessage:(TGMessage *)message peerId:(int64_t)peerId reaction:(NSString *)reaction messageRead:(bool)messageRead parentController:(UIViewController *)parentController;

- (instancetype)initWithPeerId:(int64_t)peerId message:(TGMessage *)message reaction:(NSString *)reaction includesReactions:(bool)includesReactions includesReadParticipants:(bool)includesReadParticipants;

@end
