#ifndef OG_TL_TLRPCHELP_SAVENETWORKSTATS_DECLARED
#define OG_TL_TLRPCHELP_SAVENETWORKSTATS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPChelp_saveNetworkStats : TLMetaRpc

@property (retain, nonatomic) NSArray *stats;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPChelp_saveNetworkStats$help_saveNetworkStats : TLRPChelp_saveNetworkStats


@end

#endif
