#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TLInputMedia;

@interface TGOnegramQuickReply : NSObject

@property (nonatomic, readonly) int32_t shortcutId;
@property (nonatomic, strong, readonly) NSString *shortcut;
@property (nonatomic, readonly) int32_t count;

@end

@interface TGQuickReplyMessage : NSObject

@property (nonatomic, readonly) int32_t messageId;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSArray *entities;
@property (nonatomic, strong, readonly) NSString *mediaTitle;

- (NSString *)summary;

@end

@interface TGOnegramQuickReplies : NSObject

+ (NSArray *)cachedQuickReplies;
+ (TGOnegramQuickReply *)cachedQuickReplyForShortcut:(NSString *)shortcut;
+ (SSignal *)quickReplies;
+ (NSString *)greetingShortcut;
+ (NSString *)awayShortcut;
+ (NSUInteger)quickRepliesLimit;
+ (NSUInteger)messagesLimit;
+ (bool)isValidShortcut:(NSString *)shortcut;

+ (SSignal *)messagesForShortcutId:(int32_t)shortcutId;
+ (SSignal *)addText:(NSString *)text toShortcut:(NSString *)shortcut;
+ (SSignal *)addMedia:(TLInputMedia *)media toShortcut:(NSString *)shortcut;
+ (SSignal *)editText:(NSString *)text ofMessage:(TGQuickReplyMessage *)message shortcutId:(int32_t)shortcutId;
+ (SSignal *)deleteMessage:(TGQuickReplyMessage *)message shortcutId:(int32_t)shortcutId;
+ (SSignal *)renameShortcutId:(int32_t)shortcutId toShortcut:(NSString *)shortcut;
+ (SSignal *)deleteShortcutId:(int32_t)shortcutId;
+ (SSignal *)reorderShortcutIds:(NSArray *)shortcutIds;

+ (SSignal *)sendQuickReply:(TGOnegramQuickReply *)quickReply toPeerId:(int64_t)peerId;

@end
