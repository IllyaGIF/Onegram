#ifndef OG_TL_TLDISABLEDFEATURE_DECLARED
#define OG_TL_TLDISABLEDFEATURE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLDisabledFeature : NSObject <TLObject>

@property (retain, nonatomic) NSString *feature;
@property (retain, nonatomic) NSString *n_description;

@end

@interface TLDisabledFeature$disabledFeature : TLDisabledFeature


@end

#endif
