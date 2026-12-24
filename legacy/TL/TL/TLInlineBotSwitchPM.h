#ifndef OG_TL_TLINLINEBOTSWITCHPM_DECLARED
#define OG_TL_TLINLINEBOTSWITCHPM_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInlineBotSwitchPM : NSObject <TLObject>

@property (retain, nonatomic) NSString *text;
@property (retain, nonatomic) NSString *start_param;

@end

@interface TLInlineBotSwitchPM$inlineBotSwitchPM : TLInlineBotSwitchPM
@end

#endif
