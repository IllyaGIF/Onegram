#import <Foundation/Foundation.h>

@class AVPlayerItem;

@interface TGOnegramPitchShifter : NSObject

+ (bool)isAvailable;
+ (void)applyCurrentPitchToPlayerItem:(AVPlayerItem *)item;

@end
