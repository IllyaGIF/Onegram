#ifndef OG_TL_TLCONTACTS_BLOCKED_DECLARED
#define OG_TL_TLCONTACTS_BLOCKED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_Blocked : NSObject <TLObject>

@property (retain, nonatomic) NSArray *blocked;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_Blocked$contacts_blocked : TLcontacts_Blocked


@end

@interface TLcontacts_Blocked$contacts_blockedSlice : TLcontacts_Blocked

@property (assign, nonatomic) int32_t count;

@end

#endif
