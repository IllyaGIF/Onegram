#import "../OnegramRuntime/OGPluginAvailability.h"

#if OG_PLUGINS_AVAILABLE

#import "TGOnegramSettingsController.h"

@interface TGPluginCatalogController : TGOnegramSettingsController

- (instancetype)init;

+ (void)refreshRepositories:(bool)force;
+ (NSArray *)updatesInRepositories:(NSArray *)repositories;

@end

#endif
