#import <Foundation/Foundation.h>

@class SSignal;
@class TGChatReactionSettings;
@class TGMessage;

FOUNDATION_EXPORT NSString *OGMessageChosenReactionValue(TGMessage *message);
FOUNDATION_EXPORT NSArray *OGMessageChosenReactions(TGMessage *message);
FOUNDATION_EXPORT bool OGMessageHasOwnReaction(TGMessage *message);
FOUNDATION_EXPORT NSString *OGMessageDisplayedReactionSummary(TGMessage *message);
FOUNDATION_EXPORT void OGStoreReactionSummary(TGMessage *message, NSString *summary, NSString *chosenReactionValue);
FOUNDATION_EXPORT NSUInteger OGReactionIndexInList(NSArray *reactions, NSString *reaction);

@interface OGReactionPolicy : NSObject

@property (nonatomic, strong, readonly) TGChatReactionSettings *settings;

- (instancetype)initWithSettings:(TGChatReactionSettings *)settings;

- (bool)disabled;
- (NSArray *)reactionsForMessage:(TGMessage *)message;
- (SSignal *)sectionsForMessage:(TGMessage *)message;
- (bool)allowsCustomReactionsForMessage:(TGMessage *)message;

@end

@interface TGMessageReactions : NSObject

+ (SSignal *)policyForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (void)toggleReaction:(NSString *)reaction large:(bool)large message:(TGMessage *)message peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (void)setReactions:(NSArray *)reactions large:(bool)large messageId:(int32_t)messageId message:(TGMessage *)message peerId:(int64_t)peerId accessHash:(int64_t)accessHash;

@end
