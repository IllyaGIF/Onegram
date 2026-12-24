#import "TGCollectionItemView.h"

@interface TGUserInfoBusinessHoursContent : NSObject

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *statusText;
@property (nonatomic) bool isOpen;
@property (nonatomic, strong) NSString *todayText;
@property (nonatomic, strong) NSString *timezoneSwitchTitle;
@property (nonatomic) bool expandable;
@property (nonatomic, strong) NSArray *dayTitles;
@property (nonatomic, strong) NSArray *dayTexts;

@end

@interface TGUserInfoBusinessHoursCollectionItemView : TGCollectionItemView

@property (nonatomic, copy) void (^timezoneSwitchPressed)(void);

+ (CGFloat)heightForContent:(TGUserInfoBusinessHoursContent *)content expanded:(bool)expanded width:(CGFloat)width safeAreaInset:(UIEdgeInsets)safeAreaInset;

- (void)setContent:(TGUserInfoBusinessHoursContent *)content expanded:(bool)expanded animated:(bool)animated;

@end
