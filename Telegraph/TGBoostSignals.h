#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGBoostSignals : NSObject

+ (SSignal *)boostsStatusForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)boostsListForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash offset:(NSString *)offset limit:(int32_t)limit;

@end
