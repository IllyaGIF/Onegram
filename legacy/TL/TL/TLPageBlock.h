#ifndef OG_TL_TLPAGEBLOCK_DECLARED
#define OG_TL_TLPAGEBLOCK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLRichText;
@class TLPageBlock;
@class TLChat;

@interface TLPageBlock : NSObject <TLObject>


@end

@interface TLPageBlock$pageBlockTitle : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageBlock$pageBlockSubtitle : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageBlock$pageBlockHeader : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageBlock$pageBlockSubheader : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageBlock$pageBlockParagraph : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageBlock$pageBlockPreformatted : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@property (retain, nonatomic) NSString *language;
@end

@interface TLPageBlock$pageBlockFooter : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageBlock$pageBlockDivider : TLPageBlock
@end

@interface TLPageBlock$pageBlockList : TLPageBlock
@property (retain, nonatomic) NSArray *items;
@end

@interface TLPageBlock$pageBlockBlockquote : TLPageBlock
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLRichText *text;
@property (retain, nonatomic) TLRichText *caption;
@end

@interface TLPageBlock$pageBlockPullquote : TLPageBlock
@property (retain, nonatomic) TLRichText *text;
@property (retain, nonatomic) TLRichText *caption;
@end

@interface TLPageBlock$pageBlockPhoto : TLPageBlock

@property (assign, nonatomic) int64_t photo_id;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockVideo : TLPageBlock

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t video_id;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockCover : TLPageBlock
@property (retain, nonatomic) TLPageBlock *cover;
@end

@interface TLPageBlock$pageBlockEmbedPost : TLPageBlock

@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int64_t webpage_id;
@property (assign, nonatomic) int64_t author_photo_id;
@property (retain, nonatomic) NSString *author;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSArray *blocks;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockCollage : TLPageBlock

@property (retain, nonatomic) NSArray *items;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockSlideshow : TLPageBlock

@property (retain, nonatomic) NSArray *items;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockUnsupported : TLPageBlock
@end

@interface TLPageBlock$pageBlockAnchor : TLPageBlock
@property (retain, nonatomic) NSString *name;
@end

@interface TLPageBlock$pageBlockEmbedMeta : TLPageBlock

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *url;
@property (retain, nonatomic) NSString *html;
@property (assign, nonatomic) int64_t poster_photo_id;
@property (assign, nonatomic) int32_t w;
@property (assign, nonatomic) int32_t h;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockAuthorDate : TLPageBlock
@property (retain, nonatomic) TLRichText *author;
@property (assign, nonatomic) int32_t published_date;
@end

@interface TLPageBlock$pageBlockChannel : TLPageBlock
@property (retain, nonatomic) TLChat *channel;
@end

@interface TLPageBlock$pageBlockAudio : TLPageBlock

@property (assign, nonatomic) int64_t audio_id;
@property (retain, nonatomic) TLRichText *caption;

@end

@interface TLPageBlock$pageBlockOrderedList : TLPageBlock
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *items;
@property (assign, nonatomic) int32_t start;
@property (retain, nonatomic) NSString *n_type;
@end

#endif
