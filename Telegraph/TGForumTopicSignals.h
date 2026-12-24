#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../submodules/LegacyComponents/LegacyComponents/PSCoding.h"

@interface TGForumTopic : NSObject <PSCoding, NSCopying>

@property (nonatomic) int32_t topicId;
@property (nonatomic) int32_t flags;
@property (nonatomic, strong) NSString *title;
@property (nonatomic) int32_t iconColor;
@property (nonatomic) int64_t iconEmojiId;
@property (nonatomic) int32_t topMessage;
@property (nonatomic) int32_t readInboxMaxId;
@property (nonatomic) int32_t unreadCount;
@property (nonatomic) int32_t unreadMentionsCount;

@end

@interface TGForumTopicSignals : NSObject

+ (NSArray *)iconColors;

+ (SSignal *)defaultIconDocumentIds;
+ (SSignal *)createTopicWithTitle:(NSString *)title iconColor:(int32_t)iconColor iconEmojiId:(int64_t)iconEmojiId peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)editTopicId:(int32_t)topicId title:(NSString *)title iconEmojiId:(int64_t)iconEmojiId peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)setTopicId:(int32_t)topicId closed:(bool)closed peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)setTopicId:(int32_t)topicId hidden:(bool)hidden peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)setTopicId:(int32_t)topicId pinned:(bool)pinned peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)deleteTopicId:(int32_t)topicId peerId:(int64_t)peerId accessHash:(int64_t)accessHash;

@end
