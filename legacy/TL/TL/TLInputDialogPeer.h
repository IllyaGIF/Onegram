#ifndef OG_TL_TLINPUTDIALOGPEER_DECLARED
#define OG_TL_TLINPUTDIALOGPEER_DECLARED

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLInputDialogPeer : NSObject <TLObject>

@end

@interface TLInputDialogPeer$inputDialogPeerFeed : TLInputDialogPeer

@property (assign, nonatomic) int32_t feed_id;

@end

@interface TLInputDialogPeer$inputDialogPeer : TLInputDialogPeer
@property (retain, nonatomic) TLInputPeer *peer;
@end

#endif
