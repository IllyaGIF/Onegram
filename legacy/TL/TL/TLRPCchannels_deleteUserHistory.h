#ifndef OG_TL_TLRPCCHANNELS_DELETEUSERHISTORY_DECLARED
#define OG_TL_TLRPCCHANNELS_DELETEUSERHISTORY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputUser;
@class TLmessages_AffectedHistory;

@interface TLRPCchannels_deleteUserHistory : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputUser *user_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_deleteUserHistory$channels_deleteUserHistory : TLRPCchannels_deleteUserHistory


@end

#endif
