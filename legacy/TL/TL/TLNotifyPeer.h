#ifndef OG_TL_TLNOTIFYPEER_DECLARED
#define OG_TL_TLNOTIFYPEER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLNotifyPeer : NSObject <TLObject>


@end

@interface TLNotifyPeer$notifyPeer : TLNotifyPeer
@property (retain, nonatomic) TLPeer *peer;
@end

@interface TLNotifyPeer$notifyUsers : TLNotifyPeer
@end

@interface TLNotifyPeer$notifyChats : TLNotifyPeer
@end

@interface TLNotifyPeer$notifyBroadcasts : TLNotifyPeer
@end

#endif
