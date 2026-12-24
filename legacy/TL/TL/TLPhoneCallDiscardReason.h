#ifndef OG_TL_TLPHONECALLDISCARDREASON_DECLARED
#define OG_TL_TLPHONECALLDISCARDREASON_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPhoneCallDiscardReason : NSObject <TLObject>


@end

@interface TLPhoneCallDiscardReason$phoneCallDiscardReasonMissed : TLPhoneCallDiscardReason
@end

@interface TLPhoneCallDiscardReason$phoneCallDiscardReasonDisconnect : TLPhoneCallDiscardReason
@end

@interface TLPhoneCallDiscardReason$phoneCallDiscardReasonHangup : TLPhoneCallDiscardReason
@end

@interface TLPhoneCallDiscardReason$phoneCallDiscardReasonBusy : TLPhoneCallDiscardReason
@end

#endif
