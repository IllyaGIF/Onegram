#ifndef OG_TL_TLCLIENT_DH_INNER_DATA_DECLARED
#define OG_TL_TLCLIENT_DH_INNER_DATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLClient_DH_Inner_Data : NSObject <TLObject>

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;
@property (assign, nonatomic) int64_t retry_id;
@property (retain, nonatomic) NSData *g_b;

@end

@interface TLClient_DH_Inner_Data$client_DH_inner_data : TLClient_DH_Inner_Data


@end

#endif
