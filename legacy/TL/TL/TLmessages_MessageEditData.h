#ifndef OG_TL_TLMESSAGES_MESSAGEEDITDATA_DECLARED
#define OG_TL_TLMESSAGES_MESSAGEEDITDATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_MessageEditData : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;

@end

@interface TLmessages_MessageEditData$messages_messageEditData : TLmessages_MessageEditData
@end

#endif
