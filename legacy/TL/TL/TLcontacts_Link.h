#ifndef OG_TL_TLCONTACTS_LINK_DECLARED
#define OG_TL_TLCONTACTS_LINK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLContactLink;
@class TLUser;

@interface TLcontacts_Link : NSObject <TLObject>

@property (retain, nonatomic) TLContactLink *my_link;
@property (retain, nonatomic) TLContactLink *foreign_link;
@property (retain, nonatomic) TLUser *user;

@end

@interface TLcontacts_Link$contacts_link : TLcontacts_Link


@end

#endif
