#ifndef OG_TL_TLSHIPPINGOPTION_DECLARED
#define OG_TL_TLSHIPPINGOPTION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLShippingOption : NSObject <TLObject>

@property (retain, nonatomic) NSString *n_id;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSArray *prices;

@end

@interface TLShippingOption$shippingOption : TLShippingOption
@end

#endif
