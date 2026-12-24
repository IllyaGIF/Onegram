#ifndef OG_TL_TLPEERNOTIFYSETTINGS_DECLARED
#define OG_TL_TLPEERNOTIFYSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPeerNotifySettings : NSObject <TLObject>


@end


@interface TLPeerNotifySettings$peerNotifySettingsMeta : TLPeerNotifySettings

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) bool showPreviews;
@property (assign, nonatomic) bool silent;
@property (assign, nonatomic) int32_t mute_until;
@property (retain, nonatomic) NSString *sound;

@end

#endif
