#import "TGModernConversationTitlePanel.h"

@class TGGroupCallSummary;

@interface TGGroupCallTitlePanel : TGModernConversationTitlePanel

@property (nonatomic, copy) void (^joinPressed)(void);

- (void)setSummary:(TGGroupCallSummary *)summary;

@end
