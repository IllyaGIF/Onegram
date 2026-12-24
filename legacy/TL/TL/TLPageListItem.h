#ifndef OG_TL_TLPAGELISTITEM_DECLARED
#define OG_TL_TLPAGELISTITEM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLRichText;

@interface TLPageListItem : NSObject <TLObject>


@end

@interface TLPageListItem$pageListItemText : TLPageListItem
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLPageListItem$pageListItemBlocks : TLPageListItem
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *blocks;
@end

#endif
