#import <Foundation/Foundation.h>

@class SSignal;
@class TGMessage;
@class TGMediaAttachment;

typedef enum {
    TGOnegramDownloadStateDownloading = 0,
    TGOnegramDownloadStatePaused = 1,
    TGOnegramDownloadStateAvailable = 2,
    TGOnegramDownloadStateMissing = 3
} TGOnegramDownloadState;

@interface TGOnegramDownloadItem : NSObject

@property (nonatomic, strong, readonly) NSString *key;
@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int32_t messageId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, strong, readonly) TGMessage *message;
@property (nonatomic, strong, readonly) TGMediaAttachment *media;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *fileName;
@property (nonatomic, strong, readonly) NSString *peerTitle;
@property (nonatomic, strong, readonly) NSString *filePath;
@property (nonatomic, readonly) int64_t size;
@property (nonatomic, readonly) bool forwardable;
@property (nonatomic, readonly) TGOnegramDownloadState state;
@property (nonatomic, readonly) float progress;

- (bool)isInProgress;
- (bool)matchesQuery:(NSString *)query;

@end

@interface TGOnegramDownloadsSnapshot : NSObject

@property (nonatomic, strong, readonly) NSArray *downloadingItems;
@property (nonatomic, strong, readonly) NSArray *recentItems;

- (bool)isEmpty;
- (bool)hasRunningItems;

@end

@interface TGOnegramDownloads : NSObject

+ (TGOnegramDownloads *)instance;
+ (TGMediaAttachment *)downloadableMediaInMessage:(TGMessage *)message;

- (SSignal *)snapshots;

- (void)recordCompletedMediaType:(int32_t)type mediaId:(int64_t)mediaId messageId:(int32_t)mid peerId:(int64_t)peerId;
- (void)registerDownloadOfMessage:(TGMessage *)message peerId:(int64_t)peerId;

- (void)startItem:(TGOnegramDownloadItem *)item;
- (void)pauseItem:(TGOnegramDownloadItem *)item;
- (void)resumeItem:(TGOnegramDownloadItem *)item;
- (void)cancelItem:(TGOnegramDownloadItem *)item;
- (void)pauseAll;
- (void)resumeAll;

- (void)removeItem:(TGOnegramDownloadItem *)item;
- (void)deleteCachedFileOfItem:(TGOnegramDownloadItem *)item;
- (void)clearRecent;
- (void)refresh;

@end
