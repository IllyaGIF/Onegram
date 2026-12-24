#import "TGModernConversationTitlePanel.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"

@class TGMessage;

@interface TGPinnedMessageTitlePanel : TGModernConversationTitlePanel

@property (nonatomic, readonly) TGMessage *message;
@property (nonatomic) bool joinsPreviousHeader;
@property (nonatomic) bool compactHeader;
@property (nonatomic, copy) void (^compactHeaderActivated)();
@property (nonatomic, copy) void (^dismiss)();
@property (nonatomic, copy) void (^tapped)();

- (instancetype)initWithMessage:(TGMessage *)message;

- (void)updateMessage:(TGMessage *)message;
- (void)showPinnedTotal:(NSUInteger)total;

@end

@interface TGPinnedMessagesSheetHeaderView : TGMenuSheetItemView

- (instancetype)initWithTotalCount:(NSUInteger)totalCount;

@end

@interface TGPinnedMessageSheetRowView : TGMenuSheetButtonItemView

- (instancetype)initWithSnippet:(NSString *)snippet number:(NSUInteger)number selectionHandler:(void (^)(void))selectionHandler;

@end
