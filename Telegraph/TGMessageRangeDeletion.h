#import <Foundation/Foundation.h>

@interface TGMessageRangeDeletion : NSObject

@property (nonatomic, readonly) int32_t minTimestamp;
@property (nonatomic, readonly) int32_t maxTimestamp;
@property (nonatomic, strong) NSArray *hiddenMessages;

- (instancetype)initWithPeerId:(int64_t)peerId minTimestamp:(int32_t)minTimestamp maxTimestamp:(int32_t)maxTimestamp dayCount:(int32_t)dayCount forEveryone:(bool)forEveryone;

- (NSString *)statusText;
- (void)commitAfterDelay:(NSTimeInterval)delay;
- (void)commit;
- (bool)cancel;

@end
