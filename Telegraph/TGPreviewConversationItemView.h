#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetItemView.h"

@class TGModernConversationController;

@interface TGPreviewConversationItemView : TGMenuSheetItemView

@property (nonatomic, copy) void (^pressed)(void);

- (instancetype)initWithConversationController:(UIViewController *)controller;

@end
