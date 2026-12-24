#ifndef OG_TL_TLSCHEMEMETHOD_DECLARED
#define OG_TL_TLSCHEMEMETHOD_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSchemeMethod : NSObject <TLObject>

@property (assign, nonatomic) int32_t n_id;
@property (retain, nonatomic) NSString *method;
@property (retain, nonatomic) NSArray *params;
@property (retain, nonatomic) NSString *type;

@end

@interface TLSchemeMethod$schemeMethod : TLSchemeMethod


@end

#endif
