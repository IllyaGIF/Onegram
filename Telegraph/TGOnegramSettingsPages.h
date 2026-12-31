#import "TGOnegramSettingsController.h"

@interface TGOnegramRootSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramGeneralSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramAppearanceSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramChatsSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramMessageMenuSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramOtherSettingsController : TGOnegramSettingsController
@end

@interface TGOnegramAISettingsController : TGOnegramSettingsController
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

NSArray *TGOnegramSettingsSearchPageNames(void);
bool TGOnegramSettingsPageHasSearchableItems(NSString *name);
TGOnegramSettingsController *TGOnegramSettingsPageNamed(NSString *name);
TGOnegramSettingsController *TGOnegramSettingsPageForLinkAlias(NSString *linkAlias);

#ifdef __cplusplus
}
#endif
