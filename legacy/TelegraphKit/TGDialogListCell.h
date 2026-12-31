#import <UIKit/UIKit.h>

#import "../../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDialogListCellAssetsSource.h"

#import "../../submodules/LegacyComponents/LegacyComponents/ASWatcher.h"

@class TGDatabaseMessageDraft;
@class TGPresentation;

@interface TGDialogListCell : UITableViewCell

@property (nonatomic, strong) id<TGDialogListCellAssetsSource> assetsSource;

@property (nonatomic, copy) void (^deleteConversation)(int64_t);
@property (nonatomic, copy) void (^toggleMuteConversation)(int64_t, bool);
@property (nonatomic, copy) void (^togglePinConversation)(int64_t, bool);
@property (nonatomic, copy) void (^toggleGroupConversation)(int64_t, bool);
@property (nonatomic, copy) void (^toggleReadConversation)(int64_t, bool);
@property (nonatomic, copy) void (^archiveToggleHandler)(int64_t, bool);
@property (nonatomic, copy) void (^openCommunity)(int64_t);
@property (nonatomic, copy) void (^openStories)(int64_t);
@property (nonatomic) int storyRingState;

@property (nonatomic, strong) ASHandle *watcherHandle;

@property (nonatomic, strong) TGPresentation *presentation;

@property (nonatomic) intptr_t reuseTag;
@property (nonatomic, strong) TGConversation *preparedConversation;
@property (nonatomic) int64_t conversationId;

@property (nonatomic, strong) NSString *titleText;
@property (nonatomic, strong) NSString *messageText;
@property (nonatomic) bool rawText;
@property (nonatomic, strong) NSArray *messageAttachments;
@property (nonatomic, strong) NSString *caption;
@property (nonatomic, strong) NSDictionary *users;
@property (nonatomic, strong) NSDictionary *preparedPreview;

@property (nonatomic, strong) NSArray *titleLetters;
@property (nonatomic, strong) UIColor *titleColor;

@property (nonatomic) NSTimeInterval date;
@property (nonatomic) bool outgoing;
@property (nonatomic) bool unread;
@property (nonatomic) bool pinnedToTop;
@property (nonatomic) bool belongsToArchive;
@property (nonatomic) bool isAd;
@property (nonatomic) bool groupedInFeed;
@property (nonatomic) TGMessageDeliveryState deliveryState;
@property (nonatomic) int unreadCount;
@property (nonatomic) int serviceUnreadCount;
@property (nonatomic) int unreadMentionCount;
@property (nonatomic) bool unreadMark;

@property (nonatomic, strong) NSString *avatarUrl;
@property (nonatomic, strong) NSData *avatarFileReference;
@property (nonatomic) bool isOnline;
@property (nonatomic, strong) NSString *statusText;

@property (nonatomic) bool isMuted;

@property (nonatomic) bool isGroupChat;
@property (nonatomic) int groupChatAvatarCount;
@property (nonatomic, strong) NSArray *groupChatAvatarUrls;

@property (nonatomic) bool isEncrypted;
@property (nonatomic) int encryptionStatus;
@property (nonatomic) int64_t encryptedUserId;
@property (nonatomic) bool encryptionOutgoing;
@property (nonatomic) NSString *encryptionFirstName;

@property (nonatomic) NSString *authorName;
@property (nonatomic) bool authorIsSelf;

@property (nonatomic) NSString *typingString;

@property (nonatomic) bool enableEditing;

@property (nonatomic) bool isBroadcast;
@property (nonatomic) bool isChannel;
@property (nonatomic) bool isChannelGroup;
@property (nonatomic) int64_t linkedCommunityId;

@property (nonatomic) bool isVerified;
@property (nonatomic) bool hasPremium;
@property (nonatomic) int64_t emojiStatusId;
@property (nonatomic) bool hasExplicitContent;

@property (nonatomic) bool isLastCell;

- (void)setIsFirstCard:(bool)isFirstCard isLastCard:(bool)isLastCard;
@property (nonatomic) bool disableActions;

@property (nonatomic) int isSavedMessages;
@property (nonatomic) bool usesRootSavedMessagesAvatar;

@property (nonatomic) bool isFeed;
@property (nonatomic, strong) NSArray *feedChatIds;
@property (nonatomic, strong) NSArray *feedChatTitles;
@property (nonatomic, strong) NSArray *feedAvatarUrls;

@property (nonatomic) bool isFeedChannels;

@property (nonatomic, strong) TGDatabaseMessageDraft *draft;

@property (nonatomic, copy) NSArray *folderTags;

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier assetsSource:(id<TGDialogListCellAssetsSource>)assetsSource;

+ (CGFloat)communityContentInsetForContainerWidth:(CGFloat)containerWidth;
+ (CGFloat)conversationRowHeight;
+ (CGFloat)avatarDiameter;
+ (CGFloat)separatorLeadingInset;
+ (void)prewarmAvatarImage:(UIImage *)image;
+ (void)prewarmPlaceholderAvatarForPeerId:(int64_t)peerId user:(bool)user titleLetters:(NSArray *)titleLetters title:(NSString *)title;

+ (NSString *)dateTextForDate:(int)date relativeToDate:(int)currentDate;
+ (void)prewarmTitleText:(NSString *)titleText messageText:(NSString *)messageText authorName:(NSString *)authorName statusText:(NSString *)statusText width:(CGFloat)width presentation:(TGPresentation *)presentation unread:(bool)unread unreadCount:(int)unreadCount serviceUnreadCount:(int)serviceUnreadCount unreadMark:(bool)unreadMark unreadMentionCount:(int)unreadMentionCount pinned:(bool)pinned muted:(bool)muted verified:(bool)verified premium:(bool)premium emojiStatus:(bool)emojiStatus deliveryState:(TGMessageDeliveryState)deliveryState dateText:(NSString *)dateText encrypted:(bool)encrypted groupIcon:(bool)groupIcon showsDeliveryStatus:(bool)showsDeliveryStatus branded:(bool)branded classic:(bool)classic;
+ (NSDictionary *)preparedPreviewForConversationId:(int64_t)conversationId messageText:(NSString *)messageText attachments:(NSArray *)attachments isSavedMessages:(int)isSavedMessages isGroupChat:(bool)isGroupChat isChannel:(bool)isChannel isChannelGroup:(bool)isChannelGroup isEncrypted:(bool)isEncrypted encryptionStatus:(int)encryptionStatus encryptionOutgoing:(bool)encryptionOutgoing encryptionFirstName:(NSString *)encryptionFirstName;

- (void)collectCachedPhotos:(NSMutableDictionary *)dict;

- (void)setTypingString:(NSString *)typingString animated:(bool)animated;
- (void)restartAnimations:(bool)force;
- (void)stopAnimations;

- (void)resetView:(bool)keepState;
- (UIColor *)preferredBackgroundColor;

- (void)dismissEditingControls:(bool)animated;

- (bool)showingDeleteConfirmationButton;

- (bool)isEditingControlsTracking;
- (bool)isEditingControlsExpanded;
- (bool)isEditingControlsExpandedToLeft;
- (void)setEditingConrolsExpanded:(bool)expanded animated:(bool)animated;
- (void)setEditingConrolsExpanded:(bool)expanded toLeft:(bool)toLeft animated:(bool)animated;
- (void)setSwipeActionsEnabled:(bool)enabled;
- (void)setSelectionControlVisible:(bool)visible selected:(bool)selected reorderable:(bool)reorderable animated:(bool)animated;
- (void)setFastScrolling:(bool)fastScrolling;
- (void)resumeDeferredContent;
- (bool)performPreparationStep;
- (NSString *)diagnosticState;

- (void)animateHighlight;

- (void)resetLocalization;

- (UIView *)avatarSnapshotView;
- (CGRect)avatarFrame;
- (CGRect)textContentFrame;
- (CGRect)avatarContentFrame;
- (CGRect)pluginDecorationAvatarRect;
- (CGRect)pluginDecorationNameRect;
- (void)setPluginDecorationNameColor:(UIColor *)color gradient:(NSArray *)gradient;
- (void)setPluginDecorationNameFont:(UIFont *)font glow:(NSDictionary *)glow shadow:(NSDictionary *)shadow;
- (UIFont *)pluginDecorationBaseNameFont;
- (void)setPluginDecorationBadgeBackgroundActive:(bool)active;
- (UIView *)pluginDecorationAvatarView;
- (void)setPluginDecorationEmojiVisible:(bool)visible;
- (void)setPluginDecorationAccessoryWidth:(CGFloat)width;

@end
