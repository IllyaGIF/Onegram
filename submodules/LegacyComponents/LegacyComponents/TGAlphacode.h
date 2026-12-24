#import <Foundation/Foundation.h>

@class SSignal;

@interface TGAlphacodeEntry : NSObject

@property (nonatomic, strong, readonly) NSString *emoji;
@property (nonatomic, strong, readonly) NSString *code;
@property (nonatomic, readonly) int64_t customEmojiDocumentId;
@property (nonatomic, strong, readonly) SSignal *imageSignal;

- (instancetype)initWithEmoji:(NSString *)emoji code:(NSString *)code;
- (instancetype)initWithEmoji:(NSString *)emoji code:(NSString *)code customEmojiDocumentId:(int64_t)customEmojiDocumentId imageSignal:(SSignal *)imageSignal;

@end
