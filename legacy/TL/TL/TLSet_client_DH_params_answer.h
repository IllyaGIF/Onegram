#ifndef OG_TL_TLSET_CLIENT_DH_PARAMS_ANSWER_DECLARED
#define OG_TL_TLSET_CLIENT_DH_PARAMS_ANSWER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSet_client_DH_params_answer : NSObject <TLObject>

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;

@end

@interface TLSet_client_DH_params_answer$dh_gen_ok : TLSet_client_DH_params_answer

@property (retain, nonatomic) NSData *n_new_nonce_hash1;

@end

@interface TLSet_client_DH_params_answer$dh_gen_retry : TLSet_client_DH_params_answer

@property (retain, nonatomic) NSData *n_new_nonce_hash2;

@end

@interface TLSet_client_DH_params_answer$dh_gen_fail : TLSet_client_DH_params_answer

@property (retain, nonatomic) NSData *n_new_nonce_hash3;

@end

#endif
