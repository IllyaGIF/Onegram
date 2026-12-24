#ifndef OG_TL_TLPROTOMESSAGE_DECLARED
#define OG_TL_TLPROTOMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLProtoMessage : NSObject <TLObject>

@property (assign, nonatomic) int64_t msg_id;
@property (assign, nonatomic) int32_t seqno;
@property (assign, nonatomic) int32_t bytes;
@property (retain, nonatomic) id<NSObject> body;

@end

@interface TLProtoMessage$protoMessage : TLProtoMessage


@end

#endif
