#ifndef OG_TL_TLCHATREACTIONS_DECLARED
#define OG_TL_TLCHATREACTIONS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLChatReactions : NSObject <TLObject>
@end

@interface TLChatReactions$chatReactionsNone : TLChatReactions
@end

@interface TLChatReactions$chatReactionsAll : TLChatReactions
@property (assign, nonatomic) int32_t flags;
@end

@interface TLChatReactions$chatReactionsSome : TLChatReactions
@property (retain, nonatomic) NSArray *reactions;
@end

#endif
