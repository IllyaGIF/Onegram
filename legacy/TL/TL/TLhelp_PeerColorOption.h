#ifndef OG_TL_TLHELP_PEERCOLOROPTION_DECLARED
#define OG_TL_TLHELP_PEERCOLOROPTION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLhelp_PeerColorSet;

@interface TLhelp_PeerColorOption : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t color_id;
@property (retain, nonatomic) TLhelp_PeerColorSet *colors;
@property (retain, nonatomic) TLhelp_PeerColorSet *dark_colors;
@property (assign, nonatomic) int32_t channel_min_level;
@property (assign, nonatomic) int32_t group_min_level;
@end

@interface TLhelp_PeerColorOption$help_peerColorOption : TLhelp_PeerColorOption
@end

#endif
