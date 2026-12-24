#import "TGVisibleMessageHole.h"

@implementation TGVisibleMessageHole

- (instancetype)initWithHole:(TGMessageHole *)hole direction:(TGVisibleMessageHoleDirection)direction {
    self = [super init];
    if (self != nil) {
        _hole = hole;
        _direction = direction;
    }
    return self;
}

+ (NSTimeInterval)retryDelayAfterFailedRequests:(NSUInteger)failedRequestCount {
    const NSUInteger maximumDoublingCount = 5;
    return 2.0 * (double)(1u << MIN(failedRequestCount, maximumDoublingCount));
}

@end
