#import "TGOnegramSettingsController.h"

@interface TGOnegramRootSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramGeneralSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramChatListSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramMessagesSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramTranslatorSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramTabBarSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramPowerSavingSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramFiltersSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramGhostSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramConfirmationsSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramBackupSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramBubblesSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramAvatarsSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramEmojiAndStickersSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramAppIconSettingsController : TGOnegramSettingsController
@end

#ifdef __cplusplus
extern "C" {
#endif

NSArray *TGOnegramDoubleTapActions(bool outgoing);
NSArray *TGOnegramMenuActionIdentifiers(void);
NSArray *TGOnegramMenuExtraActionIdentifiers(void);

#ifdef __cplusplus
}
#endif
