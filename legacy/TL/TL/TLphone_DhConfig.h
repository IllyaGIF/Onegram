#ifndef OG_TL_TLPHONE_DHCONFIG_DECLARED
#define OG_TL_TLPHONE_DHCONFIG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLphone_DhConfig : NSObject <TLObject>

@property (assign, nonatomic) int32_t g;
@property (retain, nonatomic) NSString *p;
@property (assign, nonatomic) int32_t ring_timeout;
@property (assign, nonatomic) int32_t expires;

@end

@interface TLphone_DhConfig$phone_dhConfig : TLphone_DhConfig


@end

#endif
