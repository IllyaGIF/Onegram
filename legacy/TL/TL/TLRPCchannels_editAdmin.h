#ifndef OG_TL_TLRPCCHANNELS_EDITADMIN_DECLARED
#define OG_TL_TLRPCCHANNELS_EDITADMIN_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatAdminRights;
@class TLInputChannel;
@class TLInputUser;
@class TLUpdates;

@interface TLRPCchannels_editAdmin : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputUser *user_id;
@property (retain, nonatomic) TLChatAdminRights *admin_rights;
@property (retain, nonatomic) NSString *rank;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_editAdmin$channels_editAdmin : TLRPCchannels_editAdmin
@end

#endif
