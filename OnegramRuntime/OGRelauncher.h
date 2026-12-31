#import <Foundation/Foundation.h>

@interface OGRelauncher : NSObject

+ (bool)isRequestedByArguments:(char **)arguments count:(int)count;
+ (int)runWithArguments:(char **)arguments;

+ (bool)prepareWaitingForReplacement:(bool)waitsForReplacement;
+ (bool)isPrepared;
+ (void)setApplicationActive:(bool)active;
+ (void)cancel;

@end
