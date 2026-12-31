#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGCustomEmojiSignals.h"

@interface TGCollectibleEmojiItem : TGCustomEmojiItem

@property (nonatomic, readonly) int64_t collectibleId;
@property (nonatomic, strong, readonly) NSString *title;

- (instancetype)initWithCollectibleId:(int64_t)collectibleId documentId:(int64_t)documentId title:(NSString *)title thumbnailUri:(NSString *)thumbnailUri;

@end

@interface TGEmojiStatusSignals : NSObject

+ (SSignal *)suggestedStatusItems;
+ (SSignal *)collectibleStatusItems;
+ (SSignal *)setStatusWithDocumentId:(int64_t)documentId collectibleId:(int64_t)collectibleId until:(int32_t)until peerId:(int64_t)peerId;

@end
