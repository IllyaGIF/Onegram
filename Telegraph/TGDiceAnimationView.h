#import <UIKit/UIKit.h>

#import "TGModernView.h"
#import "TGModernViewModel.h"

@interface TGDiceAnimationView : UIView <TGModernView>

@property (nonatomic, copy) void (^succeeded)(bool showsConfetti);

- (void)setEmoji:(NSString *)emoji value:(int32_t)value rolls:(bool)rolls;

@end

@interface TGDiceAnimationViewModel : TGModernViewModel

@property (nonatomic, copy) void (^succeeded)(bool showsConfetti);

- (instancetype)initWithEmoji:(NSString *)emoji value:(int32_t)value rollsOnAppearance:(bool)rollsOnAppearance;
- (void)setValue:(int32_t)value;

@end
