#import "TGConfirmationCodeData.h"

@implementation TGConfirmationCodeData

- (instancetype)initWithCodeHash:(NSString *)codeHash timeout:(int32_t)timeout codeLength:(int32_t)codeLength {
    self = [super init];
    if (self != nil) {
        _codeHash = codeHash;
        _timeout = timeout;
        _codeLength = codeLength;
    }
    return self;
}

@end
