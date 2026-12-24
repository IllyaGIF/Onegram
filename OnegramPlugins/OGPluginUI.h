#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>

@class TGItemMenuSheetPreviewView;
@class TGDocumentMediaAttachment;

typedef NS_ENUM(NSInteger, OGPluginUIConversationPhase)
{
    OGPluginUIConversationPhaseCreate = 0,
    OGPluginUIConversationPhaseResume = 1,
    OGPluginUIConversationPhaseVisible = 2,
    OGPluginUIConversationPhasePause = 3,
    OGPluginUIConversationPhaseHidden = 4,
    OGPluginUIConversationPhaseDestroy = 5
};

typedef NS_OPTIONS(uint32_t, OGPluginUIInterest)
{
    OGPluginUIInterestMessageCells = 1 << 0,
    OGPluginUIInterestProfile = 1 << 1,
    OGPluginUIInterestSettings = 1 << 2,
    OGPluginUIInterestConversation = 1 << 3,
    OGPluginUIInterestBrowser = 1 << 4,
    OGPluginUIInterestSendMessages = 1 << 5,
    OGPluginUIInterestSDKInput = 1 << 6,
    OGPluginUIInterestSDKProfile = 1 << 7,
    OGPluginUIInterestSDKDialog = 1 << 8,
    OGPluginUIInterestServiceMessages = 1 << 9,
    OGPluginUIInterestFloating = 1 << 10,
    OGPluginUIInterestSDKPlayer = 1 << 11,
    OGPluginUIInterestSDKProfileAction = 1 << 12,
    OGPluginUIInterestSDKChatListSurfaces = 1 << 13,
    OGPluginUIInterestSDKPlayerSpectrum = 1 << 14,
    OGPluginUIInterestCompatInput = 1 << 15,
    OGPluginUIInterestSDKProfileEdit = 1 << 16,
    OGPluginUIInterestGiftSheets = 1 << 17,
    OGPluginUIInterestDialogs = 1 << 18,
    OGPluginUIInterestChatHeader = 1 << 19,
    OGPluginUIInterestPlayback = 1 << 20,
    OGPluginUIInterestPlayerMenu = 1 << 21,
    OGPluginUIInterestIntent = 1 << 22,
    OGPluginUIInterestNotifications = 1 << 23,
    OGPluginUIInterestInputPanel = 1 << 24,
    OGPluginUIInterestTranslation = 1 << 25,
    OGPluginUIInterestCalls = 1 << 26,
    OGPluginUIInterestDocuments = 1 << 27,
    OGPluginUIInterestSelection = 1 << 28,
    OGPluginUIInterestInputLines = 1 << 29,
    OGPluginUIInterestPreviewMenu = 1 << 30
};

typedef NS_OPTIONS(uint32_t, OGPluginUIMessageCollapse)
{
    OGPluginUIMessageCollapseTop = 1 << 0,
    OGPluginUIMessageCollapseBottom = 1 << 1
};

typedef struct
{
    CGFloat alpha;
    bool hidden;
    CGFloat translationX;
    CGFloat translationY;
    CGFloat scaleX;
    CGFloat scaleY;
    CGFloat height;
} OGPluginUIMessageCellState;

FOUNDATION_EXPORT NSString *const OGPluginUIPayloadCellKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadMessageKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadMessageIdKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadIndexKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadCollapseKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadFrameKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadHeightKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadContentFrameKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadFirstInChatKey;
FOUNDATION_EXPORT NSString *const OGPluginUIPayloadLastInChatListKey;

@protocol OGPluginUIOverlayHost <NSObject>

- (UIView *)pluginUIOverlayContainer;

@end

@protocol OGPluginUIProfileHost <OGPluginUIOverlayHost>

- (int64_t)pluginUIProfilePeerId;

@end

@protocol OGPluginUISettingsHost <OGPluginUIOverlayHost>

- (bool)pluginUIOpenSettingsItem:(NSInteger)identifier;

@end

@protocol OGPluginUIConversationHost <OGPluginUIOverlayHost>

- (int64_t)pluginUIPeerId;
- (bool)pluginUIPreviewMode;
- (NSArray *)pluginUIMessages;
- (NSArray *)pluginUIVisibleMessageCells;
- (int32_t)pluginUIMessageIdForCell:(UIView *)cell;
- (CGRect)pluginUIInputFrame;
- (void)pluginUIApplyMessageCellState:(OGPluginUIMessageCellState)state toCell:(UIView *)cell;
- (void)pluginUIInvalidateItemLayout;
- (void)pluginUIScrollByX:(CGFloat)dx y:(CGFloat)dy animated:(bool)animated;
- (void)pluginUISetMessage:(int32_t)messageId peerId:(int64_t)peerId selected:(bool)selected;
- (void)pluginUILeaveSelection;
- (void)pluginUISearchText:(NSString *)text;
- (void)pluginUISetInputLineLimit:(int32_t)limit;

@end

@protocol OGPluginUIChatHeaderHost <OGPluginUIConversationHost>

- (NSString *)pluginUIHeaderStatus;
- (NSString *)pluginUIHeaderTypingStatus;
- (void)pluginUIApplyHeaderSubtitle:(NSString *)subtitle;
- (void)pluginUIOpenProfile;

@end

@protocol OGPluginUIDialogsHost <OGPluginUIOverlayHost>

- (bool)pluginUIDialogsOnlySelect;

@end

FOUNDATION_EXPORT bool OGPluginUIWants(OGPluginUIInterest interest);
FOUNDATION_EXPORT void OGPluginUIChatListSurfacesUpdate(UIViewController *controller, UITableView *tableView);
FOUNDATION_EXPORT void OGPluginUIChatListSurfacesVisibility(UIViewController *controller, BOOL visible);
FOUNDATION_EXPORT NSArray *OGPluginUIChatListSurfacesRightBarItems(UIViewController *controller, NSArray *original);
FOUNDATION_EXPORT CGFloat OGPluginUIChatListSurfacesSectionHeight(UIViewController *controller);
FOUNDATION_EXPORT UIView *OGPluginUIChatListSurfacesSectionView(UIViewController *controller, UIView *original, CGFloat originalHeight, CGFloat width);
FOUNDATION_EXPORT bool OGPluginUIConversationsEnabled(void);
FOUNDATION_EXPORT void OGPluginUIConversationEvent(UIViewController<OGPluginUIConversationHost> *controller, OGPluginUIConversationPhase phase, bool backward);
FOUNDATION_EXPORT void OGPluginUIMessageCellBind(UIViewController<OGPluginUIConversationHost> *controller, NSDictionary *payload);
FOUNDATION_EXPORT void OGPluginUIMessageCellUnbind(UIViewController<OGPluginUIConversationHost> *controller, UIView *cell);
FOUNDATION_EXPORT void OGPluginUIDialogCellBind(UIView *cell, UIViewController *controller, NSDictionary *dialog);
FOUNDATION_EXPORT void OGPluginUIDialogCellUnbind(UIView *cell);
FOUNDATION_EXPORT void OGPluginUIChatTagPressed(NSDictionary *tag);
FOUNDATION_EXPORT void OGPluginUIInputButtonPressed(UIViewController *controller, NSString *identifier);
FOUNDATION_EXPORT bool OGPluginUIMessageHeight(int64_t peerId, int32_t messageId, CGFloat *height);
FOUNDATION_EXPORT NSString *const OGPluginUIServiceMessageDidChangeNotification;
FOUNDATION_EXPORT bool OGPluginUIServiceMessageCandidate(NSString *text);
FOUNDATION_EXPORT NSDictionary *OGPluginUIServiceMessageDescription(int64_t peerId, int32_t messageId, NSString *text, bool outgoing, bool hasDocument);
FOUNDATION_EXPORT void OGPluginUIServiceMessageAction(int64_t peerId, int32_t messageId, NSString *text, bool outgoing, bool hasDocument, NSString *identifier);
FOUNDATION_EXPORT void OGPluginUISettingsEvent(UIViewController *controller, OGPluginUIConversationPhase phase);
FOUNDATION_EXPORT void OGPluginUIProfileEvent(UIViewController *controller, OGPluginUIConversationPhase phase);
FOUNDATION_EXPORT void OGPluginUIDialogsEvent(UIViewController *controller, OGPluginUIConversationPhase phase);
FOUNDATION_EXPORT void OGPluginUIChatHeaderUpdated(UIViewController<OGPluginUIChatHeaderHost> *controller);
FOUNDATION_EXPORT bool OGPluginUIChatHeaderAvatarPressed(UIViewController<OGPluginUIChatHeaderHost> *controller);
FOUNDATION_EXPORT void OGPluginUIProfileAction(UIViewController *controller, NSString *identifier, NSString *gesture, BOOL button);
FOUNDATION_EXPORT void OGPluginUIProfileEditEvent(UIViewController *controller, NSDictionary *event);
FOUNDATION_EXPORT void OGPluginUIBrowserLinkAsync(NSString *url, void (^completion)(NSDictionary *result));
FOUNDATION_EXPORT void OGPluginUIIntentAsync(NSString *url, void (^completion)(NSDictionary *result));
FOUNDATION_EXPORT void OGPluginUIPlaybackStartAsync(int32_t messageId, int64_t peerId, void (^completion)(bool allowed));
FOUNDATION_EXPORT void OGPluginUIPlayerMenuItemsAsync(void (^completion)(NSArray *items));
FOUNDATION_EXPORT void OGPluginUIPlayerMenuItemPressed(int32_t identifier);
FOUNDATION_EXPORT void OGPluginUIAttachPreviewMenu(TGItemMenuSheetPreviewView *previewView, TGDocumentMediaAttachment *gif);
FOUNDATION_EXPORT void OGPluginUINotificationAsync(id message, void (^completion)(bool allowed));
FOUNDATION_EXPORT void OGPluginUICallStartAsync(int64_t peerId, bool video, void (^completion)(bool allowed));
FOUNDATION_EXPORT void OGPluginUIDocumentOpenAsync(NSString *path, NSString *fileName, NSString *mimeType, int32_t messageId, int64_t peerId, void (^completion)(bool allowed));
FOUNDATION_EXPORT void OGPluginUIReplyMessageChanged(UIViewController *controller, id message, NSString *quoteText, int32_t quoteOffset);
FOUNDATION_EXPORT void OGPluginUIMessageSelectionChanged(UIViewController *controller, int32_t messageId, bool selected);
FOUNDATION_EXPORT void OGPluginUIMessageSelectionFinished(UIViewController *controller);
FOUNDATION_EXPORT void OGPluginUIInputLineLimitAsync(UIViewController *controller, int32_t limit, void (^completion)(int32_t limit));
FOUNDATION_EXPORT void OGPluginUIGiftRowsAsync(NSDictionary *gift, void (^completion)(NSArray *rows));
FOUNDATION_EXPORT void OGPluginUIGiftRowPressed(int32_t identifier);
FOUNDATION_EXPORT NSString *const OGPluginUIGiftSheetNotification;
FOUNDATION_EXPORT NSString *OGPluginUITranslateMessageAsync(id message, NSString *language, void (^completion)(NSDictionary *result, bool failed));
FOUNDATION_EXPORT void OGPluginUICancelTranslation(NSString *token);
FOUNDATION_EXPORT void OGPluginUIPlayerTrackChanged(NSString *key, NSString *title, NSString *artist, NSTimeInterval duration, bool voice);
FOUNDATION_EXPORT void OGPluginUIPlayerTrackChangedWithAudio(NSString *key, NSString *title, NSString *artist, NSTimeInterval duration, bool voice, NSString *audioPath);
FOUNDATION_EXPORT void OGPluginUIPlayerLyricsRequested(NSString *key, NSString *title, NSString *artist, NSTimeInterval duration);
FOUNDATION_EXPORT void OGPluginUIEmitCanvasEvent(NSDictionary *payload);

@interface OGPluginUIBridge : NSObject

+ (void)setInterestMask:(uint32_t)mask;
+ (void)setSynchronousMask:(uint32_t)mask changed:(uint32_t)changed;
+ (void)setChatListSurfaces:(NSArray *)surfaces;
+ (void)trackConversationController:(UIViewController *)controller;
+ (void)untrackConversationController:(UIViewController *)controller;
+ (int64_t)peerIdForConversationController:(UIViewController *)controller;
+ (NSArray *)messagesForConversationController:(UIViewController *)controller;
+ (NSArray *)visibleMessageCellsForConversationController:(UIViewController *)controller;
+ (NSArray *)inputFrameForConversationController:(UIViewController *)controller;
+ (void)updateInputText:(NSString *)text controller:(UIViewController *)controller;
+ (NSString *)inputTextSnapshotForController:(UIViewController *)controller;
+ (void)applyMessageCellState:(NSDictionary *)state toCell:(UIView *)cell controller:(UIViewController *)controller;
+ (bool)validateMessageCell:(UIView *)cell controller:(UIViewController *)controller generation:(NSNumber *)generation messageId:(int32_t)messageId;
+ (bool)validateDialogCell:(UIView *)cell generation:(NSNumber *)generation;
+ (bool)validateProfileController:(UIViewController *)controller generation:(NSNumber *)generation;
+ (void)scrollConversationController:(UIViewController *)controller byX:(CGFloat)dx y:(CGFloat)dy animated:(bool)animated;
+ (void)setMessage:(int32_t)messageId peerId:(int64_t)peerId selected:(bool)selected inConversationController:(UIViewController *)controller;
+ (void)leaveSelectionInConversationController:(UIViewController *)controller;
+ (void)searchText:(NSString *)text inConversationController:(UIViewController *)controller;
+ (void)setInputLineLimit:(int32_t)limit inConversationController:(UIViewController *)controller;
+ (void)updateGiftSheet:(NSString *)token rows:(NSArray *)rows;
+ (void)dismissGiftSheet:(NSString *)token;
+ (bool)openMemberRightsForPeerId:(int64_t)peerId userId:(int64_t)userId banned:(bool)banned;
+ (int64_t)peerIdForProfileController:(UIViewController *)controller;
+ (void)applyHeaderSubtitle:(NSString *)subtitle controller:(UIViewController *)controller;
+ (void)openProfileForConversationController:(UIViewController *)controller;
+ (void)finishTranslation:(NSString *)token result:(NSDictionary *)result;
+ (void)showQRCodeForText:(NSString *)text title:(NSString *)title inController:(UIViewController *)controller;
+ (void)installOverlayView:(UIView *)view inController:(UIViewController *)controller;
+ (UIView *)installFloatingScene:(NSDictionary *)description identifier:(NSString *)identifier size:(CGFloat)size offsetX:(CGFloat)x offsetY:(CGFloat)y inController:(UIViewController *)controller;
+ (UIView *)presentScene:(NSDictionary *)description identifier:(NSString *)identifier hint:(NSString *)hint inController:(UIViewController *)controller;

@end

#endif
