#import <Foundation/Foundation.h>

typedef enum {
    TGMaterialPlayerCoverCard = 0,
    TGMaterialPlayerCoverWide = 1,
    TGMaterialPlayerCoverFull = 2,
    TGMaterialPlayerCoverDisc = 3
} TGMaterialPlayerCover;

typedef enum {
    TGMaterialPlayerColorsCover = 0,
    TGMaterialPlayerColorsTheme = 1
} TGMaterialPlayerColors;

typedef enum {
    TGMaterialPlayerBlockProgress = 0,
    TGMaterialPlayerBlockControls = 1,
    TGMaterialPlayerBlockActions = 2
} TGMaterialPlayerBlock;

typedef enum {
    TGMaterialMiniCoverRounded = 0,
    TGMaterialMiniCoverRound = 1,
    TGMaterialMiniCoverHidden = 2
} TGMaterialMiniCover;

typedef enum {
    TGMaterialMiniShapeRounded = 0,
    TGMaterialMiniShapePill = 1,
    TGMaterialMiniShapeSquare = 2
} TGMaterialMiniShape;

typedef enum {
    TGMaterialMiniProgressRing = 0,
    TGMaterialMiniProgressLine = 1,
    TGMaterialMiniProgressNone = 2,
    TGMaterialMiniProgressBorder = 3
} TGMaterialMiniProgress;

@interface TGMaterialPlayerStyle : NSObject

+ (bool)affectedByNotification:(NSNotification *)notification;
+ (bool)miniPlayerAffectedByNotification:(NSNotification *)notification;
+ (NSArray *)blockOrder;
+ (void)setBlockOrder:(NSArray *)blockOrder;
+ (NSDictionary *)playerState;
+ (void)reset;

@end
