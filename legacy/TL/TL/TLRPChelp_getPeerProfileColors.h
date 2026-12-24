#ifndef OG_TL_TLRPCHELP_GETPEERPROFILECOLORS_DECLARED
#define OG_TL_TLRPCHELP_GETPEERPROFILECOLORS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLhelp_PeerColors;

@interface TLRPChelp_getPeerProfileColors : TLMetaRpc
@property (assign, nonatomic) int32_t n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPChelp_getPeerProfileColors$help_getPeerProfileColors : TLRPChelp_getPeerProfileColors
@end

#endif
