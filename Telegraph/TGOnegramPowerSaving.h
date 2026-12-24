#import <Foundation/Foundation.h>

typedef enum {
    TGOnegramPowerSavingOptionStickers = 0,
    TGOnegramPowerSavingOptionEmoji = 1,
    TGOnegramPowerSavingOptionGifs = 2,
    TGOnegramPowerSavingOptionEffects = 3,
    TGOnegramPowerSavingOptionFrameRate = 4,
    TGOnegramPowerSavingOptionAutoDownload = 5,
    TGOnegramPowerSavingOptionCalls = 6
} TGOnegramPowerSavingOption;

typedef enum {
    TGOnegramPowerSavingModeOff = 0,
    TGOnegramPowerSavingModeAutomatic = 1,
    TGOnegramPowerSavingModeAlways = 2
} TGOnegramPowerSavingMode;

@interface TGOnegramPowerSaving : NSObject

+ (bool)isActive;
+ (bool)restricts:(TGOnegramPowerSavingOption)option;
+ (NSInteger)batteryPercent;
+ (void)invalidate;

@end
