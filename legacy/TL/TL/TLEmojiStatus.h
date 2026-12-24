#ifndef OG_TL_TLEMOJISTATUS_DECLARED
#define OG_TL_TLEMOJISTATUS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLEmojiStatus : NSObject <TLObject>
@end

@interface TLEmojiStatus$emojiStatusEmpty : TLEmojiStatus
@end

@interface TLEmojiStatus$emojiStatus : TLEmojiStatus
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t document_id;
@property (assign, nonatomic) int32_t until;
@end

@interface TLEmojiStatus$emojiStatusCollectible : TLEmojiStatus
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t collectible_id;
@property (assign, nonatomic) int64_t document_id;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *slug;
@property (assign, nonatomic) int64_t pattern_document_id;
@property (assign, nonatomic) int32_t center_color;
@property (assign, nonatomic) int32_t edge_color;
@property (assign, nonatomic) int32_t pattern_color;
@property (assign, nonatomic) int32_t text_color;
@property (assign, nonatomic) int32_t until;
@end

@interface TLEmojiStatus$inputEmojiStatusCollectible : TLEmojiStatus
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t collectible_id;
@property (assign, nonatomic) int32_t until;
@end

#endif
