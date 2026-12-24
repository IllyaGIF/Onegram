#ifndef OG_TL_TLRPCACCOUNT_GETCHANNELDEFAULTEMOJISTATUSES_DECLARED
#define OG_TL_TLRPCACCOUNT_GETCHANNELDEFAULTEMOJISTATUSES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLaccount_EmojiStatuses;

@interface TLRPCaccount_getChannelDefaultEmojiStatuses : TLMetaRpc
@property (assign, nonatomic) int64_t n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getChannelDefaultEmojiStatuses$account_getChannelDefaultEmojiStatuses : TLRPCaccount_getChannelDefaultEmojiStatuses
@end

#endif
