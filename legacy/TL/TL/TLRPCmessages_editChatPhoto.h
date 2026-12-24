#ifndef OG_TL_TLRPCMESSAGES_EDITCHATPHOTO_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITCHATPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChatPhoto;
@class TLUpdates;

@interface TLRPCmessages_editChatPhoto : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (retain, nonatomic) TLInputChatPhoto *photo;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_editChatPhoto$messages_editChatPhoto : TLRPCmessages_editChatPhoto


@end

#endif
