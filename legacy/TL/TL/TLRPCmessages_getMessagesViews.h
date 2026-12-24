#ifndef OG_TL_TLRPCMESSAGES_GETMESSAGESVIEWS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETMESSAGESVIEWS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class NSArray_int;

@interface TLRPCmessages_getMessagesViews : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSArray *n_id;
@property (assign, nonatomic) bool increment;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getMessagesViews$messages_getMessagesViews : TLRPCmessages_getMessagesViews


@end

#endif
