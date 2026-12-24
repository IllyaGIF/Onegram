#ifndef OG_TL_TLREACTION_DECLARED
#define OG_TL_TLREACTION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLReaction : NSObject <TLObject>
@end

@interface TLReaction$reactionEmpty : TLReaction
@end

@interface TLReaction$reactionEmoji : TLReaction
@property (retain, nonatomic) NSString *emoticon;
@end

@interface TLReaction$reactionCustomEmoji : TLReaction
@property (assign, nonatomic) int64_t document_id;
@end

@interface TLReaction$reactionPaid : TLReaction
@end

#endif
