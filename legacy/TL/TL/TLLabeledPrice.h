#ifndef OG_TL_TLLABELEDPRICE_DECLARED
#define OG_TL_TLLABELEDPRICE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLLabeledPrice : NSObject <TLObject>

@property (retain, nonatomic) NSString *label;
@property (assign, nonatomic) int64_t amount;

@end

@interface TLLabeledPrice$labeledPrice : TLLabeledPrice
@end

#endif
