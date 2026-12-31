#import "TGCollectionMenuController.h"

NSArray *TGPaidMessagesPriceSteps(int64_t maxStars, bool allowFree, int64_t current);

@interface TGPaidMessagesSettingsController : TGCollectionMenuController

@property (nonatomic, copy) void (^settingsChanged)(bool enabled, int64_t stars);

- (instancetype)initWithChannelId:(int64_t)channelId broadcast:(bool)broadcast enabled:(bool)enabled stars:(int64_t)stars;

@end
