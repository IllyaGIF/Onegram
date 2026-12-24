#ifndef OG_TL_TLRECEIVEDNOTIFYMESSAGE_DECLARED
#define OG_TL_TLRECEIVEDNOTIFYMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLReceivedNotifyMessage : NSObject <TLObject>

@property (assign, nonatomic) int32_t n_id;
@property (assign, nonatomic) int32_t flags;

@end

@interface TLReceivedNotifyMessage$receivedNotifyMessage : TLReceivedNotifyMessage
@end

#endif
