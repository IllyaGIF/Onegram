#ifndef OG_TL_TLP_Q_INNER_DATA_DECLARED
#define OG_TL_TLP_Q_INNER_DATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLP_Q_inner_data : NSObject <TLObject>

@property (retain, nonatomic) NSData *pq;
@property (retain, nonatomic) NSData *p;
@property (retain, nonatomic) NSData *q;
@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;
@property (retain, nonatomic) NSData *n_new_nonce;

@end

@interface TLP_Q_inner_data$p_q_inner_data : TLP_Q_inner_data


@end

#endif
