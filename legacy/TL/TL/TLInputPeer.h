#ifndef OG_TL_TLINPUTPEER_DECLARED
#define OG_TL_TLINPUTPEER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputPeer : NSObject <TLObject>


@end

@interface TLInputPeer$inputPeerEmpty : TLInputPeer
@end

@interface TLInputPeer$inputPeerSelf : TLInputPeer
@end

@interface TLInputPeer$inputPeerChat : TLInputPeer
@property (assign, nonatomic) int64_t chat_id;
@end

@interface TLInputPeer$inputPeerUser : TLInputPeer
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int64_t access_hash;
@end

@interface TLInputPeer$inputPeerChannel : TLInputPeer
@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int64_t access_hash;
@end

#endif
