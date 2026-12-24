#import <UIKit/UIKit.h>

@interface TGMaterialListView : UIView

@property (nonatomic, copy) void (^actionHandler)(NSString *action, NSString *key, NSDictionary *payload);
@property (nonatomic, copy) void (^queryChanged)(NSString *query);
@property (nonatomic, copy) void (^tabSelected)(NSInteger index);
@property (nonatomic, copy) void (^loadMore)(void);
@property (nonatomic, copy) void (^chipRemoved)(NSString *key);
@property (nonatomic, copy) void (^bottomActionPressed)(void);

@property (nonatomic, copy) NSArray *rows;
@property (nonatomic, copy) NSString *searchPlaceholder;
@property (nonatomic, copy) NSString *emptyText;
@property (nonatomic, copy) NSString *emptyIcon;
@property (nonatomic, copy) NSString *emptyComment;
@property (nonatomic, copy) NSArray *chips;
@property (nonatomic, copy) NSString *bottomAction;
@property (nonatomic, copy) NSArray *tabs;
@property (nonatomic) NSInteger selectedTab;
@property (nonatomic) bool loading;
@property (nonatomic) bool editing;
@property (nonatomic) bool fastScroll;
@property (nonatomic) UIEdgeInsets contentInset;

+ (bool)available;

- (instancetype)initWithController:(UIViewController *)controller;
- (instancetype)initWithContainer:(UIView *)container;

- (void)updatePresentation;
- (void)scrollToTop;
- (void)applyRowChanges:(NSDictionary *)changesByKey;
- (void)clearSearch;
- (void)focusSearch;

@end
