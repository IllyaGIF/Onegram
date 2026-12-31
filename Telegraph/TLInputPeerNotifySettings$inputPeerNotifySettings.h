#import "TLInputPeerNotifySettings.h"

@interface TLInputPeerNotifySettings$inputPeerNotifySettings : TLInputPeerNotifySettings$inputPeerNotifySettingsMeta

@property (nonatomic, copy) NSString *soundTitle;
@property (nonatomic) int64_t soundRingtoneId;
@property (nonatomic) bool storiesMuted;
@property (nonatomic) bool storiesHideSender;
@property (nonatomic, strong) NSString *storiesSound;
@property (nonatomic) int64_t storiesSoundRingtoneId;

@end
