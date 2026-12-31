#import <Foundation/Foundation.h>

extern const int32_t TGNextUnreadChatUnknownFolderId;

@class SSignal;
@class TGConversation;

@interface TGNextUnreadChat : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *avatarUri;
@property (nonatomic, readonly) int32_t unreadCount;
@property (nonatomic, readonly) int32_t topicId;
@property (nonatomic, readonly) int32_t topicTopMessageId;
@property (nonatomic, readonly) int32_t topicIconColor;
@property (nonatomic, readonly) bool leadsToAnotherFolder;
@property (nonatomic, readonly) int32_t folderId;

- (instancetype)initWithChannel:(TGConversation *)channel folderId:(int32_t)folderId leadsToAnotherFolder:(bool)leadsToAnotherFolder;
- (instancetype)initWithPeerId:(int64_t)peerId topicId:(int32_t)topicId title:(NSString *)title topMessageId:(int32_t)topMessageId iconColor:(int32_t)iconColor unreadCount:(int32_t)unreadCount;

- (NSDictionary *)navigationActions;

+ (SSignal *)nextUnreadChannelAfterPeerId:(int64_t)peerId folderId:(int32_t)folderId;

@end
