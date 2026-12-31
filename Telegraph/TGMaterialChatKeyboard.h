#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGBotReplyMarkup;
@class TGBotReplyMarkupButton;
@class TGCustomEmojiItem;
@class TGPresentation;

typedef enum {
    TGMaterialChatKeyboardModeNone,
    TGMaterialChatKeyboardModeStickers,
    TGMaterialChatKeyboardModeCommands
} TGMaterialChatKeyboardMode;

@interface TGMaterialChatKeyboard : NSObject

@property (nonatomic, readonly) TGMaterialChatKeyboardMode mode;
@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic) UIEdgeInsets safeAreaInset;
@property (nonatomic) CGFloat maximumHeight;
@property (nonatomic, copy) void (^heightChanged)(void);
@property (nonatomic, copy) void (^documentSelected)(TGDocumentMediaAttachment *document, bool animation);
@property (nonatomic, copy) void (^emojiSelected)(TGCustomEmojiItem *item);
@property (nonatomic, copy) void (^commandActivated)(TGBotReplyMarkupButton *button, int32_t messageId);

- (instancetype)initWithHostController:(TGViewController *)hostController;

- (CGFloat)height;
- (void)showStickers;
- (void)showCommandsWithReplyMarkup:(TGBotReplyMarkup *)replyMarkup;
- (void)hide;
- (void)layoutInBounds:(CGRect)bounds;

@end
