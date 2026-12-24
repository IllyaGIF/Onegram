#ifndef OG_TL_TLFEEDPOSITION_DECLARED
#define OG_TL_TLFEEDPOSITION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLFeedPosition : NSObject <TLObject>


@end

@interface TLFeedPosition$feedPosition : TLFeedPosition

@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t n_id;

@end

#endif
