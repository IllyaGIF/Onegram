#ifndef OG_TL_TLDCNETWORKSTATS_DECLARED
#define OG_TL_TLDCNETWORKSTATS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLDcNetworkStats : NSObject <TLObject>

@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) NSString *ip_address;
@property (retain, nonatomic) NSArray *pings;

@end

@interface TLDcNetworkStats$dcPingStats : TLDcNetworkStats


@end

#endif
