#ifndef OG_TL_TLRPCMESSAGES_GETDIALOGSMETA_DECLARED
#define OG_TL_TLRPCMESSAGES_GETDIALOGSMETA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_Dialogs;

@interface TLRPCmessages_getDialogsMeta : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t feed_id;
@property (assign, nonatomic) int32_t folder_id;
@property (assign, nonatomic) int32_t offset_date;
@property (assign, nonatomic) int32_t offset_id;
@property (retain, nonatomic) TLInputPeer *offset_peer;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int64_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

#endif
