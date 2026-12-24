#ifndef OG_TL_TLDIALOGPEER_DECLARED
#define OG_TL_TLDIALOGPEER_DECLARED

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLDialogPeer : NSObject <TLObject>

@end

@interface TLDialogPeer$dialogPeerFeed : TLDialogPeer

@property (assign, nonatomic) int32_t feed_id;

@end

@interface TLDialogPeer$dialogPeer : TLDialogPeer

@property (retain, nonatomic) TLPeer *peer;

@end

#endif
