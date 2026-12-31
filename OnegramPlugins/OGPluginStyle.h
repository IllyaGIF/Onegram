#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>

@interface OGPluginStyle : NSObject

+ (CGFloat)alertCornerRadius;
+ (CGFloat)sheetCornerRadius;
+ (CGFloat)noticeCornerRadius;
+ (CGFloat)settingsContentWidthForWidth:(CGFloat)width;

+ (UIView *)installSheetSurfaceInView:(UIView *)view backgroundColor:(UIColor *)backgroundColor;
+ (UIView *)noticeViewWithText:(NSString *)text maximumWidth:(CGFloat)maximumWidth;
+ (void)applyActionStyleToButton:(UIButton *)button;

+ (UIControl *)switchControlWithValue:(BOOL)value enabled:(BOOL)enabled;
+ (void)applyStyleToSlider:(UISlider *)slider;
+ (void)applyStyleToSettingsTable:(UITableView *)tableView sheet:(BOOL)sheet;
+ (void)highlightRow:(NSInteger)row inSettingsTable:(UITableView *)tableView;

+ (id)presentAlertWithTitle:(NSString *)title message:(NSString *)message buttons:(NSArray *)buttons fromView:(UIView *)view selection:(void (^)(int32_t index))selection;
+ (id)presentSheetWithTitle:(NSString *)title buttons:(NSArray *)buttons fromView:(UIView *)view selection:(void (^)(int32_t index))selection;
+ (id)presentInputWithTitle:(NSString *)title text:(NSString *)text completion:(void (^)(NSString *text))completion;
+ (id)presentProgressWithTitle:(NSString *)title message:(NSString *)message cancelTitle:(NSString *)cancelTitle cancelled:(void (^)(void))cancelled;
+ (void)dismissPresented:(id)presented;

@end

@interface OGPluginSettingsCell : UITableViewCell

@property (nonatomic, assign) BOOL inSheet;
@property (nonatomic, assign) BOOL sectionHeader;
@property (nonatomic, assign) BOOL sectionFooter;
@property (nonatomic, assign) BOOL firstInBlock;
@property (nonatomic, assign) BOOL lastInBlock;
@property (nonatomic, assign) BOOL destructive;
@property (nonatomic, assign) BOOL dimmed;
@property (nonatomic, assign) BOOL accented;

+ (CGFloat)footerHeightForText:(NSString *)text width:(CGFloat)width;
+ (CGFloat)heightForTitle:(NSString *)title subtitle:(NSString *)subtitle iconName:(NSString *)iconName accessoryWidth:(CGFloat)accessoryWidth width:(CGFloat)width;
+ (CGFloat)switchWidth;
+ (CGFloat)disclosureWidth;

- (void)applyStyle;
- (void)showValue:(NSString *)value;
- (void)showDisclosure;
- (void)showCheckmark:(BOOL)checked;
- (void)playFocusHighlight;

@end

#endif
