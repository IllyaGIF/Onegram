#ifndef OG_TL_TLCONTACTSUGGESTED_DECLARED
#define OG_TL_TLCONTACTSUGGESTED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLContactSuggested : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t mutual_contacts;

@end

@interface TLContactSuggested$contactSuggested : TLContactSuggested


@end

#endif
