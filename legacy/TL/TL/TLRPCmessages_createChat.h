#ifndef OG_TL_TLRPCMESSAGES_CREATECHAT_DECLARED
#define OG_TL_TLRPCMESSAGES_CREATECHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCmessages_createChat : TLMetaRpc

@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) NSString *title;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_createChat$messages_createChat : TLRPCmessages_createChat


@end

#endif
