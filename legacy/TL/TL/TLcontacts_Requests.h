#ifndef OG_TL_TLCONTACTS_REQUESTS_DECLARED
#define OG_TL_TLCONTACTS_REQUESTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_Requests : NSObject <TLObject>

@property (retain, nonatomic) NSArray *requests;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_Requests$contacts_requests : TLcontacts_Requests


@end

@interface TLcontacts_Requests$contacts_requestsSlice : TLcontacts_Requests

@property (assign, nonatomic) int32_t count;

@end

#endif
