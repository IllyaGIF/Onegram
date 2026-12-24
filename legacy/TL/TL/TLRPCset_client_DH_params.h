#ifndef OG_TL_TLRPCSET_CLIENT_DH_PARAMS_DECLARED
#define OG_TL_TLRPCSET_CLIENT_DH_PARAMS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSet_client_DH_params_answer;

@interface TLRPCset_client_DH_params : TLMetaRpc

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;
@property (retain, nonatomic) NSData *encrypted_data;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCset_client_DH_params$set_client_DH_params : TLRPCset_client_DH_params


@end

#endif
