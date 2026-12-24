#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGOnegramOwnMessages : NSObject

+ (bool)canDeleteOwnMessagesInPeerId:(int64_t)peerId;
+ (SSignal *)ownMessageIdsInPeerId:(int64_t)peerId;

@end
