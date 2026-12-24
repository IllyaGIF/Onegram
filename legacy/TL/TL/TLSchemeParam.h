#ifndef OG_TL_TLSCHEMEPARAM_DECLARED
#define OG_TL_TLSCHEMEPARAM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSchemeParam : NSObject <TLObject>

@property (retain, nonatomic) NSString *name;
@property (retain, nonatomic) NSString *type;

@end

@interface TLSchemeParam$schemeParam : TLSchemeParam


@end

#endif
