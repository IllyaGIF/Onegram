#import "OGShareSheetView.h"

@interface OGSharePasscodeView : OGShareSheetView

@property (nonatomic, copy) void (^passcodeEntered)(NSString *passcode);

- (instancetype)initWithSimplePasscode:(bool)simplePasscode;

- (void)beginEditing;
- (void)rejectPasscode;

@end
