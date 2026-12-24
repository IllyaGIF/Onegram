#import <UIKit/UIKit.h>

@class TGNonContactInfo;
@class TGPresentation;

@interface TGNonContactInfoHeaderView : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, copy) void (^pressed)(void);
@property (nonatomic, copy) void (^groupsPressed)(void);

- (instancetype)initWithInfo:(TGNonContactInfo *)info presentation:(TGPresentation *)presentation;

@end
