#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGGenericModernConversationCompanion;

extern NSString *const TGMaterialChatMediaStatePlay;
extern NSString *const TGMaterialChatMediaStatePause;
extern NSString *const TGMaterialChatMediaStateDownload;
extern NSString *const TGMaterialChatMediaStateLoading;

@interface TGMaterialChatMedia : NSObject

@property (nonatomic, copy) void (^statesChanged)(void);

- (instancetype)initWithPeerId:(int64_t)peerId hostController:(TGViewController *)hostController;

- (NSString *)stateForMessage:(TGMessage *)message companion:(TGGenericModernConversationCompanion *)companion;
- (NSString *)subtitleForMessage:(TGMessage *)message;
+ (TGMediaAttachment *)roundVideoInMessage:(TGMessage *)message;
- (bool)openMessage:(TGMessage *)message inMessages:(NSArray *)messages companion:(TGGenericModernConversationCompanion *)companion sourceRect:(CGRect)sourceRect;

@end
