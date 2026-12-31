#import <UIKit/UIKit.h>

@class MHChoiceView;

@protocol MHChoiceViewDelegate <NSObject>

- (void)choiceView:(MHChoiceView*)choiceView didFinishAccepted:(BOOL)accepted;

@end

@interface MHChoice : NSObject {
    NSString* _title;
    BOOL _heading;
    BOOL _enabled;
    BOOL _chosen;
}

@property (nonatomic, readonly) NSString* title;
@property (nonatomic, readonly) BOOL heading;
@property (nonatomic, readonly) BOOL enabled;
@property (nonatomic, assign) BOOL chosen;

+ (MHChoice*)choiceWithTitle:(NSString*)title heading:(BOOL)heading enabled:(BOOL)enabled chosen:(BOOL)chosen;

@end

@interface MHChoiceView : UIView <UITableViewDataSource, UITableViewDelegate> {
    id<MHChoiceViewDelegate> _delegate;
    NSArray* _choices;
    BOOL _multiple;
    BOOL _light;
    CGRect _anchor;
    UIControl* _shade;
    UIView* _panel;
    UITableView* _table;
    UIButton* _doneButton;
}

@property (nonatomic, assign) id<MHChoiceViewDelegate> delegate;

- (id)initWithChoices:(NSArray*)choices multiple:(BOOL)multiple light:(BOOL)light;
- (void)presentInView:(UIView*)view anchor:(CGRect)anchor;
- (NSArray*)chosenPositions;
- (void)dismiss;

@end
