#ifndef OG_TL_TLRPCMESSAGES_SENDSCREENSHOTNOTIFICATION_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDSCREENSHOTNOTIFICATION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputReplyTo;
@class TLUpdates;

@interface TLRPCmessages_sendScreenshotNotification : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputReplyTo *reply_to;
@property (assign, nonatomic) int64_t random_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_sendScreenshotNotification$messages_sendScreenshotNotification : TLRPCmessages_sendScreenshotNotification
@end

#endif
