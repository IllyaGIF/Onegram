#ifndef OG_TL_TLCONTACTS_MYLINK_DECLARED
#define OG_TL_TLCONTACTS_MYLINK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_MyLink : NSObject <TLObject>


@end

@interface TLcontacts_MyLink$contacts_myLinkEmpty : TLcontacts_MyLink


@end

@interface TLcontacts_MyLink$contacts_myLinkRequested : TLcontacts_MyLink

@property (assign, nonatomic) bool contact;

@end

@interface TLcontacts_MyLink$contacts_myLinkContact : TLcontacts_MyLink


@end

#endif
