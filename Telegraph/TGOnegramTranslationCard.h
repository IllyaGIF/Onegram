#import "TGOnegramCardOverlay.h"

@interface TGOnegramTranslationCard : TGOnegramCardView

+ (void)presentForText:(NSString *)text fromController:(UIViewController *)controller;
+ (void)presentForText:(NSString *)text entities:(NSArray *)entities fromController:(UIViewController *)controller;

@end
