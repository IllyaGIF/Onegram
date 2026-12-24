/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGModernConversationItem.h"

#ifdef __cplusplus
extern "C" {
#endif
    
extern int64_t TGMessageModernConversationItemLocalUserId;

#ifdef __cplusplus
}
#endif

@class TGMessage;
@class TGUser;
@class TGModernViewContext;

@interface TGMessageModernConversationItem : TGModernConversationItem <NSCopying>
{
    @public TGMessage *_message;
    TGUser *_author;
    NSArray *_additionalUsers;
    NSArray *_additionalConversations;
    int32_t _additionalDate;
    bool _byAdmin;
    
    TGMessageGroupPositionFlags _positionFlags;
    
    bool _mediaAvailabilityStatus;
    bool _automaticMediaDownloadChecked;
}

- (instancetype)initWithMessage:(TGMessage *)message context:(TGModernViewContext *)context;
- (id)deepCopy;

- (TGModernViewModel *)viewModelForContainerSize:(CGSize)containerSize viewStorage:(TGModernViewStorage *)viewStorage;

- (void)updateAssets;
- (void)refreshMetrics;
- (void)updateSearchText:(bool)animated;
- (void)updateMessage:(TGMessage *)message fromMessage:(TGMessage *)fromMessage viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated;
- (void)updateMediaVisibility;
- (void)updateMessageAttributes;
- (void)updateMessageVisibility;
- (void)updateMessageFocus;
- (void)updateEditingState:(TGModernViewStorage *)viewStorage animationDelay:(NSTimeInterval)animationDelay;
- (void)imageDataInvalidated:(NSString *)imageUrl;
- (void)setTemporaryHighlighted:(bool)temporaryHighlighted viewStorage:(TGModernViewStorage *)viewStorage;
- (void)clearHighlights;

- (id)currentAuthorPeer;
- (bool)isFeedItem;

- (bool)isExpiredLiveLocation;

- (CGRect)effectiveContentFrame;
- (CGRect)fullContentFrame;

- (TGMessageGroupedLayout *)groupedLayout;
- (bool)hasValidLayoutForContainerWidth:(CGFloat)containerWidth height:(CGFloat)height;
- (void)setGroupedMediaOffsetX:(CGFloat)x y:(CGFloat)y;
- (CGFloat)groupedMediaOffsetX;
- (CGFloat)groupedMediaOffsetY;
- (bool)groupedHeaderVisible;
- (bool)groupedTopCornersHidden;
- (UIView *)referenceViewForImageTransition;

- (void)collectBoundModelViewFramesRecursively:(NSMutableDictionary *)dict;
- (void)collectBoundModelViewFramesRecursively:(NSMutableDictionary *)dict ifPresentInDict:(NSMutableDictionary *)anotherDict;
- (void)restoreBoundModelViewFramesRecursively:(NSMutableDictionary *)dict;

- (void)setExplicitReplyPanOffset:(CGFloat)replyPanOffset ended:(bool)ended;
- (void)updateReplySwipeInteraction:(TGModernViewStorage *)viewStorage ended:(bool)ended;
- (void)updateTimeDrawerOffset:(CGFloat)offset ended:(bool)ended;
- (int)deliveryStatusFlags;

- (void)_updateLiveLocationExpiration;

@end
