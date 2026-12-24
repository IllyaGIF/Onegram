#ifndef OG_TL_TLCONTACTS_SENTLINK_DECLARED
#define OG_TL_TLCONTACTS_SENTLINK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_Message;
@class TLcontacts_Link;

@interface TLcontacts_SentLink : NSObject <TLObject>

@property (retain, nonatomic) TLmessages_Message *message;
@property (retain, nonatomic) TLcontacts_Link *link;

@end

@interface TLcontacts_SentLink$contacts_sentLink : TLcontacts_SentLink


@end

#endif
