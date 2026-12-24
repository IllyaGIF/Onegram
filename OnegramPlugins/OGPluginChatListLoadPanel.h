#import <UIKit/UIKit.h>

@interface OGPluginChatListLoadPanel : UIView

- (instancetype)initWithTitle:(NSString *)title labels:(NSDictionary *)labels action:(void (^)(NSString *))action;
- (void)updateTitle:(NSString *)title labels:(NSDictionary *)labels;
- (void)setActive:(BOOL)active tableView:(UITableView *)tableView;

@end
