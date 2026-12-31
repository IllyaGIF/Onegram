/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGModernViewModel.h"

@class TGUser;
@class TGMessage;
@class TGModernViewContext;
@class TGConversation;
@class TGMessageGroupedLayout;
@class TGModernLetteredAvatarViewModel;
@class TGMessageViewModel;
@class TGMessageViewModelReference;

typedef struct {
    CGFloat topInset;
    CGFloat bottomInset;
    CGFloat topInsetCollapsed;
    CGFloat bottomInsetCollapsed;
    CGFloat leftInset;
    CGFloat rightInset;
    
    CGFloat leftImageInset;
    CGFloat rightImageInset;
    
    CGFloat avatarInset;
    
    CGFloat textFontSize;
    CGFloat textBubblePaddingTop;
    CGFloat textBubblePaddingBottom;
    CGFloat textBubbleTextOffsetTop;
    
    CGFloat topPostInset;
    CGFloat bottomPostInset;
} TGMessageViewModelLayoutConstants;

typedef struct {
    CGPoint dateOrigin;
    CGPoint firstCheckOrigin;
    CGPoint secondCheckOrigin;
    CGPoint progressOrigin;
} TGMaterialMessageStatusLayout;

#ifdef __cplusplus
extern "C" {
#endif
    
void TGMessageViewModelLayoutSetPreferredTextFontSize(CGFloat fontSize);
const TGMessageViewModelLayoutConstants *TGGetMessageViewModelLayoutConstants();
CGFloat TGMessageDesktopScale(void);
CGFloat TGMessageDesktopMetric(CGFloat desktopPixels);
CGFloat TGMessageFontScale(void);
CGFloat TGMessageAvatarSide(void);
CGFloat TGMessageAvatarOffset(void);
CGFloat TGMessageUnsentButtonOffset(void);
CGRect TGMessageUnsentButtonFrame(CGRect frame, CGRect contentFrame);
CGFloat TGMessageFontPointSize(CGFloat points);
CGFloat TGMessageFontMetric(CGFloat points);
TGMaterialMessageStatusLayout TGMaterialMessageStatusLayoutMake(CGRect bubbleFrame, bool outgoing, bool reservesChecks, CGSize dateSize, CGFloat dateCapHeight, CGFloat bottomOffset);
void TGUpdateMessageViewModelLayoutConstants(CGFloat baseFontPointSize);
bool TGMessageViewModelShouldDisplayConversationAvatar(TGConversation *author, TGModernViewContext *context);
    
#ifdef __cplusplus
}
#endif

@class TGClassicMessageInfoModel;

@interface TGMessageViewModelReference : NSObject
{
    NSCondition *_condition;
    __weak TGMessageViewModel *_value;
    NSUInteger _activeCallbacks;
}
- (void)setValue:(TGMessageViewModel *)value;
- (void)withValue:(void (^)(void *value))block;
- (void)invalidate;
@end

@interface TGMessageViewModel : TGModernViewModel <UIGestureRecognizerDelegate>
{
    TGModernViewContext *_context;
    TGMessageViewModelReference *_lifetimeReference;
    id _authorPeer;
    
    int32_t _mid;
    int64_t _groupedId;
    int64_t _authorPeerId;
    
    TGModernLetteredAvatarViewModel *_avatarModel;
    TGClassicMessageInfoModel *_telegramInfoModel;
    TGMessage *_telegramInfoMessage;
    
    bool _incomingAppearance;
    int _collapseFlags;
    int _positionFlags;
    TGMessageGroupedLayout *_groupedLayout;
    CGFloat _groupedMediaOffsetX;
    CGFloat _groupedMediaOffsetY;
    bool _editing;
    
    bool _needsEditingCheckButton;
    bool _editingCheckButtonGrowTransition;
    
    UIPanGestureRecognizer *_replyPanGestureRecognizer;
    CGFloat _replyPanOffset;
}

@property (nonatomic) bool needsRelativeBoundsUpdates;
@property (nonatomic) bool needsAvatar;
@property (nonatomic) CGFloat avatarOffset;
@property (nonatomic) bool senderIsAdmin;

@property (nonatomic) int collapseFlags;
@property (nonatomic) int positionFlags;
@property (nonatomic) TGMessageGroupedLayout *groupedLayout;

- (void)setGroupedMediaOffsetX:(CGFloat)x y:(CGFloat)y;
- (CGFloat)groupedMediaOffsetX;
- (CGFloat)groupedMediaOffsetY;
- (bool)groupedHeaderVisible;
- (bool)groupedTopCornersHidden;

@property (nonatomic, readonly) CGRect editingCheckButtonFrame;
@property (nonatomic, readonly) CGRect editingCheckAreaFrame;

@property (nonatomic, copy, readonly) bool (^pointInside)(CGPoint point);

- (instancetype)initWithAuthorPeer:(id)authorPeer context:(TGModernViewContext *)context;
- (bool)isAuthoredByCurrentChannel;
- (TGMessageViewModelReference *)lifetimeReference;
- (void)invalidateLifetimeReference;

- (void)setAuthorAvatarUrl:(NSString *)authorAvatarUrl groupId:(int64_t)groupId;
- (void)setAuthorAvatarUrl:(NSString *)authorAvatarUrl;
- (void)setAuthorNameColor:(UIColor *)authorNameColor;
- (void)setAuthorSignature:(NSString *)authorSignature;

- (bool)setDiscussionCommentsEnabled:(bool)enabled count:(int32_t)count channelId:(int64_t)channelId recentRepliers:(NSArray *)recentRepliers messageId:(int32_t)messageId;

- (CGFloat)senderNameHeight;

- (void)createTelegramInfoForMessage:(TGMessage *)message;
- (void)addTelegramInfoSubmodels;
- (TGMessage *)telegramInfoMessage;
- (bool)concealsTelegramInfo;
- (void)updateTelegramInfo;
- (void)layoutTelegramInfoBesideFrame:(CGRect)frame containerWidth:(CGFloat)containerWidth actionButtonModel:(TGModernViewModel *)actionButtonModel;

- (CGFloat)discussionCommentsFooterHeight;
- (CGFloat)discussionCommentsFooterMinimumWidth;
- (bool)discussionCommentsFooterIntegratedInBubble;
- (CGRect)discussionCommentsBubbleFrame;
- (bool)brandedCommentsFooterTop:(CGFloat *)footerTop bubbleFrame:(CGRect)bubbleFrame;
- (bool)brandedCommentsCountRight:(CGFloat *)countRight bubbleFrame:(CGRect)bubbleFrame;

- (void)updateAssets;
- (void)refreshMetrics;
- (void)updateSearchText:(bool)animated;
- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated;
- (void)relativeBoundsUpdated:(CGRect)bounds;
- (void)imageDataInvalidated:(NSString *)imageUrl;
- (CGRect)effectiveContentFrame;
- (CGRect)fullContentFrame;
- (UIView *)referenceViewForImageTransition;
- (void)setTemporaryHighlighted:(bool)temporaryHighlighted viewStorage:(TGModernViewStorage *)viewStorage;
- (void)clearHighlights;

- (void)updateProgress:(bool)progressVisible progress:(float)progress viewStorage:(TGModernViewStorage *)viewStorage animated:(bool)animated;
- (void)updateMediaAvailability:(bool)mediaIsAvailable viewStorage:(TGModernViewStorage *)viewStorage delayDisplay:(bool)delayDisplay;
- (void)updateMediaVisibility;
- (void)updateMessageFocus;
- (void)updateMessageVisibility;
- (void)updateMessageAttributes;
- (void)prepareForAsynchronousContentDrawing;
- (TGModernLetteredAvatarViewModel *)conversationAvatarModel;
- (void)updateEditingState:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage animationDelay:(NSTimeInterval)animationDelay;
- (void)updateInlineMediaContext;
- (void)updateAnimationsEnabled;
- (void)stopInlineMedia:(int32_t)excludeMid;
- (void)resumeInlineMedia;
- (void)activateDeferredInlineMedia;

- (void)updateReplySwipeInteraction:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage ended:(bool)ended;
- (void)setExplicitReplyPanOffset:(CGFloat)replyPanOffset ended:(bool)ended;
- (void)updateTimeDrawerOffset:(CGFloat)offset text:(NSString *)text container:(UIView *)container ended:(bool)ended;

- (NSString *)linkAtPoint:(CGPoint)point;
- (bool)isPreviewableAtPoint:(CGPoint)point;

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition;

@end
