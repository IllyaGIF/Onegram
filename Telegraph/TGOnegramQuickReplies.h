#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGOnegramQuickReply : NSObject

@property (nonatomic, readonly) int32_t shortcutId;
@property (nonatomic, strong, readonly) NSString *shortcut;
@property (nonatomic, readonly) int32_t count;

@end

@interface TGOnegramQuickReplies : NSObject

+ (NSArray *)cachedQuickReplies;
+ (TGOnegramQuickReply *)cachedQuickReplyForShortcut:(NSString *)shortcut;
+ (SSignal *)quickReplies;
+ (SSignal *)sendQuickReply:(TGOnegramQuickReply *)quickReply toPeerId:(int64_t)peerId;

@end
