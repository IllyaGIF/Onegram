#ifndef OG_TL_TLRPCCHANNELS_EDITBANNED_DECLARED
#define OG_TL_TLRPCCHANNELS_EDITBANNED_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatBannedRights;
@class TLInputChannel;
@class TLInputPeer;
@class TLUpdates;

@interface TLRPCchannels_editBanned : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputPeer *participant;
@property (retain, nonatomic) TLChatBannedRights *banned_rights;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_editBanned$channels_editBanned : TLRPCchannels_editBanned
@end

#endif
