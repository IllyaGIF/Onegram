#import <Foundation/Foundation.h>

#import "../OnegramUI/Core/OGPlayerDisplayColor.h"

typedef enum {
    TGBrandedPlayerCenterPlaylist = 0,
    TGBrandedPlayerCenterCover = 1
} TGBrandedPlayerCenter;

typedef enum {
    TGBrandedPlayerTimeElapsed = 0,
    TGBrandedPlayerTimeRemaining = 1,
    TGBrandedPlayerTimeBoth = 2
} TGBrandedPlayerTime;

typedef enum {
    TGBrandedMiniIconNote = 0,
    TGBrandedMiniIconCover = 1,
    TGBrandedMiniIconNone = 2
} TGBrandedMiniIcon;

typedef enum {
    TGBrandedMiniTimeRemaining = 0,
    TGBrandedMiniTimeElapsed = 1,
    TGBrandedMiniTimeNone = 2
} TGBrandedMiniTime;

@interface TGBrandedPlayerStyle : NSObject

@property (nonatomic, assign, readonly) TGBrandedPlayerCenter center;
@property (nonatomic, assign, readonly) OGPlayerDisplayColor display;
@property (nonatomic, assign, readonly) bool displayCover;
@property (nonatomic, assign, readonly) NSInteger titleAlign;
@property (nonatomic, assign, readonly) TGBrandedPlayerTime time;
@property (nonatomic, assign, readonly) bool knob;
@property (nonatomic, assign, readonly) NSInteger controlsSize;
@property (nonatomic, assign, readonly) bool showModes;
@property (nonatomic, assign, readonly) bool showVolume;
@property (nonatomic, assign, readonly) bool showRowIcon;
@property (nonatomic, assign, readonly) bool showRowDuration;
@property (nonatomic, assign, readonly) OGPlayerDisplayColor miniDisplay;
@property (nonatomic, assign, readonly) TGBrandedMiniIcon miniIcon;
@property (nonatomic, assign, readonly) TGBrandedMiniTime miniTime;
@property (nonatomic, assign, readonly) bool miniProgress;
@property (nonatomic, assign, readonly) bool miniNext;
@property (nonatomic, assign, readonly) bool miniClose;

+ (TGBrandedPlayerStyle *)currentStyle;
+ (bool)affectedByNotification:(NSNotification *)notification;
+ (void)reset;

@end
