#ifndef OG_TL_TLCONTACTREQUEST_DECLARED
#define OG_TL_TLCONTACTREQUEST_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLContactRequest : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t date;

@end

@interface TLContactRequest$contactRequest : TLContactRequest


@end

#endif
