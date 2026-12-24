#import <Foundation/Foundation.h>

@class TGMessage;

extern NSString *const TGOnegramMessageHistoryDidChangeNotification;
extern NSString *const TGOnegramMessageHistoryMessageIdKey;
extern NSString *const TGOnegramMessageHistoryPeerIdKey;

@interface TGOnegramMessageEdit : NSObject

@property (nonatomic, readonly) int32_t date;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSArray *entities;
@property (nonatomic, strong, readonly) NSString *mediaDescription;

@end

@interface TGOnegramDeletedMessage : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int32_t messageId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, readonly) int32_t deletionDate;
@property (nonatomic, readonly) int64_t authorId;
@property (nonatomic, strong, readonly) NSString *authorName;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, readonly) bool outgoing;
@property (nonatomic, strong, readonly) NSString *messageText;
@property (nonatomic, strong, readonly) NSArray *entities;
@property (nonatomic, strong, readonly) NSData *mediaData;

@end

@interface TGOnegramMessageHistory : NSObject

+ (void)preload;
+ (bool)isDeletedMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (bool)hasDeletedMessages;
+ (bool)keepDeletedMessage:(TGMessage *)message;
+ (void)forgetDeletedMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (NSArray *)messageIdsByKeepingDeleted:(NSArray *)messageIds peerId:(int64_t)peerId;
+ (NSArray *)messageIdsByKeepingDeleted:(NSArray *)messageIds peerId:(int64_t)peerId receivedMessages:(NSArray *)receivedMessages;
+ (bool)keepDeletedMessageId:(int32_t)messageId peerId:(int64_t)peerId receivedMessages:(NSArray *)receivedMessages;

+ (void)recordEditOfMessage:(TGMessage *)message;
+ (NSArray *)editsForMessageId:(int32_t)messageId peerId:(int64_t)peerId;

+ (NSArray *)deletedMessages;
+ (NSArray *)deletedMessagesForPeerId:(int64_t)peerId;
+ (void)removeDeletedMessagesForPeerId:(int64_t)peerId;
+ (NSString *)exportedTextForPeerId:(int64_t)peerId;

+ (NSUInteger)savedDeletedCount;
+ (NSUInteger)savedEditsCount;
+ (void)clear;

+ (NSString *)deletedMarkText;
+ (NSString *)markdownForText:(NSString *)text entities:(NSArray *)entities;
+ (NSString *)backupPath;
+ (bool)exportBackup:(NSError **)error;
+ (NSInteger)importBackup;
+ (TGOnegramDeletedMessage *)deletedMessageWithId:(int32_t)messageId peerId:(int64_t)peerId;
+ (NSString *)quoteTextForDeletedMessage:(TGOnegramDeletedMessage *)message;

@end
