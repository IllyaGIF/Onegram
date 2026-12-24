#ifndef OG_TL_TLRPCMESSAGES_SEARCHGLOBAL_DECLARED
#define OG_TL_TLRPCMESSAGES_SEARCHGLOBAL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputPeer;
@class TLMessagesFilter;
@class TLmessages_Messages;

@interface TLRPCmessages_searchGlobal : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t folder_id;
@property (retain, nonatomic) TLInputChannel *community;
@property (retain, nonatomic) NSString *q;
@property (retain, nonatomic) TLMessagesFilter *filter;
@property (assign, nonatomic) int32_t min_date;
@property (assign, nonatomic) int32_t max_date;
@property (assign, nonatomic) int32_t offset_rate;
@property (retain, nonatomic) TLInputPeer *offset_peer;
@property (assign, nonatomic) int32_t offset_id;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_searchGlobal$messages_searchGlobal : TLRPCmessages_searchGlobal
@end

#endif
