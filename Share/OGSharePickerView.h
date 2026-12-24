#import "OGShareSheetView.h"

@interface OGSharePickerView : OGShareSheetView

@property (nonatomic, copy) void (^send)(NSArray *peers, NSString *comment);

- (instancetype)initWithDialogs:(NSArray *)dialogs contacts:(NSArray *)contacts;

@end
