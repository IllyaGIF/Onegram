#ifndef OG_TL_TLPHONECALLPROTOCOL_DECLARED
#define OG_TL_TLPHONECALLPROTOCOL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPhoneCallProtocol : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t min_layer;
@property (assign, nonatomic) int32_t max_layer;
@property (retain, nonatomic) NSArray *library_versions;

@end

@interface TLPhoneCallProtocol$phoneCallProtocol : TLPhoneCallProtocol


@end

#endif
