#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface TGChatCalendarController : TGViewController

@property (nonatomic, copy) void (^daySelected)(int32_t startTimestamp, int32_t mediaMessageId);
@property (nonatomic, copy) void (^rangeDeletionRequested)(int32_t minTimestamp, int32_t maxTimestamp, int32_t dayCount, bool forEveryone);

- (instancetype)initWithPeerId:(int64_t)peerId initialTimestamp:(int32_t)initialTimestamp;

@end
