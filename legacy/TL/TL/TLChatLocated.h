#ifndef OG_TL_TLCHATLOCATED_DECLARED
#define OG_TL_TLCHATLOCATED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChatLocated : NSObject <TLObject>

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) int32_t distance;

@end

@interface TLChatLocated$chatLocated : TLChatLocated


@end

#endif
