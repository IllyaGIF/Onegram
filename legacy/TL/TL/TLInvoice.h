#ifndef OG_TL_TLINVOICE_DECLARED
#define OG_TL_TLINVOICE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInvoice : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *currency;
@property (retain, nonatomic) NSArray *prices;

@end

@interface TLInvoice$invoiceMeta : TLInvoice


@end

#endif
