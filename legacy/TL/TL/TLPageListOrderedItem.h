#ifndef OG_TL_TLPAGELISTORDEREDITEM_DECLARED
#define OG_TL_TLPAGELISTORDEREDITEM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLRichText;

@interface TLPageListOrderedItem : NSObject <TLObject>


@end

@interface TLPageListOrderedItem$pageListOrderedItemText : TLPageListOrderedItem
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *num;
@property (retain, nonatomic) TLRichText *text;
@property (assign, nonatomic) int32_t value;
@property (retain, nonatomic) NSString *n_type;
@end

@interface TLPageListOrderedItem$pageListOrderedItemBlocks : TLPageListOrderedItem
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *num;
@property (retain, nonatomic) NSArray *blocks;
@property (assign, nonatomic) int32_t value;
@property (retain, nonatomic) NSString *n_type;
@end

#endif
