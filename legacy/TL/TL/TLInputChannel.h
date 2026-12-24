#ifndef OG_TL_TLINPUTCHANNEL_DECLARED
#define OG_TL_TLINPUTCHANNEL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputChannel : NSObject <TLObject>


@end

@interface TLInputChannel$inputChannelEmpty : TLInputChannel
@end

@interface TLInputChannel$inputChannel : TLInputChannel
@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int64_t access_hash;
@end

#endif
