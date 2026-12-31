#import <UIKit/UIKit.h>

typedef enum {
    OGCurrentGlassLevelLive = 0,
    OGCurrentGlassLevelStatic = 1
} OGCurrentGlassLevel;

typedef enum {
    OGCurrentGlassTintPanel = 0,
    OGCurrentGlassTintClear = 1,
    OGCurrentGlassTintCustom = 2
} OGCurrentGlassTint;

FOUNDATION_EXPORT BOOL OGCurrentGlassLiveAvailable(void);

@interface OGCurrentGlassView : UIView

@property (nonatomic) OGCurrentGlassLevel level;
@property (nonatomic) OGCurrentGlassTint tint;
@property (nonatomic, retain) UIColor *customTintColor;
@property (nonatomic, retain) UIColor *solidColor;
@property (nonatomic) BOOL dark;
@property (nonatomic) BOOL sharpBackdrop;
@property (nonatomic) CGFloat cornerRadius;
@property (nonatomic, retain, readonly) UIView *contentView;

@end
