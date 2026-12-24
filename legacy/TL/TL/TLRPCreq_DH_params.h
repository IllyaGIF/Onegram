#ifndef OG_TL_TLRPCREQ_DH_PARAMS_DECLARED
#define OG_TL_TLRPCREQ_DH_PARAMS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLServer_DH_Params;

@interface TLRPCreq_DH_params : TLMetaRpc

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;
@property (retain, nonatomic) NSData *p;
@property (retain, nonatomic) NSData *q;
@property (assign, nonatomic) int64_t public_key_fingerprint;
@property (retain, nonatomic) NSData *encrypted_data;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCreq_DH_params$req_DH_params : TLRPCreq_DH_params


@end

#endif
