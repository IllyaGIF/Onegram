#import <Foundation/Foundation.h>

@interface TGOnegramSleepTimer : NSObject

+ (TGOnegramSleepTimer *)instance;

- (void)startWithDuration:(NSTimeInterval)duration;
- (void)startUntilEndOfTrack;
- (void)cancel;

- (bool)isScheduled;
- (bool)isUntilEndOfTrack;
- (NSTimeInterval)remainingTime;

- (bool)consumeEndOfTrack;

@end
