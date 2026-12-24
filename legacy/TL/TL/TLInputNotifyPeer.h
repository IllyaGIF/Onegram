#ifndef OG_TL_TLINPUTNOTIFYPEER_DECLARED
#define OG_TL_TLINPUTNOTIFYPEER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLInputNotifyPeer : NSObject <TLObject>


@end

@interface TLInputNotifyPeer$inputNotifyPeer : TLInputNotifyPeer
@property (retain, nonatomic) TLInputPeer *peer;
@end

@interface TLInputNotifyPeer$inputNotifyUsers : TLInputNotifyPeer
@end

@interface TLInputNotifyPeer$inputNotifyChats : TLInputNotifyPeer
@end

@interface TLInputNotifyPeer$inputNotifyBroadcasts : TLInputNotifyPeer
@end

#endif
