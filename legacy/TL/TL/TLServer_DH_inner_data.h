#ifndef OG_TL_TLSERVER_DH_INNER_DATA_DECLARED
#define OG_TL_TLSERVER_DH_INNER_DATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLServer_DH_inner_data : NSObject <TLObject>

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;
@property (assign, nonatomic) int32_t g;
@property (retain, nonatomic) NSData *dh_prime;
@property (retain, nonatomic) NSData *g_a;
@property (assign, nonatomic) int32_t server_time;

@end

@interface TLServer_DH_inner_data$server_DH_inner_data : TLServer_DH_inner_data


@end

#endif
