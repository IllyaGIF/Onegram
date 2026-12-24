#ifndef OG_TL_TLCHATINVITEIMPORTER_DECLARED
#define OG_TL_TLCHATINVITEIMPORTER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLChatInviteImporter : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSString *about;
@property (assign, nonatomic) int64_t approved_by;
@end

@interface TLChatInviteImporter$chatInviteImporter : TLChatInviteImporter
@end

#endif
