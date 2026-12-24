#ifndef OG_TL_TLPEER_DECLARED
#define OG_TL_TLPEER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPeer : NSObject <TLObject>


@end

@interface TLPeer$peerUser : TLPeer

@property (assign, nonatomic) int64_t user_id;

@end

@interface TLPeer$peerChat : TLPeer

@property (assign, nonatomic) int64_t chat_id;

@end

@interface TLPeer$peerChannel : TLPeer

@property (assign, nonatomic) int64_t channel_id;

@end

#endif
