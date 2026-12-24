#ifndef OG_TL_TLINVOKEWITHLAYER_DECLARED
#define OG_TL_TLINVOKEWITHLAYER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInvokeWithLayer : NSObject <TLObject>

@property (assign, nonatomic) int32_t layer;
@property (retain, nonatomic) id<NSObject> query;

@end

@interface TLInvokeWithLayer$invokeWithLayer : TLInvokeWithLayer


@end

#endif
