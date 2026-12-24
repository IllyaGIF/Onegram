#import "TGCollectionMenuController.h"

#ifndef ONEGRAM_ARMV6
@interface TGOnegramTorConnectionController : TGCollectionMenuController

@property (nonatomic, copy) void (^dismissed)(void);

- (instancetype)initModal:(bool)modal;
+ (NSString *)modeTitle;
+ (NSString *)routeTitle;

@end

@interface TGOnegramTorExitController : TGCollectionMenuController

+ (NSString *)countryTitle;

@end

@interface TGOnegramTorCircuitsController : TGCollectionMenuController
@end

@interface TGOnegramTorAdvancedController : TGCollectionMenuController
@end
#endif
