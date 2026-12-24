#ifndef OG_TL_TLRPCMESSAGES_SENDBROADCAST_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDBROADCAST_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputMedia;
@class TLUpdates;

@interface TLRPCmessages_sendBroadcast : TLMetaRpc

@property (retain, nonatomic) NSArray *contacts;
@property (retain, nonatomic) NSArray *random_id;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) TLInputMedia *media;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_sendBroadcast$messages_sendBroadcast : TLRPCmessages_sendBroadcast


@end

#endif
