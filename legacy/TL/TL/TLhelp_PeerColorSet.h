#ifndef OG_TL_TLHELP_PEERCOLORSET_DECLARED
#define OG_TL_TLHELP_PEERCOLORSET_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLhelp_PeerColorSet : NSObject <TLObject>
@end

@interface TLhelp_PeerColorSet$help_peerColorSet : TLhelp_PeerColorSet
@property (retain, nonatomic) NSArray *colors;
@end

@interface TLhelp_PeerColorSet$help_peerColorProfileSet : TLhelp_PeerColorSet
@property (retain, nonatomic) NSArray *palette_colors;
@property (retain, nonatomic) NSArray *bg_colors;
@property (retain, nonatomic) NSArray *story_colors;
@end

#endif
