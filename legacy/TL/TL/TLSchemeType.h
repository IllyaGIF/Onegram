#ifndef OG_TL_TLSCHEMETYPE_DECLARED
#define OG_TL_TLSCHEMETYPE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSchemeType : NSObject <TLObject>

@property (assign, nonatomic) int32_t n_id;
@property (retain, nonatomic) NSString *predicate;
@property (retain, nonatomic) NSArray *params;
@property (retain, nonatomic) NSString *type;

@end

@interface TLSchemeType$schemeType : TLSchemeType


@end

#endif
