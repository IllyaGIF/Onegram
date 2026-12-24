#ifndef OG_TL_TLRPCMESSAGES_EDITCHATTITLE_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITCHATTITLE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCmessages_editChatTitle : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (retain, nonatomic) NSString *title;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_editChatTitle$messages_editChatTitle : TLRPCmessages_editChatTitle


@end

#endif
