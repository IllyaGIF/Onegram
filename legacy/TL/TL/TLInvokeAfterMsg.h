#ifndef OG_TL_TLINVOKEAFTERMSG_DECLARED
#define OG_TL_TLINVOKEAFTERMSG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInvokeAfterMsg : NSObject <TLObject>

@property (assign, nonatomic) int64_t msg_id;
@property (retain, nonatomic) id<NSObject> query;

@end

@interface TLInvokeAfterMsg$invokeAfterMsg : TLInvokeAfterMsg


@end

#endif
