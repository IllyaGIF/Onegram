#import <Foundation/Foundation.h>

@class TGMessage;
@class TGMessageDiscussionContentProperty;

typedef enum {
    TGMessageGroupPositionNone = 0,
    TGMessageGroupPositionTop = 1 << 0,
    TGMessageGroupPositionBottom = 1 << 1,
    TGMessageGroupPositionLeft = 1 << 2,
    TGMessageGroupPositionRight = 1 << 3,
    TGMessageGroupPositionInside = 1 << 4,
    TGMessageGroupPositionUnknown = 1 << 16
} TGMessageGroupPositionFlags;

@interface TGMessageGroupedLayout : NSObject


@property (nonatomic, readonly) CGSize dimensions;
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly) bool documentGroup;
@property (nonatomic) CGFloat documentContentWidth;
@property (nonatomic, strong, readonly) TGMessage *statusMessage;
@property (nonatomic, readonly) int32_t leadMessageId;
@property (nonatomic, copy, readonly) NSString *groupCaption;
@property (nonatomic, copy, readonly) NSArray *groupCaptionLinks;
@property (nonatomic, copy, readonly) NSArray *groupCaptionCustomEmoji;
@property (nonatomic, readonly) int32_t captionOwnerMessageId;
@property (nonatomic, readonly) bool captionAboveMedia;
@property (nonatomic, copy, readonly) NSString *groupReactionText;
@property (nonatomic, copy, readonly) NSString *groupChosenReaction;
@property (nonatomic, strong, readonly) TGMessageDiscussionContentProperty *discussion;
@property (nonatomic, readonly) int32_t discussionMessageId;
@property (nonatomic) CGPoint mediaOrigin;
@property (nonatomic, readonly) bool hasMediaOrigin;
@property (nonatomic) bool headerVisible;
@property (nonatomic) bool topCornersHidden;

- (instancetype)initWithMessages:(NSArray *)messages larger:(bool)larger;

- (NSUInteger)revisionForMessageId:(int32_t)mid;
- (CGRect)frameForMessageId:(int32_t)mid;
- (TGMessageGroupPositionFlags)positionForMessageId:(int32_t)mid;
- (void)enumerateMessageFrames:(void (^)(int32_t, CGRect))enumerationBlock;

- (int32_t)messageIdForPosition:(TGMessageGroupPositionFlags)position;

- (TGMessageGroupedLayout *)groupedLayoutAfterMessageUpdate:(TGMessage *)message previousMessage:(TGMessage *)previousMessage;

- (void)applyReactionSummary:(NSString *)reactionSummary chosenReaction:(NSString *)chosenReaction forMessageId:(int32_t)messageId;
- (void)updateDiscussion:(TGMessageDiscussionContentProperty *)discussion messageId:(int32_t)messageId;
- (void)updateDocumentMessage:(TGMessage *)message;

@end
