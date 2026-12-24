#ifndef OG_TL_TLSCHEME_DECLARED
#define OG_TL_TLSCHEME_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLScheme : NSObject <TLObject>


@end

@interface TLScheme$scheme : TLScheme

@property (retain, nonatomic) NSString *scheme_raw;
@property (retain, nonatomic) NSArray *types;
@property (retain, nonatomic) NSArray *methods;
@property (assign, nonatomic) int32_t version;

@end

@interface TLScheme$schemeNotModified : TLScheme


@end

#endif
