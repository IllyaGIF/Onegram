#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGOnegramDownloadsSearchEntryView : UIView

- (instancetype)initWithTableView:(UITableView *)tableView presentation:(TGPresentation *)presentation pressed:(void (^)(void))pressed;

@end
