#ifndef OG_TL_TLACCOUNT_EMOJISTATUSES_DECLARED
#define OG_TL_TLACCOUNT_EMOJISTATUSES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLaccount_EmojiStatuses : NSObject <TLObject>
@end

@interface TLaccount_EmojiStatuses$account_emojiStatusesNotModified : TLaccount_EmojiStatuses
@end

@interface TLaccount_EmojiStatuses$account_emojiStatuses : TLaccount_EmojiStatuses
@property (assign, nonatomic) int64_t n_hash;
@property (retain, nonatomic) NSArray *statuses;
@end

#endif
