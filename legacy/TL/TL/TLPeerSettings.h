#ifndef OG_TL_TLPEERSETTINGS_DECLARED
#define OG_TL_TLPEERSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPeerSettings : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;

@end

@interface TLPeerSettings$peerSettings : TLPeerSettings


@end

#endif
