#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGSelectBetweenButton : UIButton

@property (nonatomic) bool loading;

- (instancetype)initWithPresentation:(TGPresentation *)presentation;

@end
