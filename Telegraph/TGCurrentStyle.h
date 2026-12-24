#import <Foundation/Foundation.h>

#import "../OnegramUI/Current/OGCurrentGlassView.h"

typedef enum {
    TGCurrentGlassSettingAutomatic = 0,
    TGCurrentGlassSettingLive = 1,
    TGCurrentGlassSettingStatic = 2
} TGCurrentGlassSetting;

@interface TGCurrentStyle : NSObject

+ (OGCurrentGlassLevel)glassLevel;
+ (bool)sharpBackdrop;
+ (void)configureGlassView:(OGCurrentGlassView *)glassView dark:(bool)dark;

@end
