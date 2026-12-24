#ifndef OG_TL_TLMESSAGES_CHATINVITEIMPORTERS_DECLARED
#define OG_TL_TLMESSAGES_CHATINVITEIMPORTERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLmessages_ChatInviteImporters : NSObject <TLObject>
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *importers;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLmessages_ChatInviteImporters$messages_chatInviteImporters : TLmessages_ChatInviteImporters
@end

#endif
