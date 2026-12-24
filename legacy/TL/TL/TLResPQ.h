#ifndef OG_TL_TLRESPQ_DECLARED
#define OG_TL_TLRESPQ_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLResPQ : NSObject <TLObject>

@property (retain, nonatomic) NSData *nonce;
@property (retain, nonatomic) NSData *server_nonce;
@property (retain, nonatomic) NSData *pq;
@property (retain, nonatomic) NSArray *server_public_key_fingerprints;

@end

@interface TLResPQ$resPQ : TLResPQ


@end

#endif
