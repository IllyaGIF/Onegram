#import <UIKit/UIKit.h>

@interface TGScheduleMessagePickerView : UIView

+ (void)presentInView:(UIView *)view reminder:(bool)reminder allowsWhenOnline:(bool)allowsWhenOnline currentDate:(int32_t)currentDate completion:(void (^)(int32_t date))completion;

+ (NSString *)actionTitleForDate:(int32_t)date reminder:(bool)reminder;
+ (NSString *)dayTitleForDate:(int32_t)date;

@end
