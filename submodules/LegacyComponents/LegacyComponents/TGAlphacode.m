#import "TGAlphacode.h"

@implementation TGAlphacodeEntry

- (instancetype)initWithEmoji:(NSString *)emoji code:(NSString *)code {
    self = [super init];
    if (self != nil) {
        _emoji = emoji;
        _code = code;
    }
    return self;
}

- (instancetype)initWithEmoji:(NSString *)emoji code:(NSString *)code customEmojiDocumentId:(int64_t)customEmojiDocumentId imageSignal:(SSignal *)imageSignal {
    self = [self initWithEmoji:emoji code:code];
    if (self != nil) {
        _customEmojiDocumentId = customEmojiDocumentId;
        _imageSignal = imageSignal;
    }
    return self;
}

@end
