#ifndef OG_TL_TLPHONE_GROUPCALLSTREAMCHANNELS_DECLARED
#define OG_TL_TLPHONE_GROUPCALLSTREAMCHANNELS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLphone_GroupCallStreamChannels : NSObject <TLObject>
@property (retain, nonatomic) NSArray *channels;
@end

@interface TLphone_GroupCallStreamChannels$phone_groupCallStreamChannels : TLphone_GroupCallStreamChannels
@end

#endif
