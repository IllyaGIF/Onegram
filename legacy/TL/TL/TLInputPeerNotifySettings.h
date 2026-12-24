#ifndef OG_TL_TLINPUTPEERNOTIFYSETTINGS_DECLARED
#define OG_TL_TLINPUTPEERNOTIFYSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputPeerNotifySettings : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) bool showPreviews;
@property (assign, nonatomic) bool silent;
@property (assign, nonatomic) int32_t mute_until;
@property (retain, nonatomic) NSString *sound;

@end

@interface TLInputPeerNotifySettings$inputPeerNotifySettingsMeta : TLInputPeerNotifySettings


@end

#endif
