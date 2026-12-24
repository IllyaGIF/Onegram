#ifndef OG_TL_TLSERVER_DH_PARAMS_DECLARED
#define OG_TL_TLSERVER_DH_PARAMS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLServer_DH_Params : NSObject <TLObject>

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;

@end

@interface TLServer_DH_Params$server_DH_params_fail : TLServer_DH_Params

@property (retain, nonatomic) NSData *n_new_nonce_hash;

@end

@interface TLServer_DH_Params$server_DH_params_ok : TLServer_DH_Params

@property (retain, nonatomic) NSData *encrypted_answer;

@end

#endif
