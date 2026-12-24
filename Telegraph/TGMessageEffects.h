#import <UIKit/UIKit.h>

@class TGDocumentMediaAttachment;
@class TGMessage;

extern NSString *const TGMessageEffectsCatalogDidUpdateNotification;
extern NSString *const TGMessageEffectsPendingDidChangeNotification;
extern NSString *const TGMessageEffectContentPropertyKey;

@interface TGMessageEffect : NSObject

@property (nonatomic, readonly) int64_t effectId;
@property (nonatomic, strong, readonly) NSString *emoticon;
@property (nonatomic, readonly) bool premiumRequired;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *staticIcon;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *sticker;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *animation;
@property (nonatomic, strong, readonly) NSString *stickerEffectUri;

@end

@interface TGMessageEffects : NSObject

+ (void)refreshIfNeeded;
+ (NSArray *)catalog;
+ (NSArray *)selectableEffects;
+ (TGMessageEffect *)effectWithId:(int64_t)effectId;
+ (bool)premiumEffectsAvailable;
+ (bool)isRecentMessageDate:(NSTimeInterval)date;
+ (int64_t)effectIdForMessage:(TGMessage *)message;

+ (int64_t)pendingEffectIdForPeerId:(int64_t)peerId;
+ (void)setPendingEffectId:(int64_t)effectId forPeerId:(int64_t)peerId;
+ (int64_t)takePendingEffectIdForPeerId:(int64_t)peerId;

+ (bool)playEffectWithId:(int64_t)effectId fromView:(UIView *)view mirrored:(bool)mirrored;
+ (void)playAutomaticallyForMessageId:(int32_t)messageId peerId:(int64_t)peerId effectId:(int64_t)effectId fromView:(UIView *)view mirrored:(bool)mirrored;
+ (void)cancelEffectsFromView:(UIView *)view;

@end
