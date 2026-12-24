#ifndef OG_TL_TLPHONE_DISCARDEDCALL_DECLARED
#define OG_TL_TLPHONE_DISCARDEDCALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLphone_DiscardedCall : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLUpdates *updates;

@end

@interface TLphone_DiscardedCall$phone_discardedCall : TLphone_DiscardedCall


@end

#endif
