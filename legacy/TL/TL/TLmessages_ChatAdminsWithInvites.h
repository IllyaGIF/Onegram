#ifndef OG_TL_TLMESSAGES_CHATADMINSWITHINVITES_DECLARED
#define OG_TL_TLMESSAGES_CHATADMINSWITHINVITES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLmessages_ChatAdminsWithInvites : NSObject <TLObject>
@property (retain, nonatomic) NSArray *admins;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLmessages_ChatAdminsWithInvites$messages_chatAdminsWithInvites : TLmessages_ChatAdminsWithInvites
@end

#endif
