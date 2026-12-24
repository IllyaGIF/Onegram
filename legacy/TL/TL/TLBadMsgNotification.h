#ifndef OG_TL_TLBADMSGNOTIFICATION_DECLARED
#define OG_TL_TLBADMSGNOTIFICATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLBadMsgNotification : NSObject <TLObject>

@property (assign, nonatomic) int64_t bad_msg_id;
@property (assign, nonatomic) int32_t bad_msg_seqno;
@property (assign, nonatomic) int32_t error_code;

@end

@interface TLBadMsgNotification$bad_msg_notification : TLBadMsgNotification


@end

@interface TLBadMsgNotification$bad_server_salt : TLBadMsgNotification

@property (assign, nonatomic) int64_t n_new_server_salt;

@end

#endif
