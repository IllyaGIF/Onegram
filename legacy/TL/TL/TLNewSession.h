#ifndef OG_TL_TLNEWSESSION_DECLARED
#define OG_TL_TLNEWSESSION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLNewSession : NSObject <TLObject>

@property (assign, nonatomic) int64_t first_msg_id;
@property (assign, nonatomic) int64_t unique_id;
@property (assign, nonatomic) int64_t server_salt;

@end

@interface TLNewSession$new_session_created : TLNewSession


@end

#endif
