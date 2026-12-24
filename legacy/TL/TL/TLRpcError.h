#ifndef OG_TL_TLRPCERROR_DECLARED
#define OG_TL_TLRPCERROR_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRpcError : NSObject <TLObject>

@property (assign, nonatomic) int32_t error_code;
@property (retain, nonatomic) NSString *error_message;

@end

@interface TLRpcError$rpc_error : TLRpcError


@end

#endif
