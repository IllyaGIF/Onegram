#import <Foundation/Foundation.h>

@class TGMessage;

extern NSString *const TGOnegramBookmarksDidChangeNotification;

@interface TGOnegramBookmark : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int32_t messageId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, readonly) int32_t messageDate;
@property (nonatomic, strong, readonly) NSString *chatTitle;
@property (nonatomic, strong, readonly) NSString *authorName;
@property (nonatomic, strong, readonly) NSString *text;

@end

@interface TGOnegramBookmarks : NSObject

+ (NSArray *)bookmarks;
+ (NSUInteger)count;
+ (bool)isBookmarkedMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (void)addBookmarkForMessage:(TGMessage *)message peerId:(int64_t)peerId;
+ (void)removeBookmarkWithMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (void)removeBookmarksWithPeerId:(int64_t)peerId;
+ (void)removeAllBookmarks;

+ (NSString *)titleForPeerId:(int64_t)peerId;
+ (NSString *)previewTextForMessage:(TGMessage *)message;

@end
