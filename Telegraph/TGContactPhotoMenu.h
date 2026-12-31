#import <UIKit/UIKit.h>

@class TGUser;
@class TGViewController;

@interface TGContactPhotoMenu : NSObject

- (instancetype)initWithParentController:(TGViewController *)parentController user:(TGUser *)user;

- (void)presentForSuggestion:(bool)suggestion sourceRect:(CGRect (^)(void))sourceRect;
- (void)presentResetConfirmation;

@end
