#ifndef OG_TL_TLHELP_PEERCOLORS_DECLARED
#define OG_TL_TLHELP_PEERCOLORS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLhelp_PeerColors : NSObject <TLObject>
@end

@interface TLhelp_PeerColors$help_peerColorsNotModified : TLhelp_PeerColors
@end

@interface TLhelp_PeerColors$help_peerColors : TLhelp_PeerColors
@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *colors;
@end

#endif
