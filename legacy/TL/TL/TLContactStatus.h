#ifndef OG_TL_TLCONTACTSTATUS_DECLARED
#define OG_TL_TLCONTACTSTATUS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUserStatus;

@interface TLContactStatus : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLUserStatus *status;

@end

@interface TLContactStatus$contactStatus : TLContactStatus


@end

#endif
