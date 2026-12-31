#import <Foundation/Foundation.h>

extern NSString *const TGClassicPlayerElementTopBar;

typedef enum {
    TGClassicPlayerCoverCard = 0,
    TGClassicPlayerCoverWide = 1,
    TGClassicPlayerCoverFull = 2,
    TGClassicPlayerCoverDisc = 3
} TGClassicPlayerCover;

typedef enum {
    TGClassicPlayerColorsCover = 0,
    TGClassicPlayerColorsTheme = 1
} TGClassicPlayerColors;

typedef enum {
    TGClassicPlayerBackgroundSolid = 0,
    TGClassicPlayerBackgroundGradient = 1,
    TGClassicPlayerBackgroundBlur = 2
} TGClassicPlayerBackground;

typedef enum {
    TGClassicPlayerBlockProgress = 0,
    TGClassicPlayerBlockControls = 1,
    TGClassicPlayerBlockActions = 2
} TGClassicPlayerBlock;

typedef enum {
    TGClassicMiniCoverHidden = 0,
    TGClassicMiniCoverRounded = 1,
    TGClassicMiniCoverRound = 2
} TGClassicMiniCover;

typedef enum {
    TGClassicMiniShapeBar = 0,
    TGClassicMiniShapeRounded = 1,
    TGClassicMiniShapePill = 2
} TGClassicMiniShape;

typedef enum {
    TGClassicMiniProgressBottom = 0,
    TGClassicMiniProgressTop = 1,
    TGClassicMiniProgressFill = 2,
    TGClassicMiniProgressNone = 3
} TGClassicMiniProgress;

typedef enum {
    TGClassicMiniColorsTheme = 0,
    TGClassicMiniColorsCover = 1
} TGClassicMiniColors;

typedef enum {
    TGClassicMiniGlassShapePill = 0,
    TGClassicMiniGlassShapeRounded = 1
} TGClassicMiniGlassShape;

typedef enum {
    TGClassicMiniGlassTintPanel = 0,
    TGClassicMiniGlassTintClear = 1,
    TGClassicMiniGlassTintAccent = 2
} TGClassicMiniGlassTint;

@interface TGClassicPlayerStyle : NSObject

@property (nonatomic, assign, readonly) TGClassicPlayerCover cover;
@property (nonatomic, assign, readonly) NSInteger coverSize;
@property (nonatomic, assign, readonly) NSInteger coverRadius;
@property (nonatomic, assign, readonly) bool discSpin;
@property (nonatomic, assign, readonly) bool coverSwipe;
@property (nonatomic, assign, readonly) bool coverFlow;
@property (nonatomic, assign, readonly) bool coverShrink;
@property (nonatomic, assign, readonly) bool coverFade;
@property (nonatomic, assign, readonly) TGClassicPlayerColors colors;
@property (nonatomic, assign, readonly) TGClassicPlayerBackground background;
@property (nonatomic, assign, readonly) bool titleAbove;
@property (nonatomic, assign, readonly) NSInteger titleAlign;
@property (nonatomic, assign, readonly) NSInteger titleSize;
@property (nonatomic, assign, readonly) bool wavy;
@property (nonatomic, assign, readonly) bool handle;
@property (nonatomic, assign, readonly) NSInteger trackSize;
@property (nonatomic, assign, readonly) NSInteger controlsSize;
@property (nonatomic, assign, readonly) bool showModes;
@property (nonatomic, assign, readonly) bool showLyrics;
@property (nonatomic, assign, readonly) bool showQueue;
@property (nonatomic, assign, readonly) NSInteger actionsStyle;
@property (nonatomic, assign, readonly) bool showFormat;
@property (nonatomic, assign, readonly) bool showLike;
@property (nonatomic, assign, readonly) bool showSearch;
@property (nonatomic, assign, readonly) bool showShare;
@property (nonatomic, assign, readonly) bool glassButtons;
@property (nonatomic, assign, readonly) bool glassPanel;
@property (nonatomic, assign, readonly) TGClassicMiniCover miniCover;
@property (nonatomic, assign, readonly) TGClassicMiniShape miniShape;
@property (nonatomic, assign, readonly) TGClassicMiniProgress miniProgress;
@property (nonatomic, assign, readonly) TGClassicMiniColors miniColors;
@property (nonatomic, assign, readonly) NSInteger miniAlign;
@property (nonatomic, assign, readonly) bool miniCompact;
@property (nonatomic, assign, readonly) bool miniArtist;
@property (nonatomic, assign, readonly) bool miniPrevious;
@property (nonatomic, assign, readonly) bool miniNext;
@property (nonatomic, assign, readonly) bool miniClose;
@property (nonatomic, assign, readonly) TGClassicMiniGlassShape miniGlassShape;
@property (nonatomic, assign, readonly) TGClassicMiniGlassTint miniGlassTint;
@property (nonatomic, strong, readonly) NSArray *blockOrder;

+ (TGClassicPlayerStyle *)currentStyle;
+ (bool)affectedByNotification:(NSNotification *)notification;
+ (void)reset;
+ (void)setBlockOrder:(NSArray *)blockOrder;

@end
