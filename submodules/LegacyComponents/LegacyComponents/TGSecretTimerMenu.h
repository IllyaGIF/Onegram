#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "LegacyComponentsContext.h"

@class TGViewController;
@class TGMenuSheetController;
@class TGMediaEditingContext;

@interface TGSecretTimerMenu : NSObject

+ (TGMenuSheetController *)presentInParentController:(TGViewController *)parentController context:(id<LegacyComponentsContext>)context dark:(bool)dark description:(NSString *)description values:(NSArray *)values value:(NSNumber *)value completed:(void (^)(NSNumber *))completed dismissed:(void (^)(void))dismissed sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect;

+ (TGMenuSheetController *)presentMediaTimerInParentController:(TGViewController *)parentController context:(id<LegacyComponentsContext>)context dark:(bool)dark description:(NSString *)description value:(NSNumber *)value completed:(void (^)(NSNumber *))completed dismissed:(void (^)(void))dismissed sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect;

+ (TGMenuSheetController *)presentMediaSpoilerMenuInParentController:(UIViewController *)parentController context:(id<LegacyComponentsContext>)context dark:(bool)dark items:(NSArray *)items editingContext:(TGMediaEditingContext *)editingContext sourceView:(UIView *)sourceView;

@end
